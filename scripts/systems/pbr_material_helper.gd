class_name PBRMaterialHelper
extends RefCounted
## Trợ giúp tạo vật liệu PBR chuẩn Godot 4 (Albedo + NormalGL + Ambient Occlusion / Roughness / Metallic từ Poly Haven 2K) cho địa hình và kiến trúc.

static func make_pbr_material(prefix: String, uv_scale: Vector3 = Vector3(18, 18, 18), fallback_col: Color = Color(0.3, 0.35, 0.28)) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE
	mat.uv1_scale = uv_scale
	mat.roughness = 0.88

	var albedo_tex := _load_first_existing([
		"res://assets/textures/%s_albedo_2k.png" % prefix,
		"res://assets/textures/%s_albedo_2k.jpg" % prefix,
	])
	if albedo_tex:
		mat.albedo_texture = albedo_tex
	else:
		mat.albedo_color = fallback_col

	var normal_tex := _load_first_existing([
		"res://assets/textures/%s_normal_2k.png" % prefix,
		"res://assets/textures/%s_normal_2k.jpg" % prefix,
	])
	if normal_tex:
		mat.normal_enabled = true
		mat.normal_scale = 1.15
		mat.normal_texture = normal_tex

	var orm_tex := _load_first_existing([
		"res://assets/textures/%s_orm_2k.png" % prefix,
		"res://assets/textures/%s_orm_2k.jpg" % prefix,
	])
	if orm_tex:
		mat.ao_enabled = true
		mat.ao_light_affect = 0.65
		mat.ao_texture = orm_tex
		mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		mat.roughness_texture = orm_tex
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		mat.metallic_texture = orm_tex
		mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE

	return mat

static func _load_first_existing(paths: Array[String]) -> Texture2D:
	for p in paths:
		if ResourceLoader.exists(p):
			return load(p) as Texture2D
	return null
