extends CanvasLayer
class_name RiftHUD

# ==================== THE RIFT (الهُوّة) — MINIMALIST SURVIVAL HUD ====================
# Clean Red-Dead / Last-of-Us aesthetic:
# - Bottom-left survival bars (Health, Stamina, Fatigue) + Time & Noise indicator
# - Dynamic Arabic Interaction Prompt ("اضغط للتفاعل") + Readable Expedition Note Modal
# - Sleep Transition Fade + Quality Switcher (Low / Medium / Ultra) + Full Android Touch Controls

signal interact_pressed()
signal flashlight_pressed()
signal crouch_pressed()
signal reload_pressed()
signal switch_weapon_pressed()
signal quality_cycle_pressed()
signal fast_forward_time_pressed()
signal sleep_confirmed()
signal respawn_requested()
signal heal_pressed()
signal horn_pressed()
signal sleep_in_car_pressed()
signal free_roam_requested()
signal replay_chapter_requested()
signal next_layer_requested()
signal gamepad_toggle_requested()
signal rumble_toggle_requested()
signal gamepad_profile_cycle_requested()
signal gamepad_calibrate_requested()
signal gamepad_remap_requested(action_name: String)

var _font: Font
var _lbl_time: Label
var _lbl_objective: Label
var _lbl_weapon: Label
var _lbl_ammo: Label
var _lbl_noise: Label
var _lbl_toast: Label
var _lbl_fps_qual: Label
var _bar_hp: ProgressBar
var _bar_stam: ProgressBar
var _bar_fat: ProgressBar
var _crosshair: Control

# Interact prompt
var _interact_panel: PanelContainer
var _interact_btn: Button

# Note modal
var _note_overlay: ColorRect
var _note_title: Label
var _note_body: Label

# Sleep / Cinematic Fade overlay
var _fade_rect: ColorRect
var _fade_title: Label
var _fade_sub: Label

# Touch controls state
var touch_move_vec: Vector2 = Vector2.ZERO
var touch_look_delta: Vector2 = Vector2.ZERO
var touch_fire_held: bool = false
var touch_aim_held: bool = false
var touch_sprint_held: bool = false

var _joy_touch_id: int = -1
var _joy_center: Vector2 = Vector2.ZERO
var _joy_bg: Control
var _joy_knob: ColorRect
var _look_touch_id: int = -1
var _look_last_pos: Vector2 = Vector2.ZERO

var _toast_timer: float = 0.0
var _hit_timer: float = 0.0
var _damage_flash: float = 0.0
var _blood_rect: ColorRect
var _glitch_rect: ColorRect
var _glitch_mat: ShaderMaterial
var _glitch_intensity: float = 0.0
var _btn_sprint: Button
var _hit_lbl: Label
var _danger_lbl: Label
var _death_overlay: ColorRect
var _finale_overlay: ColorRect
var _finale_stats_lbl: Label
var _finale_title_lbl: Label
var _finale_sub_lbl: Label
var _btn_next_layer: Button
var _lbl_compass: Label
var _lbl_bag: Label
var _btn_heal: Button
var _drive_panel: PanelContainer
var _lbl_speed: Label
var _btn_car_sleep: Button
var _btn_car_horn: Button
var _foot_btns: Array[Control] = []
var _touch_all_nodes: Array[Control] = []
var _btn_gp_top: Button
var _gp_overlay: ColorRect
var _gp_status_lbl: Label
var _gp_toggle_btn: Button
var _gp_rumble_btn: Button
var _gp_touch_btn: Button
var _gp_profile_btn: Button
var _gp_live_lbl: Label
var _gp_remap_btns: Dictionary = {}
var _use_ps_prompts: bool = false
var _hide_touch_ui: bool = false
var is_modal_open: bool = false

func _ready() -> void:
	layer = 10
	_load_arabic_font()
	_build_ui()

func _load_arabic_font() -> void:
	var fonts: Array[String] = AssetScanner.find_files("res://fonts", ["ttf", "otf"], [], true)
	if not fonts.is_empty():
		var res: Resource = load(fonts[0])
		if res is Font:
			_font = res as Font

