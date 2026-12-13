extends Node3D
class_name RiftWorldCh1

# ==================== THE RIFT (الهُوّة) — CHAPTER 1 CRATER WORLD ====================
# Enclosed 320m x 320m desert canyon basin with 3 storytelling landmarks:
# 1. حطام الطائرة (Crash Site) -> Spawn, burning engine smoke, Cockpit Sleep Point, Medkit
# 2. مخيم بعثة السبعينات (1970s Expedition Camp) -> Tents, Campfire Sleep Point, Broken 4x4, Shotgun, Notes
# 3. الممر الشمالي المنهار (Collapsed North Pass) -> Blocked canyon exit, giant claw marks, Warning Note

static var active_height_callable: Callable = Callable()

const MAP_HALF: float = 160.0
const GRID_RES: int = 72

const POS_CRASH: Vector2 = Vector2(0.0, 10.0)
const POS_CAMP: Vector2 = Vector2(52.0, -58.0)
const POS_NORTH_PASS: Vector2 = Vector2(-18.0, -112.0)
const POS_EAST_CLIFF: Vector2 = Vector2(104.0, -24.0)
const POS_FUEL_CACHE: Vector2 = Vector2(-28.0, -44.0)

# List of Dictionaries: {id, type, title, prompt, pos: Vector3, radius: float, node: Node3D, consumed: bool, data: Dictionary}
var interactables: Array[Dictionary] = []
var obstacle_colliders: Array[Dictionary] = [] # {pos: Vector2, r: float} for clean zero-snag player slide

var _fire_lights: Array[Dictionary] = []
var _claw_marks_node: Node3D = null
var _campfire_particles: GPUParticles3D = null
var _campfire_light: OmniLight3D = null
var campfire_lit: bool = false
var east_gate_node: Node3D = null
var east_gate_beacon: MeshInstance3D = null
var east_gate_broken: bool = false

func _ready() -> void:
	active_height_callable = Callable()
	_build_canyon_terrain()
	_build_crash_site()
	_build_expedition_camp()
	_build_collapsed_north_pass()
	_build_east_cliff_escape()
	_build_vehicle_repair_parts()
	_scatter_multimesh_nature()
	_build_mysterious_wake_claws()
	_build_risky_survival_supplies()

func _process(delta: float) -> void:
	var t: float = float(Time.get_ticks_msec()) * 0.001
	for fl in _fire_lights:
		var light: OmniLight3D = fl["light"] as OmniLight3D
		if light != null and light.visible:
			var base_e: float = float(fl["energy"])
			var ph: float = float(fl["phase"])
			light.light_energy = base_e + sin(t * 11.3 + ph) * 0.25 + sin(t * 23.7 + ph * 1.7) * 0.14

# Deterministic height function shared across terrain mesh, props, and player grounding!
static func get_height(x: float, z: float) -> float:
	if active_height_callable.is_valid():
		return float(active_height_callable.call(x, z))
	# 1. Natural gentle desert dunes inside the basin
	var dunes: float = (
		sin(x * 0.032 + 0.5) * cos(z * 0.028 - 0.3) * 2.1 +
		sin(x * 0.075 - z * 0.062) * 0.65 +
		cos((x + z) * 0.018) * 1.25
	)

	# Flatten key landmark pads so plane, camp tents, and jeep sit cleanly
	var d_crash: float = Vector2(x, z).distance_to(POS_CRASH)
	var flat_crash: float = 1.0 - clampf((d_crash - 10.0) / 14.0, 0.0, 1.0)
	var d_camp: float = Vector2(x, z).distance_to(POS_CAMP)
	var flat_camp: float = 1.0 - clampf((d_camp - 12.0) / 16.0, 0.0, 1.0)
	var d_pass: float = Vector2(x, z).distance_to(POS_NORTH_PASS)
	var flat_pass: float = 1.0 - clampf((d_pass - 8.0) / 14.0, 0.0, 1.0)
	var d_east: float = Vector2(x, z).distance_to(POS_EAST_CLIFF)
	var flat_east: float = 1.0 - clampf((d_east - 10.0) / 16.0, 0.0, 1.0)

	var h: float = dunes * (1.0 - maxf(maxf(flat_crash, flat_camp), maxf(flat_pass, flat_east)) * 0.85)
	h = lerpf(h, 0.6, flat_crash * 0.9)
	h = lerpf(h, 2.2, flat_camp * 0.9)

	# Subtle skid crater trench right at crash site
	if d_crash < 12.0:
		h -= (1.0 - d_crash / 12.0) * 0.45

	# 2. Towering steep canyon crater walls enclosing "الهُوّة"
	var dist_center: float = Vector2(x, z + 22.0).length()
	var wall_noise: float = sin(atan2(z + 22.0, x) * 7.0) * 11.0 + cos(atan2(z + 22.0, x) * 13.0) * 5.0
	var rim_start: float = 104.0 + wall_noise
	if dist_center > rim_start:
		var t_wall: float = clampf((dist_center - rim_start) / 38.0, 0.0, 1.45)
		var cliff: float = pow(t_wall, 1.75) * 34.0
		# Carve narrow canyon notches at North Pass AND East Cliff Escape Corridor!
		var pass_carve: float = 1.0 - clampf(d_pass / 22.0, 0.0, 1.0)
		var east_carve: float = 1.0 - clampf(d_east / 26.0, 0.0, 1.0)
		h += cliff * (1.0 - maxf(pass_carve * 0.55, east_carve * 0.82))

	return h

static func _trail_weight(x: float, z: float) -> float:
	var p := Vector2(x, z)
	# Segment 1: Crash -> Camp (with slight curve)
	var d1: float = _dist_to_segment(p, POS_CRASH, POS_CAMP)
	# Segment 2: Camp -> North Pass & Segment 3: Camp -> East Cliff Escape
	var d2: float = _dist_to_segment(p, POS_CAMP, POS_NORTH_PASS)
	var d3: float = _dist_to_segment(p, POS_CAMP, POS_EAST_CLIFF)
	var d: float = minf(minf(d1, d2), d3)
	return clampf(1.0 - (d - 1.8) / 4.2, 0.0, 1.0)

static func _dist_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var l2: float = ab.length_squared()
	if l2 < 0.001:
		return p.distance_to(a)
	var t: float = clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)

