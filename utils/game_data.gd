class_name GameData
extends RefCounted

# Shared lobby / settings state passed from the menu to the game scene.
# No personal info is stored here - just a display name the player types.

const SAVE_PATH := "user://settings.cfg"
const BUILD_VERSION := "4.3" # LAN join handshake rejects incompatible builds.

static var player_name: String = "Player"
static var color_index: int = 0
static var map_id: int = 0
static var game_mode: int = 0 # 0 = Free-for-All, 1 = Team Deathmatch
static var solo_practice: bool = false # transient local sandbox; never saved or announced on LAN
static var kill_limit: int = 10
static var match_minutes: int = 5
static var sfx_volume: float = 0.8
static var music_volume: float = 0.5
static var music_enabled: bool = true # Phase 6: music on/off (settings)
static var sfx_enabled: bool = true # QA-128: SFX mute toggle (settings)
static var sensitivity: float = 1.0
static var show_fps: bool = false # Phase 4: FPS counter in the HUD
static var invert_aim: bool = false # Phase 4: flip the aim stick vertically
# Controller layout presets (which side the sticks / action buttons sit
# on). 0 = Default (move left, aim right), 1 = Left-handed (mirrored),
# 2 = Compact (sticks + buttons pulled inward/up). The HUD positions
# live in HudBuilder.CONTROLLER_LAYOUTS; touch routing swaps halves
# for Left-handed (game_touch.gd). Saved in settings.cfg like the
# other controls settings.
const LAYOUT_DEFAULT := 0
const LAYOUT_LEFT_HANDED := 1
const LAYOUT_COMPACT := 2
const LAYOUT_NAMES := ["Default", "Left-handed", "Compact"]
static var controller_layout: int = LAYOUT_DEFAULT
static var last_session_token: String = "" # Reconnection support


static func normalize_controller_layout(v: int) -> int:
	# An unknown / out-of-range layout (e.g. a hand-edited save file)
	# falls back to Default instead of breaking the HUD.
	if v < LAYOUT_DEFAULT or v >= LAYOUT_NAMES.size():
		return LAYOUT_DEFAULT
	return v
# v3.2: the FIRE button is gone (right stick aims and shoots), so its
# size/side settings are removed. Old save files carry the stale keys
# harmlessly - the loader never reads them any more.
static var host_ip: String = ""
static var portrait: int = 0
# Room settings (v2.4): configured when creating a room, shared with
# everyone in the lobby, and applied when the match starts.
static var room_name: String = "Room"
static var max_players: int = 8 # 2-12, set at room creation
static var friendly_fire: bool = false # Team Deathmatch only
static var room_private: bool = false
static var room_password: String = ""
static var last_host_ip: String = "" # prefilled after a disconnect, for reconnect
static var last_room_name: String = ""
# QA-078 (v3.6 phase 4): the player's team pick for team modes
# (0 RED / 1 BLUE / -1 auto). Per-room choice, not saved - a new
# room starts on auto. The menu writes it, the game reads it when
# spawning (see game.gd _do_spawn / _announce_ready).
static var team_pref: int = -1
# QA-078: lifetime stats, local only (no account, no server - they
# live in the same settings.cfg as the name/colour). Shown on the
# main-menu profile card; level is 1 + kills/50.
static var stat_matches: int = 0
static var stat_wins: int = 0
static var stat_kills: int = 0
static var stat_deaths: int = 0
# Full-flow check (--flow-test, v2.4): survives the scene change so
# the menu side can hand the check to the game side and back again.
# flow_phase: 0 = off, 1 = in the match, 2 = back at the menu.
static var flow_test: bool = false
static var flow_phase: int = 0
# Restart check (--restart-test, v3.5 QA-060): survives the scene
# changes so the menu side can hand the check to the game side and
# back again. restart_phase: 0 = off, 1 = first match, 2 = back at
# the menu after leaving match 1, 3 = second match, 4 = rematched
# (scene reloaded) match. Counts accumulate across the whole run so
# the final DONE line covers every phase.
static var restart_phase: int = 0
static var restart_passed: int = 0
static var restart_failed: int = 0

const PLAYER_COLORS: Array[Color] = [
	Color(0.95, 0.3, 0.25),
	Color(0.25, 0.55, 0.95),
	Color(0.3, 0.85, 0.4),
	Color(0.95, 0.8, 0.2),
	Color(0.75, 0.4, 0.9),
	Color(0.95, 0.5, 0.2),
]

