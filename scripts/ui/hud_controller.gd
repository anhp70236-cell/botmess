class_name HUDController
extends CanvasLayer
## Giao diện chiến đấu (In-Game HUD) tiếng Việt chuẩn Safe Area màn hình ngang iPhone: Thanh HP, Năng lượng, Cấp độ, EXP, Vàng, Boss Bar, Thông báo Vật phẩm & Lên cấp, Joystick trái, Cụm nút phải.

signal pause_requested()
signal inventory_requested()
signal map_portal_interact_requested()

@onready var safe_margin: MarginContainer = %SafeMargin
@onready var hp_bar: ProgressBar = %HPBar
@onready var hp_label: Label = %HPLabel
@onready var energy_bar: ProgressBar = %EnergyBar
@onready var energy_label: Label = %EnergyLabel
@onready var exp_bar: ProgressBar = %EXPBar
@onready var level_label: Label = %LevelLabel
@onready var gold_label: Label = %GoldLabel
@onready var map_name_label: Label = %MapNameLabel
@onready var quest_label: Label = %QuestLabel
@onready var fps_label: Label = %FPSLabel
@onready var boss_box: VBoxContainer = %BossBox
@onready var boss_name_label: Label = %BossNameLabel
@onready var boss_phase_label: Label = %BossPhaseLabel
@onready var boss_hp_bar: ProgressBar = %BossHPBar
@onready var toast_label: Label = %ToastLabel
@onready var level_up_banner: PanelContainer = %LevelUpBanner
@onready var level_up_text: Label = %LevelUpText
@onready var joystick: TouchMoveJoystick = %VirtualJoystick
@onready var action_pad: TouchActionPad = %TouchActionPad
@onready var btn_pause: Button = %BtnPause
@onready var btn_bag: Button = %BtnBag

var _toast_timer: float = 0.0
var _level_banner_timer: float = 0.0

func _ready() -> void:
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)
	GameManager.fps_visibility_changed.connect(func(v: bool) -> void: fps_label.visible = v)
	fps_label.visible = GameManager.show_fps

	btn_pause.pressed.connect(func() -> void: pause_requested.emit())
	btn_bag.pressed.connect(func() -> void: inventory_requested.emit())

func _process(delta: float) -> void:
	if fps_label.visible:
		fps_label.text = "FPS: %d" % Engine.get_frames_per_second()
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			toast_label.visible = false
	if _level_banner_timer > 0.0:
		_level_banner_timer -= delta
		if _level_banner_timer <= 0.0:
			level_up_banner.visible = false

func _apply_safe_area() -> void:
	if not safe_margin:
		return
	var m := GameManager.get_safe_area_margins()
	safe_margin.add_theme_constant_override("margin_left", m["left"])
	safe_margin.add_theme_constant_override("margin_top", m["top"])
	safe_margin.add_theme_constant_override("margin_right", m["right"])
	safe_margin.add_theme_constant_override("margin_bottom", m["bottom"])

func bind_player(player: PlayerController, cam_rig: ThirdPersonCamera) -> void:
	if joystick:
		joystick.joystick_updated.connect(player.set_joystick_input)
	if action_pad:
		action_pad.action_triggered.connect(player.handle_touch_action)
	if cam_rig:
		cam_rig.register_ui_blocker(action_pad)
		cam_rig.register_ui_blocker(btn_pause)
		cam_rig.register_ui_blocker(btn_bag)

	player.hp_changed.connect(update_hp)
	player.energy_changed.connect(update_energy)
	player.exp_changed.connect(update_exp)
	player.leveled_up.connect(show_level_up)
	player.skill_cooldown_updated.connect(func(k: String, rem: float, dur: float, cost: float) -> void:
		if action_pad:
			action_pad.update_skill_cooldown(k, rem, dur, cost)
	)

	update_hp(player.current_hp, player.max_hp)
	update_energy(player.current_energy, player.max_energy)
	update_exp(player.current_exp, player.exp_to_next, player.level)

func update_hp(cur: float, mx: float) -> void:
	hp_bar.max_value = maxf(1.0, mx)
	hp_bar.value = cur
	hp_label.text = "SINH LỰC: %d / %d" % [int(ceilf(cur)), int(mx)]

func update_energy(cur: float, mx: float) -> void:
	energy_bar.max_value = maxf(1.0, mx)
	energy_bar.value = cur
	energy_label.text = "NĂNG LƯỢNG: %d / %d" % [int(cur), int(mx)]
	if action_pad:
		action_pad.set_current_energy(cur)

func update_exp(cur: int, req: int, lvl: int) -> void:
	level_label.text = "CẤP %d" % lvl
	exp_bar.max_value = maxi(1, req)
	exp_bar.value = cur

func update_gold(gold_amount: int) -> void:
	gold_label.text = "🪙 VÀNG: %d" % gold_amount

func update_map_title(map_title: String) -> void:
	map_name_label.text = "📍 " + map_title

func update_quest_text(txt: String) -> void:
	quest_label.text = txt

func show_boss_hud(boss_title: String, cur_hp: float, max_hp_val: float, phase_idx: int) -> void:
	boss_box.visible = true
	boss_name_label.text = "☠ " + boss_title
	var phase_titles := {
		1: "Giai đoạn 1 • Chiến đấu thường",
		2: "Giai đoạn 2 • Cường hóa Cuồng Nộ",
		3: "Giai đoạn 3 • Tuyệt kỹ Hủy Diệt",
	}
	boss_phase_label.text = phase_titles.get(phase_idx, "Giai đoạn %d" % phase_idx)
	boss_hp_bar.max_value = maxf(1.0, max_hp_val)
	boss_hp_bar.value = maxf(0.0, cur_hp)

func hide_boss_hud() -> void:
	boss_box.visible = false

func show_pickup_toast(message: String) -> void:
	toast_label.text = "✦ " + message
	toast_label.visible = true
	_toast_timer = 3.2

func show_level_up(new_level: int, stats: Dictionary) -> void:
	level_up_text.text = "THĂNG CẤP %d!  (+HP %d • +ATK %d • +DEF %d)" % [
		new_level,
		int(stats.get("max_hp", 0)),
		int(stats.get("attack", 0)),
		int(stats.get("defense", 0)),
	]
	level_up_banner.visible = true
	_level_banner_timer = 3.8
