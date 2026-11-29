class_name EnemyBase
extends CharacterBody3D
## AI Quái vật 9 trạng thái thực tế: IDLE, PATROL, DETECT, CHASE, ATTACK, RETREAT, TAKE_DAMAGE, STUN, DEATH.
## Hỗ trợ NavigationAgent3D kết hợp cảm biến tia né vật cản địa hình (chống kẹt đường và chống xuyên địa hình).

signal enemy_died(enemy_type_id: String, world_pos: Vector3, exp_reward: int, gold_reward: int)

enum AIState {
	IDLE,
	PATROL,
	DETECT,
	CHASE,
	ATTACK,
	RETREAT,
	TAKE_DAMAGE,
	STUN,
	DEATH,
}

enum Archetype {
	MELEE_WARRIOR,
	AGILE_SPIDER,
	RANGED_MAGE,
}

@export var enemy_id: String = "skeleton_warrior"
@export var display_name: String = "Chiến Binh Xương"
@export var archetype: Archetype = Archetype.MELEE_WARRIOR
@export var model_scene_path: String = "res://assets/enemies/Skeleton_Warrior.glb"
@export var model_scale: float = 1.05
@export var max_hp: float = 135.0
@export var attack_power: float = 19.0
@export var defense_power: float = 12.0
@export var move_speed: float = 3.6
@export var detect_range: float = 13.5
@export var lose_interest_range: float = 22.0
@export var preferred_attack_range: float = 2.15
@export var retreat_trigger_range: float = 0.0
@export var attack_cooldown: float = 1.45
@export var exp_reward: int = 45
@export var gold_reward: int = 20

var current_hp: float = 135.0
var ai_state: AIState = AIState.IDLE
var home_position: Vector3 = Vector3.ZERO
var target_player: PlayerController

var visual_root: Node3D
var anim_player: AnimationPlayer
var nav_agent: NavigationAgent3D
var hp_label_3d: Label3D
var melee_hitbox: Hitbox3D

var _state_timer: float = 1.0
var _attack_cd_timer: float = 0.0
var _stun_timer: float = 0.0
var _patrol_target: Vector3 = Vector3.ZERO
var _stuck_timer: float = 0.0
var _last_pos: Vector3 = Vector3.ZERO
var _retreat_used_low_hp: bool = false
var _anim_map: Dictionary = {}
var _gravity: float = 19.5

func _ready() -> void:
	add_to_group("enemies")
	collision_layer = 4 # Lớp Enemy
	collision_mask = 1 | 2 | 4 # World, Player, Enemy
	current_hp = max_hp
	home_position = global_position
	_last_pos = global_position

	_setup_navigation()
	_setup_visual_and_animations()
	_setup_combat_nodes()
	_setup_overhead_bar()
	_enter_state(AIState.IDLE, randf_range(0.6, 1.4))

func _setup_navigation() -> void:
	nav_agent = get_node_or_null("NavigationAgent3D") as NavigationAgent3D
	if not nav_agent:
		nav_agent = NavigationAgent3D.new()
		nav_agent.name = "NavigationAgent3D"
		nav_agent.path_desired_distance = 0.75
		nav_agent.target_desired_distance = 1.2
		nav_agent.avoidance_enabled = true
		nav_agent.radius = 0.55
		add_child(nav_agent)

