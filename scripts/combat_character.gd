extends Node3D
class_name CombatCharacter

# ==================== PRO MIXAMO CHARACTER + SLEEK WEAPON PROPORTIONS + SHARED BOT CACHE ====================
# - Realistic sleek proportions on Remy's 1.80m Mixamo rig (AK-47 0.70m, Shotgun 0.76m, Sniper 0.94m, Pistol 0.25m)
# - Broad matching for Skydive/Fall, Parachute/Hang/Float, Sit/Drive, and Crouch Mixamo animations!
# - Caches retargeted AnimationLibrary once in memory for instant 20-bot humanoid spawning.

static var _cache_ready: bool = false
static var _cached_skin_path: String = ""
static var _cached_skin_scene: PackedScene = null
static var _cached_anim_lib: AnimationLibrary = null
static var _cached_anim_map: Dictionary = {}
static var _cached_avail_anims: Array[String] = []

var anim_player: AnimationPlayer
var skeleton: Skeleton3D
var weapon_holder: Node3D

var anim_map: Dictionary = {}
var available_animations: Array[String] = []
var current_anim: String = ""

var slot_weapons: Array[Dictionary] = []
var current_slot_idx: int = 0
var is_reloading_pose: bool = false
var _weapon_stowed: bool = false

var loaded_character_name: String = "المجسم الافتراضي"
var loaded_weapons_count: int = 0

var _idx_rh: int = -1
var _idx_rm: int = -1
var _idx_lh: int = -1
var _idx_lm: int = -1
var _idx_head: int = -1
var _idx_spine: int = -1
var _has_fallback_body: bool = false

var _is_bot_mode: bool = false
var _helmet_node: Node3D = null
var _vest_node: Node3D = null
var _lod_tick: int = 0

func _strip_embedded_cameras(root: Node) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Camera3D:
			cur.queue_free()
			continue
		for ch in cur.get_children():
			stack.append(ch)

func setup_character() -> void:
	_is_bot_mode = false
	_ensure_shared_cache()
	_instantiate_rig_from_cache()

	weapon_holder = Node3D.new()
	weapon_holder.name = "WorldWeaponHolder"
	add_child(weapon_holder)
	_load_all_weapons()

	equip_slot(0)
	play_state("idle")

func setup_as_bot(helmet_col: Color, vest_col: Color) -> void:
	_is_bot_mode = true
	_ensure_shared_cache()
	_instantiate_rig_from_cache()

	weapon_holder = Node3D.new()
	weapon_holder.name = "BotWeaponHolder"
	add_child(weapon_holder)
	var ak_info: Dictionary = _build_detailed_ak47()
	slot_weapons.append(ak_info)
	weapon_holder.add_child(ak_info["node"] as Node3D)
	equip_slot(0)

	var m_helm := StandardMaterial3D.new()
	m_helm.albedo_color = helmet_col; m_helm.roughness = 0.48; m_helm.metallic = 0.25
	_helmet_node = Node3D.new()
	var h_dome := MeshInstance3D.new()
	var hsm := SphereMesh.new(); hsm.radius = 0.145; hsm.height = 0.19; hsm.radial_segments = 12; hsm.rings = 6
	h_dome.mesh = hsm; h_dome.material_override = m_helm; h_dome.position = Vector3(0.0, 0.08, 0.0)
	_helmet_node.add_child(h_dome)
	var h_brim := MeshInstance3D.new()
	var hbm := CylinderMesh.new(); hbm.top_radius = 0.155; hbm.bottom_radius = 0.160; hbm.height = 0.035; hbm.radial_segments = 12
	h_brim.mesh = hbm; h_brim.material_override = m_helm; h_brim.position = Vector3(0.0, 0.04, 0.0)
	_helmet_node.add_child(h_brim)
	add_child(_helmet_node)

	var m_vest := StandardMaterial3D.new()
	m_vest.albedo_color = vest_col; m_vest.roughness = 0.72
	_vest_node = Node3D.new()
	var v_plate := MeshInstance3D.new()
	var vbm := BoxMesh.new(); vbm.size = Vector3(0.35, 0.40, 0.24)
	v_plate.mesh = vbm; v_plate.material_override = m_vest; v_plate.position = Vector3(0.0, 0.04, 0.0)
	_vest_node.add_child(v_plate)
	add_child(_vest_node)

	play_state("idle")

func set_weapon_stowed(stowed: bool) -> void:
	_weapon_stowed = stowed
	if weapon_holder != null:
		weapon_holder.visible = not stowed

