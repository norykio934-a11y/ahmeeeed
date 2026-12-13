extends Node3D
class_name RiftLayer4Core

# ==================== THE RIFT PROTOCOL — LAYER 04: THE CORE (FINALE) ====================
# Clean white-and-glass neural chamber where you uncover the full truth:
#   YOU are Dr. Tariq, the architect who erased his own memory to trap the Entity inside the 4 layers!
# Choose between 2 Iconic Endings:
#   1. "إغلاق القفص" (True Ending - Sacrifice): Destroy the exit gate & loop back to Layer 01 smiling.
#   2. "فتح البوابة" (Dark Ending - Escape): Open the gate to the real world... and discover the Entity took your body!

var sound: SoundEngine
var _camera: Camera3D
var _core_orb: MeshInstance3D
var _ending_overlay: ColorRect
var _ending_title: Label
var _ending_body: Label
var _choice_panel: PanelContainer
var _font: Font
var _orbit_t: float = 0.0

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	sound = SoundEngine.new()
	add_child(sound)
	sound.play_simulation_hum()

	var fonts: Array[String] = AssetScanner.find_files("res://fonts", ["ttf", "otf"], [], true)
	if not fonts.is_empty():
		var res: Resource = load(fonts[0])
		if res is Font: _font = res as Font

	_build_core_chamber_3d()
	_build_core_choice_ui()

func _process(delta: float) -> void:
	_orbit_t += delta * 0.25
	if _camera != null:
		_camera.position = Vector3(sin(_orbit_t) * 8.5, 3.4 + sin(_orbit_t * 1.4) * 0.35, cos(_orbit_t) * 8.5)
		_camera.look_at(Vector3(0.0, 2.2, 0.0), Vector3.UP)
	if _core_orb != null:
		_core_orb.rotation.y += delta * 0.9
		_core_orb.rotation.x += delta * 0.45

func _build_core_chamber_3d() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.86, 0.90, 0.94)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.92, 0.95, 1.0)
	env.ambient_light_energy = 0.95
	env.glow_enabled = true
	env.glow_intensity = 0.45
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)

	var dl := DirectionalLight3D.new()
	dl.light_energy = 0.9; dl.rotation_degrees = Vector3(-55, 35, 0)
	add_child(dl)

	# Sterile White Circular Chamber Floor & Pillars
	var floor_m := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = 18.0; cm.bottom_radius = 18.0; cm.height = 0.4
	var fmat := StandardMaterial3D.new(); fmat.albedo_color = Color(0.90, 0.92, 0.95); fmat.roughness = 0.28; fmat.metallic = 0.15
	floor_m.mesh = cm; floor_m.material_override = fmat; floor_m.position = Vector3(0, -0.2, 0)
	add_child(floor_m)

	# Glowing Neural Containment Core in the center
	_core_orb = MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 1.45; sm.height = 2.9
	var omat := StandardMaterial3D.new()
	omat.albedo_color = Color(0.16, 0.88, 0.96)
	omat.emission_enabled = true; omat.emission = Color(0.14, 0.86, 1.0); omat.emission_energy_multiplier = 2.4
	_core_orb.mesh = sm; _core_orb.material_override = omat; _core_orb.position = Vector3(0, 2.6, 0)
	add_child(_core_orb)

	# 8 Clean White Observation Pillars around the Core
	var pmat := StandardMaterial3D.new(); pmat.albedo_color = Color(0.82, 0.85, 0.88); pmat.roughness = 0.35
	for i in range(8):
		var a: float = float(i) * TAU / 8.0
		var pi := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(0.9, 12.0, 0.9)
		pi.mesh = bm; pi.material_override = pmat
		pi.position = Vector3(cos(a) * 11.5, 6.0, sin(a) * 11.5)
		add_child(pi)

	_camera = Camera3D.new()
	_camera.fov = 52.0
	add_child(_camera)
	_camera.make_current()

