class_name MapPortal
extends Area3D
## Cổng dịch chuyển thực tế giữa Rừng Thiêng Huyền Ảo (Map 1) và Hang Động Hắc Ám (Map 2), có hiệu ứng xoáy cổ ngữ và tự động lưu trạng thái.

signal portal_entered(target_map_id: String, target_spawn_tag: String)

@export var target_map_id: String = "cave"
@export var target_spawn_tag: String = "from_forest"
@export var portal_title: String = "CỔNG VÀO HANG ĐỘNG HẮC ÁM"
@export var portal_inner_color: Color = Color(0.24, 0.88, 1.0, 0.95)
@export var portal_outer_color: Color = Color(0.62, 0.22, 1.0, 0.95)

var _cooldown_after_spawn: float = 1.6

func _ready() -> void:
	add_to_group("map_portals")
	collision_layer = 32 # Interactable
	collision_mask = 2   # Player
	body_entered.connect(_on_body_entered)
	_build_portal_visuals()

func _physics_process(delta: float) -> void:
	if _cooldown_after_spawn > 0.0:
		_cooldown_after_spawn = maxf(0.0, _cooldown_after_spawn - delta)

func _build_portal_visuals() -> void:
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 1.65
	cyl.height = 3.2
	col.shape = cyl
	col.position = Vector3(0.0, 1.6, 0.0)
	add_child(col)

	if ResourceLoader.exists("res://assets/environments/cave/Arch.glb"):
		var arch_packed := load("res://assets/environments/cave/Arch.glb") as PackedScene
		if arch_packed:
			var arch := arch_packed.instantiate() as Node3D
			arch.scale = Vector3(1.55, 1.55, 1.55)
			add_child(arch)

	var disc := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2.7, 3.3)
	disc.mesh = quad
	disc.position = Vector3(0.0, 1.75, 0.0)
	var sh := load("res://shaders/portal_swirl.gdshader") as Shader
	var smat := ShaderMaterial.new()
	smat.shader = sh
	smat.set_shader_parameter("portal_color_inner", portal_inner_color)
	smat.set_shader_parameter("portal_color_outer", portal_outer_color)
	disc.material_override = smat
	add_child(disc)

	var light := OmniLight3D.new()
	light.light_color = portal_inner_color
	light.light_energy = 3.4
	light.omni_range = 9.5
	light.position = Vector3(0.0, 2.0, 0.0)
	add_child(light)

	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.text = "🌀 " + portal_title
	label.font_size = 30
	label.outline_size = 8
	label.modulate = Color(0.85, 0.96, 1.0)
	label.position = Vector3(0.0, 3.85, 0.0)
	add_child(label)

func _on_body_entered(body: Node3D) -> void:
	if _cooldown_after_spawn > 0.0:
		return
	if body is PlayerController and not GameManager.is_transitioning:
		_cooldown_after_spawn = 2.5
		portal_entered.emit(target_map_id, target_spawn_tag)
