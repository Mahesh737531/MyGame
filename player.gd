extends CharacterBody3D

## Movement: walk/sprint/crouch + jump + stamina.
## Aiming & shooting: hip-fire (spread, auto-fire) + ADS (zoom, tight spread).

signal shot_hit(collider: Object)

const WeaponInfo = preload("res://weapon_info.gd")

const WALK_SPEED: float = 4.0
const SPRINT_SPEED: float = 7.0
const CROUCH_SPEED: float = 2.2
const ADS_SPEED: float = 2.8
const ACCELERATION: float = 14.0
const GRAVITY: float = 18.0
const JUMP_VELOCITY: float = 7.5

const STAMINA_MAX: float = 100.0
const STAMINA_DRAIN: float = 22.0
const STAMINA_REGEN: float = 18.0

const FIRE_INTERVAL: float = 0.12
const SHOT_DAMAGE: int = 35
const RAY_LENGTH: float = 100.0
const HIP_SPREAD_DEG: float = 3.5
const ADS_SPREAD_DEG: float = 0.4

const NORMAL_FOV: float = 70.0
const ADS_FOV: float = 45.0

const DEFAULT_WEAPON: String = "ak47"
const WEAPON_ASSET_DIR: String = "res://assets/guns/"
const HERO_MODEL_PATH: String = "res://assets/models/player.glb"
const HERO_FALLBACK_PATH: String = "res://assets/models/blocky_01_hero.glb"
# GTA weapons are authored at real-world metre scale; 0.8 keeps rifles ~0.87 m
# and pistols ~0.20 m instead of stretching every model to the same length.
const WEAPON_WORLD_SCALE: float = 0.8
# Half the hand thickness: the palm centre sits this far outside the weapon
# surface, so the grip is *inside* the fingers instead of inside the palm.
const GRIP_HAND_GAP: float = 0.014

# The gun node is the right palm anchor, not the middle of the weapon. These
# positions therefore move the hand, and the barrel follows forward from it.
# The gun is a child of Camera3D, so these are CAMERA-LOCAL offsets and the
# weapon turns with the view. Values are tuned against the printed shoulder ->
# wrist reach report (upper+forearm ~0.42m from the shoulder).
const HIP_GUN_POS: Vector3 = Vector3(0.175, -0.27, -0.33)
const ADS_GUN_POS: Vector3 = Vector3(0.05, -0.16, -0.27)
# Sprint stays close to the hip pose, only 3 cm lower. The weapon is pitched up
# 12 deg (inside the requested 10-15 deg range) so the muzzle clears the ground
# without the old 31.5 deg left yaw / roll that crossed the arms into the camera.
# HIP_GUN_POS and ADS_GUN_POS are deliberately left untouched.
const SPRINT_GUN_POS: Vector3 = Vector3(0.175, -0.30, -0.33)
const SPRINT_GUN_PITCH: float = 12.0 * PI / 180.0
# Headless rigs (CI) have no CameraRig, so a stand-in camera is created at the
# same head offset player.gd gives the real one.
const HEADLESS_CAMERA_POS: Vector3 = Vector3(0.0, 0.65, -0.1)

# First-person torso hide: collapse the torso/head/leg bones with a tiny pose
# scale so Swat_Body's torso vertices shrink to a point. The arm bones are fully
# driven by global pose overrides from the hand IK, so the collapsed parents do
# not scale the arms and the hands/gun stay visible.
const TORSO_HIDE_SCALE: float = 0.001
const TORSO_HIDE_BONES: Array[String] = [
	"Hips", "Abdomen", "Torso", "Chest", "Neck", "Head",
	"UpperLeg.L", "LowerLeg.L", "Foot.L", "PT.L",
	"UpperLeg.R", "LowerLeg.R", "Foot.R", "PT.R",
]

# Fraction of the weapon length measured forward from the stock/rear end.
# The right hand goes on the pistol grip, the left hand on the handguard.
# Values were measured from the actual GTA meshes (see _grip_anchor).
const RIGHT_GRIP_FRAC := {
	"ak47": 0.29, "chromegun": 0.27, "colt45": 0.27, "cuntgun": 0.28,
	"desert_eagle": 0.24, "flame": 0.20, "heatseek": 0.30, "m4": 0.26,
	"micro_uzi": 0.27, "minigun": 0.38, "mp5lng": 0.26, "rocketla": 0.13,
	"sawnoff": 0.08, "shotgspa": 0.16, "silenced": 0.21, "sniper": 0.28,
	"tec9": 0.21,
}
const LEFT_GRIP_FRAC := {
	# Two-handed weapons only: the support hand sits on the handguard/receiver
	# within reach of the hero's short arms. Fractions are measured from the
	# rear of the weapon (same convention as RIGHT_GRIP_FRAC).
	"ak47": 0.40, "chromegun": 0.42, "cuntgun": 0.40, "flame": 0.40,
	"heatseek": 0.42, "m4": 0.40, "minigun": 0.52, "mp5lng": 0.42,
	"rocketla": 0.22, "shotgspa": 0.31, "sniper": 0.35,
}

const ProjectileScene = preload("res://projectile.gd")

const FIREARM_WEAPONS: Array[String] = [
	"ak47", "chromegun", "colt45", "cuntgun", "desert_eagle", "flame",
	"heatseek", "m4", "micro_uzi", "minigun", "mp5lng", "rocketla",
	"sawnoff", "shotgspa", "silenced", "sniper", "tec9",
]

var current_weapon_id: String = ""
var weapon_name: String = ""
var weapon_category: String = ""
# "one" (pistols / sawn-off / melee / thrown) or "two" (rifles / launchers).
var hold_style: String = ""
var weapon_holder: Node3D = null
var fitted_box: AABB = AABB()

# Per-weapon combat state (GTA weapon.dat / melee.dat driven).
var info: Dictionary = {}
var clip_ammo: int = 0
var clip_max: int = 0
var is_auto: bool = false
var is_reloading: bool = false
var reload_timer: float = 0.0
var reload_time: float = 1.6
var _combo_index: int = 0
var _combo_timer: float = 0.0

# Hero animation state.
var anim_player: AnimationPlayer = null
var _anim_name: String = ""
var _action_time: float = 0.0
var _moving: bool = false

# Procedural weapon animation state (breathing, walk bob, recoil, reload, swing).
var _anim_clock: float = 0.0
var _aim_blend: float = 0.0
var _sprint_blend: float = 0.0
var _mag_local: Vector3 = Vector3.ZERO
var _melee_time: float = 0.0
var _melee_duration: float = 0.42
var _melee_side: float = 1.0
var _throw_time: float = 0.0
var _throw_duration: float = 0.35

var is_crouching: bool = false
var is_sprinting: bool = false
var stamina: float = STAMINA_MAX

var is_ads: bool = false
var is_firing: bool = false
var fire_timer: float = 0.0
var flash_timer: float = 0.0
var recoil: float = 0.0

var gun_node: Node3D = null
var gun_parent: Node3D = null
var headless_camera: Node3D = null
var flash_nodes: Array[Node3D] = []
var muzzle_flash: MeshInstance3D = null
var muzzle_light: OmniLight3D = null
var muzzle_local_pos: Vector3 = Vector3(0, 0.02, -0.47)

# Character rig: the imported hero has a Mixamo skeleton, so the hands can be
# driven onto the weapon grips instead of leaving the arms hanging at the sides.
var hero_model: Node3D = null
var skeleton: Skeleton3D = null
var _fp_hidden_meshes: Array[MeshInstance3D] = []
var _torso_hide_bones: Array[int] = []
var _torso_hide_ready: bool = false
var ik_ready: bool = false
var ik_enabled: bool = false
var ik_arms: Array[Dictionary] = []
# Weapon-local grip points. These are where the *palm* should sit, not where
# the wrist joint goes: the wrist is offset behind the palm so the gun really
# disappears into the hand instead of floating at the wrist.
var ik_right_grip_local: Vector3 = Vector3(0.0, -0.05, 0.10)
var ik_left_grip_local: Vector3 = Vector3(0.0, -0.03, -0.18)

@onready var joystick: Control = get_node_or_null("../HUD/UI/VirtualJoystick")
@onready var camera_rig: Node3D = get_node_or_null("../CameraRig")
@onready var camera: Camera3D = get_node_or_null("../CameraRig/SpringArm3D/Camera3D")


func _ready() -> void:
	add_to_group("player")
	var hero_res = load(HERO_MODEL_PATH)
	if hero_res == null:
		hero_res = load(HERO_FALLBACK_PATH)
	if hero_res != null:
		hero_model = hero_res.instantiate() as Node3D
		hero_model.name = "HeroModel"
		hero_model.position = Vector3(0, -0.9, 0)
		hero_model.rotation.y = PI
		add_child(hero_model)
	_setup_animations()
	_configure_first_person_meshes()
	_ensure_gun_holder()
	_setup_hand_ik()
	_setup_torso_hide()
	apply_weapon(DEFAULT_WEAPON)


