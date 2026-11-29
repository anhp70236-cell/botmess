extends Node3D
## MAP 1 — RỪNG THIÊNG HUYỀN ẢO (FANTASY FOREST)
## Bản đồ rừng rộng 110x110m sử dụng PBR 2K, HDRI tự nhiên, sương mù nhẹ, lá rơi, 3 khu vực quái, Thánh điện Boss và Cổng sang Hang Động Hắc Ám.

func _ready() -> void:
	_build_environment_and_lighting()
	_build_terrain_and_paths()
	_scatter_forest_props()
	_build_forest_particles()
	_spawn_enemies_and_boss()
	_spawn_portal_and_markers()

func _build_environment_and_lighting() -> void:
	var env := Environment.new()
	var hdr_path := "res://assets/textures/forest_ibl_4k.hdr"
	if GameManager.graphics_quality == GameManager.GraphicsPreset.MEDIUM and ResourceLoader.exists("res://assets/textures/sanctuary_sky_4k.hdr"):
		hdr_path = "res://assets/textures/sanctuary_sky_4k.hdr"
	elif GameManager.graphics_quality == GameManager.GraphicsPreset.LOW or not ResourceLoader.exists(hdr_path):
		hdr_path = "res://assets/textures/forest_sky_2k.hdr"
	if ResourceLoader.exists(hdr_path):
		var sky_mat := PanoramaSkyMaterial.new()
		sky_mat.panorama = load(hdr_path) as Texture2D
		sky_mat.energy_multiplier = 1.05
		var sky := Sky.new()
		sky.sky_material = sky_mat
		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_sky_contribution = 0.75
	else:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.45, 0.68, 0.92)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.55, 0.72, 0.62)

	env.ambient_light_energy = 0.95
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = GameManager.graphics_quality >= GameManager.GraphicsPreset.MEDIUM
	env.glow_intensity = 0.52
	env.fog_enabled = true
	env.fog_light_color = Color(0.68, 0.82, 0.76)
	env.fog_density = 0.0065
	env.fog_aerial_perspective = 0.45

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.94, 0.80)
	sun.light_energy = 1.65
	sun.shadow_enabled = GameManager.graphics_quality >= GameManager.GraphicsPreset.MEDIUM
	sun.directional_shadow_max_distance = 68.0
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	add_child(sun)

