extends Node3D
## MAP 2 — HANG ĐỘNG HẮC ÁM (DARK CAVE)
## Hang động ngầm rộng 100x100m với trần đá khép kín, ánh sáng yếu, tinh thể phát sáng (Shader Fresnel), đuốc lửa, hạt bụi lơ lửng, tiếng vang CaveSFX, 3 khu vực chiến đấu, Minh Vương Hắc Động và Cổng quay về Rừng Thiêng.

func _ready() -> void:
	_build_cave_environment()
	_build_cavern_shell_and_paths()
	_populate_crystals_torches_and_pillars()
	_build_cave_dust_particles()
	_spawn_cave_enemies_and_boss()
	_spawn_cave_portal_and_markers()

func _build_cave_environment() -> void:
	var env := Environment.new()
	var cave_hdr := "res://assets/textures/cave_ibl_4k.hdr" if (GameManager.graphics_quality == GameManager.GraphicsPreset.HIGH and ResourceLoader.exists("res://assets/textures/cave_ibl_4k.hdr")) else "res://assets/textures/cave_night_2k.hdr"
	if ResourceLoader.exists(cave_hdr):
		var sky_mat := PanoramaSkyMaterial.new()
		sky_mat.panorama = load(cave_hdr) as Texture2D
		sky_mat.energy_multiplier = 0.22
		var sky := Sky.new()
		sky.sky_material = sky_mat
		env.background_mode = Environment.BG_SKY
		env.sky = sky
	else:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.02, 0.025, 0.05)

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.11, 0.14, 0.25)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = GameManager.graphics_quality >= GameManager.GraphicsPreset.MEDIUM
	env.glow_intensity = 0.85
	env.fog_enabled = true
	env.fog_light_color = Color(0.06, 0.08, 0.16)
	env.fog_density = 0.016

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# Ánh sáng định hướng mờ lạnh trong lòng hang để tạo khối bóng đổ 3D rõ nét
	var rim_dir := DirectionalLight3D.new()
	rim_dir.light_color = Color(0.42, 0.54, 0.88)
	rim_dir.light_energy = 0.42
	rim_dir.shadow_enabled = GameManager.graphics_quality >= GameManager.GraphicsPreset.MEDIUM
	rim_dir.rotation_degrees = Vector3(-58.0, 28.0, 0.0)
	add_child(rim_dir)