func _apply_font(ctrl: Control, size: int = 16) -> void:
	if _font != null:
		ctrl.add_theme_font_override("font", _font)
	ctrl.add_theme_font_size_override("font_size", size)

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- TOP-LEFT: Day/Time Clock + Current Objective ---
	var top_box := VBoxContainer.new()
	top_box.position = Vector2(20, 16)
	top_box.add_theme_constant_override("separation", 4)
	root.add_child(top_box)

	_lbl_time = Label.new()
	_lbl_time.text = "اليوم 1  •  الفجر  06:48"
	_lbl_time.add_theme_color_override("font_color", Color(0.98, 0.86, 0.62))
	_lbl_time.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_lbl_time.add_theme_constant_override("shadow_offset_x", 1)
	_lbl_time.add_theme_constant_override("shadow_offset_y", 1)
	_apply_font(_lbl_time, 18)
	top_box.add_child(_lbl_time)

	_lbl_compass = Label.new()
	_lbl_compass.text = "◈ الاتجاه: حطام الطائرة"
	_lbl_compass.add_theme_color_override("font_color", Color(0.54, 0.94, 0.68))
	_lbl_compass.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_apply_font(_lbl_compass, 14)
	top_box.add_child(_lbl_compass)

	_lbl_bag = Label.new()
	_lbl_bag.text = "الحقيبة: إسعافات 1  •  لحم 0"
	_lbl_bag.add_theme_color_override("font_color", Color(0.88, 0.84, 0.72))
	_lbl_bag.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_apply_font(_lbl_bag, 13)
	top_box.add_child(_lbl_bag)

	_lbl_objective = Label.new()
	_lbl_objective.text = "الهدف: استكشف حطام الطائرة واتبع الأعمدة نحو المخيم"
	_lbl_objective.add_theme_color_override("font_color", Color(0.92, 0.92, 0.90, 0.92))
	_lbl_objective.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_apply_font(_lbl_objective, 14)
	top_box.add_child(_lbl_objective)

	# --- TOP-RIGHT: PlayStation Controller + Time + Quality ---
	var top_right := HBoxContainer.new()
	top_right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_right.offset_left = -500
	top_right.offset_right = -16
	top_right.offset_top = 14
	top_right.offset_bottom = 52
	top_right.alignment = BoxContainer.ALIGNMENT_END
	top_right.add_theme_constant_override("separation", 8)
	root.add_child(top_right)

	_btn_gp_top = _mk_pill_btn("يد PS: جاهز", Color(0.12, 0.22, 0.36, 0.84), 13)
	_btn_gp_top.pressed.connect(func(): toggle_gamepad_modal())
	top_right.add_child(_btn_gp_top)

	var btn_time := _mk_pill_btn("تقديم الوقت +3س", Color(0.16, 0.14, 0.12, 0.78), 13)
	btn_time.pressed.connect(func(): fast_forward_time_pressed.emit())
	top_right.add_child(btn_time)

	var btn_qual := _mk_pill_btn("الجرافيك: متوسط", Color(0.14, 0.16, 0.18, 0.78), 13)
	btn_qual.pressed.connect(func(): quality_cycle_pressed.emit())
	top_right.add_child(btn_qual)
	_lbl_fps_qual = Label.new()
	_lbl_fps_qual.visible = false
	btn_qual.set_meta("is_qual_btn", true)
	top_right.set_meta("qual_btn", btn_qual)

	# --- BLOOD DAMAGE VIGNETTE OVERLAY ---
	_blood_rect = ColorRect.new()
	_blood_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_blood_rect.color = Color(0.62, 0.03, 0.03, 0.0)
	_blood_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_blood_rect)
	_build_glitch_overlay(root)

	# --- CENTER CROSSHAIR (minimal dot) ---
	_crosshair = Control.new()
	_crosshair.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_crosshair)
	var dot := ColorRect.new()
	dot.size = Vector2(4, 4); dot.position = Vector2(-2, -2)
	dot.color = Color(1.0, 0.95, 0.85, 0.82)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.add_child(dot)
	_hit_lbl = Label.new()
	_hit_lbl.text = "✕"
	_hit_lbl.position = Vector2(-10, -14)
	_hit_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
	_apply_font(_hit_lbl, 20)
	_hit_lbl.visible = false
	_hit_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.add_child(_hit_lbl)

	_danger_lbl = Label.new()
	_danger_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_danger_lbl.offset_left = -220; _danger_lbl.offset_right = 220
	_danger_lbl.offset_top = 42; _danger_lbl.offset_bottom = 72
	_danger_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_danger_lbl.add_theme_color_override("font_color", Color(1.0, 0.26, 0.18))
	_danger_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	_apply_font(_danger_lbl, 16)
	_danger_lbl.visible = false
	root.add_child(_danger_lbl)

	# --- CENTER-BOTTOM TOAST ---
	_lbl_toast = Label.new()
	_lbl_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_lbl_toast.offset_left = -280; _lbl_toast.offset_right = 280
	_lbl_toast.offset_top = 74; _lbl_toast.offset_bottom = 116
	_lbl_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_toast.add_theme_color_override("font_color", Color(1.0, 0.90, 0.62))
	_lbl_toast.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.92))
	_apply_font(_lbl_toast, 17)
	_lbl_toast.visible = false
	root.add_child(_lbl_toast)

	# --- INTERACT PROMPT BUTTON ---
	_interact_panel = PanelContainer.new()
	_interact_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_interact_panel.offset_left = -185; _interact_panel.offset_right = 185
	_interact_panel.offset_top = -175; _interact_panel.offset_bottom = -124
	var ip_st := StyleBoxFlat.new()
	ip_st.bg_color = Color(0.10, 0.08, 0.06, 0.86)
	ip_st.border_color = Color(0.92, 0.72, 0.34, 0.92)
	ip_st.set_border_width_all(2)
	ip_st.set_corner_radius_all(10)
	_interact_panel.add_theme_stylebox_override("panel", ip_st)
	_interact_panel.visible = false
	root.add_child(_interact_panel)

	_interact_btn = Button.new()
	_interact_btn.flat = true
	_interact_btn.focus_mode = Control.FOCUS_NONE
	_interact_btn.text = "[E] تفاعل"
	_interact_btn.add_theme_color_override("font_color", Color(1.0, 0.93, 0.75))
	_apply_font(_interact_btn, 16)
	_interact_btn.pressed.connect(func(): interact_pressed.emit())
	_interact_panel.add_child(_interact_btn)

	# --- BOTTOM-CENTER: Survival Status Bars (Health / Stamina / Fatigue + Noise) ---
	var stats_panel := PanelContainer.new()
	stats_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	stats_panel.offset_left = -165; stats_panel.offset_right = 165
	stats_panel.offset_top = -98; stats_panel.offset_bottom = -14
	var sp_st := StyleBoxFlat.new()
	sp_st.bg_color = Color(0.06, 0.05, 0.05, 0.62)
	sp_st.set_corner_radius_all(8)
	sp_st.set_content_margin_all(8)
	stats_panel.add_theme_stylebox_override("panel", sp_st)
	stats_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(stats_panel)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 4)
	sv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_panel.add_child(sv)

	var top_row := HBoxContainer.new()
	sv.add_child(top_row)
	_lbl_weapon = Label.new(); _lbl_weapon.text = "ريفولفر .44"
	_lbl_weapon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_weapon.add_theme_color_override("font_color", Color(0.95, 0.88, 0.74))
	_apply_font(_lbl_weapon, 14)
	top_row.add_child(_lbl_weapon)

	_lbl_ammo = Label.new(); _lbl_ammo.text = "6 / 6"
	_lbl_ammo.add_theme_color_override("font_color", Color(1.0, 0.82, 0.36))
	_apply_font(_lbl_ammo, 15)
	top_row.add_child(_lbl_ammo)

	_bar_hp = _mk_bar(Color(0.78, 0.20, 0.16), 100.0)
	sv.add_child(_bar_hp)
	_bar_stam = _mk_bar(Color(0.86, 0.68, 0.24), 100.0)
	sv.add_child(_bar_stam)

	var bot_row := HBoxContainer.new()
	sv.add_child(bot_row)
	_bar_fat = _mk_bar(Color(0.36, 0.56, 0.76), 12.0)
	_bar_fat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_row.add_child(_bar_fat)

	_lbl_noise = Label.new(); _lbl_noise.text = "  هدوء"
	_lbl_noise.add_theme_color_override("font_color", Color(0.70, 0.88, 0.72))
	_apply_font(_lbl_noise, 12)
	bot_row.add_child(_lbl_noise)

	# --- ANDROID TOUCH CONTROLS (Left Joystick + Right Action Cluster) ---
	_build_touch_controls(root)

	# --- READABLE NOTE MODAL (Old Expedition Journal) ---
	_build_note_modal(root)

	# --- CINEMATIC INTRO & SLEEP FADE OVERLAY ---
	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fade_rect)

	var fbox := VBoxContainer.new()
	fbox.set_anchors_preset(Control.PRESET_CENTER)
	fbox.offset_left = -300; fbox.offset_right = 300
	fbox.offset_top = -70; fbox.offset_bottom = 70
	fbox.alignment = BoxContainer.ALIGNMENT_CENTER
	fbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.add_child(fbox)

	_fade_title = Label.new()
	_fade_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fade_title.text = "بروتوكول الهُوّة — الطبقة 01"
	_fade_title.add_theme_color_override("font_color", Color(0.96, 0.80, 0.48))
	_apply_font(_fade_title, 28)
	fbox.add_child(_fade_title)

	_fade_sub = Label.new()
	_fade_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fade_sub.text = "جارٍ تحميل الوعي في الوادي المعزول..."
	_fade_sub.add_theme_color_override("font_color", Color(0.86, 0.84, 0.80))
	_apply_font(_fade_sub, 18)
	fbox.add_child(_fade_sub)

	_build_death_screen(root)
	_build_drive_hud(root)
	_build_finale_screen(root)
	_build_gamepad_modal(root)
	set_meta("top_right_container", top_right)

