extends Node
class_name RiftGamepad

# ==================== THE RIFT (الهُوّة) — UNIVERSAL PLAYSTATION CONTROLLER ENGINE ====================
# Fixes ALL Windows PlayStation / PS3 / PS4 / PS5 / DirectInput USB controller bugs:
#   1. Auto-calibrates resting trigger baselines (axes 4..9) so Scope/ADS NEVER locks on at connect!
#   2. Supports 3 instant presets: Standard (PS4/PS5/XInput), DirectInput USB/PS3, and Classic PS3 (L1/R1)
#   3. Live 1-click interactive remapping for EVERY action (both digital buttons AND analog triggers)
#   4. Persists user's custom mapping to user://rift_gamepad_cfg.json automatically

signal connection_changed(connected: bool, joy_name: String)
signal action_triggered(action_name: String)
signal remap_completed(action_name: String, bind_label: String)
signal live_input_detected(desc: String)

enum ProfileMode { STANDARD = 0, DIRECT_INPUT_PS = 1, CLASSIC_PS3_L1R1 = 2 }

const CFG_PATH: String = "user://rift_gamepad_cfg.json"
const ACTION_ORDER: Array[String] = ["fire", "aim", "interact", "crouch", "reload", "switch", "flashlight", "heal", "sprint"]
const ACTION_ARABIC: Dictionary = {
	"fire": "إطلاق النار / بنزين",
	"aim": "تصويب (سكوب) / فرامل",
	"interact": "تفاعل / التقاط / ركوب",
	"crouch": "تسلل (انحناء)",
	"reload": "تعمير / نوم بالسيارة",
	"switch": "تبديل السلاح / السيارة",
	"flashlight": "الكشاف / أنوار السيارة",
	"heal": "علاج سريع / بوري",
	"sprint": "جري سريع / تيربو",
	"menu": "قائمة إعدادات اليد"
}

var enabled: bool = true
var rumble_enabled: bool = true
var device_id: int = -1
var profile_mode: int = ProfileMode.STANDARD
var deadzone: float = 0.17
var look_sensitivity: float = 460.0

# bindings[action] = {"type": "btn"|"axis", "id": int, "alt_type": ""|"btn"|"axis", "alt_id": int}
var bindings: Dictionary = {}

# Auto-calibrated resting axis baselines (eliminates stuck +1.0 / -1.0 trigger auto-scope forever!)
var _axis_rest: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _calib_timer: float = 0.0
var _axis_prev_pressed: Dictionary = {}
var _btn_prev_pressed: Dictionary = {}

# Interactive remap state
var waiting_remap_action: String = ""
var _remap_cooldown: float = 0.0
var last_input_label: String = "اضغط أي زر في اليد للاختبار..."

func _ready() -> void:
	if not Input.joy_connection_changed.is_connected(_on_joy_conn):
		Input.joy_connection_changed.connect(_on_joy_conn)
	var pads: Array[int] = Input.get_connected_joypads()
	if not pads.is_empty():
		device_id = pads[0]
		_auto_detect_or_load_profile()
		start_calibration(0.45)
	else:
		apply_profile(ProfileMode.STANDARD, false)

func _on_joy_conn(dev: int, connected: bool) -> void:
	if connected:
		device_id = dev
		_auto_detect_or_load_profile()
		start_calibration(0.55)
		connection_changed.emit(true, get_joy_name())
	else:
		var pads: Array[int] = Input.get_connected_joypads()
		device_id = pads[0] if not pads.is_empty() else -1
		if device_id != -1:
			start_calibration(0.35)
		connection_changed.emit(device_id != -1, get_joy_name())

func _auto_detect_or_load_profile() -> void:
	if _load_saved_config():
		return
	var known: bool = Input.is_joy_known(device_id)
	var low_name: String = Input.get_joy_name(device_id).to_lower()
	var looks_direct_ps: bool = (
		(not known) or
		low_name.contains("twin usb") or
		low_name.contains("generic") or
		low_name.contains("usb joystick") or
		low_name.contains("usb gamepad") or
		(low_name.contains("playstation(r)3") and not low_name.contains("xinput"))
	)
	if looks_direct_ps:
		apply_profile(ProfileMode.DIRECT_INPUT_PS, false)
	else:
		apply_profile(ProfileMode.STANDARD, false)

func is_connected_pad() -> bool:
	return device_id != -1

