extends CharacterBody3D

## STEP 1: WASD (editor) + virtual joystick (phone) movement.
## Gravity + ground collision + smooth rotation towards movement direction.

const SPEED: float = 5.5
const ACCELERATION: float = 14.0
const GRAVITY: float = 18.0

@onready var joystick: Control = get_node_or_null("../HUD/UI/VirtualJoystick")


func _physics_process(delta: float) -> void:
	var input_vector := Vector2.ZERO

	if joystick != null and joystick.has_method("get_vector"):
		input_vector = joystick.call("get_vector")
	if input_vector.length_squared() < 0.001:
		input_vector = Input.get_vector("move_left", "move_right", "move_up", "move_down")

	var direction := Vector3(input_vector.x, 0.0, input_vector.y)
	if direction.length() > 1.0:
		direction = direction.normalized()

	var target := direction * SPEED
	velocity.x = move_toward(velocity.x, target.x, ACCELERATION * delta)
	velocity.z = move_toward(velocity.z, target.z, ACCELERATION * delta)
	velocity.y -= GRAVITY * delta

	if direction.length_squared() > 0.01:
		var target_rotation := atan2(-direction.x, -direction.z)
		rotation.y = lerp_angle(rotation.y, target_rotation, 12.0 * delta)

	move_and_slide()