func _build_cavern_shell_and_paths() -> void:
	var cave_mat := PBRMaterialHelper.make_pbr_material("cave_rock", Vector3(22, 22, 22), Color(0.16, 0.17, 0.21))
	var altar_mat := PBRMaterialHelper.make_pbr_material("ancient_ruins", Vector3(10, 10, 10), Color(0.24, 0.22, 0.28))

	# Sàn đá hang động PBR 2K
	var floor_sb := StaticBody3D.new()
	floor_sb.collision_layer = 1
	var fcol := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(104.0, 2.0, 104.0)
	fcol.shape = fbox
	fcol.position = Vector3(0.0, -1.0, 0.0)
	floor_sb.add_child(fcol)

	var fmesh := MeshInstance3D.new()
	var fplane := PlaneMesh.new()
	fplane.size = Vector2(104.0, 104.0)
	fmesh.mesh = fplane
	fmesh.material_override = cave_mat
	floor_sb.add_child(fmesh)
	add_child(floor_sb)

	# Vòm trần hang động cao 16m tạo không gian ngầm chân thực mà không cản trở Camera góc nhìn thứ ba
	var vault_mat := PBRMaterialHelper.make_pbr_material("cavern_vault", Vector3(16, 16, 16), Color(0.14, 0.15, 0.20))
	var iron_mat := PBRMaterialHelper.make_pbr_material("abyss_iron", Vector3(6, 6, 6), Color(0.22, 0.20, 0.24))
	var steel_mat := PBRMaterialHelper.make_pbr_material("royal_steel", Vector3(8, 8, 8), Color(0.30, 0.34, 0.42))

	var ceiling := MeshInstance3D.new()
	var cplane := PlaneMesh.new()
	cplane.size = Vector2(106.0, 106.0)
	ceiling.mesh = cplane
	ceiling.position = Vector3(0.0, 16.5, 0.0)
	ceiling.rotation_degrees.x = 180.0
	ceiling.material_override = vault_mat
	add_child(ceiling)

	# Dòng sông ngầm phát quang chạy bên sườn hang động
	if ResourceLoader.exists("res://shaders/water_stream.gdshader"):
		var river := MeshInstance3D.new()
		var rplane := PlaneMesh.new()
		rplane.size = Vector2(9.0, 56.0)
		river.mesh = rplane
		river.position = Vector3(-19.5, 0.05, 0.0)
		var rmat := ShaderMaterial.new()
		rmat.shader = load("res://shaders/water_stream.gdshader") as Shader
		rmat.set_shader_parameter("shallow_color", Color(0.24, 0.72, 1.0, 0.85))
		rmat.set_shader_parameter("deep_color", Color(0.06, 0.10, 0.28, 0.96))
		river.material_override = rmat
		add_child(river)

	# Bệ tế đàn Đấu trường Minh Vương Hắc Động (vòng ngoài sắt cổ gỉ + tâm thép hoàng gia PBR 2K)
	var outer_ring := MeshInstance3D.new()
	var ocyl := CylinderMesh.new()
	ocyl.top_radius = 14.2
	ocyl.bottom_radius = 14.8
	ocyl.height = 0.18
	outer_ring.mesh = ocyl
	outer_ring.position = Vector3(0.0, 0.08, -32.0)
	outer_ring.material_override = iron_mat
	add_child(outer_ring)

	var throne := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 12.6
	cyl.bottom_radius = 13.4
	cyl.height = 0.28
	throne.mesh = cyl
	throne.position = Vector3(0.0, 0.14, -32.0)
	throne.material_override = steel_mat
	add_child(throne)

	# Tường đá bao quanh hang động (vật liệu PBR 2K chamber_wall)
	var wall_pbr := PBRMaterialHelper.make_pbr_material("chamber_wall", Vector3(12, 6, 12), Color(0.18, 0.18, 0.23))
	var half_ext := 48.0
	for cfg in [
		Vector3(0, 8, -half_ext), Vector3(0, 8, half_ext),
		Vector3(-half_ext, 8, 0), Vector3(half_ext, 8, 0),
	]:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(half_ext * 2.0, 18.0, 3.0) if absf(cfg.z) > 1.0 else Vector3(3.0, 18.0, half_ext * 2.0)
		cs.shape = b
		sb.position = cfg
		sb.add_child(cs)
		var wm := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b.size
		wm.mesh = bm
		wm.material_override = wall_pbr
		sb.add_child(wm)
		add_child(sb)

func _populate_crystals_torches_and_pillars() -> void:
	var crystal_shader := load("res://shaders/crystal_glow.gdshader") as Shader

	# 12 Cụm Tinh thể phát sáng dọc hành lang ngầm & Đấu trường Boss
	var crystal_spots := [
		{"pos": Vector3(-9.5, 0.0, 24.0), "col": Color(0.18, 0.82, 1.0)},
		{"pos": Vector3(9.5, 0.0, 20.0), "col": Color(0.56, 0.28, 1.0)},
		{"pos": Vector3(-11.0, 0.0, 6.0), "col": Color(0.18, 0.88, 0.92)},
		{"pos": Vector3(11.5, 0.0, 4.0), "col": Color(0.68, 0.24, 1.0)},
		{"pos": Vector3(-10.0, 0.0, -12.0), "col": Color(0.22, 0.78, 1.0)},
		{"pos": Vector3(10.5, 0.0, -14.0), "col": Color(0.85, 0.22, 0.88)},
		{"pos": Vector3(-13.5, 0.0, -32.0), "col": Color(0.88, 0.18, 0.96)},
		{"pos": Vector3(13.5, 0.0, -32.0), "col": Color(0.88, 0.18, 0.96)},
		{"pos": Vector3(0.0, 0.0, -45.0), "col": Color(1.0, 0.24, 0.56)},
		{"pos": Vector3(-22.0, 0.0, -4.0), "col": Color(0.20, 0.85, 1.0)},
		{"pos": Vector3(22.0, 0.0, -4.0), "col": Color(0.55, 0.30, 1.0)},
		{"pos": Vector3(18.0, 0.0, 18.0), "col": Color(0.22, 0.92, 0.82)},
	]
	for idx in range(crystal_spots.size()):
		var item: Dictionary = crystal_spots[idx]
		_spawn_crystal_cluster(item["pos"], item["col"], crystal_shader, idx % 2 == 0)

	# 8 Cây đuốc rực lửa dẫn lối chiến đấu
	for tpos in [
		Vector3(-4.8, 0.0, 26.0), Vector3(4.8, 0.0, 26.0),
		Vector3(-5.2, 0.0, 10.0), Vector3(5.2, 0.0, 10.0),
		Vector3(-5.5, 0.0, -8.0), Vector3(5.5, 0.0, -8.0),
		Vector3(-7.5, 0.0, -21.0), Vector3(7.5, 0.0, -21.0),
	]:
		_spawn_standing_torch(tpos)

	# Đá nhũ, cột cổ gãy, rương vàng Boss & hộp sọ trang trí hang động
	var rng := RandomNumberGenerator.new()
	rng.seed = 445566
	for i in range(42):
		var rx := rng.randf_range(-42.0, 42.0)
		var rz := rng.randf_range(-42.0, 42.0)
		if absf(rx) < 7.0 and rz > -38.0 and rz < 36.0:
			continue
		if Vector2(rx, rz + 32.0).length() < 14.0:
			continue
		var prop_list := [
			"res://assets/environments/cave/Rock3.glb",
			"res://assets/environments/cave/Rock4.glb",
			"res://assets/environments/cave/Column_Broken.glb",
			"res://assets/environments/cave/WallRocks.glb",
		]
		var ppath: String = prop_list[i % prop_list.size()]
		_place_cave_prop(ppath, Vector3(rx, 0.0, rz), rng.randf_range(1.3, 2.4), rng.randf() * TAU, true)

	_place_cave_prop("res://assets/environments/cave/Chest_gold.glb", Vector3(0.0, 0.25, -42.5), 1.5, 0.0, true)
	_place_cave_prop("res://assets/environments/cave/Skull.glb", Vector3(-3.2, 0.25, -41.0), 1.2, 0.4, false)
	_place_cave_prop("res://assets/environments/cave/Banner.glb", Vector3(-8.5, 0.25, -42.0), 1.6, 0.0, false)
	_place_cave_prop("res://assets/environments/cave/Banner.glb", Vector3(8.5, 0.25, -42.0), 1.6, 0.0, false)

