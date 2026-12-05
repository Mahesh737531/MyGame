extends CharacterBody3D

## Movement: walk/sprint/crouch + jump + stamina.
## Aiming & shooting: hip-fire (spread, auto-fire) + ADS (zoom, tight spread).

signal shot_hit(collider: Object)

const WALK_SPEED: float = 4.0
const SPRINT_SPEED: float = 7.0
const CROUCH_SPEED: float = 2.2
const ADS_SPEED: float = 2.8
const ACCELERATION: float = 14.0
const GRAVITY: float = 18.0
const JUMP_VELOCITY: float = 7.5

const STAMINA_MAX: float = 100.0
const STAMINA_DRAIN: float = 22.0
const STAMINA_REGEN: float = 18.0

const FIRE_INTERVAL: float = 0.12
const SHOT_DAMAGE: int = 35
const RAY_LENGTH: float = 100.0
const HIP_SPREAD_DEG: float = 3.5
const ADS_SPREAD_DEG: float = 0.4

const NORMAL_FOV: float = 70.0
const ADS_FOV: float = 45.0

const DEFAULT_WEAPON: String = "ak47"
const WEAPON_ASSET_DIR: String = "res://assets/guns/"
const WEAPON_TARGET_LENGTH: float = 0.9

var current_weapon_id: String = ""
var weapon_name: String = ""

var is_crouching: bool = false
var is_sprinting: bool = false
var stamina: float = STAMINA_MAX

var is_ads: bool = false
var is_firing: bool = false
var fire_timer: float = 0.0
var flash_timer: float = 0.0
var recoil: float = 0.0

var gun_node: Node3D = null
var flash_nodes: Array[Node3D] = []
var muzzle_flash: MeshInstance3D = null
var muzzle_light: OmniLight3D = null
var muzzle_local_pos: Vector3 = Vector3(0, 0.02, -0.47)

@onready var joystick: Control = get_node_or_null("../HUD/UI/VirtualJoystick")
@onready var camera_rig: Node3D = get_node_or_null("../CameraRig")
@onready var camera: Camera3D = get_node_or_null("../CameraRig/SpringArm3D/Camera3D")


func _ready() -> void:
	add_to_group("player")
	var hero_res = load("res://assets/models/blocky_01_hero.glb")
	if hero_res != null:
		var hero = hero_res.instantiate()
		hero.name = "HeroModel"
		hero.position = Vector3(0, -0.9, 0)
		hero.rotation.y = PI
		add_child(hero)
	_ensure_gun_holder()
	apply_weapon(DEFAULT_WEAPON)


func _ensure_gun_holder() -> void:
	if gun_node != null and is_instance_valid(gun_node):
		return
	var gun := Node3D.new()
	gun.name = "Gun"
	gun.position = Vector3(0.35, 0.15, -0.4)
	add_child(gun)
	gun_node = gun


func apply_weapon(weapon_id: String) -> bool:
	_ensure_gun_holder()
	if gun_node == null:
		return false

	for child in gun_node.get_children():
		child.queue_free()
	flash_nodes.clear()
	muzzle_flash = null
	muzzle_light = null

	var weapon_res_path := WEAPON_ASSET_DIR + weapon_id + ".glb"
	var weapon_res = load(weapon_res_path)
	if weapon_res == null and weapon_id != DEFAULT_WEAPON:
		weapon_res_path = WEAPON_ASSET_DIR + DEFAULT_WEAPON + ".glb"
		weapon_res = load(weapon_res_path)
		weapon_id = DEFAULT_WEAPON

	var loaded_name := weapon_id
	if weapon_res != null:
		var weapon_inst = weapon_res.instantiate()
		weapon_inst.name = "WeaponModel"
		var holder := Node3D.new()
		holder.name = "WeaponHolder"
		gun_node.add_child(holder)
		holder.add_child(weapon_inst)
		var fit := _auto_fit_weapon(holder, weapon_inst)
		muzzle_local_pos = fit["muzzle"]
		_setup_model_flash(weapon_inst, gun_node, muzzle_local_pos)
		loaded_name = _weapon_display_name(weapon_id)
	else:
		_add_fallback_gun(gun_node)
		muzzle_local_pos = Vector3(0, 0.02, -0.72)
		loaded_name = "Fallback Gun"

	current_weapon_id = weapon_id
	weapon_name = loaded_name
	_add_muzzle_flash()
	print("Weapon equipped: ", weapon_name, " (", weapon_id, ")")
	return weapon_res != null


