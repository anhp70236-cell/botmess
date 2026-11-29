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
	return errs