func _build_terrain_and_paths() -> void:
	var nav_region := NavigationRegion3D.new()
	nav_region.name = "ForestNavRegion"
	var nav_mesh := NavigationMesh.new()
	var verts := PackedVector3Array([
		Vector3(-52, 0, -52), Vector3(52, 0, -52),
		Vector3(52, 0, 52), Vector3(-52, 0, 52),
	])
	nav_mesh.vertices = verts
	nav_mesh.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	nav_region.navigation_mesh = nav_mesh
	add_child(nav_region)

	# Mặt đất rừng PBR 2K
	var ground_body := StaticBody3D.new()
	ground_body.collision_layer = 1
	var gcol := CollisionShape3D.new()
	var gbox := BoxShape3D.new()
	gbox.size = Vector3(114.0, 2.0, 114.0)
	gcol.shape = gbox
	gcol.position = Vector3(0.0, -1.0, 0.0)
	ground_body.add_child(gcol)

	var gmesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(114.0, 114.0)
	plane.subdivide_width = 16
	plane.subdivide_depth = 16
	gmesh.mesh = plane
	gmesh.material_override = PBRMaterialHelper.make_pbr_material("forest_ground", Vector3(28, 28, 28), Color(0.22, 0.38, 0.18))
	ground_body.add_child(gmesh)
	add_child(ground_body)

	# Con đường đá cổ dẫn qua các khu vực chiến đấu tới Đấu trường Boss & Cổng Hang Động
	var road_mat := PBRMaterialHelper.make_pbr_material("sanctuary_cobble", Vector3(6, 18, 6), Color(0.45, 0.44, 0.40))
	var trail_mat := PBRMaterialHelper.make_pbr_material("forest_trail", Vector3(8, 8, 8), Color(0.35, 0.28, 0.20))
	var ruins_mat := PBRMaterialHelper.make_pbr_material("ruins_brick", Vector3(6, 6, 6), Color(0.42, 0.40, 0.38))
	for seg in [
		{"pos": Vector3(0, 0.03, 18), "sz": Vector2(5.5, 36.0), "mat": trail_mat},
		{"pos": Vector3(0, 0.03, -18), "sz": Vector2(6.0, 36.0), "mat": road_mat},
		{"pos": Vector3(18, 0.03, -6), "sz": Vector2(32.0, 4.8), "mat": road_mat},
	]:
		var rmesh := MeshInstance3D.new()
		var rplane := PlaneMesh.new()
		rplane.size = seg["sz"]
		rmesh.mesh = rplane
		rmesh.position = seg["pos"]
		rmesh.material_override = seg["mat"]
		add_child(rmesh)

	# Hồ suối linh khí trong vắt bên cạnh Thánh đường Rừng Thiêng (Shader nước sóng đôi + nền đá suối PBR 2K)
	var bed := MeshInstance3D.new()
	var bed_plane := PlaneMesh.new()
	bed_plane.size = Vector2(16.0, 11.0)
	bed.mesh = bed_plane
	bed.position = Vector3(-20.0, 0.02, 8.0)
	bed.material_override = PBRMaterialHelper.make_pbr_material("stream_bed", Vector3(5, 5, 5), Color(0.28, 0.32, 0.34))
	add_child(bed)

	if ResourceLoader.exists("res://shaders/water_stream.gdshader"):
		var water := MeshInstance3D.new()
		var wplane := PlaneMesh.new()
		wplane.size = Vector2(15.2, 10.2)
		water.mesh = wplane
		water.position = Vector3(-20.0, 0.07, 8.0)
		var wmat := ShaderMaterial.new()
		wmat.shader = load("res://shaders/water_stream.gdshader") as Shader
		water.material_override = wmat
		add_child(water)

	# Thân đại thụ cổ ngữ phủ vỏ cây 2K PBR bên rìa hồ
	var trunk := MeshInstance3D.new()
	var tcyl := CylinderMesh.new()
	tcyl.top_radius = 1.15
	tcyl.bottom_radius = 1.65
	tcyl.height = 5.5
	trunk.mesh = tcyl
	trunk.position = Vector3(-26.0, 2.5, 8.0)
	trunk.material_override = PBRMaterialHelper.make_pbr_material("sacred_bark", Vector3(3, 3, 3), Color(0.28, 0.20, 0.14))
	add_child(trunk)

	# Nền Đấu trường Boss Rừng Thiêng (Bắc)
	var arena := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 12.5
	cyl.bottom_radius = 13.2
	cyl.height = 0.22
	arena.mesh = cyl
	arena.position = Vector3(0.0, 0.08, -34.0)
	arena.material_override = ruins_mat
	add_child(arena)

	# Bệ đá nguyên khối (monolith_granite 2K PBR) & thảm rừng sâu (deep_woods 2K PBR) quanh khu Cổng Dịch Chuyển
	var portal_plaza := MeshInstance3D.new()
	var pp_cyl := CylinderMesh.new()
	pp_cyl.top_radius = 6.2
	pp_cyl.bottom_radius = 6.8
	pp_cyl.height = 0.18
	portal_plaza.mesh = pp_cyl
	portal_plaza.position = Vector3(33.0, 0.06, -6.0)
	portal_plaza.material_override = PBRMaterialHelper.make_pbr_material("monolith_granite", Vector3(4, 4, 4), Color(0.42, 0.42, 0.45))
	add_child(portal_plaza)

	var glade_patch := MeshInstance3D.new()
	var gp_plane := PlaneMesh.new()
	gp_plane.size = Vector2(26.0, 26.0)
	glade_patch.mesh = gp_plane
	glade_patch.position = Vector3(20.0, 0.02, 20.0)
	glade_patch.material_override = PBRMaterialHelper.make_pbr_material("deep_woods", Vector3(8, 8, 8), Color(0.20, 0.34, 0.16))
	add_child(glade_patch)

	# Tường biên tự nhiên vô hình + vách đá chặn rìa bản đồ
	_build_boundary_walls(54.0)

