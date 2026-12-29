extends SceneTree

# Run with Godot's --headless --path . --script res://tests/test_bullet_pool_motion.gd
const Pool = preload("res://weapons/bullet_pool.gd")
const Bullet = preload("res://weapons/bullet.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var container := Node2D.new()
	root.add_child(container)
	var pool = Pool.new(Bullet, container, 1)
	var bullet = container.get_child(0)
	if bullet.is_physics_processing() or bullet.active:
		push_error("Unused bullet is processing")
		quit(1)
		return
	bullet = pool.obtain()
	bullet.setup(Vector2(100, 100), Vector2.RIGHT, 900.0, 12, 0, 1, false, 0.0, 1.4, 10)
	for i in 4:
		await physics_frame
	if not bullet.is_physics_processing() or bullet.position.x <= 100.0:
		push_error("Active bullet did not move")
		quit(1)
		return
	pool.release(bullet)
	if bullet.is_physics_processing() or bullet.visible or bullet.active:
		push_error("Released bullet is still active")
		quit(1)
		return
	var reused = pool.obtain()
	reused.setup(Vector2(200, 100), Vector2.LEFT, 900.0, 12, 0, 1, false, 0.0, 1.4, 20)
	for i in 4:
		await physics_frame
	if reused != bullet or reused.position.x >= 200.0:
		push_error("Reused bullet did not move")
		quit(1)
		return
	print("Bullet pool motion test passed")
	quit(0)