func _ensure_gun_holder() -> void:
	if gun_node != null and is_instance_valid(gun_node):
		return
	# The gun hangs off the camera so it turns with the view. `_update_hand_ik`
	# keeps using gun_node.global_transform, so the arms follow it unchanged.
	var parent_node: Node3D = camera
	if parent_node == null:
		# Headless smoke test: stand in for the missing CameraRig at head height.
		if headless_camera == null or not is_instance_valid(headless_camera):
			headless_camera = Node3D.new()
			headless_camera.name = "HeadlessCamera"
			headless_camera.position = HEADLESS_CAMERA_POS
			add_child(headless_camera)
		parent_node = headless_camera
	gun_parent = parent_node
	var gun := Node3D.new()
	gun.name = "Gun"
	gun.position = HIP_GUN_POS
	parent_node.add_child(gun)
	gun_node = gun


func apply_weapon(weapon_id: String) -> bool:
	_ensure_gun_holder()
	if gun_node == null:
		return false

	for child in gun_node.get_children():
		child.queue_free()
	flash_nodes.clear()
	muzzle_flash = null
	muzzle_light = null
	weapon_holder = null
	fitted_box = AABB()

	var weapon_res_path := WEAPON_ASSET_DIR + weapon_id + ".glb"
	var weapon_res = load(weapon_res_path)
	if weapon_res == null and weapon_id != DEFAULT_WEAPON:
		weapon_res_path = WEAPON_ASSET_DIR + DEFAULT_WEAPON + ".glb"
		weapon_res = load(weapon_res_path)
		weapon_id = DEFAULT_WEAPON

	# weapon.dat drives the hold style (one hand for pistols/sawn-off, two for
	# rifles/launchers) and the authoritative display name.
	var is_firearm := _is_firearm(weapon_id)
	info = WeaponInfo.get_info(weapon_id)
	weapon_category = str(info.get("category", ""))
	var hold_from_data := str(info.get("hold", ""))
	var one_handed := is_firearm and hold_from_data == "one"
	if not is_firearm:
		# Melee/thrown/equipment are all held in the right hand only.
		one_handed = true
	var loaded_name := weapon_id
	var grips_two_hands := is_firearm and hold_from_data == "two"
	var use_ik := weapon_res != null and (
		is_firearm or weapon_category == "Melee" or weapon_category == "Thrown")
	if weapon_res != null:
		var weapon_inst = weapon_res.instantiate()
		weapon_inst.name = "WeaponModel"
		var holder := Node3D.new()
		holder.name = "WeaponHolder"
		gun_node.add_child(holder)
		holder.add_child(weapon_inst)
		var fit := _auto_fit_weapon(holder, weapon_inst, is_firearm, one_handed,
			use_ik, weapon_id, weapon_category)
		weapon_holder = holder
		fitted_box = fit.get("box", AABB())
		muzzle_local_pos = fit["muzzle"]
		ik_right_grip_local = fit["grip_right"]
		ik_left_grip_local = fit["grip_left"]
		_mag_local = fit.get("mag_local", Vector3(0.0, -0.08, -0.12))
		_setup_model_flash(weapon_inst, gun_node, muzzle_local_pos)
		if info.is_empty():
			loaded_name = WeaponInfo.get_display_name(weapon_id)
		else:
			loaded_name = str(info.get("name", WeaponInfo.get_display_name(weapon_id)))
	else:
		_add_fallback_gun(gun_node)
		muzzle_local_pos = Vector3(0, 0.02, -0.72)
		ik_right_grip_local = Vector3.ZERO
		ik_left_grip_local = Vector3(0.0, -0.03, -0.3)
		_mag_local = Vector3(0.0, -0.12, -0.2)
		loaded_name = "Fallback Gun"
		weapon_category = "Firearms"

	# Firearms, melee and thrown models are all driven onto the hero's hands;
	# equipment icons just float at the chest anchor.
	ik_enabled = use_ik
	if use_ik:
		hold_style = "two" if grips_two_hands else "one"
	else:
		hold_style = ""
		_clear_hand_ik()

	current_weapon_id = weapon_id
	weapon_name = loaded_name
	_setup_combat_state()
	_add_muzzle_flash()
	print("Weapon equipped: ", weapon_name, " (", weapon_id, ")")
	return weapon_res != null


## Load GTA clip size, fire mode and reload duration for the equipped weapon.
func _setup_combat_state() -> void:
	clip_max = int(info.get("clip", 0))
	clip_ammo = clip_max
	is_auto = bool(info.get("auto", false))
	is_reloading = false
	reload_timer = 0.0
	reload_time = _reload_time_for()
	_combo_index = 0
	_combo_timer = 0.0
	_anim_name = ""
	_action_time = 0.0
	_melee_time = 0.0
	_throw_time = 0.0


func _reload_time_for() -> float:
	match current_weapon_id:
		"chromegun", "sawnoff", "shotgspa":
			return 2.3
		"cuntgun", "sniper":
			return 2.0
		"rocketla", "heatseek", "minigun":
			return 2.8
		_:
			return 1.6


func _auto_fit_weapon(holder: Node3D, weapon_inst: Node, fixed_fit: bool,
		one_handed: bool, use_grip: bool, weapon_id: String, category: String) -> Dictionary:
	# Compute world AABB, then re-parent transform so the model is centered on the
	# holder and oriented with the barrel along -Z (Godot forward).
	var aabb := _calc_node_aabb_relative(weapon_inst, gun_node)
	if aabb.size == Vector3.ZERO:
		holder.scale = Vector3.ONE
		holder.position = Vector3.ZERO
		holder.rotation = Vector3.ZERO
		return {
			"muzzle": Vector3(0, 0.02, -0.45),
			"grip_right": Vector3.ZERO,
			"grip_left": Vector3(0.0, 0.0, -0.3),
			"mag_local": Vector3(0.0, -0.1, -0.15),
			"box": AABB(),
		}

	if fixed_fit:
		# GTA firearms are authored +X forward / +Y up. A fixed +90 deg yaw maps
		# +X onto -Z; one uniform scale keeps the real relative sizes (rifles
		# ~0.87 m, pistols ~0.20 m) instead of stretching everything to 0.9 m.
		holder.scale = Vector3.ONE * WEAPON_WORLD_SCALE
		holder.rotation = Vector3(0.0, PI / 2.0, 0.0)
	else:
		var size := aabb.size
		var longest_axis := 0
		var longest := size.x
		if size.y > longest:
			longest = size.y
			longest_axis = 1
		if size.z > longest:
			longest = size.z
			longest_axis = 2
		if longest <= 0.001:
			longest = 1.0

		# Orient the narrow/front end of the model toward -Z (Godot forward).
		var front_sign := _front_sign(weapon_inst, gun_node, longest_axis, aabb)
		# For melee gear the narrow end is the handle: keep it at the rear where
		# the right hand grips, and point the heavy/striking end forward.
		front_sign = -front_sign
		holder.scale = Vector3.ONE * WEAPON_WORLD_SCALE
		if longest_axis == 0:
			holder.rotation = Vector3(0, front_sign * PI / 2.0, 0)
		elif longest_axis == 1:
			holder.rotation = Vector3(-front_sign * PI / 2.0, 0, 0)
		else:
			holder.rotation = Vector3(0, 0.0 if front_sign < 0.0 else PI, 0)

	# Recompute the fitted AABB after scale + rotation.
	holder.force_update_transform()
	aabb = _calc_node_aabb_relative(weapon_inst, gun_node)

	# Use the real barrel tip instead of the AABB middle: on the AK the magazine
	# hangs below the bore, so a 55%-height guess put the flash under the gun.
	var muzzle := _find_muzzle_point(weapon_inst, gun_node, aabb)

	if use_grip:
		# Place the *pistol grip* at the gun-node origin instead of centring the
		# whole body there. The right hand then owns the weapon: the barrel and
		# stock extend forward/back from the palm, not through it.
		var points := _collect_weapon_points(weapon_inst, gun_node)
		var right_frac := _right_grip_fraction(weapon_id, one_handed, category)
		var left_frac := float(LEFT_GRIP_FRAC.get(weapon_id, 0.55))
		var right_anchor := _grip_anchor(points, aabb, right_frac, 1)
		var left_anchor := _grip_anchor(points, aabb, left_frac, -1)
		# The magazine well sits just forward of the pistol grip (rifles) or
		# right under the grip (pistols), not at the front of the weapon.
		var mag_frac := right_frac + 0.04
		if not one_handed:
			mag_frac = minf(left_frac, right_frac + 0.10)
		var mag_anchor := _grip_anchor(points, aabb, mag_frac, -1)
		mag_anchor.y = aabb.position.y + aabb.size.y * 0.10
		holder.position -= right_anchor
		holder.force_update_transform()
		var shifted := AABB(aabb.position - right_anchor, aabb.size)
		return {
			"muzzle": muzzle - right_anchor,
			"grip_right": Vector3.ZERO,
			"grip_left": left_anchor - right_anchor,
			"mag_local": mag_anchor - right_anchor,
			"box": shifted,
		}

	# Equipment icons stay centred at the chest anchor.
	var center := aabb.position + aabb.size * 0.5
	holder.position -= center
	holder.force_update_transform()
	aabb = _calc_node_aabb_relative(weapon_inst, gun_node)
	return {
		"muzzle": muzzle - center,
		"grip_right": Vector3.ZERO,
		"grip_left": Vector3.ZERO,
		"mag_local": Vector3.ZERO,
		"box": aabb,
	}


