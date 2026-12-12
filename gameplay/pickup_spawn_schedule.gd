class_name PickupSpawnSchedule
extends RefCounted


# Spawn policy for weapon pickups (SOLID: GamePickups used to mix
# this scheduling policy with the RPC execution, the late-joiner
# catch-up and the join-timeout UI). Pure policy: given the timers
# dict, the active spots and the live count, decide what spawns
# next. The timers dict itself lives on the game node (the HUD
# reads it for the centre countdown and tests clear it), so the
# schedule takes it as a parameter and mutates it in place.
#
# Numbers are unchanged: 14 s respawn, cap 3, centre Sniper/Rocket
# alternating, initial [SMG left, Sniper centre, Health right].


const RESPAWN_SECONDS := 18.0 # Increased from 14.0 to slow down weapon spawning
const MAX_ACTIVE := 3
const CENTRE_SPOT := 3
const INITIAL_SPAWNS: Array = [[0, 1], [3, 3], [4, 5]]


static func kind_for_spot(spot_idx: int, centre_kind_next: int) -> int:
	# Use the director's weighted selection algorithm
	return PickupSpawnDirector.select_weapon_kind(spot_idx, centre_kind_next, [1, 2, 3, 4, 5, 6])


static func centre_next_after(current: int) -> int:
	return 3 if current == 4 else 4


static func count_active(children: Array) -> Dictionary:
	var active_spots := {}
	var normal_active := 0
	for child in children:
		var si := int(child.get("spot_index"))
		if si >= 0:
			active_spots[si] = true
		# Dropped guns (spot -1) do NOT count toward the 3-pickup cap.
		# They used to: a dropped gun sat on the ground for its whole
		# 20 s life holding a cap slot, so spot respawns starved while
		# spot timers ticked deeply negative — then the next spot popped
		# in instantly the moment the drop was taken or expired. The
		# cap now governs spot weapons only; drops are transient (20 s)
		# and self-limiting (one per weapon swap).
		if si >= 0 and int(child.get("kind")) <= 6:
			normal_active += 1
	return {"spots": active_spots, "normal": normal_active}


# A slot just freed, so every other EMPTY spot's timer restarts
# too — the next pickup anywhere must wait the full respawn time. Active
# spots are untouched (their timers restart when they are taken).
static func reset_empty_spot_timers(timers: Dictionary, active_spots: Dictionary, spot_count: int) -> void:
	for i in spot_count:
		if not active_spots.has(i):
			# Only reset if timer is low or not set - don't reset timers that are still counting down
			var current_time = float(timers.get(i, RESPAWN_SECONDS))
			if current_time < 2.0:
				timers[i] = RESPAWN_SECONDS


# Tick every empty spot's timer down one frame. Returns [spawns,
# new_centre_kind] where spawns is an Array of [spot_idx, kind] to
# spawn this frame. NEVER spawns multiple pickups in one frame - if
# multiple timers expire, only the FIRST ready spot spawns, and
# others remain ready for the next frame. This prevents bursts.
# Timers clamp at 0 while the cap is full — they never go negative,
# so a spot that became due while capped waits at 0 instead of
# building up a negative backlog. The respawn interval after a GRAB
# is enforced by the reset-all in on_pickup_gone, not by the tick.
static func tick(delta: float, timers: Dictionary, active_spots: Dictionary, normal_active: int, spot_count: int, centre_kind_next: int) -> Array:
	var spawns: Array = []
	var centre := centre_kind_next
	var spawned_this_tick := false # ONE spawn per tick maximum
	
	for i in spot_count:
		if active_spots.has(i):
			continue
		
		# Unused spots start at RESPAWN_SECONDS, not 0.0: a 0.0 default
		# ticks negative from match start while the cap is full, so the
		# first respawn after a grab was instant.
		var t = maxf(0.0, float(timers.get(i, RESPAWN_SECONDS)) - delta)
		timers[i] = t
		
		# Only spawn if: timer expired, under cap, and haven't spawned this frame yet
		if t <= 0.0 and normal_active < MAX_ACTIVE and not spawned_this_tick:
			timers[i] = RESPAWN_SECONDS
			spawns.append([i, kind_for_spot(i, centre)])
			if i == CENTRE_SPOT:
				centre = centre_next_after(centre)
			normal_active += 1
			spawned_this_tick = true # Block any other spawn this frame
	
	return [spawns, centre]
