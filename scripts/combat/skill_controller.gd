class_name SkillController
extends Node3D
## Quản lý thực thi Combo 3 đòn & 3 Kỹ năng chủ động của Người chơi với Hitbox3D, Đạn Kiếm Quang và Thiên Phạt Lôi Kiếm.

var player: PlayerController
var melee_hitbox: Hitbox3D
var melee_shape: CollisionShape3D
var aoe_hitbox: Hitbox3D
var aoe_shape: CollisionShape3D

func _ready() -> void:
	player = get_parent() as PlayerController
	_build_hitboxes()

func _build_hitboxes() -> void:
	# Hitbox đòn chém cận chiến phía trước mặt nhân vật
	melee_hitbox = Hitbox3D.new()
	melee_hitbox.name = "MeleeHitbox"
	melee_hitbox.collision_layer = 0
	melee_hitbox.collision_mask = 4 # Lớp Enemy
	melee_hitbox.owner_actor = player
	melee_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.3, 1.8, 2.5)
	melee_shape.shape = box
	melee_shape.position = Vector3(0.0, 1.0, 1.45)
	melee_hitbox.add_child(melee_shape)
	if player and player.visual_pivot:
		player.visual_pivot.add_child.call_deferred(melee_hitbox)
	else:
		add_child(melee_hitbox)

	# Hitbox diện rộng (AoE) xung quanh hoặc phía trước nhân vật
	aoe_hitbox = Hitbox3D.new()
	aoe_hitbox.name = "AoEHitbox"
	aoe_hitbox.collision_layer = 0
	aoe_hitbox.collision_mask = 4
	aoe_hitbox.owner_actor = player
	aoe_shape = CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 3.8
	cyl.height = 2.4
	aoe_shape.shape = cyl
	aoe_shape.position = Vector3(0.0, 1.1, 0.0)
	aoe_hitbox.add_child(aoe_shape)
	add_child(aoe_hitbox)

func execute_combo_hit(combo_step: int) -> void:
	if not player:
		return
	var mult := 1.0
	var stun := 0.08
	var hit_stop := 0.038
	var reach := 2.45
	match combo_step:
		1:
			mult = 1.00
			reach = 2.40
		2:
			mult = 1.24
			reach = 2.60
			hit_stop = 0.045
		3:
			mult = 1.68
			reach = 2.95
			stun = 0.35
			hit_stop = 0.065
			CombatVFXFactory.spawn_aoe_ring(
				get_tree().current_scene,
				player.global_position + player.visual_pivot.global_transform.basis.z * 1.2,
				2.1,
				Color(1.0, 0.78, 0.28, 0.82),
				0.30
			)

	if melee_shape.shape is BoxShape3D:
		(melee_shape.shape as BoxShape3D).size = Vector3(2.35, 1.8, reach)
		melee_shape.position = Vector3(0.0, 1.0, reach * 0.54)

	var arc_col := Color(0.45, 0.90, 1.0, 0.92) if combo_step < 3 else Color(1.0, 0.82, 0.30, 0.96)
	CombatVFXFactory.spawn_weapon_slash_arc(get_tree().current_scene, player.global_position, player.visual_pivot.rotation.y, arc_col, reach * 0.92)

	melee_hitbox.trigger_swing(
		0.24,
		player.get_total_attack(),
		mult,
		player.get_total_crit_chance(),
		player.crit_multiplier,
		stun,
		hit_stop
	)

func execute_skill(skill_idx: int, sdef: Dictionary) -> void:
	if not player:
		return
	var mult := float(sdef.get("mult", 2.0))
	var atk := player.get_total_attack()
	var crit_rate := player.get_total_crit_chance()
	var forward := Vector3(sin(player.visual_pivot.rotation.y), 0.0, cos(player.visual_pivot.rotation.y)).normalized()

	match skill_idx:
		1:
			# Kỹ năng 1: Vòng Xoáy Kiếm Khí (AoE 360° bán kính 3.9m xung quanh nhân vật)
			if aoe_shape.shape is CylinderShape3D:
				(aoe_shape.shape as CylinderShape3D).radius = 3.9
			aoe_hitbox.position = Vector3.ZERO
			aoe_hitbox.trigger_swing(0.32, atk, mult, crit_rate, player.crit_multiplier, 0.30, 0.05)
			CombatVFXFactory.spawn_aoe_ring(
				get_tree().current_scene,
				player.global_position,
				3.9,
				Color(0.18, 0.86, 1.0, 0.92),
				0.48
			)
		2:
			# Kỹ năng 2: Kiếm Quang Phá Không (Tầm xa xuyên mục tiêu)
			_fire_energy_blade_wave(player.global_position + Vector3(0.0, 1.05, 0.0) + forward * 0.9, forward, atk, mult, crit_rate)
		3:
			# Kỹ năng 3: Thiên Phạt Lôi Kiếm (Sát thương cực lớn diện rộng + Choáng 0.9s + Cột sét)
			var strike_center := player.global_position + forward * 2.6
			if aoe_shape.shape is CylinderShape3D:
				(aoe_shape.shape as CylinderShape3D).radius = 4.8
			aoe_hitbox.global_position = strike_center
			aoe_hitbox.trigger_swing(0.36, atk, mult, crit_rate, player.crit_multiplier, 0.90, 0.075)
			CombatVFXFactory.spawn_thunder_pillar(get_tree().current_scene, strike_center)

func _fire_energy_blade_wave(origin: Vector3, dir: Vector3, atk: float, mult: float, crit_rate: float) -> void:
	var pool := get_node_or_null("/root/ObjectPool")
	var factory := func() -> Projectile3D:
		var proj := Projectile3D.new()
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.2, 0.65, 0.9)
		col.shape = box
		proj.add_child(col)

		var mesh_inst := MeshInstance3D.new()
		mesh_inst.name = "WaveMesh"
		var torus := TorusMesh.new()
		torus.inner_radius = 0.72
		torus.outer_radius = 1.12
		mesh_inst.mesh = torus
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.68, 0.36, 1.0, 0.95)
		mesh_inst.material_override = mat
		proj.add_child(mesh_inst)
		return proj

	var scene_root := get_tree().current_scene
	var wave: Projectile3D
	if pool:
		wave = pool.call("acquire", "proj_blade_wave", factory, scene_root) as Projectile3D
	else:
		wave = factory.call()
		scene_root.add_child(wave)

	wave.launch(origin, dir, 19.5, 1.15, player, 4, atk, mult, crit_rate, true, Color(0.68, 0.36, 1.0))
