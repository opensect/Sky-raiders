class_name ReconnectConfig
extends Resource

## Phase 5: Reconnection configuration resource.
##
## Stores reconnection settings that can be configured per-room or globally.
## Can be saved/loaded from config files or adjusted at runtime.

## Reconnection window (seconds) - how long after disconnect a reconnection is accepted
@export var reconnect_window: float = 20.0

## Maximum reconnection attempts per session
@export var max_reconnect_attempts: int = 5

## Whether to enable reconnection at all
@export var reconnection_enabled: bool = true

## Whether to restore ready state in lobby after reconnection
@export var restore_ready_state: bool = false

## Whether to show disconnected players as ghosts in-game
@export var show_disconnected_players: bool = true

## Opacity of disconnected player visuals (0.0 - 1.0)
@export var disconnected_player_opacity: float = 0.5

## Whether disconnected players can be attacked
@export var disconnected_invulnerable: bool = true

## Whether to automatically despawn after expiration
@export var auto_despawn_expired: bool = true

## Debug logging level (0=off, 1=errors, 2=warnings, 3=info, 4=verbose)
@export var debug_log_level: int = 2

## Token hash algorithm ("sha256", "sha512")
@export var token_hash_algorithm: String = "sha256"

## Token entropy bytes (16-64)
@export var token_entropy_bytes: int = 32

## State capture interval (seconds) - how often to snapshot player state
@export var state_capture_interval: float = 0.5

## Whether to persist tokens across app restarts (requires filesystem access)
@export var persist_tokens: bool = false

## Token expiration beyond reconnect window (seconds) - for security
@export var token_absolute_expiry: float = 300.0


## ============================================================================
## VALIDATION AND DEFAULTS
## ============================================================================

func validate() -> bool:
	"""Validate configuration values and clamp to safe ranges."""
	
	var valid := true
	
	# Reconnect window: 5s to 300s (5 minutes)
	if reconnect_window < 5.0 or reconnect_window > 300.0:
		push_warning("ReconnectConfig: reconnect_window %.1f out of range, clamping to 5-300s" % reconnect_window)
		reconnect_window = clampf(reconnect_window, 5.0, 300.0)
		valid = false
	
	# Max attempts: 1 to 10
	if max_reconnect_attempts < 1 or max_reconnect_attempts > 10:
		push_warning("ReconnectConfig: max_reconnect_attempts %d out of range, clamping to 1-10" % max_reconnect_attempts)
		max_reconnect_attempts = clampi(max_reconnect_attempts, 1, 10)
		valid = false
	
	# Opacity: 0.0 to 1.0
	if disconnected_player_opacity < 0.0 or disconnected_player_opacity > 1.0:
		push_warning("ReconnectConfig: disconnected_player_opacity %.2f out of range, clamping to 0-1" % disconnected_player_opacity)
		disconnected_player_opacity = clampf(disconnected_player_opacity, 0.0, 1.0)
		valid = false
	
	# Token entropy: 16 to 64 bytes
	if token_entropy_bytes < 16 or token_entropy_bytes > 64:
		push_warning("ReconnectConfig: token_entropy_bytes %d out of range, clamping to 16-64" % token_entropy_bytes)
		token_entropy_bytes = clampi(token_entropy_bytes, 16, 64)
		valid = false
	
	# State capture interval: 0.1s to 5.0s
	if state_capture_interval < 0.1 or state_capture_interval > 5.0:
		push_warning("ReconnectConfig: state_capture_interval %.2f out of range, clamping to 0.1-5.0s" % state_capture_interval)
		state_capture_interval = clampf(state_capture_interval, 0.1, 5.0)
		valid = false
	
	# Token expiry must be >= reconnect_window
	if token_absolute_expiry < reconnect_window:
		push_warning("ReconnectConfig: token_absolute_expiry %.1f < reconnect_window %.1f, adjusting" % [token_absolute_expiry, reconnect_window])
		token_absolute_expiry = reconnect_window
		valid = false
	
	# Hash algorithm must be supported
	if not token_hash_algorithm in ["sha256", "sha512"]:
		push_warning("ReconnectConfig: unsupported hash algorithm '%s', falling back to sha256" % token_hash_algorithm)
		token_hash_algorithm = "sha256"
		valid = false
	
	return valid


static func create_default() -> ReconnectConfig:
	"""Create a configuration with default values."""
	var config := ReconnectConfig.new()
	config.reconnect_window = 20.0
	config.max_reconnect_attempts = 5
	config.reconnection_enabled = true
	config.restore_ready_state = false
	config.show_disconnected_players = true
	config.disconnected_player_opacity = 0.5
	config.disconnected_invulnerable = true
	config.auto_despawn_expired = true
	config.debug_log_level = 2
	config.token_hash_algorithm = "sha256"
	config.token_entropy_bytes = 32
	config.state_capture_interval = 0.5
	config.persist_tokens = false
	config.token_absolute_expiry = 300.0
	return config


static func create_quick_reconnect() -> ReconnectConfig:
	"""Preset: Quick reconnection (short window, good Wi-Fi)."""
	var config := create_default()
	config.reconnect_window = 10.0
	config.max_reconnect_attempts = 3
	config.state_capture_interval = 0.25
	return config


static func create_stable_network() -> ReconnectConfig:
	"""Preset: Stable network (medium window, balanced)."""
	var config := create_default()
	config.reconnect_window = 30.0
	config.max_reconnect_attempts = 5
	config.state_capture_interval = 0.5
	return config


static func create_unstable_network() -> ReconnectConfig:
	"""Preset: Unstable network (long window, many retries)."""
	var config := create_default()
	config.reconnect_window = 60.0
	config.max_reconnect_attempts = 10
	config.state_capture_interval = 1.0
	return config