func _ensure_shared_cache() -> void:
	if _cache_ready:
		return
	_cache_ready = true

	var raw_models: Array[String] = AssetScanner.find_files("res://assets_drop", ["fbx", "glb", "gltf"], ["weapons", "plane", "vehicles", "world", "bots", "ground", "terrain", "textures", "sfx", "creatures"], true)
	var model_files: Array[String] = []
	for rm in raw_models:
		var lrm: String = rm.get_file().to_lower()
		if lrm.contains("plane") or lrm.contains("chute") or lrm.contains("para") or lrm.contains("truck") or lrm.contains("car") or lrm.contains("jeep") or lrm.contains("suv") or lrm.contains("terrain") or lrm.contains("ground") or lrm.contains("wolf") or lrm.contains("death_forest") or lrm.contains("hyena") or lrm.contains("monster") or lrm.contains("stalker"):
			continue
		model_files.append(rm)
	var skin_path: String = ""
	var anim_paths: Array[String] = []

	for mf in model_files:
		var low: String = mf.get_file().to_lower()
		if low.contains("remy") and _scene_has_mesh(mf):
			skin_path = mf
			break
	if skin_path == "":
		for mf in model_files:
			if _scene_has_mesh(mf):
				skin_path = mf
				break

	for mf in model_files:
		if mf != skin_path:
			anim_paths.append(mf)

	_cached_skin_path = skin_path
	if skin_path != "":
		var sc: Resource = load(skin_path)
		if sc is PackedScene:
			_cached_skin_scene = sc as PackedScene
			var temp_hero: Node3D = _cached_skin_scene.instantiate() as Node3D
			var target_skel: Skeleton3D = _find_skeleton(temp_hero)
			if target_skel != null:
				var ap: AnimationPlayer = _find_anim_player(temp_hero)
				var skel_rel: String = ""
				if ap != null:
					var anim_root: Node = ap.get_node(ap.root_node)
					skel_rel = str(anim_root.get_path_to(target_skel))
				else:
					skel_rel = str(temp_hero.get_path_to(target_skel))
				_cached_anim_lib = AnimationLibrary.new()
				_cached_anim_map = {}
				_cached_avail_anims = []
				_build_retargeted_library(_cached_anim_lib, target_skel, skel_rel, anim_paths)
			temp_hero.queue_free()

func _instantiate_rig_from_cache() -> void:
	if _cached_skin_scene != null:
		var hero_inst: Node3D = _cached_skin_scene.instantiate() as Node3D
		add_child(hero_inst)
		_normalize_hero_scale_exact(hero_inst)
		loaded_character_name = _cached_skin_path.get_file()
		_cache_hand_bones(hero_inst)

		anim_player = _find_anim_player(hero_inst)
		if anim_player == null:
			anim_player = AnimationPlayer.new()
			hero_inst.add_child(anim_player)

		if _cached_anim_lib != null:
			if anim_player.has_animation_library(""):
				anim_player.remove_animation_library("")
			anim_player.add_animation_library("", _cached_anim_lib)
			anim_map = _cached_anim_map.duplicate()
			available_animations = _cached_avail_anims.duplicate()
		return

	_has_fallback_body = true
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.28, 0.34, 0.24) if _is_bot_mode else Color(0.26, 0.30, 0.34)
	m.roughness = 0.65
	var body := MeshInstance3D.new()
	var cm := CapsuleMesh.new(); cm.radius = 0.28; cm.height = 1.75
	body.mesh = cm; body.material_override = m; body.position = Vector3(0.0, 0.88, 0.0)
	add_child(body)

func _cache_hand_bones(hero: Node3D) -> void:
	skeleton = _find_skeleton(hero)
	if skeleton == null:
		return
	for bi in range(skeleton.get_bone_count()):
		var low: String = skeleton.get_bone_name(bi).to_lower()
		if _idx_rh == -1 and (low.ends_with("righthand") or low.ends_with("hand_r") or low.ends_with("hand.r")):
			_idx_rh = bi
		elif _idx_rm == -1 and low.ends_with("righthandmiddle1"):
			_idx_rm = bi
		elif _idx_lh == -1 and (low.ends_with("lefthand") or low.ends_with("hand_l") or low.ends_with("hand.l")):
			_idx_lh = bi
		elif _idx_lm == -1 and low.ends_with("lefthandmiddle1"):
			_idx_lm = bi
		elif _idx_head == -1 and (low.ends_with(":head") or low.ends_with("_head") or low == "head"):
			_idx_head = bi
		elif _idx_spine == -1 and (low.ends_with("spine2") or low.ends_with("spine1")):
			_idx_spine = bi