func _build_canyon_terrain() -> void:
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
			var tw: float = _trail_weight(x, z)
			var d_crash: float = Vector2(x, z).distance_to(POS_CRASH)
			var sc: float = clampf(1.0 - (d_crash - 3.5) / 8.5, 0.0, 1.0)
			cols[idx] = Color(tw, sc, 0.0, 1.0)

	for iz in range(GRID_RES):
		for ix in range(GRID_RES):
			var i00: int = iz * (GRID_RES + 1) + ix
			var i10: int = i00 + 1
			var i01: int = i00 + (GRID_RES + 1)
			var i11: int = i01 + 1

			# Triangle 1
			st.set_color(cols[i00]); st.set_uv(Vector2(verts[i00].x, verts[i00].z) * 0.1); st.add_vertex(verts[i00])
			st.set_color(cols[i10]); st.set_uv(Vector2(verts[i10].x, verts[i10].z) * 0.1); st.add_vertex(verts[i10])
			st.set_color(cols[i11]); st.set_uv(Vector2(verts[i11].x, verts[i11].z) * 0.1); st.add_vertex(verts[i11])
			# Triangle 2
			st.set_color(cols[i00]); st.set_uv(Vector2(verts[i00].x, verts[i00].z) * 0.1); st.add_vertex(verts[i00])
			st.set_color(cols[i11]); st.set_uv(Vector2(verts[i11].x, verts[i11].z) * 0.1); st.add_vertex(verts[i11])
			st.set_color(cols[i01]); st.set_uv(Vector2(verts[i01].x, verts[i01].z) * 0.1); st.add_vertex(verts[i01])

	st.generate_normals()
	st.generate_tangents()
	var mesh: ArrayMesh = st.commit()

	var mi := MeshInstance3D.new()
	mi.name = "CanyonTerrain"
	mi.mesh = mesh
	mi.material_override = RiftGraphics.create_canyon_terrain_shader_material()
	add_child(mi)

	# Static collision body so camera raycasts and bullet hits register against cliffs & dunes!
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	sb.add_child(cs)
	mi.add_child(sb)

# ==============================================================================
# LANDMARK 1: حطام الطائرة (THE CRASH SITE)
# ==============================================================================
func _build_crash_site() -> void:
	var root := Node3D.new()
	root.name = "CrashSite"
	var cy: float = get_height(POS_CRASH.x, POS_CRASH.y)
	root.position = Vector3(POS_CRASH.x, cy, POS_CRASH.y)
	add_child(root)

	# Try loading user's real plane model from assets_drop/plane, tilted as wreckage!
	var plane_files: Array[String] = AssetScanner.find_files("res://assets_drop/plane", ["glb", "gltf", "fbx"], [], true)
	var plane_node: Node3D = null
	for pf in plane_files:
		var low: String = pf.get_file().to_lower()
		if low.contains("chute") or low.contains("para"):
			continue
		var res: Resource = load(pf)
		if res is PackedScene:
			var inst: Node3D = (res as PackedScene).instantiate() as Node3D
			if inst != null:
				plane_node = inst
				break

	var wreck_holder := Node3D.new()
	wreck_holder.position = Vector3(0.0, 0.35, 0.0)
	wreck_holder.rotation_degrees = Vector3(-9.0, 28.0, 14.0)
	root.add_child(wreck_holder)

	if plane_node != null:
		wreck_holder.add_child(plane_node)
		# Normalize plane wreckage size to ~11m length
		var aabb: AABB = _calc_node_aabb(plane_node)
		var max_dim: float = maxf(maxf(aabb.size.x, aabb.size.y), maxf(aabb.size.z, 0.01))
		var sc: float = 11.5 / max_dim
		plane_node.scale = Vector3.ONE * sc
		plane_node.position = Vector3(-aabb.get_center().x * sc, -aabb.position.y * sc, -aabb.get_center().z * sc)
	else:
		_build_procedural_crashed_plane(wreck_holder)

	obstacle_colliders.append({"pos": POS_CRASH, "r": 3.4})

	# Rising dark engine smoke + glowing embers from damaged nose
	_add_smoke_and_embers(root, Vector3(2.2, 1.35, -2.0))

	# Scattered suitcases & aluminum debris
	var mat_case := _mk_mat(Color(0.28, 0.22, 0.16), 0.78)
	var mat_metal := _mk_mat(Color(0.36, 0.38, 0.40), 0.55, 0.45)
	_add_box_mesh(root, Vector3(0.75, 0.36, 0.50), Vector3(-4.2, 0.18, 2.8), Vector3(4, 34, -6), mat_case)
	_add_box_mesh(root, Vector3(1.6, 0.12, 0.9), Vector3(5.1, 0.08, 3.6), Vector3(-3, -42, 8), mat_metal)
	_add_box_mesh(root, Vector3(0.65, 0.45, 0.55), Vector3(-2.6, 0.22, -4.5), Vector3(0, 18, 5), mat_case)

	# Interactable 1: قمرة الطائرة (Sleep / Rest Safe Spot)
	var cockpit_world := Vector3(POS_CRASH.x - 1.8, cy + 0.9, POS_CRASH.y + 3.4)
	_add_interactable_marker(root, Vector3(-1.8, 0.9, 3.4), Color(0.95, 0.74, 0.32))
	interactables.append({
		"id": "sleep_cockpit",
		"type": "sleep",
		"title": "قمرة الطائرة المحطّمة",
		"prompt": "النوم في قمرة الطائرة حتى الفجر",
		"pos": cockpit_world,
		"radius": 3.2,
		"node": null,
		"consumed": false,
		"data": {"place": "قمرة الطائرة", "danger": 0.45}
	})

	# Interactable 2: حقيبة إسعافات أولية بجانب الحطام
	var med_pos := Vector3(POS_CRASH.x - 4.8, cy + 0.28, POS_CRASH.y + 4.4)
	var med_node: Node3D = _build_medkit_prop(root, Vector3(-4.8, 0.18, 4.4))
	interactables.append({
		"id": "loot_crash_medkit",
		"type": "medkit",
		"title": "حقيبة إسعافات الطائرة",
		"prompt": "التقاط حقيبة إسعافات (+45 صحة)",
		"pos": med_pos,
		"radius": 2.4,
		"node": med_node,
		"consumed": false,
		"data": {"heal": 45.0}
	})

	# Interactable 3: صندوق ذخيرة مسدس قرب الذيل
	var ammo_pos := Vector3(POS_CRASH.x + 5.5, cy + 0.28, POS_CRASH.y + 2.2)
	var ammo_node: Node3D = _build_ammo_box_prop(root, Vector3(5.5, 0.18, 2.2))
	interactables.append({
		"id": "loot_crash_ammo",
		"type": "ammo",
		"title": "ذخيرة ريفولفر .44",
		"prompt": "التقاط ذخيرة ريفولفر (+6 رصاصات)",
		"pos": ammo_pos,
		"radius": 2.4,
		"node": ammo_node,
		"consumed": false,
		"data": {"weapon": "pistol", "amount": 6}
	})

	# Interactable 4: ورقة سجل الطيران
	var note_pos := Vector3(POS_CRASH.x + 2.6, cy + 0.3, POS_CRASH.y + 5.2)
	var note_node: Node3D = _build_note_prop(root, Vector3(2.6, 0.16, 5.2))
	interactables.append({
		"id": "note_flight_log",
		"type": "note",
		"title": "سجل الرحلة الممزق",
		"prompt": "قراءة سجل الرحلة",
		"pos": note_pos,
		"radius": 2.4,
		"node": note_node,
		"consumed": false,
		"data": {
			"heading": "سجل الرحلة — 14 أكتوبر [القطاع 01]",
			"body": "البوصلة دارت بجنون فور سقوطنا في هذا المنخفض، والرادار توقف تماماً... لكن الغريب أن ساعة القمرة تعيد ضبط نفسها على 06:48 كلما غفوت!\n\nدخان المحرك لا يحمل رائحة وقود، بل رائحة أسلاك محترقة ومعدن ساخن.\nأرى أعمدة حمراء ودرباً ترابياً يتجه شمال شرق الوادي نحو مخيم قديم — يجب أن أصل إليه قبل الغروب."
		}
	})

