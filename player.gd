extends CharacterBody3D

## Movement: walk/sprint/crouch + jump. Camera-relative (PUBG style).

const WALK_SPEED: float = 4.0
const SPRINT_SPEED: float = 7.0
const CROUCH_SPEED: float = 2.2
const ACCELERATION: float = 14.0
const GRAVITY: float = 18.0
const JUMP_VELOCITY: float = 7.5

var is_crouching: bool = false
var is_sprinting: bool = false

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


func set_crouch(value: bool) -> void:
	is_crouching = value
	# Simple visual squash
	if has_node("HeroModel"):
		var hm := get_node("HeroModel")
		if is_crouching:
			hm.scale = Vector3(1.0, 0.6, 1.0)
		else:
			hm.scale = Vector3.ONE


func set_sprint(value: bool) -> void:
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
	var direction := (right * input_vector.x + forward * -input_vector.y)
	if direction.length() > 1.0:
		direction = direction.normalized()
	else:
		direction = direction.normalized() if direction.length_squared() > 0.0001 else Vector3.ZERO

	var speed: float = WALK_SPEED
	if is_crouching:
		speed = CROUCH_SPEED
	elif is_sprinting and direction.length_squared() > 0.01:
		speed = SPRINT_SPEED

	var target := direction * speed
	velocity.x = move_toward(velocity.x, target.x, ACCELERATION * delta)
	velocity.z = move_toward(velocity.z, target.z, ACCELERATION * delta)
	velocity.y -= GRAVITY * delta

	if direction.length_squared() > 0.01:
		var target_rotation := atan2(-direction.x, -direction.z)
		rotation.y = lerp_angle(rotation.y, target_rotation, 12.0 * delta)

	move_and_slide()

	# Desktop keyboard helpers
	if Input.is_action_just_pressed("ui_accept") or Input.is_key_pressed(KEY_SPACE):
		pass  # handled below
	if Input.is_physical_key_pressed(KEY_SHIFT):
		is_sprinting = true
	else:
		# only clear if not set by button (simple approach)
		pass

	if Input.is_action_just_pressed("jump"):
		do_jump()

	# Allow space for jump
	if Input.is_key_pressed(KEY_SPACE) and is_on_floor() and not is_crouching:
		# edge: avoid continuous jump; use just_pressed logic
		pass


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("jump"):
		do_jump()
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SHIFT:
			is_sprinting = true
		if event.keycode == KEY_CTRL:
			is_crouching = not is_crouching
	if event is InputEventKey and not event.pressed:
		if event.keycode == KEY_SHIFT:
			is_sprinting = false
