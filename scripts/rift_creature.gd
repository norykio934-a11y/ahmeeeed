extends Node3D
class_name RiftCreature

# ==================== THE RIFT (الهُوّة) — CREATURE AI & AUTO GLB LOADER (V2 FIX) ====================
# Fixes:
#   1. Preserves imported .glb root scale/rotation using a dedicated fit_pivot wrapper (fixes distorted/cylinder meshes!)
#   2. Sets extra_cull_margin = 24.0 & ignore_occlusion_culling = true on all MeshInstance3Ds (stops flashlight/camera pop-out!)
#   3. Strips XZ Root Motion from creature animations so death_forest & wolf NEVER teleport/snap on loop!
#   4. Clean Death Behavior: immediately stops animations, collapses onto ground, then sinks & hides after 3.5s!

enum CreatureKind { WOLF, DEATH_FOREST }
enum AIState { DORMANT, PATROL, CIRCLING, INVESTIGATE, CHASE, ATTACK, FLEE_FIRE, STAGGER, DEAD }

signal creature_attacked_player(damage: float, source_pos: Vector3, creature_name: String)
signal creature_died(creature: RiftCreature)

static var _cache_scanned: bool = false
static var _wolf_scene: PackedScene = null
static var _stalker_scene: PackedScene = null
static var wolf_file_label: String = "مجسم احتياطي (wolf)"
static var stalker_file_label: String = "مجسم احتياطي (death_forest)"

var kind: CreatureKind = CreatureKind.WOLF
var display_name: String = "ذئب الهُوّة"
var state: AIState = AIState.PATROL

var max_hp: float = 75.0
var hp: float = 75.0
var move_speed_walk: float = 2.6
var move_speed_run: float = 6.4
var attack_damage: float = 18.0
var attack_range: float = 2.25
var attack_cooldown_dur: float = 1.35

var _home_pos: Vector3 = Vector3.ZERO
var _patrol_target: Vector3 = Vector3.ZERO
var _investigate_pos: Vector3 = Vector3.ZERO
var _circle_dir: float = 1.0
var _circle_timer: float = 0.0
var _investigate_timer: float = 0.0
var _attack_cd: float = 0.0
var _stagger_t: float = 0.0
var _vocal_timer: float = 4.0
var _death_timer: float = 0.0
var _respawn_timer: float = 0.0
var _hurt_flash_t: float = 0.0

var _visual_root: Node3D
var _orient_pivot: Node3D
var _fit_pivot: Node3D
var _dazzle_t: float = 0.0
var _anim_player: AnimationPlayer
var _anim_map: Dictionary = {}
var _current_anim: String = ""
var _using_fallback: bool = false
var _fallback_limbs: Array[Node3D] = []
var _limb_phase: float = 0.0
var _body_yaw: float = 0.0

var _body_collider: StaticBody3D
var _head_collider: StaticBody3D
var _world: RiftWorldCh1
var _sound: SoundEngine
var _graphics: RiftGraphics

static func reset_cache() -> void:
	_cache_scanned = false
	_wolf_scene = null
	_stalker_scene = null

static func ensure_creature_models_cached() -> void:
	if _cache_scanned:
		return
	_cache_scanned = true

	var files: Array[String] = AssetScanner.find_files("res://assets_drop/creatures", ["glb", "gltf", "fbx"], [], true)
	files.append_array(AssetScanner.find_files("res://assets_drop", ["glb", "gltf", "fbx"], ["weapons", "plane", "vehicles", "creature npc pack", "creatures"], false))

	for f in files:
		var low: String = f.get_file().to_lower()
		if _wolf_scene == null and (low.contains("wolf") or low.contains("hyena") or low.contains("dog") or low.contains("hound")):
			var res: Resource = load(f)
			if res is PackedScene:
				_wolf_scene = res as PackedScene
				wolf_file_label = f.get_file()
		elif _stalker_scene == null and (low.contains("death_forest") or low.contains("death") or low.contains("forest") or low.contains("stalker") or low.contains("monster") or low.contains("wendigo") or low.contains("demon")):
			var res2: Resource = load(f)
			if res2 is PackedScene:
				_stalker_scene = res2 as PackedScene
				stalker_file_label = f.get_file()

func setup(k: CreatureKind, spawn_pos: Vector3, world: RiftWorldCh1, sound: SoundEngine, gfx: RiftGraphics) -> void:
	ensure_creature_models_cached()
	kind = k
	_world = world
	_sound = sound
	_graphics = gfx
	_home_pos = spawn_pos
	global_position = Vector3(spawn_pos.x, RiftWorldCh1.get_height(spawn_pos.x, spawn_pos.z), spawn_pos.z)
	_circle_dir = 1.0 if randf() > 0.5 else -1.0

	if kind == CreatureKind.WOLF:
		display_name = "ذئب الهُوّة"
		max_hp = 78.0
		hp = max_hp
		move_speed_walk = 2.7
		move_speed_run = 6.35
		attack_damage = 18.0
		attack_range = 2.15
		attack_cooldown_dur = 1.35
		state = AIState.PATROL
	else:
		display_name = "المفترس الأعمى"
		max_hp = 220.0
		hp = max_hp
		move_speed_walk = 2.4
		move_speed_run = 6.75
		attack_damage = 34.0
		attack_range = 2.65
		attack_cooldown_dur = 1.45
		state = AIState.DORMANT

	_build_visual_model()
	_build_hitboxes()
	_pick_new_patrol_target()