func _load_all_weapons() -> void:
	var w_files: Array[String] = AssetScanner.find_files("res://assets_drop/weapons", ["fbx", "glb", "gltf"], [], true)
	loaded_weapons_count = w_files.size()

	var assault_f: String = ""
	var shotgun_f: String = ""
	var sniper_f: String = ""
	var pistol_f: String = ""

	for wf in w_files:
		var low: String = wf.get_file().to_lower()
		if sniper_f == "" and (low.contains("sniper") or low.contains("barrett") or low.contains("awp") or low.contains("m700")):
			sniper_f = wf
		elif shotgun_f == "" and (low.contains("shotgun") or low.contains("pump") or low.contains("m870")):
			shotgun_f = wf
		elif assault_f == "" and (low.contains("assault") or low.contains("ak") or low.contains("m4") or low.contains("smg") or low.contains("submachine") or (low.contains("rifle") and not low.contains("sniper"))):
			assault_f = wf
		elif pistol_f == "" and (low.contains("revolver") or low.contains("pistol") or low.contains("glock") or low.contains("deagle") or low.contains("handgun")):
			pistol_f = wf

	var info_ak: Dictionary = _build_normalized_weapon(assault_f, "assault") if assault_f != "" else _build_detailed_ak47()
	slot_weapons.append(info_ak)
	weapon_holder.add_child(info_ak["node"] as Node3D)

	var info_sg: Dictionary = _build_normalized_weapon(shotgun_f, "shotgun") if shotgun_f != "" else _build_fallback_weapon("shotgun", "شوتقن M870", 0.76, Color(0.24, 0.18, 0.13))
	slot_weapons.append(info_sg)
	weapon_holder.add_child(info_sg["node"] as Node3D)

	var info_sn: Dictionary = _build_normalized_weapon(sniper_f, "sniper") if sniper_f != "" else _build_fallback_weapon("sniper", "قناصة باريت .50", 0.94, Color(0.14, 0.17, 0.15))
	slot_weapons.append(info_sn)
	weapon_holder.add_child(info_sn["node"] as Node3D)

	var info_pi: Dictionary = _build_normalized_weapon(pistol_f, "pistol") if pistol_f != "" else _build_fallback_weapon("pistol", "ريفولفر .44", 0.25, Color(0.25, 0.26, 0.28))
	slot_weapons.append(info_pi)
	weapon_holder.add_child(info_pi["node"] as Node3D)

# Tuned sleek realistic proportions for Remy's 1.80m Mixamo skeleton!
func _category_target_length(cat: String) -> float:
	match cat:
		"pistol":  return 0.25
		"smg":     return 0.50
		"assault": return 0.70
		"shotgun": return 0.76
		"sniper":  return 0.94
		_:         return 0.70

func _category_arabic_name(cat: String, filename: String) -> String:
	var low: String = filename.to_lower()
	if low.contains("revolver"): return "ريفولفر .44"
	match cat:
		"pistol":  return "مسدس تكتيكي"
		"smg":     return "رشاش خفيف SMG"
		"shotgun": return "شوتقن M870"
		"sniper":  return "قناصة باريت .50"
		_:         return "كلاش AK-47"

func _build_normalized_weapon(path: String, cat: String) -> Dictionary:
	var wrap := Node3D.new()
	wrap.visible = false
	var target_len: float = _category_target_length(cat)
	var muzzle_fwd: float = target_len * 0.72
	var muzzle_y: float = 0.035

	var sc: Resource = load(path)
	if sc is PackedScene:
		var inst: Node3D = (sc as PackedScene).instantiate() as Node3D
		var pivot := Node3D.new()
		wrap.add_child(pivot)
		pivot.add_child(inst)

		var aabb: AABB = _get_transformed_aabb(inst, Transform3D.IDENTITY)
		var sx: float = aabb.size.x
		var sy: float = aabb.size.y
		var sz: float = aabb.size.z
		var max_dim: float = maxf(sx, maxf(sy, sz))

		if max_dim > 0.005:
			var scale_f: float = target_len / max_dim
			inst.scale = Vector3.ONE * scale_f

			if sx >= sz * 1.15:
				if absf(aabb.end.x) >= absf(aabb.position.x):
					pivot.rotation.y = PI * 0.5
					muzzle_fwd = aabb.end.x * scale_f
				else:
					pivot.rotation.y = -PI * 0.5
					muzzle_fwd = absf(aabb.position.x) * scale_f
			else:
				if absf(aabb.end.z) > absf(aabb.position.z) * 1.15:
					pivot.rotation.y = PI
					muzzle_fwd = aabb.end.z * scale_f
				else:
					muzzle_fwd = absf(aabb.position.z) * scale_f

			var grip_y_offset: float = 0.018 if cat == "pistol" else 0.012
			pivot.position = Vector3(0.0, grip_y_offset, 0.0)
			muzzle_y = clampf((aabb.position.y + aabb.size.y * 0.65) * scale_f, 0.02, 0.10)

	var muz := Marker3D.new()
	muz.position = Vector3(0.0, muzzle_y, -maxf(0.20, muzzle_fwd))
	wrap.add_child(muz)

	return {
		"id": cat, "category": cat,
		"name": _category_arabic_name(cat, path.get_file()),
		"file": path.get_file(), "node": wrap, "muzzle": muz
	}

