class_name SoldierAnimator3D
extends RefCounted

const RUN_CYCLE_SPEED: float = 9.2
const IDLE_BREATH_SPEED: float = 2.1
const BLEND_SPEED: float = 8.5
const AIM_BLEND_SPEED: float = 10.5
const RECOIL_DECAY_SPEED: float = 7.5
const FIRE_AIM_HOLD_SECONDS: float = 1.35

var _skeleton: Skeleton3D = null
var _model_mount: Node3D = null
var _base_mount_pos: Vector3 = Vector3.ZERO
var _hips_bounce_scale: float = 48.0

var _bones: Dictionary[String, int] = {}
var _base_rot: Dictionary[int, Quaternion] = {}
var _base_pos: Dictionary[int, Vector3] = {}
var _parent_world_basis: Dictionary[int, Basis] = {}

var _phase: float = 0.0
var _run_blend: float = 0.0
var _aim_blend: float = 0.0
var _recoil: float = 0.0
var _fire_hold_timer: float = 0.0

var _is_dead: bool = false
var _death_progress: float = 0.0
var _death_duration: float = 0.50
var _death_style: int = 0
var _death_target_euler: Vector3 = Vector3.ZERO
var _death_drop_y: float = 0.16
var _death_limbs: Dictionary[String, float] = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()


func setup(skeleton: Skeleton3D, model_mount: Node3D, seed_id: int = 0) -> void:
	_skeleton = skeleton
	_model_mount = model_mount
	_bones.clear()
	_base_rot.clear()
	_base_pos.clear()
	_parent_world_basis.clear()

	if _model_mount != null:
		_base_mount_pos = _model_mount.position
	if seed_id > 0:
		_phase = fmod(float(seed_id) * 1.73205, TAU)
	else:
		_phase = _rng.randf_range(0.0, TAU)

	if _skeleton == null:
		return

	# Match key rig bones by prefix/substring so animator stays resilient to suffix numbering
	var key_patterns: Dictionary[String, String] = {
		"hips": "hips",
		"spine": "spine",
		"chest": "chest",
		"head": "head_",
		"upleg_l": "upleg.l",
		"leg_l": "leg.l",
		"foot_l": "foot.l",
		"upleg_r": "upleg.r",
		"leg_r": "leg.r",
		"foot_r": "foot.r",
		"shoulder_l": "shoulder.l",
		"arm_l": "arm.l",
		"forearm_l": "forearm.l",
		"hand_l": "hand.l",
		"shoulder_r": "shoulder.r",
		"arm_r": "arm.r",
		"forearm_r": "forearm.r",
		"hand_r": "hand.r",
	}

	var bone_count: int = _skeleton.get_bone_count()
	for key: String in key_patterns.keys():
		var pat: String = key_patterns[key]
		for bi: int in range(bone_count):
			var bname: String = _skeleton.get_bone_name(bi).to_lower()
			if bname.contains("end"):
				continue
			if key == "leg_l" and bname.contains("upleg"):
				continue
			if key == "leg_r" and bname.contains("upleg"):
				continue
			if key == "arm_l" and bname.contains("forearm"):
				continue
			if key == "arm_r" and bname.contains("forearm"):
				continue
			if bname.contains(pat):
				_bones[key] = bi
				break

	# Cache base standing pose rotations, positions, and parent world bases
	for bi: int in _bones.values():
		_base_rot[bi] = _skeleton.get_bone_pose_rotation(bi)
		_base_pos[bi] = _skeleton.get_bone_pose_position(bi)
		var p_idx: int = _skeleton.get_bone_parent(bi)
		if p_idx >= 0:
			_parent_world_basis[bi] = _skeleton.get_bone_global_pose(p_idx).basis.orthonormalized()
		else:
			_parent_world_basis[bi] = Basis.IDENTITY

	# Scale hip bounce proportionally to skeleton height (soldier.glb hips ~1294 units -> ~0.06m bounce)
	var hips_idx: int = _bones.get("hips", -1)
	if hips_idx >= 0:
		var hips_y: float = absf(_skeleton.get_bone_global_pose(hips_idx).origin.y)
		if hips_y > 10.0:
			_hips_bounce_scale = hips_y * 0.055
		else:
			_hips_bounce_scale = 0.055


