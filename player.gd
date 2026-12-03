extends CharacterBody3D

## Movement: walk/sprint/crouch + jump + stamina.

const WALK_SPEED: float = 4.0
const SPRINT_SPEED: float = 7.0
const CROUCH_SPEED: float = 2.2
const ACCELERATION: float = 14.0
const GRAVITY: float = 18.0
const JUMP_VELOCITY: float = 7.5

const STAMINA_MAX: float = 100.0
const STAMINA_DRAIN: float = 22.0
const STAMINA_REGEN: float = 18.0

var is_crouching: bool = false
var is_sprinting: bool = false
var stamina: float = STAMINA_MAX

@onready var joystick: Control = get_node_or_null("../HUD/UI/VirtualJoystick")
@onready var camera_rig: Node3D = get_node_or_null("../CameraRig")


func _ready() -> void:
	var hero_res = load("res://assets/models/blocky_01_hero.glb")
	if hero_res != null:
		var hero = hero_res.instantiate()
		hero.name = "HeroModel"
		hero.position = Vector3(0, -0.9, 0)
		hero.rotation.y = PI
		add_child(hero)
		_add_simple_gun()


func _add_simple_gun() -> void:
	var gun := Node3D.new()
	gun.name = "Gun"
	gun.position = Vector3(0.35, 0.15, -0.4)
	add_child(gun)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.15, 0.15, 0.15, 1)

	# Body (receiver)
	var body := MeshInstance3D.new()
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(0.12, 0.18, 0.55)
	body.mesh = body_mesh
	body.material_override = mat
	body.position = Vector3(0, 0, 0)
	gun.add_child(body)

	# Barrel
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

	# Magazine
	var mag := MeshInstance3D.new()
	var mag_mesh := BoxMesh.new()
	mag_mesh.size = Vector3(0.1, 0.25, 0.15)
	mag.mesh = mag_mesh
	var mag_mat := StandardMaterial3D.new()
	mag_mat.albedo_color = Color(0.25, 0.18, 0.1, 1)
	mag.material_override = mag_mat
	mag.position = Vector3(0, -0.18, 0.05)
	gun.add_child(mag)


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
	if value and stamina <= 0.0:
		is_sprinting = false
		return
	is_sprinting = value


func do_jump() -> void:
	if is_on_floor() and not is_crouching:
		velocity.y = JUMP_VELOCITY


func _physics_process(delta: float) -> void:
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

	# Auto-run: sprint toggled ON, not crouching, no joystick => move forward (camera dir)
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
	elif is_sprinting and direction.length_squared() > 0.01:
		speed = SPRINT_SPEED
		sprinting_now = true
	elif is_sprinting and input_vector.length_squared() < 0.01:
		# auto-run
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
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SHIFT:
			if stamina > 0.0:
				is_sprinting = true
		if event.keycode == KEY_CTRL:
			is_crouching = not is_crouching
			set_crouch(is_crouching)
	if event is InputEventKey and not event.pressed:
		if event.keycode == KEY_SHIFT:
			is_sprinting = false