func _build_procedural_crashed_plane(parent: Node3D) -> void:
	var mat_body := _mk_mat(Color(0.68, 0.66, 0.62), 0.52, 0.35)
	var mat_stripe := _mk_mat(Color(0.62, 0.16, 0.12), 0.55)
	var mat_glass := _mk_mat(Color(0.10, 0.14, 0.18), 0.18, 0.25)
	var mat_char := _mk_mat(Color(0.15, 0.14, 0.13), 0.90)

	# Fuselage
	var body := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.85; cm.bottom_radius = 0.95; cm.height = 8.4; cm.radial_segments = 14
	body.mesh = cm; body.material_override = mat_body
	body.position = Vector3(0.0, 0.95, 0.0); body.rotation_degrees = Vector3(90, 0, 0)
	parent.add_child(body)
	# Stripe & cockpit window
	_add_box_mesh(parent, Vector3(1.88, 0.24, 6.2), Vector3(0.0, 0.98, 0.0), Vector3.ZERO, mat_stripe)
	_add_box_mesh(parent, Vector3(1.45, 0.55, 1.35), Vector3(0.0, 1.42, -2.5), Vector3(-16, 0, 0), mat_glass)
	# Broken wings
	_add_box_mesh(parent, Vector3(5.6, 0.16, 1.75), Vector3(-3.3, 1.25, -0.5), Vector3(0, 6, -12), mat_body)
	_add_box_mesh(parent, Vector3(3.4, 0.16, 1.65), Vector3(2.4, 0.85, -0.4), Vector3(6, -14, 22), mat_char)
	# Tail fin
	_add_box_mesh(parent, Vector3(0.18, 2.2, 1.4), Vector3(0.0, 2.2, 3.5), Vector3(-18, 0, 0), mat_stripe)

# ==============================================================================
# LANDMARK 2: مخيم بعثة السبعينات المهجور (1970s EXPEDITION CAMP)
# ==============================================================================
func _build_expedition_camp() -> void:
	var root := Node3D.new()
	root.name = "ExpeditionCamp"
	var cy: float = get_height(POS_CAMP.x, POS_CAMP.y)
	root.position = Vector3(POS_CAMP.x, cy, POS_CAMP.y)
	add_child(root)

	var mat_canvas := _mk_mat(Color(0.56, 0.48, 0.34), 0.92)
	var mat_wood := _mk_mat(Color(0.32, 0.22, 0.14), 0.88)
	var mat_rust := _mk_mat(Color(0.34, 0.22, 0.16), 0.78, 0.32)
	var mat_stone := _mk_mat(Color(0.38, 0.34, 0.30), 0.94)

	# 2 Weathered Expedition Tents
	_build_tent(root, Vector3(-5.8, 0.0, -3.5), 24.0, mat_canvas, mat_wood)
	_build_tent(root, Vector3(5.5, 0.0, -5.2), -36.0, mat_canvas, mat_wood)
	obstacle_colliders.append({"pos": POS_CAMP + Vector2(-5.8, -3.5), "r": 2.4})
	obstacle_colliders.append({"pos": POS_CAMP + Vector2(5.5, -5.2), "r": 2.4})

	# Supply crates & field table
	_add_box_mesh(root, Vector3(1.6, 0.82, 0.85), Vector3(-1.2, 0.41, -6.2), Vector3(0, 8, 0), mat_wood)
	_add_box_mesh(root, Vector3(0.95, 0.65, 0.85), Vector3(2.8, 0.325, -4.4), Vector3(0, -18, 0), mat_wood)
	_add_box_mesh(root, Vector3(0.65, 0.50, 0.65), Vector3(2.7, 0.90, -4.3), Vector3(0, 12, 0), mat_rust)

	# Stone Campfire Ring (center of camp)
	for i in range(9):
		var a: float = float(i) * TAU / 9.0
		var st_m := MeshInstance3D.new()
		var sm := SphereMesh.new(); sm.radius = 0.22; sm.height = 0.32; sm.radial_segments = 8; sm.rings = 5
		st_m.mesh = sm; st_m.material_override = mat_stone
		st_m.position = Vector3(cos(a) * 0.85, 0.12, sin(a) * 0.85)
		root.add_child(st_m)
	# Crossed logs
	_add_box_mesh(root, Vector3(1.1, 0.14, 0.14), Vector3(0.0, 0.14, 0.0), Vector3(14, 25, 0), mat_wood)
	_add_box_mesh(root, Vector3(1.1, 0.14, 0.14), Vector3(0.0, 0.14, 0.0), Vector3(-14, -40, 0), mat_wood)

	# Campfire particles & warm OmniLight (starts smoldering, ignites bright when interacting!)
	_campfire_particles = _create_fire_particles(root, Vector3(0.0, 0.22, 0.0))
	_campfire_particles.emitting = false
	_campfire_light = OmniLight3D.new()
	_campfire_light.position = Vector3(0.0, 0.95, 0.0)
	_campfire_light.light_color = Color(1.0, 0.56, 0.22)
	_campfire_light.light_energy = 2.6
	_campfire_light.omni_range = 14.0
	_campfire_light.visible = false
	root.add_child(_campfire_light)
	_fire_lights.append({"light": _campfire_light, "energy": 2.6, "phase": 1.3})

	# Drivable 4x4 Expedition Jeep is spawned dynamically by RiftChapter1 at POS_CAMP + (7.5, 3.8)!

	# Trail guide poles from Crash Site to Camp so player never gets lost in the desert!
	var pole_mat := _mk_mat(Color(0.42, 0.26, 0.16), 0.85)
	var flag_mat := _mk_mat(Color(0.76, 0.20, 0.14), 0.90)
	for step_i in range(1, 6):
		var frac: float = float(step_i) / 6.0
		var pt: Vector2 = POS_CRASH.lerp(POS_CAMP, frac) + Vector2(sin(frac * PI) * 5.0, 0.0)
		var py: float = get_height(pt.x, pt.y)
		var pole := Node3D.new()
		pole.position = Vector3(pt.x, py, pt.y)
		add_child(pole)
		_add_box_mesh(pole, Vector3(0.11, 2.3, 0.11), Vector3(0, 1.15, 0), Vector3(0, 0, randf_range(-8, 8)), pole_mat)
		_add_box_mesh(pole, Vector3(0.55, 0.26, 0.04), Vector3(0.28, 2.05, 0), Vector3(0, 12, 0), flag_mat)

	# Interactable: نار المخيم / النوم الآمن
	interactables.append({
		"id": "sleep_campfire",
		"type": "campfire",
		"title": "نار مخيم البعثة (1974)",
		"prompt": "إشعال النار / النوم حتى الفجر",
		"pos": Vector3(POS_CAMP.x, cy + 0.5, POS_CAMP.y),
		"radius": 3.0,
		"node": null,
		"consumed": false,
		"data": {"place": "مخيم البعثة", "danger": 0.15}
	})

	# Interactable: بندقية شوتقن البعثة (unlocks Shotgun!)
	var sg_pos := Vector3(POS_CAMP.x - 1.2, cy + 0.95, POS_CAMP.y - 6.2)
	var sg_prop: Node3D = _build_shotgun_pickup_prop(root, Vector3(-1.2, 0.90, -6.2))
	interactables.append({
		"id": "loot_camp_shotgun",
		"type": "weapon_shotgun",
		"title": "شوتقن بعثة الاستكشاف M870",
		"prompt": "التقاط شوتقن M870 (+6 طلقات)",
		"pos": sg_pos,
		"radius": 2.5,
		"node": sg_prop,
		"consumed": false,
		"data": {"ammo": 6}
	})

	# Live vehicle interaction is handled directly by RiftChapter1 via RiftVehicle!

	# Interactable: مذكرة بعثة السبعينات
	var camp_note_node: Node3D = _build_note_prop(root, Vector3(-5.2, 0.16, -1.6))
	interactables.append({
		"id": "note_1974_camp",
		"type": "note",
		"title": "مذكرة د. طارق (1974)",
		"prompt": "قراءة مذكرة بعثة 1974",
		"pos": Vector3(POS_CAMP.x - 5.2, cy + 0.4, POS_CAMP.y - 1.6),
		"radius": 2.5,
		"node": camp_note_node,
		"consumed": false,
		"data": {
			"heading": "مذكرة د. طارق — 32 نوفمبر 1974",
			"body": "لحظة... لماذا كتبتُ 32 نوفمبر؟ هذا التاريخ غير موجود!\nأمس لمستُ الجدار الصخري الشرقي وسمعتُ خلفه همهمة كهرباء باردة... هذا الوادي ليس طبيعياً.\n\nأما المخلوق الذي يخرج بعد الغروب فليس حيواناً؛ لا يملك عينين، لكنه يراقب أصواتنا كأنه يتعلّم كيف نمشي! امشِ منحنياً وأطفئ المحركات ليلاً.\n\nغداً سنتجه للممر الشمالي... هناك شيء يحاول الخروج معنا."
		}
	})