func _build_visual_model() -> void:
	_visual_root = Node3D.new()
	add_child(_visual_root)

	_orient_pivot = Node3D.new()
	_visual_root.add_child(_orient_pivot)

	_fit_pivot = Node3D.new()
	_orient_pivot.add_child(_fit_pivot)

	var packed: PackedScene = _wolf_scene if kind == CreatureKind.WOLF else _stalker_scene
	if packed != null:
		var inst: Node3D = packed.instantiate() as Node3D
		if inst != null:
			_fit_pivot.add_child(inst)
			var mesh_count: int = _prepare_meshes_no_cull(inst)
			if mesh_count > 0:
				var raw_aabb: AABB = _normalize_creature_via_pivot(inst)
				_auto_align_model_forward(inst, raw_aabb)
				_anim_player = _find_anim_player(inst)
				if _anim_player != null:
					_build_clean_animations(_anim_player)
					_play_anim("idle", true)
				_using_fallback = false
				return
			else:
				inst.queue_free()

	_using_fallback = true
	if kind == CreatureKind.WOLF:
		_build_fallback_wolf()
	else:
		_build_fallback_death_forest()

func _prepare_meshes_no_cull(root: Node) -> int:
	# Prevents Godot 4 skinned-mesh frustum culling pop-out under flashlight / camera turns!
	var count: int = 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			var low_n: String = mi.name.to_lower()
			# Hide any Sketchfab turntable pedestal / floor plane / backdrop cylinder if bundled!
			if low_n.contains("pedestal") or low_n.contains("floor") or low_n.contains("ground") or low_n.contains("backdrop") or low_n.contains("plane") or low_n.contains("stage") or low_n.contains("platform"):
				mi.visible = false
			else:
				mi.extra_cull_margin = 24.0
				mi.ignore_occlusion_culling = true
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				count += 1
		elif cur is Camera3D or cur is Light3D:
			# Strip accidental cameras or lights bundled inside Sketchfab .glb scenes!
			cur.queue_free()
			continue
		for ch in cur.get_children():
			stack.append(ch)
	return count

func _normalize_creature_via_pivot(model: Node3D) -> AABB:
	# IMPORTANT: Scales _fit_pivot instead of overwriting model.scale/rotation!
	var aabb: AABB = _calc_transformed_aabb(model, Transform3D.IDENTITY)
	if aabb.size.length() < 0.0005:
		return aabb

	var sc: float = 1.0
	if kind == CreatureKind.WOLF:
		# Natural wolf height ~0.95m, length ~1.55m
		var ref_dim: float = maxf(aabb.size.y, maxf(aabb.size.x, aabb.size.z) * 0.56)
		sc = 0.98 / maxf(ref_dim, 0.001)
	else:
		# Imposing tall forest horror silhouette ~2.35m tall
		var ref_h: float = maxf(aabb.size.y, maxf(aabb.size.x, aabb.size.z) * 0.50)
		sc = 2.35 / maxf(ref_h, 0.001)

	sc = clampf(sc, 0.001, 120.0)
	_fit_pivot.scale = Vector3.ONE * sc
	var center: Vector3 = aabb.get_center()
	_fit_pivot.position = Vector3(-center.x * sc, -aabb.position.y * sc, -center.z * sc)
	print("[RiftCreature] Loaded ", display_name, " | raw AABB=", aabb.size, " | scale=", sc)
	return aabb