func _weapon_display_name(weapon_id: String) -> String:
	match weapon_id:
		"ak47":
			return "AK47"
		"m4":
			return "M4"
		"mp5lng":
			return "MP5 Long"
		"micro_uzi":
			return "Micro Uzi"
		"desert_eagle":
			return "Desert Eagle"
		"rocketla":
			return "Rocket Launcher"
		"sawnoff":
			return "Sawn-off Shotgun"
		"shotgspa":
			return "Combat Shotgun"
		"teargas":
			return "Tear Gas"
		"fire_ex":
			return "Fire Extinguisher"
		_:
			return weapon_id.replace("_", " ").capitalize()


func _auto_fit_weapon(holder: Node3D, weapon_inst: Node) -> Dictionary:
	# Compute world AABB, then re-parent transform so model is centered on holder,
	# scaled to a consistent target length, and oriented with its longest axis along -Z.
	var aabb := _calc_node_aabb_relative(weapon_inst, gun_node)
	if aabb.size == Vector3.ZERO:
		holder.scale = Vector3.ONE
		holder.position = Vector3.ZERO
		holder.rotation = Vector3.ZERO
		return {"muzzle": Vector3(0, 0.02, -0.45)}

	var size := aabb.size
	var longest_axis := 0
	var longest := size.x
	if size.y > longest:
		longest = size.y
		longest_axis = 1
	if size.z > longest:
		longest = size.z
		longest_axis = 2
	if longest <= 0.001:
		longest = 1.0

	# Orient the narrow/front end of the model toward -Z (Godot forward).
	var front_sign := _front_sign(weapon_inst, gun_node, longest_axis, aabb)
	var target_scale := WEAPON_TARGET_LENGTH / longest
	holder.scale = Vector3.ONE * target_scale
	if longest_axis == 0:
		holder.rotation = Vector3(0, front_sign * PI / 2.0, 0)
	elif longest_axis == 1:
		holder.rotation = Vector3(-front_sign * PI / 2.0, 0, 0)
	else:
		holder.rotation = Vector3(0, 0.0 if front_sign < 0.0 else PI, 0)

	# Recompute AABB after scale+rotation and center on holder.
	holder.force_update_transform()
	aabb = _calc_node_aabb_relative(weapon_inst, gun_node)
	var center := aabb.position + aabb.size * 0.5
	holder.position -= center

	holder.force_update_transform()
	aabb = _calc_node_aabb_relative(weapon_inst, gun_node)
	var muzzle_z := aabb.position.z
	var muzzle_y := aabb.position.y + aabb.size.y * 0.55
	# Keep muzzle slightly in front of the model's front face.
	return {"muzzle": Vector3(0, muzzle_y, muzzle_z - 0.02)}


func _calc_node_aabb_relative(node: Node, relative_to: Node3D, include_flash: bool = false) -> AABB:
	var found := false
	var result := AABB()
	var inv := relative_to.global_transform.affine_inverse()
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not include_flash and _is_flash_node(cur):
			continue
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				var aabb: AABB = (inv * mi.global_transform) * mi.mesh.get_aabb()
				if not found:
					result = aabb
					found = true
				else:
					result = result.merge(aabb)
		for child in cur.get_children():
			stack.append(child)
	return result if found else AABB(Vector3.ZERO, Vector3.ZERO)


func _front_sign(node: Node, relative_to: Node3D, axis: int, box: AABB) -> float:
	var mn := _axis_component(box.position, axis)
	var mx := mn + _axis_component(box.size, axis)
	var band := maxf((mx - mn) * 0.08, 0.01)
	var low_min: Array = [1e9, 1e9, 1e9]
	var low_max: Array = [-1e9, -1e9, -1e9]
	var high_min: Array = [1e9, 1e9, 1e9]
	var high_max: Array = [-1e9, -1e9, -1e9]
	var inv := relative_to.global_transform.affine_inverse()
	_scan_end_vertices(node, inv, axis, mn, mx, band, low_min, low_max, high_min, high_max)
	if low_max[0] < low_min[0] or high_max[0] < high_min[0]:
		return 1.0
	var axes: Array = [0, 1]
	if axis == 0:
		axes = [1, 2]
	elif axis == 1:
		axes = [0, 2]
	var low_area := maxf(0.000001, (low_max[axes[0]] - low_min[axes[0]]) * (low_max[axes[1]] - low_min[axes[1]]))
	var high_area := maxf(0.000001, (high_max[axes[0]] - high_min[axes[0]]) * (high_max[axes[1]] - high_min[axes[1]]))
	return 1.0 if high_area < low_area else -1.0


