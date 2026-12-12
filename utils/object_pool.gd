class_name ObjectPool
extends RefCounted

## Phase 7: Generic object pooling system
##
## Reusable object pool for frequently spawned/despawned nodes.
## Prevents allocation churn for bullets, explosions, particles, etc.
##
## Usage:
##   var pool := ObjectPool.new(scene, parent, 32)
##   var obj = pool.obtain()
##   # ... use object ...
##   pool.release(obj)

var _scene: PackedScene
var _parent: Node
var _pool: Array = []
var _available: Array = []
var _active_objects: Dictionary = {} # Node -> bool
var _initial_size: int = 0
var _reset_callback: Callable # Optional reset function

# Statistics
var total_created: int = 0
var total_obtained: int = 0
var total_released: int = 0
var peak_active: int = 0
var overflow_allocations: int = 0


func _init(scene: PackedScene, parent: Node, initial_size: int = 32, reset_fn: Callable = Callable()) -> void:
	"""
	Create an object pool.
	
	Args:
		scene: PackedScene to instantiate
		parent: Parent node to add instances to
		initial_size: Number of pre-allocated instances
		reset_fn: Optional callable(node) to reset state before reuse
	"""
	_scene = scene
	_parent = parent
	_initial_size = initial_size
	_reset_callback = reset_fn
	
	# Pre-allocate pool
	_preallocate(initial_size)
	
	print("ObjectPool: Created pool for '%s' with %d pre-allocated instances" % [
		scene.resource_path.get_file(), initial_size
	])


func _preallocate(count: int) -> void:
	"""Pre-allocate pool instances."""
	for i in count:
		var obj = _scene.instantiate()
		obj.name = "pool_%d" % total_created
		total_created += 1
		
		# Mark as pooled if the node supports it
		if obj.has_method("set_pooled"):
			obj.set_pooled(true)
		elif "pooled" in obj:
			obj.pooled = true
		
		# Deactivate
		_deactivate_node(obj)
		
		# Add to parent and pool
		_parent.add_child(obj)
		_pool.append(obj)
		_available.append(obj)


## ============================================================================
## POOL OPERATIONS
## ============================================================================

func obtain() -> Node:
	"""Obtain an instance from the pool."""
	total_obtained += 1
	
	# Reuse from pool
	if not _available.is_empty():
		var obj: Node = _available.pop_back()
		_activate_node(obj)
		_active_objects[obj] = true
		
		# Track peak
		var active_count := _active_objects.size()
		peak_active = maxi(peak_active, active_count)
		
		return obj
	
	# Pool exhausted - allocate overflow instance
	overflow_allocations += 1
	var obj = _scene.instantiate()
	obj.name = "overflow_%d" % overflow_allocations
	
	# Mark as not pooled
	if obj.has_method("set_pooled"):
		obj.set_pooled(false)
	elif "pooled" in obj:
		obj.pooled = false
	
	_activate_node(obj)
	
	# Add to parent (temporary)
	_parent.add_child(obj)
	
	return obj


func release(obj: Node) -> void:
	"""Release an instance back to the pool."""
	if obj == null or not is_instance_valid(obj):
		return
	
	total_released += 1
	
	# Check if this is a pooled object
	var is_pooled := false
	if obj.has_method("is_pooled"):
		is_pooled = obj.is_pooled()
	elif "pooled" in obj:
		is_pooled = obj.pooled
	
	if not is_pooled:
		# Overflow object - just free it
		obj.queue_free()
		return
	
	# Deactivate and return to pool
	_deactivate_node(obj)
	
	# Reset state if callback provided
	if _reset_callback.is_valid():
		_reset_callback.call(obj)
	
	# Move to available list
	_active_objects.erase(obj)
	if not _available.has(obj):
		_available.append(obj)


func clear_active() -> void:
	"""Release all currently active objects."""
	var active_list := _active_objects.keys()
	for obj in active_list:
		release(obj)


## ============================================================================
## NODE LIFECYCLE
## ============================================================================

func _activate_node(node: Node) -> void:
	"""Activate a pooled node."""
	node.visible = true
	node.process_mode = Node.PROCESS_MODE_INHERIT
	
	# Enable physics if the node supports it
	if node.has_method("set_physics_process"):
		node.set_physics_process(true)
	
	# Call custom activation if available
	if node.has_method("on_pool_activate"):
		node.on_pool_activate()


func _deactivate_node(node: Node) -> void:
	"""Deactivate a pooled node."""
	node.visible = false
	node.process_mode = Node.PROCESS_MODE_DISABLED
	
	# Move off-screen
	if node is Node2D:
		(node as Node2D).position = Vector2(-10000, -10000)
	
	# Disable physics
	if node.has_method("set_physics_process"):
		node.set_physics_process(false)
	
	# Call custom deactivation if available
	if node.has_method("on_pool_deactivate"):
		node.on_pool_deactivate()