func set_dead(dead: bool, custom_rng: RandomNumberGenerator = null) -> void:
	if _is_dead == dead:
		return
	_is_dead = dead
	if not _is_dead:
		_death_progress = 0.0
		_run_blend = 0.0
		_aim_blend = 0.0
		_recoil = 0.0
		_fire_hold_timer = 0.0
		_restore_base_pose()
		return

	var r: RandomNumberGenerator = custom_rng if custom_rng != null else _rng
	_death_progress = 0.0
	_death_duration = r.randf_range(0.42, 0.62)
	_death_style = r.randi_range(0, 3)

	# 4 distinct randomized fall directions (backward, forward, left side, right side) + yaw spin
	var extra_yaw: float = deg_to_rad(r.randf_range(-38.0, 38.0))
	match _death_style:
		0:
			# Fall backward onto back
			_death_target_euler = Vector3(deg_to_rad(r.randf_range(-90.0, -82.0)), extra_yaw, deg_to_rad(r.randf_range(-14.0, 14.0)))
			_death_drop_y = r.randf_range(0.14, 0.22)
		1:
			# Collapse forward face-down
			_death_target_euler = Vector3(deg_to_rad(r.randf_range(82.0, 90.0)), extra_yaw, deg_to_rad(r.randf_range(-14.0, 14.0)))
			_death_drop_y = r.randf_range(0.14, 0.22)
		2:
			# Fall onto left side
			_death_target_euler = Vector3(deg_to_rad(r.randf_range(-18.0, 18.0)), extra_yaw, deg_to_rad(r.randf_range(80.0, 88.0)))
			_death_drop_y = r.randf_range(0.18, 0.26)
		_:
			# Fall onto right side
			_death_target_euler = Vector3(deg_to_rad(r.randf_range(-18.0, 18.0)), extra_yaw, deg_to_rad(r.randf_range(-88.0, -80.0)))
			_death_drop_y = r.randf_range(0.18, 0.26)

	# Randomize final slumped limb sprawl so no two fallen soldiers look identical
	_death_limbs = {
		"upleg_l_x": deg_to_rad(r.randf_range(-34.0, 18.0)),
		"upleg_l_z": deg_to_rad(r.randf_range(-18.0, 10.0)),
		"leg_l_x": deg_to_rad(r.randf_range(12.0, 58.0)),
		"upleg_r_x": deg_to_rad(r.randf_range(-34.0, 18.0)),
		"upleg_r_z": deg_to_rad(r.randf_range(-10.0, 18.0)),
		"leg_r_x": deg_to_rad(r.randf_range(12.0, 58.0)),
		"arm_l_x": deg_to_rad(r.randf_range(-42.0, 26.0)),
		"arm_l_z": deg_to_rad(r.randf_range(-35.0, 18.0)),
		"arm_r_x": deg_to_rad(r.randf_range(-42.0, 26.0)),
		"arm_r_z": deg_to_rad(r.randf_range(-18.0, 35.0)),
		"spine_x": deg_to_rad(r.randf_range(-16.0, 22.0)),
		"head_y": deg_to_rad(r.randf_range(-32.0, 32.0)),
	}


func trigger_shot() -> void:
	if _is_dead:
		return
	_fire_hold_timer = FIRE_AIM_HOLD_SECONDS
	_recoil = 1.0


func step(delta: float, is_moving: bool, is_aiming: bool, sim_running: bool) -> void:
	if delta <= 0.0:
		return

	if _is_dead:
		_step_death_fall(delta)
		return

	if not sim_running:
		# Keep clean standing pose while simulation is paused
		_apply_live_pose()
		return

	if _fire_hold_timer > 0.0:
		_fire_hold_timer = maxf(_fire_hold_timer - delta, 0.0)
	if _recoil > 0.0:
		_recoil = maxf(_recoil - delta * RECOIL_DECAY_SPEED, 0.0)

	var target_run: float = 1.0 if is_moving else 0.0
	var target_aim: float = 1.0 if (is_aiming or _fire_hold_timer > 0.0) else 0.0

	_run_blend = lerpf(_run_blend, target_run, clampf(delta * BLEND_SPEED, 0.0, 1.0))
	_aim_blend = lerpf(_aim_blend, target_aim, clampf(delta * AIM_BLEND_SPEED, 0.0, 1.0))

	var phase_rate: float = lerpf(IDLE_BREATH_SPEED, RUN_CYCLE_SPEED, _run_blend)
	_phase = fposmod(_phase + delta * phase_rate, TAU)

	_apply_live_pose()


func is_dead() -> bool:
	return _is_dead


func get_run_blend() -> float:
	return _run_blend


func get_aim_blend() -> float:
	return _aim_blend


func get_recoil() -> float:
	return _recoil


