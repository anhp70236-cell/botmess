extends Control
## Màn hình Menu Chính tiếng Việt cho FANTASY RPG (tương thích Safe Area màn hình ngang iPhone).

@onready var btn_play: Button = %BtnPlay
@onready var btn_continue: Button = %BtnContinue
@onready var btn_settings: Button = %BtnSettings
@onready var btn_credits: Button = %BtnCredits
@onready var btn_exit: Button = %BtnExit
@onready var credits_panel: PanelContainer = %CreditsPanel
@onready var btn_close_credits: Button = %BtnCloseCredits
@onready var safe_margin: MarginContainer = %SafeMargin

var _backdrop_pivot: Node3D
var _settings_instance: Control

func _ready() -> void:
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)

	btn_play.pressed.connect(_on_play_pressed)
	btn_continue.pressed.connect(_on_continue_pressed)
	btn_settings.pressed.connect(_on_settings_pressed)
	btn_credits.pressed.connect(_on_credits_pressed)
	btn_exit.pressed.connect(_on_exit_pressed)
	btn_close_credits.pressed.connect(func() -> void:
		_play_ui_click()
		credits_panel.visible = false
	)

	# Ẩn nút Thoát trên iOS theo chuẩn Apple Human Interface Guidelines
	if OS.get_name() == "iOS":
		btn_exit.visible = false

	_refresh_continue_state()
	_build_live_3d_background()

	if has_node("/root/AudioManager"):
		get_node("/root/AudioManager").call("play_music", "main_menu")

func _process(delta: float) -> void:
	if _backdrop_pivot:
		_backdrop_pivot.rotate_y(delta * 0.22)

func _apply_safe_area() -> void:
	if not safe_margin:
		return
	var m := GameManager.get_safe_area_margins()
	safe_margin.add_theme_constant_override("margin_left", m["left"] + 20)
	safe_margin.add_theme_constant_override("margin_top", m["top"] + 12)
	safe_margin.add_theme_constant_override("margin_right", m["right"] + 20)
	safe_margin.add_theme_constant_override("margin_bottom", m["bottom"] + 12)

func _refresh_continue_state() -> void:
	var has_save := false
	if has_node("/root/SaveManager"):
		has_save = bool(get_node("/root/SaveManager").call("has_valid_save"))
	btn_continue.disabled = not has_save

func _build_live_3d_background() -> void:
	var sub_container := $SubViewportContainer as SubViewportContainer
	if not sub_container:
		return
	var sub_vp := sub_container.get_node("SubViewport") as SubViewport
	if not sub_vp or sub_vp.get_child_count() > 0:
		return

	var root3d := Node3D.new()
	root3d.name = "MenuDiorama3D"
	sub_vp.add_child(root3d)

	var env := Environment.new()
	if ResourceLoader.exists("res://assets/textures/menu_sunrise_4k.hdr"):
		var sky_mat := PanoramaSkyMaterial.new()
		sky_mat.panorama = load("res://assets/textures/menu_sunrise_4k.hdr") as Texture2D
		sky_mat.energy_multiplier = 0.85
		var sky := Sky.new()
		sky.sky_material = sky_mat
		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	else:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.05, 0.08, 0.16)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.26, 0.38, 0.62)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.65
	env.fog_enabled = true
	env.fog_light_color = Color(0.09, 0.16, 0.28)
	env.fog_density = 0.018
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	root3d.add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.91, 0.76)
	sun.light_energy = 1.8
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
	root3d.add_child(sun)

	var rim := OmniLight3D.new()
	rim.light_color = Color(0.28, 0.74, 1.0)
	rim.light_energy = 2.6
	rim.omni_range = 10.0
	rim.position = Vector3(-2.4, 2.5, -1.5)
	root3d.add_child(rim)

	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 2.05, 4.8)
	cam.look_at_from_position(cam.position, Vector3(-0.8, 1.1, 0.0), Vector3.UP)
	cam.fov = 52.0
	root3d.add_child(cam)

	_backdrop_pivot = Node3D.new()
	_backdrop_pivot.position = Vector3(-1.35, 0.0, 0.0)
	root3d.add_child(_backdrop_pivot)

	# Bệ đá cổ ngữ 3D
	var pedestal := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.65
	cyl.bottom_radius = 1.95
	cyl.height = 0.36
	pedestal.mesh = cyl
	var ped_mat := StandardMaterial3D.new()
	ped_mat.albedo_color = Color(0.16, 0.2, 0.28)
	ped_mat.roughness = 0.55
	ped_mat.metallic = 0.35
	pedestal.material_override = ped_mat
	pedestal.position = Vector3(0.0, -0.18, 0.0)
	_backdrop_pivot.add_child(pedestal)

	# Nếu đã có mô hình Hiệp Sĩ 3D thực tế thì hiển thị ngay trên bệ đá Menu
	if ResourceLoader.exists("res://assets/characters/Knight.glb"):
		var packed := load("res://assets/characters/Knight.glb") as PackedScene
		if packed:
			var hero := packed.instantiate()
			_backdrop_pivot.add_child(hero)
			var anim := hero.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if anim:
				for candidate in ["Idle", "Unarmed_Idle", "Rig|Idle"]:
					if anim.has_animation(candidate):
						anim.play(candidate)
						break

func _play_ui_click() -> void:
	if has_node("/root/AudioManager"):
		get_node("/root/AudioManager").call("play_ui", "ui_click")

func _on_play_pressed() -> void:
	_play_ui_click()
	GameManager.start_new_game()

func _on_continue_pressed() -> void:
	_play_ui_click()
	GameManager.continue_saved_game()

func _on_settings_pressed() -> void:
	_play_ui_click()
	if not _settings_instance and ResourceLoader.exists("res://scenes/ui/settings_menu.tscn"):
		var scene := load("res://scenes/ui/settings_menu.tscn") as PackedScene
		if scene:
			_settings_instance = scene.instantiate() as Control
			add_child(_settings_instance)
	if _settings_instance:
		_settings_instance.visible = true

func _on_credits_pressed() -> void:
	_play_ui_click()
	credits_panel.visible = true

func _on_exit_pressed() -> void:
	_play_ui_click()
	get_tree().quit()