# Sleek proportional Kalashnikov AK-47 (scaled cleanly to ~0.70m total length!)
func _build_detailed_ak47() -> Dictionary:
	var wrap := Node3D.new()
	wrap.visible = false
	var body_root := Node3D.new()
	body_root.scale = Vector3.ONE * 0.76
	wrap.add_child(body_root)

	var mat_steel := StandardMaterial3D.new()
	mat_steel.albedo_color = Color(0.16, 0.17, 0.19); mat_steel.metallic = 0.78; mat_steel.roughness = 0.34
	var mat_dark := StandardMaterial3D.new()
	mat_dark.albedo_color = Color(0.09, 0.09, 0.10); mat_dark.metallic = 0.55; mat_dark.roughness = 0.45
	var mat_wood := StandardMaterial3D.new()
	mat_wood.albedo_color = Color(0.48, 0.24, 0.10); mat_wood.roughness = 0.62

	_add_box(body_root, Vector3(0.044, 0.072, 0.28), Vector3(0.0, 0.055, -0.09), Vector3.ZERO, mat_steel)
	_add_box(body_root, Vector3(0.038, 0.024, 0.24), Vector3(0.0, 0.098, -0.07), Vector3.ZERO, mat_dark)
	_add_box(body_root, Vector3(0.040, 0.075, 0.24), Vector3(0.0, 0.028, 0.15), Vector3(-9.0, 0.0, 0.0), mat_wood)
	_add_box(body_root, Vector3(0.042, 0.105, 0.02), Vector3(0.0, 0.008, 0.27), Vector3.ZERO, mat_dark)
	_add_box(body_root, Vector3(0.034, 0.115, 0.044), Vector3(0.0, -0.015, 0.012), Vector3(20.0, 0.0, 0.0), mat_wood)
	_add_box(body_root, Vector3(0.048, 0.056, 0.20), Vector3(0.0, 0.052, -0.32), Vector3.ZERO, mat_wood)
	_add_box(body_root, Vector3(0.036, 0.034, 0.18), Vector3(0.0, 0.088, -0.31), Vector3.ZERO, mat_wood)
	_add_box(body_root, Vector3(0.032, 0.11, 0.068), Vector3(0.0, -0.030, -0.175), Vector3(-16.0, 0.0, 0.0), mat_dark)
	_add_box(body_root, Vector3(0.030, 0.10, 0.064), Vector3(0.0, -0.115, -0.215), Vector3(-32.0, 0.0, 0.0), mat_dark)
	var barrel := MeshInstance3D.new()
	var bm := CylinderMesh.new(); bm.top_radius = 0.012; bm.bottom_radius = 0.013; bm.height = 0.36
	barrel.mesh = bm; barrel.material_override = mat_steel
	barrel.position = Vector3(0.0, 0.060, -0.45); barrel.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	body_root.add_child(barrel)
	_add_box(body_root, Vector3(0.018, 0.048, 0.026), Vector3(0.0, 0.095, -0.57), Vector3.ZERO, mat_dark)
	_add_box(body_root, Vector3(0.028, 0.028, 0.045), Vector3(0.0, 0.060, -0.64), Vector3.ZERO, mat_dark)

	var muz := Marker3D.new()
	muz.position = Vector3(0.0, 0.045, -0.51)
	wrap.add_child(muz)
	return {"id": "assault", "category": "assault", "name": "كلاش AK-47", "file": "AK-47 مدمج", "node": wrap, "muzzle": muz}

func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, rot_deg: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	mi.mesh = bm; mi.material_override = mat
	mi.position = pos; mi.rotation_degrees = rot_deg
	parent.add_child(mi)

func _build_fallback_weapon(cat: String, wname: String, target_len: float, col: Color) -> Dictionary:
	var wrap := Node3D.new()
	wrap.visible = false
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col; mat.metallic = 0.65; mat.roughness = 0.35
	_add_box(wrap, Vector3(0.046, 0.082, target_len), Vector3(0.0, 0.025, -target_len * 0.32), Vector3.ZERO, mat)
	var muz := Marker3D.new()
	muz.position = Vector3(0.0, 0.035, -target_len * 0.80)
	wrap.add_child(muz)
	return {"id": cat, "category": cat, "name": wname, "file": "افتراضي", "node": wrap, "muzzle": muz}

