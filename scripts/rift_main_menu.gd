extends Node3D
class_name RiftMainMenu

# ==================== THE RIFT PROTOCOL — CINEMATIC 3D MAIN MENU ====================
# - Live 3D dark desert rift monolith & floating glitch rocks with slow camera orbit
# - Atmospheric wind + subtle system hum & periodic screen glitch
# - New Game (Layer 01), Layer Select (01-04), Audio Toggle & Quit
# - Supports Mouse, Android Touch, Keyboard & PlayStation Controller!

var _sound: SoundEngine
var _camera: Camera3D
var _core_orb: MeshInstance3D
var _floaters: Array[Dictionary] = []
var _orbit_t: float = 0.0
var _glitch_t: float = 4.5
var _glitch_strength: float = 0.0
var _glitch_mat: ShaderMaterial

var _font: Font
var _main_panel: PanelContainer
var _layers_panel: PanelContainer
var _btn_sound: Button
var _fade_rect: ColorRect
var _transitioning: bool = false

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	_sound = SoundEngine.new()
	add_child(_sound)
	_sound.update_wind_audio("desert")

	var fonts: Array[String] = AssetScanner.find_files("res://fonts", ["ttf", "otf"], [], true)
	if not fonts.is_empty():
		var res: Resource = load(fonts[0])
		if res is Font:
			_font = res as Font

	_build_3d_backdrop()
	_build_menu_ui()
	_fade_in()

func _process(delta: float) -> void:
	_orbit_t += delta * 0.16
	if _camera != null:
		_camera.position = Vector3(sin(_orbit_t) * 11.5, 3.2 + sin(_orbit_t * 1.5) * 0.35, cos(_orbit_t) * 11.5)
		_camera.look_at(Vector3(0.0, 2.3, 0.0), Vector3.UP)
	if _core_orb != null:
		_core_orb.rotation.y += delta * 0.55
		_core_orb.rotation.x += delta * 0.25

	var t: float = float(Time.get_ticks_msec()) * 0.001
	for f in _floaters:
		var n: Node3D = f["node"] as Node3D
		if n != null:
			n.position.y = float(f["by"]) + sin(t * float(f["spd"]) + float(f["ph"])) * 0.45
			n.rotation.y += delta * float(f["rot"])

	_glitch_t -= delta
	if _glitch_t <= 0.0:
		_glitch_t = randf_range(5.5, 11.0)
		_glitch_strength = randf_range(0.30, 0.55)
		if _sound != null and not _sound.is_muted():
			_sound.play_glitch_sfx(false)

	if _glitch_strength > 0.0:
		_glitch_strength = maxf(0.0, _glitch_strength - delta * 1.6)
		if _glitch_mat != null:
			_glitch_mat.set_shader_parameter("glitch_strength", _glitch_strength)

