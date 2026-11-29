class_name PlayerController
extends CharacterBody3D
## Nhân vật chính 3D Action RPG: di chuyển 8 hướng/analog theo góc nhìn Camera, Walk/Run/Sprint, Nhảy/Rơi/Tiếp đất, Combo 3 đòn, Né bất tử (i-frames), 3 Kỹ năng, Trúng đòn và Chết.

signal hp_changed(current_hp: float, max_hp: float)
signal energy_changed(current_energy: float, max_energy: float)
signal exp_changed(current_exp: int, required_exp: int, level: int)
signal leveled_up(new_level: int, stats_snapshot: Dictionary)
signal skill_cooldown_updated(skill_key: String, remaining: float, duration: float, cost: float)
signal player_died()
signal attack_swing_started(combo_step: int)
signal skill_cast_started(skill_index: int)

enum ActionState {
	LOCOMOTION,
	LANDING,
	ATTACK_COMBO,
	DODGE,
	SKILL,
	HIT_REACTION,
	DEAD,
}

@export var walk_speed: float = 2.6
@export var run_speed: float = 5.6
@export var sprint_speed: float = 8.1
@export var acceleration: float = 18.0
@export var air_control_accel: float = 8.5
@export var jump_velocity: float = 7.4
@export var gravity_scale: float = 19.5
@export var dodge_speed: float = 11.2
@export var dodge_duration: float = 0.42
@export var dodge_iframe_duration: float = 0.34
@export var dodge_cooldown: float = 0.85

var visual_pivot: Node3D
var animator: PlayerAnimator
var camera_rig: ThirdPersonCamera
var combat_node: Node # Gắn nối mở rộng ở Giai đoạn 3 (SkillController & Hitbox3D)
var stats_node: Node  # Gắn nối mở rộng ở Giai đoạn 6 (RPGStats)

var action_state: ActionState = ActionState.LOCOMOTION
var joystick_vector: Vector2 = Vector2.ZERO
var joystick_sprint: bool = false

# Chỉ số chiến đấu thực tế (đồng bộ trực tiếp với RPGStats ở Giai đoạn 6)
var level: int = 1
var current_exp: int = 0
var exp_to_next: int = 100
var max_hp: float = 220.0
var current_hp: float = 220.0
var max_energy: float = 100.0
var current_energy: float = 100.0
var energy_regen_per_sec: float = 7.5
var base_attack: float = 28.0
var base_defense: float = 10.0
var crit_chance: float = 0.15
var crit_multiplier: float = 1.75
var bonus_attack: float = 0.0
var bonus_defense: float = 0.0
var bonus_crit: float = 0.0

# Biến điều phối Combo, Né, Kỹ năng & Tiếp đất
var combo_step: int = 0
var _combo_buffered: bool = false
var _state_timer: float = 0.0
var _iframe_timer: float = 0.0
var _dodge_cd_timer: float = 0.0
var _dodge_direction: Vector3 = Vector3.FORWARD
var _was_on_floor: bool = true
var _footstep_accum: float = 0.0
var _active_skill_idx: int = 0

var skill_defs := {
	"skill_1": {"name": "Vòng Xoáy Kiếm Khí", "cd": 5.0, "rem": 0.0, "cost": 20.0, "mult": 1.85, "duration": 0.62},
	"skill_2": {"name": "Kiếm Quang Phá Không", "cd": 7.0, "rem": 0.0, "cost": 28.0, "mult": 2.15, "duration": 0.56},
	"skill_3": {"name": "Thiên Phạt Lôi Kiếm", "cd": 12.0, "rem": 0.0, "cost": 45.0, "mult": 3.40, "duration": 0.82},
}

func _ready() -> void:
	add_to_group("player")
	collision_layer = 2 # Lớp Player
	collision_mask = 1 | 4 # Va chạm World & Enemy

	visual_pivot = get_node_or_null("VisualPivot") as Node3D
	if not visual_pivot:
		visual_pivot = Node3D.new()
		visual_pivot.name = "VisualPivot"
		add_child(visual_pivot)

	animator = visual_pivot.get_node_or_null("PlayerAnimator") as PlayerAnimator
	if not animator:
		animator = PlayerAnimator.new()
		animator.name = "PlayerAnimator"
		visual_pivot.add_child(animator)
	if not animator.action_animation_finished.is_connected(_on_action_anim_finished):
		animator.action_animation_finished.connect(_on_action_anim_finished)

	combat_node = get_node_or_null("SkillController")
	stats_node = get_node_or_null("RPGStats")

	hp_changed.emit(current_hp, max_hp)
	energy_changed.emit(current_energy, max_energy)
	exp_changed.emit(current_exp, exp_to_next, level)

