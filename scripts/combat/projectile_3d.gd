class_name Projectile3D
extends Area3D
## Đạn kỹ năng tầm xa 3D (dùng cho Kỹ năng 2 Kiếm Quang Phá Không của Người chơi, đạn phép Pháp Sư Hắc Ám và Boss).

var direction: Vector3 = Vector3.FORWARD
var speed: float = 18.0
var max_lifetime: float = 1.4
var pierce_targets: bool = true
var owner_actor: Node3D
var attack_power: float = 30.0
var skill_multiplier: float = 2.0
var crit_chance: float = 0.15
var crit_multiplier: float = 1.75
var stun_duration: float = 0.15

var _elapsed: float = 0.0
var _struck_ids: Dictionary = {}

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func launch(
	origin: Vector3,
	dir: Vector3,
	proj_speed: float,
	lifetime: float,
	shooter: Node3D,
	target_mask: int,
	atk: float,
	mult: float,
	crit_rate: float = 0.15,
	piercing: bool = true,
	tint: Color = Color(0.55, 0.28, 1.0)
) -> void:
	global_position = origin
	direction = dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	rotation.y = atan2(direction.x, direction.z)
	speed = proj_speed
	max_lifetime = lifetime
	owner_actor = shooter
	collision_layer = 0
	collision_mask = target_mask | 1 # Va chạm mục tiêu & tường địa hình
	attack_power = atk
	skill_multiplier = mult
	crit_chance = crit_rate
	pierce_targets = piercing
	_elapsed = 0.0
	_struck_ids.clear()
	monitoring = true

	var mesh_inst := get_node_or_null("WaveMesh") as MeshInstance3D
	if mesh_inst and mesh_inst.material_override is StandardMaterial3D:
		var mat := mesh_inst.material_override as StandardMaterial3D
		mat.albedo_color = tint
		mat.emission = tint

func _physics_process(delta: float) -> void:
	global_position += direction * speed * delta
	_elapsed += delta
	if _elapsed >= max_lifetime:
		_retire()

func _on_body_entered(body: Node3D) -> void:
	if not is_instance_valid(body) or body == owner_actor:
		return
	# Trúng tường địa hình
	if body is StaticBody3D:
		_retire()
		return

	var id := body.get_instance_id()
	if _struck_ids.has(id):
		return
	_struck_ids[id] = true

	var def_val := 8.0
	if body.has_method("get_total_defense"):
		def_val = float(body.call("get_total_defense"))
	var roll := DamageCalculator.compute_damage(attack_power, def_val, skill_multiplier, crit_chance, crit_multiplier)
	var dmg := float(roll["damage"])
	var is_crit := bool(roll["is_crit"])

	var dealt := 0.0
	if body.has_method("receive_combat_hit"):
		dealt = float(body.call("receive_combat_hit", dmg, is_crit, stun_duration, global_position))
	elif body.has_method("apply_damage"):
		dealt = float(body.call("apply_damage", dmg, global_position))

	if dealt > 0.0:
		CombatVFXFactory.spawn_hit_feedback(get_tree().current_scene, body.global_position + Vector3(0.0, 1.1, 0.0), dealt, is_crit)
		if has_node("/root/AudioManager"):
			get_node("/root/AudioManager").call("play_sfx", "hit_impact", "SFX")

	if not pierce_targets:
		_retire()

func _retire() -> void:
	monitoring = false
	if has_node("/root/ObjectPool") and has_meta("pool_key"):
		get_node("/root/ObjectPool").call("release", self)
	else:
		queue_free()