func _scan_end_vertices(node: Node, inv: Transform3D, axis: int, mn: float, mx: float, band: float, low_min: Array, low_max: Array, high_min: Array, high_max: Array) -> void:
	if _is_flash_node(node):
		return
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var xform := inv * mi.global_transform
			for v in mi.mesh.get_faces():
				var p: Vector3 = xform * v
				var a := _axis_component(p, axis)
				if a <= mn + band:
					_expand_bounds(low_min, low_max, p)
				if a >= mx - band:
					_expand_bounds(high_min, high_max, p)
	for child in node.get_children():
		_scan_end_vertices(child, inv, axis, mn, mx, band, low_min, low_max, high_min, high_max)


func _expand_bounds(mins: Array, maxs: Array, p: Vector3) -> void:
	for i in range(3):
		var value := _axis_component(p, i)
		if value < mins[i]:
			mins[i] = value
		if value > maxs[i]:
			maxs[i] = value


func _axis_component(v: Vector3, axis: int) -> float:
	match axis:
		0:
			return v.x
		1:
			return v.y
		_:
			return v.z


func _is_flash_node(node: Node) -> bool:
	var node_name := String(node.name).to_lower()
	if node_name.contains("gunflash") or node_name.contains("muzzle_flash") or node_name == "flash":
		return true
	if node is MeshInstance3D:
		var mesh_inst := node as MeshInstance3D
		if mesh_inst.mesh != null:
			for i in range(mesh_inst.mesh.get_surface_count()):
				var mat := mesh_inst.get_active_material(i)
				if mat != null and String(mat.resource_name).to_lower().contains("muzzle"):
					return true
	return false


func _find_flash_node(node: Node) -> Node3D:
	if node is Node3D and _is_flash_node(node):
		return node as Node3D
	for child in node.get_children():
		var found := _find_flash_node(child)
		if found != null:
			return found
	return null


func _center_flash_meshes(node: Node3D, offset: Vector3) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).position -= offset
		elif child is Node3D:
			_center_flash_meshes(child as Node3D, offset)


## The DFF exports keep the muzzle flash as a separate "gunflash" node, but the
## node transform is missing. Put its geometry at the real muzzle, shrink it to
## a sensible size, and leave it hidden until the weapon fires.
func _setup_model_flash(root: Node3D, gun: Node3D, muzzle: Vector3) -> void:
	flash_nodes.clear()
	var flash := _find_flash_node(root)
	if flash == null:
		return
	var parent := flash.get_parent() as Node3D
	if parent == null:
		return

	flash.rotation = Vector3.ZERO
	flash.scale = Vector3.ONE
	flash.position = Vector3.ZERO
	flash.force_update_transform()

	var body_box := _calc_node_aabb_relative(root, gun)
	var body_len := maxf(body_box.size.x, maxf(body_box.size.y, body_box.size.z))
	var flash_box := _calc_node_aabb_relative(flash, parent, true)
	if flash_box.size == Vector3.ZERO:
		return
	var center := flash_box.get_center()
	var flash_size := maxf(flash_box.size.x, maxf(flash_box.size.y, flash_box.size.z))

	# Move the geometry centre onto the node origin so recoil rotation stays at the muzzle.
	_center_flash_meshes(flash, center)

	var wanted := maxf(body_len * 0.30, 0.10)
	var flash_scale := clampf(wanted / maxf(flash_size, 0.001), 0.05, 3.0)
	var desired_global := gun.global_transform * muzzle
	flash.position = parent.global_transform.affine_inverse() * desired_global
	flash.scale = Vector3.ONE * flash_scale
	flash.rotation = Vector3.ZERO
	flash.visible = false
	flash_nodes.append(flash)


