extends CharacterBody3D

## PUBG-style: left joystick moves relative to camera yaw,
## right side only rotates camera (handled by camera_look.gd).

const SPEED: float = 5.5
const ACCELERATION: float = 14.0
const GRAVITY: float = 18.0

@onready var joystick: Control = get_node_or_null("../HUD/UI/VirtualJoystick")
@onready var camera_rig: Node3D = get_node_or_null("../CameraRig")


func _ready() -> void:
	var hero_res = load("res://assets/models/blocky_01_hero.glb")
	if hero_res != null:
		var hero = hero_res.instantiate()
		hero.name = "HeroModel"
		hero.position = Vector3(0, -0.9, 0)
		hero.rotation.y = PI  # model faces opposite; fix to face -Z
		add_child(hero)


func _physics_process(delta: float) -> void:
	if camera_rig != null:
		camera_rig.global_position = global_position + Vector3(0, 1.0, 0)

	var input_vector := Vector2.ZERO
	if joystick != null and joystick.has_method("get_vector"):
		input_vector = joystick.call("get_vector")
	if input_vector.length_squared() < 0.001:
		input_vector = Input.get_vector("move_left", "move_right", "move_up", "move_down")

	# Camera-relative movement (PUBG style)
	var cam_basis := Basis.IDENTITY
	if camera_rig != null:
		cam_basis = Basis(Vector3.UP, camera_rig.yaw)

	var forward := -cam_basis.z
	var right := cam_basis.x
	var direction := (right * input_vector.x + forward * -input_vector.y).normalized()

	var target := direction * SPEED
	velocity.x = move_toward(velocity.x, target.x, ACCELERATION * delta)
	velocity.z = move_toward(velocity.z, target.z, ACCELERATION * delta)
	velocity.y -= GRAVITY * delta

	if direction.length_squared() > 0.01:
		var target_rotation := atan2(-direction.x, -direction.z)
		rotation.y = lerp_angle(rotation.y, target_rotation, 12.0 * delta)

	move_and_slide()