## Fraction of the weapon length (measured from the rear) where the right palm
## should sit. Values come from the actual GTA mesh profiles; the fallbacks keep
## new/unknown models sensible.
func _right_grip_fraction(weapon_id: String, one_handed: bool, category: String) -> float:
	if RIGHT_GRIP_FRAC.has(weapon_id):
		return float(RIGHT_GRIP_FRAC[weapon_id])
	if category == "Melee":
		return 0.14
	if category == "Thrown":
		return 0.20
	return 0.27 if one_handed else 0.30


## Collect the weapon vertices in gun-node space (the muzzle-flash geometry is
## skipped) so grips can be measured from the real model instead of guessed.
func _collect_weapon_points(node: Node, relative_to: Node3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	var inv := relative_to.global_transform.affine_inverse()
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if _is_flash_node(cur):
			continue
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				var xform := inv * mi.global_transform
				for v in mi.mesh.get_faces():
					points.append(xform * v)
		for child in cur.get_children():
			stack.append(child)
	return points


## Find a palm anchor on the side of the weapon at a fraction of its length.
## side = +1 is the right side, -1 the left side. The anchor sits just outside
## the mesh surface so the closed fingers wrap around the weapon.
func _grip_anchor(points: PackedVector3Array, box: AABB, frac: float, side: int) -> Vector3:
	var z := box.end.z - frac * box.size.z
	var half_window := maxf(0.012, box.size.z * 0.03)
	var x_min := 1e9
	var x_max := -1e9
	var y_min := 1e9
	var count := 0
	for p in points:
		if absf(p.z - z) <= half_window:
			x_min = minf(x_min, p.x)
			x_max = maxf(x_max, p.x)
			y_min = minf(y_min, p.y)
			count += 1
	var center_y := box.position.y + box.size.y * 0.5
	if count == 0:
		return Vector3(float(side) * (box.size.x * 0.5 + GRIP_HAND_GAP), center_y, z)
	var y := y_min + 0.035
	if side < 0:
		# Support hand rests on the side of the handguard, around bore height.
		y = center_y
	y = clampf(y, y_min + 0.005, center_y + 0.01)
	if side > 0:
		return Vector3(x_max + GRIP_HAND_GAP, y, z)
	return Vector3(x_min - GRIP_HAND_GAP, y, z)


func _calc_node_aabb_relative(node: Node, relative_to: Node3D, include_flash: bool = false) -> AABB:
	var found := false
	var result := AABB()
	var inv := relative_to.global_transform.affine_inverse()
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not include_flash and _is_flash_node(cur):
			continue
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				var aabb: AABB = (inv * mi.global_transform) * mi.mesh.get_aabb()
				if not found:
					result = aabb
					found = true
				else:
					result = result.merge(aabb)
		for child in cur.get_children():
			stack.append(child)
	return result if found else AABB(Vector3.ZERO, Vector3.ZERO)


## Average the vertices in the front slice of the model (the barrel crown) so the
## flash sits on the bore axis instead of somewhere in the middle of the body.
func _find_muzzle_point(node: Node, relative_to: Node3D, box: AABB) -> Vector3:
	var inv := relative_to.global_transform.affine_inverse()
	var front_z := box.position.z
	var band := maxf(box.size.z * 0.025, 0.008)
	var sum := Vector3.ZERO
	var count := 0
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if _is_flash_node(cur):
			continue
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				var xform := inv * mi.global_transform
				for v in mi.mesh.get_faces():
					var p: Vector3 = xform * v
					if p.z <= front_z + band:
						sum += p
						count += 1
		for child in cur.get_children():
			stack.append(child)
	if count == 0:
		return Vector3(0.0, box.position.y + box.size.y * 0.55, front_z - 0.02)
	var tip := sum / float(count)
	return Vector3(tip.x, tip.y, front_z - maxf(box.size.z * 0.01, 0.005))


func _front_sign(node: Node, relative_to: Node3D, axis: int, box: AABB) -> float:
	var mn := _axis_component(box.position, axis)
	var mx := mn + _axis_component(box.size, axis)
	var band := maxf((mx - mn) * 0.08, 0.01)
	var low_min: Array = [1e9, 1e9, 1e9]
	var low_max: Array = [-1e9, -1e9, -1e9]
	var high_min: Array = [1e9, 1e9, 1e9]
	var high_max: Array = [-1e9, -1e9, -1e9]
	var inv := relative_to.global_transform.affine_inverse()
	_scan_end_vertices(node, inv, axis, mn, mx, band, low_min, low_max, high_min, high_max)
	if low_max[0] < low_min[0] or high_max[0] < high_min[0]:
		return 1.0
	var axes: Array = [0, 1]
	if axis == 0:
		axes = [1, 2]
	elif axis == 1:
		axes = [0, 2]
	var low_area := maxf(0.000001, (low_max[axes[0]] - low_min[axes[0]]) * (low_max[axes[1]] - low_min[axes[1]]))
	var high_area := maxf(0.000001, (high_max[axes[0]] - high_min[axes[0]]) * (high_max[axes[1]] - high_min[axes[1]]))
	return 1.0 if high_area < low_area else -1.0


func _scan_end_vertices(node: Node, inv: Transform3D, axis: int, mn: float, mx: float, band: float, low_min: Array, low_max: Array, high_min: Array, high_max: Array) -> void:
	if _is_flash_node(node):
		return
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var xform := inv * mi.global_transform
			for v in mi.mesh.get_faces():
				var p: Vector3 = xform * v
				var a := _axis_component(p, axis)
				if a <= mn + band:
					_expand_bounds(low_min, low_max, p)
				if a >= mx - band:
					_expand_bounds(high_min, high_max, p)
	for child in node.get_children():
		_scan_end_vertices(child, inv, axis, mn, mx, band, low_min, low_max, high_min, high_max)


func _expand_bounds(mins: Array, maxs: Array, p: Vector3) -> void:
	for i in range(3):
		var value := _axis_component(p, i)
		if value < mins[i]:
			mins[i] = value
		if value > maxs[i]:
			maxs[i] = value


func _axis_component(v: Vector3, axis: int) -> float:
	match axis:
		0:
			return v.x
		1:
			return v.y
		_:
			return v.z


func _is_flash_node(node: Node) -> bool:
	var node_name := String(node.name).to_lower()
	if node_name.contains("gunflash") or node_name.contains("muzzle_flash") or node_name == "flash":
		return true
	if node is MeshInstance3D:
		var mesh_inst := node as MeshInstance3D
		if mesh_inst.mesh != null:
			for i in range(mesh_inst.mesh.get_surface_count()):
				var mat := mesh_inst.get_active_material(i)
				if mat != null and String(mat.resource_name).to_lower().contains("muzzle"):
					return true
	return false


func _find_flash_node(node: Node) -> Node3D:
	if node is Node3D and _is_flash_node(node):
		return node as Node3D
	for child in node.get_children():
		var found := _find_flash_node(child)
		if found != null:
			return found
	return null


func _center_flash_meshes(node: Node3D, offset: Vector3) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).position -= offset
		elif child is Node3D:
			_center_flash_meshes(child as Node3D, offset)


## The DFF exports keep the muzzle flash as a separate "gunflash" node, but the
## node transform is missing. Put its geometry at the real muzzle, shrink it to
## a sensible size, and leave it hidden until the weapon fires.
func _setup_model_flash(root: Node3D, gun: Node3D, muzzle: Vector3) -> void:
	flash_nodes.clear()
	var flash := _find_flash_node(root)
	if flash == null:
		return
	var parent := flash.get_parent() as Node3D
	if parent == null:
		return

	flash.rotation = Vector3.ZERO
	flash.scale = Vector3.ONE
	flash.position = Vector3.ZERO
	flash.force_update_transform()

	var body_box := _calc_node_aabb_relative(root, gun)
	var body_len := maxf(body_box.size.x, maxf(body_box.size.y, body_box.size.z))
	var flash_box := _calc_node_aabb_relative(flash, parent, true)
	if flash_box.size == Vector3.ZERO:
		return
	var center := flash_box.get_center()
	var flash_size := maxf(flash_box.size.x, maxf(flash_box.size.y, flash_box.size.z))

	# Move the geometry centre onto the node origin so recoil rotation stays at the muzzle.
	_center_flash_meshes(flash, center)
	_tune_flash_materials(flash)

	var wanted := maxf(body_len * 0.16, 0.08)
	var flash_scale := clampf(wanted / maxf(flash_size, 0.001), 0.05, 3.0)
	var desired_global := gun.global_transform * muzzle
	flash.position = parent.global_transform.affine_inverse() * desired_global
	flash.scale = Vector3.ONE * flash_scale
	flash.rotation = Vector3.ZERO
	flash.force_update_transform()
	flash.visible = false
	flash_nodes.append(flash)


## The GTA flash texture is meant to be added on top of the scene; without this
## the imported BLEND material can look like a dark card instead of a flash.
func _tune_flash_materials(node: Node) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if mi.mesh != null:
				for i in range(mi.mesh.get_surface_count()):
					var mat := mi.get_active_material(i)
					if mat is BaseMaterial3D:
						var tuned := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
						tuned.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
						tuned.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
						tuned.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
						tuned.cull_mode = BaseMaterial3D.CULL_DISABLED
						mi.set_surface_override_material(i, tuned)
		elif child is Node3D:
			_tune_flash_materials(child)


