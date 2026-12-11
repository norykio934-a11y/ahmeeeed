extends Node3D
class_name RiftVehicle

# ==================== THE RIFT (الهُوّة) — 1974 EXPEDITION 4x4 JEEP ====================
# - Starts broken at the 1974 Camp (requires Fuel Canister + 12V Battery)
# - Smooth off-road physics with terrain pitch/roll tilt, tire dust & engine audio
# - Twin bright SpotLight3D Headlights [F] that cut night fog & dazzle Death Forest!
# - Safe mobile shelter: park & press [V] to sleep inside the locked 4x4 anywhere in the canyon!

var has_fuel_installed: bool = false
var has_battery_installed: bool = false
var is_occupied: bool = false
var headlights_on: bool = true
var fuel_percent: float = 100.0

var speed: float = 0.0
var max_forward_speed: float = 17.5
var max_reverse_speed: float = -6.8
var steer_angle: float = 0.0
var yaw: float = -0.90 # radians

var _model_root: Node3D
var _orient_pivot: Node3D
var _fit_pivot: Node3D
var _hl_left: SpotLight3D
var _hl_right: SpotLight3D
var _tail_mat: StandardMaterial3D
var _dust_particles: GPUParticles3D
var _world: RiftWorldCh1
var _sound: SoundEngine

var _cam_current_pos: Vector3 = Vector3.ZERO
var _cam_look_yaw_offset: float = 0.0
var _horn_cd: float = 0.0

func setup(world: RiftWorldCh1, sound: SoundEngine, spawn_pos: Vector3, start_yaw_deg: float = -52.0) -> void:
	_world = world
	_sound = sound
	yaw = deg_to_rad(start_yaw_deg)
	var gy: float = RiftWorldCh1.get_height(spawn_pos.x, spawn_pos.z)
	global_position = Vector3(spawn_pos.x, gy, spawn_pos.z)
	rotation.y = yaw

	_model_root = Node3D.new()
	add_child(_model_root)
	_orient_pivot = Node3D.new()
	_model_root.add_child(_orient_pivot)
	_fit_pivot = Node3D.new()
	_orient_pivot.add_child(_fit_pivot)

	_load_jeep_model()
	_setup_lights_and_dust()
	_cam_current_pos = global_position + Vector3(0.0, 3.2, 7.0)

func is_repaired() -> bool:
	return has_fuel_installed and has_battery_installed

func get_status_prompt(player_has_fuel: bool, player_has_battery: bool) -> String:
	if is_repaired():
		return "قيادة سيارة البعثة 4x4"
	if player_has_fuel and not has_fuel_installed:
		return "تعبئة جالون البنزين في السيارة"
	if player_has_battery and not has_battery_installed:
		return "تركيب البطارية 12V في السيارة"
	if has_fuel_installed and not has_battery_installed:
		return "السيارة تحتاج: بطارية 12V (عند الممر الشمالي)"
	if has_battery_installed and not has_fuel_installed:
		return "السيارة تحتاج: جالون بنزين (غرب المخيم)"
	return "فحص السيارة — تحتاج بنزين + بطارية 12V"

func toggle_headlights() -> void:
	headlights_on = not headlights_on
	if _hl_left != null: _hl_left.visible = headlights_on and is_repaired()
	if _hl_right != null: _hl_right.visible = headlights_on and is_repaired()
	if _sound != null: _sound.play_flashlight_click()

func honk_horn() -> void:
	if _horn_cd > 0.0:
		return
	_horn_cd = 0.85
	if _sound != null:
		_sound.play_horn()

func enter_vehicle() -> void:
	is_occupied = true
	headlights_on = true
	_update_lights_visibility()
	_cam_look_yaw_offset = 0.0
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	_cam_current_pos = global_position - fwd * 6.8 + Vector3(0.0, 3.1, 0.0)

func exit_vehicle() -> Vector3:
	is_occupied = false
	speed = 0.0
	if _sound != null:
		_sound.update_vehicle_engine(false, 0.0, false)
	if _dust_particles != null:
		_dust_particles.emitting = false
	# Place player safely to the left side of the 4x4
	var left_dir := Vector3(cos(yaw), 0.0, -sin(yaw))
	var exit_p: Vector3 = global_position + left_dir * 2.55
	exit_p.y = RiftWorldCh1.get_height(exit_p.x, exit_p.z)
	return exit_p

func get_forward_dir() -> Vector3:
	return Vector3(sin(yaw), 0.0, cos(yaw)).normalized()

func get_speed_kmh() -> int:
	return int(round(absf(speed) * 4.8))

func add_cam_orbit(dx: float) -> void:
	_cam_look_yaw_offset = clampf(_cam_look_yaw_offset - dx * 0.004, -1.6, 1.6)