func equip_slot(idx: int) -> void:
	if slot_weapons.is_empty():
		return
	current_slot_idx = clampi(idx, 0, slot_weapons.size() - 1)
	for i in range(slot_weapons.size()):
		var wn: Node3D = slot_weapons[i]["node"] as Node3D
		wn.visible = (i == current_slot_idx)

func cycle_next_weapon() -> String:
	if slot_weapons.is_empty():
		return ""
	equip_slot((current_slot_idx + 1) % slot_weapons.size())
	return str(slot_weapons[current_slot_idx]["name"])

func get_current_weapon_info() -> Dictionary:
	if slot_weapons.is_empty():
		return {"id": "assault", "category": "assault", "name": "كلاش AK-47", "file": ""}
	return slot_weapons[current_slot_idx]

func get_muzzle_global_pos() -> Vector3:
	if current_slot_idx < slot_weapons.size():
		var muz: Marker3D = slot_weapons[current_slot_idx]["muzzle"] as Marker3D
		if muz != null and muz.is_inside_tree():
			return muz.global_position
	return global_position + Vector3(0.0, 1.35, 0.0)

func _process(_delta: float) -> void:
	if _is_bot_mode:
		_lod_tick += 1
		if (_lod_tick % 2) != 0:
			return
	_update_weapon_world_pose()
	if _is_bot_mode:
		_update_bot_gear_poses()

func _update_bot_gear_poses() -> void:
	if skeleton == null or not skeleton.is_inside_tree():
		if _helmet_node != null: _helmet_node.position = Vector3(0.0, 1.62, 0.0)
		if _vest_node != null: _vest_node.position = Vector3(0.0, 1.15, 0.0)
		return
	var skel_gt: Transform3D = skeleton.global_transform
	if _helmet_node != null and _idx_head != -1:
		var h_xf: Transform3D = skel_gt * skeleton.get_bone_global_pose(_idx_head)
		_helmet_node.global_transform = Transform3D(h_xf.basis.orthonormalized(), h_xf.origin)
	if _vest_node != null and _idx_spine != -1:
		var s_xf: Transform3D = skel_gt * skeleton.get_bone_global_pose(_idx_spine)
		_vest_node.global_transform = Transform3D(s_xf.basis.orthonormalized(), s_xf.origin)

func _update_weapon_world_pose() -> void:
	if weapon_holder == null or not weapon_holder.is_inside_tree() or _weapon_stowed:
		return
	if _has_fallback_body or skeleton == null or _idx_rh == -1:
		weapon_holder.position = Vector3(0.24, 1.24, -0.28)
		weapon_holder.rotation = Vector3.ZERO
		return

	var skel_gt: Transform3D = skeleton.global_transform
	var rh_xf: Transform3D = skel_gt * skeleton.get_bone_global_pose(_idx_rh)
	var r_palm: Vector3 = rh_xf.origin
	if _idx_rm != -1:
		var rm_pos: Vector3 = (skel_gt * skeleton.get_bone_global_pose(_idx_rm)).origin
		r_palm = r_palm.lerp(rm_pos, 0.52)

	var use_two_hand: bool = false
	var barrel_dir: Vector3 = Vector3.FORWARD
	var up_hint: Vector3 = Vector3.UP

	if not is_reloading_pose and _idx_lh != -1:
		var lh_xf: Transform3D = skel_gt * skeleton.get_bone_global_pose(_idx_lh)
		var l_palm: Vector3 = lh_xf.origin
		if _idx_lm != -1:
			var lm_pos: Vector3 = (skel_gt * skeleton.get_bone_global_pose(_idx_lm)).origin
			l_palm = l_palm.lerp(lm_pos, 0.52)
		var dist: float = r_palm.distance_to(l_palm)
		if dist >= 0.16 and dist <= 0.72:
			barrel_dir = (l_palm - r_palm).normalized()
			up_hint = Vector3.UP
			use_two_hand = true

	if not use_two_hand:
		var rh_rot: Basis = rh_xf.basis.orthonormalized()
		barrel_dir = (rh_rot * Vector3(0.1179, 0.9755, 0.1856)).normalized()
		up_hint = (rh_rot * Vector3(0.9771, -0.1473, 0.1537)).normalized()

	var z_axis: Vector3 = -barrel_dir.normalized()
	if absf(z_axis.dot(up_hint)) > 0.96:
		up_hint = Vector3.FORWARD
	var x_axis: Vector3 = up_hint.cross(z_axis).normalized()
	var y_axis: Vector3 = z_axis.cross(x_axis).normalized()

	weapon_holder.global_transform = Transform3D(Basis(x_axis, y_axis, z_axis), r_palm)

