extends Node
## Hệ thống Lưu Trữ Cục Bộ (Local SaveManager), Túi đồ (Inventory), Trang bị (Equipment), Nhiệm vụ (Quests) & Điểm cao.
## Có kiểm tra toàn vẹn SHA-256 và tự động khôi phục từ bản sao lưu (.bak) khi tệp save bị hỏng.

signal inventory_changed()
signal equipment_changed()
signal gold_changed(new_gold: int)
signal quest_updated(quest_summary: String)

const SAVE_PATH := "user://fantasy_rpg_save.json"
const BACKUP_PATH := "user://fantasy_rpg_save.bak"
const TEMP_PATH := "user://fantasy_rpg_save.tmp"
const SAVE_SCHEMA_VERSION := 1
const INTEGRITY_SALT := "FANTASY_RPG_IOS_V1_INTEGRITY"

var state: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	reset_in_memory_defaults()
	# Nạp trước phần cài đặt âm lượng / đồ họa nếu đã có save hợp lệ
	if has_valid_save():
		load_game()

func reset_in_memory_defaults() -> void:
	state = {
		"version": SAVE_SCHEMA_VERSION,
		"level": 1,
		"current_exp": 0,
		"exp_to_next": 100,
		"current_hp": 220.0,
		"max_hp": 220.0,
		"current_energy": 100.0,
		"max_energy": 100.0,
		"base_attack": 28.0,
		"base_defense": 10.0,
		"crit_chance": 0.15,
		"gold": 50,
		"high_score": 0,
		"current_map_id": "forest",
		"inventory": {
			"potion_hp": 3,
			"potion_energy": 2,
			"sword_iron": 1,
		},
		"equipment": {
			"weapon": "sword_iron",
			"armor": "",
			"accessory": "",
		},
		"defeated_bosses": [],
		"enemies_slain": 0,
		"settings": {
			"music_vol": 0.80,
			"sfx_vol": 0.90,
			"ui_vol": 0.90,
			"graphics_quality": GameManager.GraphicsPreset.HIGH,
			"camera_sensitivity": 1.0,
			"show_fps": false,
		},
	}

func reset_for_new_game() -> void:
	var kept_settings: Dictionary = state.get("settings", {}).duplicate(true)
	var kept_high: int = int(state.get("high_score", 0))
	reset_in_memory_defaults()
	if not kept_settings.is_empty():
		state["settings"] = kept_settings
	state["high_score"] = kept_high
	save_game()

func get_gold() -> int:
	return int(state.get("gold", 0))

func add_gold_and_score(gold_delta: int, score_delta: int = 0) -> void:
	state["gold"] = maxi(0, int(state.get("gold", 0)) + gold_delta)
	state["high_score"] = maxi(0, int(state.get("high_score", 0)) + score_delta)
	gold_changed.emit(int(state["gold"]))
	var hud := _find_hud()
	if hud:
		hud.update_gold(int(state["gold"]))

func record_enemy_kill(_enemy_id: String) -> void:
	state["enemies_slain"] = int(state.get("enemies_slain", 0)) + 1
	var qtxt := get_active_quest_text()
	quest_updated.emit(qtxt)
	var hud := _find_hud()
	if hud:
		hud.update_quest_text(qtxt)

func get_active_quest_text() -> String:
	var slain := int(state.get("enemies_slain", 0))
	var bosses: Array = state.get("defeated_bosses", [])
	if slain < 5 and not bosses.has("boss_forest_guardian"):
		return "⚔ Nhiệm vụ 1: Thanh tẩy quái vật Rừng Thiêng (%d/5)" % mini(slain, 5)
	elif not bosses.has("boss_forest_guardian"):
		return "☠ Nhiệm vụ 2: Đánh bại Chúa Tể Rừng Thiêng ở Thánh Điện phía Bắc"
	elif not bosses.has("boss_cave_overlord"):
		return "🌀 Nhiệm vụ 3: Qua Cổng Dịch Chuyển vào Hang Động & hạ Minh Vương Hắc Động"
	return "👑 Hoàn thành Sử Thi: Đã giải cứu Rừng Thiêng & Hắc Động! (Điểm cao: %d)" % int(state.get("high_score", 0))

func grant_item(item_id: String, count: int = 1) -> void:
	if not ItemDatabase.has_item_def(item_id) or count <= 0:
		return
	var inv: Dictionary = state.get("inventory", {})
	inv[item_id] = int(inv.get(item_id, 0)) + count
	state["inventory"] = inv
	inventory_changed.emit()