# ==============================================================================
# LANDMARK 3: الممر الشمالي المنهار (COLLAPSED NORTH PASS — THE TWIST!)
# ==============================================================================
func _build_collapsed_north_pass() -> void:
	var root := Node3D.new()
	root.name = "CollapsedNorthPass"
	var cy: float = get_height(POS_NORTH_PASS.x, POS_NORTH_PASS.y)
	root.position = Vector3(POS_NORTH_PASS.x, cy, POS_NORTH_PASS.y)
	add_child(root)

	var mat_boulder := _mk_mat(Color(0.46, 0.30, 0.21), 0.94)
	if ResourceLoader.exists("res://textures/rock_desert.png"):
		mat_boulder.albedo_texture = load("res://textures/rock_desert.png") as Texture2D
		mat_boulder.uv1_scale = Vector3(2.0, 2.0, 2.0)

	# Massive collapsed rockpile sealing the canyon pass from the inside!
	var rocks: Array[Array] = [
		[Vector3(0.0, 2.8, -5.5), Vector3(5.8, 3.8, 4.2)],
		[Vector3(-5.2, 2.2, -4.0), Vector3(4.5, 3.2, 3.8)],
		[Vector3(5.4, 2.4, -4.2), Vector3(4.6, 3.4, 3.6)],
		[Vector3(-1.5, 5.2, -6.5), Vector3(4.4, 3.0, 3.4)],
		[Vector3(2.4, 4.8, -6.2), Vector3(3.8, 2.8, 3.2)]
	]
	for rk in rocks:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new(); sm.radius = 1.0; sm.height = 1.8; sm.radial_segments = 10; sm.rings = 6
		mi.mesh = sm; mi.material_override = mat_boulder
		mi.position = rk[0] as Vector3; mi.scale = rk[1] as Vector3
		root.add_child(mi)
	obstacle_colliders.append({"pos": POS_NORTH_PASS + Vector2(0.0, -5.5), "r": 6.5})

	# Deep dark claw gouges carved across a front boulder
	var mat_claw := _mk_mat(Color(0.08, 0.04, 0.03), 0.95)
	for ci in range(4):
		_add_box_mesh(root, Vector3(0.09, 1.65, 0.08), Vector3(-0.45 + float(ci) * 0.28, 1.45, -1.45), Vector3(12, 0, -24), mat_claw)

	# Red warning flare light glowing eerily by the blocked exit
	var flare_l := OmniLight3D.new()
	flare_l.position = Vector3(1.8, 0.45, 0.5)
	flare_l.light_color = Color(1.0, 0.18, 0.10)
	flare_l.light_energy = 1.9
	flare_l.omni_range = 10.0
	root.add_child(flare_l)
	_fire_lights.append({"light": flare_l, "energy": 1.9, "phase": 3.7})

	# Interactable: المذكرة الأخيرة (يكشف التويست!)
	var pass_note: Node3D = _build_note_prop(root, Vector3(1.6, 0.16, 1.2))
	interactables.append({
		"id": "note_north_pass_twist",
		"type": "note",
		"title": "تحذير الممر الشمالي",
		"prompt": "قراءة الرسالة المحفورة بجانب الديناميت",
		"pos": Vector3(POS_NORTH_PASS.x + 1.6, cy + 0.5, POS_NORTH_PASS.y + 1.2),
		"radius": 2.8,
		"node": pass_note,
		"consumed": false,
		"data": {
			"heading": "بروتوكول الهُوّة — تحذير المشروع 09",
			"body": "نحن من فجّر الممر الشمالي من الداخل... لم نكن نحاول الهرب، كنا نغلق القفص!\n\nهذا الوادي هو «الطبقة 01» فقط من نظام احتواء معزول، والكيان الذي يطاردك ليلاً يريدك أن تكسر الحدود لتفتح له البوابات!\n\nإن كنتَ تقرأ هذا... فتفحص صوتك في التسجيلات القادمة. لا تثق برغبتك في الهروب، لكن إن أصررتَ، فالجرف الشرقي هو المخرج الوحيد من هذه الطبقة."
		}
	})