func _spawn_crystal_cluster(pos: Vector3, col: Color, shader: Shader, with_light: bool) -> void:
	var cluster := Node3D.new()
	cluster.position = pos
	add_child(cluster)

	var smat := ShaderMaterial.new()
	smat.shader = shader
	smat.set_shader_parameter("crystal_albedo", col.darkened(0.25))
	smat.set_shader_parameter("crystal_emission", col)

	for shard in [
		{"off": Vector3(0, 1.35, 0), "r": 0.42, "h": 2.8, "rot": Vector3(0.08, 0.2, -0.06)},
		{"off": Vector3(0.55, 0.85, 0.25), "r": 0.28, "h": 1.8, "rot": Vector3(-0.22, 0.8, 0.28)},
		{"off": Vector3(-0.48, 0.75, -0.2), "r": 0.26, "h": 1.6, "rot": Vector3(0.25, -0.5, -0.30)},
	]:
		var mi := MeshInstance3D.new()
		var prism := CylinderMesh.new()
		prism.top_radius = 0.03
		prism.bottom_radius = shard["r"]
		prism.height = shard["h"]
		prism.radial_segments = 6
		mi.mesh = prism
		mi.position = shard["off"]
		mi.rotation = shard["rot"]
		mi.material_override = smat
		cluster.add_child(mi)

	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.75
	cyl.height = 2.6
	cs.shape = cyl
	cs.position = Vector3(0.0, 1.3, 0.0)
	sb.add_child(cs)
	cluster.add_child(sb)

	if with_light:
		var omni := OmniLight3D.new()
		omni.light_color = col
		omni.light_energy = 2.65
		omni.omni_range = 13.5
		omni.position = Vector3(0.0, 2.1, 0.0)
		cluster.add_child(omni)

func _spawn_standing_torch(pos: Vector3) -> void:
	var holder := Node3D.new()
	holder.position = pos
	add_child(holder)

	for candidate in ["res://assets/environments/cave/torch_lit.glb", "res://assets/environments/cave/Candelabrum_tall.glb", "res://assets/environments/cave/Torch.glb"]:
		if ResourceLoader.exists(candidate):
			var inst := (load(candidate) as PackedScene).instantiate() as Node3D
			inst.scale = Vector3.ONE * 1.35
			holder.add_child(inst)
			break

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.22)
	light.light_energy = 2.35
	light.omni_range = 11.5
	light.position = Vector3(0.0, 2.3, 0.0)
	holder.add_child(light)

	if GameManager.graphics_quality >= GameManager.GraphicsPreset.MEDIUM:
		var fire := CPUParticles3D.new()
		fire.amount = 10
		fire.lifetime = 0.55
		fire.position = Vector3(0.0, 2.15, 0.0)
		fire.gravity = Vector3(0.0, 3.2, 0.0)
		fire.spread = 22.0
		fire.initial_velocity_min = 0.3
		fire.initial_velocity_max = 0.8
		var q := QuadMesh.new()
		q.size = Vector2(0.22, 0.22)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.albedo_color = Color(1.0, 0.58, 0.16)
		q.material = m
		fire.mesh = q
		holder.add_child(fire)