func _is_firearm(weapon_id: String) -> bool:
	return FIREARM_WEAPONS.has(weapon_id)

func _configure_first_person_meshes() -> void:
	_fp_hidden_meshes.clear()
	if hero_model == null:
		return
	# Hip-fire is a first-person weapon view: hide head/legs/feet so the
	# character body doesn't block the camera. Keep Swat_Body (arms/hands)
	# visible so the gun is visibly held.
	var hide_names := {"swat_legs": true, "swat_feet": true, "swat_head": true}
	_collect_fp_meshes(hero_model, hide_names)
	for mi in _fp_hidden_meshes:
		mi.visible = false


func _collect_fp_meshes(node: Node, hide_names: Dictionary) -> void:
	if node is MeshInstance3D:
		var n := String(node.name).to_lower()
		for key in hide_names.keys():
			if n.contains(String(key)):
				_fp_hidden_meshes.append(node as MeshInstance3D)
				break
	for child in node.get_children():
		_collect_fp_meshes(child, hide_names)


## Cache the torso/head/leg bone indices and make the player process after the
## AnimationPlayer, so its scale tracks cannot restore the collapsed torso.
func _setup_torso_hide() -> void:
	_torso_hide_bones.clear()
	_torso_hide_ready = false
	if skeleton == null:
		return
	for bone_name in TORSO_HIDE_BONES:
		var idx := _find_bone_index(skeleton, bone_name)
		if idx >= 0:
			_torso_hide_bones.append(idx)
	_torso_hide_ready = not _torso_hide_bones.is_empty()
	# Lower process_priority runs first; 1000 lands after the imported
	# AnimationPlayer (default 0) but before the frame is drawn.
	process_priority = 1000
	_apply_torso_hide()


func _apply_torso_hide() -> void:
	if skeleton == null or _torso_hide_bones.is_empty():
		return
	var hide_scale := Vector3.ONE * TORSO_HIDE_SCALE
	for idx in _torso_hide_bones:
		skeleton.set_bone_pose_scale(idx, hide_scale)


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


func _setup_animations() -> void:
	anim_player = null
	if hero_model != null:
		anim_player = _find_animation_player(hero_model)
	if anim_player == null:
		return
	# Start in the neutral idle so the arms are not stuck mid-action.
	_play_animation("Idle")


## Find an imported clip by short name. Handles "CharacterArmature|Walk" and
## Mixamo's "mixamorig|Walk" / unprefixed names.
func _find_animation_clip(token: String) -> String:
	if anim_player == null:
		return ""
	var wanted := token.to_lower()
	var names := anim_player.get_animation_list()
	var prefix_match := ""
	for raw in names:
		var clip := String(raw)
		var short := clip
		if short.contains("|"):
			short = short.substr(short.rfind("|") + 1)
		var lower := short.to_lower()
		if lower == wanted:
			return clip
		if prefix_match == "" and lower.begins_with(wanted):
			prefix_match = clip
	if prefix_match != "":
		return prefix_match
	for raw in names:
		var clip := String(raw)
		if clip.to_lower().contains(wanted):
			return clip
	return ""


func _play_animation(token: String, one_shot: bool = false) -> bool:
	if anim_player == null:
		return false
	var clip := _find_animation_clip(token)
	if clip == "":
		return false
	if clip == _anim_name and anim_player.is_playing() and not one_shot:
		return true
	anim_player.play(clip, 0.15)
	_anim_name = clip
	if one_shot:
		var anim := anim_player.get_animation(clip)
		_action_time = 0.7
		if anim != null:
			_action_time = minf(anim.length, 0.7)
		anim_player.seek(0.0, true)
	return true


func _update_animations(delta: float) -> void:
	if anim_player == null:
		return
	if _action_time > 0.0:
		_action_time -= delta
		if _action_time > 0.0:
			return
		_anim_name = ""
	# Firearms are posed entirely by the procedural hand IK; playing Gun_Shoot
	# here made the right arm snap up on every shot and fight the grip.
	if _moving:
		if is_sprinting:
			_play_animation("Run")
		else:
			_play_animation("Walk")
	else:
		_play_animation("Idle")


## 0 -> 1 -> 0 while a magazine swap is running. The left hand leaves the
## handguard, travels to the magazine, then returns.
func _reload_hand_weight() -> float:
	if not is_reloading or weapon_category != "Firearms" or reload_time <= 0.0:
		return 0.0
	var p := clampf(1.0 - reload_timer / reload_time, 0.0, 1.0)
	if p < 0.18:
		return smoothstep(0.0, 0.18, p)
	if p > 0.82:
		return 1.0 - smoothstep(0.82, 1.0, p)
	return 1.0


## Procedural weapon layer: idle breathing, walk/run bob, sprint carry, ADS
## raise, recoil, reload tilt and melee/throw arcs. The weapon node is the right
## palm anchor, so every motion here also moves the gripping hand.
func _update_weapon_pose(delta: float) -> void:
	if gun_node == null:
		return

	var aim_want := 1.0 if (is_ads and not is_sprinting) else 0.0
	_aim_blend = move_toward(_aim_blend, aim_want, 6.0 * delta)
	var sprint_want := 1.0 if (is_sprinting and _moving and not is_ads and not is_reloading) else 0.0
	_sprint_blend = move_toward(_sprint_blend, sprint_want, 5.0 * delta)
	var reload_w := _reload_hand_weight()

	var base := HIP_GUN_POS.lerp(ADS_GUN_POS, _aim_blend)
	base = base.lerp(SPRINT_GUN_POS, _sprint_blend)

	# Breathing at rest, footstep bob while moving. ADS damps both so the sights
	# stay readable; sprinting exaggerates the bounce a little.
	var bob_scale := (1.0 - 0.8 * _aim_blend) * (1.0 - 0.6 * _sprint_blend)
	var bob_speed := 8.5 if is_sprinting else (5.5 if _moving else 1.8)
	var bob_amp := 0.010 if is_sprinting else (0.006 if _moving else 0.0035)
	var walk_bob := sin(_anim_clock * bob_speed) * bob_amp * bob_scale
	var walk_sway := cos(_anim_clock * bob_speed * 0.5) * bob_amp * 0.6 * bob_scale
	var breath := sin(_anim_clock * 1.9) * 0.003 * (1.0 - _sprint_blend)
	base += Vector3(walk_sway, walk_bob + breath, 0.0)

	# Recoil pushes the gun back toward the shoulder.
	base += Vector3(0.0, recoil * 0.05, recoil * 0.28)
	# Reload: pull the weapon toward the chest and roll it so the magazine well
	# faces the left hand. The support hand cannot reach a lowered magazine well,
	# so the offset lifts/lefts the gun instead of dropping it.
	base += Vector3(-0.02, -0.03, 0.07) * reload_w

	# Sprint only pitches the muzzle up; no left yaw/roll, so both hands stay on
	# the weapon and the shoulders do not swing into the first-person camera.
	var yaw := 0.0
	var roll := 0.35 * reload_w
	var pitch := SPRINT_GUN_PITCH * _sprint_blend

	# Melee swing: short wind-up, fast diagonal arc, small follow-through. The
	# right hand is locked to the weapon node, so the hand swings with it.
	if _melee_time > 0.0:
		var p := clampf(1.0 - _melee_time / _melee_duration, 0.0, 1.0)
		var windup := clampf(p / 0.28, 0.0, 1.0)
		var strike := clampf((p - 0.28) / 0.42, 0.0, 1.0)
		var follow := clampf((p - 0.70) / 0.30, 0.0, 1.0)
		var arc := sin(strike * PI)
		base += Vector3(-0.06 * _melee_side * windup, 0.05 * windup, 0.04 * windup)
		base += Vector3(0.10 * _melee_side * arc, -0.06 * arc, -0.20 * arc)
		base += Vector3(0.0, -0.03 * follow, -0.04 * follow)
		yaw += 0.9 * _melee_side * windup - 1.5 * _melee_side * arc
		roll += -0.5 * _melee_side * windup + 1.1 * _melee_side * arc
		pitch += 0.5 * arc

	# Throw: lift the hand, then snap it forward/down as the object leaves.
	if _throw_time > 0.0:
		var tp := clampf(1.0 - _throw_time / _throw_duration, 0.0, 1.0)
		var arc2 := sin(tp * PI)
		base += Vector3(0.03, 0.12 * arc2, 0.02 * arc2)
		pitch += -0.9 * arc2
		roll += 0.25 * arc2

	# The gun is a child of Camera3D, so camera pitch/yaw already come with the
	# parent transform. Only the local recoil kick is added here.
	pitch += recoil * 1.4

	gun_node.position = base
	gun_node.rotation = Vector3(pitch, yaw, roll)


