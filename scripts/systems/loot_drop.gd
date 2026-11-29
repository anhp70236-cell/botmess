class_name LootDrop
extends Area3D
## Vật phẩm rơi thực tế trong không gian 3D khi tiêu diệt Quái & Boss: tự động hút nhẹ về phía người chơi ở gần, cộng Vàng & Vật phẩm vào Túi đồ và hiển thị thông báo HUD.

var item_id: String = "potion_hp"
var quantity: int = 1
var bonus_gold: int = 0
var _time: float = 0.0
var _visual: Node3D
var _collected: bool = false

static func spawn_loot_for_enemy(parent_scene: Node, world_pos: Vector3, gold_amt: int, is_boss: bool) -> LootDrop:
	if not is_instance_valid(parent_scene):
		return null
	var rng := RandomNumberGenerator.new()
	rng.randomize()

	var chosen_item := "potion_hp"
	if is_boss:
		chosen_item = "armor_knight" if rng.randf() < 0.5 else "ring_hunter"
	else:
		var roll := rng.randf()
		if roll < 0.45:
			chosen_item = "potion_hp"
		elif roll < 0.78:
			chosen_item = "potion_energy"
		elif roll < 0.90:
			chosen_item = "ring_hunter"
		else:
			chosen_item = "armor_knight"

	var drop := LootDrop.new()
	drop.item_id = chosen_item
	drop.quantity = 2 if is_boss else 1
	drop.bonus_gold = maxi(5, int(roundf(gold_amt * 0.5)))
	parent_scene.add_child(drop)
	drop.global_position = world_pos
	return drop

func _ready() -> void:
	collision_layer = 32
	collision_mask = 2
	body_entered.connect(_on_body_entered)

	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 1.05
	col.shape = sph
	add_child(col)

	_visual = Node3D.new()
	add_child(_visual)

	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.28
	sm.height = 0.56
	orb.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var idef := ItemDatabase.get_item(item_id)
	var is_gear := int(idef.get("category", 0)) != ItemDatabase.ItemCategory.CONSUMABLE
	mat.albedo_color = Color(1.0, 0.84, 0.24) if is_gear else Color(0.28, 0.96, 0.58)
	orb.material_override = mat
	_visual.add_child(orb)

	var light := OmniLight3D.new()
	light.light_color = mat.albedo_color
	light.light_energy = 1.8
	light.omni_range = 4.2
	_visual.add_child(light)

func _physics_process(delta: float) -> void:
	if _collected:
		return
	_time += delta
	if _visual:
		_visual.position.y = 0.25 + sin(_time * 3.6) * 0.14
		_visual.rotate_y(delta * 2.4)

	var player := get_tree().get_first_node_in_group("player") as PlayerController
	if player and is_instance_valid(player):
		var d := global_position.distance_to(player.global_position)
		if d < 3.6:
			global_position = global_position.move_toward(player.global_position + Vector3(0.0, 0.8, 0.0), 8.5 * delta)

func _on_body_entered(body: Node3D) -> void:
	if _collected:
		return
	if body is PlayerController:
		_collected = true
		var idef := ItemDatabase.get_item(item_id)
		var item_title: String = idef.get("name", item_id)

		if has_node("/root/SaveManager"):
			var sm := get_node("/root/SaveManager")
			sm.call("grant_item", item_id, quantity)
			if bonus_gold > 0:
				sm.call("add_gold_and_score", bonus_gold, 15)

		if has_node("/root/AudioManager"):
			get_node("/root/AudioManager").call("play_sfx", "item_pickup", "SFX")

		var hud := get_tree().current_scene.get_node_or_null("HUD") as HUDController
		if hud:
			hud.show_pickup_toast("Nhặt được: %s x%d (+%d Vàng)" % [item_title, quantity, bonus_gold])
			if has_node("/root/SaveManager"):
				hud.update_gold(int(get_node("/root/SaveManager").call("get_gold")))

		queue_free()
