class_name BossController
extends EnemyBase
## Boss đa giai đoạn riêng cho từng bản đồ:
## - Giai đoạn 1 (100% -> 65% HP): Chiến đấu thường & đòn bổ nặng
## - Giai đoạn 2 (65% -> 30% HP): Cường hóa Cuồng Nộ (+Tốc độ, +Sát thương, Sóng xung kích vòng tròn / Loạt đạn quạt)
## - Giai đoạn 3 (< 30% HP): Tuyệt kỹ Hủy Diệt (Mưa cột sét / Hắc lôi định vị người chơi kèm vòng cảnh báo né đòn)

signal boss_hud_updated(boss_title: String, cur_hp: float, max_hp_val: float, phase_idx: int)
signal boss_phase_changed(new_phase: int)
signal boss_defeated(boss_id: String, boss_title: String)

@export var boss_unique_id: String = "boss_forest_guardian"
@export var aura_color: Color = Color(0.22, 0.95, 0.48)
@export var weapon_glb_path: String = "res://assets/weapons/Axe_Double.glb"
@export var relic_item_id: String = "sword_flame"

var current_phase: int = 1
var _boss_engaged: bool = false
var _special_cd_timer: float = 3.5
var _phase_transition_invuln: float = 0.0
var _aura_light: OmniLight3D

func _ready() -> void:
	add_to_group("bosses")
	super._ready()

	# Nếu Boss này đã bị tiêu diệt trong file Save thì không sinh lại
	if has_node("/root/SaveManager"):
		if bool(get_node("/root/SaveManager").call("is_boss_defeated", boss_unique_id)):
			queue_free()
			return

	_attach_boss_weapon_and_aura()
	_special_cd_timer = 4.0

func _attach_boss_weapon_and_aura() -> void:
	_aura_light = OmniLight3D.new()
	_aura_light.light_color = aura_color
	_aura_light.light_energy = 1.6
	_aura_light.omni_range = 8.0
	_aura_light.position = Vector3(0.0, 1.8, 0.0)
	add_child(_aura_light)

	if visual_root and weapon_glb_path != "" and ResourceLoader.exists(weapon_glb_path):
		var skel := visual_root.find_child("Skeleton3D", true, false) as Skeleton3D
		if skel:
			var bidx := skel.find_bone("handslot.r")
			if bidx < 0:
				bidx = skel.find_bone("hand.r")
			if bidx >= 0:
				var slot := BoneAttachment3D.new()
				slot.bone_name = skel.get_bone_name(bidx)
				var w_packed := load(weapon_glb_path) as PackedScene
				if w_packed:
					var w_inst := w_packed.instantiate() as Node3D
					w_inst.scale = Vector3.ONE * 1.25
					slot.add_child(w_inst)
				skel.add_child(slot)

func receive_combat_hit(dmg: float, is_crit: bool, stun_sec: float, attacker_pos: Vector3) -> float:
	if _phase_transition_invuln > 0.0 or ai_state == AIState.DEATH:
		return 0.0
	# Boss kháng hiệu ứng choáng lâu (chỉ khựng tối đa 0.18s)
	var dealt := super.receive_combat_hit(dmg, is_crit, minf(stun_sec, 0.18), attacker_pos)
	if dealt > 0.0 and ai_state != AIState.DEATH:
		_check_phase_thresholds()
		boss_hud_updated.emit(display_name, current_hp, max_hp, current_phase)
	return dealt

func _check_phase_thresholds() -> void:
	var hp_ratio := current_hp / maxf(1.0, max_hp)
	if current_phase == 1 and hp_ratio <= 0.65:
		_trigger_phase_transition(2)
	elif current_phase < 3 and hp_ratio <= 0.30:
		_trigger_phase_transition(3)

