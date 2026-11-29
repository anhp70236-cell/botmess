class_name CombatVFXFactory
extends RefCounted
## Tạo và tái sử dụng qua ObjectPool các hiệu ứng hạt va chạm vũ khí, số sát thương nổi (Chí mạng), Vòng Xoáy Kiếm Khí, Kiếm Quang và Thiên Phạt Lôi Kiếm.

static func spawn_hit_feedback(parent_scene: Node, world_pos: Vector3, damage_val: float, is_crit: bool) -> void:
	if not is_instance_valid(parent_scene):
		return
	_spawn_spark_burst(parent_scene, world_pos, is_crit)
	_spawn_floating_damage(parent_scene, world_pos, damage_val, is_crit)

static func _spawn_spark_burst(parent_scene: Node, world_pos: Vector3, is_crit: bool) -> void:
	var pool := parent_scene.get_node_or_null("/root/ObjectPool")
	var factory := func() -> Node3D:
		var root := Node3D.new()
		var p := CPUParticles3D.new()
		p.name = "Particles"
		p.emitting = false
		p.one_shot = true
		p.amount = 14
		p.lifetime = 0.34
		p.explosiveness = 0.95
		p.spread = 180.0
		p.initial_velocity_min = 3.2
		p.initial_velocity_max = 6.8
		p.gravity = Vector3(0.0, -9.8, 0.0)
		var box := BoxMesh.new()
		box.size = Vector3(0.07, 0.07, 0.16)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.84, 0.32)
		box.material = mat
		p.mesh = box
		root.add_child(p)
		return root

	var node: Node3D
	if pool:
		node = pool.call("acquire", "vfx_hit_spark", factory, parent_scene) as Node3D
	else:
		node = factory.call()
		parent_scene.add_child(node)

	node.global_position = world_pos
	var part := node.get_node("Particles") as CPUParticles3D
	if part and part.mesh and part.mesh.surface_get_material(0) is StandardMaterial3D:
		var m := part.mesh.surface_get_material(0) as StandardMaterial3D
		m.albedo_color = Color(1.0, 0.35, 0.18) if is_crit else Color(1.0, 0.86, 0.38)
	if part:
		part.restart()
		part.emitting = true

	parent_scene.get_tree().create_timer(0.42).timeout.connect(func() -> void:
		if is_instance_valid(node):
			if pool:
				pool.call("release", node)
			else:
				node.queue_free()
	)

static func _spawn_floating_damage(parent_scene: Node, world_pos: Vector3, damage_val: float, is_crit: bool) -> void:
	var pool := parent_scene.get_node_or_null("/root/ObjectPool")
	var factory := func() -> Label3D:
		var lbl := Label3D.new()
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.font_size = 42
		lbl.outline_size = 10
		return lbl

	var lbl: Label3D
	if pool:
		lbl = pool.call("acquire", "vfx_dmg_num", factory, parent_scene) as Label3D
	else:
		lbl = factory.call()
		parent_scene.add_child(lbl)

	lbl.global_position = world_pos + Vector3(randf_range(-0.25, 0.25), 0.25, randf_range(-0.25, 0.25))
	lbl.text = ("💥 %d!" if is_crit else "%d") % int(roundf(damage_val))
	lbl.modulate = Color(1.0, 0.86, 0.22, 1.0) if is_crit else Color(1.0, 0.96, 0.92, 1.0)
	lbl.scale = Vector3.ONE * (1.28 if is_crit else 0.95)

	var tw := lbl.create_tween()
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 1.15, 0.55)
	tw.parallel().tween_property(lbl, "modulate:a", 0.0, 0.55)
	tw.finished.connect(func() -> void:
		if is_instance_valid(lbl):
			lbl.modulate.a = 1.0
			if pool:
				pool.call("release", lbl)
			else:
				lbl.queue_free()
	)

static func spawn_aoe_ring(parent_scene: Node, center_pos: Vector3, radius: float, ring_col: Color, duration: float = 0.48) -> void:
	if not is_instance_valid(parent_scene):
		return
	var mesh_inst := MeshInstance3D.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2(radius * 2.1, radius * 2.1)
	mesh_inst.mesh = quad
	var sh := load("res://shaders/skill_aoe_ring.gdshader") as Shader
	var smat := ShaderMaterial.new()
	smat.shader = sh
	smat.set_shader_parameter("ring_color", ring_col)
	smat.set_shader_parameter("progress", 0.0)
	mesh_inst.material_override = smat
	parent_scene.add_child(mesh_inst)
	mesh_inst.global_position = center_pos + Vector3(0.0, 0.08, 0.0)

	var tw := mesh_inst.create_tween()
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(mesh_inst):
			smat.set_shader_parameter("progress", v)
	, 0.0, 1.0, duration)
	tw.finished.connect(mesh_inst.queue_free)