func is_active() -> bool:
	return enabled and device_id != -1

func get_joy_name() -> String:
	if device_id == -1:
		return ""
	return Input.get_joy_name(device_id)

func get_profile_label() -> String:
	match profile_mode:
		ProfileMode.STANDARD:
			return "قياسي (PS4/PS5/XInput)"
		ProfileMode.DIRECT_INPUT_PS:
			return "USB / PS3 مباشر"
		_:
			return "كلاسيك PS3 (L1/R1)"

func cycle_profile() -> void:
	var next_m: int = (profile_mode + 1) % 3
	apply_profile(next_m, true)
	start_calibration(0.35)

func start_calibration(duration: float = 0.45) -> void:
	_calib_timer = duration
	_sample_axis_baselines()

func _sample_axis_baselines() -> void:
	if device_id == -1:
		return
	for a in range(10):
		var v: float = Input.get_joy_axis(device_id, a as JoyAxis)
		if a >= 4:
			# Triggers / extra axes: record exact resting value (0.0, -1.0, or +1.0!)
			_axis_rest[a] = v
		else:
			# Analog sticks: only record slight center drift if near center
			_axis_rest[a] = v if absf(v) < 0.25 else 0.0

func apply_profile(mode: int, save_now: bool = true) -> void:
	profile_mode = clampi(mode, 0, 2)
	var known: bool = (device_id == -1) or Input.is_joy_known(device_id)

	if profile_mode == ProfileMode.STANDARD:
		bindings = {
			"fire":       {"type": "axis", "id": JOY_AXIS_TRIGGER_RIGHT, "alt_type": "", "alt_id": -1},
			"aim":        {"type": "axis", "id": JOY_AXIS_TRIGGER_LEFT,  "alt_type": "", "alt_id": -1},
			"interact":   {"type": "btn",  "id": JOY_BUTTON_A, "alt_type": "", "alt_id": -1},
			"crouch":     {"type": "btn",  "id": JOY_BUTTON_B, "alt_type": "", "alt_id": -1},
			"reload":     {"type": "btn",  "id": JOY_BUTTON_X, "alt_type": "", "alt_id": -1},
			"switch":     {"type": "btn",  "id": JOY_BUTTON_Y, "alt_type": "", "alt_id": -1},
			"flashlight": {"type": "btn",  "id": JOY_BUTTON_LEFT_SHOULDER,  "alt_type": "btn", "alt_id": JOY_BUTTON_DPAD_UP},
			"heal":       {"type": "btn",  "id": JOY_BUTTON_RIGHT_SHOULDER, "alt_type": "btn", "alt_id": JOY_BUTTON_DPAD_DOWN},
			"sprint":     {"type": "btn",  "id": JOY_BUTTON_LEFT_STICK, "alt_type": "", "alt_id": -1},
			"menu":       {"type": "btn",  "id": JOY_BUTTON_START, "alt_type": "", "alt_id": -1}
		}
	elif profile_mode == ProfileMode.DIRECT_INPUT_PS:
		# Classic Windows DirectInput PlayStation USB / DualShock 3 layout:
		# 0=△, 1=○, 2=✕, 3=□, 4=L1, 5=R1, 6=L2, 7=R2, 8=Select, 9=Start, 10=L3, 11=R3
		bindings = {
			"fire":       {"type": "btn", "id": 7, "alt_type": "axis", "alt_id": JOY_AXIS_TRIGGER_RIGHT},
			"aim":        {"type": "btn", "id": 6, "alt_type": "axis", "alt_id": JOY_AXIS_TRIGGER_LEFT},
			"interact":   {"type": "btn", "id": 2, "alt_type": "", "alt_id": -1},
			"crouch":     {"type": "btn", "id": 1, "alt_type": "", "alt_id": -1},
			"reload":     {"type": "btn", "id": 3, "alt_type": "", "alt_id": -1},
			"switch":     {"type": "btn", "id": 0, "alt_type": "", "alt_id": -1},
			"flashlight": {"type": "btn", "id": 4, "alt_type": "btn", "alt_id": JOY_BUTTON_DPAD_UP},
			"heal":       {"type": "btn", "id": 5, "alt_type": "btn", "alt_id": JOY_BUTTON_DPAD_DOWN},
			"sprint":     {"type": "btn", "id": 10, "alt_type": "", "alt_id": -1},
			"menu":       {"type": "btn", "id": 9, "alt_type": "", "alt_id": -1}
		}
	else:
		# Classic PS3 Shooter Layout: L1 = Aim (Scope), R1 = Shoot (Fire)!
		if known:
			bindings = {
				"fire":       {"type": "btn",  "id": JOY_BUTTON_RIGHT_SHOULDER, "alt_type": "axis", "alt_id": JOY_AXIS_TRIGGER_RIGHT},
				"aim":        {"type": "btn",  "id": JOY_BUTTON_LEFT_SHOULDER,  "alt_type": "axis", "alt_id": JOY_AXIS_TRIGGER_LEFT},
				"interact":   {"type": "btn",  "id": JOY_BUTTON_A, "alt_type": "", "alt_id": -1},
				"crouch":     {"type": "btn",  "id": JOY_BUTTON_B, "alt_type": "", "alt_id": -1},
				"reload":     {"type": "btn",  "id": JOY_BUTTON_X, "alt_type": "", "alt_id": -1},
				"switch":     {"type": "btn",  "id": JOY_BUTTON_Y, "alt_type": "", "alt_id": -1},
				"flashlight": {"type": "btn",  "id": JOY_BUTTON_DPAD_UP,   "alt_type": "btn", "alt_id": JOY_BUTTON_BACK},
				"heal":       {"type": "btn",  "id": JOY_BUTTON_DPAD_DOWN, "alt_type": "btn", "alt_id": JOY_BUTTON_RIGHT_STICK},
				"sprint":     {"type": "btn",  "id": JOY_BUTTON_LEFT_STICK, "alt_type": "", "alt_id": -1},
				"menu":       {"type": "btn",  "id": JOY_BUTTON_START, "alt_type": "", "alt_id": -1}
			}
		else:
			bindings = {
				"fire":       {"type": "btn", "id": 5, "alt_type": "btn", "alt_id": 7},
				"aim":        {"type": "btn", "id": 4, "alt_type": "btn", "alt_id": 6},
				"interact":   {"type": "btn", "id": 2, "alt_type": "", "alt_id": -1},
				"crouch":     {"type": "btn", "id": 1, "alt_type": "", "alt_id": -1},
				"reload":     {"type": "btn", "id": 3, "alt_type": "", "alt_id": -1},
				"switch":     {"type": "btn", "id": 0, "alt_type": "", "alt_id": -1},
				"flashlight": {"type": "btn", "id": 6, "alt_type": "btn", "alt_id": JOY_BUTTON_DPAD_UP},
				"heal":       {"type": "btn", "id": 7, "alt_type": "btn", "alt_id": JOY_BUTTON_DPAD_DOWN},
				"sprint":     {"type": "btn", "id": 10, "alt_type": "", "alt_id": -1},
				"menu":       {"type": "btn", "id": 9, "alt_type": "", "alt_id": -1}
			}

	if save_now:
		save_config()