func play_state(state_key: String, force: bool = false) -> void:
	is_reloading_pose = (state_key == "reload")
	if anim_player == null:
		return
	var target_anim: String = str(anim_map.get(state_key, ""))
	var eff_speed: float = speed_mult
	if target_anim == "" and state_key == "run":
		target_anim = str(anim_map.get("walk", ""))
	if target_anim == "" and state_key == "walk":
		target_anim = str(anim_map.get("run", ""))
		eff_speed = speed_mult * 0.64
	if target_anim == "" and state_key == "parachute":
		target_anim = str(anim_map.get("fall", ""))
	if target_anim == "" and state_key == "fall":
		target_anim = str(anim_map.get("parachute", ""))
	if target_anim == "" and state_key == "crouch":
		target_anim = str(anim_map.get("sit", ""))
	if target_anim == "" and state_key == "sit":
		target_anim = str(anim_map.get("crouch", ""))
	if target_anim == "":
		target_anim = str(anim_map.get("idle", ""))
	if target_anim == "":
		return

	var is_loop_state: bool = (state_key in ["idle", "walk", "run", "fall", "parachute", "sit", "crouch"])
	if is_loop_state and anim_player.has_animation(target_anim):
		var anim_res: Animation = anim_player.get_animation(target_anim)
		if anim_res != null and anim_res.loop_mode != Animation.LOOP_LINEAR:
			anim_res.loop_mode = Animation.LOOP_LINEAR

	anim_player.speed_scale = 1.22 if state_key == "run" else 1.0

	if current_anim == target_anim and not force and anim_player.is_playing():
		return
	current_anim = target_anim
	anim_player.play(target_anim, 0.14)

func cycle_next_animation() -> String:
	if anim_player == null or available_animations.is_empty():
		return ""
	var idx: int = available_animations.find(current_anim)
	var next_name: String = available_animations[(idx + 1) % available_animations.size()]
	is_reloading_pose = next_name.to_lower().contains("reload")
	current_anim = next_name
	anim_player.speed_scale = 1.0
	anim_player.play(next_name, 0.2)
	return next_name

func _build_retargeted_library(lib: AnimationLibrary, target_skel: Skeleton3D, skel_rel_path: String, anim_paths: Array[String]) -> void:
	for apath in anim_paths:
		var low_f: String = apath.get_file().to_lower()
		if low_f.contains("mutant"):
			continue
		var sc: Resource = load(apath)
		if not (sc is PackedScene):
			continue
		var temp: Node3D = (sc as PackedScene).instantiate() as Node3D
		var src_ap: AnimationPlayer = _find_anim_player(temp)
		if src_ap != null:
			var src_list: PackedStringArray = src_ap.get_animation_list()
			var picked: Animation = null
			for aname in src_list:
				var la: String = str(aname).to_lower()
				if la != "reset" and not la.contains("t-pose") and not la.contains("tpose"):
					picked = src_ap.get_animation(aname)
					break
			if picked == null and src_list.size() > 0:
				picked = src_ap.get_animation(src_list[0])
			if picked != null:
				var key: String = apath.get_file().get_basename().replace(" ", "_")
				var low: String = key.to_lower()
				var copy: Animation = _retarget_animation(picked, target_skel, skel_rel_path, low)
				if lib.has_animation(key):
					lib.remove_animation(key)
				lib.add_animation(key, copy)
				if not _cached_avail_anims.has(key):
					_cached_avail_anims.append(key)
				_register_anim_slot_into(_cached_anim_map, key, low)
		temp.queue_free()

func _register_anim_slot_into(map: Dictionary, key: String, low: String) -> void:
	if low.contains("fall") or low.contains("skydive") or low.contains("sky") or low.contains("fly") or low.contains("glide") or low.contains("freefall") or low.contains("drop"):
		map["fall"] = key
	elif low.contains("hang") or low.contains("float") or low.contains("para") or low.contains("chute") or low.contains("suspend") or low.contains("swing") or low.contains("tread"):
		map["parachute"] = key
	elif low.contains("sit") or low.contains("driv") or low.contains("seat"):
		map["sit"] = key
	elif low.contains("crouch") or low.contains("sneak") or low.contains("kneel"):
		map["crouch"] = key
	elif low.contains("idle"):
		if low.contains("rifle") or low.contains("aim") or not map.has("idle"):
			map["idle"] = key
	elif (low.contains("walk") or low.contains("strafe")) and not low.contains("stop") and not low.contains("start"):
		if low.contains("rifle") or not map.has("walk"):
			map["walk"] = key
	elif low.contains("run") or low.contains("sprint") or low.contains("jog"):
		if low.contains("rifle") or not map.has("run"):
			map["run"] = key
	elif low.contains("fir") or low.contains("shoot"):
		map["fire"] = key
	elif low.contains("reload"):
		map["reload"] = key
	elif low.contains("dying") or low.contains("death"):
		map["die"] = key