func _add_fallback_gun(gun: Node3D) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.15, 0.15, 0.15, 1)

	var body := MeshInstance3D.new()
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(0.12, 0.18, 0.55)
	body.mesh = body_mesh
	body.material_override = mat
	gun.add_child(body)

	var barrel := MeshInstance3D.new()
	var barrel_mesh := CylinderMesh.new()
	barrel_mesh.top_radius = 0.03
	barrel_mesh.bottom_radius = 0.03
	barrel_mesh.height = 0.5
	barrel.mesh = barrel_mesh
	barrel.material_override = mat
	barrel.rotation_degrees = Vector3(90, 0, 0)
	barrel.position = Vector3(0, 0.02, -0.45)
	gun.add_child(barrel)

	var mag := MeshInstance3D.new()
	var mag_mesh := BoxMesh.new()
	mag_mesh.size = Vector3(0.1, 0.25, 0.15)
	mag.mesh = mag_mesh
	var mag_mat := StandardMaterial3D.new()
	mag_mat.albedo_color = Color(0.25, 0.18, 0.1, 1)
	mag.material_override = mag_mat
	mag.position = Vector3(0, -0.18, 0.05)
	gun.add_child(mag)


func _add_muzzle_flash() -> void:
	if gun_node == null:
		return
	if muzzle_flash != null and is_instance_valid(muzzle_flash):
		muzzle_flash.queue_free()
	if muzzle_light != null and is_instance_valid(muzzle_light):
		muzzle_light.queue_free()
	muzzle_flash = null
	if flash_nodes.is_empty():
		muzzle_flash = MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.12
		sphere.height = 0.18
		muzzle_flash.mesh = sphere
		var flash_mat := StandardMaterial3D.new()
		flash_mat.albedo_color = Color(1.0, 0.8, 0.25, 1)
		flash_mat.emission = Color(1.0, 0.6, 0.1, 1)
		flash_mat.emission_energy_multiplier = 3.0
		muzzle_flash.material_override = flash_mat
		muzzle_flash.position = muzzle_local_pos
		muzzle_flash.visible = false
		gun_node.add_child(muzzle_flash)

	muzzle_light = OmniLight3D.new()
	muzzle_light.light_color = Color(1.0, 0.75, 0.3)
	muzzle_light.light_energy = 3.0
	muzzle_light.omni_range = 4.0
	muzzle_light.position = muzzle_local_pos
	muzzle_light.visible = false
	gun_node.add_child(muzzle_light)


func set_crouch(value: bool) -> void:
	is_crouching = value
	if is_crouching:
		is_sprinting = false
	if has_node("HeroModel"):
		var hm := get_node("HeroModel")
		if is_crouching:
			hm.scale = Vector3(1.0, 0.6, 1.0)
		else:
			hm.scale = Vector3.ONE


func set_sprint(value: bool) -> void:
	if value and (stamina <= 0.0 or is_ads or is_crouching):
		is_sprinting = false
		return
	is_sprinting = value


func do_jump() -> void:
	if is_on_floor() and not is_crouching:
		velocity.y = JUMP_VELOCITY


func set_ads(value: bool) -> void:
	is_ads = value
	if is_ads:
		is_sprinting = false
	if camera != null:
		camera.fov = ADS_FOV if is_ads else NORMAL_FOV


func begin_fire() -> void:
	is_firing = true
	do_shoot()


func end_fire() -> void:
	is_firing = false


func do_shoot() -> void:
	if fire_timer > 0.0 or camera == null:
		return
	fire_timer = FIRE_INTERVAL

	var basis := camera.global_transform.basis
	var dir := -basis.z
	var spread_deg := ADS_SPREAD_DEG if is_ads else HIP_SPREAD_DEG
	var spread := tan(deg_to_rad(spread_deg))
	var offset := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
	if offset.length() > 1.0:
		offset = offset.normalized()
	dir = (dir + basis.x * offset.x * spread + basis.y * offset.y * spread).normalized()

	var from := camera.global_position
	var to := from + dir * RAY_LENGTH
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [self]
	var result := get_world_3d().direct_space_state.intersect_ray(query)
	if result.is_empty():
		print("Shot: miss")
	else:
		var collider: Object = result.collider
		print("Shot hit: ", collider)
		shot_hit.emit(collider)
		var node := collider as Node
		if node != null and node.is_in_group("zombie") and node.has_method("take_damage"):
			node.call("take_damage", SHOT_DAMAGE)

	flash_timer = 0.045
	if not flash_nodes.is_empty():
		for flash in flash_nodes:
			if is_instance_valid(flash):
				flash.visible = true
				flash.rotation = Vector3(randf_range(-0.18, 0.18), randf_range(-0.18, 0.18), randf_range(0.0, TAU))
	elif muzzle_flash != null:
		muzzle_flash.visible = true
		muzzle_flash.rotation = Vector3(randf_range(-0.4, 0.4), randf_range(0.0, TAU), randf_range(-0.4, 0.4))
	if muzzle_light != null:
		muzzle_light.visible = true
	recoil = 0.06 if is_ads else 0.14


