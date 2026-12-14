extends Node3D
class_name RiftMainMenu

# ==================== THE RIFT PROTOCOL — AAA CINEMATIC 3D MAIN MENU ====================
# - Real sculpted desert canyon dunes at blood-orange twilight (loads user's goegap_2k.hdr if present!)
# - Real 4x4 Expedition Vehicle (from assets_drop/vehicles) with twin glowing headlights cutting the dusk mist
# - Flickering campfire embers, rising smoke plume & drifting desert dust particles
# - Sleek right-aligned AAA asymmetric translucent menu (leaves the 3D scene wide open!)

var _sound: SoundEngine
var _camera: Camera3D
var _fire_light: OmniLight3D
var _cam_base_pos: Vector3 = Vector3(-6.8, 2.35, 9.2)
var _cam_look_pos: Vector3 = Vector3(1.8, 1.35, -3.2)
var _cam_t: float = 0.0

var _font: Font
var _main_panel: PanelContainer
var _layers_panel: PanelContainer
var _btn_sound: Button
var _fade_rect: ColorRect
var _glitch_bars: Array[ColorRect] = []
var _glitch_container: Control
var _glitch_t: float = 5.0
var _glitch_strength: float = 0.0
var _transitioning: bool = false

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if get_viewport() != null:
		get_viewport().scaling_3d_scale = 1.0

	_sound = SoundEngine.new()
	add_child(_sound)
	_sound.update_wind_audio("desert")

	var fonts: Array[String] = AssetScanner.find_files("res://fonts", ["ttf", "otf"], [], true)
	if not fonts.is_empty():
		var res: Resource = load(fonts[0])
		if res is Font:
			_font = res as Font

	_build_cinematic_canyon_diorama()
	_build_aaa_menu_ui()
	_fade_in()

func _process(delta: float) -> void:
	_cam_t += delta
	if _camera != null:
		# Subtle handheld cinematic camera breathing (like The Last of Us / Red Dead title screen)
		var sway_x: float = sin(_cam_t * 0.22) * 1.15
		var sway_y: float = cos(_cam_t * 0.34) * 0.16
		_camera.position = _cam_base_pos + Vector3(sway_x, sway_y, cos(_cam_t * 0.18) * 0.45)
		_camera.look_at(_cam_look_pos + Vector3(sin(_cam_t * 0.15) * 0.35, 0.0, 0.0), Vector3.UP)

	if _fire_light != null:
		_fire_light.light_energy = 3.2 + sin(_cam_t * 14.0) * 0.55 + cos(_cam_t * 23.0) * 0.35

	_glitch_t -= delta
	if _glitch_t <= 0.0:
		_glitch_t = randf_range(6.5, 12.5)
		_glitch_strength = 0.42
		if _sound != null and not _sound.is_muted():
			_sound.play_glitch_sfx(false)

	if _glitch_strength > 0.0:
		_glitch_strength = maxf(0.0, _glitch_strength - delta * 2.2)
		_update_glitch_bars()
	elif _glitch_container != null and _glitch_container.visible:
		_glitch_container.visible = false

