class_name PlayerSync
extends RefCounted


# QA-140 (v3.15): extracted from player/player.gd. This module owns no
# state of its own except the vars listed below: every other
# field it reads or writes lives on the owner and is reached
# through `p` (dependency injection).


var p # the owner (player/player.gd)
var _server_snapshot_tokens: float = 8.0
var _server_snapshot_last_refill: float = 0.0


func _init(owner) -> void:
	p = owner


# QA-053 - movement / state replication over the PROVEN RPC channel.
# v3.3's MultiplayerSynchronizer is deleted: on real phones it delivered
# nothing (its packets are addressed by the synchronizer's node path,
# and a synchronizer created in _ready() gets an auto-uniquified name
# like "@MultiplayerSynchronizer@1335" that differs on every peer, so
# the remote peer has no node at the packet's path and drops it - the
# sim could never catch this because it hand-assigned sync_position
# directly, bypassing the wire entirely). RPCs, by contrast, are
# addressed by the PLAYER node's path (Players/<pid>), which is
# identical on every peer - the same reason spawn_bullet /
# spawn_grenade / spawn_player_remote all arrive on real phones.
#
# The owner sends bounded movement/action intents at the snapshot rate
# (PhysicsConfig.SNAPSHOT_INTERVAL = 0.033 s, 30/s). The host simulates
# remote movement and sends the resulting position plus host-owned
# gameplay state to every peer. Clients never author health, ammo,
# inventory, fuel, or position in this stream.
func _send_move_snapshot(force: bool = false) -> void:
	if not p.is_local_player():
		return
	# Offline harnesses have no peers to send to (and rpc() with no
	# peer would only spam the log at 30/s); the repl-sim calls
	# receive_move_snapshot directly instead. A host with nobody
	# connected yet has nobody to send to either.
	if not p.multiplayer.has_multiplayer_peer():
		return
	if p.multiplayer.get_peers().is_empty():
		return
	p._move_snap_seq += 1
	# QA-068: the snapshot carries the SENDER's clock ("st") and the
	# spawn-protection flag ("prot"). The receiver must interpolate
	# on the sender's timeline, not on arrival times (see
	# receive_move_snapshot): Wi-Fi arrival jitter otherwise becomes
	# spacing jitter in the buffer. "prot" lets the host's copy know
	# a remote victim is spawn-protected, so a lethal-looking hit
	# during protection is never credited as a kill (QA-069).
	var stamp := Time.get_ticks_msec() / 1000.0
	var payload: Dictionary
	if p.multiplayer.is_server():
		payload = _build_state_snapshot(p._move_snap_seq, stamp)
	else:
		# Client packets carry movement intent. Position, velocity and fuel
		# are deliberately omitted; the host simulates those from its own
		# collision world and sends the resulting state back to everyone.
		# Privileged gameplay state (health, life, ammo, grenades, kills,
		# deaths and power-ups) is also omitted: clients must never use
		# movement snapshots to overwrite host-owned state.
		payload = {
			"seq": p._move_snap_seq, "st": stamp, "id": p.peer_id,
			"mx": p._move_axis, "my": p._move_stick_y,
			"jh": p._jump_held, "jp": p._net_jump_pending,
			"ff": p._fast_fall, "aim": p.aim_angle, "face": p.facing,
			"resp": p._net_respawn_pending,
			"fire": p._want_fire, "rel": p.reloading,
			"wpn": p.weapon,
		}
	p.rpc("receive_move_snapshot", payload)
	p._net_jump_pending = false
	p._net_respawn_pending = false
	if force:
		# A forced send (respawn / stuck-recovery / score change)
		# already went out - do not send again on the next tick.
		p._move_snap_timer = 0.0