func _setup_visual_and_animations() -> void:
	visual_root = get_node_or_null("VisualRoot") as Node3D
	if not visual_root:
		visual_root = Node3D.new()
		visual_root.name = "VisualRoot"
		add_child(visual_root)

	if visual_root.get_child_count() == 0 and ResourceLoader.exists(model_scene_path):
		var packed := load(model_scene_path) as PackedScene
		if packed:
			var inst := packed.instantiate() as Node3D
			inst.scale = Vector3.ONE * model_scale
			visual_root.add_child(inst)
			anim_player = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer

	if archetype == Archetype.AGILE_SPIDER:
		_anim_map = {
			"idle": "SpiderArmature|Spider_Idle",
			"walk": "SpiderArmature|Spider_Walk",
			"run": "SpiderArmature|Spider_Walk",
			"detect": "SpiderArmature|Spider_Jump",
			"attack": "SpiderArmature|Spider_Attack",
			"hit": "SpiderArmature|Spider_Jump",
			"death": "SpiderArmature|Spider_Death",
		}
	elif archetype == Archetype.RANGED_MAGE:
		_anim_map = {
			"idle": "Idle",
			"walk": "Walking_A",
			"run": "Running_A",
			"detect": "Spellcast_Raise",
			"attack": "Spellcast_Shoot",
			"hit": "Hit_A",
			"death": "Death_A",
		}
	else:
		_anim_map = {
			"idle": "Idle",
			"walk": "Walking_A",
			"run": "Running_A",
			"detect": "Cheer",
			"attack": "1H_Melee_Attack_Slice_Diagonal",
			"hit": "Hit_A",
			"death": "Death_A",
		}

	if anim_player:
		for k in ["idle", "walk", "run"]:
			var aname: String = _anim_map.get(k, "")
			if anim_player.has_animation(aname):
				anim_player.get_animation(aname).loop_mode = Animation.LOOP_LINEAR

func _setup_combat_nodes() -> void:
	melee_hitbox = Hitbox3D.new()
	melee_hitbox.name = "EnemyMeleeHitbox"
	melee_hitbox.collision_layer = 0
	melee_hitbox.collision_mask = 2 # Lớp Player
	melee_hitbox.owner_actor = self
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.85, 1.6, 2.1)
	cs.shape = box
	cs.position = Vector3(0.0, 0.95, 1.15)
	melee_hitbox.add_child(cs)
	visual_root.add_child(melee_hitbox)

func _setup_overhead_bar() -> void:
	hp_label_3d = Label3D.new()
	hp_label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	hp_label_3d.position = Vector3(0.0, 2.25 * maxf(0.8, model_scale * 0.9), 0.0)
	hp_label_3d.font_size = 26
	hp_label_3d.outline_size = 7
	hp_label_3d.modulate = Color(1.0, 0.85, 0.78, 0.95)
	add_child(hp_label_3d)
	_refresh_overhead_bar()

func _refresh_overhead_bar() -> void:
	if not hp_label_3d:
		return
	if ai_state == AIState.DEATH:
		hp_label_3d.visible = false
		return
	var pct := clampf(current_hp / maxf(1.0, max_hp), 0.0, 1.0)
	var filled := int(roundf(pct * 8.0))
	var bar := "█".repeat(filled) + "░".repeat(8 - filled)
	var stun_tag := " [CHOÁNG]" if ai_state == AIState.STUN else ""
	hp_label_3d.text = "%s%s\n[%s] %d" % [display_name, stun_tag, bar, int(ceilf(current_hp))]

func get_total_defense() -> float:
	return defense_power

func receive_combat_hit(dmg: float, _is_crit: bool, stun_sec: float, attacker_pos: Vector3) -> float:
	if ai_state == AIState.DEATH:
		return 0.0
	current_hp = maxf(0.0, current_hp - dmg)
	_flash_hit_visual()

	if target_player == null:
		target_player = get_tree().get_first_node_in_group("player") as PlayerController

	if current_hp <= 0.0:
		_enter_death_state()
		return dmg

	# Đẩy lùi nhẹ hợp vật lý
	var knock := global_position - attacker_pos
	knock.y = 0.0
	if knock.length_squared() > 0.001:
		velocity.x = knock.normalized().x * 3.4
		velocity.z = knock.normalized().z * 3.4

	if stun_sec >= 0.25:
		_stun_timer = maxf(_stun_timer, stun_sec)
		_enter_state(AIState.STUN, _stun_timer)
	elif ai_state != AIState.ATTACK:
		_enter_state(AIState.TAKE_DAMAGE, 0.24)

	_refresh_overhead_bar()
	return dmg

