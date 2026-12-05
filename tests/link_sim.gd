class_name LinkSim
extends RefCounted

# Phase 2 (LAN multiplayer upgrade): configurable link simulator for the
# repl-sim shadow link. Harness-only — no gameplay code uses this.
#
# Models one direction of a LAN link. Packets enter via send() and
# leave via pump(now) when their delivery time arrives. Deterministic:
# a seeded RandomNumberGenerator, so a run with the same config is
# reproducible. Counters prove the shaping actually happened
# (delivered / dropped / reordered / burst groups) — a simulator that
# does not demonstrably delay, drop, reorder and burst is useless.
#
# What each control does:
# - latency_ms:  every packet is delivered that many ms after it is sent.
# - loss_pct:    each packet has this % chance of being dropped at once.
# - reorder_pct: each packet has this % chance of being held back one
#                slot, so the NEXT packet sent overtakes it. (Reorder
#                only shows when some packets are held and others are
#                not — at 100% every packet is held once, which is just
#                a 33 ms delay, not a reorder.)
# - burst_size:  due packets wait in a ready buffer until a full group
#                of this size is available, then flush together — the
#                way Wi-Fi actually delivers them.
# - jitter_ms:   extra random delay, 0..jitter, on top of latency.
# - drop-all (set_drop_all): every packet sent inside the window is
#                dropped — models a Wi-Fi interruption.
#
# Queue entries are {at: float, idx: int, pkt: Dictionary}. "at" is the
# delivery time on the caller's clock (the repl-sim timer), "idx" is the
# enqueue order (tie-break so packets due at the same time keep their
# send order).

const SNAP_INTERVAL := 0.033 # one snapshot interval; a held packet is delayed by this much

var latency_ms: float = 0.0
var loss_pct: float = 0.0
var reorder_pct: float = 0.0
var burst_size: int = 1
var jitter_ms: float = 0.0
var drop_all_until: float = -1.0

var sent: int = 0
var delivered: int = 0
var dropped_loss: int = 0
var dropped_dropall: int = 0
var reordered: int = 0
var flush_groups: Array = [] # size of each burst flush, in order
var max_group: int = 0
var delayed_ms_total: float = 0.0

var _rng := RandomNumberGenerator.new()
var _queue: Array = []
var _ready: Array = [] # due packets waiting for a full burst group
var _held = null # one packet held back a slot (reorder); Dictionary or null
var _enqueue_idx: int = 0
var _now: float = 0.0


func configure(p_latency_ms: float, p_loss_pct: float, p_reorder_pct: float, p_burst_size: int, p_jitter_ms: float = 0.0, p_seed: int = 12345) -> void:
	latency_ms = p_latency_ms
	loss_pct = clampf(p_loss_pct, 0.0, 100.0)
	reorder_pct = clampf(p_reorder_pct, 0.0, 100.0)
	burst_size = maxi(1, p_burst_size)
	jitter_ms = maxf(0.0, p_jitter_ms)
	_rng.seed = p_seed


func reset() -> void:
	_queue.clear()
	_ready.clear()
	_held = null
	_enqueue_idx = 0
	_now = 0.0
	drop_all_until = -1.0
	sent = 0
	delivered = 0
	dropped_loss = 0
	dropped_dropall = 0
	reordered = 0
	flush_groups.clear()
	max_group = 0
	delayed_ms_total = 0.0


func set_drop_all(duration_s: float, now: float) -> void:
	# Wi-Fi interruption: every packet sent before (now + duration)
	# is dropped. Pass duration 0 to clear.
	if duration_s <= 0.0:
		drop_all_until = -1.0
	else:
		drop_all_until = now + duration_s


func send(pkt: Dictionary, now: float) -> void:
	_now = now
	sent += 1
	if drop_all_until >= 0.0 and now < drop_all_until:
		dropped_dropall += 1
		return
	if _rng.randf() * 100.0 < loss_pct:
		dropped_loss += 1
		return
	var extra_ms := latency_ms
	if jitter_ms > 0.0:
		extra_ms += _rng.randf() * jitter_ms
	delayed_ms_total += extra_ms
	var deliver_at := now + extra_ms / 1000.0
	if _rng.randf() * 100.0 < reorder_pct:
		# Hold this packet back one slot: the NEXT packet sent
		# overtakes it. The held packet is released with a
		# deliver_at one snapshot interval after the overtaking
		# packet's, so the receiver sees it out of order.
		if _held != null:
			_release_held(deliver_at)
		_held = {"pkt": pkt, "idx": _enqueue_idx}
		_enqueue_idx += 1
		reordered += 1
		return
	if _held != null:
		_release_held(deliver_at)
	_enqueue(deliver_at, pkt)


func _release_held(overtaker_deliver_at: float) -> void:
	# The held packet arrives one snapshot interval AFTER the
	# packet that overtook it — that is what makes it out of order
	# at the receiver instead of merely late.
	_enqueue(overtaker_deliver_at + SNAP_INTERVAL, (_held as Dictionary)["pkt"], int((_held as Dictionary)["idx"]))
	_held = null


func _enqueue(deliver_at: float, pkt: Dictionary, idx: int = -1) -> void:
	if idx < 0:
		idx = _enqueue_idx
		_enqueue_idx += 1
	_queue.append({"at": deliver_at, "idx": idx, "pkt": pkt})


func pump(now: float) -> Array:
	# Returns packets due for delivery, in (deliver_at, enqueue)
	# order. With burst_size > 1, due packets wait in the ready
	# buffer until a full group is available, then flush together.
	_now = now
	var due: Array = []
	var rest: Array = []
	for item in _queue:
		if float((item as Dictionary)["at"]) <= now:
			due.append(item)
		else:
			rest.append(item)
	_queue = rest
	due.sort_custom(func(a, b): return _due_sort(a, b))
	for item in due:
		_ready.append(item)
	var out: Array = []
	if burst_size <= 1:
		out = _ready.duplicate()
		_ready.clear()
		if not out.is_empty():
			_record_group(out)
	else:
		while _ready.size() >= burst_size:
			var group: Array = []
			for i in burst_size:
				group.append(_ready.pop_front())
			_record_group(group)
			out.append_array(group)
	for item in out:
		delivered += 1
	return out


func flush() -> Array:
	# Release everything still queued (including a held reorder
	# packet and a partial burst group), in delivery order.
	if _held != null:
		_release_held(_now)
	var all: Array = _queue.duplicate()
	_queue.clear()
	all.append_array(_ready)
	_ready.clear()
	all.sort_custom(func(a, b): return _due_sort(a, b))
	if not all.is_empty():
		_record_group(all)
	for item in all:
		delivered += 1
	return all


func stats() -> Dictionary:
	return {
		"sent": sent, "delivered": delivered,
		"dropped_loss": dropped_loss, "dropped_dropall": dropped_dropall,
		"reordered": reordered, "max_group": max_group,
		"groups": flush_groups.duplicate(),
		"delayed_ms_total": delayed_ms_total,
		"queued": _queue.size(),
	}


func _record_group(group: Array) -> void:
	flush_groups.append(group.size())
	if group.size() > max_group:
		max_group = group.size()


func _due_sort(a: Dictionary, b: Dictionary) -> bool:
	var at_a := float(a["at"])
	var at_b := float(b["at"])
	if at_a != at_b:
		return at_a < at_b
	return int(a["idx"]) < int(b["idx"])