func _build_touch_controls(root: Control) -> void:
	# Left virtual joystick visual
	_joy_bg = Panel.new()
	_joy_bg.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_joy_bg.offset_left = 30; _joy_bg.offset_right = 174
	_joy_bg.offset_top = -178; _joy_bg.offset_bottom = -34
	var jst := StyleBoxFlat.new()
	jst.bg_color = Color(1.0, 1.0, 1.0, 0.12)
	jst.border_color = Color(1.0, 0.90, 0.72, 0.35)
	jst.set_border_width_all(2)
	jst.set_corner_radius_all(64)
	_joy_bg.add_theme_stylebox_override("panel", jst)
	_joy_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_joy_bg)

	_joy_knob = ColorRect.new()
	_joy_knob.size = Vector2(48, 48)
	_joy_knob.position = Vector2(48, 48)
	_joy_knob.color = Color(0.96, 0.82, 0.56, 0.68)
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_bg.add_child(_joy_knob)

	# Dedicated Sprint Toggle Button (so normal joystick drag ALWAYS walks smoothly!)
	_btn_sprint = _mk_round_btn("جري", Color(0.20, 0.24, 0.28, 0.78), 52, 13)
	_btn_sprint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_btn_sprint.offset_left = 76; _btn_sprint.offset_right = 128
	_btn_sprint.offset_top = -242; _btn_sprint.offset_bottom = -190
	_btn_sprint.toggle_mode = true
	_btn_sprint.toggled.connect(func(on: bool):
		touch_sprint_held = on
		_btn_sprint.text = "جري ✓" if on else "جري"
	)
	root.add_child(_btn_sprint)

	# Right action buttons (Fire, Aim, Flashlight, Crouch, Reload, Switch)
	var btn_fire := _mk_round_btn("إطلاق", Color(0.76, 0.22, 0.16, 0.82), 74, 15)
	btn_fire.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_fire.offset_left = -102; btn_fire.offset_right = -28
	btn_fire.offset_top = -114; btn_fire.offset_bottom = -40
	btn_fire.button_down.connect(func(): touch_fire_held = true)
	btn_fire.button_up.connect(func(): touch_fire_held = false)
	root.add_child(btn_fire)

	var btn_aim := _mk_round_btn("تصويب", Color(0.18, 0.22, 0.28, 0.78), 58, 13)
	btn_aim.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_aim.offset_left = -178; btn_aim.offset_right = -120
	btn_aim.offset_top = -104; btn_aim.offset_bottom = -46
	btn_aim.toggle_mode = true
	btn_aim.toggled.connect(func(on: bool): touch_aim_held = on)
	root.add_child(btn_aim)

	var btn_flash := _mk_round_btn("كشاف", Color(0.82, 0.62, 0.18, 0.78), 54, 13)
	btn_flash.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_flash.offset_left = -92; btn_flash.offset_right = -38
	btn_flash.offset_top = -182; btn_flash.offset_bottom = -128
	btn_flash.pressed.connect(func(): flashlight_pressed.emit())
	root.add_child(btn_flash)

	var btn_crouch := _mk_round_btn("تسلل", Color(0.16, 0.20, 0.16, 0.78), 52, 12)
	btn_crouch.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_crouch.offset_left = -164; btn_crouch.offset_right = -112
	btn_crouch.offset_top = -172; btn_crouch.offset_bottom = -120
	btn_crouch.pressed.connect(func(): crouch_pressed.emit())
	root.add_child(btn_crouch)

	var btn_reload := _mk_round_btn("تعمير", Color(0.22, 0.18, 0.14, 0.78), 48, 12)
	btn_reload.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_reload.offset_left = -224; btn_reload.offset_right = -176
	btn_reload.offset_top = -98; btn_reload.offset_bottom = -50
	btn_reload.pressed.connect(func(): reload_pressed.emit())
	root.add_child(btn_reload)

	var btn_sw := _mk_round_btn("سلاح", Color(0.22, 0.20, 0.24, 0.78), 48, 12)
	btn_sw.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_sw.offset_left = -224; btn_sw.offset_right = -176
	btn_sw.offset_top = -160; btn_sw.offset_bottom = -112
	btn_sw.pressed.connect(func(): switch_weapon_pressed.emit())
	root.add_child(btn_sw)

	_btn_heal = _mk_round_btn("علاج", Color(0.16, 0.56, 0.28, 0.84), 52, 12)
	_btn_heal.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_btn_heal.offset_left = -282; _btn_heal.offset_right = -230
	_btn_heal.offset_top = -102; _btn_heal.offset_bottom = -50
	_btn_heal.pressed.connect(func(): heal_pressed.emit())
	root.add_child(_btn_heal)

	_foot_btns = [btn_fire, btn_aim, btn_crouch, btn_reload, btn_sw]
	_touch_all_nodes = [_joy_bg, _btn_sprint, btn_fire, btn_aim, btn_flash, btn_crouch, btn_reload, btn_sw, _btn_heal]