func update_driving(delta: float, throttle: float, steer_input: float, boost: bool, cam: Camera3D) -> void:
	if _horn_cd > 0.0:
		_horn_cd = maxf(0.0, _horn_cd - delta)

	_update_lights_visibility()

	if not is_occupied:
		# Coast gently to a halt if unmanned
		speed = lerpf(speed, 0.0, minf(1.0, delta * 5.0))
		if _dust_particles != null: _dust_particles.emitting = false
		return

	# Acceleration & braking
	var top_spd: float = max_forward_speed * (1.28 if boost else 1.0)
	if fuel_percent <= 0.1:
		top_spd = 3.2 # Limp-home crawl so player is never soft-locked!

	if throttle > 0.05:
		speed = minf(top_spd, speed + throttle * (12.5 if boost else 8.8) * delta)
	elif throttle < -0.05:
		if speed > 0.8:
			speed = maxf(0.0, speed + throttle * 18.0 * delta) # Strong brakes
		else:
			speed = maxf(max_reverse_speed, speed + throttle * 7.2 * delta)
	else:
		speed = lerpf(speed, 0.0, minf(1.0, delta * 2.6))

	# Gentle realistic fuel consumption
	if absf(speed) > 0.6:
		fuel_percent = maxf(0.0, fuel_percent - delta * (0.22 if boost else 0.12))

	# Steering scales naturally with speed (reverses steering when backing up)
	steer_angle = lerpf(steer_angle, -steer_input, minf(1.0, delta * 8.5))
	var turn_factor: float = clampf(absf(speed) / 4.2, 0.0, 1.0) * (1.0 if speed >= 0.0 else -1.0)
	yaw += steer_angle * 1.95 * turn_factor * delta

	var fwd: Vector3 = get_forward_dir()
	var nx: float = global_position.x + fwd.x * speed * delta
	var nz: float = global_position.z + fwd.z * speed * delta

	# Keep 4x4 inside canyon cliffs (allows driving through carved East Cliff escape corridor!)
	var next_h: float = RiftWorldCh1.get_height(nx, nz)
	var cur_h: float = RiftWorldCh1.get_height(global_position.x, global_position.z)
	var slope: float = (next_h - cur_h) / maxf(absf(speed) * delta, 0.1)
	if next_h > 13.0 and slope > 0.62:
		speed *= -0.25
		nx = global_position.x
		nz = global_position.z

	# Slide smoothly past crash site, tents & big rocks
	if _world != null:
		var p2 := Vector2(nx, nz)
		for ob in _world.obstacle_colliders:
			var op: Vector2 = ob["pos"] as Vector2
			var rad: float = float(ob["r"]) + 1.55
			var diff: Vector2 = p2 - op
			var d: float = diff.length()
			if d < rad and d > 0.001:
				p2 = op + diff.normalized() * rad
				speed *= 0.65
		nx = p2.x; nz = p2.y

	var gy: float = RiftWorldCh1.get_height(nx, nz)
	global_position = Vector3(nx, lerpf(global_position.y, gy, minf(1.0, delta * 14.0)), nz)

	# Terrain-aligned pitch & roll suspension tilt!
	var h_fwd: float = RiftWorldCh1.get_height(nx + fwd.x * 1.6, nz + fwd.z * 1.6)
	var h_back: float = RiftWorldCh1.get_height(nx - fwd.x * 1.6, nz - fwd.z * 1.6)
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var h_r: float = RiftWorldCh1.get_height(nx + right.x * 1.1, nz + right.z * 1.1)
	var h_l: float = RiftWorldCh1.get_height(nx - right.x * 1.1, nz - right.z * 1.1)
	var pitch_ang: float = clampf(atan2(h_back - h_fwd, 3.2), -0.32, 0.32)
	var roll_ang: float = clampf(atan2(h_l - h_r, 2.2) + steer_angle * clampf(speed / 16.0, -0.1, 0.1), -0.28, 0.28)

	rotation.y = yaw
	_model_root.rotation.x = lerpf(_model_root.rotation.x, pitch_ang, minf(1.0, delta * 9.0))
	_model_root.rotation.z = lerpf(_model_root.rotation.z, roll_ang, minf(1.0, delta * 9.0))

	# Tire dust & Engine audio
	if _dust_particles != null:
		_dust_particles.emitting = absf(speed) > 2.2
	if _sound != null:
		_sound.update_vehicle_engine(true, absf(speed), boost and speed > 4.0)

	# Brake lights glow brighter when reversing/braking
	if _tail_mat != null:
		_tail_mat.emission_energy_multiplier = 3.2 if throttle < -0.1 else 0.9

	# Smooth Cinematic Chase Camera
	if cam != null:
		if absf(speed) > 1.5:
			_cam_look_yaw_offset = lerpf(_cam_look_yaw_offset, 0.0, minf(1.0, delta * 2.4))
		var cam_yaw_total: float = yaw + _cam_look_yaw_offset
		var c_fwd := Vector3(sin(cam_yaw_total), 0.0, cos(cam_yaw_total))
		var dist_b: float = lerpf(6.5, 8.2, clampf(absf(speed) / 16.0, 0.0, 1.0))
		var desired_c: Vector3 = global_position - c_fwd * dist_b + Vector3(0.0, 3.05, 0.0)
		var min_cy: float = RiftWorldCh1.get_height(desired_c.x, desired_c.z) + 0.85
		if desired_c.y < min_cy: desired_c.y = min_cy
		_cam_current_pos = _cam_current_pos.lerp(desired_c, minf(1.0, delta * 9.5))
		cam.global_position = _cam_current_pos
		cam.look_at(global_position + c_fwd * 4.5 + Vector3(0.0, 1.35, 0.0), Vector3.UP)
		cam.fov = lerpf(cam.fov, 68.0 if (boost and speed > 8.0) else 60.0, minf(1.0, delta * 6.0))

