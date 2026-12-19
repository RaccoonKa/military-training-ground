class_name MainController
extends Node3D

@export var initial_scenario: ScenarioData = preload("res://data/test_scenario.tres")

@onready var battle_state: BattleState = $BattleState
@onready var world_3d: World3DView = $World3D
@onready var tactical_hud: TacticalHud = $HudLayer/TacticalHud


func _ready() -> void:
	world_3d.bind_battle_state(battle_state)
	tactical_hud.bind_battle_state(battle_state)
	tactical_hud.interaction_mode_changed.connect(world_3d.set_interaction_mode)
	tactical_hud.show_undetected_changed.connect(world_3d.set_show_undetected)

	if initial_scenario != null:
		battle_state.load_scenario(initial_scenario)