static func spawn_thunder_pillar(parent_scene: Node, strike_pos: Vector3) -> void:
	if not is_instance_valid(parent_scene):
		return
	spawn_aoe_ring(parent_scene, strike_pos, 4.8, Color(1.0, 0.82, 0.24, 0.96), 0.62)

	var bolt := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.25
	cyl.bottom_radius = 0.85
	cyl.height = 9.0
	bolt.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.92, 0.45, 0.88)
	bolt.material_override = mat
	parent_scene.add_child(bolt)
	bolt.global_position = strike_pos + Vector3(0.0, 4.5, 0.0)

	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.88, 0.42)
	flash.light_energy = 5.5
	flash.omni_range = 11.0
	bolt.add_child(flash)

	var tw := bolt.create_tween()
	tw.tween_property(bolt, "scale", Vector3(0.1, 1.0, 0.1), 0.36)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.36)
	tw.finished.connect(bolt.queue_free)

static func spawn_weapon_slash_arc(parent_scene: Node, origin_pos: Vector3, yaw_rad: float, col: Color = Color(1.0, 0.85, 0.38, 0.92), radius: float = 2.4) -> void:
	if not is_instance_valid(parent_scene) or not ResourceLoader.exists("res://shaders/weapon_slash_arc.gdshader"):
		return
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(radius * 2.0, radius * 2.0)
	mi.mesh = pm
	var smat := ShaderMaterial.new()
	smat.shader = load("res://shaders/weapon_slash_arc.gdshader") as Shader
	smat.set_shader_parameter("slash_color", col)
	smat.set_shader_parameter("fade_t", 0.0)
	mi.material_override = smat
	parent_scene.add_child(mi)
	mi.global_position = origin_pos + Vector3(0.0, 1.05, 0.0)
	mi.rotation = Vector3(0.0, yaw_rad - PI * 0.5, randf_range(-0.22, 0.22))

	var tw := mi.create_tween()
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(mi):
			smat.set_shader_parameter("fade_t", v)
	, 0.0, 1.0, 0.22)
	tw.finished.connect(mi.queue_free)

static func spawn_level_up_burst(parent_scene: Node, world_pos: Vector3) -> void:
	if not is_instance_valid(parent_scene):
		return
	spawn_aoe_ring(parent_scene, world_pos, 3.4, Color(1.0, 0.88, 0.32, 0.95), 0.72)
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 28
	p.lifetime = 0.95
	p.explosiveness = 0.85
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.9
	p.gravity = Vector3(0.0, 5.5, 0.0)
	var q := QuadMesh.new()
	q.size = Vector2(0.16, 0.16)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(1.0, 0.92, 0.42)
	q.material = m
	p.mesh = q
	parent_scene.add_child(p)
	p.global_position = world_pos + Vector3(0.0, 0.6, 0.0)
	p.emitting = true
	parent_scene.get_tree().create_timer(1.1).timeout.connect(p.queue_free)

static func spawn_death_soul_burst(parent_scene: Node, world_pos: Vector3, is_boss: bool = false) -> void:
	if not is_instance_valid(parent_scene):
		return
	var col := Color(1.0, 0.36, 0.68, 0.95) if is_boss else Color(0.55, 0.85, 1.0, 0.90)
	spawn_aoe_ring(parent_scene, world_pos, 4.2 if is_boss else 2.0, col, 0.55)
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 32 if is_boss else 16
	p.lifetime = 0.80
	p.explosiveness = 0.92
	p.spread = 180.0
	p.initial_velocity_min = 2.5
	p.initial_velocity_max = 6.2
	p.gravity = Vector3(0.0, 2.8, 0.0)
	var q := QuadMesh.new()
	q.size = Vector2(0.18, 0.18)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = col
	q.material = m
	p.mesh = q
	parent_scene.add_child(p)
	p.global_position = world_pos + Vector3(0.0, 1.0, 0.0)
	p.emitting = true
	parent_scene.get_tree().create_timer(0.95).timeout.connect(p.queue_free)
