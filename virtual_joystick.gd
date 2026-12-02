extends Control

## Fixed joystick at bottom-left. Activates when a new touch begins in the left half of the screen
## (or begins on this control). Knob offset is from fixed base center, clamped to radius.

@export var deadzone: float = 0.15

var _active_id: int = -1
var _origin: Vector2 = Vector2.ZERO
var _vector: Vector2 = Vector2.ZERO
var _center: Vector2 = Vector2.ZERO
var _radius: float = 80.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process_unhandled_input(true)
	_recalculate()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED or what == NOTIFICATION_ENTER_TREE:
		call_deferred("_recalculate")


func _recalculate() -> void:
	_center = size * 0.5
	_radius = minf(size.x, size.y) * 0.36
	queue_redraw()


func get_vector() -> Vector2:
	return _vector


func _unhandled_input(event: InputEvent) -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var half_w := vp.get_visible_rect().size.x * 0.5

	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed:
			if _active_id != -1:
				return
			# Activate if touch began in left half OR on this control
			var in_left := e.position.x <= half_w
			var on_control := get_global_rect().has_point(e.position)
			if not in_left and not on_control:
				return
			_active_id = e.index
			_origin = _base_global_center()
			_update_from_global(e.position)
			get_viewport().set_input_as_handled()
		else:
			if e.index == _active_id:
				_release()
				get_viewport().set_input_as_handled()

	elif event is InputEventScreenDrag:
		var e := event as InputEventScreenDrag
		if e.index == _active_id:
			_update_from_global(e.position)
			get_viewport().set_input_as_handled()

	elif event is InputEventMouseButton:
		var e := event as InputEventMouseButton
		if e.button_index != MOUSE_BUTTON_LEFT:
			return
		if e.pressed:
			if _active_id != -1:
				return
			var gpos := e.global_position
			var in_left := gpos.x <= half_w
			var on_control := _is_point_over_joystick(gpos)
			if not in_left and not on_control:
				return
			_active_id = -2
			_origin = _base_global_center()
			_update_from_global(gpos)
			get_viewport().set_input_as_handled()
		else:
			if _active_id == -2:
				_release()
				get_viewport().set_input_as_handled()

	elif event is InputEventMouseMotion:
		if _active_id == -2:
			_update_from_global((event as InputEventMouseMotion).global_position)
			get_viewport().set_input_as_handled()


func _is_point_over_joystick(gpos: Vector2) -> bool:
	return get_global_rect().has_point(gpos)


func _base_global_center() -> Vector2:
	return global_position + _center


func _release() -> void:
	_active_id = -1
	_vector = Vector2.ZERO
	queue_redraw()


func _update_from_global(global_pos: Vector2) -> void:
	var offset := global_pos - _origin
	if offset.length() > _radius:
		offset = offset.limit_length(_radius)
	_vector = offset / _radius
	if _vector.length() < deadzone:
		_vector = Vector2.ZERO
	queue_redraw()


func _draw() -> void:
	# Base circle
	draw_circle(_center, _radius, Color(1, 1, 1, 0.13))
	draw_circle(_center, 4.0, Color(1, 1, 1, 0.4))
	# Knob
	draw_circle(_center + _vector * _radius, 28.0, Color(1, 0.65, 0.18, 0.9))