func _trigger_phase_transition(next_phase: int) -> void:
	current_phase = next_phase
	_phase_transition_invuln = 0.55
	_special_cd_timer = 1.2

	if next_phase == 2:
		move_speed *= 1.22
		attack_power *= 1.22
		attack_cooldown = maxf(0.85, attack_cooldown * 0.82)
		if _aura_light:
			_aura_light.light_energy = 3.6
			_aura_light.light_color = aura_color.lightened(0.25)
	elif next_phase == 3:
		move_speed *= 1.15
		attack_power *= 1.25
		attack_cooldown = maxf(0.70, attack_cooldown * 0.80)
		if _aura_light:
			_aura_light.light_energy = 5.4
			_aura_light.light_color = Color(1.0, 0.26, 0.22)

	_play_anim("detect", 0.08, 1.35, true)
	_play_sfx("boss_intro")
	CombatVFXFactory.spawn_aoe_ring(get_tree().current_scene, global_position, 5.5, _aura_light.light_color, 0.65)
	boss_phase_changed.emit(current_phase)
	boss_hud_updated.emit(display_name, current_hp, max_hp, current_phase)

func _physics_process(delta: float) -> void:
	if _phase_transition_invuln > 0.0:
		_phase_transition_invuln = maxf(0.0, _phase_transition_invuln - delta)
	if _special_cd_timer > 0.0:
		_special_cd_timer = maxf(0.0, _special_cd_timer - delta)

	super._physics_process(delta)

	if ai_state == AIState.DEATH:
		return

	if target_player and is_instance_valid(target_player):
		var d := global_position.distance_to(target_player.global_position)
		if not _boss_engaged and d <= detect_range:
			_boss_engaged = true
			_play_sfx("boss_intro")
			CombatVFXFactory.spawn_aoe_ring(get_tree().current_scene, global_position, 4.6, aura_color, 0.65)
			if has_node("/root/AudioManager"):
				get_node("/root/AudioManager").call("play_music", "boss")
			boss_hud_updated.emit(display_name, current_hp, max_hp, current_phase)

		if _boss_engaged and _special_cd_timer <= 0.0 and current_phase >= 2 and d <= 15.0:
			_execute_phase_special_skill()

func _execute_phase_special_skill() -> void:
	_special_cd_timer = 5.2 if current_phase == 2 else 3.8
	_play_sfx("boss_attack")

	if current_phase == 2:
		# Giai đoạn 2: Sóng xung kích vòng tròn + 3 đạn năng lượng hình quạt
		CombatVFXFactory.spawn_aoe_ring(get_tree().current_scene, global_position, 4.4, aura_color, 0.52)
		if target_player and global_position.distance_to(target_player.global_position) <= 4.4:
			target_player.apply_damage(attack_power * 1.25, global_position)
		if target_player:
			var base_dir := (target_player.global_position - global_position)
			base_dir.y = 0.0
			if base_dir.length_squared() > 0.01:
				for ang_deg in [-22.0, 0.0, 22.0]:
					var d_rot := base_dir.normalized().rotated(Vector3.UP, deg_to_rad(ang_deg))
					_spawn_enemy_magic_bolt(global_position + Vector3(0.0, 1.35, 0.0) + d_rot, d_rot)
	elif current_phase >= 3 and target_player:
		# Giai đoạn 3: Tuyệt kỹ Thiên Tai — vòng cảnh báo 0.65s tại vị trí người chơi rồi giáng cột sét hủy diệt!
		var strike_pt := target_player.global_position
		CombatVFXFactory.spawn_aoe_ring(get_tree().current_scene, strike_pt, 3.4, Color(1.0, 0.25, 0.20, 0.92), 0.62)
		get_tree().create_timer(0.62).timeout.connect(func() -> void:
			if not is_instance_valid(self) or ai_state == AIState.DEATH:
				return
			CombatVFXFactory.spawn_thunder_pillar(get_tree().current_scene, strike_pt)
			if is_instance_valid(target_player) and target_player.global_position.distance_to(strike_pt) <= 3.3:
				target_player.apply_damage(attack_power * 1.55, strike_pt)
		)

func _enter_death_state() -> void:
	if ai_state == AIState.DEATH:
		return
	boss_hud_updated.emit(display_name, 0.0, max_hp, current_phase)
	if has_node("/root/SaveManager") and relic_item_id != "":
		get_node("/root/SaveManager").call("grant_item", relic_item_id, 1)
	if ResourceLoader.exists("res://scripts/systems/loot_drop.gd"):
		var loot_cls := load("res://scripts/systems/loot_drop.gd")
		loot_cls.call("spawn_loot_for_enemy", get_tree().current_scene, global_position + Vector3(0.6, 0.6, 0.0), gold_reward, true)
	boss_defeated.emit(boss_unique_id, display_name)
	super._enter_death_state()