func begin_remap(action_name: String) -> void:
	waiting_remap_action = action_name
	_remap_cooldown = 0.25

func cancel_remap() -> void:
	waiting_remap_action = ""

func _process(delta: float) -> void:
	if _remap_cooldown > 0.0:
		_remap_cooldown = maxf(0.0, _remap_cooldown - delta)

	if device_id == -1:
		return

	# Settle resting axis values cleanly right after connection
	if _calib_timer > 0.0:
		_calib_timer -= delta
		_sample_axis_baselines()
		return

	# Poll analog-axis bound discrete actions (e.g. if user remapped Flashlight/Interact to L2/R2)
	if is_active() and waiting_remap_action == "":
		for act in ["interact", "crouch", "reload", "switch", "flashlight", "heal", "sprint"]:
			if not bindings.has(act):
				continue
			var b: Dictionary = bindings[act] as Dictionary
			if str(b.get("type", "")) == "axis":
				var ax_id: int = int(b.get("id", -1))
				var now_on: bool = get_axis_trigger_strength(ax_id) > 0.55
				var was_on: bool = bool(_axis_prev_pressed.get(act, false))
				_axis_prev_pressed[act] = now_on
				if now_on and not was_on:
					action_triggered.emit(act)

func handle_input_event(event: InputEvent) -> bool:
	# Returns true if the event was consumed by gamepad logic (prevents Godot GUI from stealing buttons!)
	if event is InputEventJoypadButton:
		var jb: InputEventJoypadButton = event as InputEventJoypadButton
		if device_id == -1:
			device_id = jb.device
			_auto_detect_or_load_profile()
			start_calibration(0.25)
			connection_changed.emit(true, get_joy_name())

		if not jb.pressed:
			return false

		var bidx: int = jb.button_index
		last_input_label = "آخر زر مضغوط: %s (رقم %d)" % [format_bind_label("btn", bidx), bidx]
		live_input_detected.emit(last_input_label)

		# Live Remap Capture!
		if waiting_remap_action != "" and _remap_cooldown <= 0.0:
			var act: String = waiting_remap_action
			waiting_remap_action = ""
			bindings[act] = {"type": "btn", "id": bidx, "alt_type": "", "alt_id": -1}
			save_config()
			remap_completed.emit(act, format_bind_label("btn", bidx))
			return true

		if not enabled:
			return false

		# Check discrete mapped actions
		for act_k in bindings.keys():
			if act_k == "fire" or act_k == "aim":
				continue
			var b: Dictionary = bindings[act_k] as Dictionary
			var hit_main: bool = (str(b.get("type", "")) == "btn" and int(b.get("id", -1)) == bidx)
			var hit_alt: bool = (str(b.get("alt_type", "")) == "btn" and int(b.get("alt_id", -1)) == bidx)
			if hit_main or hit_alt:
				action_triggered.emit(act_k)
				return true

		# D-Pad Right / Left shortcuts (Time +3h / Quality)
		if bidx == JOY_BUTTON_DPAD_RIGHT:
			action_triggered.emit("time_ff")
			return true
		elif bidx == JOY_BUTTON_DPAD_LEFT:
			action_triggered.emit("quality")
			return true

		# Consume Fire/Aim digital button presses so GUI focus never steals them!
		for hold_k in ["fire", "aim"]:
			var hb: Dictionary = bindings.get(hold_k, {}) as Dictionary
			if (str(hb.get("type", "")) == "btn" and int(hb.get("id", -1)) == bidx) or (str(hb.get("alt_type", "")) == "btn" and int(hb.get("alt_id", -1)) == bidx):
				return true

		return false

	elif event is InputEventJoypadMotion:
		var jm: InputEventJoypadMotion = event as InputEventJoypadMotion
		if device_id == -1:
			device_id = jm.device
			_auto_detect_or_load_profile()
			start_calibration(0.35)
			connection_changed.emit(true, get_joy_name())

		# Live Remap Capture for Analog Triggers (axes 4..9)!
		if waiting_remap_action != "" and _remap_cooldown <= 0.0 and jm.axis >= 4 and jm.axis < 10:
			var rest: float = _axis_rest[jm.axis]
			if absf(jm.axis_value - rest) > 0.48:
				var act2: String = waiting_remap_action
				waiting_remap_action = ""
				bindings[act2] = {"type": "axis", "id": jm.axis, "alt_type": "", "alt_id": -1}
				save_config()
				last_input_label = "تم ربط محور: %s" % format_bind_label("axis", jm.axis)
				live_input_detected.emit(last_input_label)
				remap_completed.emit(act2, format_bind_label("axis", jm.axis))
				return true
		elif jm.axis >= 4 and jm.axis < 10 and _calib_timer <= 0.0:
			if absf(jm.axis_value - _axis_rest[jm.axis]) > 0.45:
				last_input_label = "محور نشط: %s (قيمة %.2f)" % [format_bind_label("axis", jm.axis), jm.axis_value]
				live_input_detected.emit(last_input_label)
	return false

