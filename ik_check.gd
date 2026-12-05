extends Node

## Headless CI smoke test for the weapon rig:
##  - hero skeleton is found and all four arm bones resolve
##  - both arms solve onto the wrist targets on the weapon
##  - the muzzle flash sits on the real barrel tip (not below the gun)

func _ready() -> void:
	var failures: Array[String] = []
	var player_script = load("res://player.gd")
	if player_script == null:
		print("RIG_CHECK_FAIL: cannot load player.gd")
		get_tree().quit(1)
		return

	var player = player_script.new()
	add_child(player)
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().physics_frame

	print("=== RIG CHECK ===")
	print("weapon=", player.current_weapon_id, " ik_ready=", player.ik_ready, " ik_enabled=", player.ik_enabled, " arms=", player.ik_arms.size())
	print("muzzle_local=", player.muzzle_local_pos, " wrists R/L=", player.ik_right_wrist_local, player.ik_left_wrist_local)

	if not player.ik_ready:
		failures.append("ik_ready is false")
	if player.ik_arms.size() != 2:
		failures.append("expected 2 IK arms, got " + str(player.ik_arms.size()))

	var gun: Node3D = player.gun_node
	gun.force_update_transform()
	var skel: Skeleton3D = player.skeleton
	var skel_inv: Transform3D = skel.global_transform.affine_inverse()

	var bone_names: Array[String] = []
	for i in range(skel.get_bone_count()):
		bone_names.append(String(skel.get_bone_name(i)))
	print("bones=", bone_names)

	for arm in player.ik_arms:
		var side := String(arm["side"])
		var wrist_local: Vector3 = player.ik_right_wrist_local if side == "R" else player.ik_left_wrist_local
		var target_world: Vector3 = gun.global_transform * wrist_local
		var target_skel: Vector3 = skel_inv * target_world
		var hand := int(arm["hand"])
		var override: Transform3D = skel.get_bone_global_pose_override(hand)
		var effective: Transform3D = skel.get_bone_global_pose(hand)
		var rest_world: Vector3 = skel.global_transform * skel.get_bone_global_rest(hand).origin
		var err_override := override.origin.distance_to(target_skel)
		var err_effective := effective.origin.distance_to(target_skel)
		print("arm ", side,
			" bones(s/u/f/h)=", arm["shoulder"], "/", arm["upper"], "/", arm["fore"], "/", hand,
			" target_world=", target_world,
			" rest_world=", rest_world,
			" override_err=", err_override,
			" effective_err=", err_effective)
		if override.origin.distance_to(Vector3.ZERO) < 0.0001:
			failures.append("arm " + side + " has no hand override")
		if err_override > 0.01:
			failures.append("arm " + side + " override error " + str(err_override))
		# Info only for the first run: get_bone_global_pose may not reflect overrides.
		if err_effective > 0.03:
			print("WARN arm ", side, " effective pose differs from target by ", err_effective)

	print("flash_nodes=", player.flash_nodes.size())
	if player.flash_nodes.is_empty():
		failures.append("no model flash node")
	else:
		var flash: Node3D = player.flash_nodes[0]
		flash.force_update_transform()
		var muzzle_world: Vector3 = gun.global_transform * player.muzzle_local_pos
		var flash_world: Vector3 = flash.global_position
		var ferr := muzzle_world.distance_to(flash_world)
		print("muzzle_world=", muzzle_world, " flash_world=", flash_world, " err=", ferr)
		if ferr > 0.01:
			failures.append("flash not at muzzle: " + str(ferr))
		if player.muzzle_local_pos.y < 0.04:
			failures.append("muzzle too low (flash under gun) y=" + str(player.muzzle_local_pos.y))

	if failures.is_empty():
		print("RIG_CHECK_OK")
		get_tree().quit(0)
	else:
		print("RIG_CHECK_FAIL: ", failures)
		get_tree().quit(1)