func _physics_process(delta: float) -> void:
	fire_timer = maxf(0.0, fire_timer - delta)
	if is_firing:
		do_shoot()

	if flash_timer > 0.0:
		flash_timer -= delta
		if flash_timer <= 0.0:
			if muzzle_flash != null:
				muzzle_flash.visible = false
			for flash in flash_nodes:
				if is_instance_valid(flash):
					flash.visible = false
					flash.rotation = Vector3.ZERO
			if muzzle_light != null:
				muzzle_light.visible = false

	recoil = move_toward(recoil, 0.0, 1.5 * delta)
	if gun_node != null:
		var gun_target := Vector3(0.0, -0.05, -0.28) if is_ads else Vector3(0.35, 0.15, -0.4)
		gun_node.position = gun_node.position.lerp(gun_target, 12.0 * delta)
		gun_node.rotation.x = -recoil

	if camera_rig != null:
		camera_rig.global_position = global_position + Vector3(0, 1.0, 0)

	var input_vector := Vector2.ZERO
	if joystick != null and joystick.has_method("get_vector"):
		input_vector = joystick.call("get_vector")
	if input_vector.length_squared() < 0.001:
		input_vector = Input.get_vector("move_left", "move_right", "move_up", "move_down")

	var cam_basis := Basis.IDENTITY
	if camera_rig != null:
		cam_basis = Basis(Vector3.UP, camera_rig.yaw)

	var forward := -cam_basis.z
	var right := cam_basis.x
	var direction := Vector3.ZERO

	if is_sprinting and not is_crouching and input_vector.length_squared() < 0.01:
		direction = Vector3(forward.x, 0, forward.z).normalized()
	else:
		direction = right * input_vector.x + forward * -input_vector.y
		if direction.length() > 1.0:
			direction = direction.normalized()
		elif direction.length_squared() > 0.0001:
			direction = direction.normalized()
		else:
			direction = Vector3.ZERO

	var speed: float = WALK_SPEED
	var sprinting_now := false
	if is_crouching:
		speed = CROUCH_SPEED
	elif is_ads:
		speed = ADS_SPEED
	elif is_sprinting and direction.length_squared() > 0.01:
		speed = SPRINT_SPEED
		sprinting_now = true
	elif is_sprinting and input_vector.length_squared() < 0.01:
		speed = SPRINT_SPEED
		sprinting_now = true

	if sprinting_now:
		stamina = maxf(0.0, stamina - STAMINA_DRAIN * delta)
		if stamina <= 0.0:
			is_sprinting = false
	else:
		stamina = minf(STAMINA_MAX, stamina + STAMINA_REGEN * delta)

	var target := direction * speed
	velocity.x = move_toward(velocity.x, target.x, ACCELERATION * delta)
	velocity.z = move_toward(velocity.z, target.z, ACCELERATION * delta)
	velocity.y -= GRAVITY * delta

	if direction.length_squared() > 0.01:
		var target_rotation := atan2(-direction.x, -direction.z)
		rotation.y = lerp_angle(rotation.y, target_rotation, 12.0 * delta)

	move_and_slide()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("jump"):
		do_jump()

	if event is InputEventKey and not event.echo:
		if event.keycode == KEY_SHIFT:
			if event.pressed:
				if stamina > 0.0:
					set_sprint(true)
			else:
				is_sprinting = false
		elif event.keycode == KEY_CTRL:
			if event.pressed:
				is_crouching = not is_crouching
				set_crouch(is_crouching)
		elif event.keycode == KEY_F:
			if event.pressed:
				begin_fire()
			else:
				end_fire()
		elif event.keycode == KEY_Q:
			set_ads(event.pressed)
		elif event.keycode == KEY_G and event.pressed:
			var hud := get_node_or_null("../HUD/UI")
			if hud != null and hud.has_method("toggle_weapon_menu"):
				hud.call("toggle_weapon_menu")

	# Mobile: screen taps must only control the camera — fire comes from the FIRE button.
	var mobile := OS.get_name() == "Android" or OS.get_name() == "iOS"
	if event is InputEventMouseButton and not mobile:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			set_ads(event.pressed)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				begin_fire()
			else:
				end_fire()