const COLOR_NAMES: Array[String] = ["Red", "Blue", "Green", "Yellow", "Purple", "Orange"]
const MAP_NAMES: Array[String] = ["Ironfall", "Neon City", "Volcanic Cavern", "Pirate Island", "Skyfall"] # QA-095 (v3.7): 5 maps; QA-112 (v3.9): Skyfall added as a 6th map (vertical, 3600x10800); QA-145 (v4.1): map 1 Jungle Ruins replaced by Outpost (same Outpost TMX source as Ironfall); QA-146 (v4.2): Outpost DELETED, back to 5 maps
# v3.5 QA-059: one info line per map for the lobby map cards -
# real size (from game.gd MAPS) + platform count. Kept here (not
# in game.gd) because the menu scene builds the cards and game.gd
# has no class_name to read its MAPS from.
# QA-095 (v3.7): counts are the REAL platform counts (the old
# list undercounted Jungle/Neon/Volcanic/Pirate).
const MAP_CARD_INFO: Array[String] = [
	"3200 × 1400 • 23 platforms",
	"3400 × 1800 • 16 platforms",
	"3000 × 1500 • 21 platforms",
	"3000 × 1500 • 16 platforms",
	"3400 × 10800 • 6 levels",
]
const MODE_NAMES: Array[String] = ["Free-for-All", "Team Deathmatch", "Survival", "Last Man Standing", "Capture the Flag"] # QA-112 (v3.9): mode 4 CTF is BACK, but ONLY on the Skyfall map (see _ctf_available in main.gd / game.gd) - it stays removed everywhere else (QA-107 v3.8)
# Music attribution (Phase 6, CC BY 4.0 - must appear in-game, settings/credits).
# Exact text from gen_assets_v3/music/LICENCE.md.
const MUSIC_CREDITS := "\"At Rest\" Kevin MacLeod (incompetech.com)\n\"Five Armies\" Kevin MacLeod (incompetech.com)\nLicensed under Creative Commons: By Attribution 4.0 License\nhttp://creativecommons.org/licenses/by/4.0/"
const MUSIC_CREDITS_SHORT := "Music: \"At Rest\" + \"Five Armies\" - Kevin MacLeod (incompetech.com), CC BY 4.0"
# Role ids (Skyfall only, QA-112 v3.9): 0 Attacker, 1 Defender, 2 Sniper,
# 3 Support. Roles are DYNAMIC labels only - no fixed classes, no
# gameplay effect; they show as icons in the lobby/HUD/scoreboard.
# The local player's pick lives in `role` and syncs through the
# lobby player data dict ("role" key) like color/team.
const ROLE_NAMES: Array[String] = ["Attacker", "Defender", "Sniper", "Support"]
const SKYFALL_MAP_ID: int = 4 # Skyfall is map index 4 (5th map); QA-146: was 5 before the Outpost deletion
const CTF_CAPTURE_LIMIT: int = 3 # QA-112 (v3.9): full flag captures to win - 3 captures x 3 pts = 9 points
const CTF_POINTS_LIMIT: int = 9 # QA-114 (v3.9): first to 9 points wins (full capture 3 pts, relay bank 1 pt)
const CTF_CAPTURE_POINTS: int = 3 # QA-114 (v3.9): carrying the flag all the way to your base
const CTF_RELAY_POINTS: int = 1 # QA-114 (v3.9): banking the flag at a relay station (levels 4 / 7)
const SF_CHECKPOINT_LEVELS: Array[int] = [0, 2, 3, 4, 5, 6] # Base plus one safe CTF respawn shelf per climb stage.
static var role: int = 0 # local player's Skyfall role (0 Attacker)
# (round-based: one life per round, last alive wins the round, first
# to the round limit wins the match), 3 Last Man Standing (one life
# for the whole match, last alive wins; no respawns), 4 Capture the
# Flag - SKYFALL ONLY (QA-112 v3.9): vertical CTF, flags at the summit,
# carry to your own base. On any other map mode 4 falls back to FFA.
# (QA-107 v3.8: mode 4 was removed at the user's request - see BUGS.md.
# It is back only for Skyfall; the ids above are unchanged.)


static func player_color() -> Color:
	return PLAYER_COLORS[clampi(color_index, 0, PLAYER_COLORS.size() - 1)]


# QA-078: level from lifetime kills - 1 + one level per 50 kills.
# Pure function, tested by --menu-net-test.
static func level_for_kills(kills: int) -> int:
	return 1 + maxi(kills, 0) / 50


# QA-078: kills into the current level (0-49), for the profile
# progress line ("12 / 50 kills to level 3").
static func kills_into_level(kills: int) -> int:
	return maxi(kills, 0) % 50