func _find_bone_index(skel: Skeleton3D, wanted: String) -> int:
	var target := wanted.to_lower()
	for i in range(skel.get_bone_count()):
		var bone_name := String(skel.get_bone_name(i)).to_lower()
		# Importers may keep "mixamorig:RightArm", sanitise it to
		# "mixamorig_RightArm", or use Blender's "Armature|RightArm".
		if bone_name == target:
			return i
		if bone_name.ends_with(":" + target) or bone_name.ends_with("_" + target) \
				or bone_name.ends_with("|" + target) or bone_name.ends_with(" " + target):
			return i
	# Last resort for importers that strip the namespace entirely.
	for i in range(skel.get_bone_count()):
		var bone_name := String(skel.get_bone_name(i)).to_lower()
		if bone_name.ends_with(target):
			return i
	return -1


func _find_bone_any(skel: Skeleton3D, candidates: Array) -> int:
	for wanted in candidates:
		var idx := _find_bone_index(skel, str(wanted))
		if idx >= 0:
			return idx
	return -1


func _setup_hand_ik() -> void:
	if hero_model == null:
		return
	skeleton = _find_skeleton(hero_model)
	if skeleton == null:
		return
	ik_arms.clear()
	var right := _make_ik_arm("R")
	if not right.is_empty():
		ik_arms.append(right)
	var left := _make_ik_arm("L")
	if not left.is_empty():
		ik_arms.append(left)
	ik_ready = not ik_arms.is_empty()


func _make_ik_arm(side: String) -> Dictionary:
	var prefix := "Right" if side == "R" else "Left"
	var suffix := "." + side
	# New hero uses Shoulder.R / UpperArm.R / LowerArm.R / Wrist.R; Mixamo
	# exports use RightShoulder / RightArm / RightForeArm / RightHand.
	var shoulder := _find_bone_any(skeleton, ["Shoulder" + suffix, "Clavicle" + suffix, prefix + "Shoulder", prefix + "Clavicle"])
	var upper := _find_bone_any(skeleton, ["UpperArm" + suffix, prefix + "Arm", prefix + "UpperArm", "Arm" + suffix])
	var fore := _find_bone_any(skeleton, ["LowerArm" + suffix, prefix + "ForeArm", prefix + "LowerArm", "ForeArm" + suffix])
	var hand := _find_bone_any(skeleton, ["Wrist" + suffix, prefix + "Hand", prefix + "Wrist", "Hand" + suffix])
	if shoulder < 0 or upper < 0 or fore < 0 or hand < 0:
		return {}

	var shoulder_rest := skeleton.get_bone_global_rest(shoulder)
	var upper_rest := skeleton.get_bone_global_rest(upper)
	var fore_rest := skeleton.get_bone_global_rest(fore)
	var hand_rest := skeleton.get_bone_global_rest(hand)
	var shoulder_dir := (upper_rest.origin - shoulder_rest.origin).normalized()
	var upper_dir := (fore_rest.origin - upper_rest.origin).normalized()
	var fore_dir := (hand_rest.origin - fore_rest.origin).normalized()
	var pole := Vector3(0.7, -1.0, 0.1) if side == "R" else Vector3(-0.7, -1.0, 0.1)

	# Palm centre: between the palm/metacarpal joint and the knuckle of all four
	# fingers. The wrist joint sits behind this point, so the IK target has to be
	# pulled back by the palm offset or the weapon appears to hover at the wrist.
	var palm_sum := Vector3.ZERO
	var palm_count := 0
	for finger in ["Index", "Middle", "Ring", "Pinky"]:
		for k in [1, 2]:
			var palm_bone := _find_bone_index(skeleton, str(finger) + str(k) + suffix)
			if palm_bone >= 0:
				palm_sum += skeleton.get_bone_global_rest(palm_bone).origin
				palm_count += 1
	var palm_local: Vector3
	if palm_count > 0:
		var palm_center := palm_sum / float(palm_count)
		palm_local = hand_rest.basis.inverse() * (palm_center - hand_rest.origin)
	else:
		# Fallback rig without finger bones: approximate the palm offset.
		var fore_dist := fore_rest.origin.distance_to(hand_rest.origin)
		palm_local = Vector3(0.0, fore_dist * 0.5, 0.0)

	return {
		"side": side,
		"shoulder": shoulder,
		"upper": upper,
		"fore": fore,
		"hand": hand,
		"shoulder_rest": shoulder_rest,
		"upper_rest": upper_rest,
		"fore_rest": fore_rest,
		"hand_rest": hand_rest,
		"shoulder_dir_rest": shoulder_dir,
		"upper_dir_rest": upper_dir,
		"fore_dir_rest": fore_dir,
		"shoulder_len": shoulder_rest.origin.distance_to(upper_rest.origin),
		"upper_len": upper_rest.origin.distance_to(fore_rest.origin),
		"fore_len": fore_rest.origin.distance_to(hand_rest.origin),
		"palm_local": palm_local,
		"fingers": _make_finger_chains(side, hand_rest),
		"pole": pole,
	}


## Build the finger curl chains once. The hero has no separate palm bone:
## Wrist.* is the palm root and each finger starts almost at the wrist, so the
## hand mesh must be posed explicitly to actually close around the weapon grip.
func _make_finger_chains(side: String, hand_rest: Transform3D) -> Array:
	var suffix := "." + side
	var chains: Array = []
	for finger in ["Index", "Middle", "Ring", "Pinky"]:
		var bones: Array[int] = []
		for k in range(1, 5):
			var idx := _find_bone_index(skeleton, str(finger) + str(k) + suffix)
			if idx < 0:
				bones.clear()
				break
			bones.append(idx)
		if bones.size() == 4:
			chains.append(_make_finger_chain(bones, hand_rest, false, finger))

	var thumb_bones: Array[int] = []
	for k in range(1, 4):
		var idx := _find_bone_index(skeleton, "Thumb" + str(k) + suffix)
		if idx < 0:
			thumb_bones.clear()
			break
		thumb_bones.append(idx)
	if thumb_bones.size() == 3:
		chains.append(_make_finger_chain(thumb_bones, hand_rest, true, "Thumb"))
	return chains


func _make_finger_chain(bones: Array[int], hand_rest: Transform3D, thumb: bool,
		finger_name: String = "") -> Dictionary:
	var inv_hand := hand_rest.basis.inverse()
	var rest_origins: Array[Vector3] = []
	var rel_bases: Array[Basis] = []
	for idx in bones:
		var rest := skeleton.get_bone_global_rest(idx)
		rest_origins.append(rest.origin)
		rel_bases.append(inv_hand * rest.basis)

	var dirs: Array[Vector3] = []
	var lengths: Array[float] = []
	for i in range(rest_origins.size() - 1):
		var delta := rest_origins[i + 1] - rest_origins[i]
		lengths.append(delta.length())
		dirs.append((inv_hand * delta).normalized())

	# Angles are cumulative curls about the hand-local X axis. The first bone of
	# each chain is the palm/metacarpal segment and stays straight; the joints
	# after it close around the grip.
	var angles: Array[float] = []
	if thumb:
		angles.append(0.0)
		angles.append(0.5)
		angles.append(1.05)
	else:
		angles.append(0.0)
		angles.append(0.7)
		angles.append(1.5)
		angles.append(2.2)

	return {
		"bones": bones,
		"name": finger_name,
		"root_local": inv_hand * (rest_origins[0] - hand_rest.origin),
		"rel_bases": rel_bases,
		"dirs": dirs,
		"lengths": lengths,
		"angles": angles,
		"thumb": thumb,
	}


func _clear_hand_ik() -> void:
	if skeleton != null:
		skeleton.clear_bones_global_pose_override()


## Two-bone IK (clavicle -> upper arm -> forearm -> hand) that reaches for the
## palm targets on the weapon. The hand is also rotated to the grip frame and
## the finger chains are curled, so the weapon is visibly held instead of just
## touching the wrist with an open hand.
func _update_hand_ik() -> void:
	if gun_node == null or skeleton == null:
		return
	if not ik_enabled:
		# Never leave the previous weapon's arm overrides stuck on the rig.
		skeleton.clear_bones_global_pose_override()
		return
	if not ik_ready:
		_setup_hand_ik()
		if not ik_ready:
			return
	# Drop last frame's overrides first so switching between one- and two-handed
	# weapons never leaves the left arm stuck on a previous foregrip.
	skeleton.clear_bones_global_pose_override()
	gun_node.force_update_transform()

	var skel_xform := skeleton.global_transform
	var to_skel := skel_xform.basis.inverse()
	var gun_basis := gun_node.global_transform.basis.orthonormalized()
	var gun_forward := (gun_basis * Vector3(0.0, 0.0, -1.0)).normalized()
	var gun_left := (gun_basis * Vector3(-1.0, 0.0, 0.0)).normalized()
	# The hand's local +Y points at the fingers and local +Z is the palm normal
	# on the right hand (and the opposite on the left). Mapping both hands onto
	# (forward, gun-left) makes the palms face the grip from either side.
	var hand_y := (to_skel * gun_forward).normalized()
	var hand_z := (to_skel * gun_left).normalized()
	var hand_x := hand_y.cross(hand_z).normalized()
	var hand_basis := Basis(hand_x, hand_y, hand_z)
	var reload_w := _reload_hand_weight()

	for arm in ik_arms:
		var side := String(arm["side"])
		var active := side == "R" or hold_style == "two"
		# Pistols are one-handed, but the support hand still comes up to the
		# magazine during a reload, which is what sells the animation.
		if side == "L" and is_reloading and weapon_category == "Firearms":
			active = true
		if not active:
			continue
		var grip_local: Vector3 = ik_right_grip_local if side == "R" else ik_left_grip_local
		var palm_target_world := gun_node.global_transform * grip_local
		if side == "L" and reload_w > 0.001:
			var mag_world := gun_node.global_transform * _mag_local
			palm_target_world = palm_target_world.lerp(mag_world, reload_w)
			# The hand approaches the magazine from just below it.
			palm_target_world += gun_basis * Vector3(0.0, -0.02, 0.0) * reload_w
		var palm_local: Vector3 = arm["palm_local"]
		var palm_world := skel_xform.basis * (hand_basis * palm_local)
		# Put the *palm* on the grip; the wrist joint therefore sits behind it.
		# The grip anchors already include GRIP_HAND_GAP, so no extra lateral
		# offset may be added here (that is what pushed the gun out of the hand).
		var wrist_world := palm_target_world - palm_world
		var pole_local: Vector3 = arm["pole"]
		var pole_world := global_transform.basis * pole_local
		var wrist_skel := _solve_arm(arm, wrist_world, pole_world, hand_basis)
		_pose_fingers(arm, hand_basis, wrist_skel, reload_w if side == "L" else 0.0)
	skeleton.force_update_all_bone_transforms()