func _flash_hit_visual() -> void:
	if not visual_root:
		return
	visual_root.scale = Vector3(1.08, 0.92, 1.08)
	var tw := create_tween()
	tw.tween_property(visual_root, "scale", Vector3.ONE, 0.16)

func _enter_state(new_state: AIState, duration: float = 0.5) -> void:
	if ai_state == AIState.DEATH:
		return
	ai_state = new_state
	_state_timer = duration

	match new_state:
		AIState.IDLE:
			_play_anim("idle", 0.18, 1.0)
		AIState.PATROL:
			_pick_new_patrol_point()
			_play_anim("walk", 0.18, 1.0)
		AIState.DETECT:
			_play_anim("detect", 0.10, 1.3)
			_play_sfx("monster_growl")
		AIState.CHASE:
			_play_anim("run", 0.15, 1.15)
		AIState.ATTACK:
			_attack_cd_timer = attack_cooldown
			_execute_attack_action()
		AIState.RETREAT:
			_play_anim("run", 0.12, 1.25)
		AIState.TAKE_DAMAGE:
			_play_anim("hit", 0.06, 1.35, true)
		AIState.STUN:
			_play_anim("idle", 0.12, 0.25)
	_refresh_overhead_bar()

func _enter_death_state() -> void:
	ai_state = AIState.DEATH
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 1
	_refresh_overhead_bar()
	_play_anim("death", 0.08, 1.0, true)
	CombatVFXFactory.spawn_death_soul_burst(get_tree().current_scene, global_position, is_in_group("bosses"))

	# Thưởng EXP, Vàng, Nhiệm vụ & Rơi vật phẩm thực tế
	var p := get_tree().get_first_node_in_group("player") as PlayerController
	if p:
		p.gain_experience(exp_reward)
	if has_node("/root/SaveManager"):
		get_node("/root/SaveManager").call("add_gold_and_score", gold_reward, exp_reward * 2)
		get_node("/root/SaveManager").call("record_enemy_kill", enemy_id)
	if ResourceLoader.exists("res://scripts/systems/loot_drop.gd"):
		var loot_cls := load("res://scripts/systems/loot_drop.gd")
		loot_cls.call("spawn_loot_for_enemy", get_tree().current_scene, global_position + Vector3(0.0, 0.5, 0.0), gold_reward, false)

	enemy_died.emit(enemy_id, global_position, exp_reward, gold_reward)

	get_tree().create_timer(2.2).timeout.connect(func() -> void:
		if is_instance_valid(self):
			queue_free()
	)

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	if ai_state == AIState.DEATH:
		move_and_slide()
		return

	if _attack_cd_timer > 0.0:
		_attack_cd_timer = maxf(0.0, _attack_cd_timer - delta)
	if _state_timer > 0.0:
		_state_timer = maxf(0.0, _state_timer - delta)
	if _stun_timer > 0.0:
		_stun_timer = maxf(0.0, _stun_timer - delta)

	_acquire_player_reference()
	var dist_to_player := INF
	if target_player and is_instance_valid(target_player) and target_player.action_state != PlayerController.ActionState.DEAD:
		dist_to_player = global_position.distance_to(target_player.global_position)
	else:
		target_player = null

	match ai_state:
		AIState.IDLE:
			velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 10.0 * delta)
			if dist_to_player <= detect_range and _has_line_of_sight_to_player():
				_enter_state(AIState.DETECT, 0.42)
			elif _state_timer <= 0.0:
				_enter_state(AIState.PATROL, randf_range(3.0, 5.2))

		AIState.PATROL:
			if dist_to_player <= detect_range and _has_line_of_sight_to_player():
				_enter_state(AIState.DETECT, 0.42)
			elif _state_timer <= 0.0 or global_position.distance_to(_patrol_target) < 1.1:
				_enter_state(AIState.IDLE, randf_range(1.0, 2.0))
			else:
				_steer_towards(_patrol_target, move_speed * 0.62, delta)

		AIState.DETECT:
			velocity.x = 0.0
			velocity.z = 0.0
			if target_player:
				_face_towards(target_player.global_position, delta * 12.0)
			if _state_timer <= 0.0:
				_enter_state(AIState.CHASE, 8.0)

		AIState.CHASE:
			if not target_player or dist_to_player > lose_interest_range:
				_patrol_target = home_position
				_enter_state(AIState.PATROL, 4.0)
			elif retreat_trigger_range > 0.0 and dist_to_player < retreat_trigger_range:
				_enter_state(AIState.RETREAT, 0.95)
			elif not _retreat_used_low_hp and current_hp < max_hp * 0.24 and archetype != Archetype.AGILE_SPIDER:
				_retreat_used_low_hp = true
				_enter_state(AIState.RETREAT, 0.85)
			elif dist_to_player <= preferred_attack_range:
				velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
				velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
				_face_towards(target_player.global_position, delta * 12.0)
				if _attack_cd_timer <= 0.0:
					_enter_state(AIState.ATTACK, 0.65)
				else:
					_play_anim("idle", 0.15, 1.0)
			else:
				_play_anim("run", 0.15, 1.15)
				_steer_towards(target_player.global_position, move_speed, delta)

		AIState.ATTACK:
			velocity.x = move_toward(velocity.x, 0.0, 12.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 12.0 * delta)
			if target_player:
				_face_towards(target_player.global_position, delta * 8.0)
			if _state_timer <= 0.0:
				if archetype == Archetype.AGILE_SPIDER and target_player:
					_enter_state(AIState.RETREAT, 0.65)
				else:
					_enter_state(AIState.CHASE, 6.0)

		AIState.RETREAT:
			if not target_player or _state_timer <= 0.0:
				_enter_state(AIState.CHASE, 6.0)
			else:
				var away := (global_position - target_player.global_position)
				away.y = 0.0
				if away.length_squared() < 0.01:
					away = Vector3.BACK
				var retreat_goal := global_position + away.normalized() * 4.5
				_steer_towards(retreat_goal, move_speed * 0.95, delta)

		AIState.TAKE_DAMAGE:
			velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
			if _state_timer <= 0.0:
				_enter_state(AIState.CHASE, 6.0)

		AIState.STUN:
			velocity.x = move_toward(velocity.x, 0.0, 16.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 16.0 * delta)
			if _stun_timer <= 0.0:
				_refresh_overhead_bar()
				_enter_state(AIState.CHASE, 6.0)

	move_and_slide()
	_anti_stuck_watchdog(delta)