func _build_state_snapshot(seq: int, stamp: float) -> Dictionary:
	return {
		"seq": seq, "st": stamp,
		"prot": 1 if p._spawn_protect_timer > 0.0 else 0,
		"id": p.peer_id,
		"jet": 1 if p._jetpacking else 0, "fire": 1 if p._want_fire else 0,
		"rel": 1 if p.reloading else 0, "air": 1 if not p.is_on_floor() else 0,
		"p": p.position, "v": p.velocity,
		"aim": p.aim_angle, "face": p.facing, "wpn": p.weapon,
		"hp": p.health, "k": p.kills, "d": p.deaths, "al": p.alive,
		"fuel": p.fuel, "ls": p.life_state, "mag": p.mag_ammo,
		"gr": p.grenades, "sf": p._shots_fired, "sh": p._shots_hit,
		"shd": p.shield_timer, "spd": p.speed_timer,
		"inv": p.invisibility_timer, "jb": p.jetpack_boost_timer,
		"ab": p.active_boost_kind, "cf": p.carrying_flag,
		"sb": p.stored_boosts.duplicate(),
		"own": p._owned_extra.duplicate(),
		"res": p._reserve.duplicate(),
		"mm": p._mag_memory.duplicate(),
	}


func send_authoritative_snapshot() -> void:
	if not p.multiplayer.is_server() or not p.multiplayer.has_multiplayer_peer():
		return
	if p.multiplayer.get_peers().is_empty():
		return
	p._server_snap_seq += 1
	var payload := _build_state_snapshot(p._server_snap_seq, Time.get_ticks_msec() / 1000.0)
	for peer_id in p.multiplayer.get_peers():
		p.rpc_id(int(peer_id), "receive_move_snapshot", payload)


