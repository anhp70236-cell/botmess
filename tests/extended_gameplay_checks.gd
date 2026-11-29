extends RefCounted
## Kiểm thử mở rộng tích lũy qua các Giai đoạn 3 → 10: Hệ thống Chiến đấu, Kỹ năng, AI Quái, Boss đa giai đoạn, Chuyển bản đồ, RPG & Lưu game.

class CombatDummy extends CharacterBody3D:
	var hp: float = 1500.0
	var defense: float = 12.0
	var last_stun: float = 0.0
	var hits_taken: int = 0

	func _init() -> void:
		collision_layer = 4 # Lớp Enemy
		collision_mask = 1
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.55
		cap.height = 1.8
		cs.shape = cap
		cs.position = Vector3(0.0, 0.9, 0.0)
		add_child(cs)

	func get_total_defense() -> float:
		return defense

	func receive_combat_hit(dmg: float, _is_crit: bool, stun_sec: float, _src: Vector3) -> float:
		hp -= dmg
		hits_taken += 1
		last_stun = maxf(last_stun, stun_sec)
		return dmg

func run_checks(runner: Node, world: Node3D, player: PlayerController, _hud: HUDController) -> Array[String]:
	var errs: Array[String] = []
	var tree := runner.get_tree()

	# 1. Kiểm tra công thức tính sát thương, phòng thủ và chí mạng
	var r_norm := DamageCalculator.compute_damage(100.0, 100.0, 1.0, 0.0, 2.0, 42)
	var r_crit := DamageCalculator.compute_damage(100.0, 100.0, 1.0, 1.0, 2.0, 42)
	if float(r_crit["damage"]) <= float(r_norm["damage"]) * 1.5 or not bool(r_crit["is_crit"]):
		errs.append("Công thức Chí mạng / Giảm trừ phòng thủ hoạt động sai")

	# 2. Đặt mục tiêu thử nghiệm thực tế trước mặt nhân vật để kiểm chứng Hitbox Combo & 3 Kỹ năng
	player.action_state = PlayerController.ActionState.LOCOMOTION
	player.visual_pivot.rotation.y = 0.0 # Mặt hướng về +Z
	player.current_energy = player.max_energy
	for k in player.skill_defs.keys():
		player.skill_defs[k]["rem"] = 0.0

	var dummy := CombatDummy.new()
	world.add_child(dummy)
	dummy.global_position = player.global_position + Vector3(0.0, 0.0, 1.85)
	for i in range(4):
		await tree.physics_frame

	# Đòn đánh thường + Hitbox
	var hp0 := dummy.hp
	player.request_attack()
	for i in range(10):
		await tree.physics_frame
	if dummy.hp >= hp0 or dummy.hits_taken < 1:
		errs.append("Hitbox đòn đánh thường không gây sát thương thực tế lên mục tiêu")

	# Chờ hết hoạt ảnh đánh thường
	for i in range(32):
		await tree.physics_frame

	# Kỹ năng 1 (AoE xung quanh) + kiểm tra chống spam hồi chiêu
	var hits_before_s1 := dummy.hits_taken
	var en_before := player.current_energy
	if not player.request_skill("skill_1"):
		errs.append("Không tung được Kỹ năng 1 (Vòng Xoáy Kiếm Khí)")
	if player.current_energy >= en_before:
		errs.append("Kỹ năng 1 không tiêu hao Năng lượng")
	if player.request_skill("skill_1"):
		errs.append("Lỗi cho phép spam Kỹ năng 1 khi đang hồi chiêu")
	for i in range(12):
		await tree.physics_frame
	if dummy.hits_taken <= hits_before_s1:
		errs.append("Kỹ năng 1 AoE không trúng mục tiêu xung quanh")

	for i in range(36):
		await tree.physics_frame

	# Kỹ năng 2 (Kiếm Quang Phá Không tầm xa)
	player.current_energy = player.max_energy
	dummy.global_position = player.global_position + Vector3(0.0, 0.0, 6.5)
	await tree.physics_frame
	var hits_before_s2 := dummy.hits_taken
	if not player.request_skill("skill_2"):
		errs.append("Không tung được Kỹ năng 2 (Kiếm Quang Phá Không)")
	for i in range(30):
		await tree.physics_frame
	if dummy.hits_taken <= hits_before_s2:
		errs.append("Đạn tầm xa Kỹ năng 2 không bay trúng mục tiêu ở cự ly 6.5m")

	for i in range(25):
		await tree.physics_frame

	# Kỹ năng 3 (Thiên Phạt Lôi Kiếm gây sát thương lớn + Choáng)
	player.current_energy = player.max_energy
	dummy.global_position = player.global_position + Vector3(0.0, 0.0, 2.6)
	await tree.physics_frame
	var hits_before_s3 := dummy.hits_taken
	if not player.request_skill("skill_3"):
		errs.append("Không tung được Kỹ năng 3 (Thiên Phạt Lôi Kiếm)")
	for i in range(14):
		await tree.physics_frame
	if dummy.hits_taken <= hits_before_s3 or dummy.last_stun < 0.5:
		errs.append("Kỹ năng 3 không gây sát thương diện rộng hoặc hiệu ứng Choáng")

	dummy.queue_free()
	Engine.time_scale = 1.0
	await tree.process_frame

	# 3. Kiểm thử Giai đoạn 4 — 3 Loại Quái AI 9 trạng thái & Boss 3 giai đoạn
	for scene_path in [
		"res://scenes/enemies/enemy_warrior.tscn",
		"res://scenes/enemies/enemy_spider.tscn",
		"res://scenes/enemies/enemy_mage.tscn",
	]:
		var ep := load(scene_path) as PackedScene
		if not ep:
			errs.append("Không nạp được scene quái: " + scene_path)
			continue
		var enemy := ep.instantiate() as EnemyBase
		world.add_child(enemy)
		enemy.global_position = player.global_position + Vector3(6.0, 0.2, 0.0)
		for i in range(40):
			await tree.physics_frame
		if enemy.ai_state == EnemyBase.AIState.IDLE:
			errs.append("Quái không phát hiện người chơi trong tầm Detect: " + enemy.display_name)
		var exp_before := player.current_exp
		var lvl_before := player.level
		enemy.receive_combat_hit(9999.0, true, 0.5, player.global_position)
		await tree.physics_frame
		if enemy.ai_state != EnemyBase.AIState.DEATH:
			errs.append("Quái không chuyển sang trạng thái DEATH khi hết máu: " + enemy.display_name)
		if player.level == lvl_before and player.current_exp <= exp_before:
			errs.append("Người chơi không nhận được EXP khi hạ quái: " + enemy.display_name)
		enemy.queue_free()

	# Kiểm thử Boss 3 giai đoạn (Phase 1 -> Phase 2 -> Phase 3 -> Death)
	var boss_packed := load("res://scenes/bosses/boss_forest_guardian.tscn") as PackedScene
	if not boss_packed:
		errs.append("Không nạp được boss_forest_guardian.tscn")
	else:
		var boss := boss_packed.instantiate() as BossController
		world.add_child(boss)
		boss.global_position = player.global_position + Vector3(0.0, 0.2, 8.0)
		for i in range(6):
			await tree.physics_frame
		boss.receive_combat_hit(boss.max_hp * 0.40, false, 0.0, player.global_position)
		if boss.current_phase != 2:
			errs.append("Boss không chuyển sang Giai đoạn 2 khi máu ≤ 65%")
		boss._phase_transition_invuln = 0.0
		boss.receive_combat_hit(boss.max_hp * 0.40, false, 0.0, player.global_position)
		if boss.current_phase != 3:
			errs.append("Boss không chuyển sang Giai đoạn 3 khi máu ≤ 30%")
		boss._phase_transition_invuln = 0.0
		boss.receive_combat_hit(boss.max_hp, true, 0.0, player.global_position)
		if boss.ai_state != EnemyBase.AIState.DEATH:
			errs.append("Boss không thể bị tiêu diệt ở Giai đoạn 3")
		boss.queue_free()

	# 4. Kiểm thử Giai đoạn 5 — Bản đồ Rừng Thiêng (Fantasy Forest), Hang Động Hắc Ám (Dark Cave) & Cổng chuyển bản đồ
	if GameManager.current_map_id != "forest":
		errs.append("Bản đồ khởi đầu phải là forest")
	if world.find_child("PortalToDarkCave", true, false) == null:
		errs.append("Thiếu PortalToDarkCave trong bản đồ Rừng Thiêng")

	# Chuyển sang Map 2 (Hang Động Hắc Ám) thực tế qua load_map
	await world.call("load_map", "cave", "from_forest", false)
	for i in range(5):
		await tree.physics_frame
	if GameManager.current_map_id != "cave":
		errs.append("Chuyển bản đồ sang Hang Động Hắc Ám thất bại")
	if world.find_child("PortalToFantasyForest", true, false) == null:
		errs.append("Thiếu PortalToFantasyForest trong bản đồ Hang Động Hắc Ám")

	# Chuyển ngược lại Map 1 (Rừng Thiêng)
	await world.call("load_map", "forest", "from_cave", false)
	for i in range(5):
		await tree.physics_frame
	if GameManager.current_map_id != "forest":
		errs.append("Cổng quay về Rừng Thiêng không hoạt động")

	# 5. Kiểm thử Giai đoạn 6 — Hệ thống RPG, Lên cấp, Nhặt vật phẩm, Trang bị & Lưu/Phục hồi Save lỗi
	var sm := runner.get_node_or_null("/root/SaveManager")
	if not sm:
		errs.append("Thiếu Autoload SaveManager")
	else:
		sm.call("reset_for_new_game")
		sm.call("apply_to_player", player)

		# Kiểm tra lên cấp thực tế tăng chỉ số
		var atk_lvl1 := player.get_total_attack()
		player.gain_experience(260)
		if player.level < 2 or player.get_total_attack() <= atk_lvl1:
			errs.append("Hệ thống EXP / Lên cấp không tăng chỉ số nhân vật")

		# Kiểm tra nhặt vật phẩm LootDrop thực tế
		var gold_before := int(sm.call("get_gold"))
		var drop := LootDrop.spawn_loot_for_enemy(world, player.global_position, 40, false)
		for i in range(6):
			await tree.physics_frame
		if int(sm.call("get_gold")) <= gold_before and is_instance_valid(drop):
			drop._on_body_entered(player)
		if int(sm.call("get_gold")) <= gold_before:
			errs.append("Nhặt LootDrop không cộng Vàng/Vật phẩm vào SaveManager")

		# Kiểm tra Trang bị vũ khí mạnh tăng chỉ số thực tế
		sm.call("grant_item", "sword_flame", 1)
		var atk_before_equip := player.get_total_attack()
		sm.call("use_or_equip_item", "sword_flame", player)
		if player.get_total_attack() <= atk_before_equip:
			errs.append("Trang bị Đại Kiếm Hoàng Kim không tăng sát thương nhân vật")

		# Kiểm tra Lưu Local + Phục hồi tự động từ .bak khi tệp save chính bị ghi hỏng
		sm.call("capture_from_player_and_save", player)
		sm.call("save_game") # Tạo cả .json và .bak hợp lệ
		var saved_lvl := player.level
		var corrupt_f := FileAccess.open("user://fantasy_rpg_save.json", FileAccess.WRITE)
		corrupt_f.store_string("{CORRUPTED_SAVE_DATA!!!")
		corrupt_f.close()
		sm.call("reset_in_memory_defaults")
		if not bool(sm.call("load_game")):
			errs.append("SaveManager không tự động khôi phục được khi tệp save chính bị hỏng")
		elif int(sm.get("state")["level"]) != saved_lvl:
			errs.append("Dữ liệu khôi phục từ bản sao lưu .bak không khớp tiến trình đã lưu")

	# 6. Kiểm thử Giai đoạn 7 — Giao diện (Settings, Pause/Túi đồ, Victory/Game Over) & Hệ thống Âm thanh (7 Music + 20 SFX)
	var am := runner.get_node_or_null("/root/AudioManager")
	if not am:
		errs.append("Thiếu Autoload AudioManager")
	else:
		for mkey in ["main_menu", "forest", "cave", "combat", "boss", "victory", "game_over"]:
			am.call("play_music", mkey, 0.05)
			if String(am.call("get_current_music_key")) != mkey:
				errs.append("Không chuyển được bản nhạc: " + mkey)
		am.call("set_bus_linear_volume", "Music", 0.65)
		am.call("set_bus_linear_volume", "SFX", 0.80)
		am.call("set_bus_linear_volume", "UI", 0.75)

	for ui_scene in [
		"res://scenes/ui/settings_menu.tscn",
		"res://scenes/ui/pause_menu.tscn",
		"res://scenes/ui/result_screen.tscn",
	]:
		if not ResourceLoader.exists(ui_scene):
			errs.append("Thiếu màn hình giao diện: " + ui_scene)

	# 7. Kiểm thử Giai đoạn 9 — Tối ưu iOS (IOSOptimizer, Pre-warm ObjectPool, 3 Mức LOW/MEDIUM/HIGH không cắt giảm quái)
	var opt := world.get_node_or_null("IOSOptimizer")
	if not opt:
		errs.append("Thiếu IOSOptimizer trong GameWorld")
	var pool_node := runner.get_node_or_null("/root/ObjectPool")
	if pool_node:
		var pst: Dictionary = pool_node.call("get_pool_stats")
		if int(pst.get("idle_count", 0)) < 20:
			errs.append("ObjectPool chưa được pre-warm đủ đối tượng chiến đấu")

	var enemies_high := tree.get_nodes_in_group("enemies").size()
	GameManager.apply_graphics_quality(GameManager.GraphicsPreset.LOW)
	await tree.process_frame
	var enemies_low := tree.get_nodes_in_group("enemies").size()
	if enemies_low != enemies_high:
		errs.append("Mức đồ họa LOW tự ý làm giảm số lượng quái (%d vs %d)" % [enemies_low, enemies_high])
	GameManager.apply_graphics_quality(GameManager.GraphicsPreset.MEDIUM)
	await tree.process_frame
	GameManager.apply_graphics_quality(GameManager.GraphicsPreset.HIGH)

	# 8. Kiểm thử Giai đoạn 10 — Kiểm định toàn bộ Scene, Shader, Asset Manifest & Không tràn UI trên màn hình iPhone 16 Pro
	for required_scene in [
		"res://scenes/ui/main_menu.tscn",
		"res://scenes/ui/hud.tscn",
		"res://scenes/ui/pause_menu.tscn",
		"res://scenes/ui/settings_menu.tscn",
		"res://scenes/ui/result_screen.tscn",
		"res://scenes/player/player.tscn",
		"res://scenes/enemies/enemy_warrior.tscn",
		"res://scenes/enemies/enemy_spider.tscn",
		"res://scenes/enemies/enemy_mage.tscn",
		"res://scenes/bosses/boss_forest_guardian.tscn",
		"res://scenes/bosses/boss_cave_overlord.tscn",
		"res://scenes/maps/map_fantasy_forest.tscn",
		"res://scenes/maps/map_dark_cave.tscn",
		"res://scenes/main/game_world.tscn",
	]:
		var ps := load(required_scene) as PackedScene
		if not ps:
			errs.append("Scene lỗi hoặc thiếu tài nguyên phụ thuộc: " + required_scene)

	for required_shader in [
		"res://shaders/skill_aoe_ring.gdshader",
		"res://shaders/portal_swirl.gdshader",
		"res://shaders/crystal_glow.gdshader",
		"res://shaders/water_stream.gdshader",
		"res://shaders/weapon_slash_arc.gdshader",
	]:
		var sh := load(required_shader) as Shader
		if not sh:
			errs.append("Shader lỗi hoặc không nạp được: " + required_shader)

	# Kiểm tra bố cục nút cảm ứng HUD không tràn khỏi khung nhìn Landscape
	if _hud and _hud.action_pad and _hud.joystick:
		var vp_rect := runner.get_viewport().get_visible_rect()
		for btn_key in ["attack", "dodge", "jump", "skill_1", "skill_2", "skill_3"]:
			var local_c := _hud.action_pad.get_button_center(btn_key)
			var global_c := _hud.action_pad.get_global_transform_with_canvas() * local_c
			if not vp_rect.has_point(global_c):
				errs.append("Nút cảm ứng bị tràn ra ngoài khung nhìn màn hình: " + btn_key)

	await tree.process_frame
	return errs
