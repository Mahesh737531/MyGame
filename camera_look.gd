extends Node3D

## PUBG-style camera rig. Drag on the RIGHT half to orbit (yaw + pitch).
## Left half is reserved for the movement joystick.

@export var sensitivity: float = 0.004
# Look-down limit only. The shoulder/Chest collapse blend enters the frustum at
# about -0.97 rad (measured from the headless camera in CI), which shows the
# broken black shoulder blobs at the old -1.2 limit. -0.85 keeps a ~0.12 rad
# margin. max_pitch (look-up) is intentionally unchanged.
@export var min_pitch: float = -0.85
@export var max_pitch: float = 1.2

var yaw: float = 0.0
var pitch: float = 0.0
var _active_id: int = -1
var _last_pos: Vector2 = Vector2.ZERO


func _ready() -> void:
	rotation = Vector3(pitch, yaw, 0)


func add_look_delta(delta: Vector2) -> void:
	yaw -= delta.x * sensitivity
	pitch = clampf(pitch - delta.y * sensitivity, min_pitch, max_pitch)
	rotation = Vector3(pitch, yaw, 0)


var input_enabled: bool = true


func set_input_enabled(enabled: bool) -> void:
	input_enabled = enabled
	if not enabled:
		_active_id = -1


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var half_w := vp.get_visible_rect().size.x * 0.5

	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed:
			if _active_id != -1:
				return
			if e.position.x <= half_w:
				return
			_active_id = e.index
			_last_pos = e.position
			get_viewport().set_input_as_handled()
		else:
			if e.index == _active_id:
				_active_id = -1
				get_viewport().set_input_as_handled()

	elif event is InputEventScreenDrag:
		var e := event as InputEventScreenDrag
		if e.index == _active_id:
			var delta := e.position - _last_pos
			yaw -= delta.x * sensitivity
			pitch = clampf(pitch - delta.y * sensitivity, min_pitch, max_pitch)
			_last_pos = e.position
			rotation = Vector3(pitch, yaw, 0)
			get_viewport().set_input_as_handled()

	elif event is InputEventMouseButton:
		var e := event as InputEventMouseButton
		if e.button_index != MOUSE_BUTTON_LEFT:
			return
		if e.pressed:
			if e.global_position.x <= half_w:
				return
			_active_id = -2
			_last_pos = e.global_position
			get_viewport().set_input_as_handled()
		else:
			if _active_id == -2:
				_active_id = -1
				get_viewport().set_input_as_handled()

	elif event is InputEventMouseMotion and _active_id == -2:
		var delta := (event as InputEventMouseMotion).global_position - _last_pos
		yaw -= delta.x * sensitivity
		pitch = clampf(pitch - delta.y * sensitivity, min_pitch, max_pitch)
		_last_pos = (event as InputEventMouseMotion).global_position
		rotation = Vector3(pitch, yaw, 0)
		get_viewport().set_input_as_handled()
