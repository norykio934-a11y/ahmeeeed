extends Node3D
class_name RiftLayer3World

# ==================== THE RIFT PROTOCOL — LAYER 03: FROZEN MEMORY ====================
# - Surreal gray concrete facility corridors under a giant metallic cable-covered ceiling
# - Raindrops frozen mid-air (MultiMesh), eerie red/cyan server pillars & deceptive Radio Voices
# - Objective: Collect 3 Neural Key Fragments (مفاتيح النواة) to unlock the Core Elevator to Layer 04!

const MAP_HALF: float = 110.0
const POS_START: Vector2 = Vector2(0.0, 56.0)
const POS_KEY_1: Vector2 = Vector2(-42.0, 14.0)
const POS_KEY_2: Vector2 = Vector2(44.0, -10.0)
const POS_KEY_3: Vector2 = Vector2(-36.0, -52.0)
const POS_CORE_DOOR: Vector2 = Vector2(0.0, -84.0)

var interactables: Array[Dictionary] = []
var obstacle_colliders: Array[Dictionary] = []
var keys_collected: int = 0
var core_unlocked: bool = false

var _door_barrier: Node3D = null
var _door_light: OmniLight3D = null
var _floating_shards: Array[Dictionary] = []

func _ready() -> void:
	RiftWorldCh1.active_height_callable = Callable(RiftLayer3World, "get_height")
	_build_concrete_floor_and_ceiling()
	_build_corridor_monoliths()
	_build_frozen_rain()
	_build_key_terminals()
	_build_core_elevator_gate()
	_build_radio_deception_logs()

func _process(delta: float) -> void:
	var t: float = float(Time.get_ticks_msec()) * 0.001
	for s in _floating_shards:
		var n: Node3D = s["node"] as Node3D
		if n != null:
			n.rotation.y += delta * float(s["rot"])
			n.position.y = float(s["base_y"]) + sin(t * 1.4 + float(s["ph"])) * 0.22

static func get_height(x: float, z: float) -> float:
	# Enforce solid outer containment walls at x = +/-74, z = -94..72 for player & creatures
	if absf(x) > 74.0 or z < -94.0 or z > 72.0:
		return 24.0
	return 0.0

func _build_concrete_floor_and_ceiling() -> void:
	# Flat wet gray concrete floor
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(MAP_HALF * 2.0, MAP_HALF * 2.0)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.16, 0.17, 0.19)
	fmat.roughness = 0.42
	fmat.metallic = 0.18
	floor_mi.mesh = pm
	floor_mi.material_override = fmat
	add_child(floor_mi)

	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bsh := BoxShape3D.new()
	bsh.size = Vector3(MAP_HALF * 2.0, 0.4, MAP_HALF * 2.0)
	cs.shape = bsh
	cs.position = Vector3(0.0, -0.2, 0.0)
	sb.add_child(cs)
	floor_mi.add_child(sb)

	# Giant ominous metallic simulation ceiling (26m high) with massive cables!
	var ceil_mat := _mk_mat(Color(0.07, 0.08, 0.10), 0.55, 0.72)
	_add_box(self, Vector3(210.0, 1.2, 210.0), Vector3(0.0, 26.0, 0.0), Vector3.ZERO, ceil_mat)

	var cable_mat := _mk_mat(Color(0.04, 0.05, 0.06), 0.75, 0.4)
	for cz in [-65.0, -25.0, 15.0, 50.0]:
		_add_box(self, Vector3(190.0, 0.7, 0.7), Vector3(0.0, 23.5, cz), Vector3(0, 0, 2), cable_mat)

	# Outer containment walls
	var wall_mat := _mk_mat(Color(0.11, 0.12, 0.14), 0.68, 0.45)
	_add_box(self, Vector3(210.0, 26.0, 2.0), Vector3(0.0, 13.0, -96.0), Vector3.ZERO, wall_mat)
	_add_box(self, Vector3(210.0, 26.0, 2.0), Vector3(0.0, 13.0, 74.0), Vector3.ZERO, wall_mat)
	_add_box(self, Vector3(2.0, 26.0, 180.0), Vector3(-76.0, 13.0, -10.0), Vector3.ZERO, wall_mat)
	_add_box(self, Vector3(2.0, 26.0, 180.0), Vector3(76.0, 13.0, -10.0), Vector3.ZERO, wall_mat)