func receive_move_snapshot(snap: Dictionary) -> void:
	if snap.size() > 40:
		return
	# The host accepts owner input only; clients accept state only from
	# the host. Sender 0 is reserved for direct local harness calls.
	var sender := p.multiplayer.get_remote_sender_id()
	if sender != 0:
		if p.multiplayer.is_server():
			if sender != p.peer_id:
				return
		else:
			# Clients accept only host-relayed state. Direct client broadcasts
			# are ignored, preventing peers from bypassing host validation.
			if sender != 1:
				return
	if p.is_local_player() and (p.multiplayer.is_server() or sender != 1):
		return
	# QA-073: the packet carries its player ID (spec §1). An id of 0
	# means "unspecified" (hand-built / old dicts, and the repl-sim) -
	# accept it. Any other id that is not this player is a misrouted
	# packet and is ignored.
	var snap_id := int(snap.get("id", 0))
	if snap_id != 0 and snap_id != p.peer_id:
		return
	var pos_value = snap.get("p", p.position)
	var vel_value = snap.get("v", Vector2.ZERO)
	var aim_value = snap.get("aim", p.aim_angle)
	if typeof(pos_value) != TYPE_VECTOR2 or typeof(vel_value) != TYPE_VECTOR2:
		return
	if typeof(aim_value) not in [TYPE_INT, TYPE_FLOAT]:
		return
	var packet_pos: Vector2 = pos_value
	var packet_vel: Vector2 = vel_value
	var packet_aim := float(aim_value)
	if not is_finite(packet_pos.x) or not is_finite(packet_pos.y):
		return
	if not is_finite(packet_vel.x) or not is_finite(packet_vel.y) or not is_finite(packet_aim):
		return
	if packet_pos.length() > 50000.0 or packet_vel.length() > 10000.0:
		return
	if p.multiplayer.is_server() and sender > 0 and not _consume_server_snapshot_token():
		return
	var sb_value = snap.get("sb", p.stored_boosts)
	if typeof(sb_value) != TYPE_ARRAY or sb_value.size() > 3:
		return
	var owned_value = snap.get("own", p._owned_extra)
	if typeof(owned_value) != TYPE_ARRAY or owned_value.size() > 1:
		return
	var owned_extra: Array = []
	for value in owned_value:
		if typeof(value) != TYPE_INT or value < 1 or value > 4 or owned_extra.has(value):
			return
		owned_extra.append(value)
	var reserve_value = snap.get("res", p._reserve)
	if typeof(reserve_value) != TYPE_DICTIONARY or reserve_value.size() != p.RESERVE_DEFAULT.size():
		return
	var reserve: Dictionary = {}
	for weapon_id in p.RESERVE_DEFAULT:
		var reserve_amount = reserve_value.get(weapon_id)
		if typeof(reserve_amount) != TYPE_INT:
			return
		var reserve_cap := int(p.RESERVE_DEFAULT[weapon_id])
		if (reserve_cap == -1 and reserve_amount != -1) or (reserve_cap >= 0 and (reserve_amount < 0 or reserve_amount > reserve_cap)):
			return
		reserve[weapon_id] = reserve_amount
	var memory_value = snap.get("mm", p._mag_memory)
	if typeof(memory_value) != TYPE_DICTIONARY or memory_value.size() != p.WEAPONS.size():
		return
	var mag_memory: Dictionary = {}
	for weapon_id in p.WEAPONS.size():
		var memory_amount = memory_value.get(weapon_id)
		var mag_cap := int(p.WEAPONS[weapon_id].get("mag", 0))
		if typeof(memory_amount) != TYPE_INT or memory_amount < 0 or memory_amount > mag_cap:
			return
		mag_memory[weapon_id] = memory_amount
	var seq := int(snap.get("seq", 0))
	# QA-073: count delivery faults before dropping. Unreliable RPCs
	# can arrive out of order or twice: only a newer sequence may
	# move the player, so an old packet can never drag a remote
	# player backwards (snap-back) after a newer one arrived. The
	# counters (lost by sequence gap, duplicate, out-of-order) feed
	# the net-stats display - previously this was silent.
	if seq == p._last_snap_seq:
		p._net_dup_count += 1
		return
	if seq < p._last_snap_seq:
		p._net_ooo_count += 1
		return
	if p._last_snap_seq >= 0 and seq > p._last_snap_seq + 1:
		p._net_lost_count += seq - p._last_snap_seq - 1
	p._last_snap_seq = seq
	p._net_recv_count += 1
	var now := Time.get_ticks_msec() / 1000.0
	# QA-073: updates-per-second over a rolling 1 s window.
	if p._net_ups_window_start <= 0.0:
		p._net_ups_window_start = now
	p._net_ups_count += 1
	if now - p._net_ups_window_start >= 1.0:
		p._net_ups = float(p._net_ups_count) / (now - p._net_ups_window_start)
		p._net_ups_count = 0
		p._net_ups_window_start = now
	if p.multiplayer.is_server() and sender > 0:
		_accept_owner_input(snap, sender, packet_aim, now)
		return
	var pos: Vector2 = packet_pos
	var vel: Vector2 = packet_vel
	if p.multiplayer.is_server() and sender > 0:
		var game = p.get_game_node()
		if game != null:
			var snapshot_weapon := int(snap.get("wpn", p.weapon))
			var snapshot_mag := int(snap.get("mag", p.mag_ammo))
			var snapshot_reloading := bool(int(snap.get("rel", 1 if p._remote_reloading else 0)))
			game.shooting_sync.observe_player_snapshot(sender, snapshot_weapon, snapshot_mag, snapshot_reloading)
	p.sync_position = pos
	p.sync_velocity = vel
	p.aim_angle = wrapf(packet_aim, -PI, PI)
	var packet_facing := int(snap.get("face", p.facing))
	p.facing = -1 if packet_facing < 0 else 1
	# QA-073: synced gameplay state (spec §5) - jetpack, firing,
	# reload, airborne. Old dicts without these keys keep the
	# previous values (get with the current value as default).
	p._remote_jetpacking = bool(int(snap.get("jet", 1 if p._remote_jetpacking else 0)))
	p._remote_firing = bool(int(snap.get("fire", 1 if p._remote_firing else 0)))
	p._remote_reloading = bool(int(snap.get("rel", 1 if p._remote_reloading else 0)))
	p._remote_airborne = bool(int(snap.get("air", 1 if p._remote_airborne else 0)))
	var new_weapon := int(snap.get("wpn", p.weapon))
	if new_weapon != p.weapon and new_weapon >= 0 and new_weapon < p.WEAPONS.size():
		p.weapon = new_weapon
		p._switch_dip_timer = 0.15 # QA-075: a remote copy dips its gun on switch too
		p._update_gun_texture()
	# QA-075: the remote muzzle flash. The snapshot stream (30/s)
	# refreshes this while the remote player is firing; 0.25 s
	# bridges the frames between snapshots, so the flash shows
	# steadily while firing and ends by itself when the stream
	# stops carrying fire=1. The local flash uses the shorter
	# per-weapon flash_t in _show_muzzle instead.
	if p._remote_firing:
		p._muzzle_timer = maxf(p._muzzle_timer, 0.25)
	p.health = clampi(int(snap.get("hp", p.health)), 0, 100)
	p.kills = clampi(int(snap.get("k", p.kills)), 0, 1000000)
	p.deaths = clampi(int(snap.get("d", p.deaths)), 0, 1000000)
	p.alive = bool(snap.get("al", p.alive))
	p.fuel = clampf(float(snap.get("fuel", p.fuel)), 0.0, p.FUEL_MAX)
	p.life_state = clampi(int(snap.get("ls", p.life_state)), 0, 3)
	var ammo_weapon := clampi(int(snap.get("wpn", p.weapon)), 0, p.WEAPONS.size() - 1)
	p.mag_ammo = clampi(int(snap.get("mag", p.mag_ammo)), 0, int(p.WEAPONS[ammo_weapon]["mag"]))
	p.grenades = clampi(int(snap.get("gr", p.grenades)), 0, 4)
	p._owned_extra = owned_extra
	p._reserve = reserve
	p._mag_memory = mag_memory
	p._shots_fired = clampi(int(snap.get("sf", p._shots_fired)), 0, 1000000)
	p._shots_hit = clampi(int(snap.get("sh", p._shots_hit)), 0, p._shots_fired)
	# QA-112: Skyfall power-up state (old dicts without these keys
	# keep the current values, same as the other synced fields).
	p.shield_timer = clampf(float(snap.get("shd", p.shield_timer)), 0.0, 7.0)
	p.speed_timer = clampf(float(snap.get("spd", p.speed_timer)), 0.0, 8.0)
	p.invisibility_timer = clampf(float(snap.get("inv", p.invisibility_timer)), 0.0, 10.0)
	p.jetpack_boost_timer = clampf(float(snap.get("jb", p.jetpack_boost_timer)), 0.0, 15.0)
	p.active_boost_kind = clampi(int(snap.get("ab", p.active_boost_kind)), 0, 13)
	p.carrying_flag = int(snap.get("cf", p.carrying_flag))
	var sb: Array = sb_value
	p.stored_boosts.clear()
	for v in sb:
		var boost_kind := int(v)
		if boost_kind in [8, 9, 10, 11, 12, 13] and not p.stored_boosts.has(boost_kind):
			p.stored_boosts.append(boost_kind)
	# Feed the interpolation buffer. QA-068: each entry is stamped
	# with the SENDER's clock ("st", sent in the snapshot), NOT the
	# receipt time - the two phones' clocks are never compared (they
	# differ), the sender stamps only ever order and space the
	# sender's own snapshots, and the render timeline is anchored
	# to the newest sender stamp (see _interp_position). A snapshot
	# without "st" (old / hand-built dicts) falls back to the
	# receipt time, the pre-QA-068 behaviour. "rt" (receipt time)
	# is kept alongside so the receiver can tell how long it has
	# been since a packet arrived and dead-reckon through a gap.
	# "prot" refreshes this copy's spawn-protection timer so the
	# host's view of a remote victim's protection is real (QA-069);
	# when prot is 0 the local countdown is left to run down.
	var sender_t := float(snap.get("st", now))
	# QA-073: adaptive interpolation delay. Jitter is the mismatch
	# between arrival spacing and sender spacing: on clean Wi-Fi
	# both are ~33 ms (jitter ~0); when packets arrive in bursts
	# the arrival gaps are 0 ms then ~300 ms while the sender gaps
	# stay 33 ms (jitter ~tens of ms). The EWMA (alpha 0.1) tracks
	# it, the target delay is 80 ms + 1.5x jitter, clamped to
	# 80-250 ms, and the live delay slews toward the target at most
	# 10 ms per 0.5 s - slow enough that the delay never wobbles the
	# render timeline itself. A resync (long silence) resets the
	# jitter history: the gap is not Wi-Fi jitter, it is a rejoin.
	# QA-146: this delay is now a DIAGNOSTIC only (reported in
	# get_net_stats / the net-stats panel) — reference has no buffer
	# delay, so _interp_position no longer subtracts it from the
	# render time. The measurement stays because jitter_ms is
	# still the honest Wi-Fi health signal.
	if p._prev_snap_sender_t >= 0.0 and now - p._last_snap_receipt <= 0.5:
		var arrival_gap = now - p._prev_snap_receipt_t
		var sender_gap = sender_t - p._prev_snap_sender_t
		var jitter := absf(arrival_gap - sender_gap)
		p._jitter_ewma = lerpf(p._jitter_ewma, jitter, 0.1)
		if now >= p._interp_delay_next_adjust:
			var target := clampf(0.08 + 1.5 * p._jitter_ewma, 0.08, 0.25)
			p._interp_delay = move_toward(p._interp_delay, target, 0.01)
			p._interp_delay_next_adjust = now + 0.5
	else:
		p._jitter_ewma = 0.0
	p._prev_snap_sender_t = sender_t
	p._prev_snap_receipt_t = now
	if int(snap.get("prot", 0)) == 1:
		p._spawn_protect_timer = p.SPAWN_PROTECTION
	if p.is_local_player():
		p.player_sync.apply_authoritative_correction(pos, vel, seq)
		return
	# QA-068: a snapshot arriving after a long silence (>0.5 s) or
	# into an empty buffer is a re-placement (join / rejoin / long
	# loss burst), not steady motion - the remote branch snaps to
	# it once instead of gliding across the map.
	if p._snapshots.is_empty() or now - p._last_snap_receipt > 0.5:
		p._snap_resync = true
	p._last_snap_receipt = now
	p._snapshots.append({"t": sender_t, "p": pos, "v": vel, "rt": now})
	# Prune by sender-time age (>1 s behind the newest snapshot is
	# useless) as well as by count, so a burst of arrivals cannot
	# evict the snapshots the render time still needs.
	var newest_t := sender_t
	while p._snapshots.size() > 24:
		p._snapshots.pop_front()
	while p._snapshots.size() > 1 and newest_t - float((p._snapshots[0] as Dictionary)["t"]) > 1.0:
		p._snapshots.pop_front()


