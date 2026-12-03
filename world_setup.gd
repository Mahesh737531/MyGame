extends Node3D

func _ready() -> void:
	var zres = load("res://assets/models/blocky_09_zombie.glb")
	if zres == null:
		return
	var z = zres.instantiate()
	z.name = "ZombiePreview"
	z.position = Vector3(-4, -0.9, -3)
	add_child(z)