func _build_core_choice_ui() -> void:
	var cl := CanvasLayer.new()
	add_child(cl)

	_choice_panel = PanelContainer.new()
	_choice_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_choice_panel.offset_left = -360; _choice_panel.offset_right = 360
	_choice_panel.offset_top = -310; _choice_panel.offset_bottom = -24
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.06, 0.08, 0.11, 0.92)
	st.border_color = Color(0.24, 0.86, 0.96, 0.92)
	st.set_border_width_all(2); st.set_corner_radius_all(14); st.set_content_margin_all(20)
	_choice_panel.add_theme_stylebox_override("panel", st)
	cl.add_child(_choice_panel)

	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 12)
	_choice_panel.add_child(vb)

	var t := Label.new()
	t.text = "الطبقة 04 — النواة : الحقيقة الكاملة"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_color", Color(0.32, 0.92, 1.0))
	_apply_font(t, 22)
	vb.add_child(t)

	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_theme_color_override("font_color", Color(0.94, 0.95, 0.97))
	body.text = "تسترجع ذاكرتك كاملة أمام شاشات النواة البيضاء:\nأنت «د. طارق» — المهندس الذي بنى محاكاة الهُوّة لحبس الكيان الطفيلي داخل الطبقات الأربع، ومسحتَ ذاكرتك ودخلتَ معه كطُعم حي!\n\nالكيان استغل رغبتك في الهروب لتفتح له الأبواب الثلاثة... والآن القرار الأخير بيدك:"
	_apply_font(body, 15)
	vb.add_child(body)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 14)
	vb.add_child(hb)

	var b_cage := _mk_btn("1. إغلاق القفص [✕] (تدمير البوابة والتضحية)", Color(0.14, 0.48, 0.34, 0.98))
	b_cage.pressed.connect(func(): _show_ending(true))
	hb.add_child(b_cage)

	var b_escape := _mk_btn("2. فتح بوابة الخروج [○] للعالم الحقيقي", Color(0.68, 0.16, 0.14, 0.98))
	b_escape.pressed.connect(func(): _show_ending(false))
	hb.add_child(b_escape)

	# Final Ending Screen Overlay
	_ending_overlay = ColorRect.new()
	_ending_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ending_overlay.color = Color(0.02, 0.02, 0.03, 0.96)
	_ending_overlay.visible = false
	cl.add_child(_ending_overlay)

	var evb := VBoxContainer.new()
	evb.set_anchors_preset(Control.PRESET_CENTER)
	evb.offset_left = -330; evb.offset_right = 330
	evb.offset_top = -180; evb.offset_bottom = 180
	evb.alignment = BoxContainer.ALIGNMENT_CENTER
	evb.add_theme_constant_override("separation", 16)
	_ending_overlay.add_child(evb)

	_ending_title = Label.new()
	_ending_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_font(_ending_title, 28)
	evb.add_child(_ending_title)

	_ending_body = Label.new()
	_ending_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ending_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ending_body.add_theme_color_override("font_color", Color(0.92, 0.92, 0.90))
	_apply_font(_ending_body, 17)
	evb.add_child(_ending_body)

	var b_again := _mk_btn("العودة إلى القائمة الرئيسية [✕]", Color(0.22, 0.44, 0.72, 0.98))
	b_again.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	evb.add_child(b_again)

func _show_ending(closed_cage: bool) -> void:
	_choice_panel.visible = false
	_ending_overlay.visible = true
	if closed_cage:
		sound.play_explosion(0.0)
		sound.play_system_beep()
		_ending_title.text = "النهاية الحقيقية: «إغلاق القفص»"
		_ending_title.add_theme_color_override("font_color", Color(0.38, 0.96, 0.62))
		_ending_body.text = "دمّرتَ بوابة الخروج وأعدتَ تشغيل بروتوكول الهُوّة للأبد.\n\nتتلاشى الشاشة البيضاء ببطء... وتفتح عينيك مجدداً عند الساعة 06:48 بجانب حطام الطائرة في الوادي الصحراوي.\nلكن هذه المرة، تبتسم بهدوء؛ لأن العالم الحقيقي في أمان."
	else:
		sound.play_glitch_sfx(true)
		sound.play_whisper_drone()
		_ending_title.text = "النهاية المظلمة: «الهروب»"
		_ending_title.add_theme_color_override("font_color", Color(1.0, 0.24, 0.20))
		_ending_body.text = "فتحتَ البوابة واستيقظتَ أخيراً على سرير المختبر في العالم الحقيقي.\n\nتنهض وتتجه نحو المرآة لتغسل وجهك... فتصيبك القشعريرة:\nانعكاسك في المرآة يبتسم قبل أن تبتسم أنت... الكيان هو من خرج في جسدك!"

func _apply_font(ctrl: Control, sz: int) -> void:
	if _font != null: ctrl.add_theme_font_override("font", _font)
	ctrl.add_theme_font_size_override("font_size", sz)

func _mk_btn(txt: String, col: Color) -> Button:
	var b := Button.new(); b.text = txt
	var st := StyleBoxFlat.new(); st.bg_color = col; st.set_corner_radius_all(10); st.set_content_margin_all(12)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_color_override("font_color", Color(1, 1, 1))
	_apply_font(b, 15)
	return b

func _unhandled_input(event: InputEvent) -> void:
	var pick_1: bool = false
	var pick_2: bool = false
	if event is InputEventKey and (event as InputEventKey).pressed:
		var kc: Key = (event as InputEventKey).keycode
		if kc == KEY_1 or kc == KEY_ENTER or kc == KEY_SPACE: pick_1 = true
		elif kc == KEY_2: pick_2 = true
	elif event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		var jb: JoyButton = (event as InputEventJoypadButton).button_index
		if jb == JOY_BUTTON_A: pick_1 = true
		elif jb == JOY_BUTTON_B: pick_2 = true

	if _ending_overlay != null and _ending_overlay.visible:
		if pick_1 or pick_2:
			get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	elif _choice_panel != null and _choice_panel.visible:
		if pick_1: _show_ending(true)
		elif pick_2: _show_ending(false)