## Prints how far the wrist target is from the shoulder root for every active
## arm, plus the IK reach limit (upper arm + forearm) and the remaining margin.
## Used by the headless rig check so the pose can be verified with real numbers
## instead of guessed offsets.
func report_arm_reach(tag: String = "") -> void:
	if gun_node == null or skeleton == null or not ik_ready:
		print("REACH ", tag, " skipped (no gun/skeleton/ik)")
		return
	skeleton.clear_bones_global_pose_override()
	gun_node.force_update_transform()
	var skel_xform := skeleton.global_transform
	var skel_inv := skel_xform.affine_inverse()
	var gun_basis := gun_node.global_transform.basis.orthonormalized()
	var gun_forward := (gun_basis * Vector3(0.0, 0.0, -1.0)).normalized()
	var gun_left := (gun_basis * Vector3(-1.0, 0.0, 0.0)).normalized()
	var hand_y := (skel_inv.basis * gun_forward).normalized()
	var hand_z := (skel_inv.basis * gun_left).normalized()
	var hand_x := hand_y.cross(hand_z).normalized()
	var hand_basis := Basis(hand_x, hand_y, hand_z)
	var reload_w := _reload_hand_weight()
	for arm in ik_arms:
		var side := String(arm["side"])
		var active := side == "R" or hold_style == "two"
		# Mirror _update_hand_ik: pistols still send the support hand to the mag.
		if side == "L" and is_reloading and weapon_category == "Firearms":
			active = true
		if not active:
			continue
		var grip_local: Vector3 = ik_right_grip_local if side == "R" else ik_left_grip_local
		var palm_target_world := gun_node.global_transform * grip_local
		if side == "L" and reload_w > 0.001:
			var mag_world := gun_node.global_transform * _mag_local
			palm_target_world = palm_target_world.lerp(mag_world, reload_w)
			palm_target_world += gun_basis * Vector3(0.0, -0.02, 0.0) * reload_w
		var palm_local: Vector3 = arm["palm_local"]
		var palm_world := skel_xform.basis * (hand_basis * palm_local)
		var wrist_world := palm_target_world - palm_world
		var target := skel_inv * wrist_world
		var shoulder_rest: Transform3D = arm["shoulder_rest"]
		var shoulder_dir_rest: Vector3 = arm["shoulder_dir_rest"]
		var shoulder_world := (global_transform.basis * Vector3(0.0, -0.12, -1.0)).normalized()
		var shoulder_dir := (skel_inv.basis * shoulder_world).normalized()
		var arm_root := shoulder_rest.origin + shoulder_dir * float(arm["shoulder_len"])
		var upper_len := float(arm["upper_len"])
		var fore_len := float(arm["fore_len"])
		# Bone rest lengths are in skeleton-local units; the imported armature is
		# scaled 100x, so report everything in world metres for tuning.
		var skel_scale := skel_xform.basis.get_scale().x
		var arm_root_world := skel_xform * arm_root
		var target_world := skel_xform * target
		var world_delta := target_world - arm_root_world
		var distance := world_delta.length()
		var limit := (upper_len + fore_len) * skel_scale
		var dir := world_delta.normalized() if distance > 0.00001 else Vector3.ZERO
		print("REACH ", tag, " ", side,
			" wrist->shoulder=", snappedf(distance, 0.001),
			" limit=", snappedf(limit, 0.001),
			" margin=", snappedf(limit - distance, 0.001),
			" dir=", dir.snapped(Vector3.ONE * 0.01),
			" gun_local=", gun_node.position.snapped(Vector3.ONE * 0.001))


## Measures the three authored pose constants without disturbing the live pose.
## Used by the headless rig check to tune hip / ADS / sprint reach together.
func report_pose_reach(tag: String) -> void:
	if gun_node == null or skeleton == null or not ik_ready:
		print("REACH_POSE ", tag, " skipped (no gun/skeleton/ik)")
		return
	var saved_pos := gun_node.position
	var saved_rot := gun_node.rotation
	gun_node.position = HIP_GUN_POS
	gun_node.rotation = Vector3.ZERO
	gun_node.force_update_transform()
	report_arm_reach(tag + ":HIP")
	gun_node.position = ADS_GUN_POS
	gun_node.rotation = Vector3.ZERO
	gun_node.force_update_transform()
	report_arm_reach(tag + ":ADS")
	gun_node.position = SPRINT_GUN_POS
	gun_node.rotation = Vector3(SPRINT_GUN_PITCH, 0.0, 0.0)
	gun_node.force_update_transform()
	report_arm_reach(tag + ":SPRINT")
	gun_node.position = saved_pos
	gun_node.rotation = saved_rot
	gun_node.force_update_transform()


func _solve_arm(arm: Dictionary, target_world: Vector3, pole_world: Vector3, hand_basis: Basis) -> Vector3:
	var skel_xform := skeleton.global_transform
	var skel_inv := skel_xform.affine_inverse()
	var target := skel_inv * target_world

	var shoulder_rest: Transform3D = arm["shoulder_rest"]
	var upper_rest: Transform3D = arm["upper_rest"]
	var fore_rest: Transform3D = arm["fore_rest"]
	var shoulder_dir_rest: Vector3 = arm["shoulder_dir_rest"]
	var upper_dir_rest: Vector3 = arm["upper_dir_rest"]
	var fore_dir_rest: Vector3 = arm["fore_dir_rest"]

	# Swing the clavicles forward so both arm roots come toward the chest.
	var shoulder_world := (global_transform.basis * Vector3(0.0, -0.12, -1.0)).normalized()
	var shoulder_dir := (skel_inv.basis * shoulder_world).normalized()
	var shoulder_basis := Basis(Quaternion(shoulder_dir_rest, shoulder_dir)) * shoulder_rest.basis
	skeleton.set_bone_global_pose_override(int(arm["shoulder"]), Transform3D(shoulder_basis, shoulder_rest.origin), 1.0, true)
	var arm_root := shoulder_rest.origin + shoulder_dir * float(arm["shoulder_len"])

	var upper_len := float(arm["upper_len"])
	var fore_len := float(arm["fore_len"])
	var to_target := target - arm_root
	var distance := to_target.length()
	var dir := to_target / distance if distance > 0.0001 else Vector3(0.0, 0.0, -1.0)
	var reach := clampf(distance, absf(upper_len - fore_len) + 0.001, upper_len + fore_len - 0.001)
	var along := (upper_len * upper_len - fore_len * fore_len + reach * reach) / (2.0 * reach)
	var height := sqrt(maxf(upper_len * upper_len - along * along, 0.0))

	var pole := (skel_inv.basis * pole_world).normalized()
	var bend := pole - dir * pole.dot(dir)
	if bend.length_squared() < 0.000001:
		bend = dir.cross(Vector3.UP)
		if bend.length_squared() < 0.000001:
			bend = dir.cross(Vector3.RIGHT)
	bend = bend.normalized()

	var elbow := arm_root + dir * along + bend * height
	var wrist := arm_root + dir * reach
	var upper_basis := Basis(Quaternion(upper_dir_rest, (elbow - arm_root).normalized())) * upper_rest.basis
	skeleton.set_bone_global_pose_override(int(arm["upper"]), Transform3D(upper_basis, arm_root), 1.0, true)

	var fore_dir := (wrist - elbow).normalized()
	var fore_rotation := Quaternion(fore_dir_rest, fore_dir)
	var fore_basis := Basis(fore_rotation) * fore_rest.basis
	skeleton.set_bone_global_pose_override(int(arm["fore"]), Transform3D(fore_basis, elbow), 1.0, true)
	skeleton.set_bone_global_pose_override(int(arm["hand"]), Transform3D(hand_basis, wrist), 1.0, true)
	return wrist


