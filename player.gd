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

var is_crouching: bool = false
var is_sprinting: bool = false
var stamina: float = STAMINA_MAX

var is_ads: bool = false
var is_firing: bool = false
var fire_timer: float = 0.0
var flash_timer: float = 0.0
var recoil: float = 0.0

var gun_node: Node3D = null
var muzzle_flash: MeshInstance3D = null
var muzzle_light: OmniLight3D = null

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
	_add_simple_gun()
	_add_muzzle_flash()


func _add_simple_gun() -> void:
	var gun := Node3D.new()
	gun.name = "Gun"
	gun.position = Vector3(0.35, 0.15, -0.4)
	add_child(gun)
	gun_node = gun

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

	# Iron sights — lined up when ADS zooms in
	var rear := MeshInstance3D.new()
	var rear_mesh := BoxMesh.new()
	rear_mesh.size = Vector3(0.09, 0.05, 0.04)
	rear.mesh = rear_mesh
	rear.material_override = mat
	rear.position = Vector3(0, 0.11, 0.12)
	gun.add_child(rear)

	var front := MeshInstance3D.new()
	var front_mesh := BoxMesh.new()
	front_mesh.size = Vector3(0.04, 0.07, 0.04)
	front.mesh = front_mesh
	front.material_override = mat
	front.position = Vector3(0, 0.12, -0.52)
	gun.add_child(front)


func _add_muzzle_flash() -> void:
	if gun_node == null:
		return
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
	muzzle_flash.position = Vector3(0, 0.02, -0.72)
	muzzle_flash.visible = false
	gun_node.add_child(muzzle_flash)

	muzzle_light = OmniLight3D.new()
	muzzle_light.light_color = Color(1.0, 0.75, 0.3)
	muzzle_light.light_energy = 3.0
	muzzle_light.omni_range = 4.0
	muzzle_light.position = muzzle_flash.position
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
	if muzzle_flash != null:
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
