extends Control

const WeaponCatalog = preload("res://weapon_catalog.gd")

@onready var player: Node = get_node_or_null("../../Player")
@onready var camera_rig: Node = get_node_or_null("../../CameraRig")
@onready var stamina_bar: ProgressBar = get_node_or_null("StaminaBar")
@onready var crosshair: Label = get_node_or_null("Crosshair")
@onready var weapon_menu: Control = get_node_or_null("WeaponMenu") as Control
@onready var weapon_list: VBoxContainer = get_node_or_null("WeaponMenu/Panel/VBox/Scroll/WeaponList") as VBoxContainer
@onready var weapon_scroll: ScrollContainer = get_node_or_null("WeaponMenu/Panel/VBox/Scroll") as ScrollContainer
@onready var current_weapon_label: Label = get_node_or_null("CurrentWeapon") as Label
@onready var ammo_label: Label = get_node_or_null("Ammo") as Label

var _weapon_menu_built: bool = false
var _scroll_drag_active: bool = false
var _scroll_drag_y: float = 0.0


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

	var guns_btn := get_node_or_null("BtnGuns")
	if guns_btn != null and guns_btn is BaseButton:
		guns_btn.pressed.connect(toggle_weapon_menu)
	var reload_btn := get_node_or_null("BtnReload")
	if reload_btn != null and reload_btn is BaseButton:
		reload_btn.pressed.connect(_on_reload)
	var close_btn := get_node_or_null("WeaponMenu/Panel/VBox/BtnClose")
	if close_btn != null and close_btn is BaseButton:
		close_btn.pressed.connect(close_weapon_menu)
	if weapon_menu != null:
		weapon_menu.visible = false
	if weapon_scroll != null:
		weapon_scroll.gui_input.connect(_on_weapon_scroll_gui_input)
	_build_weapon_menu()


func _process(_delta: float) -> void:
	if stamina_bar != null and player != null and "stamina" in player:
		stamina_bar.value = player.stamina
	if current_weapon_label != null and player != null and "weapon_name" in player:
		current_weapon_label.text = "WEAPON: " + str(player.weapon_name).to_upper()
	if ammo_label != null and player != null and player.has_method("get_status_text"):
		ammo_label.text = "AMMO: " + str(player.call("get_status_text"))
	if crosshair != null and player != null and "is_ads" in player:
		if player.is_ads:
			crosshair.text = "·"
			crosshair.add_theme_color_override("font_color", Color(1, 0.3, 0.3, 0.95))
			crosshair.add_theme_font_size_override("font_size", 44)
		else:
			crosshair.text = "+"
			crosshair.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
			crosshair.add_theme_font_size_override("font_size", 32)


func toggle_weapon_menu() -> void:
	if weapon_menu == null:
		return
	weapon_menu.visible = not weapon_menu.visible
	_set_menu_mode(weapon_menu.visible)
	if weapon_menu.visible and weapon_scroll != null:
		weapon_scroll.scroll_vertical = 0


func close_weapon_menu() -> void:
	if weapon_menu != null:
		weapon_menu.visible = false
	_set_menu_mode(false)


func _set_menu_mode(open: bool) -> void:
	# Prevent camera-look drag from fighting menu scroll.
	if camera_rig != null and camera_rig.has_method("set_input_enabled"):
		camera_rig.call("set_input_enabled", not open)
	# Release fire/ads so they don't stick while interacting with the menu.
	if open and player != null:
		if player.has_method("end_fire"):
			player.end_fire()
		if player.has_method("set_ads"):
			player.set_ads(false)


func _build_weapon_menu() -> void:
	if _weapon_menu_built or weapon_list == null:
		return
	_weapon_menu_built = true
	var scroll := weapon_list.get_parent() as ScrollContainer
	if scroll != null:
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.follow_focus = true
		scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	var last_category := ""
	for entry in WeaponCatalog.get_weapons():
		var category := str(entry.get("category", ""))
		var weapon_id := str(entry.get("id", ""))
		var display_name := str(entry.get("name", weapon_id))
		if category != last_category:
			last_category = category
			var heading := Label.new()
			heading.text = category.to_upper()
			heading.add_theme_color_override("font_color", Color(0.55, 0.85, 1.0, 1.0))
			heading.add_theme_font_size_override("font_size", 18)
			heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
			weapon_list.add_child(heading)
		var button := Button.new()
		button.text = display_name
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0, 56)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 20)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_on_weapon_selected.bind(weapon_id))
		weapon_list.add_child(button)


func _on_weapon_selected(weapon_id: String) -> void:
	if player != null and player.has_method("apply_weapon"):
		player.call("apply_weapon", weapon_id)
	close_weapon_menu()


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


func _on_reload() -> void:
	if player != null and player.has_method("reload"):
		player.reload()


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

func _on_weapon_scroll_gui_input(event: InputEvent) -> void:
	if weapon_scroll == null:
		return
	if event is InputEventScreenDrag:
		weapon_scroll.scroll_vertical -= int(event.relative.y)
		accept_event()
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		weapon_scroll.scroll_vertical -= int(event.relative.y)
		accept_event()
	elif event is InputEventPanGesture:
		weapon_scroll.scroll_vertical += int(event.delta.y * 24.0)
		accept_event()