## Curl every finger around the grip. Each chain keeps its rest segment lengths
## and local bone orientation; only the cumulative bend about the hand-local X
## axis is applied, so the fingers wrap instead of staying straight/open.
func _pose_fingers(arm: Dictionary, hand_basis: Basis, wrist: Vector3, reload_w: float = 0.0) -> void:
	var side := String(arm["side"])
	var bend_sign := 1.0 if side == "R" else -1.0
	var trigger_hand := side == "R" and weapon_category == "Firearms"
	var chains: Array = arm["fingers"]
	for chain in chains:
		var chain_name := String(chain.get("name", ""))
		# The trigger finger lies along the trigger guard instead of wrapping the
		# grip like the other three fingers.
		var angle_scale := 1.0
		if trigger_hand and chain_name == "Index":
			angle_scale = 0.38
		elif trigger_hand and chain_name == "Thumb":
			angle_scale = 0.70
		# The support hand opens slightly to grab the fresh magazine.
		if side == "L" and reload_w > 0.001:
			angle_scale *= 1.0 - 0.30 * reload_w
		var bones: Array = chain["bones"]
		var root_local: Vector3 = chain["root_local"]
		var rel_bases: Array = chain["rel_bases"]
		var dirs: Array = chain["dirs"]
		var lengths: Array = chain["lengths"]
		var angles: Array = chain["angles"]
		var pos := wrist + hand_basis * root_local
		for i in range(bones.size()):
			var angle: float = float(angles[i]) * bend_sign * angle_scale
			var bend := Basis(Vector3.RIGHT, angle)
			var bone_basis: Basis = hand_basis * bend * (rel_bases[i] as Basis)
			skeleton.set_bone_global_pose_override(int(bones[i]), Transform3D(bone_basis, pos), 1.0, true)
			if i < dirs.size():
				var dir: Vector3 = hand_basis * bend * (dirs[i] as Vector3)
				pos += dir * float(lengths[i])


func _add_fallback_gun(gun: Node3D) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.15, 0.15, 0.15, 1)

	var body := MeshInstance3D.new()
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(0.12, 0.18, 0.55)
	body.mesh = body_mesh
	body.material_override = mat
	gun.add_child(body)

	var barrel := MeshInstance3D.new()
	var barrel_mesh := CylinderMesh.new()
	barrel_mesh.top_radius = 0.03
	barrel_mesh.bottom_radius = 0.03
	barrel_mesh.height = 0.5
	barrel.mesh = barrel_mesh
	barrel.material_override = mat
	barrel.rotation_degrees = Vector3(90, 0, 0)
	barrel.position = Vector3(0, 0.02, -0.45)
	gun.add_child(barrel)

	var mag := MeshInstance3D.new()
	var mag_mesh := BoxMesh.new()
	mag_mesh.size = Vector3(0.1, 0.25, 0.15)
	mag.mesh = mag_mesh
	var mag_mat := StandardMaterial3D.new()
	mag_mat.albedo_color = Color(0.25, 0.18, 0.1, 1)
	mag.material_override = mag_mat
	mag.position = Vector3(0, -0.18, 0.05)
	gun.add_child(mag)


func _add_muzzle_flash() -> void:
	if gun_node == null:
		return
	if muzzle_flash != null and is_instance_valid(muzzle_flash):
		muzzle_flash.queue_free()
	if muzzle_light != null and is_instance_valid(muzzle_light):
		muzzle_light.queue_free()
	muzzle_flash = null
	if flash_nodes.is_empty():
		muzzle_flash = MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.12
		sphere.height = 0.18
		muzzle_flash.mesh = sphere
		var flash_mat := StandardMaterial3D.new()
		flash_mat.albedo_color = Color(1.0, 0.8, 0.25, 1)
		flash_mat.emission = Color(1.0, 0.6, 0.1, 1)
		flash_mat.emission_energy_multiplier = 3.0
		muzzle_flash.material_override = flash_mat
		muzzle_flash.position = muzzle_local_pos
		muzzle_flash.visible = false
		gun_node.add_child(muzzle_flash)

	muzzle_light = OmniLight3D.new()
	muzzle_light.light_color = Color(1.0, 0.75, 0.3)
	muzzle_light.light_energy = 3.0
	muzzle_light.omni_range = 4.0
	muzzle_light.position = muzzle_local_pos
	muzzle_light.visible = false
	gun_node.add_child(muzzle_light)


func set_crouch(value: bool) -> void:
	is_crouching = value
	if is_crouching:
		is_sprinting = false
	if has_node("HeroModel"):
		var hm := get_node("HeroModel")
		if is_crouching:
			hm.scale = Vector3(1.0, 0.6, 1.0)
		else:
			hm.scale = Vector3.ONE


func set_sprint(value: bool) -> void:
	if value and (stamina <= 0.0 or is_ads or is_crouching):
		is_sprinting = false
		return
	is_sprinting = value


func do_jump() -> void:
	if is_on_floor() and not is_crouching:
		velocity.y = JUMP_VELOCITY


func set_ads(value: bool) -> void:
	is_ads = value
	if is_ads:
		is_sprinting = false
	if camera != null:
		camera.fov = ADS_FOV if is_ads else NORMAL_FOV


func begin_fire() -> void:
	is_firing = true
	_perform_attack()


func end_fire() -> void:
	is_firing = false


func _perform_attack() -> void:
	if fire_timer > 0.0 or is_reloading:
		return
	match weapon_category:
		"Firearms":
			do_shoot()
		"Melee":
			do_melee_attack()
		"Thrown":
			do_throw()
		_:
			pass


func do_shoot() -> void:
	if camera == null:
		return
	if clip_max > 0 and clip_ammo <= 0:
		reload()
		return
	fire_timer = float(info.get("fire_interval", FIRE_INTERVAL))
	if clip_max > 0:
		clip_ammo = maxi(0, clip_ammo - 1)

	var projectile: Dictionary = info.get("projectile", {})
	if not projectile.is_empty():
		_spawn_weapon_projectile(projectile)
	else:
		var pellets := maxi(1, int(info.get("pellets", 1)))
		for _i in range(pellets):
			_fire_hitscan()

	_show_muzzle_flash()
	recoil = 0.06 if is_ads else 0.14


func _fire_hitscan() -> void:
	if camera == null:
		return
	var basis := camera.global_transform.basis
	var dir := -basis.z
	var spread_deg := float(info.get("ads_spread", ADS_SPREAD_DEG)) if is_ads else float(info.get("hip_spread", HIP_SPREAD_DEG))
	# weapon.dat accuracy is a multiplier; keep the result playable on a phone.
	spread_deg = clampf(spread_deg, 0.05, 9.0)
	var spread := tan(deg_to_rad(spread_deg))
	var offset := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
	if offset.length() > 1.0:
		offset = offset.normalized()
	dir = (dir + basis.x * offset.x * spread + basis.y * offset.y * spread).normalized()

	var from := camera.global_position
	var max_range := maxf(float(info.get("range", RAY_LENGTH)), 20.0)
	var to := from + dir * max_range
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]
	var result := get_world_3d().direct_space_state.intersect_ray(query)
	if result.is_empty():
		return
	var collider: Object = result.collider
	shot_hit.emit(collider)
	var node := collider as Node
	if node != null and node.is_in_group("zombie") and node.has_method("take_damage"):
		node.call("take_damage", int(info.get("shot_damage", SHOT_DAMAGE)))


func do_melee_attack() -> void:
	var melee: Dictionary = info.get("melee", {})
	var damage := int(melee.get("damage", info.get("shot_damage", 10)))
	var radius := float(melee.get("radius", 0.5))
	var reach := float(melee.get("range", info.get("range", 1.6)))

	if _combo_timer <= 0.0:
		_combo_index = 0
	var attacks: Array = []
	for entry in melee.get("attacks", []):
		if String(entry.get("kind", "")).begins_with("ATTACK"):
			attacks.append(entry)
	if not attacks.is_empty():
		var attack: Dictionary = attacks[_combo_index % attacks.size()]
		damage = int(attack.get("damage", damage))
		radius = float(attack.get("radius", radius))
		_combo_index = (_combo_index + 1) % attacks.size()
	_combo_timer = 1.2
	fire_timer = float(info.get("fire_interval", 0.48))

	_play_animation(str(melee.get("anim", "Sword_Slash")), true)
	_melee_duration = 0.42
	_melee_time = _melee_duration
	_melee_side = -_melee_side
	recoil = 0.08
	_melee_hit(damage, reach, radius)
	print("Melee: ", current_weapon_id, " dmg=", damage)


func _melee_hit(damage: int, reach: float, radius: float) -> void:
	if camera == null:
		return
	var forward := -camera.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		forward = -global_transform.basis.z
	forward = forward.normalized()
	var center := global_position + Vector3(0, 0.35, 0) + forward * (reach * 0.55)
	var shape := SphereShape3D.new()
	shape.radius = maxf(radius + 0.45, reach * 0.55)
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis.IDENTITY, center)
	params.exclude = [get_rid()]
	params.collide_with_bodies = true
	params.collide_with_areas = false
	var hits := get_world_3d().direct_space_state.intersect_shape(params, 16)
	for hit in hits:
		var node := hit.get("collider") as Node
		if node == null or node == self:
			continue
		if node.is_in_group("zombie") and node.has_method("take_damage"):
			node.call("take_damage", damage)


