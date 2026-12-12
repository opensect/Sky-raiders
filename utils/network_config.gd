class_name NetworkConfig
extends RefCounted

# PHASE 2: Network synchronization configuration
# Centralized network parameters for movement synchronization

# ===== SNAPSHOT RATES =====
const SNAPSHOT_RATE_GOOD := 0.033 # 30 Hz - Good connection
const SNAPSHOT_RATE_MODERATE := 0.05 # 20 Hz - Moderate congestion
const SNAPSHOT_RATE_POOR := 0.067 # 15 Hz - Poor connection

# ===== INPUT PREDICTION =====
const MAX_PENDING_INPUTS := 90 # ~1.5s at 60 FPS
const INPUT_TIMEOUT := 2.0 # Seconds before input is considered lost

# ===== INTERPOLATION BUFFER =====
const INTERP_BUFFER_MIN := 0.08 # 80ms minimum buffer
const INTERP_BUFFER_MAX := 0.25 # 250ms maximum buffer
const INTERP_BUFFER_DEFAULT := 0.1 # 100ms starting buffer
const INTERP_ADJUST_RATE := 0.01 # 10ms per adjustment
const INTERP_ADJUST_INTERVAL := 0.5 # Adjust every 0.5s
const JITTER_EWMA_ALPHA := 0.1 # Exponential moving average smoothing

# ===== EXTRAPOLATION =====
const EXTRAP_MAX_TIME := 0.15 # Maximum 150ms extrapolation
const EXTRAP_GRACE_TIME := 0.033 # One snapshot interval grace

# ===== RECONCILIATION THRESHOLDS =====
const RECONCILE_THRESHOLD_SMALL := 2.0 # Ignore errors < 2px
const RECONCILE_THRESHOLD_MEDIUM := 50.0 # Smooth blend < 50px
const RECONCILE_THRESHOLD_LARGE := 300.0 # Hard snap > 300px
const RECONCILE_BLEND_SPEED := 60.0 # Base blend speed (px/s)
const RECONCILE_BLEND_FACTOR := 0.2 # Fraction of error per frame

# ===== SNAPSHOT BUFFER =====
const SNAPSHOT_BUFFER_MAX := 24 # Maximum snapshots to keep
const SNAPSHOT_BUFFER_MIN := 2 # Minimum for interpolation
const SNAPSHOT_AGE_MAX := 1.0 # Discard snapshots older than 1s

# ===== RESYNC DETECTION =====
const RESYNC_GAP_THRESHOLD := 0.5 # Resync after 500ms gap
const RESYNC_DISTANCE_THRESHOLD := 100.0 # Resync if >100px away on rejoin

# ===== PACKET VALIDATION =====
const MAX_SNAPSHOT_SIZE := 50 # Maximum dictionary keys
const MAX_POSITION_MAGNITUDE := 50000.0 # Sanity check for position
const MAX_VELOCITY_MAGNITUDE := 10000.0 # Sanity check for velocity
const MAX_INPUT_MAGNITUDE := 1.05 # Allow 5% over-travel on analog sticks

# ===== RATE LIMITING =====
const RATE_LIMIT_TOKENS := 8.0 # Token bucket capacity
const RATE_LIMIT_REFILL := 45.0 # Tokens per second

# ===== ADAPTIVE NETWORKING =====
const LOSS_THRESHOLD_MODERATE := 0.03 # 3% packet loss
const LOSS_THRESHOLD_POOR := 0.05 # 5% packet loss
const JITTER_THRESHOLD_MODERATE := 0.03 # 30ms jitter
const JITTER_THRESHOLD_POOR := 0.05 # 50ms jitter

# ===== MEASUREMENT WINDOWS =====
const STATS_WINDOW := 1.0 # 1 second window for UPS calculation
const LOSS_WINDOW := 10.0 # 10 second window for packet loss calculation

# ===== PRIORITY CHANNELS =====
# Channel 0: Reliable ordered (default) - Critical gameplay events
# Channel 1: Unreliable ordered - Movement snapshots
# Channel 2: Reliable unordered - One-off events (not used yet)
const CHANNEL_RELIABLE := 0
const CHANNEL_MOVEMENT := 1
const CHANNEL_EVENTS := 2