func is_point_in_headlight_beam(world_pt: Vector3) -> bool:
	if not (headlights_on and is_repaired()):
		return false
	var to_p: Vector3 = world_pt - global_position
	var d: float = to_p.length()
	if d > 28.0 or d < 1.0:
		return false
	var dir_xz := Vector3(to_p.x, 0.0, to_p.z).normalized()
	return get_forward_dir().dot(dir_xz) > 0.78

func _update_lights_visibility() -> void:
	var on_now: bool = headlights_on and is_repaired()
	if _hl_left != null: _hl_left.visible = on_now
	if _hl_right != null: _hl_right.visible = on_now

func _setup_lights_and_dust() -> void:
	# Dual Bright Off-Road Headlights (+Z forward in local space!)
	_hl_left = _mk_headlight(Vector3(-0.78, 1.02, 2.08))
	_hl_right = _mk_headlight(Vector3(0.78, 1.02, 2.08))
	_model_root.add_child(_hl_left)
	_model_root.add_child(_hl_right)

	# Glowing Red Tail Lights
	_tail_mat = StandardMaterial3D.new()
	_tail_mat.albedo_color = Color(0.85, 0.12, 0.08)
	_tail_mat.emission_enabled = true
	_tail_mat.emission = Color(1.0, 0.14, 0.08)
	_tail_mat.emission_energy_multiplier = 0.8
	for tx in [-0.76, 0.76]:
		var tl := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(0.28, 0.14, 0.06)
		tl.mesh = bm; tl.material_override = _tail_mat
		tl.position = Vector3(tx, 0.96, -2.14)
		_model_root.add_child(tl)

	# Tire Dust Trail Particles
	_dust_particles = GPUParticles3D.new()
	_dust_particles.position = Vector3(0.0, 0.35, -2.1)
	_dust_particles.amount = 42
	_dust_particles.lifetime = 1.15
	_dust_particles.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.95, 0.12, 0.25)
	pm.direction = Vector3(0.0, 0.55, -1.0)
	pm.spread = 28.0
	pm.initial_velocity_min = 1.4
	pm.initial_velocity_max = 3.2
	pm.gravity = Vector3(0.0, 0.35, 0.0)
	pm.scale_min = 0.45
	pm.scale_max = 1.45
	pm.color = Color(0.84, 0.68, 0.48, 0.44)
	_dust_particles.process_material = pm
	var qm := QuadMesh.new(); qm.size = Vector2(0.85, 0.85)
	var dmat := StandardMaterial3D.new()
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dmat.albedo_color = Color(0.86, 0.70, 0.50, 0.42)
	qm.material = dmat
	_dust_particles.draw_pass_1 = qm
	_model_root.add_child(_dust_particles)

func _mk_headlight(pos: Vector3) -> SpotLight3D:
	var sl := SpotLight3D.new()
	sl.position = pos
	# SpotLight3D shines along local -Z, so rotate 180 deg around Y to shine along +Z!
	sl.rotation_degrees = Vector3(-6.0, 180.0, 0.0)
	sl.light_color = Color(1.0, 0.94, 0.80)
	sl.light_energy = 7.2
	sl.spot_range = 48.0
	sl.spot_angle = 34.0
	sl.spot_attenuation = 1.15
	sl.shadow_enabled = false
	sl.visible = false
	return sl