func get_death_progress() -> float:
	return _death_progress


func get_death_style() -> int:
	return _death_style


func get_death_euler_rad() -> Vector3:
	return _death_target_euler


func _restore_base_pose() -> void:
	if _model_mount != null:
		_model_mount.position = _base_mount_pos
		_model_mount.rotation = Vector3.ZERO
	if _skeleton == null:
		return
	for bi: int in _base_rot.keys():
		_skeleton.set_bone_pose_rotation(bi, _base_rot[bi])
		_skeleton.set_bone_pose_position(bi, _base_pos[bi])


func _apply_live_pose() -> void:
	if _model_mount != null:
		_model_mount.position = _base_mount_pos
		_model_mount.rotation = Vector3.ZERO
	if _skeleton == null:
		return

	var s: float = sin(_phase)
	var c: float = cos(_phase)
	var run: float = _run_blend
	var aim: float = _aim_blend
	var idle: float = 1.0 - run
	var breath: float = sin(_phase) * 0.025 * idle

	# 1. Hips vertical running bounce + subtle side sway
	var hips_idx: int = _bones.get("hips", -1)
	if hips_idx >= 0 and _base_pos.has(hips_idx):
		var bounce: float = absf(s) * _hips_bounce_scale * run
		_skeleton.set_bone_pose_position(hips_idx, _base_pos[hips_idx] + Vector3(0.0, bounce, 0.0))
		_set_bone_world_euler(hips_idx, Vector3(0.0, -s * 0.14 * run, s * 0.06 * run))

	# 2. Legs: energetic counter-phase stride & backward knee bend during run
	var stride_l: float = s * run
	var stride_r: float = -s * run
	# Positive X rotation swings leg backward; negative X swings thigh forward (+Z)
	var upleg_l_x: float = -stride_l * 0.72
	var upleg_r_x: float = -stride_r * 0.72
	# Knees bend strictly backward (+X) especially on the recovery/swing phase
	var knee_l_x: float = (maxf(0.0, -c) * 0.95 + maxf(0.0, stride_l) * 0.35) * run
	var knee_r_x: float = (maxf(0.0, c) * 0.95 + maxf(0.0, stride_r) * 0.35) * run
	var foot_l_x: float = (-0.25 * maxf(0.0, stride_l) + 0.32 * maxf(0.0, -stride_l)) * run
	var foot_r_x: float = (-0.25 * maxf(0.0, stride_r) + 0.32 * maxf(0.0, -stride_r)) * run

	_set_bone_world_euler(_bones.get("upleg_l", -1), Vector3(upleg_l_x, 0.0, 0.0))
	_set_bone_world_euler(_bones.get("leg_l", -1), Vector3(knee_l_x, 0.0, 0.0))
	_set_bone_world_euler(_bones.get("foot_l", -1), Vector3(foot_l_x, 0.0, 0.0))
	_set_bone_world_euler(_bones.get("upleg_r", -1), Vector3(upleg_r_x, 0.0, 0.0))
	_set_bone_world_euler(_bones.get("leg_r", -1), Vector3(knee_r_x, 0.0, 0.0))
	_set_bone_world_euler(_bones.get("foot_r", -1), Vector3(foot_r_x, 0.0, 0.0))

	# 3. Torso & head: lean forward when running, square shoulders & brace when aiming/shooting
	var recoil_kick: float = _recoil
	var spine_x: float = 0.22 * run + 0.08 * aim + breath - 0.05 * recoil_kick
	var chest_y: float = s * 0.16 * run * (1.0 - aim * 0.65) + 0.18 * aim
	var chest_x: float = 0.08 * run + 0.06 * aim - 0.07 * recoil_kick
	_set_bone_world_euler(_bones.get("spine", -1), Vector3(spine_x, 0.0, 0.0))
	_set_bone_world_euler(_bones.get("chest", -1), Vector3(chest_x, chest_y, 0.0))
	_set_bone_world_euler(_bones.get("head", -1), Vector3(-0.14 * run + 0.10 * aim, -chest_y * 0.65, 0.0))

	# 4. Arms & weapon: carry bob while running, raise & extend weapon forward when aiming/shooting!
	var arm_bob: float = s * 0.18 * run * (1.0 - aim * 0.7)
	# Negative X raises arms forward (+Z) and up toward shoulder sightline; recoil kicks back (+X)
	var arm_r_x: float = -0.58 * aim + arm_bob + 0.20 * recoil_kick + breath * 0.6
	var arm_l_x: float = -0.66 * aim - arm_bob * 0.7 + 0.18 * recoil_kick + breath * 0.6
	var arm_r_y: float = 0.14 * aim
	var arm_l_y: float = -0.16 * aim
	var forearm_r_x: float = -0.22 * aim + 0.14 * recoil_kick
	var forearm_l_x: float = -0.26 * aim + 0.12 * recoil_kick

	_set_bone_world_euler(_bones.get("arm_r", -1), Vector3(arm_r_x, arm_r_y, 0.0))
	_set_bone_world_euler(_bones.get("forearm_r", -1), Vector3(forearm_r_x, 0.0, 0.0))
	_set_bone_world_euler(_bones.get("arm_l", -1), Vector3(arm_l_x, arm_l_y, 0.0))
	_set_bone_world_euler(_bones.get("forearm_l", -1), Vector3(forearm_l_x, 0.0, 0.0))