func _execute_attack_action() -> void:
	_play_anim("attack", 0.08, 1.20, true)
	_play_sfx("monster_attack")
	if archetype == Archetype.RANGED_MAGE and target_player:
		var dir := (target_player.global_position + Vector3(0.0, 0.9, 0.0) - (global_position + Vector3(0.0, 1.2, 0.0))).normalized()
		get_tree().create_timer(0.22).timeout.connect(func() -> void:
			if is_instance_valid(self) and ai_state != AIState.DEATH:
				_spawn_enemy_magic_bolt(global_position + Vector3(0.0, 1.2, 0.0) + dir * 0.8, dir)
		)
	else:
		get_tree().create_timer(0.16).timeout.connect(func() -> void:
			if is_instance_valid(self) and ai_state != AIState.DEATH and melee_hitbox:
				melee_hitbox.trigger_swing(0.22, attack_power, 1.0, 0.05, 1.5, 0.0, 0.0)
		)

func _spawn_enemy_magic_bolt(origin: Vector3, dir: Vector3) -> void:
	var bolt := Projectile3D.new()
	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.36
	col.shape = sph
	bolt.add_child(col)

	var mi := MeshInstance3D.new()
	mi.name = "WaveMesh"
	var sm := SphereMesh.new()
	sm.radius = 0.30
	sm.height = 0.60
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.88, 0.22, 0.95)
	mi.material_override = mat
	bolt.add_child(mi)

	get_tree().current_scene.add_child(bolt)
	bolt.launch(origin, dir, 12.5, 2.2, self, 2, attack_power, 1.05, 0.05, false, Color(0.92, 0.22, 0.95))