func _retarget_animation(src: Animation, target_skel: Skeleton3D, skel_rel_path: String, low_name: String) -> Animation:
	var dst: Animation = src.duplicate(true) as Animation
	var is_move: bool = (low_name.contains("walk") or low_name.contains("run") or low_name.contains("sprint") or low_name.contains("jog") or low_name.contains("strafe"))
	var is_loop: bool = (is_move or low_name.contains("idle") or low_name.contains("fall") or low_name.contains("fly") or low_name.contains("hang") or low_name.contains("float") or low_name.contains("sit") or low_name.contains("crouch"))
	dst.loop_mode = Animation.LOOP_LINEAR if is_loop else Animation.LOOP_NONE

	var leg_tracks: Array[int] = []
	for t in range(dst.get_track_count() - 1, -1, -1):
		var old_p: NodePath = dst.track_get_path(t)
		var sub: String = String(old_p.get_concatenated_subnames())
		if sub == "":
			dst.remove_track(t)
			continue
		var matched: String = _match_bone_name(target_skel, sub)
		if matched == "":
			dst.remove_track(t)
			continue
		dst.track_set_path(t, NodePath(skel_rel_path + ":" + matched))
		var low_b: String = matched.to_lower()
		if dst.track_get_type(t) == Animation.TYPE_POSITION_3D and low_b.contains("hips"):
			var k_cnt: int = dst.track_get_key_count(t)
			if k_cnt > 0:
				var p0: Vector3 = dst.track_get_key_value(t, 0) as Vector3
				for ki in range(k_cnt):
					var pv: Vector3 = dst.track_get_key_value(t, ki) as Vector3
					dst.track_set_key_value(t, ki, Vector3(p0.x, pv.y, p0.z))

	if is_move and dst.length > 0.4:
		for ti in range(dst.get_track_count()):
			if dst.track_get_type(ti) == Animation.TYPE_ROTATION_3D:
				var bsub: String = String(dst.track_get_path(ti).get_concatenated_subnames()).to_lower()
				if bsub.contains("upleg") or bsub.contains("leftleg") or bsub.contains("rightleg"):
					leg_tracks.append(ti)
		if not leg_tracks.is_empty():
			_trim_locomotion_dead_zones(dst, leg_tracks)

	return dst

func _trim_locomotion_dead_zones(anim: Animation, leg_tracks: Array[int]) -> void:
	var total_len: float = anim.length
	var step: float = 0.04
	var samples: int = int(floor(total_len / step))
	if samples < 8:
		return

	var active_flags: Array[bool] = []
	for s in range(samples):
		var t0: float = float(s) * step
		var t1: float = minf(total_len, t0 + step)
		var max_ang: float = 0.0
		for ti in leg_tracks:
			var q0: Quaternion = anim.rotation_track_interpolate(ti, t0)
			var q1: Quaternion = anim.rotation_track_interpolate(ti, t1)
			var ang: float = q0.angle_to(q1)
			if ang > max_ang:
				max_ang = ang
		active_flags.append(max_ang > 0.015)

	var best_start: int = 0
	var best_end: int = samples - 1
	var best_len: int = 0
	var cur_start: int = -1
	var idle_gap: int = 0
	for s in range(samples):
		if active_flags[s]:
			if cur_start == -1: cur_start = s
			idle_gap = 0
			var span: int = s - cur_start + 1
			if span > best_len:
				best_len = span; best_start = cur_start; best_end = s
		else:
			if cur_start != -1:
				idle_gap += 1
				if idle_gap > 4:
					cur_start = -1; idle_gap = 0

	var t_start: float = float(best_start) * step
	var t_end: float = minf(total_len, float(best_end + 1) * step)
	var new_len: float = t_end - t_start
	if new_len >= 0.35 and (total_len - new_len) > 0.16:
		for ti in range(anim.get_track_count()):
			for ki in range(anim.track_get_key_count(ti) - 1, -1, -1):
				var kt: float = anim.track_get_key_time(ti, ki)
				if kt < t_start - 0.01 or kt > t_end + 0.01:
					anim.track_remove_key(ti, ki)
			for ki in range(anim.track_get_key_count(ti)):
				var kt: float = anim.track_get_key_time(ti, ki)
				anim.track_set_key_time(ti, ki, maxf(0.0, kt - t_start))
		anim.length = new_len