func _build_corridor_monoliths() -> void:
	# Brutalist gray concrete pillars & server racks creating tense sightlines
	var mat_conc := _mk_mat(Color(0.20, 0.21, 0.23), 0.80, 0.12)
	var mat_strip := StandardMaterial3D.new()
	mat_strip.albedo_color = Color(0.16, 0.78, 0.96)
	mat_strip.emission_enabled = true
	mat_strip.emission = Color(0.14, 0.76, 0.98)

	var pillars: Array[Vector2] = [
		Vector2(-18, 34), Vector2(18, 34),
		Vector2(-24, 2), Vector2(24, 2),
		Vector2(0, -18),
		Vector2(-22, -34), Vector2(22, -34),
		Vector2(-18, -62), Vector2(18, -62),
		Vector2(-52, -20), Vector2(52, 22)
	]
	for p2 in pillars:
		_add_box(self, Vector3(4.2, 26.0, 4.2), Vector3(p2.x, 13.0, p2.y), Vector3.ZERO, mat_conc)
		_add_box(self, Vector3(4.35, 0.22, 4.35), Vector3(p2.x, 3.2, p2.y), Vector3.ZERO, mat_strip)
		obstacle_colliders.append({"pos": p2, "r": 2.55})

func _build_frozen_rain() -> void:
	# 160 Raindrops completely FROZEN in mid-air (iconic surreal visual!)
	var rng := RandomNumberGenerator.new()
	rng.seed = 30303
	var count: int = 110 if (OS.has_feature("android") or OS.has_feature("ios")) else 190
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var cm := CylinderMesh.new()
	cm.top_radius = 0.018; cm.bottom_radius = 0.018; cm.height = 0.55; cm.radial_segments = 5
	mm.mesh = cm
	mm.instance_count = count
	for i in range(count):
		var rx: float = rng.randf_range(-68.0, 68.0)
		var ry: float = rng.randf_range(1.4, 14.0)
		var rz: float = rng.randf_range(-86.0, 66.0)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(rx, ry, rz)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(0.76, 0.88, 1.0, 0.58)
	mmi.material_override = rmat
	add_child(mmi)

func _build_key_terminals() -> void:
	var key_specs: Array[Dictionary] = [
		{"id": "core_key_1", "pos": POS_KEY_1, "title": "مفتاح النواة #01 (ذاكرة الطائرة)"},
		{"id": "core_key_2", "pos": POS_KEY_2, "title": "مفتاح النواة #02 (ذاكرة المختبر)"},
		{"id": "core_key_3", "pos": POS_KEY_3, "title": "مفتاح النواة #03 (ذاكرة القفص)"}
	]
	for idx in range(key_specs.size()):
		var ks: Dictionary = key_specs[idx]
		var p2: Vector2 = ks["pos"] as Vector2
		var root := Node3D.new()
		root.position = Vector3(p2.x, 0.0, p2.y)
		add_child(root)

		_add_box(root, Vector3(1.2, 1.1, 1.2), Vector3(0.0, 0.55, 0.0), Vector3.ZERO, _mk_mat(Color(0.18, 0.20, 0.24), 0.5, 0.6))
		var shard := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(0.42, 0.42, 0.42)
		var smat := StandardMaterial3D.new()
		smat.albedo_color = Color(0.24, 0.96, 0.86)
		smat.emission_enabled = true; smat.emission = Color(0.20, 0.96, 0.88)
		shard.mesh = bm; shard.material_override = smat
		shard.position = Vector3(0.0, 1.85, 0.0)
		root.add_child(shard)
		_floating_shards.append({"node": shard, "base_y": 1.85, "rot": 1.3, "ph": float(idx) * 2.1})

		var kl := OmniLight3D.new()
		kl.position = Vector3(0.0, 2.1, 0.0)
		kl.light_color = Color(0.22, 0.92, 0.86)
		kl.light_energy = 2.8
		kl.omni_range = 14.0
		root.add_child(kl)

		interactables.append({
			"id": ks["id"],
			"type": "core_key",
			"title": ks["title"],
			"prompt": "استخراج " + str(ks["title"]),
			"pos": Vector3(p2.x, 1.0, p2.y),
			"radius": 2.9,
			"node": shard,
			"consumed": false,
			"data": {"title": ks["title"]}
		})