func _auto_align_model_forward(model: Node3D, raw_aabb: AABB) -> void:
	# Automatically detects the true forward axis of Sketchfab GLBs (fixes sideways running wolf!)
	var yaw_fix: float = 0.0
	var detected: bool = false

	var skel: Skeleton3D = _find_skeleton(model)
	if skel != null:
		var skel_xf: Transform3D = _get_relative_transform(model, skel)
		var head_idx: int = -1
		var neck_idx: int = -1
		var tail_idx: int = -1
		var hip_idx: int = -1
		for bi in range(skel.get_bone_count()):
			var bn: String = skel.get_bone_name(bi).to_lower()
			if head_idx == -1 and (bn.contains("head") or bn.contains("snout") or bn.contains("jaw") or bn.contains("skull")):
				head_idx = bi
			elif neck_idx == -1 and bn.contains("neck"):
				neck_idx = bi
			if tail_idx == -1 and bn.contains("tail"):
				tail_idx = bi
			elif hip_idx == -1 and (bn.contains("pelvis") or bn.contains("hips") or bn.contains("hip") or bn.contains("root")):
				hip_idx = bi

		var front_i: int = head_idx if head_idx != -1 else neck_idx
		var back_i: int = tail_idx if tail_idx != -1 else hip_idx
		if front_i != -1 and back_i != -1 and front_i != back_i:
			var p_front: Vector3 = skel_xf * skel.get_bone_global_rest(front_i).origin
			var p_back: Vector3 = skel_xf * skel.get_bone_global_rest(back_i).origin
			var fwd := Vector2(p_front.x - p_back.x, p_front.z - p_back.z)
			if fwd.length() > 0.02:
				var cur_yaw: float = atan2(fwd.x, fwd.y)
				# Snap to exact 90-degree axis so creature walks straight without diagonal drift!
				yaw_fix = -roundf(cur_yaw / (PI * 0.5)) * (PI * 0.5)
				detected = true

	# Fallback: Quadruped wolves are always longer front-to-back than wide left-to-right!
	if not detected and kind == CreatureKind.WOLF and raw_aabb.size.x > raw_aabb.size.z * 1.12:
		yaw_fix = -PI * 0.5
		detected = true

	_orient_pivot.rotation.y = yaw_fix
	if detected:
		print("[RiftCreature] Auto-aligned ", display_name, " yaw_fix_deg=", rad_to_deg(yaw_fix))

func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D: return n as Skeleton3D
	for c in n.get_children():
		var r: Skeleton3D = _find_skeleton(c)
		if r != null: return r
	return null