func _build_cinematic_canyon_diorama() -> void:
	# 1. Atmospheric Blood-Orange Twilight Sky + Volumetric-Feel Dust Haze
	var sky := Sky.new()
	var hdr_files: Array[String] = AssetScanner.find_files("res://assets_drop", ["hdr", "exr"], ["weapons", "vehicles", "creatures", "plane"], true)
	if not hdr_files.is_empty():
		var tex: Resource = load(hdr_files[0])
		if tex is Texture2D:
			var pmat := PanoramaSkyMaterial.new()
			pmat.panorama = tex as Texture2D
			pmat.energy_multiplier = 0.55
			sky.sky_material = pmat
	if sky.sky_material == null:
		var smat := ProceduralSkyMaterial.new()
		smat.sky_top_color = Color(0.04, 0.05, 0.10)
		smat.sky_horizon_color = Color(0.58, 0.24, 0.12)
		smat.ground_horizon_color = Color(0.28, 0.14, 0.09)
		smat.ground_bottom_color = Color(0.05, 0.04, 0.04)
		smat.sun_angle_max = 12.0
		smat.sun_curve = 0.12
		sky.sky_material = smat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.48
	env.glow_bloom = 0.14
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.018
	env.fog_light_color = Color(0.32, 0.16, 0.10)

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# Dramatic low rim-light sunset sun casting long moody highlights
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.52, 0.26)
	sun.light_energy = 1.45
	sun.rotation_degrees = Vector3(-11.0, -34.0, 0.0)
	sun.shadow_enabled = false
	add_child(sun)

	# 2. Sculpted Canyon Dunes & Dramatic Cliff Horizon (real terrain, zero cheap balls!)
	_build_diorama_terrain()

	# 3. Real 4x4 Expedition Jeep parked on the dune ridge with glowing Headlights!
	var jeep := RiftVehicle.new()
	add_child(jeep)
	jeep.setup(null, null, Vector3(-2.6, _diorama_h(-2.6, -2.8), -2.8), 28.0)
	jeep.has_fuel_installed = true
	jeep.has_battery_installed = true
	jeep.headlights_on = true
	jeep.global_position.y = _diorama_h(-2.6, -2.8)

	# 4. Flickering Expedition Campfire + Rising Embers & Smoke!
	_build_menu_campfire(Vector3(1.6, _diorama_h(1.6, 0.4), 0.4))

	# 5. Distant Ominous Canyon Signal Tower / Red Beacon in the mist
	_build_distant_beacon(Vector3(12.0, _diorama_h(12.0, -34.0), -34.0))

	# 6. Drifting Atmospheric Desert Dust Particles
	_build_menu_dust_particles()

	# 7. Cinematic Camera
	_camera = Camera3D.new()
	_camera.fov = 46.0
	_camera.near = 0.1
	_camera.far = 180.0
	_camera.position = _cam_base_pos
	add_child(_camera)
	_camera.make_current()

func _diorama_h(x: float, z: float) -> float:
	var base: float = sin(x * 0.09) * cos(z * 0.08) * 1.4 + sin(x * 0.22 + z * 0.14) * 0.25
	# Flatten center diorama clearing
	var d_mid: float = Vector2(x, z).length()
	var flat: float = 1.0 - clampf((d_mid - 7.0) / 10.0, 0.0, 1.0)
	var h: float = base * (1.0 - flat * 0.85)
	# Dramatic towering canyon cliffs framing the background horizon!
	if z < -18.0:
		var back_t: float = clampf((-18.0 - z) / 38.0, 0.0, 1.6)
		var ridge: float = absf(sin(x * 0.085 + 0.6)) * 11.0 + cos(x * 0.19) * 3.5
		h += pow(back_t, 1.55) * (10.0 + ridge)
	return h

func _build_diorama_terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var res: int = 56
	var half: float = 75.0
	var step: float = (half * 2.0) / float(res)
	var verts: Array[Vector3] = []
	verts.resize((res + 1) * (res + 1))

	for iz in range(res + 1):
		var z: float = -half + float(iz) * step
		for ix in range(res + 1):
			var x: float = -half + float(ix) * step
			verts[iz * (res + 1) + ix] = Vector3(x, _diorama_h(x, z), z)

	for iz in range(res):
		for ix in range(res):
			var i00: int = iz * (res + 1) + ix
			var i10: int = i00 + 1
			var i01: int = i00 + (res + 1)
			var i11: int = i01 + 1
			st.set_uv(Vector2(verts[i00].x, verts[i00].z) * 0.1); st.add_vertex(verts[i00])
			st.set_uv(Vector2(verts[i10].x, verts[i10].z) * 0.1); st.add_vertex(verts[i10])
			st.set_uv(Vector2(verts[i11].x, verts[i11].z) * 0.1); st.add_vertex(verts[i11])
			st.set_uv(Vector2(verts[i00].x, verts[i00].z) * 0.1); st.add_vertex(verts[i00])
			st.set_uv(Vector2(verts[i11].x, verts[i11].z) * 0.1); st.add_vertex(verts[i11])
			st.set_uv(Vector2(verts[i01].x, verts[i01].z) * 0.1); st.add_vertex(verts[i01])

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.42, 0.28, 0.18)
	mat.roughness = 0.92
	mi.material_override = mat
	add_child(mi)

