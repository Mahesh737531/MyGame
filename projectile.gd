extends Node3D

## GTA-style thrown / rocket projectile. Moves ballistically, bounces off
## geometry unless it is a contact explosive, then does area damage.

var velocity: Vector3 = Vector3.ZERO
var gravity: float = 9.8
var damage: int = 75
var blast_radius: float = 4.0
var fuse: float = 2.5
var explode_on_contact: bool = false
var color: Color = Color(0.8, 0.8, 0.8)
var shooter: Node = null

var _life: float = 0.0
var _dead: bool = false
var _visual: MeshInstance3D = null


func launch(pos: Vector3, vel: Vector3, settings: Dictionary, from: Node) -> void:
	global_position = pos
	velocity = vel
	gravity = float(settings.get("gravity", 9.8))
	damage = int(settings.get("damage", 75))
	blast_radius = float(settings.get("radius", 4.0))
	fuse = float(settings.get("fuse", 2.5))
	explode_on_contact = bool(settings.get("contact", false))
	color = settings.get("color", Color(0.8, 0.8, 0.8))
	shooter = from
	_build_visual()


func _build_visual() -> void:
	_visual = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.09
	sphere.height = 0.18
	_visual.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.6
	_visual.material_override = mat
	add_child(_visual)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	_life += delta
	if fuse > 0.0 and _life >= fuse:
		_explode()
		return

	velocity.y -= gravity * delta
	var motion := velocity * delta
	if motion.length_squared() <= 0.000001:
		return

	var from := global_position
	var to := from + motion
	var query := PhysicsRayQueryParameters3D.create(from, to)
	if shooter is CollisionObject3D:
		query.exclude = [(shooter as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		global_position = hit.get("position", to)
		var normal: Vector3 = hit.get("normal", Vector3.UP)
		if explode_on_contact:
			_explode()
			return
		velocity = velocity.bounce(normal) * 0.35
		if velocity.length() < 1.5:
			velocity = Vector3.ZERO
		return

	global_position = to
	if global_position.y <= 0.02:
		global_position.y = 0.02
		if explode_on_contact:
			_explode()
			return
		velocity.y = absf(velocity.y) * 0.35
		velocity.x *= 0.7
		velocity.z *= 0.7


func _explode() -> void:
	if _dead:
		return
	_dead = true
	var shape := SphereShape3D.new()
	shape.radius = maxf(blast_radius, 0.5)
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis.IDENTITY, global_position)
	if shooter is CollisionObject3D:
		params.exclude = [(shooter as CollisionObject3D).get_rid()]
	params.collide_with_bodies = true
	params.collide_with_areas = false
	var hits := get_world_3d().direct_space_state.intersect_shape(params, 32)
	var seen: Dictionary = {}
	for hit in hits:
		var node := hit.get("collider") as Node
		if node == null or seen.has(node):
			continue
		seen[node] = true
		if node.is_in_group("zombie") and node.has_method("take_damage"):
			node.call("take_damage", damage)
	_spawn_blast()
	queue_free()


func _spawn_blast() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 8.0
	light.omni_range = blast_radius * 1.5
	parent.add_child(light)
	light.global_position = global_position + Vector3(0, 0.5, 0)
	var tween := light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.35)
	tween.tween_callback(light.queue_free)