func _load_jeep_model() -> void:
	var vfiles: Array[String] = AssetScanner.find_files("res://assets_drop/vehicles", ["glb", "gltf", "fbx"], [], true)
	for vf in vfiles:
		var res: Resource = load(vf)
		if res is PackedScene:
			var inst: Node3D = (res as PackedScene).instantiate() as Node3D
			if inst != null:
				_fit_pivot.add_child(inst)
				_disable_culling_recursive(inst)
				var aabb: AABB = _calc_transformed_aabb(inst, Transform3D.IDENTITY)
				var md: float = maxf(maxf(aabb.size.x, aabb.size.y), maxf(aabb.size.z, 0.01))
				var sc: float = 4.55 / md
				_fit_pivot.scale = Vector3.ONE * sc
				var c: Vector3 = aabb.get_center()
				_fit_pivot.position = Vector3(-c.x * sc, -aabb.position.y * sc, -c.z * sc)
				# Auto-orient vehicle so its longest axis aligns with +Z!
				if aabb.size.x > aabb.size.z * 1.12:
					_orient_pivot.rotation.y = -PI * 0.5
				return

	# Detailed Fallback Expedition 4x4 Jeep (+Z forward)
	var mat_body := _mk_mat(Color(0.48, 0.36, 0.24), 0.72, 0.28)
	var mat_trim := _mk_mat(Color(0.20, 0.20, 0.21), 0.65, 0.45)
	var mat_tire := _mk_mat(Color(0.11, 0.11, 0.11), 0.92)
	var mat_glass := _mk_mat(Color(0.12, 0.18, 0.22), 0.18, 0.25)
	var mat_lamp := StandardMaterial3D.new()
	mat_lamp.albedo_color = Color(1.0, 0.95, 0.80)
	mat_lamp.emission_enabled = true; mat_lamp.emission = Color(1.0, 0.90, 0.65)

	_add_box(_fit_pivot, Vector3(2.02, 0.74, 4.35), Vector3(0, 0.86, 0), Vector3.ZERO, mat_body)
	_add_box(_fit_pivot, Vector3(1.88, 0.76, 2.25), Vector3(0, 1.56, -0.25), Vector3.ZERO, mat_glass)
	_add_box(_fit_pivot, Vector3(1.94, 0.10, 2.32), Vector3(0, 1.96, -0.25), Vector3.ZERO, mat_body)
	_add_box(_fit_pivot, Vector3(2.12, 0.24, 0.22), Vector3(0, 0.62, 2.22), Vector3.ZERO, mat_trim)
	_add_box(_fit_pivot, Vector3(0.32, 0.20, 0.08), Vector3(-0.74, 0.98, 2.18), Vector3.ZERO, mat_lamp)
	_add_box(_fit_pivot, Vector3(0.32, 0.20, 0.08), Vector3(0.74, 0.98, 2.18), Vector3.ZERO, mat_lamp)
	for wx in [-1.05, 1.05]:
		for wz in [-1.38, 1.38]:
			var wh := MeshInstance3D.new()
			var cm := CylinderMesh.new(); cm.top_radius = 0.46; cm.bottom_radius = 0.46; cm.height = 0.32
			wh.mesh = cm; wh.material_override = mat_tire
			wh.position = Vector3(wx, 0.46, wz); wh.rotation_degrees = Vector3(0, 0, 90)
			_fit_pivot.add_child(wh)

func _disable_culling_recursive(root: Node) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			(cur as MeshInstance3D).extra_cull_margin = 16.0
		elif cur is Camera3D or cur is Light3D:
			cur.queue_free(); continue
		for ch in cur.get_children():
			stack.append(ch)

func _add_box(p: Node3D, sz: Vector3, pos: Vector3, rot: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	mi.mesh = bm; mi.material_override = mat
	mi.position = pos; mi.rotation_degrees = rot
	p.add_child(mi)

func _mk_mat(col: Color, rough: float, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = col; m.roughness = rough; m.metallic = metal; return m

func _calc_transformed_aabb(node: Node, parent_xf: Transform3D) -> AABB:
	var cur_xf: Transform3D = parent_xf
	if node is Node3D: cur_xf = parent_xf * (node as Node3D).transform
	var result := AABB()
	var has_any: bool = false
	if node is MeshInstance3D:
		var a: AABB = (node as MeshInstance3D).get_aabb()
		if a.size.length() > 0.0001:
			result = cur_xf * a; has_any = true
	for ch in node.get_children():
		var ca: AABB = _calc_transformed_aabb(ch, cur_xf)
		if ca.size.length() > 0.0001:
			result = ca if not has_any else result.merge(ca)
			has_any = true
	return result if has_any else AABB(Vector3(-1, 0, -2), Vector3(2, 1.8, 4))