func get_left_stick() -> Vector2:
	return _read_stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)

func get_right_stick() -> Vector2:
	return _read_stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)

func _read_stick(ax_x: JoyAxis, ax_y: JoyAxis) -> Vector2:
	if not is_active():
		return Vector2.ZERO
	var rx: float = Input.get_joy_axis(device_id, ax_x) - _axis_rest[int(ax_x)]
	var ry: float = Input.get_joy_axis(device_id, ax_y) - _axis_rest[int(ax_y)]
	var raw := Vector2(rx, ry)
	var mag: float = raw.length()
	if mag < deadzone:
		return Vector2.ZERO
	var scaled: float = clampf((mag - deadzone) / (1.0 - deadzone), 0.0, 1.0)
	return (raw / mag) * scaled

func get_axis_trigger_strength(axis_idx: int) -> float:
	if not is_active() or _calib_timer > 0.0 or axis_idx < 0 or axis_idx >= 10:
		return 0.0
	var raw: float = Input.get_joy_axis(device_id, axis_idx as JoyAxis)
	var rest: float = _axis_rest[axis_idx]
	var diff: float = absf(raw - rest)
	if diff < 0.28:
		return 0.0
	var span: float = 1.8 if absf(rest) > 0.72 else 0.92
	return clampf((diff - 0.22) / maxf(span - 0.22, 0.20), 0.0, 1.0)

