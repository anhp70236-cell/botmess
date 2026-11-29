extends Node
## Bộ chạy tổng hợp toàn bộ kiểm thử tự động trong môi trường SceneTree chuẩn (đầy đủ Autoload Singletons như khi chạy thực tế trên iPhone).

func _ready() -> void:
	await _execute_all()

func _execute_all() -> void:
	var failures: Array[String] = []
	print("=== BẮT ĐẦU KIỂM THỬ TỰ ĐỘNG FANTASY RPG ===")

	# 1. Kiểm thử Nền tảng & Cấu hình iOS (Giai đoạn 1)
	if ProjectSettings.get_setting("application/config/name") != "FANTASY RPG":
		failures.append("Tên game không khớp FANTASY RPG")
	if int(ProjectSettings.get_setting("application/run/max_fps")) != 60:
		failures.append("Mục tiêu FPS phải là 60")
	if int(ProjectSettings.get_setting("display/window/handheld/orientation")) != 4:
		failures.append("Chế độ màn hình phải là 4 (Sensor Landscape)")
	if not bool(ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc")):
		failures.append("Chưa bật nén texture ASTC/ETC2 cho iOS")
	if String(ProjectSettings.get_setting("rendering/rendering_device/driver.ios")) != "metal":
		failures.append("Backend đồ họa iOS phải là Metal")

	for bus_name in ["Master", "Music", "SFX", "UI", "CaveSFX"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			failures.append("Thiếu Audio Bus: " + bus_name)

	var icon_tex := load("res://assets/icons/icon_1024.png") as Texture2D
	if not icon_tex or icon_tex.get_width() != 1024 or icon_tex.get_height() != 1024:
		failures.append("Icon iOS 1024x1024 không hợp lệ")

	# Kiểm thử MainMenu khởi tạo sạch
	var menu_packed := load("res://scenes/ui/main_menu.tscn") as PackedScene
	if not menu_packed:
		failures.append("Không nạp được scenes/ui/main_menu.tscn")
	else:
		var menu_inst := menu_packed.instantiate()
		add_child(menu_inst)
		await get_tree().process_frame
		menu_inst.queue_free()
		await get_tree().process_frame

	# 2. Kiểm thử Nhân vật 3D, Animation, Camera & Điều khiển cảm ứng (Giai đoạn 2+)
	var world_packed := load("res://scenes/main/game_world.tscn") as PackedScene
	if not world_packed:
		failures.append("Không nạp được scenes/main/game_world.tscn")
	else:
		var world := world_packed.instantiate()
		add_child(world)
		for i in range(6):
			await get_tree().physics_frame

		var player := world.get_node_or_null("Player") as PlayerController
		var cam := world.get_node_or_null("ThirdPersonCamera") as ThirdPersonCamera
		var hud := world.get_node_or_null("HUD") as HUDController

		if not player:
			failures.append("Thiếu PlayerController trong GameWorld")
		if not cam:
			failures.append("Thiếu ThirdPersonCamera trong GameWorld")
		if not hud:
			failures.append("Thiếu HUDController trong GameWorld")

		if player and player.animator:
			if not player.animator.has_required_animations():
				failures.append("Knight.glb thiếu các trạng thái animation bắt buộc")
			if not player.animator.right_hand_attachment:
				failures.append("Chưa gắn BoneAttachment3D vũ khí tay phải")

		# Mô phỏng di chuyển bằng Joystick ảo 8 hướng / Nước rút
		if player and hud and hud.joystick:
			var start_pos := player.global_position
			hud.joystick.set_simulated_input(Vector2(0.35, -0.92))
			for i in range(20):
				await get_tree().physics_frame
			if player.global_position.distance_to(start_pos) < 0.30:
				failures.append("Joystick không làm nhân vật di chuyển thực tế")
			hud.joystick.set_simulated_input(Vector2.ZERO)

		# Mô phỏng vuốt xoay Camera góc nhìn thứ ba & kẹp góc Pitch
		if cam:
			var yaw0 := cam.get_yaw_radians()
			cam.apply_look_delta(Vector2(150.0, -850.0))
			for i in range(8):
				await get_tree().physics_frame
			if absf(cam.get_yaw_radians() - yaw0) < 0.05:
				failures.append("Camera không phản hồi thao tác xoay")
			if cam.rotation_degrees.x > cam.max_pitch_deg + 0.5 or cam.rotation_degrees.x < cam.min_pitch_deg - 0.5:
				failures.append("Camera vượt giới hạn Pitch")

		# Kiểm thử Dodge i-frames & Combo
		if player:
			for i in range(15):
				await get_tree().physics_frame
			if not player.request_dodge() or not player.is_invincible():
				failures.append("Dodge hoặc thời gian bất tử (i-frames) không hoạt động")
			var hp_before := player.current_hp
			player.apply_damage(50.0)
			if player.current_hp != hp_before:
				failures.append("Nhân vật vẫn mất máu trong thời gian bất tử của Dodge")
			for i in range(32):
				await get_tree().physics_frame
			if not player.request_attack():
				failures.append("Đòn đánh thường không kích hoạt")

		# Chạy mở rộng bài kiểm thử các giai đoạn tiếp theo nếu đã có
		if ResourceLoader.exists("res://tests/extended_gameplay_checks.gd"):
			var ext_script := load("res://tests/extended_gameplay_checks.gd")
			var checker: RefCounted = ext_script.new()
			var more_errors: Array[String] = await checker.run_checks(self, world, player, hud)
			failures.append_array(more_errors)

		world.queue_free()
		await get_tree().process_frame

	if failures.size() > 0:
		for f in failures:
			printerr("[TEST FAIL] ", f)
		get_tree().quit(1)
		return

	print("[ALL TESTS PASS] Toàn bộ hệ thống kiểm thử tự động đạt 100%!")
	get_tree().quit(0)
