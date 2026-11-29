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

	await tree.process_frame
	return errs
