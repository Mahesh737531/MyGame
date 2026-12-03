extends Control

@onready var player: Node = get_node_or_null("../../Player")
@onready var stamina_bar: ProgressBar = get_node_or_null("StaminaBar")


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


func _process(_delta: float) -> void:
	if stamina_bar != null and player != null and "stamina" in player:
		stamina_bar.value = player.stamina


func _on_jump() -> void:
	if player != null and player.has_method("do_jump"):
		player.do_jump()


func _on_sprint_toggled(pressed: bool) -> void:
	if player != null and player.has_method("set_sprint"):
		player.set_sprint(pressed)


func _on_crouch_toggled(pressed: bool) -> void:
	if player != null and player.has_method("set_crouch"):
		player.set_crouch(pressed)
