extends SceneTree
## Kiểm thử tự động Giai đoạn 1 — Project Foundation, Cấu hình iOS, Bus âm thanh, Icon RGB 1024x1024 & Main Menu.

func _initialize() -> void:
	var failures: Array[String] = []

	if ProjectSettings.get_setting("application/config/name") != "FANTASY RPG":
		failures.append("Tên game không khớp FANTASY RPG")
	if int(ProjectSettings.get_setting("application/run/max_fps")) != 60:
		failures.append("Mục tiêu FPS phải là 60")
	if int(ProjectSettings.get_setting("display/window/handheld/orientation")) != 4:
		failures.append("Orientation phải là 4 (Sensor Landscape)")
	if not bool(ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc")):
		failures.append("import_etc2_astc phải bật cho iOS")
	if String(ProjectSettings.get_setting("rendering/rendering_device/driver.ios")) != "metal":
		failures.append("Driver iOS phải là metal")

	# Kiểm tra Audio Bus
	for bus_name in ["Master", "Music", "SFX", "UI", "CaveSFX"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			failures.append("Thiếu Audio Bus: " + bus_name)

	# Kiểm tra Icon iOS 1024x1024 không có kênh Alpha (yêu cầu của Xcode / App Store)
	var icon_img := Image.new()
	if icon_img.load("res://assets/icons/icon_1024.png") != OK:
		failures.append("Không đọc được icon_1024.png")
	else:
		if icon_img.get_width() != 1024 or icon_img.get_height() != 1024:
			failures.append("icon_1024.png không đúng kích thước 1024x1024")
		if icon_img.detect_alpha() != Image.ALPHA_NONE:
			failures.append("icon_1024.png không được chứa kênh alpha cho iOS")

	# Kiểm tra export_presets.cfg
	var cfg := ConfigFile.new()
	if cfg.load("res://export_presets.cfg") != OK:
		failures.append("Không đọc được export_presets.cfg")
	else:
		if String(cfg.get_value("preset.0", "platform", "")) != "iOS":
			failures.append("Export preset 0 không phải iOS")
		if String(cfg.get_value("preset.0.options", "application/bundle_identifier", "")) != "com.example.fantasyrpg":
			failures.append("Bundle ID không khớp com.example.fantasyrpg")

	# Khởi tạo thử MainMenu
	var menu_packed := load("res://scenes/ui/main_menu.tscn") as PackedScene
	if not menu_packed:
		failures.append("Không nạp được scenes/ui/main_menu.tscn")
	else:
		var inst := menu_packed.instantiate()
		root.add_child(inst)
		await process_frame
		inst.queue_free()
		await process_frame

	if failures.size() > 0:
		for f in failures:
			printerr("[STAGE1 FAIL] ", f)
		quit(1)
		return

	print("[STAGE1 PASS] Toàn bộ kiểm thử nền tảng dự án & iOS preset đạt 100%.")
	quit(0)
