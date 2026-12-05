extends RefCounted

## Catalog of all GLB weapon/equipment models bundled in assets/guns.

const WEAPONS: Array[Dictionary] = [
	# Firearms
	{"id": "ak47", "name": "AK-47", "category": "Firearms"},
	{"id": "chromegun", "name": "Shotgun", "category": "Firearms"},
	{"id": "colt45", "name": "Colt 45", "category": "Firearms"},
	{"id": "cuntgun", "name": "Country Rifle", "category": "Firearms"},
	{"id": "desert_eagle", "name": "Desert Eagle", "category": "Firearms"},
	{"id": "flame", "name": "Flame Thrower", "category": "Firearms"},
	{"id": "heatseek", "name": "Heat-Seeking RPG", "category": "Firearms"},
	{"id": "m4", "name": "M4", "category": "Firearms"},
	{"id": "micro_uzi", "name": "Micro Uzi", "category": "Firearms"},
	{"id": "minigun", "name": "Minigun", "category": "Firearms"},
	{"id": "mp5lng", "name": "MP5", "category": "Firearms"},
	{"id": "rocketla", "name": "Rocket Launcher", "category": "Firearms"},
	{"id": "sawnoff", "name": "Sawed-off Shotgun", "category": "Firearms"},
	{"id": "shotgspa", "name": "SPAS-12", "category": "Firearms"},
	{"id": "silenced", "name": "Silenced 9mm", "category": "Firearms"},
	{"id": "sniper", "name": "Sniper Rifle", "category": "Firearms"},
	{"id": "tec9", "name": "TEC-9", "category": "Firearms"},
	# Thrown
	{"id": "bomb", "name": "Bomb", "category": "Thrown"},
	{"id": "flare", "name": "Flare", "category": "Thrown"},
	{"id": "grenade", "name": "Grenade", "category": "Thrown"},
	{"id": "missile", "name": "Missile", "category": "Thrown"},
	{"id": "molotov", "name": "Molotov", "category": "Thrown"},
	{"id": "satchel", "name": "Satchel", "category": "Thrown"},
	{"id": "teargas", "name": "Teargas", "category": "Thrown"},
	# Melee
	{"id": "bat", "name": "Bat", "category": "Melee"},
	{"id": "brassknuckle", "name": "Brassknuckle", "category": "Melee"},
	{"id": "chnsaw", "name": "Chnsaw", "category": "Melee"},
	{"id": "flowera", "name": "Flowera", "category": "Melee"},
	{"id": "flowerb", "name": "Flowerb", "category": "Melee"},
	{"id": "golfclub", "name": "Golfclub", "category": "Melee"},
	{"id": "gun_cane", "name": "Gun Cane", "category": "Melee"},
	{"id": "gun_dildo1", "name": "Gun Dildo1", "category": "Melee"},
	{"id": "gun_dildo2", "name": "Gun Dildo2", "category": "Melee"},
	{"id": "gun_vibe1", "name": "Gun Vibe1", "category": "Melee"},
	{"id": "gun_vibe2", "name": "Gun Vibe2", "category": "Melee"},
	{"id": "katana", "name": "Katana", "category": "Melee"},
	{"id": "knifecur", "name": "Knifecur", "category": "Melee"},
	{"id": "nitestick", "name": "Nitestick", "category": "Melee"},
	{"id": "poolcue", "name": "Poolcue", "category": "Melee"},
	{"id": "shovel", "name": "Shovel", "category": "Melee"},
	# Equipment
	{"id": "armour", "name": "Armour", "category": "Equipment"},
	{"id": "camera", "name": "Camera", "category": "Equipment"},
	{"id": "cellphone", "name": "Cellphone", "category": "Equipment"},
	{"id": "fire_ex", "name": "Fire Ex", "category": "Equipment"},
	{"id": "gun_boxbig", "name": "Gun Boxbig", "category": "Equipment"},
	{"id": "gun_boxwee", "name": "Gun Boxwee", "category": "Equipment"},
	{"id": "gun_para", "name": "Gun Para", "category": "Equipment"},
	{"id": "irgoggles", "name": "Irgoggles", "category": "Equipment"},
	{"id": "jetpack", "name": "Jetpack", "category": "Equipment"},
	{"id": "nvgoggles", "name": "Nvgoggles", "category": "Equipment"},
	{"id": "parachute", "name": "Parachute", "category": "Equipment"},
	{"id": "spraycan", "name": "Spraycan", "category": "Equipment"},
]


static func get_weapons() -> Array[Dictionary]:
	return WEAPONS