# ==============================================================================
# MYSTERIOUS CLAW MARKS AFTER SLEEPING (Story Atmosphere!)
# ==============================================================================
func _build_mysterious_wake_claws() -> void:
	_claw_marks_node = Node3D.new()
	_claw_marks_node.visible = false
	add_child(_claw_marks_node)

	var mat_claw := _mk_mat(Color(0.14, 0.09, 0.06), 0.96)
	for i in range(6):
		var a: float = float(i) * 0.62
		var p2: Vector2 = POS_CRASH + Vector2(cos(a) * 6.8, sin(a) * 6.8)
		var py: float = get_height(p2.x, p2.y)
		var mark := Node3D.new()
		mark.position = Vector3(p2.x, py + 0.04, p2.y)
		mark.rotation_degrees = Vector3(0.0, rad_to_deg(-a), 0.0)
		_claw_marks_node.add_child(mark)
		for toe in range(3):
			_add_box_mesh(mark, Vector3(0.11, 0.03, 0.58), Vector3(-0.18 + float(toe) * 0.18, 0.0, 0.0), Vector3(0, (toe - 1) * 14, 0), mat_claw)

func reveal_sleep_claw_marks() -> void:
	if _claw_marks_node != null:
		_claw_marks_node.visible = true

func ignite_campfire() -> void:
	campfire_lit = true
	if _campfire_particles != null:
		_campfire_particles.emitting = true
	if _campfire_light != null:
		_campfire_light.visible = true

# ==============================================================================
# MULTIMESH DESERT ROCKS & SHRUBS (260+ props in just 2 draw calls = 60 FPS!)
# ==============================================================================
func _scatter_multimesh_nature() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 197409

	# 1. 120 Desert Boulders
	var mm_rocks := MultiMesh.new()
	mm_rocks.transform_format = MultiMesh.TRANSFORM_3D
	var rm := SphereMesh.new(); rm.radius = 1.0; rm.height = 1.5; rm.radial_segments = 8; rm.rings = 5
	mm_rocks.mesh = rm
	var rock_xfs: Array[Transform3D] = []

	var rock_budget: int = 68 if (OS.has_feature("android") or OS.has_feature("ios")) else 120
	for _i in range(rock_budget):
		var a: float = rng.randf() * TAU
		var rad: float = rng.randf_range(16.0, 118.0)
		var rx: float = cos(a) * rad
		var rz: float = sin(a) * rad - 18.0
		var p2 := Vector2(rx, rz)
		if p2.distance_to(POS_CRASH) < 13.0 or p2.distance_to(POS_CAMP) < 15.0 or p2.distance_to(POS_NORTH_PASS) < 12.0 or p2.distance_to(POS_EAST_CLIFF) < 16.0 or p2.distance_to(POS_FUEL_CACHE) < 8.0:
			continue
		if _trail_weight(rx, rz) > 0.35:
			continue
		var ry: float = get_height(rx, rz)
		var sx: float = rng.randf_range(0.65, 2.8)
		var sy: float = rng.randf_range(0.45, 1.9)
		var sz: float = rng.randf_range(0.65, 2.6)
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2)))
		b = b.scaled(Vector3(sx, sy, sz))
		rock_xfs.append(Transform3D(b, Vector3(rx, ry + sy * 0.25, rz)))
		if maxf(sx, sz) > 1.3:
			obstacle_colliders.append({"pos": p2, "r": maxf(sx, sz) * 0.72})

	mm_rocks.instance_count = rock_xfs.size()
	for i in range(rock_xfs.size()):
		mm_rocks.set_instance_transform(i, rock_xfs[i])

	var mmi_r := MultiMeshInstance3D.new()
	mmi_r.multimesh = mm_rocks
	var mat_r := _mk_mat(Color(0.52, 0.36, 0.25), 0.94)
	if ResourceLoader.exists("res://textures/rock_desert.png"):
		mat_r.albedo_texture = load("res://textures/rock_desert.png") as Texture2D
	mmi_r.material_override = mat_r
	add_child(mmi_r)

	# 2. 160 Dry Desert Scrub Bushes
	var mm_bush := MultiMesh.new()
	mm_bush.transform_format = MultiMesh.TRANSFORM_3D
	var bm := SphereMesh.new(); bm.radius = 0.55; bm.height = 0.85; bm.radial_segments = 7; bm.rings = 4
	mm_bush.mesh = bm
	var bush_xfs: Array[Transform3D] = []

	var bush_budget: int = 78 if (OS.has_feature("android") or OS.has_feature("ios")) else 150
	for _j in range(bush_budget):
		var a2: float = rng.randf() * TAU
		var rad2: float = rng.randf_range(12.0, 102.0)
		var bx: float = cos(a2) * rad2
		var bz: float = sin(a2) * rad2 - 18.0
		var p2b := Vector2(bx, bz)
		if p2b.distance_to(POS_CRASH) < 10.0 or p2b.distance_to(POS_CAMP) < 10.0:
			continue
		var by: float = get_height(bx, bz)
		if by > 9.0:
			continue
		var scb: float = rng.randf_range(0.55, 1.35)
		var bb := Basis.from_euler(Vector3(0.0, rng.randf() * TAU, 0.0)).scaled(Vector3(scb * 1.25, scb * 0.72, scb))
		bush_xfs.append(Transform3D(bb, Vector3(bx, by + scb * 0.24, bz)))

	mm_bush.instance_count = bush_xfs.size()
	for i in range(bush_xfs.size()):
		mm_bush.set_instance_transform(i, bush_xfs[i])

	var mmi_b := MultiMeshInstance3D.new()
	mmi_b.multimesh = mm_bush
	mmi_b.material_override = _mk_mat(Color(0.32, 0.34, 0.20), 0.96)
	add_child(mmi_b)