func set_camera_rig(rig: ThirdPersonCamera) -> void:
	camera_rig = rig
	if camera_rig:
		camera_rig.set_follow_target(self)

func set_joystick_input(vec: Vector2, sprinting: bool) -> void:
	joystick_vector = vec
	joystick_sprint = sprinting

func is_invincible() -> bool:
	return _iframe_timer > 0.0 or action_state == ActionState.DEAD

func get_total_attack() -> float:
	return base_attack + bonus_attack

func get_total_defense() -> float:
	return base_defense + bonus_defense

func get_total_crit_chance() -> float:
	return clampf(crit_chance + bonus_crit, 0.0, 0.85)

func handle_touch_action(action_name: String) -> void:
	if action_state == ActionState.DEAD:
		return
	match action_name:
		"attack":
			request_attack()
		"dodge":
			request_dodge()
		"jump":
			request_jump()
		"skill_1", "skill_2", "skill_3":
			request_skill(action_name)

func request_jump() -> bool:
	if action_state == ActionState.DEAD or action_state == ActionState.DODGE or action_state == ActionState.SKILL:
		return false
	if is_on_floor():
		action_state = ActionState.LOCOMOTION
		velocity.y = jump_velocity
		animator.play_state("jump", 0.08, 1.15, true)
		_play_sfx("jump")
		return true
	return false

func request_attack() -> bool:
	if action_state == ActionState.DEAD or action_state == ActionState.DODGE or action_state == ActionState.SKILL:
		return false
	if action_state == ActionState.ATTACK_COMBO:
		if combo_step < 3:
			_combo_buffered = true
		return true
	combo_step = 1
	_start_combo_step(combo_step)
	return true

func _start_combo_step(step: int) -> void:
	action_state = ActionState.ATTACK_COMBO
	_combo_buffered = false
	var move_dir := _compute_world_move_direction()
	if move_dir.length_squared() > 0.01:
		visual_pivot.rotation.y = atan2(move_dir.x, move_dir.z)

	var forward := Vector3(sin(visual_pivot.rotation.y), 0.0, cos(visual_pivot.rotation.y))
	velocity.x = forward.x * (2.8 + step * 0.6)
	velocity.z = forward.z * (2.8 + step * 0.6)

	var anim_key := "attack_%d" % clampi(step, 1, 3)
	var spd := 1.28 if step < 3 else 1.15
	_state_timer = 0.44 if step < 3 else 0.58
	animator.play_state(anim_key, 0.08, spd, true)
	_play_sfx("sword_swing_%d" % clampi(step, 1, 3))
	attack_swing_started.emit(step)
	if combat_node and combat_node.has_method("execute_combo_hit"):
		combat_node.call("execute_combo_hit", step)

func request_dodge() -> bool:
	if action_state == ActionState.DEAD or action_state == ActionState.DODGE or _dodge_cd_timer > 0.0:
		return false
	action_state = ActionState.DODGE
	_state_timer = dodge_duration
	_iframe_timer = dodge_iframe_duration
	_dodge_cd_timer = dodge_cooldown
	skill_cooldown_updated.emit("dodge", _dodge_cd_timer, dodge_cooldown, 0.0)

	var dir := _compute_world_move_direction()
	if dir.length_squared() < 0.01:
		dir = Vector3(sin(visual_pivot.rotation.y), 0.0, cos(visual_pivot.rotation.y))
	_dodge_direction = dir.normalized()
	visual_pivot.rotation.y = atan2(_dodge_direction.x, _dodge_direction.z)
	animator.play_state("dodge", 0.06, 1.35, true)
	_play_sfx("dodge")
	return true

func request_skill(skill_key: String) -> bool:
	if not skill_defs.has(skill_key):
		return false
	if action_state == ActionState.DEAD or action_state == ActionState.DODGE or action_state == ActionState.SKILL:
		return false
	var sdef: Dictionary = skill_defs[skill_key]
	if float(sdef["rem"]) > 0.0:
		return false
	var cost := float(sdef["cost"])
	if current_energy < cost:
		return false

	# Trừ năng lượng & kích hoạt hồi chiêu nghiêm ngặt (chống spam kỹ năng)
	current_energy = maxf(0.0, current_energy - cost)
	energy_changed.emit(current_energy, max_energy)
	sdef["rem"] = float(sdef["cd"])
	skill_cooldown_updated.emit(skill_key, float(sdef["rem"]), float(sdef["cd"]), cost)

	action_state = ActionState.SKILL
	_state_timer = float(sdef["duration"])
	_active_skill_idx = int(skill_key.trim_prefix("skill_"))

	var move_dir := _compute_world_move_direction()
	if move_dir.length_squared() > 0.01:
		visual_pivot.rotation.y = atan2(move_dir.x, move_dir.z)

	animator.play_state(skill_key, 0.08, 1.22, true)
	_play_sfx(skill_key)
	skill_cast_started.emit(_active_skill_idx)
	if combat_node and combat_node.has_method("execute_skill"):
		combat_node.call("execute_skill", _active_skill_idx, sdef)
	return true