# QA-078: record one finished match for the local player only.
# Called once per match from the game scene's end screen.
static func record_match(kills: int, deaths: int, won: bool) -> void:
	stat_matches += 1
	if won:
		stat_wins += 1
	stat_kills += maxi(kills, 0)
	stat_deaths += maxi(deaths, 0)
	save_settings()


# QA-078: the LAN-local room code. "FRAG-" + 4 digits derived from
# the host IP + room name, so two rooms on the same Wi-Fi almost
# never share a code and a friend can join by typing the code
# instead of the IP (the join screen looks the code up in the
# discovered-room list - no server, no account). Pure function,
# tested by --menu-net-test.
static func room_code(ip: String, room_name: String) -> String:
	var h := 0
	for c in (ip + "|" + room_name).to_utf8_buffer():
		h = (h * 31 + int(c)) % 100000
	return "FRAG-%04d" % (h % 10000)


static func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("player", "name", player_name)
	cfg.set_value("player", "color", color_index)
	cfg.set_value("player", "portrait", portrait)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "music_enabled", music_enabled)
	cfg.set_value("audio", "sfx_enabled", sfx_enabled)
	cfg.set_value("controls", "sensitivity", sensitivity)
	cfg.set_value("controls", "show_fps", show_fps)
	cfg.set_value("controls", "invert_aim", invert_aim)
	cfg.set_value("controls", "controller_layout", controller_layout)
	cfg.set_value("stats", "matches", stat_matches)
	cfg.set_value("stats", "wins", stat_wins)
	cfg.set_value("stats", "kills", stat_kills)
	cfg.set_value("stats", "deaths", stat_deaths)
	cfg.save(SAVE_PATH)


static func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	player_name = str(cfg.get_value("player", "name", player_name))
	color_index = int(cfg.get_value("player", "color", color_index))
	portrait = int(cfg.get_value("player", "portrait", portrait))
	sfx_volume = float(cfg.get_value("audio", "sfx", sfx_volume))
	music_volume = float(cfg.get_value("audio", "music", music_volume))
	music_enabled = bool(cfg.get_value("audio", "music_enabled", music_enabled))
	sfx_enabled = bool(cfg.get_value("audio", "sfx_enabled", sfx_enabled))
	sensitivity = float(cfg.get_value("controls", "sensitivity", sensitivity))
	show_fps = bool(cfg.get_value("controls", "show_fps", show_fps))
	invert_aim = bool(cfg.get_value("controls", "invert_aim", invert_aim))
	controller_layout = normalize_controller_layout(int(cfg.get_value("controls", "controller_layout", controller_layout)))
	stat_matches = int(cfg.get_value("stats", "matches", stat_matches))
	stat_wins = int(cfg.get_value("stats", "wins", stat_wins))
	stat_kills = int(cfg.get_value("stats", "kills", stat_kills))
	stat_deaths = int(cfg.get_value("stats", "deaths", stat_deaths))


# Phase 4 - map vote tally (pure function, tested by --features-test).
# votes: peer id -> voted map id. candidates: the 2-3 maps on the
# ballot. default_map: the host's pick, used when nobody voted or on
# a tie (the earliest candidate wins ties, so the host's pick - always
# candidates[0] - wins a tie).
static func tally_map_vote(votes: Dictionary, candidates: Array, default_map: int) -> int:
	if candidates.is_empty():
		return default_map
	var counts := {}
	for c in candidates:
		counts[int(c)] = 0
	for id in votes.keys():
		var v := int(votes[id])
		if counts.has(v):
			counts[v] = int(counts[v]) + 1
	var best_map: int = int(candidates[0])
	var best_count: int = -1
	for c in candidates:
		var n := int(counts[int(c)])
		if n > best_count:
			best_count = n
			best_map = int(c)
	if best_count <= 0:
		return default_map
	return best_map


# Phase 4 - end-of-match stat math (pure function, tested by
# --features-test). kd is kills/deaths (deaths 0 counts as kills/1 so
# a flawless match reads as the kill count, never infinity).
# accuracy is hits/shots as a 0-100 percentage, capped at 100.
static func compute_stats(kills: int, deaths: int, shots: int, hits: int) -> Dictionary:
	var kd := float(kills) / float(maxi(deaths, 1))
	var acc := 0.0
	if shots > 0:
		acc = clampf(float(hits) / float(shots) * 100.0, 0.0, 100.0)
	return {"kd": kd, "accuracy": acc}