func _build_note_modal(root: Control) -> void:
	_note_overlay = ColorRect.new()
	_note_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_note_overlay.color = Color(0.0, 0.0, 0.0, 0.72)
	_note_overlay.visible = false
	root.add_child(_note_overlay)

	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -270; card.offset_right = 270
	card.offset_top = -185; card.offset_bottom = 185
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.14, 0.12, 0.09, 0.96)
	st.border_color = Color(0.84, 0.68, 0.38, 0.90)
	st.set_border_width_all(2)
	st.set_corner_radius_all(12)
	st.set_content_margin_all(20)
	card.add_theme_stylebox_override("panel", st)
	_note_overlay.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	_note_title = Label.new()
	_note_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_note_title.add_theme_color_override("font_color", Color(0.98, 0.80, 0.44))
	_apply_font(_note_title, 20)
	vb.add_child(_note_title)

	var sep := HSeparator.new()
	vb.add_child(sep)

	_note_body = Label.new()
	_note_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_note_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_note_body.add_theme_color_override("font_color", Color(0.94, 0.90, 0.82))
	_apply_font(_note_body, 16)
	vb.add_child(_note_body)

	var close_btn := _mk_pill_btn("إغلاق [E / Esc]", Color(0.62, 0.42, 0.16, 0.95), 16)
	close_btn.pressed.connect(close_note)
	vb.add_child(close_btn)

func open_note(heading: String, body: String) -> void:
	_note_title.text = heading
	_note_body.text = body
	_note_overlay.visible = true
	is_modal_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func close_note() -> void:
	_note_overlay.visible = false
	is_modal_open = false

func show_toast(msg: String, duration: float = 3.5) -> void:
	_lbl_toast.text = msg
	_lbl_toast.visible = true
	_toast_timer = duration

func set_objective(text: String) -> void:
	_lbl_objective.text = "الهدف: " + text

func set_interact_prompt(visible_now: bool, prompt_text: String = "") -> void:
	_interact_panel.visible = visible_now and not is_modal_open
	if visible_now:
		var key_tag: String = "[✕]  " if _use_ps_prompts else "[E]  "
		_interact_btn.text = key_tag + prompt_text

func update_quality_button(label_txt: String) -> void:
	var tr: Node = get_meta("top_right_container", null)
	if tr != null and tr.has_meta("qual_btn"):
		var b: Button = tr.get_meta("qual_btn") as Button
		if b != null:
			b.text = "الجرافيك: " + label_txt

func play_fade_sequence(title: String, subtitle: String, hold_sec: float = 2.0, on_mid: Callable = Callable()) -> void:
	_fade_title.text = title
	_fade_sub.text = subtitle
	_fade_rect.visible = true
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 1.0, 0.65)
	if on_mid.is_valid():
		tw.tween_callback(on_mid)
	tw.tween_interval(hold_sec)
	tw.tween_property(_fade_rect, "color:a", 0.0, 1.1)
	tw.tween_callback(func(): _fade_rect.visible = false)

func fade_in_intro() -> void:
	_fade_rect.visible = true
	_fade_rect.color.a = 1.0
	var tw := create_tween()
	tw.tween_interval(2.0)
	tw.tween_property(_fade_rect, "color:a", 0.0, 1.5)
	tw.tween_callback(func(): _fade_rect.visible = false)

func update_hud_stats(gfx: RiftGraphics, player: RiftPlayerController) -> void:
	if gfx != null:
		_lbl_time.text = "اليوم %d  •  %s  %s" % [gfx.day_count, gfx.get_time_period_arabic(), gfx.get_clock_string()]
	if player != null:
		_bar_hp.value = player.health
		_bar_stam.value = player.stamina
		_bar_fat.value = 100.0 - player.fatigue
		var st: Dictionary = player.weapon_stats[player.active_weapon_key] as Dictionary
		_lbl_weapon.text = str(st["name"])
		_lbl_ammo.text = "%d / %d" % [int(st["mag"]), int(st["res"])]
		if player.noise_level > 60.0:
			_lbl_noise.text = "  ضوضاء عالية!"
			_lbl_noise.add_theme_color_override("font_color", Color(1.0, 0.36, 0.28))
		elif player.noise_level > 22.0:
			_lbl_noise.text = "  صوت متوسط"
			_lbl_noise.add_theme_color_override("font_color", Color(0.98, 0.80, 0.34))
		else:
			_lbl_noise.text = "  تسلل هادئ" if player.is_crouched else "  هدوء"
			_lbl_noise.add_theme_color_override("font_color", Color(0.62, 0.90, 0.68))