func _step_death_fall(delta: float) -> void:
	if _death_progress < 1.0:
		_death_progress = minf(1.0, _death_progress + delta / maxf(_death_duration, 0.1))

	# Gravity-like ease-in acceleration with soft settle on ground impact
	var t: float = _death_progress
	var fall_t: float = t * t * (2.0 - t)
	var impact_t: float = clampf(t * t * 1.15, 0.0, 1.0)

	if _model_mount != null:
		_model_mount.rotation = _death_target_euler * impact_t
		_model_mount.position = _base_mount_pos + Vector3(0.0, _death_drop_y * impact_t, 0.0)

	if _skeleton == null:
		return

	var hips_idx: int = _bones.get("hips", -1)
	if hips_idx >= 0 and _base_pos.has(hips_idx):
		_skeleton.set_bone_pose_position(hips_idx, _base_pos[hips_idx])

	_set_bone_world_euler(_bones.get("upleg_l", -1), Vector3(
		float(_death_limbs.get("upleg_l_x", 0.0)) * fall_t,
		0.0,
		float(_death_limbs.get("upleg_l_z", 0.0)) * fall_t
	))
	_set_bone_world_euler(_bones.get("leg_l", -1), Vector3(float(_death_limbs.get("leg_l_x", 0.0)) * fall_t, 0.0, 0.0))
	_set_bone_world_euler(_bones.get("upleg_r", -1), Vector3(
		float(_death_limbs.get("upleg_r_x", 0.0)) * fall_t,
		0.0,
		float(_death_limbs.get("upleg_r_z", 0.0)) * fall_t
	))
	_set_bone_world_euler(_bones.get("leg_r", -1), Vector3(float(_death_limbs.get("leg_r_x", 0.0)) * fall_t, 0.0, 0.0))
	_set_bone_world_euler(_bones.get("arm_l", -1), Vector3(
		float(_death_limbs.get("arm_l_x", 0.0)) * fall_t,
		0.0,
		float(_death_limbs.get("arm_l_z", 0.0)) * fall_t
	))
	_set_bone_world_euler(_bones.get("arm_r", -1), Vector3(
		float(_death_limbs.get("arm_r_x", 0.0)) * fall_t,
		0.0,
		float(_death_limbs.get("arm_r_z", 0.0)) * fall_t
	))
	_set_bone_world_euler(_bones.get("spine", -1), Vector3(float(_death_limbs.get("spine_x", 0.0)) * fall_t, 0.0, 0.0))
	_set_bone_world_euler(_bones.get("head", -1), Vector3(0.0, float(_death_limbs.get("head_y", 0.0)) * fall_t, 0.0))


func _set_bone_world_euler(bone_idx: int, world_euler: Vector3) -> void:
	if bone_idx < 0 or not _base_rot.has(bone_idx):
		return
	var p_basis: Basis = _parent_world_basis.get(bone_idx, Basis.IDENTITY)
	var inv_p: Basis = p_basis.inverse()
	var delta_q: Quaternion = Quaternion.IDENTITY
	if not is_zero_approx(world_euler.y):
		delta_q = Quaternion((inv_p * Vector3.UP).normalized(), world_euler.y) * delta_q
	if not is_zero_approx(world_euler.x):
		delta_q = Quaternion((inv_p * Vector3.RIGHT).normalized(), world_euler.x) * delta_q
	if not is_zero_approx(world_euler.z):
		delta_q = Quaternion((inv_p * Vector3.BACK).normalized(), world_euler.z) * delta_q
	_skeleton.set_bone_pose_rotation(bone_idx, delta_q * _base_rot[bone_idx])
