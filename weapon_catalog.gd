extends RefCounted

## Weapon/equipment menu catalog generated from weapon_data.gd.

const WEAPONS: Array[Dictionary] = [
	# Firearms
	{"id": "ak47", "name": "AK-47", "category": "Firearms"},
	{"id": "colt45", "name": "Colt 45", "category": "Firearms"},
	{"id": "cuntgun", "name": "Country Rifle", "category": "Firearms"},
	{"id": "desert_eagle", "name": "Desert Eagle", "category": "Firearms"},
	{"id": "flame", "name": "Flame Thrower", "category": "Firearms"},
	{"id": "heatseek", "name": "Heat-Seeking RPG", "category": "Firearms"},
	{"id": "m4", "name": "M4", "category": "Firearms"},
	{"id": "mp5lng", "name": "MP5", "category": "Firearms"},
	{"id": "micro_uzi", "name": "Micro Uzi", "category": "Firearms"},
	{"id": "minigun", "name": "Minigun", "category": "Firearms"},
	{"id": "rocketla", "name": "Rocket Launcher", "category": "Firearms"},
	{"id": "shotgspa", "name": "SPAS-12", "category": "Firearms"},
	{"id": "sawnoff", "name": "Sawed-off Shotgun", "category": "Firearms"},
	{"id": "chromegun", "name": "Shotgun", "category": "Firearms"},
	{"id": "silenced", "name": "Silenced 9mm", "category": "Firearms"},
	{"id": "sniper", "name": "Sniper Rifle", "category": "Firearms"},
	{"id": "tec9", "name": "TEC-9", "category": "Firearms"},
	# Thrown
	{"id": "bomb", "name": "Bomb", "category": "Thrown"},
	{"id": "flare", "name": "Flare", "category": "Thrown"},
	{"id": "grenade", "name": "Grenade", "category": "Thrown"},
	{"id": "missile", "name": "Missile", "category": "Thrown"},
	{"id": "molotov", "name": "Molotov Cocktail", "category": "Thrown"},
	{"id": "satchel", "name": "Satchel Charge", "category": "Thrown"},
	{"id": "teargas", "name": "Tear Gas", "category": "Thrown"},
	# Melee
	{"id": "bat", "name": "Baseball Bat", "category": "Melee"},
	{"id": "brassknuckle", "name": "Brass Knuckles", "category": "Melee"},
	{"id": "gun_cane", "name": "Cane", "category": "Melee"},
	{"id": "chnsaw", "name": "Chainsaw", "category": "Melee"},
	{"id": "gun_dildo1", "name": "Dildo 1", "category": "Melee"},
	{"id": "gun_dildo2", "name": "Dildo 2", "category": "Melee"},
	{"id": "flowera", "name": "Flowers", "category": "Melee"},
	{"id": "flowerb", "name": "Flowers (Alt)", "category": "Melee"},
	{"id": "golfclub", "name": "Golf Club", "category": "Melee"},
	{"id": "katana", "name": "Katana", "category": "Melee"},
	{"id": "knifecur", "name": "Knife", "category": "Melee"},
	{"id": "nitestick", "name": "Nightstick", "category": "Melee"},
	{"id": "poolcue", "name": "Pool Cue", "category": "Melee"},
	{"id": "shovel", "name": "Shovel", "category": "Melee"},
	{"id": "gun_vibe1", "name": "Vibe 1", "category": "Melee"},
	{"id": "gun_vibe2", "name": "Vibe 2", "category": "Melee"},
	# Equipment
	{"id": "armour", "name": "Armour", "category": "Equipment"},
	{"id": "camera", "name": "Camera", "category": "Equipment"},
	{"id": "cellphone", "name": "Cellphone", "category": "Equipment"},
	{"id": "fire_ex", "name": "Fire Extinguisher", "category": "Equipment"},
	{"id": "gun_boxbig", "name": "Gift Box (Large)", "category": "Equipment"},
	{"id": "gun_boxwee", "name": "Gift Box (Small)", "category": "Equipment"},
	{"id": "irgoggles", "name": "IR Goggles", "category": "Equipment"},
	{"id": "jetpack", "name": "Jetpack", "category": "Equipment"},
	{"id": "nvgoggles", "name": "NV Goggles", "category": "Equipment"},
	{"id": "parachute", "name": "Parachute", "category": "Equipment"},
	{"id": "gun_para", "name": "Parachute Pack", "category": "Equipment"},
	{"id": "spraycan", "name": "Spray Can", "category": "Equipment"},
]


static func get_weapons() -> Array[Dictionary]:
	return WEAPONS

