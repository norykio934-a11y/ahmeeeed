extends Node3D
class_name RiftLayer2World

# ==================== THE RIFT PROTOCOL — LAYER 02: THE DEAD FOG FOREST ====================
# - Wet dark pine forest shrouded in heavy blue-gray mist & falling rain (60 FPS mobile MultiMesh)
# - Floating anomalous boulders slowly rotating in mid-air (the simulation is breaking!)
# - 4 Key Locations:
#     1. Arrival Clearing (POS_ARRIVAL): Warm 4x4 Jeep + Dr. Tariq Audio Log #1
#     2. Rusted Research Outpost 09 (POS_OUTPOST): AK-47 Unlock, Safe Terminal, Audio Log #2
#     3. Two Power Relays (POS_RELAY_W & POS_RELAY_E): Activate both to unlock Sector 03 Gate
#     4. Sector 03 Containment Gate (POS_GATE): Massive steel portal to Layer 03!

const MAP_HALF: float = 150.0
const GRID_RES: int = 68

const POS_ARRIVAL: Vector2 = Vector2(0.0, 48.0)
const POS_OUTPOST: Vector2 = Vector2(-42.0, -4.0)
const POS_RELAY_W: Vector2 = Vector2(-58.0, -64.0)
const POS_RELAY_E: Vector2 = Vector2(54.0, -34.0)
const POS_GATE: Vector2 = Vector2(0.0, -104.0)

var interactables: Array[Dictionary] = []
var obstacle_colliders: Array[Dictionary] = []

var _floating_rocks: Array[Dictionary] = []
var _relay_lights: Dictionary = {}
var _gate_door: Node3D = null
var _gate_beacon: OmniLight3D = null
var gate_unlocked: bool = false
var relays_activated: int = 0

func _ready() -> void:
	RiftWorldCh1.active_height_callable = Callable(RiftLayer2World, "get_height")
	_build_forest_terrain()
	_build_arrival_clearing()
	_build_research_outpost()
	_build_power_relay("relay_west", POS_RELAY_W, "برج الطاقة الغربي (02-A)")
	_build_power_relay("relay_east", POS_RELAY_E, "برج الطاقة الشرقي (02-B)")
	_build_sector3_gate()
	_scatter_dead_pine_forest()
	_build_floating_anomalies()

func _process(delta: float) -> void:
	var t: float = float(Time.get_ticks_msec()) * 0.001
	for fr in _floating_rocks:
		var n: Node3D = fr["node"] as Node3D
		if n != null:
			n.position.y = float(fr["base_y"]) + sin(t * float(fr["spd"]) + float(fr["ph"])) * 0.65
			n.rotation.y += delta * float(fr["rot"])
			n.rotation.x += delta * float(fr["rot"]) * 0.4

static func get_height(x: float, z: float) -> float:
	var hills: float = (
		sin(x * 0.036 + 1.1) * cos(z * 0.032 - 0.6) * 2.2 +
		sin(x * 0.08 - z * 0.07) * 0.55
	)
	var p := Vector2(x, z)
	var flat: float = 0.0
	for pt in [POS_ARRIVAL, POS_OUTPOST, POS_RELAY_W, POS_RELAY_E, POS_GATE]:
		var d: float = p.distance_to(pt)
		flat = maxf(flat, 1.0 - clampf((d - 10.0) / 14.0, 0.0, 1.0))
	var h: float = hills * (1.0 - flat * 0.88)

	# Outer forest ridge walls keeping player inside Sector 02
	var dist_c: float = Vector2(x, z + 26.0).length()
	if dist_c > 106.0:
		var tw: float = clampf((dist_c - 106.0) / 30.0, 0.0, 1.4)
		h += pow(tw, 1.7) * 24.0
	return h