func _build_3d_backdrop() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.035, 0.045)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.14, 0.16, 0.20)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.42
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.032
	env.fog_light_color = Color(0.05, 0.06, 0.08)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var dl := DirectionalLight3D.new()
	dl.light_color = Color(0.88, 0.52, 0.30)
	dl.light_energy = 0.72
	dl.rotation_degrees = Vector3(-32.0, 42.0, 0.0)
	dl.shadow_enabled = false
	add_child(dl)

	# Dark ground plane
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120.0, 120.0)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.07, 0.06, 0.055)
	fmat.roughness = 0.85
	fl.mesh = pm
	fl.material_override = fmat
	add_child(fl)

	# Central Rift Monolith & Glowing Anomalous Core
	var mmat := StandardMaterial3D.new()
	mmat.albedo_color = Color(0.12, 0.13, 0.16)
	mmat.roughness = 0.45
	mmat.metallic = 0.65

	var base_mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.4, 1.2, 2.4)
	base_mi.mesh = bm
	base_mi.material_override = mmat
	base_mi.position = Vector3(0.0, 0.6, 0.0)
	add_child(base_mi)

	_core_orb = MeshInstance3D.new()
	var om := BoxMesh.new()
	om.size = Vector3(1.5, 1.5, 1.5)
	var omat := StandardMaterial3D.new()
	omat.albedo_color = Color(0.95, 0.24, 0.18)
	omat.emission_enabled = true
	omat.emission = Color(1.0, 0.22, 0.14)
	omat.emission_energy_multiplier = 2.2
	_core_orb.mesh = om
	_core_orb.material_override = omat
	_core_orb.position = Vector3(0.0, 2.75, 0.0)
	add_child(_core_orb)

	var ol := OmniLight3D.new()
	ol.position = Vector3(0.0, 2.8, 0.0)
	ol.light_color = Color(1.0, 0.30, 0.20)
	ol.light_energy = 3.8
	ol.omni_range = 18.0
	add_child(ol)

	# Floating anomalous canyon shards orbiting the Rift Core
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.18, 0.15, 0.14)
	rmat.roughness = 0.88
	for i in range(10):
		var a: float = float(i) * TAU / 10.0
		var rad: float = randf_range(4.5, 9.0)
		var by: float = randf_range(1.6, 5.2)
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = randf_range(0.35, 0.85)
		sm.height = sm.radius * 1.6
		sm.radial_segments = 7
		sm.rings = 4
		mi.mesh = sm
		mi.material_override = rmat
		mi.position = Vector3(cos(a) * rad, by, sin(a) * rad)
		add_child(mi)
		_floaters.append({"node": mi, "by": by, "spd": randf_range(0.7, 1.4), "ph": float(i) * 1.1, "rot": randf_range(0.25, 0.7)})

	_camera = Camera3D.new()
	_camera.fov = 52.0
	add_child(_camera)
	_camera.make_current()

func _build_menu_ui() -> void:
	var cl := CanvasLayer.new()
	add_child(cl)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	cl.add_child(root)

	# Subtle Glitch + Vignette Overlay
	var gl_rect := ColorRect.new()
	gl_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	gl_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float glitch_strength : hint_range(0.0, 1.0) = 0.0;