func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_lbl_toast.visible = false
	if _hit_timer > 0.0:
		_hit_timer -= delta
		if _hit_timer <= 0.0 and _hit_lbl != null:
			_hit_lbl.visible = false
	if _damage_flash > 0.0:
		_damage_flash = maxf(0.0, _damage_flash - delta * 1.8)
	if _glitch_intensity > 0.0:
		_glitch_intensity = maxf(0.0, _glitch_intensity - delta * 1.45)
	if _glitch_mat != null:
		_glitch_mat.set_shader_parameter("glitch_strength", _glitch_intensity)
	if _blood_rect != null:
		var low_hp_pulse: float = 0.0
		if _bar_hp != null and _bar_hp.value < 36.0 and _bar_hp.value > 0.0:
			low_hp_pulse = (0.14 + 0.12 * sin(float(Time.get_ticks_msec()) * 0.008)) * (1.0 - _bar_hp.value / 36.0)
		_blood_rect.color.a = clampf(_damage_flash * 0.42 + low_hp_pulse, 0.0, 0.56)

func _input(event: InputEvent) -> void:
	if is_modal_open:
		return
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.pressed:
			if st.position.x < vp_size.x * 0.42 and _joy_touch_id == -1:
				_joy_touch_id = st.index
				_joy_center = _joy_bg.global_position + _joy_bg.size * 0.5
				_update_joystick(st.position)
			elif st.position.x >= vp_size.x * 0.42 and _look_touch_id == -1:
				# Ignore touches directly over bottom-right action buttons
				if not (st.position.x > vp_size.x - 240.0 and st.position.y > vp_size.y - 200.0):
					_look_touch_id = st.index
					_look_last_pos = st.position
		else:
			if st.index == _joy_touch_id:
				_joy_touch_id = -1
				touch_move_vec = Vector2.ZERO
				_joy_knob.position = Vector2(48, 48)
			elif st.index == _look_touch_id:
				_look_touch_id = -1
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event as InputEventScreenDrag
		if sd.index == _joy_touch_id:
			_update_joystick(sd.position)
		elif sd.index == _look_touch_id:
			touch_look_delta += (sd.position - _look_last_pos) * 1.45
			_look_last_pos = sd.position

func _update_joystick(pos: Vector2) -> void:
	var diff: Vector2 = pos - _joy_center
	var max_r: float = 64.0
	var clamped: Vector2 = diff.limit_length(max_r)
	_joy_knob.position = Vector2(48, 48) + clamped
	var raw_len: float = clamped.length() / max_r
	if raw_len < 0.14:
		touch_move_vec = Vector2.ZERO
	else:
		# Smooth gradual curve: gentle thumb drag = calm walk, full push = steady walk (sprint ONLY via Sprint button!)
		var norm_len: float = clampf((raw_len - 0.14) / 0.86, 0.0, 1.0)
		var curved: float = norm_len * (0.45 + 0.55 * norm_len)
		touch_move_vec = clamped.normalized() * curved

func _mk_bar(col: Color, val: float) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.min_value = 0.0; pb.max_value = 100.0; pb.value = val
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, 7)
	var bg := StyleBoxFlat.new(); bg.bg_color = Color(0.16, 0.16, 0.16, 0.8); bg.set_corner_radius_all(3)
	var fg := StyleBoxFlat.new(); fg.bg_color = col; fg.set_corner_radius_all(3)
	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fg)
	return pb

func _mk_pill_btn(txt: String, bg_col: Color, fsize: int) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	var st := StyleBoxFlat.new()
	st.bg_color = bg_col
	st.border_color = Color(0.90, 0.78, 0.56, 0.45)
	st.set_border_width_all(1)
	st.set_corner_radius_all(8)
	st.set_content_margin_all(7)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_color_override("font_color", Color(0.96, 0.94, 0.90))
	_apply_font(b, fsize)
	return b

func _mk_round_btn(txt: String, bg_col: Color, sz: int, fsize: int) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(sz, sz)
	var st := StyleBoxFlat.new()
	st.bg_color = bg_col
	st.border_color = Color(1.0, 0.92, 0.76, 0.52)
	st.set_border_width_all(2)
	st.set_corner_radius_all(sz / 2)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_color_override("font_color", Color(1, 1, 1))
	_apply_font(b, fsize)
	return b

func _build_death_screen(root: Control) -> void:
	_death_overlay = ColorRect.new()
	_death_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_death_overlay.color = Color(0.08, 0.01, 0.01, 0.88)
	_death_overlay.visible = false
	root.add_child(_death_overlay)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_CENTER)
	vb.offset_left = -240; vb.offset_right = 240
	vb.offset_top = -95; vb.offset_bottom = 95
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 16)
	_death_overlay.add_child(vb)

	var t := Label.new()
	t.text = "سقطتَ في الهُوّة"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_color", Color(0.95, 0.22, 0.16))
	_apply_font(t, 34)
	vb.add_child(t)

	var sub := Label.new()
	sub.text = "البرّية لا ترحم من يفقد تركيزه..."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", Color(0.86, 0.82, 0.78))
	_apply_font(sub, 16)
	vb.add_child(sub)

	var btn := _mk_pill_btn("العودة لآخر نقطة أمان", Color(0.58, 0.16, 0.12, 0.96), 18)
	btn.pressed.connect(func():
		hide_death_screen()
		respawn_requested.emit()
	)
	vb.add_child(btn)

func show_death_screen() -> void:
	if _death_overlay != null:
		_death_overlay.visible = true
	is_modal_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func hide_death_screen() -> void:
	if _death_overlay != null:
		_death_overlay.visible = false
	is_modal_open = false

func flash_damage() -> void:
	_damage_flash = 1.0

func show_hitmarker(is_headshot: bool) -> void:
	if _hit_lbl == null:
		return
	_hit_lbl.add_theme_color_override("font_color", Color(1.0, 0.18, 0.14) if is_headshot else Color(1.0, 0.98, 0.90))
	_hit_lbl.visible = true
	_hit_timer = 0.22

func set_danger_banner(visible_now: bool, text: String = "") -> void:
	if _danger_lbl == null:
		return
	_danger_lbl.visible = visible_now and not is_modal_open
	if visible_now:
		_danger_lbl.text = text