func _build_radio_deception_logs() -> void:
	# Deceptive radio message from the Entity pretending to be a human rescuer!
	var rpos := Vector3(0.0, 0.2, 42.0)
	var n := Node3D.new(); n.position = rpos; add_child(n)
	_add_box(n, Vector3(0.35, 0.16, 0.42), Vector3.ZERO, Vector3(0, 15, 0), _mk_mat(Color(0.16, 0.18, 0.22), 0.5, 0.5))
	var rl := OmniLight3D.new(); rl.position = Vector3(0, 0.5, 0); rl.light_color = Color(1.0, 0.24, 0.20); rl.light_energy = 2.0; rl.omni_range = 9.0; n.add_child(rl)

	interactables.append({
		"id": "radio_entity_deception",
		"type": "note",
		"title": "بث لاسلكي مجهول [الطبقة 03]",
		"prompt": "الاستماع إلى البث اللاسلكي",
		"pos": Vector3(0.0, 0.6, 42.0),
		"radius": 3.0,
		"node": n,
		"consumed": false,
		"data": {
			"heading": "بث لاسلكي — [تردد غير معروف]",
			"body": "«أهلاً يا صديقي... أخيراً وصلتَ للطبقة الثالثة! أنا فريق الإنقاذ في الخارج، ننتظرك خلف باب النواة مباشرة.\n\nفقط اجمع مفاتيح النواة الثلاثة وافتح الباب... لا تستمع لمذكرات طارق المجنونة، افتح الباب لنخرج معاً!»\n\n[تنبيه النظام: تم رصد تلاعب صوتي — مصدر البث من داخل المحاكاة وليس من الخارج!]"
		}
	})

func _build_core_elevator_gate() -> void:
	var root := Node3D.new()
	root.position = Vector3(POS_CORE_DOOR.x, 0.0, POS_CORE_DOOR.y)
	add_child(root)

	var mat_frame := _mk_mat(Color(0.22, 0.24, 0.28), 0.42, 0.76)
	_add_box(root, Vector3(1.8, 7.6, 1.8), Vector3(-4.2, 3.8, 0.0), Vector3.ZERO, mat_frame)
	_add_box(root, Vector3(1.8, 7.6, 1.8), Vector3(4.2, 3.8, 0.0), Vector3.ZERO, mat_frame)
	_add_box(root, Vector3(10.2, 1.6, 1.8), Vector3(0.0, 7.8, 0.0), Vector3.ZERO, mat_frame)

	_door_barrier = Node3D.new()
	root.add_child(_door_barrier)
	_add_box(_door_barrier, Vector3(6.8, 6.8, 0.5), Vector3(0.0, 3.4, 0.0), Vector3.ZERO, _mk_mat(Color(0.36, 0.10, 0.10), 0.5, 0.65))

	_door_light = OmniLight3D.new()
	_door_light.position = Vector3(0.0, 5.6, 2.2)
	_door_light.light_color = Color(1.0, 0.14, 0.14)
	_door_light.light_energy = 4.2
	_door_light.omni_range = 22.0
	root.add_child(_door_light)

func register_key_collected() -> int:
	keys_collected += 1
	if keys_collected >= 3:
		core_unlocked = true
		if _door_barrier != null and is_instance_valid(_door_barrier):
			_door_barrier.queue_free()
		if _door_light != null:
			_door_light.light_color = Color(0.95, 0.98, 1.0)
			_door_light.light_energy = 7.0
	return keys_collected

func get_campfire_world_pos() -> Vector3:
	return Vector3(0.0, 0.0, 56.0)

func is_near_lit_campfire(_world_pos: Vector3, _radius: float = 10.5) -> bool:
	return false

func spawn_creature_loot_drop(world_pos: Vector3, _is_stalker: bool, active_weapon: String) -> void:
	var p := Vector3(world_pos.x, 0.22, world_pos.z)
	var holder := Node3D.new(); holder.position = p; add_child(holder)
	_add_box(holder, Vector3(0.36, 0.22, 0.26), Vector3.ZERO, Vector3.ZERO, _mk_mat(Color(0.20, 0.28, 0.30), 0.6))
	var amt: int = 30 if active_weapon == "assault" else 6
	interactables.append({
		"id": "l3_loot_%d" % Time.get_ticks_msec(),
		"type": "creature_loot",
		"title": "ذخيرة وإسعافات",
		"prompt": "التقاط ذخيرة (+%d) وإسعافات" % amt,
		"pos": p,
		"radius": 2.9,
		"node": holder,
		"consumed": false,
		"data": {"ammo_weapon": active_weapon, "ammo_amount": amt, "medkit": 1}
	})

func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, rot: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	mi.mesh = bm; mi.material_override = mat; mi.position = pos; mi.rotation_degrees = rot
	parent.add_child(mi)

func _mk_mat(col: Color, rough: float, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = col; m.roughness = rough; m.metallic = metal; return m