float h12(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec2 c = UV - vec2(0.5);
	float vig = smoothstep(0.30, 0.86, length(c)) * 0.58;
	vec4 col = vec4(0.0, 0.0, 0.0, vig);
	if (glitch_strength > 0.01) {
		float t = floor(TIME * 22.0);
		float band = floor(UV.y * 34.0);
		float tear = step(1.0 - glitch_strength * 0.45, h12(vec2(band, t)));
		vec3 rgb = mix(vec3(0.95, 0.16, 0.16), vec3(0.18, 0.88, 0.96), step(0.5, h12(vec2(band + 3.0, t))));
		float a = tear * 0.36 * glitch_strength;
		col.rgb = mix(col.rgb, rgb, clamp(a * 2.5, 0.0, 1.0));
		col.a = clamp(max(vig, a), 0.0, 0.80);
	}
	COLOR = col;
}
"""
	_glitch_mat = ShaderMaterial.new()
	_glitch_mat.shader = sh
	gl_rect.material = _glitch_mat
	root.add_child(gl_rect)

	# --- MAIN MENU CARD ---
	_main_panel = PanelContainer.new()
	_main_panel.set_anchors_preset(Control.PRESET_CENTER)
	_main_panel.offset_left = -250
	_main_panel.offset_right = 250
	_main_panel.offset_top = -215
	_main_panel.offset_bottom = 215
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.05, 0.055, 0.07, 0.84)
	st.border_color = Color(0.92, 0.38, 0.24, 0.82)
	st.set_border_width_all(2)
	st.set_corner_radius_all(16)
	st.set_content_margin_all(24)
	_main_panel.add_theme_stylebox_override("panel", st)
	root.add_child(_main_panel)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 12)
	_main_panel.add_child(vb)

	var title := Label.new()
	title.text = "بروتوكول الهُوّة"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(0.98, 0.82, 0.48))
	_apply_font(title, 34)
	vb.add_child(title)

	var sub := Label.new()
	sub.text = "THE RIFT PROTOCOL  •  4 LAYERS"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", Color(0.86, 0.34, 0.26))
	_apply_font(sub, 14)
	vb.add_child(sub)

	vb.add_child(HSeparator.new())

	var b_play := _mk_btn("ابدأ اللعبة  (الطبقة 01)", Color(0.68, 0.18, 0.14, 0.96), 18)
	b_play.pressed.connect(func(): _launch_scene("res://scenes/the_rift_ch1.tscn"))
	vb.add_child(b_play)

	var b_layers := _mk_btn("اختيار الطبقة (الفصول 01 – 04)", Color(0.16, 0.24, 0.34, 0.94), 16)
	b_layers.pressed.connect(func():
		_sound.play_ui_click()
		_main_panel.visible = false
		_layers_panel.visible = true
	)
	vb.add_child(b_layers)

	_btn_sound = _mk_btn("الصوت: مفعّل", Color(0.16, 0.20, 0.22, 0.92), 15)
	_btn_sound.pressed.connect(_on_toggle_sound)
	vb.add_child(_btn_sound)

	var b_quit := _mk_btn("خروج", Color(0.18, 0.14, 0.14, 0.90), 15)
	b_quit.pressed.connect(func(): get_tree().quit())
	vb.add_child(b_quit)

	var ver := Label.new()
	ver.text = "الإصدار 5.0  •  يدعم اللمس، الكيبورد، ويد البلايستيشن"
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver.add_theme_color_override("font_color", Color(0.68, 0.70, 0.74))
	_apply_font(ver, 12)
	vb.add_child(ver)

	# --- LAYER SELECTOR PANEL ---
	_layers_panel = PanelContainer.new()
	_layers_panel.set_anchors_preset(Control.PRESET_CENTER)
	_layers_panel.offset_left = -270
	_layers_panel.offset_right = 270
	_layers_panel.offset_top = -220
	_layers_panel.offset_bottom = 220
	_layers_panel.add_theme_stylebox_override("panel", st)
	_layers_panel.visible = false
	root.add_child(_layers_panel)

	var lvb := VBoxContainer.new()
	lvb.alignment = BoxContainer.ALIGNMENT_CENTER
	lvb.add_theme_constant_override("separation", 10)
	_layers_panel.add_child(lvb)

	var lt := Label.new()
	lt.text = "اختر الطبقة للبدء المباشر"
	lt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lt.add_theme_color_override("font_color", Color(0.98, 0.82, 0.48))
	_apply_font(lt, 22)
	lvb.add_child(lt)

	lvb.add_child(HSeparator.new())

	var layers_data: Array[Array] = [
		["الطبقة 01 : الوادي المعزول (الصحراء)", "res://scenes/the_rift_ch1.tscn", Color(0.54, 0.30, 0.14, 0.95)],
		["الطبقة 02 : غابة الضباب الميتة (المطر)", "res://scenes/the_rift_ch2.tscn", Color(0.14, 0.34, 0.26, 0.95)],
		["الطبقة 03 : الذاكرة المجمّدة (الممرات)", "res://scenes/the_rift_ch3.tscn", Color(0.18, 0.26, 0.42, 0.95)],
		["الطبقة 04 : النواة (الحقيقة والنهايتان)", "res://scenes/the_rift_ch4_core.tscn", Color(0.56, 0.16, 0.22, 0.95)]
	]
	for item in layers_data:
		var lbl_txt: String = str(item[0])
		var spath: String = str(item[1])
		var col: Color = item[2] as Color
		var lb := _mk_btn(lbl_txt, col, 15)
		lb.pressed.connect(func(): _launch_scene(spath))
		lvb.add_child(lb)

	var b_back := _mk_btn("رجوع للقائمة الرئيسية", Color(0.18, 0.18, 0.20, 0.92), 14)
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

func _fade_in() -> void:
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 0.0, 1.0)

func _launch_scene(scene_path: String) -> void:
	if _transitioning:
		return
	_transitioning = true
	if _sound != null:
		_sound.play_system_beep()
	_glitch_strength = 0.85
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 1.0, 0.55)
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
	var st := StyleBoxFlat.new()
	st.bg_color = col
	st.border_color = Color(1.0, 0.90, 0.76, 0.32)
	st.set_border_width_all(1)
	st.set_corner_radius_all(10)
	st.set_content_margin_all(11)
	b.add_theme_stylebox_override("normal", st)
	var sth := st.duplicate() as StyleBoxFlat
	sth.bg_color = col.lightened(0.12)
	b.add_theme_stylebox_override("hover", sth)
	b.add_theme_color_override("font_color", Color(1, 1, 1))
	_apply_font(b, sz)
	return b