func _accept_owner_input(snap: Dictionary, sender: int, packet_aim: float, now: float) -> void:
	if bool(snap.get("resp", false)):
		var game = p.get_game_node()
		var mode := int(game.game_mode) if game != null else 0
		if p.alive or mode == 2 or mode == 3 or now - p._net_server_death_at < 2.5:
			return
		p.player_health._respawn()
		p._net_last_input_at = now
		p._net_respawn_pending = false
		p.player_sync.send_authoritative_snapshot()
		return
	var mx := float(snap.get("mx", 0.0))
	var my := float(snap.get("my", 0.0))
	if not is_finite(mx) or not is_finite(my) or absf(mx) > 1.05 or absf(my) > 1.05:
		return
	p._move_axis = clampf(mx, -1.0, 1.0)
	p._move_mag = absf(p._move_axis)
	p._move_stick_y = clampf(my, -1.0, 1.0)
	p._jump_held = bool(snap.get("jh", false))
	p._net_jump_edge_pending = p._net_jump_edge_pending or bool(snap.get("jp", false))
	p._fast_fall = bool(snap.get("ff", false))
	p._aiming = true
	p.aim_angle = wrapf(packet_aim, -PI, PI)
	var face_value := int(snap.get("face", p.facing))
	p.facing = -1 if face_value < 0 else 1
	p._remote_firing = bool(snap.get("fire", false))
	p._net_last_input_at = now
	var game = p.get_game_node()
	if bool(snap.get("rel", false)):
		p.player_weapons.start_reload()
	var requested_weapon := int(snap.get("wpn", p.weapon))
	if requested_weapon >= 0 and requested_weapon < p.WEAPONS.size() and requested_weapon in p.player_weapons.owned_weapons():
		if requested_weapon != p.weapon:
			var reloading_weapon := p.weapon
			var was_reloading := p.reloading
			p._mag_memory[p.weapon] = p.mag_ammo
			p.player_weapons._refund_reload()
			p.weapon = requested_weapon
			p.mag_ammo = int(p._mag_memory.get(requested_weapon, int(p.WEAPONS[requested_weapon]["mag"])))
			p.reloading = false
			p.weapon_state = 0
			if was_reloading and game != null:
				game.shooting_sync.cancel_reload(sender, reloading_weapon)
	if game != null:
		game.shooting_sync.observe_player_snapshot(sender, p.weapon, p.mag_ammo, p.reloading)
	if int(snap.get("prot", 0)) == 1:
		p._spawn_protect_timer = p.SPAWN_PROTECTION