func _match_bone_name(skel: Skeleton3D, raw_bone: String) -> String:
	if skel.find_bone(raw_bone) != -1:
		return raw_bone
	var core: String = raw_bone
	if core.contains(":"): core = core.split(":")[-1]
	if core.contains("_"):
		var parts: PackedStringArray = core.split("_")
		if parts[0].to_lower().begins_with("mixamorig"):
			core = "_".join(parts.slice(1))
	var low_core: String = core.to_lower()
	for bi in range(skel.get_bone_count()):
		var bn: String = skel.get_bone_name(bi)
		if bn.to_lower().ends_with(low_core):
			return bn
	return ""

func _normalize_hero_scale_exact(hero: Node3D) -> void:
	var aabb: AABB = _get_transformed_aabb(hero, Transform3D.IDENTITY)
	if aabb.size.y > 0.02:
		var sc: float = 1.80 / aabb.size.y
		hero.scale = Vector3.ONE * sc
		hero.position.y = -aabb.position.y * sc
		hero.position.x = -(aabb.position.x + aabb.size.x * 0.5) * sc
		hero.position.z = -(aabb.position.z + aabb.size.z * 0.5) * sc

func _get_transformed_aabb(node: Node, parent_xf: Transform3D) -> AABB:
	var cur_xf: Transform3D = parent_xf
	if node is Node3D:
		cur_xf = parent_xf * (node as Node3D).transform
	var result := AABB()
	var has_any := false
	if node is VisualInstance3D:
		var lb: AABB = (node as VisualInstance3D).get_aabb()
		if lb.size != Vector3.ZERO:
			result = cur_xf * lb
			has_any = true
	for c in node.get_children():
		var cb: AABB = _get_transformed_aabb(c, cur_xf)
		if cb.size != Vector3.ZERO:
			if not has_any:
				result = cb; has_any = true
			else:
				result = result.merge(cb)
	return result

func _scene_has_mesh(path: String) -> bool:
	var sc: Resource = load(path)
	if not (sc is PackedScene): return false
	var inst: Node = (sc as PackedScene).instantiate()
	var found: bool = _node_contains_mesh(inst)
	inst.queue_free()
	return found

func _node_contains_mesh(n: Node) -> bool:
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			return true
	for c in n.get_children():
		if _node_contains_mesh(c): return true
	return false

func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D: return n as Skeleton3D
	for c in n.get_children():
		var f: Skeleton3D = _find_skeleton(c)
		if f != null: return f
	return null

func _find_anim_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer: return n as AnimationPlayer
	for c in n.get_children():
		var f: AnimationPlayer = _find_anim_player(c)
		if f != null: return f
	return null

func _find_files_recursive(base_dir: String, exts: Array[String], skip_dirs: Array[String]) -> Array[String]:
	return AssetScanner.find_files(base_dir, exts, skip_dirs, true)

func play_state_smooth(state_key: String, blend_sec: float = 0.22, speed_mult: float = 1.0, force: bool = false) -> void:
	is_reloading_pose = (state_key == "reload")
	if anim_player == null:
		return
	var target_anim: String = str(anim_map.get(state_key, ""))
	if target_anim == "" and state_key == "run":
		target_anim = str(anim_map.get("walk", ""))
	if target_anim == "" and state_key == "walk":
		target_anim = str(anim_map.get("run", ""))
	if target_anim == "" and state_key == "crouch":
		target_anim = str(anim_map.get("sit", ""))
	if target_anim == "":
		target_anim = str(anim_map.get("idle", ""))
	if target_anim == "":
		return

	var is_loop_state: bool = (state_key in ["idle", "walk", "run", "fall", "parachute", "sit", "crouch"])
	if is_loop_state and anim_player.has_animation(target_anim):
		var anim_res: Animation = anim_player.get_animation(target_anim)
		if anim_res != null and anim_res.loop_mode != Animation.LOOP_LINEAR:
			anim_res.loop_mode = Animation.LOOP_LINEAR

	anim_player.speed_scale = clampf(eff_speed, 0.38, 1.85)
	if current_anim == target_anim and not force and anim_player.is_playing():
		return
	current_anim = target_anim
	anim_player.play(target_anim, blend_sec)

func get_slot_index_by_category(cat: String) -> int:
	for i in range(slot_weapons.size()):
		if str(slot_weapons[i].get("category", "")) == cat:
			return i
	return 0
