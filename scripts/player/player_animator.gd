class_name PlayerAnimator
extends Node3D
## Bộ điều khiển chuyển động xương 3D (76 animations của Hiệp Sĩ KayKit) mượt mà, chống trượt chân và gắn vũ khí theo BoneAttachment3D.

signal action_animation_finished(logical_state: String)

const STATE_TO_ANIM := {
	"idle": "Idle",
	"walk": "Walking_A",
	"run": "Running_A",
	"sprint": "Running_B",
	"jump": "Jump_Start",
	"fall": "Jump_Idle",
	"land": "Jump_Land",
	"attack_1": "1H_Melee_Attack_Slice_Horizontal",
	"attack_2": "1H_Melee_Attack_Slice_Diagonal",
	"attack_3": "1H_Melee_Attack_Chop",
	"dodge": "Dodge_Forward",
	"hit": "Hit_A",
	"skill_1": "2H_Melee_Attack_Spin",
	"skill_2": "Spellcast_Shoot",
	"skill_3": "2H_Melee_Attack_Chop",
	"death": "Death_A",
}

const LOOPING_STATES := ["idle", "walk", "run", "sprint", "fall"]

var anim_player: AnimationPlayer
var skeleton: Skeleton3D
var right_hand_attachment: BoneAttachment3D
var current_state: String = ""
var _equipped_weapon_node: Node3D

func _ready() -> void:
	_setup_model_references()

func _setup_model_references() -> void:
	var knight := get_node_or_null("KnightModel")
	if not knight and ResourceLoader.exists("res://assets/characters/Knight.glb"):
		var packed := load("res://assets/characters/Knight.glb") as PackedScene
		if packed:
			knight = packed.instantiate()
			knight.name = "KnightModel"
			add_child(knight)

	if not knight:
		return

	anim_player = knight.find_child("AnimationPlayer", true, false) as AnimationPlayer
	skeleton = knight.find_child("Skeleton3D", true, false) as Skeleton3D

	if anim_player:
		_configure_loop_modes()
		if not anim_player.animation_finished.is_connected(_on_anim_finished):
			anim_player.animation_finished.connect(_on_anim_finished)

	if skeleton:
		_setup_weapon_socket()

	play_state("idle", 0.0)

func _configure_loop_modes() -> void:
	for state_key in STATE_TO_ANIM.keys():
		var anim_name: String = STATE_TO_ANIM[state_key]
		if anim_player.has_animation(anim_name):
			var anim_res := anim_player.get_animation(anim_name)
			if anim_res:
				if state_key in LOOPING_STATES:
					anim_res.loop_mode = Animation.LOOP_LINEAR
				else:
					anim_res.loop_mode = Animation.LOOP_NONE

func _setup_weapon_socket() -> void:
	var bone_idx := skeleton.find_bone("handslot.r")
	if bone_idx < 0:
		bone_idx = skeleton.find_bone("hand.r")
	if bone_idx < 0:
		return
	right_hand_attachment = BoneAttachment3D.new()
	right_hand_attachment.name = "RightWeaponSlot"
	right_hand_attachment.bone_name = skeleton.get_bone_name(bone_idx)
	skeleton.add_child(right_hand_attachment)
	equip_weapon_mesh("res://assets/weapons/Sword_Iron.glb")

func equip_weapon_mesh(glb_path: String) -> void:
	if not right_hand_attachment or not ResourceLoader.exists(glb_path):
		return
	if _equipped_weapon_node:
		_equipped_weapon_node.queue_free()
		_equipped_weapon_node = null
	var packed := load(glb_path) as PackedScene
	if packed:
		_equipped_weapon_node = packed.instantiate() as Node3D
		if _equipped_weapon_node:
			_equipped_weapon_node.scale = Vector3(0.85, 0.85, 0.85)
			right_hand_attachment.add_child(_equipped_weapon_node)

func has_required_animations() -> bool:
	if not anim_player:
		return false
	for state_key in STATE_TO_ANIM.keys():
		if not anim_player.has_animation(STATE_TO_ANIM[state_key]):
			return false
	return true

func play_state(logical_state: String, blend_time: float = 0.15, speed_scale: float = 1.0, force_restart: bool = false) -> void:
	if not anim_player:
		return
	var target_anim: String = STATE_TO_ANIM.get(logical_state, "Idle")
	if not anim_player.has_animation(target_anim):
		return
	if current_state == logical_state and not force_restart and anim_player.is_playing():
		anim_player.speed_scale = speed_scale
		return
	current_state = logical_state
	anim_player.play(target_anim, blend_time, speed_scale)

## Đồng bộ tốc độ bước chân với vận tốc thực tế để triệt tiêu hiện tượng trượt chân (foot-sliding)
func update_locomotion(horizontal_speed: float, is_on_floor_now: bool, vertical_velocity: float, is_sprinting: bool) -> void:
	if not is_on_floor_now:
		if vertical_velocity > 1.2:
			play_state("jump", 0.10, 1.15)
		else:
			play_state("fall", 0.16, 1.0)
		return

	if horizontal_speed < 0.22:
		play_state("idle", 0.18, 1.0)
	elif horizontal_speed < 3.1:
		var walk_ratio := clampf(horizontal_speed / 2.4, 0.78, 1.28)
		play_state("walk", 0.16, walk_ratio)
	elif not is_sprinting or horizontal_speed < 6.1:
		var run_ratio := clampf(horizontal_speed / 5.4, 0.85, 1.25)
		play_state("run", 0.15, run_ratio)
	else:
		var sprint_ratio := clampf(horizontal_speed / 7.8, 0.92, 1.32)
		play_state("sprint", 0.14, sprint_ratio)

func _on_anim_finished(anim_name: StringName) -> void:
	for k in STATE_TO_ANIM.keys():
		if STATE_TO_ANIM[k] == String(anim_name):
			action_animation_finished.emit(k)
			break
