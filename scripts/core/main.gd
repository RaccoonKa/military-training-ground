class_name MainController
extends Node3D

@export var initial_scenario: ScenarioData = preload("res://data/test_scenario.tres")
@export var demo_ms_squad_scenario: ScenarioData = preload("res://data/demo_ms_squad.tres")

@onready var battle_state: BattleState = $BattleState
@onready var simulation: TacticalSimulation = $TacticalSimulation
@onready var world_3d: World3DView = $World3D
@onready var tactical_hud: TacticalHud = $HudLayer/TacticalHud

var _active_scenario: ScenarioData = null


func _ready() -> void:
	_active_scenario = initial_scenario
	simulation.bind_battle_state(battle_state)
	world_3d.bind_battle_state(battle_state)
	world_3d.bind_simulation(simulation)
	tactical_hud.bind_battle_state(battle_state)
	tactical_hud.bind_simulation(simulation)
	tactical_hud.interaction_mode_changed.connect(world_3d.set_interaction_mode)
	tactical_hud.show_undetected_changed.connect(world_3d.set_show_undetected)
	tactical_hud.scenario_selected.connect(_on_scenario_selected)
	tactical_hud.reset_requested.connect(reset_scenario)

	if _active_scenario != null:
		battle_state.load_scenario(_active_scenario)
		simulation.set_simulation_mode(TacticalSimulation.SimulationMode.PLAYER_VS_AI)


func reset_scenario() -> void:
	simulation.pause()
	tactical_hud.clear_event_log()
	var scenario_to_load: ScenarioData = _active_scenario if _active_scenario != null else initial_scenario
	if scenario_to_load != null:
		battle_state.load_scenario(scenario_to_load)
		simulation.set_simulation_mode(TacticalSimulation.SimulationMode.PLAYER_VS_AI)


func load_scenario_by_index(index: int) -> void:
	if index == 1 and demo_ms_squad_scenario != null:
		_active_scenario = demo_ms_squad_scenario
	else:
		_active_scenario = initial_scenario
	reset_scenario()


func _on_scenario_selected(index: int) -> void:
	load_scenario_by_index(index)
