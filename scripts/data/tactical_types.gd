class_name TacticalTypes
extends RefCounted

enum Faction {
	ALLY,
	ENEMY,
}

enum EntityType {
	SOLDIER,
	VEHICLE_BTR,
	VEHICLE_BMP,
	TRENCH,
	BARBED_WIRE,
	MINE,
}

enum SoldierRole {
	NONE,
	SQUAD_LEADER,
	GRENADIER,
	GRENADIER_ASSISTANT,
	MACHINE_GUNNER,
	RIFLEMAN,
}

enum ControlMode {
	MANUAL,
	AUTONOMOUS,
}
