extends Control

@onready var player: Node = get_node_or_null("../../Player")
@onready var camera_rig: Node = get_node_or_null("../../CameraRig")
@onready var stamina_bar: ProgressBar = get_node_or_null("StaminaBar")
@onready var crosshair: Label = get_node_or_null("Crosshair")


func _ready() -> void:
	var jump_btn := get_node_or_null("BtnJump")
	if jump_btn != null and jump_btn is BaseButton:
		jump_btn.pressed.connect(_on_jump)
	var sprint_btn := get_node_or_null("BtnSprint")
	if sprint_btn != null and sprint_btn is BaseButton:
		sprint_btn.toggled.connect(_on_sprint_toggled)
	var crouch_btn := get_node_or_null("BtnCrouch")
	if crouch_btn != null and crouch_btn is BaseButton:
		crouch_btn.toggled.connect(_on_crouch_toggled)

	var ads_btn := get_node_or_null("BtnADS")
	if ads_btn != null and ads_btn is BaseButton:
		ads_btn.button_down.connect(_on_ads_down)
		ads_btn.button_up.connect(_on_ads_up)
	var fire_btn := get_node_or_null("BtnFire")
	if fire_btn != null and fire_btn is BaseButton:
		fire_btn.keep_pressed_outside = true
		fire_btn.button_down.connect(_on_fire_down)
		fire_btn.button_up.connect(_on_fire_up)
		fire_btn.gui_input.connect(_on_fire_gui_input)


func _process(_delta: float) -> void:
	if stamina_bar != null and player != null and "stamina" in player:
		stamina_bar.value = player.stamina
	if crosshair != null and player != null and "is_ads" in player:
		if player.is_ads:
			crosshair.text = "·"
			crosshair.add_theme_color_override("font_color", Color(1, 0.3, 0.3, 0.95))
			crosshair.add_theme_font_size_override("font_size", 44)
		else:
			crosshair.text = "+"
			crosshair.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
			crosshair.add_theme_font_size_override("font_size", 32)


func _on_jump() -> void:
	if player != null and player.has_method("do_jump"):
		player.do_jump()


func _on_sprint_toggled(pressed: bool) -> void:
	if player != null and player.has_method("set_sprint"):
		player.set_sprint(pressed)


func _on_crouch_toggled(pressed: bool) -> void:
	if player != null and player.has_method("set_crouch"):
		player.set_crouch(pressed)


func _on_ads_down() -> void:
	if player != null and player.has_method("set_ads"):
		player.set_ads(true)


func _on_ads_up() -> void:
	if player != null and player.has_method("set_ads"):
		player.set_ads(false)


func _on_fire_down() -> void:
	if player != null and player.has_method("begin_fire"):
		player.begin_fire()


func _on_fire_up() -> void:
	if player != null and player.has_method("end_fire"):
		player.end_fire()


## PUBG-style: while holding FIRE, sliding the finger also aims the camera.
func _on_fire_gui_input(event: InputEvent) -> void:
	var mobile := OS.get_name() == "Android" or OS.get_name() == "iOS"
	if event is InputEventScreenDrag and mobile:
		_apply_look(event.relative)
	elif event is InputEventMouseMotion and not mobile and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_apply_look(event.relative)


func _apply_look(delta: Vector2) -> void:
	if camera_rig != null and camera_rig.has_method("add_look_delta"):
		camera_rig.call("add_look_delta", delta)