func apply_damage(raw_damage: float, attacker_pos: Vector3 = Vector3.ZERO) -> float:
	if is_invincible() or action_state == ActionState.DEAD:
		return 0.0
	var mitigation := 100.0 / (100.0 + maxf(0.0, get_total_defense()))
	var final_dmg := maxf(1.0, roundf(raw_damage * mitigation))
	current_hp = maxf(0.0, current_hp - final_dmg)
	hp_changed.emit(current_hp, max_hp)

	if current_hp <= 0.0:
		_enter_death()
		return final_dmg

	_iframe_timer = 0.22
	if action_state != ActionState.SKILL:
		action_state = ActionState.HIT_REACTION
		_state_timer = 0.28
		animator.play_state("hit", 0.06, 1.25, true)
		if attacker_pos != Vector3.ZERO:
			var push := (global_position - attacker_pos)
			push.y = 0.0
			if push.length_squared() > 0.001:
				velocity.x = push.normalized().x * 3.8
				velocity.z = push.normalized().z * 3.8
	_play_sfx("player_hurt")
	return final_dmg

func heal(amount: float) -> void:
	if action_state == ActionState.DEAD:
		return
	current_hp = minf(max_hp, current_hp + amount)
	hp_changed.emit(current_hp, max_hp)

func restore_energy(amount: float) -> void:
	if action_state == ActionState.DEAD:
		return
	current_energy = minf(max_energy, current_energy + amount)
	energy_changed.emit(current_energy, max_energy)

func gain_experience(exp_amount: int) -> void:
	if exp_amount <= 0 or action_state == ActionState.DEAD:
		return
	current_exp += exp_amount
	while current_exp >= exp_to_next:
		current_exp -= exp_to_next
		level += 1
		exp_to_next = int(roundf(100.0 * pow(float(level), 1.35)))
		max_hp += 28.0
		max_energy += 10.0
		base_attack += 5.5
		base_defense += 2.2
		crit_chance = minf(0.55, crit_chance + 0.012)
		current_hp = max_hp
		current_energy = max_energy
		hp_changed.emit(current_hp, max_hp)
		energy_changed.emit(current_energy, max_energy)
		_play_sfx("level_up")
		CombatVFXFactory.spawn_level_up_burst(get_tree().current_scene, global_position)
		leveled_up.emit(level, {
			"max_hp": max_hp,
			"max_energy": max_energy,
			"attack": get_total_attack(),
			"defense": get_total_defense(),
			"crit": get_total_crit_chance(),
		})
	exp_changed.emit(current_exp, exp_to_next, level)

func _enter_death() -> void:
	action_state = ActionState.DEAD
	velocity = Vector3.ZERO
	animator.play_state("death", 0.10, 1.0, true)
	player_died.emit()

func _compute_world_move_direction() -> Vector3:
	var input_2d := joystick_vector
	if input_2d.length_squared() < 0.001:
		var kb := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		input_2d = kb
	if input_2d.length_squared() < 0.001:
		return Vector3.ZERO

	var cam_yaw := camera_rig.get_yaw_radians() if camera_rig else 0.0
	var forward := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw))
	var right := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw))
	# Joystick y < 0 là đẩy lên phía trước
	var world_dir := (right * input_2d.x + forward * (-input_2d.y))
	if world_dir.length() > 1.0:
		world_dir = world_dir.normalized()
	return world_dir

