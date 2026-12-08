extends Node

## Headless CI smoke test for the whole GTA catalogue and the new hero rig:
##  - every model loads and gets a sensible fitted AABB
##  - firearms keep weapon.dat hold style, muzzle and *fwd * 0.8* barrel length
##  - two-handed weapons use both hands; pistols/melee keep the left arm relaxed
##  - the palm lands on the grip, the hand follows the barrel and fingers curl
##  - the muzzle flash/light sits exactly on the muzzle
##  - melee/thrown gear is gripped too, equipment does not drive the arms

const WeaponInfo = preload("res://weapon_info.gd")

# Representative weapons for the shoulder -> wrist reach report. Covers the
# longest rifles, the launchers, the minigun and a one-handed pistol.
const REACH_WEAPONS: Array[String] = [
	"ak47", "m4", "sniper", "shotgspa", "minigun", "rocketla",
	"colt45", "desert_eagle",
]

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

	await _check_reload_motion(player)
	if _failures.is_empty():
		print("RIG_CHECK_OK (", ids.size(), " weapons/equipment, ",
			WeaponInfo.get_firearms().size(), " firearms)")
		get_tree().quit(0)
	else:
		print("RIG_CHECK_FAIL: ", _failures)
		get_tree().quit(1)


## The support hand must leave the handguard and reach the magazine well while
## reloading, otherwise the reload animation looks like the gun reloads itself.
func _check_reload_motion(player) -> void:
	player.apply_weapon("ak47")
	player.ik_enabled = true
	player.hold_style = "two"
	var left := {}
	for arm in player.ik_arms:
		if String(arm["side"]) == "L":
			left = arm
	if left.is_empty():
		return
	var skel: Skeleton3D = player.skeleton
	var hand := int(left["hand"])
	player.is_reloading = true
	player.reload_timer = player.reload_time * 0.5
	# Wait for the IK to run with the reload weight at its peak.
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	skel.force_update_all_bone_transforms()
	var override: Transform3D = skel.get_bone_global_pose_override(hand)
	if override.origin.length() < 0.0001:
		_failures.append("reload: left hand has no override")
	else:
		var palm_local: Vector3 = left["palm_local"]
		var palm_world: Vector3 = skel.global_transform * (override * palm_local)
		var mag_world: Vector3 = player.gun_node.global_transform * player._mag_local
		var mag_err := palm_world.distance_to(mag_world)
		if mag_err > 0.12:
			_failures.append("reload: left palm " + str(mag_err) + " from magazine")
		print("reload hand->mag=", snappedf(mag_err, 0.001))
	# Same reach report, but with the support hand aimed at the magazine.
	player.report_arm_reach("reload-ak47")
	player.is_reloading = false
	player.reload_timer = 0.0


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
	var gun_forward: Vector3 = (skel_inv.basis * (gun.global_transform.basis * Vector3(0.0, 0.0, -1.0))).normalized()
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
		var grip_local: Vector3 = player.ik_right_grip_local if side == "R" else player.ik_left_grip_local
		if side == "R" and grip_local.length() > 0.001:
			_failures.append(wid + ": right grip is not the palm anchor " + str(grip_local))
		# The grip anchors already include the palm stand-off; adding another
		# lateral gap here is what used to push the weapon out of the hand.
		var palm_target_world: Vector3 = gun.global_transform * grip_local
		var palm_target_skel: Vector3 = skel_inv * palm_target_world
		var override: Transform3D = skel.get_bone_global_pose_override(hand)
		if override.origin.length() < 0.0001:
			_failures.append(wid + ": arm " + side + " has no hand override")
		# The weapon grip must end up at the palm centre, not at the wrist.
		var palm_local: Vector3 = arm["palm_local"]
		var palm_skel: Vector3 = override * palm_local
		var palm_err := palm_skel.distance_to(palm_target_skel)
		if palm_err > 0.025:
			_failures.append(wid + ": arm " + side + " palm err " + str(palm_err))
		# Fingers should run along the barrel and be curled around the grip.
		var hand_forward: Vector3 = override.basis.y.normalized()
		if hand_forward.dot(gun_forward) < 0.70:
			_failures.append(wid + ": arm " + side + " hand not aligned to barrel " + str(hand_forward.dot(gun_forward)))
		var curled := true
		for chain in arm["fingers"]:
			if bool(chain["thumb"]):
				continue
			var bones: Array = chain["bones"]
			if bones.is_empty():
				continue
			var last := int(bones[bones.size() - 1])
			var finger_dir: Vector3 = skel.get_bone_global_pose(last).basis.y.normalized()
			var chain_name := String(chain.get("name", ""))
			# On firearms the right index finger lies on the trigger instead of
			# wrapping the grip, so it is allowed to stay much straighter. It
			# still has to bend a little or it clips straight through the guard.
			if side == "R" and chain_name == "Index" and player._is_firearm(wid):
				if hand_forward.dot(finger_dir) > 0.97:
					curled = false
				continue
			if hand_forward.dot(finger_dir) > 0.85:
				curled = false
		if not curled:
			_failures.append(wid + ": arm " + side + " fingers are not curled")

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
	# Print real shoulder -> wrist distances for the tuned representative set so
	# the camera-local gun offsets can be adjusted from measured numbers.
	if wid in REACH_WEAPONS:
		player.report_pose_reach(wid)