func _get_relative_transform(ancestor: Node, target: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = target
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

func _build_clean_animations(ap: AnimationPlayer) -> void:
	# Duplicates animations into a clean library with XZ root-motion stripped so creatures NEVER teleport on loop!
	_anim_map.clear()
	var names: PackedStringArray = ap.get_animation_list()
	if names.is_empty():
		return

	var clean_lib := AnimationLibrary.new()
	var clean_names: Array[String] = []

	for raw in names:
		var src: Animation = ap.get_animation(raw)
		if src == null:
			continue
		var dst: Animation = _strip_xz_root_motion(src)
		var short_key: String = raw.get_file().replace("/", "_").replace(":", "_")
		if short_key == "":
			short_key = "anim_%d" % clean_names.size()
		if not clean_lib.has_animation(short_key):
			clean_lib.add_animation(short_key, dst)
			clean_names.append(short_key)

	if ap.has_animation_library("rift"):
		ap.remove_animation_library("rift")
	ap.add_animation_library("rift", clean_lib)

	for cname in clean_names:
		var full_key: String = "rift/" + cname
		var low: String = cname.to_lower()
		if low.contains("t-pose") or low.contains("tpose") or low.contains("bind"):
			continue
		if low.contains("die") or low.contains("death") or low.contains("dead"):
			_anim_map["die"] = full_key
		elif low.contains("attack") or low.contains("bite") or low.contains("claw") or low.contains("hit") or low.contains("roar") or low.contains("scream") or low.contains("slash"):
			if not _anim_map.has("attack"):
				_anim_map["attack"] = full_key
		elif low.contains("run") or low.contains("gallop") or low.contains("sprint") or low.contains("chase") or low.contains("charge"):
			_anim_map["run"] = full_key
		elif low.contains("walk") or low.contains("trot") or low.contains("prowl") or low.contains("stalk") or low.contains("creep"):
			_anim_map["walk"] = full_key
		elif low.contains("idle") or low.contains("stand") or low.contains("breath") or low.contains("sit"):
			if not _anim_map.has("idle"):
				_anim_map["idle"] = full_key

	if _anim_map.is_empty() and not clean_names.is_empty():
		var first_key: String = "rift/" + clean_names[0]
		_anim_map["idle"] = first_key
		_anim_map["walk"] = first_key
		_anim_map["run"] = first_key

	print("[RiftCreature] ", display_name, " anims=", clean_names, " -> map=", _anim_map)

func _strip_xz_root_motion(src: Animation) -> Animation:
	var dst: Animation = src.duplicate(true) as Animation
	for ti in range(dst.get_track_count()):
		if dst.track_get_type(ti) != Animation.TYPE_POSITION_3D:
			continue
		var path_str: String = str(dst.track_get_path(ti)).to_lower()
		# Check root, armature, hips, pelvis, or any track that drifts far in XZ
		var key_count: int = dst.track_get_key_count(ti)
		if key_count < 2:
			continue
		var p0: Vector3 = dst.track_get_key_value(ti, 0) as Vector3
		var max_xz_drift: float = 0.0
		for ki in range(1, key_count):
			var pk: Vector3 = dst.track_get_key_value(ti, ki) as Vector3
			var d_xz: float = Vector2(pk.x - p0.x, pk.z - p0.z).length()
			if d_xz > max_xz_drift:
				max_xz_drift = d_xz
		var is_root_bone: bool = (
			path_str.contains("root") or path_str.contains("hip") or path_str.contains("pelvis") or
			path_str.contains("armature") or path_str.contains("skeleton") or path_str.contains("rig")
		)
		if is_root_bone or max_xz_drift > 0.35:
			for ki in range(key_count):
				var pk2: Vector3 = dst.track_get_key_value(ti, ki) as Vector3
				dst.track_set_key_value(ti, ki, Vector3(p0.x, pk2.y, p0.z))
	return dst

func _play_anim(key: String, force: bool = false, speed_scale: float = 1.0) -> void:
	if _anim_player == null:
		return
	var target: String = str(_anim_map.get(key, ""))
	if target == "" and key == "run": target = str(_anim_map.get("walk", ""))
	if target == "" and key == "walk": target = str(_anim_map.get("run", ""))
	if target == "" and key == "attack": target = str(_anim_map.get("run", ""))
	if target == "": target = str(_anim_map.get("idle", ""))
	if target == "" or not _anim_player.has_animation(target):
		return

	var should_loop: bool = (key in ["idle", "walk", "run"])
	var anim_res: Animation = _anim_player.get_animation(target)
	if anim_res != null:
		anim_res.loop_mode = Animation.LOOP_LINEAR if should_loop else Animation.LOOP_NONE

	_anim_player.speed_scale = speed_scale
	if _current_anim == target and not force and _anim_player.is_playing():
		return
	_current_anim = target
	_anim_player.play(target, 0.18)

func _build_hitboxes() -> void:
	# Body Hitbox
	_body_collider = StaticBody3D.new()
	_body_collider.set_meta("creature", self)
	_body_collider.set_meta("is_head", false)
	var bcs := CollisionShape3D.new()
	var bsh := CapsuleShape3D.new()
	if kind == CreatureKind.WOLF:
		bsh.radius = 0.44; bsh.height = 1.30
		bcs.position = Vector3(0.0, 0.62, 0.0)
		bcs.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	else:
		bsh.radius = 0.58; bsh.height = 1.95
		bcs.position = Vector3(0.0, 1.08, 0.0)
	bcs.shape = bsh
	_body_collider.add_child(bcs)
	add_child(_body_collider)

	# Head Hitbox (2x Headshot Damage!)
	_head_collider = StaticBody3D.new()
	_head_collider.set_meta("creature", self)
	_head_collider.set_meta("is_head", true)
	var hcs := CollisionShape3D.new()
	var hsh := SphereShape3D.new()
	if kind == CreatureKind.WOLF:
		hsh.radius = 0.32
		hcs.position = Vector3(0.0, 0.78, 0.65)
	else:
		hsh.radius = 0.38
		hcs.position = Vector3(0.0, 2.02, 0.12)
	hcs.shape = hsh
	_head_collider.add_child(hcs)
	_visual_root.add_child(_head_collider)

func _set_hitboxes_enabled(en: bool) -> void:
	if _body_collider != null:
		for c in _body_collider.get_children():
			if c is CollisionShape3D: (c as CollisionShape3D).disabled = not en
	if _head_collider != null:
		for c in _head_collider.get_children():
			if c is CollisionShape3D: (c as CollisionShape3D).disabled = not en

func is_alive() -> bool:
	return state != AIState.DEAD and state != AIState.DORMANT and visible

func is_actively_hostile() -> bool:
	return is_alive() and (state in [AIState.CHASE, AIState.ATTACK, AIState.CIRCLING])

func alert_to_sound(sound_pos: Vector3, loudness: float) -> void:
	if not is_alive():
		return
	var dist: float = global_position.distance_to(sound_pos)
	if kind == CreatureKind.DEATH_FOREST:
		var hear_range: float = 0.0
		if loudness >= 80.0: hear_range = 92.0
		elif loudness >= 55.0: hear_range = 44.0
		elif loudness >= 25.0: hear_range = 20.0
		else: hear_range = 4.6

		if dist <= hear_range:
			_investigate_pos = sound_pos
			_investigate_timer = 7.5
			if loudness >= 55.0 or dist <= 13.0:
				if state != AIState.CHASE and state != AIState.ATTACK:
					if _sound != null: _sound.play_stalker_shriek(dist)
				state = AIState.CHASE
			elif state == AIState.PATROL:
				if _sound != null: _sound.play_stalker_click(dist)
				state = AIState.INVESTIGATE
	else:
		if loudness >= 75.0 and dist < 48.0 and state == AIState.PATROL:
			_investigate_pos = sound_pos
			_investigate_timer = 5.0
			state = AIState.INVESTIGATE

func apply_bullet_hit(damage: float, is_headshot: bool, shooter_pos: Vector3) -> bool:
	if state == AIState.DEAD or state == AIState.DORMANT:
		return false
	var final_dmg: float = damage * (2.0 if is_headshot else 1.0)
	hp -= final_dmg
	_hurt_flash_t = 0.14
	_investigate_pos = shooter_pos

	if hp <= 0.0:
		_die()
		return true

	if final_dmg >= 38.0:
		_stagger_t = 0.35
		state = AIState.STAGGER
	else:
		state = AIState.CHASE

	if kind == CreatureKind.WOLF:
		if _sound != null: _sound.play_wolf_bark(global_position.distance_to(shooter_pos))
	else:
		if _sound != null: _sound.play_stalker_shriek(global_position.distance_to(shooter_pos))
	return false

func _die() -> void:
	state = AIState.DEAD
	hp = 0.0
	_death_timer = 0.0
	_respawn_timer = 75.0 if kind == CreatureKind.WOLF else 110.0
	_set_hitboxes_enabled(false)
	if _anim_player != null:
		if _anim_map.has("die"):
			_play_anim("die", true, 1.0)
		else:
			# Immediately freeze walk/idle loop so dead creature NEVER keeps moving!
			_anim_player.stop()
	creature_died.emit(self)

func update_ai(delta: float, player: RiftPlayerController) -> void:
	if player == null:
		return

	# Clean Death Collapse -> Sink into sand -> Hide after 4.5s!
	if state == AIState.DEAD:
		_death_timer += delta
		if _using_fallback or not _anim_map.has("die"):
			_visual_root.rotation.z = lerpf(_visual_root.rotation.z, PI * 0.48, minf(1.0, delta * 6.5))
		if _death_timer > 2.8 and visible:
			_visual_root.position.y -= delta * 1.35
		if _death_timer > 4.4 and visible:
			visible = false
		_respawn_timer -= delta
		if _respawn_timer <= 0.0 and global_position.distance_to(player.global_position) > 45.0:
			_respawn_fresh()
		return

	# Day / Night Ecological Activity Rules
	var night_now: bool = (_graphics != null and _graphics.is_night())
	if kind == CreatureKind.DEATH_FOREST:
		if not night_now:
			if visible:
				visible = false
				state = AIState.DORMANT
				_set_hitboxes_enabled(false)
			return
		elif not visible:
			_emerge_at_night(player.global_position)
	else:
		if night_now and state == AIState.PATROL:
			visible = false
			_set_hitboxes_enabled(false)
			return
		elif not night_now and not visible:
			visible = true
			_set_hitboxes_enabled(true)

	if _attack_cd > 0.0: _attack_cd = maxf(0.0, _attack_cd - delta)
	if _hurt_flash_t > 0.0: _hurt_flash_t = maxf(0.0, _hurt_flash_t - delta)
	if _dazzle_t > 0.0: _dazzle_t = maxf(0.0, _dazzle_t - delta)
	if _vocal_timer > 0.0: _vocal_timer -= delta

	if state == AIState.STAGGER:
		_stagger_t -= delta
		if _stagger_t <= 0.0:
			state = AIState.CHASE
		return

	if player.is_dead:
		state = AIState.PATROL
		_move_toward(delta, _patrol_target, move_speed_walk)
		return

	var dist: float = global_position.distance_to(player.global_position)

	if kind == CreatureKind.WOLF:
		_tick_wolf_ai(delta, player, dist)
	else:
		_tick_death_forest_ai(delta, player, dist)

	var gy: float = RiftWorldCh1.get_height(global_position.x, global_position.z)
	global_position.y = lerpf(global_position.y, gy, minf(1.0, delta * 18.0))

func _tick_wolf_ai(delta: float, player: RiftPlayerController, dist: float) -> void:
	if _world != null and _world.is_near_lit_campfire(global_position, 10.5):
		state = AIState.FLEE_FIRE

	match state:
		AIState.PATROL:
			if dist < 29.0 and not (_world != null and _world.is_near_lit_campfire(player.global_position, 10.0)):
				state = AIState.CIRCLING
				_circle_timer = randf_range(2.0, 3.6)
				if _sound != null: _sound.play_wolf_growl(dist)
			else:
				if global_position.distance_to(_patrol_target) < 2.6:
					_pick_new_patrol_target()
				_move_toward(delta, _patrol_target, move_speed_walk)
				_play_anim("walk", false, 1.0)

		AIState.INVESTIGATE:
			_investigate_timer -= delta
			if dist < 26.0:
				state = AIState.CHASE
			elif _investigate_timer <= 0.0 or global_position.distance_to(_investigate_pos) < 3.0:
				state = AIState.PATROL
			else:
				_move_toward(delta, _investigate_pos, move_speed_walk * 1.35)
				_play_anim("walk", false, 1.25)

		AIState.CIRCLING:
			_circle_timer -= delta
			if dist > 38.0 or (_world != null and _world.is_near_lit_campfire(player.global_position, 9.5)):
				state = AIState.PATROL
				return
			var to_p: Vector3 = (player.global_position - global_position)
			to_p.y = 0.0
			var side: Vector3 = Vector3(-to_p.z, 0.0, to_p.x).normalized() * _circle_dir
			var desired_rad: float = 9.0
			var radial: Vector3 = to_p.normalized() * clampf((dist - desired_rad) * 0.4, -0.7, 0.9)
			var move_pt: Vector3 = global_position + (side + radial).normalized() * 5.0
			_move_toward(delta, move_pt, move_speed_walk * 1.55)
			_play_anim("walk", false, 1.35)
			if _vocal_timer <= 0.0:
				_vocal_timer = randf_range(3.5, 6.0)
				if _sound != null: _sound.play_wolf_growl(dist)
			if _circle_timer <= 0.0 or dist < 6.5:
				state = AIState.CHASE
				if _sound != null: _sound.play_wolf_bark(dist)

		AIState.CHASE:
			if dist > 44.0 or (_world != null and _world.is_near_lit_campfire(player.global_position, 9.5)):
				state = AIState.FLEE_FIRE if (_world != null and _world.is_near_lit_campfire(player.global_position, 9.5)) else AIState.PATROL
				return
			if dist <= attack_range:
				state = AIState.ATTACK
			else:
				_move_toward(delta, player.global_position, move_speed_run)
				_play_anim("run", false, 1.15)

		AIState.ATTACK:
			_face_point(delta, player.global_position, 14.0)
			if _attack_cd <= 0.0:
				_attack_cd = attack_cooldown_dur
				_play_anim("attack", true, 1.2)
				if _sound != null: _sound.play_wolf_bark(dist)
				if dist <= attack_range + 0.75:
					creature_attacked_player.emit(attack_damage, global_position, display_name)
				state = AIState.CIRCLING
				_circle_timer = randf_range(1.4, 2.4)
				_circle_dir = -_circle_dir
			elif dist > attack_range + 0.9:
				state = AIState.CHASE

		AIState.FLEE_FIRE:
			var camp_p: Vector3 = _world.get_campfire_world_pos() if _world != null else Vector3.ZERO
			var away: Vector3 = (global_position - camp_p)
			away.y = 0.0
			if away.length() < 0.1: away = Vector3(1, 0, 0)
			_move_toward(delta, global_position + away.normalized() * 8.0, move_speed_run * 0.9)
			_play_anim("run", false, 1.1)
			if global_position.distance_to(camp_p) > 17.0:
				state = AIState.PATROL

func _tick_death_forest_ai(delta: float, player: RiftPlayerController, dist: float) -> void:
	var hear_now: bool = false
	if dist < 2.6:
		hear_now = true
	elif player.noise_level >= 58.0 and dist < 44.0:
		hear_now = true
	elif player.noise_level >= 24.0 and dist < 18.5:
		hear_now = true
	elif player.noise_level >= 10.0 and dist < 5.0:
		hear_now = true

	if hear_now:
		_investigate_pos = player.global_position
		_investigate_timer = 7.0
		if dist < 13.5 or player.noise_level >= 55.0:
			if state != AIState.CHASE and state != AIState.ATTACK:
				if _sound != null: _sound.play_stalker_shriek(dist)
			state = AIState.CHASE
		elif state == AIState.PATROL:
			if _sound != null: _sound.play_stalker_click(dist)
			state = AIState.INVESTIGATE

	if _vocal_timer <= 0.0 and dist < 42.0:
		_vocal_timer = randf_range(3.2, 6.4)
		if _sound != null:
			_sound.play_stalker_click(dist)

	match state:
		AIState.PATROL:
			if global_position.distance_to(_patrol_target) < 3.2:
				var a: float = randf() * TAU
				var r: float = randf_range(22.0, 44.0)
				_patrol_target = Vector3(
					clampf(player.global_position.x + cos(a) * r, -100.0, 100.0),
					0.0,
					clampf(player.global_position.z + sin(a) * r, -115.0, 75.0)
				)
			_move_toward(delta, _patrol_target, move_speed_walk)
			_play_anim("walk", false, 0.92)

		AIState.INVESTIGATE:
			_investigate_timer -= delta
			var d_inv: float = Vector2(global_position.x, global_position.z).distance_to(Vector2(_investigate_pos.x, _investigate_pos.z))
			if d_inv > 2.2:
				_move_toward(delta, _investigate_pos, move_speed_walk * 1.45)
				_play_anim("walk", false, 1.25)
			else:
				_play_anim("idle", false, 1.0)
				if _investigate_timer <= 0.0:
					state = AIState.PATROL

		AIState.CHASE:
			var d_inv2: float = Vector2(global_position.x, global_position.z).distance_to(Vector2(_investigate_pos.x, _investigate_pos.z))
			if dist <= attack_range and (hear_now or dist < 3.2):
				state = AIState.ATTACK
			elif d_inv2 > 2.0:
				_move_toward(delta, _investigate_pos, move_speed_run)
				_play_anim("run", false, 1.22)
			else:
				state = AIState.INVESTIGATE
				_investigate_timer = 4.5

		AIState.ATTACK:
			_face_point(delta, player.global_position, 15.0)
			if _attack_cd <= 0.0:
				_attack_cd = attack_cooldown_dur
				_play_anim("attack", true, 1.25)
				if _sound != null: _sound.play_stalker_shriek(dist)
				if dist <= attack_range + 0.95:
					creature_attacked_player.emit(attack_damage, global_position, display_name)
			if dist > attack_range + 1.1:
				state = AIState.CHASE

func _emerge_at_night(player_pos: Vector3) -> void:
	var a: float = randf() * TAU
	var sx: float = clampf(player_pos.x + cos(a) * 34.0, -95.0, 95.0)
	var sz: float = clampf(player_pos.z + sin(a) * 34.0, -110.0, 65.0)
	global_position = Vector3(sx, RiftWorldCh1.get_height(sx, sz), sz)
	hp = max_hp
	_visual_root.rotation = Vector3.ZERO
	_visual_root.position = Vector3.ZERO
	visible = true
	state = AIState.PATROL
	_set_hitboxes_enabled(true)
	_pick_new_patrol_target()

func _respawn_fresh() -> void:
	hp = max_hp
	_visual_root.rotation = Vector3.ZERO
	_visual_root.position = Vector3.ZERO
	global_position = Vector3(_home_pos.x, RiftWorldCh1.get_height(_home_pos.x, _home_pos.z), _home_pos.z)
	state = AIState.PATROL if kind == CreatureKind.WOLF else AIState.DORMANT
	visible = (kind == CreatureKind.WOLF)
	_set_hitboxes_enabled(visible)
	_pick_new_patrol_target()

func _pick_new_patrol_target() -> void:
	var a: float = randf() * TAU
	var r: float = randf_range(8.0, 22.0)
	var tx: float = clampf(_home_pos.x + cos(a) * r, -96.0, 96.0)
	var tz: float = clampf(_home_pos.z + sin(a) * r, -108.0, 62.0)
	_patrol_target = Vector3(tx, RiftWorldCh1.get_height(tx, tz), tz)

func _move_toward(delta: float, target: Vector3, speed: float) -> void:
	var diff := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	var d: float = diff.length()
	if d < 0.05:
		return
	var dir: Vector3 = diff / d
	var eff_speed: float = speed * (0.42 if _dazzle_t > 0.0 else 1.0)
	var nx: float = global_position.x + dir.x * eff_speed * delta
	var nz: float = global_position.z + dir.z * eff_speed * delta

	if RiftWorldCh1.get_height(nx, nz) > 11.5:
		_pick_new_patrol_target()
		return

	if _world != null:
		var p2 := Vector2(nx, nz)
		for ob in _world.obstacle_colliders:
			var op: Vector2 = ob["pos"] as Vector2
			var rad: float = float(ob["r"]) + 0.55
			var v: Vector2 = p2 - op
			var od: float = v.length()
			if od < rad and od > 0.001:
				p2 = op + v.normalized() * rad
		nx = p2.x; nz = p2.y

	global_position.x = nx
	global_position.z = nz
	_face_point(delta, target, 9.5)

	if _using_fallback:
		_animate_fallback_limbs(delta, speed)

func _face_point(delta: float, target: Vector3, turn_speed: float) -> void:
	var dx: float = target.x - global_position.x
	var dz: float = target.z - global_position.z
	if dx * dx + dz * dz < 0.0001:
		return
	var want_yaw: float = atan2(dx, dz)
	_body_yaw = lerp_angle(_body_yaw, want_yaw, minf(1.0, delta * turn_speed))
	_visual_root.rotation.y = _body_yaw

# ==============================================================================
# ARTICULATED PROCEDURAL FALLBACKS (used ONLY if wolf.glb / death_forest.glb missing)
# ==============================================================================
func _build_fallback_wolf() -> void:
	var fur := _mk_mat(Color(0.38, 0.30, 0.22), 0.92)
	var dark := _mk_mat(Color(0.18, 0.14, 0.11), 0.90)
	var eye := StandardMaterial3D.new()
	eye.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eye.albedo_color = Color(1.0, 0.72, 0.15)

	_add_box(_fit_pivot, Vector3(0.42, 0.40, 1.05), Vector3(0, 0.62, 0), Vector3.ZERO, fur)
	_add_box(_fit_pivot, Vector3(0.32, 0.30, 0.42), Vector3(0, 0.78, 0.62), Vector3(8, 0, 0), fur)
	_add_box(_fit_pivot, Vector3(0.18, 0.16, 0.28), Vector3(0, 0.72, 0.88), Vector3.ZERO, dark)
	_add_box(_fit_pivot, Vector3(0.08, 0.16, 0.08), Vector3(-0.11, 0.96, 0.56), Vector3(0, 0, 10), dark)
	_add_box(_fit_pivot, Vector3(0.08, 0.16, 0.08), Vector3(0.11, 0.96, 0.56), Vector3(0, 0, -10), dark)
	_add_box(_fit_pivot, Vector3(0.06, 0.05, 0.04), Vector3(-0.09, 0.82, 0.82), Vector3.ZERO, eye)
	_add_box(_fit_pivot, Vector3(0.06, 0.05, 0.04), Vector3(0.09, 0.82, 0.82), Vector3.ZERO, eye)
	_add_box(_fit_pivot, Vector3(0.10, 0.10, 0.46), Vector3(0, 0.68, -0.68), Vector3(-24, 0, 0), dark)

	_fallback_limbs.clear()
	for pos in [Vector3(-0.15, 0.44, 0.36), Vector3(0.15, 0.44, 0.36), Vector3(-0.15, 0.44, -0.36), Vector3(0.15, 0.44, -0.36)]:
		var piv := Node3D.new(); piv.position = pos; _fit_pivot.add_child(piv)
		_add_box(piv, Vector3(0.11, 0.46, 0.11), Vector3(0, -0.22, 0), Vector3.ZERO, dark)
		_fallback_limbs.append(piv)

func _build_fallback_death_forest() -> void:
	var skin := _mk_mat(Color(0.14, 0.15, 0.14), 0.78)
	var bone := _mk_mat(Color(0.56, 0.52, 0.44), 0.65)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(0.85, 0.14, 0.10)

	_add_box(_fit_pivot, Vector3(0.56, 0.96, 0.34), Vector3(0, 1.38, 0.04), Vector3(12, 0, 0), skin)
	_add_box(_fit_pivot, Vector3(0.36, 0.42, 0.38), Vector3(0, 2.02, 0.16), Vector3(10, 0, 0), bone)
	_add_box(_fit_pivot, Vector3(0.22, 0.14, 0.08), Vector3(0, 1.90, 0.34), Vector3.ZERO, glow)
	_add_box(_fit_pivot, Vector3(0.08, 0.62, 0.08), Vector3(-0.18, 2.38, 0.06), Vector3(-12, 0, 22), bone)
	_add_box(_fit_pivot, Vector3(0.08, 0.62, 0.08), Vector3(0.18, 2.38, 0.06), Vector3(-12, 0, -22), bone)

	_fallback_limbs.clear()
	for pos in [Vector3(-0.36, 1.72, 0.08), Vector3(0.36, 1.72, 0.08), Vector3(-0.18, 0.92, 0.0), Vector3(0.18, 0.92, 0.0)]:
		var piv := Node3D.new(); piv.position = pos; _fit_pivot.add_child(piv)
		var is_arm: bool = pos.y > 1.2
		_add_box(piv, Vector3(0.12, 1.15 if is_arm else 0.96, 0.12), Vector3(0, -0.52, 0), Vector3(14 if is_arm else 0, 0, 0), skin)
		if is_arm:
			_add_box(piv, Vector3(0.14, 0.28, 0.06), Vector3(0, -1.16, 0.16), Vector3(24, 0, 0), bone)
		_fallback_limbs.append(piv)

func _animate_fallback_limbs(delta: float, speed: float) -> void:
	_limb_phase += delta * speed * 2.4
	for i in range(_fallback_limbs.size()):
		var sign_v: float = 1.0 if (i == 0 or i == 3) else -1.0
		_fallback_limbs[i].rotation.x = sin(_limb_phase) * 0.58 * sign_v

func _add_box(p: Node3D, sz: Vector3, pos: Vector3, rot: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	mi.mesh = bm; mi.material_override = mat
	mi.position = pos; mi.rotation_degrees = rot
	p.add_child(mi)

func _mk_mat(col: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = col; m.roughness = rough; return m

func _find_anim_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer: return n as AnimationPlayer
	for c in n.get_children():
		var r: AnimationPlayer = _find_anim_player(c)
		if r != null: return r
	return null

func _calc_transformed_aabb(node: Node, parent_xf: Transform3D) -> AABB:
	var cur_xf: Transform3D = parent_xf
	if node is Node3D:
		cur_xf = parent_xf * (node as Node3D).transform
	var result := AABB()
	var has_any: bool = false
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.visible:
			var a: AABB = mi.get_aabb()
			if a.size.length() > 0.0001:
				var ta: AABB = cur_xf * a
				result = ta; has_any = true
	for ch in node.get_children():
		var ca: AABB = _calc_transformed_aabb(ch, cur_xf)
		if ca.size.length() > 0.0001:
			if not has_any:
				result = ca; has_any = true
			else:
				result = result.merge(ca)
	return result

func apply_headlight_dazzle(duration: float = 0.6) -> void:
	if kind == CreatureKind.DEATH_FOREST and is_alive():
		_dazzle_t = maxf(_dazzle_t, duration)

func apply_vehicle_ram(vehicle_speed: float, impact_pos: Vector3) -> bool:
	if not is_alive():
		return false
	var dmg: float = clampf(vehicle_speed * 9.5, 35.0, 140.0)
	var away := Vector3(global_position.x - impact_pos.x, 0.0, global_position.z - impact_pos.z)
	if away.length() > 0.01:
		away = away.normalized()
		global_position.x += away.x * 3.5
		global_position.z += away.z * 3.5
	return apply_bullet_hit(dmg, true, impact_pos)