func _consume_server_snapshot_token() -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	if _server_snapshot_last_refill <= 0.0:
		_server_snapshot_last_refill = now
	var elapsed := maxf(0.0, now - _server_snapshot_last_refill)
	_server_snapshot_tokens = minf(8.0, _server_snapshot_tokens + elapsed * 45.0)
	_server_snapshot_last_refill = now
	if _server_snapshot_tokens < 1.0:
		return false
	_server_snapshot_tokens -= 1.0
	return true


# QA-073: reconciliation against authoritative state (spec §4).
# The host calls this on the owning client when its view of that
# player has diverged beyond what interpolation lag can explain
# (game.gd _update_divergence_check: fresh snapshot stream, >300 px
# sustained 1 s - it never fires on normal interp lag, which stays
# under ~60 px). Small errors blend in over a few physics frames
# via _reconcile_target (see the local branch); a teleport-class
# error (>300 px, e.g. a respawn the client never heard about)
# snaps at once, because gliding across the map would be worse.
# Stale corrections (older corr_seq) are ignored, so a delayed
# correction can never drag the player back to an old position.
# This is a no-op for remote copies - only the owner reconciles
# its own predicted position.
func apply_authoritative_correction(auth_pos: Vector2, auth_vel: Vector2, corr_seq: int) -> void:
	if not p.is_local_player():
		return
	var sender = p.multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return # only the host may correct a client (0 = direct local call in tests)
	if corr_seq <= p._last_corr_seq:
		return
	p._last_corr_seq = corr_seq
	var dist = p.position.distance_to(auth_pos)
	if dist > 300.0:
		p.position = auth_pos
		p.velocity = auth_vel
		p._reconcile_active = false
		return
	if dist < 2.0:
		return
	p._reconcile_target = auth_pos
	p._reconcile_active = true