func _build_boundary_walls(half_ext: float) -> void:
	var rock_mat := PBRMaterialHelper.make_pbr_material("mossy_rock", Vector3(4, 4, 4), Color(0.32, 0.36, 0.30))
	for cfg in [
		Vector3(0, 3, -half_ext), Vector3(0, 3, half_ext),
		Vector3(-half_ext, 3, 0), Vector3(half_ext, 3, 0),
	]:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(half_ext * 2.0, 8.0, 2.0) if absf(cfg.z) > 1.0 else Vector3(2.0, 8.0, half_ext * 2.0)
		cs.shape = b
		sb.position = cfg
		sb.add_child(cs)
		add_child(sb)

	# Vách đá phủ rêu chạy dọc biên bản đồ
	var rng := RandomNumberGenerator.new()
	rng.seed = 202601
	for i in range(36):
		var ang := (float(i) / 36.0) * TAU
		var pos := Vector3(cos(ang) * 50.5, 0.0, sin(ang) * 50.5)
		_place_glb_prop(
			"res://assets/environments/forest/Rock1.glb" if i % 2 == 0 else "res://assets/environments/forest/Rock2.glb",
			pos,
			rng.randf_range(2.6, 4.2),
			rng.randf() * TAU,
			true,
			1.8,
			rock_mat
		)

func _scatter_forest_props() -> void:
	var tree_paths := [
		"res://assets/environments/forest/PineTree_1.glb",
		"res://assets/environments/forest/PineTree_3.glb",
		"res://assets/environments/forest/CommonTree_1.glb",
		"res://assets/environments/forest/CommonTree_3.glb",
		"res://assets/environments/forest/BirchTree_1.glb",
	]
	var underbrush_paths := [
		"res://assets/environments/forest/Bush_1.glb",
		"res://assets/environments/forest/BushBerries_1.glb",
		"res://assets/environments/forest/Grass.glb",
		"res://assets/environments/forest/Flowers.glb",
	]

	var rng := RandomNumberGenerator.new()
	rng.seed = 778899

	# Trồng 72 cây rừng chi tiết (tránh đường chính và đấu trường Boss để camera & AI thông thoáng)
	var placed_trees := 0
	var attempts := 0
	while placed_trees < 72 and attempts < 300:
		attempts += 1
		var px := rng.randf_range(-46.0, 46.0)
		var pz := rng.randf_range(-46.0, 46.0)
		if absf(px) < 6.5 and pz > -40.0 and pz < 38.0:
			continue
		if Vector2(px, pz + 34.0).length() < 14.5: # Giữ trống Đấu trường Boss
			continue
		if Vector2(px - 33.0, pz + 6.0).length() < 8.5: # Giữ trống khu Cổng dịch chuyển
			continue
		var tpath: String = tree_paths[placed_trees % tree_paths.size()]
		_place_glb_prop(tpath, Vector3(px, 0.0, pz), rng.randf_range(1.35, 2.15), rng.randf() * TAU, true, 0.55)
		placed_trees += 1

	# Thảm cỏ, bụi cây và hoa rừng (LOD tự ẩn ở xa > 55m để giữ 60 FPS trên iPhone)
	var detail_count := 45 if GameManager.graphics_quality == GameManager.GraphicsPreset.LOW else 90
	for i in range(detail_count):
		var ux := rng.randf_range(-44.0, 44.0)
		var uz := rng.randf_range(-44.0, 44.0)
		if Vector2(ux, uz + 34.0).length() < 12.0:
			continue
		var upath: String = underbrush_paths[i % underbrush_paths.size()]
		_place_glb_prop(upath, Vector3(ux, 0.0, uz), rng.randf_range(0.95, 1.55), rng.randf() * TAU, false, 0.0, null, 55.0)

	# Cột đá cổ tích & gạch nền Thánh đường quanh Đấu trường Boss Rừng Thiêng
	var pillar_path := "res://assets/environments/cave/pillar_decorated.glb" if ResourceLoader.exists("res://assets/environments/cave/pillar_decorated.glb") else "res://assets/environments/cave/Column.glb"
	for i in range(6):
		var a := (float(i) / 6.0) * TAU + 0.25
		var cpos := Vector3(cos(a) * 12.2, 0.0, -34.0 + sin(a) * 12.2)
		_place_glb_prop(pillar_path, cpos, 1.45, -a, true, 0.65)
	_place_glb_prop("res://assets/environments/cave/Floor_Tile_Large.glb", Vector3(0.0, 0.05, -21.0), 1.5, 0.0, false)