func _build_menu_campfire(pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	add_child(root)

	var log_mat := StandardMaterial3D.new()
	log_mat.albedo_color = Color(0.14, 0.08, 0.05)
	log_mat.roughness = 0.95
	for a_deg in [0.0, 55.0, 115.0]:
		var lg := MeshInstance3D.new()
		var cm := CylinderMesh.new(); cm.top_radius = 0.08; cm.bottom_radius = 0.10; cm.height = 1.05
		lg.mesh = cm; lg.material_override = log_mat
		lg.position = Vector3(0.0, 0.10, 0.0)
		lg.rotation_degrees = Vector3(82.0, a_deg, 0.0)
		root.add_child(lg)

	# Glowing ember core
	var ember_mat := StandardMaterial3D.new()
	ember_mat.albedo_color = Color(1.0, 0.42, 0.10)
	ember_mat.emission_enabled = true
	ember_mat.emission = Color(1.0, 0.38, 0.08)
	ember_mat.emission_energy_multiplier = 3.2
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.24; sm.height = 0.22
	core.mesh = sm; core.material_override = ember_mat
	core.position = Vector3(0.0, 0.12, 0.0)
	root.add_child(core)

	_fire_light = OmniLight3D.new()
	_fire_light.position = Vector3(0.0, 0.65, 0.0)
	_fire_light.light_color = Color(1.0, 0.50, 0.18)
	_fire_light.light_energy = 3.5
	_fire_light.omni_range = 16.0
	root.add_child(_fire_light)

	# Rising glowing fire sparks
	var sparks := GPUParticles3D.new()
	sparks.position = Vector3(0.0, 0.22, 0.0)
	sparks.amount = 36
	sparks.lifetime = 2.2
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.28
	pm.direction = Vector3(0.2, 1.0, -0.1)
	pm.spread = 22.0
	pm.initial_velocity_min = 0.9
	pm.initial_velocity_max = 2.2
	pm.gravity = Vector3(0.25, 0.15, 0.0)
	pm.scale_min = 0.5
	pm.scale_max = 1.4
	sparks.process_material = pm
	var qm := QuadMesh.new(); qm.size = Vector2(0.08, 0.08)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smat.albedo_color = Color(1.0, 0.62, 0.20)
	qm.material = smat
	sparks.draw_pass_1 = qm
	root.add_child(sparks)

func _build_distant_beacon(pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color(0.10, 0.11, 0.13)
	tmat.roughness = 0.6
	tmat.metallic = 0.7
	var tower := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(0.7, 14.0, 0.7)
	tower.mesh = bm; tower.material_override = tmat; tower.position = Vector3(0, 7.0, 0)
	root.add_child(tower)
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.albedo_color = Color(1.0, 0.18, 0.14)
	var bulb := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.35; sm.height = 0.7
	bulb.mesh = sm; bulb.material_override = bmat; bulb.position = Vector3(0, 14.2, 0)
	root.add_child(bulb)

func _build_menu_dust_particles() -> void:
	var dust := GPUParticles3D.new()
	dust.position = Vector3(0.0, 2.5, 0.0)
	dust.amount = 48
	dust.lifetime = 4.2
	dust.visibility_aabb = AABB(Vector3(-25, -5, -25), Vector3(50, 14, 50))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(14.0, 3.0, 14.0)
	pm.direction = Vector3(1.0, 0.08, 0.2)
	pm.spread = 16.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 1.9
	pm.gravity = Vector3.ZERO
	dust.process_material = pm
	var qm := QuadMesh.new(); qm.size = Vector2(0.09, 0.09)
	var dmat := StandardMaterial3D.new()
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dmat.albedo_color = Color(0.95, 0.72, 0.48, 0.35)
	qm.material = dmat
	dust.draw_pass_1 = qm
	add_child(dust)

func _build_aaa_menu_ui() -> void:
	var cl := CanvasLayer.new()
	add_child(cl)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	cl.add_child(root)

	# Lightweight native RGB glitch bars (hidden until pulse!)
	_glitch_container = Control.new()
	_glitch_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_glitch_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glitch_container.visible = false
	root.add_child(_glitch_container)
	for i in range(8):
		var bar := ColorRect.new()
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.color = Color(0.95, 0.18, 0.16, 0.35) if (i % 2 == 0) else Color(0.16, 0.88, 0.96, 0.30)
		_glitch_container.add_child(bar)
		_glitch_bars.append(bar)

	# Sleek Right-Aligned AAA Translucent Glass Panel (keeps left 65% open for the 3D scene!)
	var panel_st := StyleBoxFlat.new()
	panel_st.bg_color = Color(0.04, 0.045, 0.06, 0.78)
	panel_st.border_color = Color(0.92, 0.42, 0.24, 0.72)
	panel_st.border_width_left = 3
	panel_st.border_width_top = 1
	panel_st.border_width_right = 1
	panel_st.border_width_bottom = 1
	panel_st.set_corner_radius_all(14)
	panel_st.set_content_margin_all(22)

	_main_panel = PanelContainer.new()
	_main_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_main_panel.offset_left = -410
	_main_panel.offset_right = -36
	_main_panel.offset_top = -225
	_main_panel.offset_bottom = 225
	_main_panel.add_theme_stylebox_override("panel", panel_st)
	root.add_child(_main_panel)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 12)
	_main_panel.add_child(vb)

	var title := Label.new()
	title.text = "بروتوكول الهُوّة"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(0.98, 0.84, 0.52))
	_apply_font(title, 34)
	vb.add_child(title)

	var sub := Label.new()
	sub.text = "THE RIFT PROTOCOL  •  4 LAYERS"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", Color(0.92, 0.38, 0.24))
	_apply_font(sub, 13)
	vb.add_child(sub)

	vb.add_child(HSeparator.new())

	var b_play := _mk_btn("ابدأ القصة  (الطبقة 01)", Color(0.72, 0.20, 0.14, 0.96), 17)
	b_play.pressed.connect(func(): _launch_scene("res://scenes/the_rift_ch1.tscn"))
	vb.add_child(b_play)

	var b_layers := _mk_btn("اختيار الطبقة (01 – 04)", Color(0.14, 0.24, 0.34, 0.94), 16)
	b_layers.pressed.connect(func():
		_sound.play_ui_click()
		_main_panel.visible = false
		_layers_panel.visible = true
	)
	vb.add_child(b_layers)

	_btn_sound = _mk_btn("الصوت: مفعّل", Color(0.15, 0.18, 0.22, 0.92), 15)
	_btn_sound.pressed.connect(_on_toggle_sound)
	vb.add_child(_btn_sound)

	var b_quit := _mk_btn("خروج", Color(0.18, 0.13, 0.13, 0.90), 14)
	b_quit.pressed.connect(func(): get_tree().quit())
	vb.add_child(b_quit)

	var ver := Label.new()
	ver.text = "v6.1  •  لمس / كيبورد / يد بلايستيشن"
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver.add_theme_color_override("font_color", Color(0.72, 0.74, 0.78))
	_apply_font(ver, 12)
	vb.add_child(ver)

	# --- LAYER SELECTOR PANEL ---
	_layers_panel = PanelContainer.new()
	_layers_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_layers_panel.offset_left = -435
	_layers_panel.offset_right = -36
	_layers_panel.offset_top = -230
	_layers_panel.offset_bottom = 230
	_layers_panel.add_theme_stylebox_override("panel", panel_st)
	_layers_panel.visible = false
	root.add_child(_layers_panel)

	var lvb := VBoxContainer.new()
	lvb.alignment = BoxContainer.ALIGNMENT_CENTER
	lvb.add_theme_constant_override("separation", 10)
	_layers_panel.add_child(lvb)

	var lt := Label.new()
	lt.text = "اختر الطبقة للبدء المباشر"
	lt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lt.add_theme_color_override("font_color", Color(0.98, 0.84, 0.52))
	_apply_font(lt, 21)
	lvb.add_child(lt)

	lvb.add_child(HSeparator.new())

	var layers_data: Array[Array] = [
		["الطبقة 01 : الوادي المعزول (الصحراء)", "res://scenes/the_rift_ch1.tscn", Color(0.56, 0.30, 0.14, 0.95)],
		["الطبقة 02 : غابة الضباب الميتة (المطر)", "res://scenes/the_rift_ch2.tscn", Color(0.14, 0.36, 0.26, 0.95)],
		["الطبقة 03 : الذاكرة المجمّدة (الممرات)", "res://scenes/the_rift_ch3.tscn", Color(0.18, 0.28, 0.44, 0.95)],
		["الطبقة 04 : النواة (الحقيقة والنهايتان)", "res://scenes/the_rift_ch4_core.tscn", Color(0.58, 0.16, 0.22, 0.95)]
	]
	for item in layers_data:
		var lbl_txt: String = str(item[0])
		var spath: String = str(item[1])
		var col: Color = item[2] as Color
		var lb := _mk_btn(lbl_txt, col, 14)
		lb.pressed.connect(func(): _launch_scene(spath))
		lvb.add_child(lb)

	var b_back := _mk_btn("رجوع للقائمة الرئيسية", Color(0.18, 0.18, 0.22, 0.92), 14)
	b_back.pressed.connect(func():
		_sound.play_ui_click()
		_layers_panel.visible = false
		_main_panel.visible = true
	)
	lvb.add_child(b_back)

	# Fade transition rect
	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fade_rect)

