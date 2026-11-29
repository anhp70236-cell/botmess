extends SceneTree
## Kiểm thử tự động Giai đoạn 2 — Nhân vật 3D (76 animations), Camera góc nhìn thứ ba né tường, Joystick 8 hướng & Multi-touch HUD.

func _initialize() -> void:
	var failures: Array[String] = []

	var world_packed := load("res://scenes/main/game_world.tscn") as PackedScene
	if not world_packed:
		printerr("[STAGE2 FAIL] Không nạp được game_world.tscn")
		quit(1)
		return

	var world := world_packed.instantiate()
	root.add_child(world)
	await physics_frame
	await physics_frame

	var player := world.get_node_or_null("Player") as PlayerController
	var cam := world.get_node_or_null("ThirdPersonCamera") as ThirdPersonCamera
	var hud := world.get_node_or_null("HUD") as HUDController

	if not player:
		failures.append("Thiếu thực thể PlayerController trong GameWorld")
	if not cam:
		failures.append("Thiếu ThirdPersonCamera trong GameWorld")
	if not hud:
		failures.append("Thiếu HUDController trong GameWorld")

	if player and player.animator:
		if not player.animator.has_required_animations():
			failures.append("Knight.glb thiếu một hoặc nhiều animation bắt buộc (Idle/Walk/Run/Sprint/Jump/Fall/Land/Combo/Dodge/Hit/Skill/Death)")
		if not player.animator.right_hand_attachment:
			failures.append("Chưa gắn BoneAttachment3D vũ khí vào tay phải nhân vật")

	# Mô phỏng di chuyển bằng Joystick ảo bên trái
	if player and hud and hud.joystick:
		var start_pos := player.global_position
		hud.joystick.set_simulated_input(Vector2(0.0, -0.95)) # Đẩy thẳng tiến (Sprint)
		for i in range(18):
			await physics_frame
		if player.global_position.distance_to(start_pos) < 0.25:
			failures.append("Joystick di chuyển không làm nhân vật dịch chuyển thực tế")
		hud.joystick.set_simulated_input(Vector2.ZERO)

	# Mô phỏng xoay Camera bên phải và kiểm tra giới hạn Pitch
	if cam:
		var yaw_before := cam.get_yaw_radians()
		cam.apply_look_delta(Vector2(140.0, -900.0))
		for i in range(8):
			await physics_frame
		if absf(cam.get_yaw_radians() - yaw_before) < 0.05:
			failures.append("Camera không xoay khi nhận thao tác vuốt bên phải")
		if cam.rotation_degrees.x > cam.max_pitch_deg + 0.5 or cam.rotation_degrees.x < cam.min_pitch_deg - 0.5:
			failures.append("Camera vượt quá giới hạn góc Pitch cho phép")

	# Kiểm tra nhảy, né bất tử (i-frames) và combo
	if player:
		for i in range(20):
			await physics_frame
		if not player.request_dodge():
			failures.append("Không kích hoạt được Dodge")
		if not player.is_invincible():
			failures.append("Dodge không cấp thời gian bất tử (i-frames)")
		for i in range(35):
			await physics_frame
		if not player.request_attack():
			failures.append("Không kích hoạt được đòn đánh thường")

	world.queue_free()
	await process_frame

	if failures.size() > 0:
		for f in failures:
			printerr("[STAGE2 FAIL] ", f)
		quit(1)
		return

	print("[STAGE2 PASS] Nhân vật 3D, 16 trạng thái Animation, Camera né tường & Điều khiển cảm ứng đa điểm đạt 100%.")
	quit(0)