func _place_glb_prop(
	path: String,
	pos: Vector3,
	sc: float,
	rot_y: float,
	with_collider: bool,
	col_radius: float = 0.6,
	override_mat: Material = null,
	lod_max_dist: float = 95.0
) -> void:
	if not ResourceLoader.exists(path):
		return
	var packed := load(path) as PackedScene
	if not packed:
		return
	var inst := packed.instantiate() as Node3D
	inst.position = pos
	inst.rotation.y = rot_y
	inst.scale = Vector3.ONE * sc
	add_child(inst)

	for child in inst.find_children("*", "GeometryInstance3D", true, false):
		var gi := child as GeometryInstance3D
		gi.visibility_range_end = lod_max_dist
		gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		if override_mat:
			gi.material_override = override_mat

	if with_collider and col_radius > 0.05:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.position = pos + Vector3(0.0, 1.2, 0.0)
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = col_radius
		cyl.height = 2.6
		cs.shape = cyl
		sb.add_child(cs)
		add_child(sb)

func _build_forest_particles() -> void:
	if GameManager.graphics_quality == GameManager.GraphicsPreset.LOW:
		return
	var leaves := CPUParticles3D.new()
	leaves.name = "FallingLeavesParticles"
	leaves.amount = 48
	leaves.lifetime = 5.5
	leaves.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	leaves.emission_box_extents = Vector3(32.0, 6.0, 32.0)
	leaves.position = Vector3(0.0, 7.5, 0.0)
	leaves.gravity = Vector3(0.45, -1.1, 0.25)
	leaves.initial_velocity_min = 0.3
	leaves.initial_velocity_max = 0.9
	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.10)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_color = Color(0.88, 0.96, 0.46, 0.85)
	quad.material = mat
	leaves.mesh = quad
	add_child(leaves)

func _spawn_enemies_and_boss() -> void:
	var spawns := [
		# Khu vực 1: Bìa rừng phía Nam
		{"scene": "res://scenes/enemies/enemy_spider.tscn", "pos": Vector3(-7.5, 0.3, 18.0)},
		{"scene": "res://scenes/enemies/enemy_warrior.tscn", "pos": Vector3(6.5, 0.3, 14.0)},
		# Khu vực 2: Ngã tư Rừng Giữa
		{"scene": "res://scenes/enemies/enemy_warrior.tscn", "pos": Vector3(-8.0, 0.3, -2.0)},
		{"scene": "res://scenes/enemies/enemy_mage.tscn", "pos": Vector3(7.5, 0.3, -4.5)},
		{"scene": "res://scenes/enemies/enemy_spider.tscn", "pos": Vector3(0.0, 0.3, -9.0)},
		# Khu vực 3: Lối dẫn sang Cổng Hang Động (Đông)
		{"scene": "res://scenes/enemies/enemy_warrior.tscn", "pos": Vector3(19.0, 0.3, -8.5)},
		{"scene": "res://scenes/enemies/enemy_mage.tscn", "pos": Vector3(23.5, 0.3, -3.5)},
	]
	for s in spawns:
		if ResourceLoader.exists(s["scene"]):
			var e := (load(s["scene"]) as PackedScene).instantiate() as Node3D
			e.position = s["pos"]
			add_child(e)

	if ResourceLoader.exists("res://scenes/bosses/boss_forest_guardian.tscn"):
		var boss := (load("res://scenes/bosses/boss_forest_guardian.tscn") as PackedScene).instantiate() as Node3D
		boss.position = Vector3(0.0, 0.3, -34.0)
		add_child(boss)

func _spawn_portal_and_markers() -> void:
	var sp_default := Marker3D.new()
	sp_default.name = "Spawn_default"
	sp_default.position = Vector3(0.0, 0.35, 34.0)
	add_child(sp_default)

	var sp_player := Marker3D.new()
	sp_player.name = "PlayerSpawn"
	sp_player.position = Vector3(0.0, 0.35, 34.0)
	add_child(sp_player)

	var sp_from_cave := Marker3D.new()
	sp_from_cave.name = "Spawn_from_cave"
	sp_from_cave.position = Vector3(28.5, 0.35, -6.0)
	add_child(sp_from_cave)

	var portal := MapPortal.new()
	portal.name = "PortalToDarkCave"
	portal.target_map_id = "cave"
	portal.target_spawn_tag = "from_forest"
	portal.portal_title = "CỔNG VÀO HANG ĐỘNG HẮC ÁM"
	portal.portal_inner_color = Color(0.68, 0.28, 1.0, 0.95)
	portal.portal_outer_color = Color(0.18, 0.76, 1.0, 0.95)
	portal.position = Vector3(34.0, 0.0, -6.0)
	portal.rotation.y = -PI * 0.5
	add_child(portal)