func _update_glitch_bars() -> void:
	if _glitch_container == null:
		return
	_glitch_container.visible = _glitch_strength > 0.02
	if not _glitch_container.visible:
		return
	var vp_sz: Vector2 = get_viewport().get_visible_rect().size
	for b in _glitch_bars:
		b.position = Vector2(randf_range(-30.0, 30.0), randf_range(0.0, vp_sz.y))
		b.size = Vector2(vp_sz.x * randf_range(0.35, 1.0), randf_range(3.0, 14.0))
		b.color.a = clampf(_glitch_strength * 0.42, 0.0, 0.5)

func _fade_in() -> void:
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.85)
	tw.tween_callback(func(): _fade_rect.visible = false)

func _launch_scene(scene_path: String) -> void:
	if _transitioning:
		return
	_transitioning = true
	if _sound != null:
		_sound.play_system_beep()
	_fade_rect.visible = true
	_fade_rect.color.a = 0.0
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 1.0, 0.45)
	tw.tween_callback(func(): get_tree().change_scene_to_file(scene_path))

func _on_toggle_sound() -> void:
	if _sound == null:
		return
	_sound.set_muted(not _sound.is_muted())
	_btn_sound.text = "الصوت: مكتوم" if _sound.is_muted() else "الصوت: مفعّل"
	if not _sound.is_muted():
		_sound.play_ui_click()