# ==============================================================================
# PROP HELPERS
# ==============================================================================
func _build_tent(parent: Node3D, pos: Vector3, yaw_deg: float, mat_c: Material, mat_w: Material) -> void:
	var t := Node3D.new()
	t.position = pos; t.rotation_degrees = Vector3(0, yaw_deg, 0)
	parent.add_child(t)
	_add_box_mesh(t, Vector3(0.10, 2.2, 0.10), Vector3(0, 1.1, -1.6), Vector3.ZERO, mat_w)
	_add_box_mesh(t, Vector3(0.10, 2.2, 0.10), Vector3(0, 1.1, 1.6), Vector3.ZERO, mat_w)
	_add_box_mesh(t, Vector3(0.08, 0.08, 3.4), Vector3(0, 2.15, 0), Vector3.ZERO, mat_w)
	# Sloped canvas panels
	_add_box_mesh(t, Vector3(2.35, 0.08, 3.3), Vector3(-0.92, 1.15, 0), Vector3(0, 0, 48), mat_c)
	_add_box_mesh(t, Vector3(2.35, 0.08, 3.3), Vector3(0.92, 1.15, 0), Vector3(0, 0, -48), mat_c)

func _spawn_abandoned_jeep(parent: Node3D) -> void:
	var vfiles: Array[String] = AssetScanner.find_files("res://assets_drop/vehicles", ["glb", "gltf", "fbx"], [], true)
	for vf in vfiles:
		var res: Resource = load(vf)
		if res is PackedScene:
			var inst: Node3D = (res as PackedScene).instantiate() as Node3D
			if inst != null:
				parent.add_child(inst)
				var aabb: AABB = _calc_node_aabb(inst)
				var md: float = maxf(maxf(aabb.size.x, aabb.size.y), maxf(aabb.size.z, 0.01))
				var sc: float = 4.6 / md
				inst.scale = Vector3.ONE * sc
				inst.position = Vector3(-aabb.get_center().x * sc, -aabb.position.y * sc, -aabb.get_center().z * sc)
				return
	# Fallback rusty 4x4 jeep
	var mat_j := _mk_mat(Color(0.46, 0.36, 0.24), 0.78, 0.25)
	var mat_t := _mk_mat(Color(0.12, 0.12, 0.12), 0.92)
	var mat_g := _mk_mat(Color(0.14, 0.20, 0.22), 0.22, 0.20)
	_add_box_mesh(parent, Vector3(2.0, 0.78, 4.3), Vector3(0, 0.85, 0), Vector3.ZERO, mat_j)
	_add_box_mesh(parent, Vector3(1.85, 0.75, 2.2), Vector3(0, 1.55, 0.3), Vector3.ZERO, mat_g)
	for wx in [-1.05, 1.05]:
		for wz in [-1.35, 1.35]:
			var wh := MeshInstance3D.new()
			var cm := CylinderMesh.new(); cm.top_radius = 0.44; cm.bottom_radius = 0.44; cm.height = 0.30
			wh.mesh = cm; wh.material_override = mat_t
			wh.position = Vector3(wx, 0.44, wz); wh.rotation_degrees = Vector3(0, 0, 90)
			parent.add_child(wh)

func _add_smoke_and_embers(parent: Node3D, pos: Vector3) -> void:
	# Rising dark crash smoke
	var smoke := GPUParticles3D.new()
	smoke.position = pos
	smoke.amount = 36
	smoke.lifetime = 3.6
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.25, 1.0, 0.1)
	pm.spread = 22.0
	pm.initial_velocity_min = 1.6
	pm.initial_velocity_max = 3.2
	pm.gravity = Vector3(0.4, 0.25, 0.1)
	pm.scale_min = 0.5
	pm.scale_max = 2.1
	pm.color = Color(0.14, 0.13, 0.12, 0.52)
	smoke.process_material = pm
	var qm := QuadMesh.new(); qm.size = Vector2(1.2, 1.2)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smat.albedo_color = Color(0.16, 0.15, 0.14, 0.45)
	qm.material = smat
	smoke.draw_pass_1 = qm
	parent.add_child(smoke)

	# Flickering orange engine firelight
	var fl := OmniLight3D.new()
	fl.position = pos + Vector3(0.0, 0.4, 0.0)
	fl.light_color = Color(1.0, 0.42, 0.12)
	fl.light_energy = 2.2
	fl.omni_range = 11.0
	parent.add_child(fl)
	_fire_lights.append({"light": fl, "energy": 2.2, "phase": 0.0})

	var fire := _create_fire_particles(parent, pos)
	fire.emitting = true

func _create_fire_particles(parent: Node3D, pos: Vector3) -> GPUParticles3D:
	var fp := GPUParticles3D.new()
	fp.position = pos
	fp.amount = 28
	fp.lifetime = 0.95
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.28
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 20.0
	pm.initial_velocity_min = 1.1
	pm.initial_velocity_max = 2.3
	pm.gravity = Vector3(0.0, 0.4, 0.0)
	pm.scale_min = 0.16
	pm.scale_max = 0.42
	pm.color = Color(1.0, 0.52, 0.12, 0.92)
	fp.process_material = pm
	var qm := QuadMesh.new(); qm.size = Vector2(0.45, 0.45)
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fmat.albedo_color = Color(1.0, 0.56, 0.16, 0.85)
	qm.material = fmat
	fp.draw_pass_1 = qm
	parent.add_child(fp)
	return fp