static func _road_weight(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var d1: float = _dist_seg(p, POS_ARRIVAL, POS_OUTPOST)
	var d2: float = _dist_seg(p, POS_ARRIVAL, POS_RELAY_E)
	var d3: float = _dist_seg(p, POS_OUTPOST, POS_RELAY_W)
	var d4: float = _dist_seg(p, POS_OUTPOST, POS_GATE)
	var d5: float = _dist_seg(p, POS_RELAY_E, POS_GATE)
	var d: float = minf(minf(d1, d2), minf(minf(d3, d4), d5))
	return clampf(1.0 - (d - 2.2) / 4.0, 0.0, 1.0)

static func _dist_seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var l2: float = ab.length_squared()
	if l2 < 0.001: return p.distance_to(a)
	return p.distance_to(a + ab * clampf((p - a).dot(ab) / l2, 0.0, 1.0))

func _build_forest_terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var step: float = (MAP_HALF * 2.0) / float(GRID_RES)
	var verts: Array[Vector3] = []
	var cols: Array[Color] = []
	verts.resize((GRID_RES + 1) * (GRID_RES + 1))
	cols.resize((GRID_RES + 1) * (GRID_RES + 1))

	for iz in range(GRID_RES + 1):
		var z: float = -MAP_HALF + float(iz) * step
		for ix in range(GRID_RES + 1):
			var x: float = -MAP_HALF + float(ix) * step
			var y: float = get_height(x, z)
			var idx: int = iz * (GRID_RES + 1) + ix
			verts[idx] = Vector3(x, y, z)
			cols[idx] = Color(_road_weight(x, z), 0.0, 0.0, 1.0)

	for iz in range(GRID_RES):
		for ix in range(GRID_RES):
			var i00: int = iz * (GRID_RES + 1) + ix
			var i10: int = i00 + 1
			var i01: int = i00 + (GRID_RES + 1)
			var i11: int = i01 + 1
			st.set_color(cols[i00]); st.set_uv(Vector2(verts[i00].x, verts[i00].z) * 0.1); st.add_vertex(verts[i00])
			st.set_color(cols[i10]); st.set_uv(Vector2(verts[i10].x, verts[i10].z) * 0.1); st.add_vertex(verts[i10])
			st.set_color(cols[i11]); st.set_uv(Vector2(verts[i11].x, verts[i11].z) * 0.1); st.add_vertex(verts[i11])
			st.set_color(cols[i00]); st.set_uv(Vector2(verts[i00].x, verts[i00].z) * 0.1); st.add_vertex(verts[i00])
			st.set_color(cols[i11]); st.set_uv(Vector2(verts[i11].x, verts[i11].z) * 0.1); st.add_vertex(verts[i11])
			st.set_color(cols[i01]); st.set_uv(Vector2(verts[i01].x, verts[i01].z) * 0.1); st.add_vertex(verts[i01])

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh

	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
varying vec3 v_wp;
void vertex() { v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float n = sin(v_wp.x * 0.55) * cos(v_wp.z * 0.55) * 0.08 + sin(v_wp.x * 1.9 + v_wp.z * 1.3) * 0.04;
	vec3 moss = vec3(0.08, 0.13, 0.09) * (1.0 + n);
	vec3 mud = vec3(0.11, 0.09, 0.08) * (1.0 + n);
	ALBEDO = mix(moss, mud, COLOR.r * 0.85);
	ROUGHNESS = mix(0.68, 0.38, COLOR.r);
	METALLIC = 0.04;
}
"""
	var smat := ShaderMaterial.new()
	smat.shader = sh
	mi.material_override = smat
	add_child(mi)

	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	sb.add_child(cs)
	mi.add_child(sb)

func _build_arrival_clearing() -> void:
	var cy: float = get_height(POS_ARRIVAL.x, POS_ARRIVAL.y)
	var root := Node3D.new()
	root.position = Vector3(POS_ARRIVAL.x, cy, POS_ARRIVAL.y)
	add_child(root)

	# Flickering red emergency flare on the wet mud
	var fl := OmniLight3D.new()
	fl.position = Vector3(-4.0, 0.5, -2.5)
	fl.light_color = Color(1.0, 0.22, 0.14)
	fl.light_energy = 2.4
	fl.omni_range = 12.0
	root.add_child(fl)

	# Audio Log #1 right near the Jeep
	var log1: Node3D = _build_recorder_prop(root, Vector3(-3.8, 0.2, -2.5))
	interactables.append({
		"id": "log_l2_arrival",
		"type": "note",
		"title": "تسجيل د. طارق #01",
		"prompt": "تشغيل التسجيل الصوتي #01",
		"pos": Vector3(POS_ARRIVAL.x - 3.8, cy + 0.4, POS_ARRIVAL.y - 2.5),
		"radius": 2.8,
		"node": log1,
		"consumed": false,
		"data": {
			"heading": "تسجيل صوتي #01 — القطاع 02 (غابة الضباب)",
			"body": "«إن كنتَ تسمع هذا الصوت... توقف لحظة وركز في نبرتي.\nألا تلاحظ أن صوتي يشبه صوتك تماماً؟\n\nالصحراء اختفت لأنها كانت الطبقة الأولى فقط. هنا المحاكاة بدأت تنهار — ستجد صخوراً طافية في الهواء، والكيان الأعمى أصبح أقوى وأكثر عدداً.\nاتجه لمحطة الأبحاث 09 غرباً، خذ السلاح الآلي، وشغّل برجَي الطاقة لفتح بوابة القطاع 03.»"
		}
	})

func _build_research_outpost() -> void:
	var cy: float = get_height(POS_OUTPOST.x, POS_OUTPOST.y)
	var root := Node3D.new()
	root.position = Vector3(POS_OUTPOST.x, cy, POS_OUTPOST.y)
	add_child(root)

	var mat_steel := _mk_mat(Color(0.22, 0.24, 0.26), 0.55, 0.55)
	var mat_rust := _mk_mat(Color(0.32, 0.18, 0.14), 0.78, 0.35)
	var mat_screen := StandardMaterial3D.new()
	mat_screen.albedo_color = Color(0.10, 0.85, 0.65)
	mat_screen.emission_enabled = true; mat_screen.emission = Color(0.10, 0.90, 0.68)

	# Rusted metallic Research Bunker 09
	_add_box(root, Vector3(8.5, 3.6, 6.2), Vector3(0.0, 1.8, -3.5), Vector3.ZERO, mat_steel)
	_add_box(root, Vector3(9.0, 0.35, 6.8), Vector3(0.0, 3.7, -3.5), Vector3.ZERO, mat_rust)
	_add_box(root, Vector3(1.6, 1.1, 0.14), Vector3(0.0, 1.6, -0.35), Vector3.ZERO, mat_screen)
	obstacle_colliders.append({"pos": POS_OUTPOST + Vector2(0.0, -3.5), "r": 4.4})

	var out_light := OmniLight3D.new()
	out_light.position = Vector3(0.0, 2.8, 1.5)
	out_light.light_color = Color(0.26, 0.92, 0.72)
	out_light.light_energy = 2.8
	out_light.omni_range = 16.0
	root.add_child(out_light)

	# AK-47 Assault Rifle Pickup!
	var ak_prop := Node3D.new(); ak_prop.position = Vector3(2.8, 0.25, 1.8); root.add_child(ak_prop)
	_add_box(ak_prop, Vector3(0.12, 0.14, 0.92), Vector3.ZERO, Vector3(0, 25, 0), _mk_mat(Color(0.16, 0.17, 0.18), 0.45, 0.7))
	_add_marker(ak_prop, Vector3(0, 0.38, 0), Color(1.0, 0.80, 0.22))
	interactables.append({
		"id": "loot_l2_ak47",
		"type": "weapon_assault",
		"title": "كلاش AK-47 (سلاح الحراسة 09)",
		"prompt": "التقاط كلاش AK-47 (+60 طلقة)",
		"pos": Vector3(POS_OUTPOST.x + 2.8, cy + 0.4, POS_OUTPOST.y + 1.8),
		"radius": 2.8,
		"node": ak_prop,
		"consumed": false,
		"data": {"ammo": 60}
	})

	# Audio Log #2 (Memory Twist!)
	var log2: Node3D = _build_recorder_prop(root, Vector3(-2.6, 0.22, 1.6))
	interactables.append({
		"id": "log_l2_outpost",
		"type": "note",
		"title": "ملف المشروع 09 — محطة الأبحاث",
		"prompt": "قراءة ملف المشروع 09 السري",
		"pos": Vector3(POS_OUTPOST.x - 2.6, cy + 0.4, POS_OUTPOST.y + 1.6),
		"radius": 2.8,
		"node": log2,
		"consumed": false,
		"data": {
			"heading": "ملف المشروع 09 — [سرّي للغاية]",
			"body": "تم تأكيد اختراق الوعي: الكيان الطفيلي لم يُصنع لقتلنا، بل ليتعلّم كيف يفكر البشر حتى يهرب عبر البوابات!\n\nالمهندس الرئيسي («طارق») قرر مسح ذاكرته والدخول طوعاً كطُعم حي داخل الطبقات الأربع...\n\nملاحظة على الهامش بخط يدك: «إذا نسيتَ من أنت... تذكر أن كل بوابة تفتحها تقرّبه خطوة من العالم الحقيقي.»"
		}
	})

	# Safe Terminal Rest / Save Point
	interactables.append({
		"id": "l2_outpost_save",
		"type": "save_terminal",
		"title": "محطة الأبحاث 09 (نقطة أمان)",
		"prompt": "استعادة الصحة وحفظ نقطة الأمان",
		"pos": Vector3(POS_OUTPOST.x, cy + 1.0, POS_OUTPOST.y + 0.8),
		"radius": 3.0,
		"node": null,
		"consumed": false,
		"data": {}
	})

func _build_power_relay(id_str: String, p2: Vector2, title_ar: String) -> void:
	var cy: float = get_height(p2.x, p2.y)
	var root := Node3D.new()
	root.position = Vector3(p2.x, cy, p2.y)
	add_child(root)

	var mat_t := _mk_mat(Color(0.24, 0.26, 0.28), 0.52, 0.65)
	_add_box(root, Vector3(1.4, 8.5, 1.4), Vector3(0.0, 4.25, 0.0), Vector3.ZERO, mat_t)
	_add_box(root, Vector3(2.8, 0.45, 2.8), Vector3(0.0, 0.22, 0.0), Vector3.ZERO, mat_t)
	obstacle_colliders.append({"pos": p2, "r": 1.6})

	var rl := OmniLight3D.new()
	rl.position = Vector3(0.0, 7.6, 0.0)
	rl.light_color = Color(1.0, 0.16, 0.14)
	rl.light_energy = 4.2
	rl.omni_range = 24.0
	root.add_child(rl)
	_relay_lights[id_str] = rl

	interactables.append({
		"id": id_str,
		"type": "relay",
		"title": title_ar,
		"prompt": "تشغيل " + title_ar,
		"pos": Vector3(p2.x, cy + 1.0, p2.y + 1.8),
		"radius": 3.2,
		"node": null,
		"consumed": false,
		"data": {"relay_id": id_str}
	})

func activate_relay(relay_id: String) -> int:
	relays_activated += 1
	if _relay_lights.has(relay_id):
		var rl: OmniLight3D = _relay_lights[relay_id] as OmniLight3D
		if rl != null:
			rl.light_color = Color(0.18, 0.98, 0.54)
	if relays_activated >= 2:
		unlock_sector3_gate()
	return relays_activated

func _build_sector3_gate() -> void:
	var cy: float = get_height(POS_GATE.x, POS_GATE.y)
	var root := Node3D.new()
	root.position = Vector3(POS_GATE.x, cy, POS_GATE.y)
	add_child(root)

	var mat_steel := _mk_mat(Color(0.18, 0.20, 0.24), 0.45, 0.72)
	_add_box(root, Vector3(1.6, 8.0, 1.8), Vector3(-5.2, 4.0, 0.0), Vector3.ZERO, mat_steel)
	_add_box(root, Vector3(1.6, 8.0, 1.8), Vector3(5.2, 4.0, 0.0), Vector3.ZERO, mat_steel)
	_add_box(root, Vector3(12.4, 1.6, 2.0), Vector3(0.0, 8.2, 0.0), Vector3.ZERO, mat_steel)

	_gate_door = Node3D.new()
	root.add_child(_gate_door)
	var mat_door := _mk_mat(Color(0.28, 0.14, 0.12), 0.55, 0.6)
	_add_box(_gate_door, Vector3(8.8, 7.2, 0.6), Vector3(0.0, 3.6, 0.0), Vector3.ZERO, mat_door)

	_gate_beacon = OmniLight3D.new()
	_gate_beacon.position = Vector3(0.0, 6.2, 2.2)
	_gate_beacon.light_color = Color(1.0, 0.16, 0.14)
	_gate_beacon.light_energy = 3.8
	_gate_beacon.omni_range = 22.0
	root.add_child(_gate_beacon)

func unlock_sector3_gate() -> void:
	gate_unlocked = true
	if _gate_door != null and is_instance_valid(_gate_door):
		_gate_door.queue_free()
	if _gate_beacon != null:
		_gate_beacon.light_color = Color(0.18, 0.96, 0.88)
		_gate_beacon.light_energy = 6.0

func _scatter_dead_pine_forest() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 202602
	var is_mob: bool = OS.has_feature("android") or OS.has_feature("ios")
	var tree_budget: int = 135 if is_mob else 230

	var trunk_xfs: Array[Transform3D] = []
	var crown_xfs: Array[Transform3D] = []

	for _i in range(tree_budget):
		var a: float = rng.randf() * TAU
		var rad: float = rng.randf_range(12.0, 114.0)
		var tx: float = cos(a) * rad
		var tz: float = sin(a) * rad - 26.0
		var p2 := Vector2(tx, tz)
		var too_close: bool = false
		for lm in [POS_ARRIVAL, POS_OUTPOST, POS_RELAY_W, POS_RELAY_E, POS_GATE]:
			if p2.distance_to(lm) < 13.0:
				too_close = true
				break
		if too_close or _road_weight(tx, tz) > 0.25:
			continue
		var ty: float = get_height(tx, tz)
		var h: float = rng.randf_range(7.5, 14.5)
		var r: float = rng.randf_range(0.85, 1.35)
		trunk_xfs.append(Transform3D(Basis().scaled(Vector3(r, h, r)), Vector3(tx, ty + h * 0.5, tz)))
		crown_xfs.append(Transform3D(Basis().scaled(Vector3(r * 2.4, h * 0.65, r * 2.4)), Vector3(tx, ty + h * 0.72, tz)))
		obstacle_colliders.append({"pos": p2, "r": 0.65 * r})

	# MultiMesh 1: Pine Trunks
	var mm_t := MultiMesh.new()
	mm_t.transform_format = MultiMesh.TRANSFORM_3D
	var cm_t := CylinderMesh.new(); cm_t.top_radius = 0.14; cm_t.bottom_radius = 0.28; cm_t.height = 1.0; cm_t.radial_segments = 6
	mm_t.mesh = cm_t; mm_t.instance_count = trunk_xfs.size()
	for i in range(trunk_xfs.size()): mm_t.set_instance_transform(i, trunk_xfs[i])
	var mmi_t := MultiMeshInstance3D.new()
	mmi_t.multimesh = mm_t; mmi_t.material_override = _mk_mat(Color(0.14, 0.11, 0.09), 0.94)
	add_child(mmi_t)

	# MultiMesh 2: Dark Pine Cones
	var mm_c := MultiMesh.new()
	mm_c.transform_format = MultiMesh.TRANSFORM_3D
	var cm_c := CylinderMesh.new(); cm_c.top_radius = 0.04; cm_c.bottom_radius = 1.0; cm_c.height = 1.0; cm_c.radial_segments = 6
	mm_c.mesh = cm_c; mm_c.instance_count = crown_xfs.size()
	for i in range(crown_xfs.size()): mm_c.set_instance_transform(i, crown_xfs[i])
	var mmi_c := MultiMeshInstance3D.new()
	mmi_c.multimesh = mm_c; mmi_c.material_override = _mk_mat(Color(0.05, 0.10, 0.07), 0.96)
	add_child(mmi_c)

func _build_floating_anomalies() -> void:
	# Surreal floating glitch boulders hovering above the forest road!
	var mat_anom := _mk_mat(Color(0.16, 0.18, 0.22), 0.6, 0.35)
	mat_anom.emission_enabled = true; mat_anom.emission = Color(0.06, 0.14, 0.18)
	var spots: Array[Vector2] = [Vector2(-16, 22), Vector2(22, 6), Vector2(-24, -44), Vector2(24, -68), Vector2(0, -82)]
	for idx in range(spots.size()):
		var sp: Vector2 = spots[idx]
		var sy: float = get_height(sp.x, sp.y) + randf_range(5.5, 9.0)
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new(); sm.radius = randf_range(1.2, 2.2); sm.height = sm.radius * 1.6; sm.radial_segments = 7; sm.rings = 4
		mi.mesh = sm; mi.material_override = mat_anom
		mi.position = Vector3(sp.x, sy, sp.y)
		add_child(mi)
		_floating_rocks.append({"node": mi, "base_y": sy, "spd": randf_range(0.7, 1.3), "ph": float(idx) * 1.4, "rot": randf_range(0.25, 0.65)})

# Compatibility helpers for RiftCreature & Loot Drops
func get_campfire_world_pos() -> Vector3:
	return Vector3(POS_OUTPOST.x, get_height(POS_OUTPOST.x, POS_OUTPOST.y), POS_OUTPOST.y)

func is_near_lit_campfire(world_pos: Vector3, radius: float = 10.5) -> bool:
	return Vector2(world_pos.x, world_pos.z).distance_to(POS_OUTPOST) <= radius

func spawn_creature_loot_drop(world_pos: Vector3, is_stalker: bool, active_weapon: String) -> void:
	var py: float = get_height(world_pos.x, world_pos.z)
	var p := Vector3(world_pos.x, py + 0.22, world_pos.z)
	var holder := Node3D.new(); holder.position = p; add_child(holder)
	_add_box(holder, Vector3(0.36, 0.22, 0.26), Vector3.ZERO, Vector3(0, 18, 0), _mk_mat(Color(0.20, 0.26, 0.22), 0.7))
	_add_marker(holder, Vector3(0.0, 0.50, 0.0), Color(0.28, 0.96, 0.72))
	var amt: int = 24 if active_weapon == "assault" else (6 if is_stalker else 4)
	interactables.append({
		"id": "l2_loot_%d" % Time.get_ticks_msec(),
		"type": "creature_loot",
		"title": "غنائم الطبقة 02",
		"prompt": "جمع الذخيرة والإسعافات (+%d ذخيرة، +1 إسعافات)" % amt,
		"pos": p,
		"radius": 2.9,
		"node": holder,
		"consumed": false,
		"data": {"ammo_weapon": active_weapon, "ammo_amount": amt, "medkit": 1}
	})

func _build_recorder_prop(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new(); n.position = pos; parent.add_child(n)
	_add_box(n, Vector3(0.28, 0.10, 0.38), Vector3.ZERO, Vector3(0, 20, 0), _mk_mat(Color(0.18, 0.20, 0.24), 0.5, 0.4))
	_add_marker(n, Vector3(0, 0.28, 0), Color(0.24, 0.88, 1.0))
	return n

func _add_marker(parent: Node3D, pos: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.10; sm.height = 0.20
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = col
	mi.mesh = sm; mi.material_override = m; mi.position = pos; parent.add_child(mi)

func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, rot: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	mi.mesh = bm; mi.material_override = mat; mi.position = pos; mi.rotation_degrees = rot
	parent.add_child(mi)

func _mk_mat(col: Color, rough: float, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = col; m.roughness = rough; m.metallic = metal; return m