func _build_drive_hud(root: Control) -> void:
	_drive_panel = PanelContainer.new()
	_drive_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_drive_panel.offset_left = -235; _drive_panel.offset_right = -24
	_drive_panel.offset_top = -238; _drive_panel.offset_bottom = -132
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.08, 0.09, 0.10, 0.82)
	st.border_color = Color(0.92, 0.72, 0.34, 0.72)
	st.set_border_width_all(2)
	st.set_corner_radius_all(10)
	st.set_content_margin_all(10)
	_drive_panel.add_theme_stylebox_override("panel", st)
	_drive_panel.visible = false
	root.add_child(_drive_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_drive_panel.add_child(vb)

	_lbl_speed = Label.new()
	_lbl_speed.text = "0 كم/س  •  وقود 100%"
	_lbl_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_speed.add_theme_color_override("font_color", Color(1.0, 0.86, 0.44))
	_apply_font(_lbl_speed, 16)
	vb.add_child(_lbl_speed)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	vb.add_child(hb)

	_btn_car_horn = _mk_pill_btn("بوري [B]", Color(0.24, 0.22, 0.16, 0.9), 12)
	_btn_car_horn.pressed.connect(func(): horn_pressed.emit())
	hb.add_child(_btn_car_horn)

	_btn_car_sleep = _mk_pill_btn("نوم بالسيارة [V]", Color(0.18, 0.32, 0.44, 0.92), 12)
	_btn_car_sleep.pressed.connect(func(): sleep_in_car_pressed.emit())
	hb.add_child(_btn_car_sleep)

	var btn_exit := _mk_pill_btn("نزول من السيارة [E]", Color(0.56, 0.20, 0.14, 0.92), 13)
	btn_exit.pressed.connect(func(): interact_pressed.emit())
	vb.add_child(btn_exit)

func _build_finale_screen(root: Control) -> void:
	_finale_overlay = ColorRect.new()
	_finale_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_finale_overlay.color = Color(0.03, 0.04, 0.06, 0.94)
	_finale_overlay.visible = false
	root.add_child(_finale_overlay)

	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -290; card.offset_right = 290
	card.offset_top = -205; card.offset_bottom = 205
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.10, 0.09, 0.08, 0.98)
	st.border_color = Color(0.95, 0.74, 0.34, 0.95)
	st.set_border_width_all(2)
	st.set_corner_radius_all(14)
	st.set_content_margin_all(22)
	card.add_theme_stylebox_override("panel", st)
	_finale_overlay.add_child(card)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	_finale_title_lbl = Label.new()
	_finale_title_lbl.text = "[ تحذير النظام ] تم اختراق حدود الطبقة 01"
	_finale_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_finale_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.28, 0.22))
	_apply_font(_finale_title_lbl, 23)
	vb.add_child(_finale_title_lbl)

	_finale_sub_lbl = Label.new()
	_finale_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_finale_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_finale_sub_lbl.text = "اخترقتَ حاجز الجرف الشرقي بسيارة البعثة... وفجأة تجمّدت السماء وانشقّ الأفق بصوت كهرباء حاد!\n\n«اجتزتَ الاختبار الأول... جاري نقل وعيك قسراً إلى الطبقة 02: غابة الضباب الميتة»"
	_finale_sub_lbl.add_theme_color_override("font_color", Color(0.90, 0.88, 0.84))
	_apply_font(_finale_sub_lbl, 15)
	vb.add_child(_finale_sub_lbl)

	_finale_stats_lbl = Label.new()
	_finale_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_finale_stats_lbl.add_theme_color_override("font_color", Color(0.62, 0.94, 0.74))
	_apply_font(_finale_stats_lbl, 15)
	vb.add_child(_finale_stats_lbl)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 12)
	vb.add_child(hb)

	_btn_next_layer = _mk_pill_btn("الدخول إلى الطبقة 02: غابة الضباب ➔", Color(0.68, 0.16, 0.14, 0.98), 16)
	_btn_next_layer.pressed.connect(func():
		_finale_overlay.visible = false
		is_modal_open = false
		next_layer_requested.emit()
	)
	vb.add_child(_btn_next_layer)

	var b_roam := _mk_pill_btn("استكشاف حر بالسيارة", Color(0.18, 0.50, 0.30, 0.96), 15)
	b_roam.pressed.connect(func():
		_finale_overlay.visible = false
		is_modal_open = false
		free_roam_requested.emit()
	)
	hb.add_child(b_roam)

	var b_rep := _mk_pill_btn("إعادة الفصل الأول", Color(0.56, 0.34, 0.14, 0.96), 16)
	b_rep.pressed.connect(func():
		_finale_overlay.visible = false
		is_modal_open = false
		replay_chapter_requested.emit()
	)
	hb.add_child(b_rep)

func set_driving_mode(driving: bool, speed_kmh: int = 0, fuel_pct: float = 100.0) -> void:
	if _drive_panel != null:
		_drive_panel.visible = driving
	if _crosshair != null:
		_crosshair.visible = not driving
	for fb in _foot_btns:
		if fb != null:
			fb.visible = (not driving) and (not _hide_touch_ui)
	if driving and _lbl_speed != null:
		_lbl_speed.text = "%d كم/س  •  وقود %d%%" % [speed_kmh, int(round(fuel_pct))]
	if _btn_car_horn != null:
		_btn_car_horn.text = "بوري [R1]" if _use_ps_prompts else "بوري [B]"
	if _btn_car_sleep != null:
		_btn_car_sleep.text = "نوم بالسيارة [□]" if _use_ps_prompts else "نوم بالسيارة [V]"

func update_survival_backpack(player: RiftPlayerController, compass_text: String) -> void:
	if _lbl_compass != null:
		_lbl_compass.text = compass_text
	if _lbl_bag != null and player != null:
		var parts_str: String = ""
		if player.has_fuel_can: parts_str += "  •  ⛽ بنزين"
		if player.has_battery: parts_str += "  •  🔋 بطارية"
		_lbl_bag.text = "الحقيبة: إسعافات %d  •  لحم نيء %d  •  مشوي %d%s" % [player.medkits, player.raw_meat, player.cooked_meat, parts_str]
	if _btn_heal != null and player != null:
		_btn_heal.text = "علاج(%d)" % player.get_total_heal_items()