func _build_medkit_prop(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new(); n.position = pos; parent.add_child(n)
	_add_box_mesh(n, Vector3(0.44, 0.22, 0.34), Vector3.ZERO, Vector3(0, 16, 0), _mk_mat(Color(0.88, 0.90, 0.92), 0.55))
	_add_box_mesh(n, Vector3(0.18, 0.03, 0.06), Vector3(0, 0.12, 0), Vector3(0, 16, 0), _mk_mat(Color(0.85, 0.12, 0.12), 0.5))
	_add_box_mesh(n, Vector3(0.06, 0.03, 0.18), Vector3(0, 0.12, 0), Vector3(0, 16, 0), _mk_mat(Color(0.85, 0.12, 0.12), 0.5))
	return n

func _build_ammo_box_prop(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new(); n.position = pos; parent.add_child(n)
	_add_box_mesh(n, Vector3(0.36, 0.24, 0.22), Vector3.ZERO, Vector3(0, -22, 0), _mk_mat(Color(0.24, 0.30, 0.18), 0.72, 0.25))
	_add_box_mesh(n, Vector3(0.32, 0.05, 0.18), Vector3(0, 0.13, 0), Vector3(0, -22, 0), _mk_mat(Color(0.88, 0.68, 0.20), 0.45, 0.6))
	return n

func _build_note_prop(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new(); n.position = pos; parent.add_child(n)
	var m := _mk_mat(Color(0.92, 0.85, 0.68), 0.90)
	m.emission_enabled = true; m.emission = Color(0.22, 0.18, 0.10)
	_add_box_mesh(n, Vector3(0.32, 0.03, 0.42), Vector3.ZERO, Vector3(0, 28, 0), m)
	return n

func _build_shotgun_pickup_prop(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new(); n.position = pos; parent.add_child(n)
	_add_box_mesh(n, Vector3(0.10, 0.10, 0.85), Vector3.ZERO, Vector3(0, 32, 0), _mk_mat(Color(0.18, 0.19, 0.21), 0.45, 0.7))
	_add_box_mesh(n, Vector3(0.11, 0.13, 0.34), Vector3(0.14, -0.02, 0.22), Vector3(0, 32, 0), _mk_mat(Color(0.36, 0.22, 0.12), 0.82))
	_add_interactable_marker(n, Vector3(0, 0.22, 0), Color(0.98, 0.78, 0.28))
	return n

func _add_interactable_marker(parent: Node3D, pos: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.09; sm.height = 0.18
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	mi.mesh = sm; mi.material_override = m; mi.position = pos
	parent.add_child(mi)

func _add_box_mesh(parent: Node3D, sz: Vector3, pos: Vector3, rot_deg: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	mi.mesh = bm; mi.material_override = mat
	mi.position = pos; mi.rotation_degrees = rot_deg
	parent.add_child(mi)

func _mk_mat(col: Color, rough: float = 0.85, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col; m.roughness = rough; m.metallic = metal
	return m

func _calc_node_aabb(node: Node) -> AABB:
	var result := AABB()
	var has_any: bool = false
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			var a: AABB = mi.get_aabb()
			if not has_any:
				result = a; has_any = true
			else:
				result = result.merge(a)
		for ch in cur.get_children():
			stack.append(ch)
	return result if has_any else AABB(Vector3(-1, 0, -1), Vector3(2, 2, 2))

func get_campfire_world_pos() -> Vector3:
	return Vector3(POS_CAMP.x, get_height(POS_CAMP.x, POS_CAMP.y), POS_CAMP.y)

func is_near_lit_campfire(world_pos: Vector3, radius: float = 10.5) -> bool:
	if not campfire_lit:
		return false
	return Vector2(world_pos.x, world_pos.z).distance_to(POS_CAMP) <= radius

func _build_risky_survival_supplies() -> void:
	# Strategic ammo & medkit caches along hunting territories to reward bold exploration!
	var caches: Array[Dictionary] = [
		{"id": "loot_mid_ammo", "type": "ammo", "pos": Vector2(28.0, -24.0), "weapon": "pistol", "amount": 6, "title": "ذخيرة ريفولفر", "prompt": "التقاط ذخيرة ريفولفر (+6 رصاصات)"},
		{"id": "loot_camp_sg_ammo", "type": "ammo", "pos": Vector2(44.0, -66.0), "weapon": "shotgun", "amount": 6, "title": "طلقات شوتقن", "prompt": "التقاط طلقات شوتقن (+6 طلقات)"},
		{"id": "loot_camp_medkit", "type": "medkit", "pos": Vector2(56.5, -52.5), "heal": 50.0, "title": "ضمادات بعثة 1974", "prompt": "التقاط ضمادات (+50 صحة)"},
		{"id": "loot_pass_sg_ammo", "type": "ammo", "pos": Vector2(-10.0, -104.0), "weapon": "shotgun", "amount": 8, "title": "صندوق شوتقن قديم", "prompt": "التقاط طلقات شوتقن (+8 طلقات)"},
		{"id": "loot_pass_medkit", "type": "medkit", "pos": Vector2(-24.0, -105.0), "heal": 60.0, "title": "حقيبة إسعافات طارئة", "prompt": "التقاط حقيبة إسعافات (+60 صحة)"}
	]
	for c in caches:
		var p2: Vector2 = c["pos"] as Vector2
		var py: float = get_height(p2.x, p2.y)
		var wpos := Vector3(p2.x, py + 0.25, p2.y)
		var prop: Node3D = _build_medkit_prop(self, Vector3(p2.x, py + 0.18, p2.y)) if str(c["type"]) == "medkit" else _build_ammo_box_prop(self, Vector3(p2.x, py + 0.18, p2.y))
		var d: Dictionary = {"heal": c.get("heal", 45.0)} if str(c["type"]) == "medkit" else {"weapon": c.get("weapon", "pistol"), "amount": c.get("amount", 6)}
		interactables.append({
			"id": c["id"],
			"type": c["type"],
			"title": c["title"],
			"prompt": c["prompt"],
			"pos": wpos,
			"radius": 2.5,
			"node": prop,
			"consumed": false,
			"data": d
		})

func _build_vehicle_repair_parts() -> void:
	# 1. Red Fuel Canister (جالون البنزين) at West Ravine Cargo Wreck
	var fy: float = get_height(POS_FUEL_CACHE.x, POS_FUEL_CACHE.y)
	var froot := Node3D.new()
	froot.position = Vector3(POS_FUEL_CACHE.x, fy, POS_FUEL_CACHE.y)
	add_child(froot)
	# Old rusted supply barrel + beacon glow so player spots it from afar
	_add_box_mesh(froot, Vector3(0.85, 0.72, 0.85), Vector3(-1.3, 0.36, -0.5), Vector3(0, 22, 0), _mk_mat(Color(0.32, 0.24, 0.18), 0.86))
	var can := Node3D.new(); can.position = Vector3(0.0, 0.26, 0.0); froot.add_child(can)
	_add_box_mesh(can, Vector3(0.28, 0.48, 0.38), Vector3.ZERO, Vector3(0, 18, 0), _mk_mat(Color(0.78, 0.12, 0.10), 0.50, 0.25))
	_add_box_mesh(can, Vector3(0.10, 0.14, 0.18), Vector3(0.0, 0.28, 0.06), Vector3(0, 18, 0), _mk_mat(Color(0.16, 0.16, 0.16), 0.7))
	_add_interactable_marker(can, Vector3(0.0, 0.56, 0.0), Color(1.0, 0.34, 0.20))

	interactables.append({
		"id": "part_fuel_canister",
		"type": "fuel",
		"title": "جالون بنزين (20 لتر)",
		"prompt": "التقاط جالون البنزين لسيارة البعثة",
		"pos": Vector3(POS_FUEL_CACHE.x, fy + 0.45, POS_FUEL_CACHE.y),
		"radius": 2.8,
		"node": can,
		"consumed": false,
		"data": {}
	})

	# 2. 12V Expedition Car Battery (بطارية السيارة) at the Collapsed North Pass!
	var bpos2: Vector2 = POS_NORTH_PASS + Vector2(-4.4, 2.2)
	var by: float = get_height(bpos2.x, bpos2.y)
	var broot := Node3D.new()
	broot.position = Vector3(bpos2.x, by, bpos2.y)
	add_child(broot)
	var bat := Node3D.new(); bat.position = Vector3(0.0, 0.20, 0.0); broot.add_child(bat)
	_add_box_mesh(bat, Vector3(0.42, 0.30, 0.28), Vector3.ZERO, Vector3(0, -14, 0), _mk_mat(Color(0.14, 0.15, 0.18), 0.60, 0.20))
	_add_box_mesh(bat, Vector3(0.08, 0.08, 0.08), Vector3(-0.12, 0.18, 0.0), Vector3.ZERO, _mk_mat(Color(0.86, 0.14, 0.12), 0.4))
	_add_box_mesh(bat, Vector3(0.08, 0.08, 0.08), Vector3(0.12, 0.18, 0.0), Vector3.ZERO, _mk_mat(Color(0.20, 0.52, 0.90), 0.4))
	_add_interactable_marker(bat, Vector3(0.0, 0.48, 0.0), Color(0.32, 0.78, 1.0))

	interactables.append({
		"id": "part_car_battery",
		"type": "battery",
		"title": "بطارية سيارة 12V سليمة",
		"prompt": "التقاط البطارية 12V لسيارة البعثة",
		"pos": Vector3(bpos2.x, by + 0.42, bpos2.y),
		"radius": 2.8,
		"node": bat,
		"consumed": false,
		"data": {}
	})

func _build_east_cliff_escape() -> void:
	# Dramatic East Cliff Escape Gate — wooden expedition barricade + green signal flare!
	var ey: float = get_height(POS_EAST_CLIFF.x, POS_EAST_CLIFF.y)
	var root := Node3D.new()
	root.name = "EastCliffEscape"
	root.position = Vector3(POS_EAST_CLIFF.x, ey, POS_EAST_CLIFF.y)
	add_child(root)

	var mat_post := _mk_mat(Color(0.30, 0.22, 0.14), 0.88)
	var mat_warn := _mk_mat(Color(0.84, 0.62, 0.14), 0.72)

	# Heavy timber gate frame framing the canyon exit
	_add_box_mesh(root, Vector3(0.45, 5.2, 0.45), Vector3(0.0, 2.6, -4.4), Vector3.ZERO, mat_post)
	_add_box_mesh(root, Vector3(0.45, 5.2, 0.45), Vector3(0.0, 2.6, 4.4), Vector3.ZERO, mat_post)
	_add_box_mesh(root, Vector3(0.45, 0.55, 9.4), Vector3(0.0, 5.0, 0.0), Vector3.ZERO, mat_post)

	# Breakable Wooden Barricade (shatters when player rams through in the 4x4!)
	east_gate_node = Node3D.new()
	root.add_child(east_gate_node)
	for py in [0.95, 1.85, 2.75]:
		_add_box_mesh(east_gate_node, Vector3(0.22, 0.36, 8.6), Vector3(0.0, py, 0.0), Vector3(0, 0, randf_range(-3, 3)), mat_warn if py == 1.85 else mat_post)

	# Tall Glowing Emerald/Amber Escape Signal Pillar (visible across the valley once jeep is fixed!)
	east_gate_beacon = MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = 0.22; cm.bottom_radius = 0.42; cm.height = 38.0
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.albedo_color = Color(0.24, 0.92, 0.52, 0.38)
	east_gate_beacon.mesh = cm; east_gate_beacon.material_override = bmat
	east_gate_beacon.position = Vector3(1.5, 19.0, 0.0)
	east_gate_beacon.visible = false
	root.add_child(east_gate_beacon)

	var gl := OmniLight3D.new()
	gl.position = Vector3(-1.5, 2.4, 0.0)
	gl.light_color = Color(0.32, 0.96, 0.54)
	gl.light_energy = 2.6
	gl.omni_range = 14.0
	root.add_child(gl)

func set_east_beacon_active(active: bool) -> void:
	if east_gate_beacon != null:
		east_gate_beacon.visible = active

func shatter_east_barricade() -> void:
	if east_gate_broken:
		return
	east_gate_broken = true
	if east_gate_node != null and is_instance_valid(east_gate_node):
		east_gate_node.queue_free()

func spawn_creature_loot_drop(world_pos: Vector3, is_stalker: bool, active_weapon: String) -> void:
	# Drops a glowing harvestable carcass/supply bundle right where the slain creature fell!
	var py: float = get_height(world_pos.x, world_pos.z)
	var p := Vector3(world_pos.x, py + 0.22, world_pos.z)
	var holder := Node3D.new()
	holder.position = p
	add_child(holder)

	# Visual meat + salvaged expedition ammo bundle
	var mat_meat := _mk_mat(Color(0.58, 0.14, 0.12), 0.65)
	var mat_pouch := _mk_mat(Color(0.30, 0.26, 0.18), 0.85)
	_add_box_mesh(holder, Vector3(0.42, 0.18, 0.30), Vector3(-0.10, 0.08, 0.0), Vector3(0, 22, 0), mat_meat)
	_add_box_mesh(holder, Vector3(0.28, 0.16, 0.22), Vector3(0.20, 0.08, 0.08), Vector3(0, -18, 0), mat_pouch)
	_add_interactable_marker(holder, Vector3(0.0, 0.52, 0.0), Color(1.0, 0.82, 0.24))

	var ammo_type: String = "shotgun" if active_weapon == "shotgun" else "pistol"
	var ammo_amt: int = 6 if is_stalker else (3 if ammo_type == "shotgun" else 4)
	var meat_amt: int = 2 if is_stalker else 1
	var med_amt: int = 1 if is_stalker else 0

	var prompt_txt: String = "غنائم المفترس (+%d لحم بري، +%d ذخيرة، +1 إسعافات)" % [meat_amt, ammo_amt] if is_stalker else "تفتيش الذئب (+1 لحم بري + %d ذخيرة مسترجعة)" % ammo_amt

	interactables.append({
		"id": "creature_loot_%d" % Time.get_ticks_msec(),
		"type": "creature_loot",
		"title": "غنائم الصيد",
		"prompt": prompt_txt,
		"pos": p,
		"radius": 2.9,
		"node": holder,
		"consumed": false,
		"data": {
			"meat": meat_amt,
			"ammo_weapon": ammo_type,
			"ammo_amount": ammo_amt,
			"medkit": med_amt,
			"is_stalker": is_stalker
		}
	})
