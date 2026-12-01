extends Control

func _ready() -> void:
	print("Hello from Godot 4.7.2 on POCO 👋")

	# Chinni test: 1 second tarvata text marustundi
	await get_tree().create_timer(1.0).timeout
	var label: Label = get_node("Label")
	label.text = "Ready! 🎮"
