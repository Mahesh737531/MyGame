extends Control

## Touch/mouse virtual joystick. get_vector() returns -1..1 on X and Y.
## Y = -1 means "up / forward" (matches Input.get_vector in Godot).

@export var deadzone: float = 0.12

var _active_id: int = -1
var _origin: Vector2 = Vector2.ZERO
var _vector: Vector2 = Vector2.ZERO
var _center: Vector2 = Vector2.ZERO
var _radius: float = 80.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_recalculate()


func _resized() -> void:
	_recalculate()


func _recalculate() -> void:
	_center = size * 0.5
	_radius = minf(size.x, size.y) * 0.36
	queue_redraw()


func get_vector() -> Vector2:
	return _vector


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed and _active_id == -1:
			_active_id = e.index
			_origin = e.position
			_vector = Vector2.ZERO
			queue_redraw()
		elif not e.pressed and e.index == _active_id:
			_release()

	elif event is InputEventScreenDrag:
		var e := event as InputEventScreenDrag
		if e.index == _active_id:
			_update(e.position)

	elif event is InputEventMouseButton:
		var e := event as InputEventMouseButton
		if e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed and _active_id == -1:
				_active_id = -2
				_origin = e.position
				_vector = Vector2.ZERO
				queue_redraw()
			else:
				_release()

	elif event is InputEventMouseMotion and _active_id == -2:
		_update(event.position)


func _release() -> void:
	_active_id = -1
	_vector = Vector2.ZERO
	_recalculate()
	queue_redraw()


func _update(pos: Vector2) -> void:
	var offset := pos - _origin
	if offset.length() > _radius:
		offset = offset.limit_length(_radius)
	_vector = offset / _radius
	if _vector.length() < deadzone:
		_vector = Vector2.ZERO
	queue_redraw()


func _draw() -> void:
	draw_circle(_center, _radius, Color(1, 1, 1, 0.13))
	draw_circle(_center, 4.0, Color(1, 1, 1, 0.4))
	draw_circle(_center + _vector * _radius, 28.0, Color(1, 0.65, 0.18, 0.9))