func hide_finale_screen() -> void:
	if _finale_overlay != null:
		_finale_overlay.visible = false
	is_modal_open = false

func set_custom_intro(title_txt: String, sub_txt: String) -> void:
	if _fade_title != null: _fade_title.text = title_txt
	if _fade_sub != null: _fade_sub.text = sub_txt

func set_custom_clock(txt: String) -> void:
	if _lbl_time != null: _lbl_time.text = txt

func configure_finale_text(title_txt: String, sub_txt: String, next_btn_txt: String, show_next: bool = true) -> void:
	if _finale_title_lbl != null: _finale_title_lbl.text = title_txt
	if _finale_sub_lbl != null: _finale_sub_lbl.text = sub_txt
	if _btn_next_layer != null:
		_btn_next_layer.text = next_btn_txt
		_btn_next_layer.visible = show_next

func show_finale_screen(days: int, kills: int, notes: int) -> void:
	if _finale_stats_lbl != null:
		_finale_stats_lbl.text = "الأيام: %d   •   المفترسات المصطادة: %d   •   المذكرات: %d / 3" % [days, kills, notes]
	if _finale_overlay != null:
		_finale_overlay.visible = true
	is_modal_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _build_gamepad_modal(root: Control) -> void:
	_gp_overlay = ColorRect.new()
	_gp_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_gp_overlay.color = Color(0.0, 0.0, 0.0, 0.80)
	_gp_overlay.visible = false
	root.add_child(_gp_overlay)

	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -355; card.offset_right = 355
	card.offset_top = -275; card.offset_bottom = 275
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.08, 0.10, 0.14, 0.98)
	st.border_color = Color(0.32, 0.66, 0.98, 0.92)
	st.set_border_width_all(2)
	st.set_corner_radius_all(14)
	st.set_content_margin_all(16)
	card.add_theme_stylebox_override("panel", st)
	_gp_overlay.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)

	var title := Label.new()
	title.text = "ضبط وتخصيص أزرار يد البلايستيشن (PS3 / PS4 / PS5)"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(0.62, 0.86, 1.0))
	_apply_font(title, 18)
	vb.add_child(title)

	_gp_status_lbl = Label.new()
	_gp_status_lbl.text = "الحالة: في انتظار توصيل اليد"
	_gp_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gp_status_lbl.add_theme_color_override("font_color", Color(0.98, 0.80, 0.42))
	_apply_font(_gp_status_lbl, 13)
	vb.add_child(_gp_status_lbl)

	# Row 1: Profile Switcher + Re-Calibrate
	var row1 := HBoxContainer.new()
	row1.alignment = BoxContainer.ALIGNMENT_CENTER
	row1.add_theme_constant_override("separation", 8)
	vb.add_child(row1)

	_gp_profile_btn = _mk_pill_btn("نمط اليد: قياسي", Color(0.20, 0.36, 0.62, 0.96), 13)
	_gp_profile_btn.pressed.connect(func(): gamepad_profile_cycle_requested.emit())
	row1.add_child(_gp_profile_btn)

	var btn_cal := _mk_pill_btn("معايرة السكوب والعصا", Color(0.54, 0.34, 0.14, 0.96), 13)
	btn_cal.pressed.connect(func(): gamepad_calibrate_requested.emit())
	row1.add_child(btn_cal)

	# Row 2: Enable / Rumble / Touch UI
	var row2 := HBoxContainer.new()
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	row2.add_theme_constant_override("separation", 8)
	vb.add_child(row2)

	_gp_toggle_btn = _mk_pill_btn("يد التحكم: مفعّل", Color(0.16, 0.46, 0.28, 0.95), 12)
	_gp_toggle_btn.pressed.connect(func(): gamepad_toggle_requested.emit())
	row2.add_child(_gp_toggle_btn)

	_gp_rumble_btn = _mk_pill_btn("الاهتزاز: مفعّل", Color(0.18, 0.34, 0.54, 0.95), 12)
	_gp_rumble_btn.pressed.connect(func(): rumble_toggle_requested.emit())
	row2.add_child(_gp_rumble_btn)

	_gp_touch_btn = _mk_pill_btn("أزرار اللمس: ظاهرة", Color(0.24, 0.22, 0.20, 0.95), 12)
	_gp_touch_btn.pressed.connect(func(): set_touch_ui_hidden(not _hide_touch_ui))
	row2.add_child(_gp_touch_btn)

	vb.add_child(HSeparator.new())

	var hint := Label.new()
	hint.text = "لتغيير أي زر: اضغط على الوظيفة بالماوس ثم اضغط الزر الذي تريده في يد البلايستيشن:"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_color", Color(0.84, 0.88, 0.92))
	_apply_font(hint, 12)
	vb.add_child(hint)

	# Interactive 2-column Remap Grid (covers all 9 gameplay actions!)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 6)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(grid)

	_gp_remap_btns.clear()
	for act_key in RiftGamepad.ACTION_ORDER:
		var lbl_ar: String = str(RiftGamepad.ACTION_ARABIC.get(act_key, act_key))
		var rb := _mk_pill_btn(lbl_ar + "  :  ---", Color(0.14, 0.16, 0.21, 0.95), 13)
		rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bound_act: String = act_key
		rb.pressed.connect(func(): gamepad_remap_requested.emit(bound_act))
		grid.add_child(rb)
		_gp_remap_btns[act_key] = rb

	_gp_live_lbl = Label.new()
	_gp_live_lbl.text = "اختبار مباشر: اضغط أي زر في اليد ليظهر رقمه هنا"
	_gp_live_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gp_live_lbl.add_theme_color_override("font_color", Color(0.56, 0.96, 0.72))
	_apply_font(_gp_live_lbl, 13)
	vb.add_child(_gp_live_lbl)

	var close_btn := _mk_pill_btn("حفظ وإغلاق [Esc]", Color(0.18, 0.48, 0.78, 0.98), 15)
	close_btn.pressed.connect(close_gamepad_modal)
	vb.add_child(close_btn)

