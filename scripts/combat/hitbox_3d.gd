class_name Hitbox3D
extends Area3D
## Vùng va chạm vũ khí & kỹ năng: chống trùng sát thương trên cùng 1 đòn vung, tính toán sát thương/chí mạng và kích hoạt Hit-Stop.

signal target_struck(target: Node, damage_dealt: float, is_crit: bool)

var owner_actor: Node3D
var _hit_registry: Dictionary = {}
var _active_timer: float = 0.0
var _attack_stat: float = 25.0
var _skill_mult: float = 1.0
var _crit_chance: float = 0.15
var _crit_mult: float = 1.75
var _stun_duration: float = 0.0
var _hit_stop_sec: float = 0.04

func _ready() -> void:
	monitoring = false
	monitorable = false
	body_entered.connect(_on_body_entered)

func trigger_swing(
	duration: float,
	atk: float,
	mult: float = 1.0,
	crit_rate: float = 0.15,
	crit_dmg: float = 1.75,
	stun_sec: float = 0.0,
	hit_stop: float = 0.045
) -> void:
	_hit_registry.clear()
	_attack_stat = atk
	_skill_mult = mult
	_crit_chance = crit_rate
	_crit_mult = crit_dmg
	_stun_duration = stun_sec
	_hit_stop_sec = hit_stop
	_active_timer = duration
	monitoring = true

	# Kiểm tra ngay các mục tiêu đang nằm sẵn trong vùng va chạm
	await get_tree().physics_frame
	if monitoring:
		for body in get_overlapping_bodies():
			_on_body_entered(body)

func _physics_process(delta: float) -> void:
	if _active_timer > 0.0:
		_active_timer -= delta
		if _active_timer <= 0.0:
			monitoring = false
			_hit_registry.clear()

func _on_body_entered(body: Node3D) -> void:
	if not monitoring or not is_instance_valid(body) or body == owner_actor:
		return
	var id := body.get_instance_id()
	if _hit_registry.has(id):
		return
	if not body.has_method("receive_combat_hit") and not body.has_method("apply_damage"):
		return

	_hit_registry[id] = true
	var defender_def := 8.0
	if body.has_method("get_total_defense"):
		defender_def = float(body.call("get_total_defense"))

	var roll := DamageCalculator.compute_damage(_attack_stat, defender_def, _skill_mult, _crit_chance, _crit_mult)
	var dmg := float(roll["damage"])
	var is_crit := bool(roll["is_crit"])
	var src_pos := owner_actor.global_position if is_instance_valid(owner_actor) else global_position

	var actual_dealt := 0.0
	if body.has_method("receive_combat_hit"):
		actual_dealt = float(body.call("receive_combat_hit", dmg, is_crit, _stun_duration, src_pos))
	elif body.has_method("apply_damage"):
		actual_dealt = float(body.call("apply_damage", dmg, src_pos))

	if actual_dealt > 0.0:
		if _hit_stop_sec > 0.0 and owner_actor and owner_actor.is_in_group("player"):
			GameManager.trigger_hit_stop(_hit_stop_sec, 0.14)
		if has_node("/root/AudioManager"):
			var bus := "CaveSFX" if GameManager.current_map_id == "cave" else "SFX"
			get_node("/root/AudioManager").call("play_sfx", "hit_impact", bus)
		CombatVFXFactory.spawn_hit_feedback(get_tree().current_scene, body.global_position + Vector3(0.0, 1.15, 0.0), actual_dealt, is_crit)
		target_struck.emit(body, actual_dealt, is_crit)
