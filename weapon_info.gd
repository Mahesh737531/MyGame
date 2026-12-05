extends RefCounted

## Authoritative weapon data access. The heavy table lives in
## weapon_data.gd (generated from GTA:SA weapon.dat/melee.dat).

const WeaponData = preload("res://weapon_data.gd")


static func get_info(weapon_id: String) -> Dictionary:
	return WeaponData.WEAPONS.get(weapon_id, {})


static func get_hold(weapon_id: String) -> String:
	return str(get_info(weapon_id).get("hold", ""))


static func get_display_name(weapon_id: String) -> String:
	return str(get_info(weapon_id).get("name", weapon_id.replace("_", " ").capitalize()))


static func is_firearm(weapon_id: String) -> bool:
	return WeaponData.FIREARM_IDS.has(weapon_id)


static func get_firearms() -> Array[String]:
	return WeaponData.FIREARM_IDS


static func get_all_ids() -> Array[String]:
	return WeaponData.WEAPON_IDS


static func get_category(weapon_id: String) -> String:
	return str(get_info(weapon_id).get("category", ""))


static func get_fire_type(weapon_id: String) -> String:
	return str(get_info(weapon_id).get("fire_type", ""))