# QA-073: one dict with everything the net-stats display needs
# (spec §7). "auth_pos" is the newest authoritative snapshot
# position for this (remote) player; the rendered position is the
# node's own position. For the local player the snapshot fields
# are its own last-received values (0 when solo).
func get_net_stats() -> Dictionary:
	var now := Time.get_ticks_msec() / 1000.0
	return {
		"recv": p._net_recv_count, "lost": p._net_lost_count,
		"dup": p._net_dup_count, "ooo": p._net_ooo_count,
		"ups": p._net_ups, "buf": p._snapshots.size(),
		"delay_ms": p._interp_delay * 1000.0,
		"jitter_ms": p._jitter_ewma * 1000.0,
		"extrap_ms": p._net_extrap_s * 1000.0,
		"gap_ms": (now - p._last_snap_receipt) * 1000.0 if p._last_snap_receipt > 0.0 else 0.0,
		"auth_pos": p.sync_position, "pos": p.position,
		"jet": p._remote_jetpacking, "fire": p._remote_firing,
		"rel": p._remote_reloading,
	}


func _interp_position(now: float) -> Vector2:
	# QA-068: the render timeline is anchored to the SENDER's
	# clock - render at the newest sender stamp, NOT at receipt
	# time. The sender emits every 33 ms on its own clock, so the
	# spacing between bracketing snapshots is a steady 33 ms
	# whatever the Wi-Fi arrival jitter was; a burst of late
	# arrivals no longer compresses the lerp, and a delayed packet
	# no longer renders as if it were on time. The two clocks are
	# never compared: only the sender's stamps order and space the
	# buffer, and "rt" (receipt time) is used only to measure how
	# long packets have been missing. QA-146 (reference port): the old
	# "- 100 ms" buffer delay is GONE — the reference's remote controller
	# chases the newest received position every frame, and the
	# 80-250 ms adaptive delay was the lag the user saw on the
	# other phone (see the render-time comment below). If packets
	# have stopped arriving, the timeline advances with the wall
	# clock (minus one snapshot interval of grace) so the copy
	# dead-reckons forward on its last velocity instead of freezing
	# at the last bracket - the freeze-then-catch-up jump the user
	# reported. Extrapolation past the newest snapshot is capped
	# at 150 ms of velocity; past that the copy holds rather than
	# guessing a reversal it cannot see. (A capped variant was
	# tried and rejected: holding at the newest snapshot made
	# each burst land as a 1400+ px/s catch-up surge.)
	if p._snapshots.is_empty():
		p._net_extrap_s = 0.0
		return p.position.lerp(p.sync_position, clampf(1.0 / 60.0 * 14.0, 0.0, 1.0))
	var first: Dictionary = p._snapshots[0]
	var last: Dictionary = p._snapshots[p._snapshots.size() - 1]
	if p._snapshots.size() < 2:
		# One snapshot only (join moment): dead-reckon from it on
		# its velocity, capped at 150 ms, instead of the old fixed
		# per-frame lerp toward sync_position.
		var dt0 := clampf(now - float(last.get("rt", now)), 0.0, 0.15)
		p._net_extrap_s = dt0
		return (last["p"] as Vector2) + (last["v"] as Vector2) * dt0
	var newest_t := float(last["t"])
	var since_last := now - float(last.get("rt", now))
	if since_last > PhysicsConfig.SNAPSHOT_INTERVAL:
		newest_t += since_last - PhysicsConfig.SNAPSHOT_INTERVAL
	# QA-073: the render time uses the ADAPTIVE delay (was the fixed
	# 100 ms INTERP_BUFFER): render at (newest sender stamp -
	# _interp_delay). Clean Wi-Fi settles near 80 ms, bursty Wi-Fi
	# grows the buffer. INTERP_BUFFER is still the starting value.
	# QA-146 (reference port): rendering NO LONGER subtracts the delay —
	# the reference's SoldierRemoteController has no interpolation buffer at
	# all (updateStep 0x8f3bf8 chases the newest received position
	# every frame; smoothing lives in player_movement.gd). The
	# 80-250 ms delay was pure added lag on top of transit +
	# snapshot spacing, and it slewed back down slowly (10 ms per
	# 0.5 s), so bursty Wi-Fi left the copy ~250 ms behind for
	# seconds — the lag the user saw on the other phone. The buffer
	# itself stays: it orders snapshots and feeds dead-reckoning
	# through gaps (below), and the monotonic render clock still
	# applies. _interp_delay is still measured in
	# receive_move_snapshot and reported in get_net_stats as a
	# jitter diagnostic, but it no longer delays rendering.
	var target_render_t = newest_t
	var render_t = target_render_t
	if p._snap_resync:
		p._render_t_last = target_render_t
	elif p._render_t_last > -INF:
		render_t = maxf(target_render_t, p._render_t_last)
		p._render_t_last = render_t
	else:
		p._render_t_last = render_t
	if render_t <= float(first["t"]):
		p._net_extrap_s = 0.0
		return first["p"]
	if render_t >= float(last["t"]):
		# Past the newest snapshot: glide on its velocity, at most
		# 150 ms (was: at most one 16.7 ms physics step, then
		# freeze - the freeze-then-jump the user saw on Wi-Fi).
		var dt := minf(render_t - float(last["t"]), 0.15)
		p._net_extrap_s = dt
		return (last["p"] as Vector2) + (last["v"] as Vector2) * dt
	p._net_extrap_s = 0.0
	for i in range(p._snapshots.size() - 1):
		var a: Dictionary = p._snapshots[i]
		var b: Dictionary = p._snapshots[i + 1]
		if float(a["t"]) <= render_t and render_t <= float(b["t"]):
			var span := float(b["t"]) - float(a["t"])
			var f := 0.5 if span <= 0.0 else clampf((render_t - float(a["t"])) / span, 0.0, 1.0)
			return (a["p"] as Vector2).lerp(b["p"], f)
	return last["p"]