static func create_development() -> ReconnectConfig:
	"""Preset: Development (long window, verbose logging)."""
	var config := create_default()
	config.reconnect_window = 120.0
	config.max_reconnect_attempts = 10
	config.debug_log_level = 4  # Verbose
	config.state_capture_interval = 1.0
	return config


## ============================================================================
## SERIALIZATION
## ============================================================================

func to_dict() -> Dictionary:
	"""Serialize configuration to dictionary for saving."""
	return {
		"reconnect_window": reconnect_window,
		"max_reconnect_attempts": max_reconnect_attempts,
		"reconnection_enabled": reconnection_enabled,
		"restore_ready_state": restore_ready_state,
		"show_disconnected_players": show_disconnected_players,
		"disconnected_player_opacity": disconnected_player_opacity,
		"disconnected_invulnerable": disconnected_invulnerable,
		"auto_despawn_expired": auto_despawn_expired,
		"debug_log_level": debug_log_level,
		"token_hash_algorithm": token_hash_algorithm,
		"token_entropy_bytes": token_entropy_bytes,
		"state_capture_interval": state_capture_interval,
		"persist_tokens": persist_tokens,
		"token_absolute_expiry": token_absolute_expiry,
	}


static func from_dict(data: Dictionary) -> ReconnectConfig:
	"""Deserialize configuration from dictionary."""
	var config := ReconnectConfig.new()
	config.reconnect_window = float(data.get("reconnect_window", 20.0))
	config.max_reconnect_attempts = int(data.get("max_reconnect_attempts", 5))
	config.reconnection_enabled = bool(data.get("reconnection_enabled", true))
	config.restore_ready_state = bool(data.get("restore_ready_state", false))
	config.show_disconnected_players = bool(data.get("show_disconnected_players", true))
	config.disconnected_player_opacity = float(data.get("disconnected_player_opacity", 0.5))
	config.disconnected_invulnerable = bool(data.get("disconnected_invulnerable", true))
	config.auto_despawn_expired = bool(data.get("auto_despawn_expired", true))
	config.debug_log_level = int(data.get("debug_log_level", 2))
	config.token_hash_algorithm = str(data.get("token_hash_algorithm", "sha256"))
	config.token_entropy_bytes = int(data.get("token_entropy_bytes", 32))
	config.state_capture_interval = float(data.get("state_capture_interval", 0.5))
	config.persist_tokens = bool(data.get("persist_tokens", false))
	config.token_absolute_expiry = float(data.get("token_absolute_expiry", 300.0))
	config.validate()
	return config


func save_to_file(path: String) -> Error:
	"""Save configuration to file."""
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("ReconnectConfig: Failed to open file for writing: %s" % path)
		return FileAccess.get_open_error()
	
	var json := JSON.stringify(to_dict(), "\t")
	file.store_string(json)
	file.close()
	
	print("ReconnectConfig: Saved to %s" % path)
	return OK


static func load_from_file(path: String) -> ReconnectConfig:
	"""Load configuration from file."""
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("ReconnectConfig: File not found, using defaults: %s" % path)
		return create_default()
	
	var json_text := file.get_as_text()
	file.close()
	
	var json := JSON.new()
	var error := json.parse(json_text)
	
	if error != OK:
		push_error("ReconnectConfig: JSON parse error at line %d: %s" % [json.get_error_line(), json.get_error_message()])
		return create_default()
	
	var data: Variant = json.data
	if not data is Dictionary:
		push_error("ReconnectConfig: Invalid JSON structure")
		return create_default()
	
	print("ReconnectConfig: Loaded from %s" % path)
	return from_dict(data)


## ============================================================================
## DEBUG LOGGING HELPERS
## ============================================================================

func log_error(message: String) -> void:
	if debug_log_level >= 1:
		push_error("[ReconnectConfig] ERROR: %s" % message)


func log_warning(message: String) -> void:
	if debug_log_level >= 2:
		push_warning("[ReconnectConfig] WARNING: %s" % message)


func log_info(message: String) -> void:
	if debug_log_level >= 3:
		print("[ReconnectConfig] INFO: %s" % message)


func log_verbose(message: String) -> void:
	if debug_log_level >= 4:
		print("[ReconnectConfig] VERBOSE: %s" % message)


## ============================================================================
## USAGE EXAMPLES
## ============================================================================

## Example 1: Use default configuration
"""
var config := ReconnectConfig.create_default()
var reconnect_mgr := ReconnectManager.new(self, config)
"""

## Example 2: Use preset for unstable networks
"""
var config := ReconnectConfig.create_unstable_network()
var reconnect_mgr := ReconnectManager.new(self, config)
"""

## Example 3: Custom configuration
"""
var config := ReconnectConfig.new()
config.reconnect_window = 45.0
config.max_reconnect_attempts = 7
config.disconnected_invulnerable = false  # Allow attacking disconnected players
config.validate()

var reconnect_mgr := ReconnectManager.new(self, config)
"""

## Example 4: Save and load from file
"""
# Save
var config := ReconnectConfig.create_stable_network()
config.save_to_file("user://reconnect_settings.json")

# Load
var loaded_config := ReconnectConfig.load_from_file("user://reconnect_settings.json")
var reconnect_mgr := ReconnectManager.new(self, loaded_config)
"""

## Example 5: Per-room configuration
"""
# In lobby settings
func _on_create_room_pressed():
    var config := ReconnectConfig.create_default()
    
    # Adjust based on room settings
    if GameData.room_private:
        config.reconnect_window = 60.0  # Longer for private matches
    else:
        config.reconnect_window = 20.0  # Shorter for public
    
    GameData.reconnect_config = config
"""