func is_gamepad_modal_open() -> bool:
	return _gp_overlay != null and _gp_overlay.visible

func toggle_gamepad_modal() -> void:
	if is_gamepad_modal_open():
		close_gamepad_modal()
	else:
		if _gp_overlay != null:
			_gp_overlay.visible = true
			is_modal_open = true
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func close_gamepad_modal() -> void:
	if _gp_overlay != null:
		_gp_overlay.visible = false
	if (_note_overlay == null or not _note_overlay.visible) and (_death_overlay == null or not _death_overlay.visible) and (_finale_overlay == null or not _finale_overlay.visible):
		is_modal_open = false

func set_touch_ui_hidden(hide_now: bool) -> void:
	_hide_touch_ui = hide_now
	for n in _touch_all_nodes:
		if n != null:
			n.visible = not hide_now
	if _gp_touch_btn != null:
		_gp_touch_btn.text = "أزرار اللمس: مخفية" if hide_now else "أزرار اللمس: ظاهرة"

func set_gamepad_live_text(msg: String) -> void:
	if _gp_live_lbl != null:
		_gp_live_lbl.text = msg

func update_gamepad_ui(gp: RiftGamepad) -> void:
	if gp == null:
		return
	var connected: bool = gp.is_connected_pad()
	var enabled: bool = gp.enabled
	var rumble_on: bool = gp.rumble_enabled
	var joy_name: String = gp.get_joy_name()

	_use_ps_prompts = connected and enabled
	if _btn_gp_top != null:
		if not enabled:
			_btn_gp_top.text = "يد PS: متوقفة"
		elif connected:
			_btn_gp_top.text = "يد PS: متصلة ✓"
		else:
			_btn_gp_top.text = "يد PS: غير متصلة"
	if _gp_status_lbl != null:
		if connected and enabled:
			_gp_status_lbl.text = "متصلة: %s  |  النمط: %s" % [joy_name, gp.get_profile_label()]
			_gp_status_lbl.add_theme_color_override("font_color", Color(0.45, 0.95, 0.58))
		elif connected and not enabled:
			_gp_status_lbl.text = "متصلة ولكن متوقفة من الإعدادات (" + joy_name + ")"
			_gp_status_lbl.add_theme_color_override("font_color", Color(0.95, 0.56, 0.36))
		else:
			_gp_status_lbl.text = "غير متصلة — وصّل يد البلايستيشن باللابتوب (USB أو بلوتوث)"
			_gp_status_lbl.add_theme_color_override("font_color", Color(0.98, 0.80, 0.42))
	if _gp_profile_btn != null:
		_gp_profile_btn.text = "نمط اليد: " + gp.get_profile_label()
	if _gp_toggle_btn != null:
		_gp_toggle_btn.text = "يد التحكم: مفعّل" if enabled else "يد التحكم: متوقف"
	if _gp_rumble_btn != null:
		_gp_rumble_btn.text = "الاهتزاز: مفعّل" if rumble_on else "الاهتزاز: متوقف"

	# Refresh every remap button label!
	for act_key in _gp_remap_btns.keys():
		var rb: Button = _gp_remap_btns[act_key] as Button
		if rb == null:
			continue
		var ar: String = str(RiftGamepad.ACTION_ARABIC.get(act_key, act_key))
		if gp.waiting_remap_action == act_key:
			rb.text = ">>> اضغط الزر في اليد الآن... <<<"
			rb.add_theme_color_override("font_color", Color(1.0, 0.86, 0.24))
		else:
			rb.text = "%s  :  [ %s ]" % [ar, gp.get_action_bind_label(act_key)]
			rb.add_theme_color_override("font_color", Color(0.96, 0.95, 0.92))

func _build_glitch_overlay(root: Control) -> void:
	_glitch_rect = ColorRect.new()
	_glitch_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_glitch_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glitch_rect.color = Color(1, 1, 1, 1)

	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;

uniform float glitch_strength : hint_range(0.0, 1.0) = 0.0;
uniform float vignette_darkness : hint_range(0.0, 1.0) = 0.28;

float hash12(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	// Subtle cinematic psychological horror vignette (always softly present)
	vec2 c = uv - vec2(0.5);
	float vig = smoothstep(0.32, 0.84, length(c)) * vignette_darkness;

	vec4 out_col = vec4(0.0, 0.0, 0.0, vig);

	if (glitch_strength > 0.01) {
		float t = floor(TIME * 24.0);
		float band = floor(uv.y * 38.0);
		float rnd = hash12(vec2(band, t));
		float tear = step(1.0 - glitch_strength * 0.52, rnd);

		// Horizontal crimson/cyan scanline interference & static grain
		float scan = sin(uv.y * 360.0 + TIME * 40.0) * 0.5 + 0.5;
		float grain = hash12(uv * 220.0 + vec2(t * 1.7, t * 3.1));

		vec3 glitch_rgb = mix(vec3(0.95, 0.14, 0.16), vec3(0.16, 0.88, 0.96), step(0.5, hash12(vec2(band + 7.0, t))));
		float alpha = (tear * 0.42 + grain * 0.16 + scan * 0.08) * glitch_strength;
		out_col.rgb = mix(out_col.rgb, glitch_rgb, clamp(alpha * 2.2, 0.0, 1.0));
		out_col.a = clamp(max(vig, alpha), 0.0, 0.82);
	}
	COLOR = out_col;
}
"""
	_glitch_mat = ShaderMaterial.new()
	_glitch_mat.shader = sh
	_glitch_rect.material = _glitch_mat
	root.add_child(_glitch_rect)

func trigger_glitch(strength: float = 0.65) -> void:
	_glitch_intensity = clampf(maxf(_glitch_intensity, strength), 0.0, 1.0)
	if _glitch_mat != null:
		_glitch_mat.set_shader_parameter("glitch_strength", _glitch_intensity)

func set_horror_vignette(darkness: float) -> void:
	if _glitch_mat != null:
		_glitch_mat.set_shader_parameter("vignette_darkness", clampf(darkness, 0.22, 0.72))