func _steer_towards(goal_pos: Vector3, spd: float, delta: float) -> void:
	var desired_dir := Vector3.ZERO
	if nav_agent:
		nav_agent.target_position = goal_pos
		if not nav_agent.is_navigation_finished():
			var next_pt := nav_agent.get_next_path_position()
			desired_dir = next_pt - global_position
			desired_dir.y = 0.0

	if desired_dir.length_squared() < 0.01:
		desired_dir = goal_pos - global_position
		desired_dir.y = 0.0

	if desired_dir.length_squared() < 0.001:
		velocity.x = 0.0
		velocity.z = 0.0
		return

	desired_dir = _avoid_local_obstacles(desired_dir.normalized())
	velocity.x = move_toward(velocity.x, desired_dir.x * spd, 15.0 * delta)
	velocity.z = move_toward(velocity.z, desired_dir.z * spd, 15.0 * delta)
	_face_towards(global_position + desired_dir, delta * 10.0)

## Cảm biến 3 tia phía trước để né đá/cây/tường mượt mà không bao giờ bị kẹt góc
func _avoid_local_obstacles(dir: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0.0, 0.75, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 1.45, 1, [get_rid()])
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return dir
	for angle_deg in [45.0, -45.0, 85.0, -85.0]:
		var alt := dir.rotated(Vector3.UP, deg_to_rad(angle_deg))
		var q_alt := PhysicsRayQueryParameters3D.create(from, from + alt * 1.5, 1, [get_rid()])
		if space.intersect_ray(q_alt).is_empty():
			return alt
	return -dir

func _anti_stuck_watchdog(delta: float) -> void:
	if ai_state in [AIState.PATROL, AIState.CHASE, AIState.RETREAT]:
		if global_position.distance_to(_last_pos) < 0.04:
			_stuck_timer += delta
			if _stuck_timer > 0.65:
				_stuck_timer = 0.0
				if ai_state == AIState.PATROL:
					_pick_new_patrol_point()
				else:
					var side := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
					velocity.x = side.x * move_speed
					velocity.z = side.z * move_speed
		else:
			_stuck_timer = 0.0
	_last_pos = global_position

func _pick_new_patrol_point() -> void:
	var angle := randf() * TAU
	var radius := randf_range(3.5, 7.5)
	_patrol_target = home_position + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)

func _has_line_of_sight_to_player() -> bool:
	if not target_player:
		return false
	var d := global_position.distance_to(target_player.global_position)
	if d <= 5.5:
		return true
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(
		global_position + Vector3(0.0, 1.1, 0.0),
		target_player.global_position + Vector3(0.0, 1.0, 0.0),
		1,
		[get_rid()]
	)
	return space.intersect_ray(q).is_empty()

func _acquire_player_reference() -> void:
	if not target_player or not is_instance_valid(target_player):
		target_player = get_tree().get_first_node_in_group("player") as PlayerController

func _face_towards(world_pt: Vector3, step: float) -> void:
	var diff := world_pt - global_position
	diff.y = 0.0
	if diff.length_squared() > 0.001 and visual_root:
		var target_yaw := atan2(diff.x, diff.z)
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_yaw, clampf(step, 0.0, 1.0))

func _play_anim(key: String, blend: float = 0.15, speed: float = 1.0, force: bool = false) -> void:
	if not anim_player:
		return
	var aname: String = _anim_map.get(key, "")
	if aname != "" and anim_player.has_animation(aname):
		if anim_player.current_animation != aname or force or not anim_player.is_playing():
			anim_player.play(aname, blend, speed)

func _play_sfx(sfx_key: String) -> void:
	if has_node("/root/AudioManager"):
		var bus := "CaveSFX" if GameManager.current_map_id == "cave" else "SFX"
		get_node("/root/AudioManager").call("play_sfx", sfx_key, bus)
