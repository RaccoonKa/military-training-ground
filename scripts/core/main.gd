class_name MainController
extends Node3D

@export var empty_scenario: ScenarioData = preload("res://data/empty_scenario.tres")
@export var initial_scenario: ScenarioData = preload("res://data/test_scenario.tres")

@onready var battle_state: BattleState = $BattleState
@onready var simulation: TacticalSimulation = $TacticalSimulation
@onready var world_3d: World3DView = $World3D
@onready var tactical_hud: TacticalHud = $HudLayer/TacticalHud

var _active_scenario: ScenarioData = null


func _ready() -> void:
	_active_scenario = empty_scenario if empty_scenario != null else initial_scenario
	simulation.bind_battle_state(battle_state)
	world_3d.bind_battle_state(battle_state)
	world_3d.bind_simulation(simulation)
	world_3d.placement_feedback.connect(tactical_hud.show_status_message)
	tactical_hud.bind_battle_state(battle_state)
	tactical_hud.bind_simulation(simulation)
	tactical_hud.bind_camera(world_3d.rts_camera)
	tactical_hud.interaction_mode_changed.connect(world_3d.set_interaction_mode)
	tactical_hud.placement_tool_changed.connect(world_3d.set_placement_tool)
	tactical_hud.show_undetected_changed.connect(world_3d.set_show_undetected)
	tactical_hud.scenario_selected.connect(_on_scenario_selected)
	tactical_hud.auto_deploy_requested.connect(auto_deploy_forces)
	tactical_hud.reset_requested.connect(reset_scenario)
	tactical_hud.menu_requested.connect(_on_menu_requested)

	if _active_scenario != null:
		battle_state.load_scenario(_active_scenario)
		simulation.set_simulation_mode(TacticalSimulation.SimulationMode.PLAYER_VS_AI)
		tactical_hud.set_selected_scenario_index(0)


func reset_scenario() -> void:
	simulation.pause()
	tactical_hud.clear_event_log()
	var scenario_to_load: ScenarioData = _active_scenario if _active_scenario != null else empty_scenario
	if scenario_to_load != null:
		battle_state.load_scenario(scenario_to_load)
		simulation.set_simulation_mode(TacticalSimulation.SimulationMode.PLAYER_VS_AI)


func auto_deploy_forces(rng: RandomNumberGenerator = null) -> String:
	simulation.pause()
	var is_ai_vs_ai: bool = simulation.simulation_mode == TacticalSimulation.SimulationMode.AI_VS_AI
	var summary: String = DeploymentRules.auto_deploy(battle_state, is_ai_vs_ai, rng)
	tactical_hud.show_status_message(summary)
	return summary


func load_scenario_by_index(index: int) -> void:
	if index == 1 and initial_scenario != null:
		_active_scenario = initial_scenario
	else:
		_active_scenario = empty_scenario if empty_scenario != null else initial_scenario
	tactical_hud.set_selected_scenario_index(index)
	reset_scenario()


func _on_scenario_selected(index: int) -> void:
	load_scenario_by_index(index)


func _on_menu_requested() -> void:
	simulation.pause()
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