func do_throw() -> void:
	if camera == null:
		return
	fire_timer = float(info.get("fire_interval", 0.85))
	var dir := -camera.global_transform.basis.z
	# A small upward arc makes lobbed weapons feel like GTA throws.
	dir = (dir + Vector3.UP * 0.18).normalized()
	var settings := {
		"speed": float(info.get("throw_speed", 16.0)),
		"damage": int(info.get("throw_damage", 75)),
		"radius": float(info.get("explode_radius", 4.0)),
		"fuse": float(info.get("fuse", 2.5)),
		"gravity": float(info.get("throw_gravity", 9.8)),
		"contact": bool(info.get("explode_on_contact", false)),
		"color": _projectile_color(),
	}
	var speed := float(settings["speed"])
	_spawn_projectile(camera.global_position + dir * 0.4, dir * speed, settings)
	_play_animation(str(info.get("throw_anim", "Punch_Right")), true)
	_throw_duration = 0.35
	_throw_time = _throw_duration
	recoil = 0.10


func _spawn_weapon_projectile(projectile: Dictionary) -> void:
	if camera == null:
		return
	var dir := -camera.global_transform.basis.z
	var speed := float(projectile.get("speed", 35.0))
	var settings := {
		"speed": speed,
		"damage": int(projectile.get("damage", 75)),
		"radius": float(projectile.get("radius", 5.0)),
		"fuse": float(projectile.get("fuse", 6.0)),
		"gravity": float(projectile.get("gravity", 0.0)),
		"contact": bool(projectile.get("contact", true)),
		"color": Color(1.0, 0.55, 0.15),
	}
	_spawn_projectile(camera.global_position + dir * 0.6, dir * speed, settings)


func _spawn_projectile(pos: Vector3, vel: Vector3, settings: Dictionary) -> void:
	var projectile = ProjectileScene.new()
	var scene := get_tree().current_scene
	if scene == null:
		scene = get_parent()
	if scene == null:
		return
	scene.add_child(projectile)
	projectile.launch(pos, vel, settings, self)


func _projectile_color() -> Color:
	match current_weapon_id:
		"molotov":
			return Color(1.0, 0.45, 0.1)
		"teargas":
			return Color(0.6, 1.0, 0.6)
		"flare":
			return Color(1.0, 0.2, 0.1)
		"grenade":
			return Color(0.35, 0.45, 0.3)
		_:
			return Color(0.8, 0.8, 0.8)


func reload() -> void:
	if is_reloading or weapon_category != "Firearms":
		return
	if clip_max <= 0 or clip_ammo >= clip_max:
		return
	is_reloading = true
	reload_timer = reload_time
	print("Reloading ", current_weapon_id)


func get_status_text() -> String:
	if is_reloading:
		return "RELOADING"
	if weapon_category == "Firearms":
		if clip_max > 0:
			return str(clip_ammo) + " / " + str(clip_max)
		return "∞"
	if weapon_category == "Melee":
		return "MELEE"
	if weapon_category == "Thrown":
		return "THROW"
	return "READY"


func _show_muzzle_flash() -> void:
	flash_timer = 0.045
	if not flash_nodes.is_empty():
		for flash in flash_nodes:
			if is_instance_valid(flash):
				flash.visible = true
				flash.rotation = Vector3(randf_range(-0.18, 0.18), randf_range(-0.18, 0.18), randf_range(0.0, TAU))
	elif muzzle_flash != null:
		muzzle_flash.visible = true
		muzzle_flash.rotation = Vector3(randf_range(-0.4, 0.4), randf_range(0.0, TAU), randf_range(-0.4, 0.4))
	if muzzle_light != null:
		muzzle_light.visible = true


func _process(_delta: float) -> void:
	# Re-apply after the AnimationPlayer every frame: imported clips may carry
	# scale tracks that would otherwise reset these bones to 1.0.
	if _torso_hide_ready:
		_apply_torso_hide()


func _physics_process(delta: float) -> void:
	fire_timer = maxf(0.0, fire_timer - delta)
	_combo_timer = maxf(0.0, _combo_timer - delta)
	if is_reloading:
		reload_timer = maxf(0.0, reload_timer - delta)
		if reload_timer <= 0.0:
			is_reloading = false
			clip_ammo = clip_max
			print("Reloaded ", current_weapon_id)
	if is_firing and is_auto:
		_perform_attack()

	if flash_timer > 0.0:
		flash_timer -= delta
		if flash_timer <= 0.0:
			if muzzle_flash != null:
				muzzle_flash.visible = false
			for flash in flash_nodes:
				if is_instance_valid(flash):
					flash.visible = false
					flash.rotation = Vector3.ZERO
			if muzzle_light != null:
				muzzle_light.visible = false

	recoil = move_toward(recoil, 0.0, 1.5 * delta)
	_anim_clock += delta
	_melee_time = maxf(0.0, _melee_time - delta)
	_throw_time = maxf(0.0, _throw_time - delta)

	if camera_rig != null:
		# Camera sits at the hero's head height, slightly forward. The
		# SpringArm3D keeps its scene position (0,0,0) and zero length.
		camera_rig.global_position = global_position + Vector3(0.0, 0.65, -0.1)

	var input_vector := Vector2.ZERO
	if joystick != null and joystick.has_method("get_vector"):
		input_vector = joystick.call("get_vector")
	if input_vector.length_squared() < 0.001 and InputMap.has_action("move_left"):
		input_vector = Input.get_vector("move_left", "move_right", "move_up", "move_down")

	var cam_basis := Basis.IDENTITY
	if camera_rig != null:
		cam_basis = Basis(Vector3.UP, camera_rig.yaw)

	var forward := -cam_basis.z
	var right := cam_basis.x
	var direction := Vector3.ZERO

	if is_sprinting and not is_crouching and input_vector.length_squared() < 0.01:
		direction = Vector3(forward.x, 0, forward.z).normalized()
	else:
		direction = right * input_vector.x + forward * -input_vector.y
		if direction.length() > 1.0:
			direction = direction.normalized()
		elif direction.length_squared() > 0.0001:
			direction = direction.normalized()
		else:
			direction = Vector3.ZERO

	var move_mult := clampf(float(info.get("move_speed", 1.0)), 0.5, 1.2)
	var speed: float = WALK_SPEED * move_mult
	var sprinting_now := false
	if is_crouching:
		speed = CROUCH_SPEED
	elif is_ads:
		speed = ADS_SPEED * move_mult
	elif is_sprinting and direction.length_squared() > 0.01:
		speed = SPRINT_SPEED * move_mult
		sprinting_now = true
	elif is_sprinting and input_vector.length_squared() < 0.01:
		speed = SPRINT_SPEED * move_mult
		sprinting_now = true

	if sprinting_now:
		stamina = maxf(0.0, stamina - STAMINA_DRAIN * delta)
		if stamina <= 0.0:
			is_sprinting = false
	else:
		stamina = minf(STAMINA_MAX, stamina + STAMINA_REGEN * delta)

	var target := direction * speed
	velocity.x = move_toward(velocity.x, target.x, ACCELERATION * delta)
	velocity.z = move_toward(velocity.z, target.z, ACCELERATION * delta)
	velocity.y -= GRAVITY * delta

	_moving = direction.length_squared() > 0.01
	_update_body_facing(delta, direction)
	_update_weapon_pose(delta)
	move_and_slide()
	_update_hand_ik()
	_update_animations(delta)


## Turn the body toward the camera while aiming/firing/reloading so the weapon
## actually points where the crosshair is; otherwise face the move direction.
func _update_body_facing(delta: float, direction: Vector3) -> void:
	var target_yaw := rotation.y
	var combat_face := is_ads or is_firing or is_reloading
	if combat_face or (not _moving and weapon_category == "Firearms"):
		if camera_rig != null:
			var raw_yaw = camera_rig.get("yaw")
			if raw_yaw is float:
				target_yaw = float(raw_yaw)
	elif _moving:
		target_yaw = atan2(-direction.x, -direction.z)
	var turn_speed := 18.0 if (is_ads or is_firing) else 11.0
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(turn_speed * delta, 0.0, 1.0))


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("jump"):
		do_jump()

	if event is InputEventKey and not event.echo:
		if event.keycode == KEY_SHIFT:
			if event.pressed:
				if stamina > 0.0:
					set_sprint(true)
			else:
				is_sprinting = false
		elif event.keycode == KEY_CTRL:
			if event.pressed:
				is_crouching = not is_crouching
				set_crouch(is_crouching)
		elif event.keycode == KEY_F:
			if event.pressed:
				begin_fire()
			else:
				end_fire()
		elif event.keycode == KEY_Q:
			set_ads(event.pressed)
		elif event.keycode == KEY_R and event.pressed:
			reload()
		elif event.keycode == KEY_G and event.pressed:
			var hud := get_node_or_null("../HUD/UI")
			if hud != null and hud.has_method("toggle_weapon_menu"):
				hud.call("toggle_weapon_menu")

	# Mobile: screen taps must only control the camera — fire comes from the FIRE button.
	var mobile := OS.get_name() == "Android" or OS.get_name() == "iOS"
	if event is InputEventMouseButton and not mobile:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			set_ads(event.pressed)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				begin_fire()
			else:
				end_fire()
