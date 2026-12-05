extends Node

## Headless CI smoke test for the whole GTA catalogue and the new hero rig:
##  - every model loads and gets a sensible fitted AABB
##  - firearms keep weapon.dat hold style, muzzle and *fwd * 0.8* barrel length
##  - two-handed weapons use both hands; pistols/melee keep the left arm relaxed
##  - every wrist target is reachable and the hand bone lands on it
##  - the muzzle flash/light sits exactly on the muzzle
##  - melee/thrown gear is gripped too, equipment does not drive the arms

const WeaponInfo = preload("res://weapon_info.gd")

var _failures: Array[String] = []


func _ready() -> void:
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

	var ids: Array = WeaponInfo.get_all_ids()
	print("=== RIG CHECK (", ids.size(), " weapons/equipment) ===")
	print("default=", player.current_weapon_id, " hero=", player.hero_model,
		" skeleton=", player.skeleton, " anim=", player.anim_player,
		" ik_ready=", player.ik_ready, " arms=", player.ik_arms.size())
	if player.hero_model == null:
		_failures.append("hero model failed to load")
	if player.skeleton == null:
		_failures.append("hero skeleton missing")
	if player.anim_player == null:
		_failures.append("hero animation player missing")
	if not player.ik_ready:
		_failures.append("ik_ready is false")
	if player.ik_arms.size() != 2:
		_failures.append("expected 2 IK arms, got " + str(player.ik_arms.size()))

	for wid in ids:
		var loaded = player.apply_weapon(wid)
		if not loaded:
			_failures.append(wid + ": apply_weapon failed")
			continue
		# Let _physics_process run the IK on the new weapon.
		await get_tree().physics_frame
		await get_tree().physics_frame
		_check_weapon(player, wid)

	if _failures.is_empty():
		print("RIG_CHECK_OK (", ids.size(), " weapons/equipment, ",
			WeaponInfo.get_firearms().size(), " firearms)")
		get_tree().quit(0)
	else:
		print("RIG_CHECK_FAIL: ", _failures)
		get_tree().quit(1)


func _check_weapon(player, wid: String) -> void:
	var info: Dictionary = WeaponInfo.get_info(wid)
	var category := str(info.get("category", ""))
	var is_firearm := WeaponInfo.is_firearm(wid)
	var gun: Node3D = player.gun_node
	var skel: Skeleton3D = player.skeleton
	if gun == null or skel == null or player.weapon_holder == null:
		_failures.append(wid + ": missing gun/skeleton/holder")
		return
	if player.current_weapon_id != wid:
		_failures.append(wid + ": current_weapon_id mismatch")
	if str(player.weapon_name) != str(info.get("name", "")):
		_failures.append(wid + ": display name " + str(player.weapon_name))

	if is_firearm:
		var hold := str(info.get("hold", ""))
		if not player.ik_enabled:
			_failures.append(wid + ": ik_enabled is false")
		if player.hold_style != hold:
			_failures.append(wid + ": hold_style " + player.hold_style + " != " + hold)
	elif category == "Melee" or category == "Thrown":
		if not player.ik_enabled:
			_failures.append(wid + ": ik_enabled is false for " + category)
		if player.hold_style != "one":
			_failures.append(wid + ": " + category + " should be one-handed")
	else:
		if player.ik_enabled:
			_failures.append(wid + ": equipment should not drive IK")

	gun.force_update_transform()
	skel.force_update_all_bone_transforms()
	var skel_inv: Transform3D = skel.global_transform.affine_inverse()

	var box: AABB = player.fitted_box
	if box.size == Vector3.ZERO:
		_failures.append(wid + ": empty fitted AABB")
		return
	if is_firearm:
		var expected_len: float = float(info.get("fwd", 0.0)) * 0.8
		var len_err: float = absf(box.size.z - expected_len)
		# The muzzle mesh sits inside "gunflash" and is excluded from the body
		# AABB, so the measured length can be a few percent short (minigun ~3.4%).
		var len_tol: float = maxf(0.02, expected_len * 0.05)
		if len_err > len_tol:
			_failures.append(wid + ": fitted length " + str(box.size.z) + " vs " + str(expected_len))

	var muzzle: Vector3 = player.muzzle_local_pos
	var front_limit: float = box.position.z + box.size.z * 0.12
	var low_limit: float = box.position.y + box.size.y * 0.30
	if muzzle.z > front_limit:
		_failures.append(wid + ": muzzle not at front z=" + str(muzzle.z))
	if muzzle.y < low_limit:
		_failures.append(wid + ": muzzle too low y=" + str(muzzle.y))

	# Arms: right always, left only for two-handed weapons.
	var two_handed: bool = player.hold_style == "two"
	for arm in player.ik_arms:
		var side := String(arm["side"])
		var active: bool = bool(player.ik_enabled) and (side == "R" or two_handed)
		var hand := int(arm["hand"])
		var ef_pose: Transform3D = skel.get_bone_global_pose(hand)
		if not active:
			# The clear only zeroes the override amount, so the stored transform
			# can be stale. Compare the effective pose with the no-override pose.
			var relaxed: Transform3D = skel.get_bone_global_pose_no_override(hand)
			if ef_pose.origin.distance_to(relaxed.origin) > 0.001:
				_failures.append(wid + ": arm " + side + " should be relaxed")
			continue
		var wrist_local: Vector3 = player.ik_right_wrist_local if side == "R" else player.ik_left_wrist_local
		var target_world: Vector3 = gun.global_transform * wrist_local
		var target_skel: Vector3 = skel_inv * target_world
		var override: Transform3D = skel.get_bone_global_pose_override(hand)
		var err_override := override.origin.distance_to(target_skel)
		var err_effective := ef_pose.origin.distance_to(target_skel)
		if override.origin.length() < 0.0001:
			_failures.append(wid + ": arm " + side + " has no hand override")
		if err_override > 0.03:
			_failures.append(wid + ": arm " + side + " override err " + str(err_override))
		if err_effective > 0.03:
			_failures.append(wid + ": arm " + side + " effective err " + str(err_effective))

	# Flash: model gunflash node when present, procedural sphere otherwise.
	var muzzle_world: Vector3 = gun.global_transform * muzzle
	var flash_ok := false
	if not player.flash_nodes.is_empty():
		for flash in player.flash_nodes:
			if not is_instance_valid(flash):
				continue
			flash.force_update_transform()
			var ferr: float = flash.global_position.distance_to(muzzle_world)
			if ferr > 0.02:
				_failures.append(wid + ": model flash off muzzle " + str(ferr))
			else:
				flash_ok = true
	else:
		if player.muzzle_flash == null or not is_instance_valid(player.muzzle_flash):
			_failures.append(wid + ": no muzzle flash")
		else:
			player.muzzle_flash.force_update_transform()
			var ferr: float = player.muzzle_flash.global_position.distance_to(muzzle_world)
			if ferr > 0.02:
				_failures.append(wid + ": sphere flash off muzzle " + str(ferr))
			else:
				flash_ok = true
	if player.muzzle_light == null or not is_instance_valid(player.muzzle_light):
		_failures.append(wid + ": no muzzle light")
	else:
		player.muzzle_light.force_update_transform()
		if player.muzzle_light.global_position.distance_to(muzzle_world) > 0.02:
			_failures.append(wid + ": muzzle light off muzzle")

	var flash_kind := "FAIL"
	if flash_ok:
		flash_kind = "model" if not player.flash_nodes.is_empty() else "sphere"
	print(wid, " hold=", player.hold_style,
		" len=", snappedf(box.size.z, 0.001),
		" muzzle=", muzzle,
		" flash=", flash_kind)
