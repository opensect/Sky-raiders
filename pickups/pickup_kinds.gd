class_name PickupKinds
extends RefCounted


# Single source of truth for pickup-kind data (SOLID: one place
# owns the kind tables). Before this, the same tables lived in
# three places — pickups/pickup.gd (KIND_LABEL / KIND_NAME /
# KIND_COLOR / SKYFALL_TEX), player/player_powerups.gd (PU_NAMES /
# TIMED_BOOST_KINDS / durations) and utils/game_assets.gd
# (SF_TEX_PU64, the same 6 textures preloaded a second time). A
# new kind used to need edits in all three files; now it needs one.
#
# Kinds: 1 SMG, 2 Shotgun, 3 Sniper, 4 Rocket Launcher, 5 Health
# (+50), 6 Grenades (+2); 8-13 Skyfall power-ups: 8 Shield 7 s,
# 9 Speed 8 s (x1.5), 10 Jetpack Boost 10 s, 11 Wind Blast,
# 12 Thunder Strike, 13 Invisibility 10 s (90%).


const LABELS := {1: "SMG", 2: "BOOM", 3: "SNIPER", 4: "ROCKET", 5: "+", 6: "G",
	8: "SHIELD", 9: "SPEED", 10: "JET", 11: "WIND", 12: "BOLT", 13: "GHOST"}
const NAMES := {
	1: "SMG", 2: "Shotgun", 3: "Sniper", 4: "Rocket Launcher",
	5: "Health +50", 6: "Grenades +2",
	8: "Shield", 9: "Speed Boost", 10: "Jetpack Boost",
	11: "Wind Blast", 12: "Thunder Strike", 13: "Invisibility",
}
const COLORS := {
	1: Color(1.0, 0.6, 0.2),
	2: Color(1.0, 0.5, 0.3),
	3: Color(0.5, 0.9, 1.0),
	4: Color(1.0, 0.3, 0.2),
	5: Color(0.3, 0.9, 0.4),
	6: Color(0.2, 0.6, 0.25),
	8: Color(0.3, 0.6, 1.0),
	9: Color(1.0, 0.85, 0.2),
	10: Color(0.6, 0.4, 1.0),
	11: Color(0.4, 0.85, 1.0),
	12: Color(1.0, 0.8, 0.2),
	13: Color(0.65, 0.4, 1.0),
}
# Timed kinds (8, 9, 10, 13): ONE active at a time; instant kinds
# (11 wind, 12 thunder) fire at once on tap.
const TIMED_KINDS: Array[int] = [8, 9, 10, 13]
# Active durations in seconds, by kind.
const DURATIONS := {8: 7.0, 9: 8.0, 10: 10.0, 13: 10.0}
const MAX_STORED := 3
const WEAPON_LIFETIME := 20.0
const POWERUP_LIFETIME := 30.0
const VALID_KINDS: Array[int] = [1, 2, 3, 4, 5, 6, 8, 9, 10, 11, 12, 13]

# Kind -> Skyfall picture, for kinds 8-13. Vijay's generated art
# in assets/powerups/ (512x512 transparent RGBA, scaled to 52 px
# in-world). Health Potion (03) and Double Damage (04) are NOT
# used and their files were deleted.
const SKYFALL_TEX := {
	8: preload("res://assets/powerups/shield.png"),
	9: preload("res://assets/powerups/speed_boost.png"),
	10: preload("res://assets/powerups/jetpack_boost.png"),
	11: preload("res://assets/powerups/wind_blast.png"),
	12: preload("res://assets/powerups/thunder_strike.png"),
	13: preload("res://assets/powerups/invisibility.png"),
}


static func kind_name(kind: int) -> String:
	return NAMES.get(kind, "?")


static func is_powerup(kind: int) -> bool:
	return kind >= 8 and kind <= 13


static func is_weapon(kind: int) -> bool:
	return kind >= 1 and kind <= 4