func _place_cave_prop(path: String, pos: Vector3, sc: float, rot_y: float, with_col: bool) -> void:
	if not ResourceLoader.exists(path):
		return
	var inst := (load(path) as PackedScene).instantiate() as Node3D
	inst.position = pos
	inst.rotation.y = rot_y
	inst.scale = Vector3.ONE * sc
	add_child(inst)
	for child in inst.find_children("*", "GeometryInstance3D", true, false):
		(child as GeometryInstance3D).visibility_range_end = 85.0
	if with_col:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.position = pos + Vector3(0.0, 1.1, 0.0)
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.85
		cyl.height = 2.4
		cs.shape = cyl
		sb.add_child(cs)
		add_child(sb)

func _build_cave_dust_particles() -> void:
	if GameManager.graphics_quality == GameManager.GraphicsPreset.LOW:
		return
	var dust := CPUParticles3D.new()
	dust.name = "CaveDustMotes"
	dust.amount = 54
	dust.lifetime = 6.5
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(28.0, 5.0, 28.0)
	dust.position = Vector3(0.0, 4.0, 0.0)
	dust.gravity = Vector3(0.08, -0.12, 0.05)
	var q := QuadMesh.new()
	q.size = Vector2(0.08, 0.08)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(0.58, 0.78, 1.0, 0.65)
	q.material = m
	dust.mesh = q
	add_child(dust)

func _spawn_cave_enemies_and_boss() -> void:
	var spawns := [
		# Buồng hang 1: Lối vào ngầm
		{"scene": "res://scenes/enemies/enemy_spider.tscn", "pos": Vector3(-6.0, 0.3, 16.0)},
		{"scene": "res://scenes/enemies/enemy_spider.tscn", "pos": Vector3(6.5, 0.3, 14.5)},
		# Buồng hang 2: Hành lang Tinh thể
		{"scene": "res://scenes/enemies/enemy_warrior.tscn", "pos": Vector3(-6.5, 0.3, 1.5)},
		{"scene": "res://scenes/enemies/enemy_mage.tscn", "pos": Vector3(6.8, 0.3, -1.0)},
		# Buồng hang 3: Tiền sảnh Hắc Động
		{"scene": "res://scenes/enemies/enemy_warrior.tscn", "pos": Vector3(-7.0, 0.3, -14.0)},
		{"scene": "res://scenes/enemies/enemy_mage.tscn", "pos": Vector3(7.0, 0.3, -14.5)},
		{"scene": "res://scenes/enemies/enemy_spider.tscn", "pos": Vector3(0.0, 0.3, -17.5)},
	]
	for s in spawns:
		if ResourceLoader.exists(s["scene"]):
			var e := (load(s["scene"]) as PackedScene).instantiate() as Node3D
			e.position = s["pos"]
			add_child(e)

	if ResourceLoader.exists("res://scenes/bosses/boss_cave_overlord.tscn"):
		var boss := (load("res://scenes/bosses/boss_cave_overlord.tscn") as PackedScene).instantiate() as Node3D
		boss.position = Vector3(0.0, 0.35, -32.0)
		add_child(boss)

func _spawn_cave_portal_and_markers() -> void:
	var sp_default := Marker3D.new()
	sp_default.name = "Spawn_default"
	sp_default.position = Vector3(0.0, 0.35, 30.0)
	add_child(sp_default)

	var sp_from_forest := Marker3D.new()
	sp_from_forest.name = "Spawn_from_forest"
	sp_from_forest.position = Vector3(0.0, 0.35, 30.0)
	add_child(sp_from_forest)

	var portal := MapPortal.new()
	portal.name = "PortalToFantasyForest"
	portal.target_map_id = "forest"
	portal.target_spawn_tag = "from_cave"
	portal.portal_title = "CỔNG TRỞ VỀ RỪNG THIÊNG"
	portal.portal_inner_color = Color(0.24, 0.96, 0.58, 0.95)
	portal.portal_outer_color = Color(0.18, 0.72, 1.0, 0.95)
	portal.position = Vector3(0.0, 0.0, 36.5)
	add_child(portal)