func use_or_equip_item(item_id: String, player: PlayerController) -> String:
	var inv: Dictionary = state.get("inventory", {})
	var qty := int(inv.get(item_id, 0))
	if qty <= 0 or not ItemDatabase.has_item_def(item_id):
		return "Không có vật phẩm này trong túi."

	var idef := ItemDatabase.get_item(item_id)
	var cat := int(idef.get("category", ItemDatabase.ItemCategory.CONSUMABLE))

	if cat == ItemDatabase.ItemCategory.CONSUMABLE:
		if player:
			if float(idef.get("heal_hp", 0.0)) > 0.0:
				player.heal(float(idef["heal_hp"]))
			if float(idef.get("restore_energy", 0.0)) > 0.0:
				player.restore_energy(float(idef["restore_energy"]))
		qty -= 1
		if qty <= 0:
			inv.erase(item_id)
		else:
			inv[item_id] = qty
		state["inventory"] = inv
		inventory_changed.emit()
		capture_from_player_and_save(player)
		return "Đã sử dụng: " + String(idef["name"])

	var slot: String = idef.get("slot", "")
	if slot != "":
		var equip: Dictionary = state.get("equipment", {})
		equip[slot] = item_id
		state["equipment"] = equip
		if player:
			recalculate_player_equipment(player)
			capture_from_player_and_save(player)
		equipment_changed.emit()
		return "Đã trang bị: " + String(idef["name"])
	return ""

func recalculate_player_equipment(player: PlayerController) -> void:
	if not player:
		return
	var b_atk := 0.0
	var b_def := 0.0
	var b_crit := 0.0
	var equip: Dictionary = state.get("equipment", {})
	for slot in ["weapon", "armor", "accessory"]:
		var iid := String(equip.get(slot, ""))
		if iid != "" and ItemDatabase.has_item_def(iid):
			var idef := ItemDatabase.get_item(iid)
			b_atk += float(idef.get("atk", 0.0))
			b_def += float(idef.get("def", 0.0))
			b_crit += float(idef.get("crit", 0.0))
			if slot == "weapon" and String(idef.get("weapon_glb", "")) != "" and player.animator:
				player.animator.equip_weapon_mesh(String(idef["weapon_glb"]))

	player.bonus_attack = b_atk
	player.bonus_defense = b_def
	player.bonus_crit = b_crit

func mark_boss_defeated(boss_id: String) -> void:
	var arr: Array = state.get("defeated_bosses", [])
	if not arr.has(boss_id):
		arr.append(boss_id)
	state["defeated_bosses"] = arr
	add_gold_and_score(0, 1000)
	var hud := _find_hud()
	if hud:
		hud.update_quest_text(get_active_quest_text())

func is_boss_defeated(boss_id: String) -> bool:
	var arr: Array = state.get("defeated_bosses", [])
	return arr.has(boss_id)

func are_all_bosses_defeated() -> bool:
	return is_boss_defeated("boss_forest_guardian") and is_boss_defeated("boss_cave_overlord")

func capture_from_player_and_save(player: PlayerController) -> bool:
	if player and is_instance_valid(player):
		state["level"] = player.level
		state["current_exp"] = player.current_exp
		state["exp_to_next"] = player.exp_to_next
		state["current_hp"] = maxf(1.0, player.current_hp)
		state["max_hp"] = player.max_hp
		state["current_energy"] = player.current_energy
		state["max_energy"] = player.max_energy
		state["base_attack"] = player.base_attack
		state["base_defense"] = player.base_defense
		state["crit_chance"] = player.crit_chance
	state["current_map_id"] = GameManager.current_map_id
	return save_game()

func apply_to_player(player: PlayerController) -> void:
	if not player:
		return
	player.level = maxi(1, int(state.get("level", 1)))
	player.current_exp = maxi(0, int(state.get("current_exp", 0)))
	player.exp_to_next = maxi(50, int(state.get("exp_to_next", 100)))
	player.max_hp = maxf(50.0, float(state.get("max_hp", 220.0)))
	player.current_hp = clampf(float(state.get("current_hp", player.max_hp)), 1.0, player.max_hp)
	player.max_energy = maxf(30.0, float(state.get("max_energy", 100.0)))
	player.current_energy = clampf(float(state.get("current_energy", player.max_energy)), 0.0, player.max_energy)
	player.base_attack = maxf(10.0, float(state.get("base_attack", 28.0)))
	player.base_defense = maxf(0.0, float(state.get("base_defense", 10.0)))
	player.crit_chance = clampf(float(state.get("crit_chance", 0.15)), 0.0, 0.85)
	recalculate_player_equipment(player)

	player.hp_changed.emit(player.current_hp, player.max_hp)
	player.energy_changed.emit(player.current_energy, player.max_energy)
	player.exp_changed.emit(player.current_exp, player.exp_to_next, player.level)

	var hud := _find_hud()
	if hud:
		hud.update_gold(get_gold())
		hud.update_quest_text(get_active_quest_text())