func _unhandled_input(event: InputEvent) -> void:
	if _transitioning:
		return
	if event is InputEventKey and (event as InputEventKey).pressed:
		var kc: Key = (event as InputEventKey).keycode
		if kc == KEY_ENTER or kc == KEY_SPACE:
			_launch_scene("res://scenes/the_rift_ch1.tscn")
		elif kc == KEY_ESCAPE and _layers_panel.visible:
			_layers_panel.visible = false
			_main_panel.visible = true
	elif event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		var jb: JoyButton = (event as InputEventJoypadButton).button_index
		if jb == JOY_BUTTON_A or jb == JOY_BUTTON_START:
			_launch_scene("res://scenes/the_rift_ch1.tscn")
		elif jb == JOY_BUTTON_B and _layers_panel.visible:
			_layers_panel.visible = false
			_main_panel.visible = true

func _apply_font(ctrl: Control, sz: int) -> void:
	if _font != null:
		ctrl.add_theme_font_override("font", _font)
	ctrl.add_theme_font_size_override("font_size", sz)

func _mk_btn(txt: String, col: Color, sz: int) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	var st := StyleBoxFlat.new()
	st.bg_color = col
	st.border_color = Color(1.0, 0.88, 0.72, 0.34)
	st.set_border_width_all(1)
	st.set_corner_radius_all(10)
	st.set_content_margin_all(11)
	b.add_theme_stylebox_override("normal", st)
	var sth := st.duplicate() as StyleBoxFlat
	sth.bg_color = col.lightened(0.14)
	b.add_theme_stylebox_override("hover", sth)
	b.add_theme_color_override("font_color", Color(1, 1, 1))
	_apply_font(b, sz)
	return b
