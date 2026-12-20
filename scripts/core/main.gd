class_name MainController
extends Node3D

@export var initial_scenario: ScenarioData = preload("res://data/test_scenario.tres")

@onready var battle_state: BattleState = $BattleState
@onready var simulation: TacticalSimulation = $TacticalSimulation
@onready var world_3d: World3DView = $World3D
@onready var tactical_hud: TacticalHud = $HudLayer/TacticalHud


func _ready() -> void:
	simulation.bind_battle_state(battle_state)
	world_3d.bind_battle_state(battle_state)
	world_3d.bind_simulation(simulation)
	tactical_hud.bind_battle_state(battle_state)
	tactical_hud.bind_simulation(simulation)
	tactical_hud.interaction_mode_changed.connect(world_3d.set_interaction_mode)
	tactical_hud.show_undetected_changed.connect(world_3d.set_show_undetected)
	tactical_hud.reset_requested.connect(reset_scenario)

	if initial_scenario != null:
		battle_state.load_scenario(initial_scenario)


func reset_scenario() -> void:
	simulation.pause()
	tactical_hud.clear_event_log()
	if initial_scenario != null:
		battle_state.load_scenario(initial_scenario)
