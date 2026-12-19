class_name MainController
extends Node3D

@export var initial_scenario: ScenarioData = preload("res://data/test_scenario.tres")

@onready var battle_state: BattleState = $BattleState
@onready var tactical_hud: TacticalHud = $HudLayer/TacticalHud


func _ready() -> void:
	tactical_hud.bind_battle_state(battle_state)
	if initial_scenario != null:
		battle_state.load_scenario(initial_scenario)