func get_action_strength(action_name: String) -> float:
	if not is_active() or not bindings.has(action_name):
		return 0.0
	var b: Dictionary = bindings[action_name] as Dictionary
	var best: float = _eval_single_bind(str(b.get("type", "")), int(b.get("id", -1)))
	var alt_t: String = str(b.get("alt_type", ""))
	if alt_t != "":
		best = maxf(best, _eval_single_bind(alt_t, int(b.get("alt_id", -1))))
	return best

func _eval_single_bind(btype: String, bid: int) -> float:
	if bid < 0:
		return 0.0
	if btype == "btn":
		return 1.0 if Input.is_joy_button_pressed(device_id, bid as JoyButton) else 0.0
	elif btype == "axis":
		return get_axis_trigger_strength(bid)
	return 0.0

func rumble(weak: float, strong: float, dur: float) -> void:
	if is_active() and rumble_enabled:
		Input.start_joy_vibration(device_id, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), dur)

func get_action_bind_label(action_name: String) -> String:
	if not bindings.has(action_name):
		return "---"
	var b: Dictionary = bindings[action_name] as Dictionary
	return format_bind_label(str(b.get("type", "")), int(b.get("id", -1)))

func format_bind_label(btype: String, bid: int) -> String:
	if btype == "axis":
		match bid:
			JOY_AXIS_TRIGGER_LEFT:  return "L2 (محور)"
			JOY_AXIS_TRIGGER_RIGHT: return "R2 (محور)"
			_: return "محور %d" % bid
	if profile_mode == ProfileMode.DIRECT_INPUT_PS:
		match bid:
			0: return "△ (0)"
			1: return "○ (1)"
			2: return "✕ (2)"
			3: return "□ (3)"
			4: return "L1 (4)"
			5: return "R1 (5)"
			6: return "L2 (6)"
			7: return "R2 (7)"
			8: return "SELECT (8)"
			9: return "START (9)"
			10: return "L3 (10)"
			11: return "R3 (11)"
	match bid:
		JOY_BUTTON_A: return "✕"
		JOY_BUTTON_B: return "○"
		JOY_BUTTON_X: return "□"
		JOY_BUTTON_Y: return "△"
		JOY_BUTTON_LEFT_SHOULDER: return "L1"
		JOY_BUTTON_RIGHT_SHOULDER: return "R1"
		JOY_BUTTON_LEFT_STICK: return "L3"
		JOY_BUTTON_RIGHT_STICK: return "R3"
		JOY_BUTTON_START: return "START"
		JOY_BUTTON_BACK: return "SELECT"
		JOY_BUTTON_DPAD_UP: return "سهم ↑"
		JOY_BUTTON_DPAD_DOWN: return "سهم ↓"
		JOY_BUTTON_DPAD_LEFT: return "سهم ←"
		JOY_BUTTON_DPAD_RIGHT: return "سهم →"
		_: return "زر %d" % bid

func save_config() -> void:
	var payload: Dictionary = {
		"profile_mode": profile_mode,
		"enabled": enabled,
		"rumble_enabled": rumble_enabled,
		"bindings": bindings
	}
	var f := FileAccess.open(CFG_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload, "\t"))
		f.close()

func _load_saved_config() -> bool:
	if not FileAccess.file_exists(CFG_PATH):
		return false
	var f := FileAccess.open(CFG_PATH, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return false
	var d: Dictionary = parsed as Dictionary
	if not (d.get("bindings") is Dictionary):
		return false
	profile_mode = int(d.get("profile_mode", ProfileMode.STANDARD))
	enabled = bool(d.get("enabled", true))
	rumble_enabled = bool(d.get("rumble_enabled", true))
	bindings = (d["bindings"] as Dictionary).duplicate(true)
	return bindings.has("fire") and bindings.has("aim") and bindings.has("interact")