## ============================================================================
## STATISTICS
## ============================================================================

func get_stats() -> Dictionary:
	"""Get pool usage statistics."""
	return {
		"pool_size": _pool.size(),
		"available": _available.size(),
		"active": _active_objects.size(),
		"total_created": total_created,
		"total_obtained": total_obtained,
		"total_released": total_released,
		"peak_active": peak_active,
		"overflow_allocations": overflow_allocations,
		"reuse_rate": _calculate_reuse_rate(),
	}


func _calculate_reuse_rate() -> float:
	"""Calculate pool reuse efficiency."""
	if total_obtained == 0:
		return 0.0
	return 1.0 - (float(overflow_allocations) / float(total_obtained))


func print_stats() -> void:
	"""Print pool statistics."""
	var stats := get_stats()
	print("ObjectPool Statistics:")
	print("  Pool Size: %d" % stats["pool_size"])
	print("  Available: %d" % stats["available"])
	print("  Active: %d" % stats["active"])
	print("  Peak Active: %d" % stats["peak_active"])
	print("  Overflow Allocations: %d" % stats["overflow_allocations"])
	print("  Reuse Rate: %.1f%%" % (stats["reuse_rate"] * 100.0))


func is_pool_exhausted() -> bool:
	"""Check if pool is currently exhausted."""
	return _available.is_empty()


func get_active_count() -> int:
	"""Get number of currently active objects."""
	return _active_objects.size()


func get_available_count() -> int:
	"""Get number of available objects."""
	return _available.size()


## ============================================================================
## POOL MANAGEMENT
## ============================================================================

func grow(additional: int) -> void:
	"""Grow the pool by adding more pre-allocated instances."""
	print("ObjectPool: Growing pool by %d instances" % additional)
	_preallocate(additional)


func shrink(target_size: int) -> void:
	"""Shrink the pool to target size (removes available instances only)."""
	var to_remove := _available.size() - target_size
	if to_remove <= 0:
		return
	
	print("ObjectPool: Shrinking pool by %d instances" % to_remove)
	
	for i in to_remove:
		if _available.is_empty():
			break
		var obj: Node = _available.pop_back()
		_pool.erase(obj)
		obj.queue_free()


func cleanup() -> void:
	"""Clean up all pooled instances."""
	print("ObjectPool: Cleaning up %d instances" % _pool.size())
	
	for obj in _pool:
		if is_instance_valid(obj):
			obj.queue_free()
	
	_pool.clear()
	_available.clear()
	_active_objects.clear()


## ============================================================================
## ADVANCED POOL OPERATIONS
## ============================================================================

func warm_up(count: int = 0) -> void:
	"""
	Warm up the pool by obtaining and immediately releasing instances.
	Useful for avoiding first-frame allocation spikes.
	"""
	var warm_count := count if count > 0 else _initial_size
	warm_count = mini(warm_count, _available.size())
	
	var instances: Array = []
	for i in warm_count:
		instances.append(obtain())
	
	for inst in instances:
		release(inst)
	
	print("ObjectPool: Warmed up %d instances" % warm_count)


func reset_all_active() -> void:
	"""Reset all active objects using the reset callback."""
	if not _reset_callback.is_valid():
		return
	
	for obj in _active_objects.keys():
		if is_instance_valid(obj):
			_reset_callback.call(obj)


## ============================================================================
## POOLING HELPERS
## ============================================================================

static func create_explosion_pool(parent: Node, explosion_scene: PackedScene, size: int = 16) -> ObjectPool:
	"""Create a pool for explosion effects."""
	var reset_fn := func(node: Node) -> void:
		# Reset explosion state
		if node is GPUParticles2D:
			(node as GPUParticles2D).restart()
		elif node is CPUParticles2D:
			(node as CPUParticles2D).restart()
	
	return ObjectPool.new(explosion_scene, parent, size, reset_fn)


static func create_pickup_pool(parent: Node, pickup_scene: PackedScene, size: int = 24) -> ObjectPool:
	"""Create a pool for pickup items."""
	var reset_fn := func(node: Node) -> void:
		# Reset pickup state
		if node.has_method("reset_state"):
			node.reset_state()
	
	return ObjectPool.new(pickup_scene, parent, size, reset_fn)


static func create_fx_pool(parent: Node, fx_scene: PackedScene, size: int = 32) -> ObjectPool:
	"""Create a pool for visual effects."""
	var reset_fn := func(node: Node) -> void:
		# Reset FX state
		if node is AnimatedSprite2D:
			(node as AnimatedSprite2D).frame = 0
			(node as AnimatedSprite2D).play()
	
	return ObjectPool.new(fx_scene, parent, size, reset_fn)