func _physics_process(delta: float) -> void:
	_tick_timers_and_regen(delta)
	_poll_keyboard_shortcuts()

	var on_floor_now := is_on_floor()
	if not on_floor_now:
		velocity.y -= gravity_scale * delta
	elif not _was_on_floor and action_state == ActionState.LOCOMOTION:
		action_state = ActionState.LANDING
		_state_timer = 0.16
		animator.play_state("land", 0.06, 1.35, true)
		_play_sfx("land")
	_was_on_floor = on_floor_now

	match action_state:
		ActionState.DEAD:
			velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 18.0 * delta)
		ActionState.DODGE:
			velocity.x = _dodge_direction.x * dodge_speed
			velocity.z = _dodge_direction.z * dodge_speed
			if _state_timer <= 0.0:
				action_state = ActionState.LOCOMOTION
		ActionState.ATTACK_COMBO:
			velocity.x = move_toward(velocity.x, 0.0, 11.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 11.0 * delta)
			if _state_timer <= 0.14 and _combo_buffered and combo_step < 3:
				combo_step += 1
				_start_combo_step(combo_step)
			elif _state_timer <= 0.0:
				combo_step = 0
				action_state = ActionState.LOCOMOTION
		ActionState.SKILL:
			velocity.x = move_toward(velocity.x, 0.0, 12.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 12.0 * delta)
			if _state_timer <= 0.0:
				action_state = ActionState.LOCOMOTION
		ActionState.HIT_REACTION:
			velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
			if _state_timer <= 0.0:
				action_state = ActionState.LOCOMOTION
		ActionState.LANDING:
			_apply_standard_locomotion(delta, on_floor_now, false)
			if _state_timer <= 0.0:
				action_state = ActionState.LOCOMOTION
		ActionState.LOCOMOTION:
			_apply_standard_locomotion(delta, on_floor_now, true)

	move_and_slide()

func _apply_standard_locomotion(delta: float, on_floor_now: bool, update_anim: bool) -> void:
	var move_vec := _compute_world_move_direction()
	var mag := move_vec.length()
	var sprinting := joystick_sprint or mag > 0.85
	var target_spd := 0.0
	if mag > 0.02:
		if mag < 0.48:
			target_spd = walk_speed
		elif not sprinting:
			target_spd = run_speed
		else:
			target_spd = sprint_speed

	var desired_vel := move_vec.normalized() * target_spd if mag > 0.02 else Vector3.ZERO
	var accel := acceleration if on_floor_now else air_control_accel
	velocity.x = move_toward(velocity.x, desired_vel.x, accel * delta)
	velocity.z = move_toward(velocity.z, desired_vel.z, accel * delta)

	if mag > 0.04:
		var target_yaw := atan2(move_vec.x, move_vec.z)
		visual_pivot.rotation.y = lerp_angle(visual_pivot.rotation.y, target_yaw, 14.0 * delta)

	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if on_floor_now and horiz_speed > 1.2:
		_footstep_accum += horiz_speed * delta
		if _footstep_accum >= 2.35:
			_footstep_accum = 0.0
			_play_sfx("footstep")

	if update_anim:
		animator.update_locomotion(horiz_speed, on_floor_now, velocity.y, sprinting)

func _tick_timers_and_regen(delta: float) -> void:
	if _state_timer > 0.0:
		_state_timer = maxf(0.0, _state_timer - delta)
	if _iframe_timer > 0.0:
		_iframe_timer = maxf(0.0, _iframe_timer - delta)
	if _dodge_cd_timer > 0.0:
		_dodge_cd_timer = maxf(0.0, _dodge_cd_timer - delta)
		skill_cooldown_updated.emit("dodge", _dodge_cd_timer, dodge_cooldown, 0.0)

	for k in skill_defs.keys():
		var sdef: Dictionary = skill_defs[k]
		if float(sdef["rem"]) > 0.0:
			sdef["rem"] = maxf(0.0, float(sdef["rem"]) - delta)
			skill_cooldown_updated.emit(k, float(sdef["rem"]), float(sdef["cd"]), float(sdef["cost"]))

	if action_state != ActionState.DEAD and current_energy < max_energy:
		current_energy = minf(max_energy, current_energy + energy_regen_per_sec * delta)
		energy_changed.emit(current_energy, max_energy)

func _poll_keyboard_shortcuts() -> void:
	if Input.is_action_just_pressed("jump"):
		request_jump()
	if Input.is_action_just_pressed("attack"):
		request_attack()
	if Input.is_action_just_pressed("dodge"):
		request_dodge()
	if Input.is_action_just_pressed("skill_1"):
		request_skill("skill_1")
	if Input.is_action_just_pressed("skill_2"):
		request_skill("skill_2")
	if Input.is_action_just_pressed("skill_3"):
		request_skill("skill_3")

func _on_action_anim_finished(_logical_state: String) -> void:
	pass

func _play_sfx(sfx_key: String) -> void:
	if has_node("/root/AudioManager"):
		var bus := "CaveSFX" if GameManager.current_map_id == "cave" else "SFX"
		get_node("/root/AudioManager").call("play_sfx", sfx_key, bus)