func update_settings(new_settings: Dictionary) -> void:
	var s: Dictionary = state.get("settings", {})
	for k in new_settings.keys():
		s[k] = new_settings[k]
	state["settings"] = s
	_apply_runtime_settings()
	save_game()

func _apply_runtime_settings() -> void:
	var s: Dictionary = state.get("settings", {})
	GameManager.camera_sensitivity = clampf(float(s.get("camera_sensitivity", 1.0)), 0.25, 2.5)
	GameManager.set_show_fps(bool(s.get("show_fps", false)))
	GameManager.apply_graphics_quality(int(s.get("graphics_quality", GameManager.GraphicsPreset.HIGH)))
	if has_node("/root/AudioManager"):
		var am := get_node("/root/AudioManager")
		am.call("set_bus_linear_volume", "Music", float(s.get("music_vol", 0.80)))
		am.call("set_bus_linear_volume", "SFX", float(s.get("sfx_vol", 0.90)))
		am.call("set_bus_linear_volume", "UI", float(s.get("ui_vol", 0.90)))

func _compute_checksum(payload_json: String) -> String:
	return (payload_json + "|" + INTEGRITY_SALT).sha256_text()

func save_game() -> bool:
	var payload_str := JSON.stringify(state)
	var envelope := {
		"payload": payload_str,
		"checksum": _compute_checksum(payload_str),
	}
	var final_json := JSON.stringify(envelope, "\t")

	# Ghi nguyên tử qua tệp tạm + giữ bản sao lưu .bak an toàn
	var tmp := FileAccess.open(TEMP_PATH, FileAccess.WRITE)
	if not tmp:
		return false
	tmp.store_string(final_json)
	tmp.close()

	if FileAccess.file_exists(SAVE_PATH):
		var prev_txt := FileAccess.get_file_as_string(SAVE_PATH)
		if _parse_and_validate_text(prev_txt) != null:
			var bak := FileAccess.open(BACKUP_PATH, FileAccess.WRITE)
			if bak:
				bak.store_string(prev_txt)
				bak.close()

	var main_f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if not main_f:
		return false
	main_f.store_string(final_json)
	main_f.close()
	DirAccess.remove_absolute(TEMP_PATH)
	return true

func has_valid_save() -> bool:
	if FileAccess.file_exists(SAVE_PATH):
		if _parse_and_validate_text(FileAccess.get_file_as_string(SAVE_PATH)) != null:
			return true
	if FileAccess.file_exists(BACKUP_PATH):
		if _parse_and_validate_text(FileAccess.get_file_as_string(BACKUP_PATH)) != null:
			return true
	return false

func load_game() -> bool:
	var loaded_dict = null
	if FileAccess.file_exists(SAVE_PATH):
		loaded_dict = _parse_and_validate_text(FileAccess.get_file_as_string(SAVE_PATH))

	# Cơ chế tự phục hồi từ tệp .bak nếu tệp save chính bị lỗi/hỏng dữ liệu
	if loaded_dict == null and FileAccess.file_exists(BACKUP_PATH):
		push_warning("[SaveManager] Tệp save chính bị lỗi — đang khôi phục từ bản sao lưu .bak!")
		loaded_dict = _parse_and_validate_text(FileAccess.get_file_as_string(BACKUP_PATH))
		if loaded_dict != null:
			state = loaded_dict
			save_game()

	if loaded_dict == null:
		return false

	state = loaded_dict
	GameManager.current_map_id = String(state.get("current_map_id", "forest"))
	_apply_runtime_settings()
	return true

func _parse_and_validate_text(raw_txt: String) -> Variant:
	if raw_txt.strip_edges() == "":
		return null
	var parser := JSON.new()
	if parser.parse(raw_txt) != OK or typeof(parser.data) != TYPE_DICTIONARY:
		return null
	var env := parser.data as Dictionary
	var payload_str := String(env.get("payload", ""))
	var checksum := String(env.get("checksum", ""))
	if payload_str == "" or checksum != _compute_checksum(payload_str):
		return null
	var p2 := JSON.new()
	if p2.parse(payload_str) != OK or typeof(p2.data) != TYPE_DICTIONARY:
		return null
	var d := p2.data as Dictionary
	if int(d.get("level", 0)) < 1 or float(d.get("max_hp", 0.0)) <= 0.0:
		return null
	if typeof(d.get("inventory", null)) != TYPE_DICTIONARY or typeof(d.get("equipment", null)) != TYPE_DICTIONARY:
		return null
	return d

func _find_hud() -> HUDController:
	var cs := get_tree().current_scene
	if cs:
		return cs.get_node_or_null("HUD") as HUDController
	return null
