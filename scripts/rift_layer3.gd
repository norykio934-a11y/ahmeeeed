extends Node3D
class_name RiftLayer3

# ==================== THE RIFT PROTOCOL — LAYER 03: FROZEN MEMORY ====================
# Surreal gray corridors, frozen rain, giant metallic ceiling, 3 Core Keys & stalking Entity!

var world: RiftLayer3World
var player: RiftPlayerController
var sound: SoundEngine
var hud: RiftHUD
var gamepad: RiftGamepad

var creatures: Array[RiftCreature] = []
var _nearest_interactable: Dictionary = {}
var _last_safe_spawn: Vector3 = Vector3(0.0, 0.0, 56.0)
var _kills_count: int = 0
var _transitioning: bool = false
var _heartbeat_timer: float = 0.0
var _radio_taunt_timer: float = 20.0
var _mouse_captured: bool = false
var _gp_sprint_toggle: bool = false
var _quality_level: int = 0

const ENTITY_TAUNTS: Array[String] = [
	"الراديو: «لماذا تتوقف؟ افتح باب النواة... أنا أنتظرك في الخارج!»",
	"الراديو: «صوتك يشبه صوتي... هل ما زلت تظن أنك طارق الحقيقي؟»",
	"الراديو: «المطر متجمد لأنك قريب من الحقيقة... أسرع!»"
]
var _taunt_idx: int = 0

func _ready() -> void:
	_quality_level = 0 if (OS.has_feature("android") or OS.has_feature("ios")) else 1

	sound = SoundEngine.new()
	add_child(sound)
	sound.update_wind_audio("desert")

	_setup_surreal_lighting()

	world = RiftLayer3World.new()
	add_child(world)

	player = RiftPlayerController.new()
	add_child(player)
	player.setup(world, sound, _last_safe_spawn)
	player.unlock_shotgun(12)
	player.unlock_assault(90)
	player.toggle_flashlight()
	player.fired_shot.connect(_on_player_fired_shot)
	player.player_damaged.connect(_on_player_damaged)
	player.player_died.connect(_on_player_died)

	# 2 Aggressive Stalkers patrolling the frozen corridors
	RiftCreature.ensure_creature_models_cached()
	for sp in [Vector2(-26.0, -8.0), Vector2(28.0, -40.0)]:
		var st := RiftCreature.new()
		add_child(st)
		st.setup(RiftCreature.CreatureKind.DEATH_FOREST, Vector3(sp.x, 0.0, sp.y), world, sound, null)
		st.creature_attacked_player.connect(_on_creature_attacked_player)
		st.creature_died.connect(_on_creature_died)
		creatures.append(st)

	hud = RiftHUD.new()
	add_child(hud)
	hud.set_custom_intro("بروتوكول الهُوّة — الطبقة 03", "الذاكرة المجمّدة — السماء ليست سماءً...")
	hud.set_custom_clock("القطاع 03  •  مفاتيح النواة: 0 / 3")
	hud.set_objective("اجمع مفاتيح النواة الثلاثة (0 / 3) للوصول إلى النواة")
	hud.interact_pressed.connect(_on_interact)
	hud.flashlight_pressed.connect(func(): player.toggle_flashlight())
	hud.crouch_pressed.connect(func(): player.toggle_crouch())
	hud.reload_pressed.connect(func(): player.trigger_reload())
	hud.switch_weapon_pressed.connect(func(): player.cycle_weapon())
	hud.heal_pressed.connect(_on_quick_heal)
	hud.quality_cycle_pressed.connect(_on_cycle_quality)
	hud.fast_forward_time_pressed.connect(func(): hud.show_toast("الزمن متوقف تماماً في الطبقة 03!", 2.5))
	hud.respawn_requested.connect(_on_respawn_player)
	hud.gamepad_toggle_requested.connect(_on_toggle_gamepad)
	hud.rumble_toggle_requested.connect(_on_toggle_rumble)
	hud.gamepad_profile_cycle_requested.connect(_on_cycle_gamepad_profile)
	hud.gamepad_calibrate_requested.connect(_on_calibrate_gamepad)
	hud.gamepad_remap_requested.connect(_on_begin_gamepad_remap)
	hud.fade_in_intro()

	_init_gamepad_support()
	_apply_quality(_quality_level)
	sound.play_simulation_hum()
	hud.trigger_glitch(0.70)
	hud.show_toast("ارفع رأسك للسماء... المطر متجمد والسقف مليء بالكوابل!", 5.0)

func _setup_surreal_lighting() -> void:
	var dl := DirectionalLight3D.new()
	dl.light_color = Color(0.72, 0.78, 0.86)
	dl.light_energy = 0.55
	dl.rotation_degrees = Vector3(-70.0, 20.0, 0.0)
	dl.shadow_enabled = false
	add_child(dl)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.07, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.24, 0.28, 0.34)
	env.ambient_light_energy = 0.65
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.019
	env.fog_light_color = Color(0.08, 0.10, 0.13)

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

func _process(delta: float) -> void:
	_feed_inputs(delta)
	_update_creatures(delta)
	_scan_interactables()
	_check_core_entry()
	hud.update_hud_stats(null, player)
	hud.set_custom_clock("القطاع 03  •  مفاتيح النواة: %d / 3" % world.keys_collected)
	hud.update_survival_backpack(player, _build_compass())

	# Creepy deceptive radio taunts from the Entity!
	_radio_taunt_timer -= delta
	if _radio_taunt_timer <= 0.0 and not _transitioning:
		_radio_taunt_timer = randf_range(26.0, 42.0)
		sound.play_whisper_drone()
		hud.trigger_glitch(0.35)
		hud.show_toast(ENTITY_TAUNTS[_taunt_idx % ENTITY_TAUNTS.size()], 4.6)
		_taunt_idx += 1

func _feed_inputs(delta: float) -> void:
	if gamepad != null and gamepad.waiting_remap_action != "" and not hud.is_gamepad_modal_open():
		gamepad.cancel_remap()
	player.controls_locked = hud.is_modal_open or player.is_dead or _transitioning
	if player.controls_locked:
		player.move_input = Vector2.ZERO; player.fire_held = false; return

	var kb := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): kb.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): kb.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): kb.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): kb.x += 1.0

	var gp_m := Vector2.ZERO; var gp_l := Vector2.ZERO; var gp_aim: float = 0.0; var gp_fire: float = 0.0; var gp_boost: bool = false
	if gamepad != null and gamepad.is_active():
		gp_m = gamepad.get_left_stick(); gp_l = gamepad.get_right_stick()
		gp_aim = gamepad.get_action_strength("aim"); gp_fire = gamepad.get_action_strength("fire")
		if gp_m.length() < 0.20: _gp_sprint_toggle = false
		gp_boost = _gp_sprint_toggle or (gamepad.get_action_strength("sprint") > 0.5)

	player.move_input = kb if kb.length() > 0.05 else (gp_m if gp_m.length() > 0.05 else hud.touch_move_vec)
	player.sprint_held = Input.is_key_pressed(KEY_SHIFT) or hud.touch_sprint_held or gp_boost
	player.is_aiming = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or hud.touch_aim_held or (gp_aim > 0.28)
	player.fire_held = (_mouse_captured and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)) or hud.touch_fire_held or (gp_fire > 0.30)
	if hud.touch_look_delta.length_squared() > 0.0001:
		player.add_look_delta(hud.touch_look_delta.x, hud.touch_look_delta.y); hud.touch_look_delta = Vector2.ZERO
	if gp_l.length_squared() > 0.001:
		player.add_look_delta(gp_l.x * gamepad.look_sensitivity * delta, gp_l.y * gamepad.look_sensitivity * 0.78 * delta)

func _update_creatures(delta: float) -> void:
	var closest: float = 999.0; var msg: String = ""
	for c in creatures:
		c.update_ai(delta, player)
		if not c.is_alive(): continue
		var d: float = c.global_position.distance_to(player.global_position)
		closest = minf(closest, d)
		if c.state == RiftCreature.AIState.CHASE or c.state == RiftCreature.AIState.ATTACK:
			msg = "⚠ الكيان يطاردك في الممرات!"
	hud.set_danger_banner(msg != "", msg)
	var stress: float = maxf(clampf((38.0 - player.health) / 38.0, 0.0, 1.0), clampf((22.0 - closest) / 20.0, 0.0, 1.0))
	hud.set_horror_vignette(0.32 + stress * 0.40)
	if stress > 0.14 and not player.is_dead:
		_heartbeat_timer -= delta
		if _heartbeat_timer <= 0.0:
			_heartbeat_timer = lerpf(1.0, 0.42, stress); sound.play_heartbeat(stress)

func _scan_interactables() -> void:
	_nearest_interactable = {}
	if player.is_dead or _transitioning: hud.set_interact_prompt(false); return
	var best_d: float = 999.0
	for item in world.interactables:
		if bool(item.get("consumed", false)): continue
		var d: float = player.global_position.distance_to(item["pos"] as Vector3)
		if d <= float(item["radius"]) and d < best_d:
			best_d = d; _nearest_interactable = item
	hud.set_interact_prompt(not _nearest_interactable.is_empty(), str(_nearest_interactable.get("prompt", "")))

func _on_interact() -> void:
	if hud.is_modal_open or player.is_dead or _nearest_interactable.is_empty(): return
	var itype: String = str(_nearest_interactable["type"])
	var data: Dictionary = _nearest_interactable["data"] as Dictionary
	if itype == "note":
		sound.play_whisper_drone(); hud.trigger_glitch(0.45)
		hud.open_note(str(data["heading"]), str(data["body"]))
	elif itype == "core_key":
		var cnt: int = world.register_key_collected()
		_consume(_nearest_interactable)
		sound.play_system_beep(); hud.trigger_glitch(0.55)
		for c in creatures: c.alert_to_sound(player.global_position, 90.0)
		if cnt >= 3:
			hud.set_objective("انفتح باب النواة شمالاً! ادخل لتعرف الحقيقة الكاملة")
			hud.show_toast("تم فتح بوابة «النواة» (الطبقة 04)! اتجه شمالاً الآن!", 5.0)
		else:
			hud.set_objective("اجمع مفاتيح النواة المتبقية (%d / 3)" % cnt)
			hud.show_toast("استخرجت مفتاح النواة (%d / 3)!" % cnt, 3.5)
	elif itype == "creature_loot":
		player.add_ammo(str(data["ammo_weapon"]), int(data["ammo_amount"]))
		player.medkits += int(data.get("medkit", 1))
		sound.play_loot(); _consume(_nearest_interactable)
		hud.show_toast("التقطت ذخيرة وإسعافات!", 2.6)

func _consume(item: Dictionary) -> void:
	item["consumed"] = true
	var n: Variant = item.get("node")
	if n is Node3D and is_instance_valid(n): (n as Node3D).queue_free()

func _check_core_entry() -> void:
	if _transitioning or not world.core_unlocked: return
	var p2 := Vector2(player.global_position.x, player.global_position.z)
	if p2.distance_to(RiftLayer3World.POS_CORE_DOOR) < 6.2:
		_transitioning = true
		sound.play_glitch_sfx(true)
		hud.trigger_glitch(1.0)
		hud.play_fade_sequence("الطبقة 04 — النواة", "استرجاع الذاكرة الكاملة...", 2.0, func():
			get_tree().change_scene_to_file("res://scenes/the_rift_ch4_core.tscn")
		)

func _build_compass() -> String:
	if world.core_unlocked:
		var d: int = int(round(Vector2(player.global_position.x, player.global_position.z).distance_to(RiftLayer3World.POS_CORE_DOOR)))
		return "◈ بوابة النواة (الطبقة 04) (%dم)" % d
	for item in world.interactables:
		if not bool(item.get("consumed", false)) and str(item["type"]) == "core_key":
			var p: Vector3 = item["pos"] as Vector3
			var d2: int = int(round(player.global_position.distance_to(p)))
			return "◈ %s (%dم)" % [str(item["title"]), d2]
	return "◈ استكشف الممرات"

func _on_player_fired_shot(origin: Vector3, dir: Vector3, _wcat: String, dmg: float, range_m: float, pellets: int, spread: float) -> void:
	for c in creatures: c.alert_to_sound(player.global_position, 95.0)
	var space := get_world_3d().direct_space_state
	if space == null: return
	var hit_any: bool = false; var head: bool = false
	for _i in range(pellets):
		var sd: Vector3 = (dir + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + sd * range_m))
		if not hit.is_empty():
			var col: Variant = hit.get("collider")
			if col is Node and (col as Node).has_meta("creature"):
				var cr: RiftCreature = (col as Node).get_meta("creature") as RiftCreature
				var ih: bool = bool((col as Node).get_meta("is_head", false))
				if cr != null and cr.is_alive():
					hit_any = true; if ih: head = true
					cr.apply_bullet_hit(dmg, ih, player.global_position)
	if hit_any: hud.show_hitmarker(head); sound.play_hit(head)

func _on_creature_attacked_player(damage: float, source_pos: Vector3, cname: String) -> void:
	player.take_damage(damage, source_pos)
	if not player.is_dead: hud.show_toast("أصابك %s!" % cname, 2.0)

func _on_creature_died(cr: RiftCreature) -> void:
	_kills_count += 1
	world.spawn_creature_loot_drop(cr.global_position, true, player.active_weapon_key)

func _on_player_damaged(_hp: float, _amt: float) -> void: hud.flash_damage(); hud.trigger_glitch(0.5)
func _on_player_died() -> void:
	_mouse_captured = false
	hud.show_death_screen()

func _on_respawn_player() -> void:
	player.respawn_at(_last_safe_spawn)
	for c in creatures:
		if c.is_alive() and c.global_position.distance_to(_last_safe_spawn) < 28.0:
			c.state = RiftCreature.AIState.PATROL
			c.global_position = Vector3(c._home_pos.x, 0.0, c._home_pos.z)
	hud.show_toast("عدتَ إلى بداية الطبقة 03", 3.0)
func _on_quick_heal() -> void:
	var msg: String = player.use_quick_heal()
	if msg != "": hud.show_toast(msg, 2.8)

func _on_cycle_quality() -> void: _apply_quality((_quality_level + 1) % 3)
func _apply_quality(lv: int) -> void:
	_quality_level = clampi(lv, 0, 2)
	var vp: Viewport = get_viewport()
	if vp != null: vp.scaling_3d_scale = 0.72 if _quality_level == 0 else (0.86 if _quality_level == 1 else 1.0)
	if hud != null: hud.update_quality_button("خفيف (60 FPS)" if _quality_level == 0 else ("متوسط" if _quality_level == 1 else "سينمائي Ultra"))

func _input(event: InputEvent) -> void:
	if gamepad != null and (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		if gamepad.handle_input_event(event): get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var kc: Key = (event as InputEventKey).keycode
		if hud.is_modal_open:
			if hud.is_gamepad_modal_open() and (kc == KEY_ESCAPE or kc == KEY_E):
				if gamepad != null: gamepad.cancel_remap()
				hud.close_gamepad_modal()
			elif not player.is_dead and (kc == KEY_E or kc == KEY_ESCAPE or kc == KEY_SPACE): hud.close_note()
			return
		match kc:
			KEY_E: _on_interact()
			KEY_F: player.toggle_flashlight()
			KEY_H: _on_quick_heal()
			KEY_C: player.toggle_crouch()
			KEY_R: player.trigger_reload()
			KEY_Q, KEY_1, KEY_2, KEY_3: player.cycle_weapon()
			KEY_ESCAPE: _mouse_captured = false; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and not (OS.has_feature("android") or OS.has_feature("ios")) and not hud.is_modal_open:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not _mouse_captured:
			_mouse_captured = true; Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and _mouse_captured and not hud.is_modal_open:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		player.add_look_delta(mm.relative.x, mm.relative.y)

func _init_gamepad_support() -> void:
	gamepad = RiftGamepad.new(); add_child(gamepad)
	gamepad.connection_changed.connect(func(_c: bool, _n: String): hud.update_gamepad_ui(gamepad))
	gamepad.action_triggered.connect(_on_gp_action)
	gamepad.remap_completed.connect(func(_a: String, _b: String): hud.update_gamepad_ui(gamepad))
	gamepad.live_input_detected.connect(func(t: String): hud.set_gamepad_live_text(t))
	if gamepad.is_connected_pad() and not (OS.has_feature("android") or OS.has_feature("ios")): hud.set_touch_ui_hidden(true)
	hud.update_gamepad_ui(gamepad)

func _on_toggle_gamepad() -> void: gamepad.enabled = not gamepad.enabled; gamepad.save_config(); hud.update_gamepad_ui(gamepad)
func _on_toggle_rumble() -> void: gamepad.rumble_enabled = not gamepad.rumble_enabled; gamepad.save_config(); hud.update_gamepad_ui(gamepad)
func _on_cycle_gamepad_profile() -> void: gamepad.cycle_profile(); hud.update_gamepad_ui(gamepad)
func _on_calibrate_gamepad() -> void: gamepad.start_calibration(0.45)
func _on_begin_gamepad_remap(a: String) -> void: gamepad.begin_remap(a); hud.update_gamepad_ui(gamepad)

func _on_gp_action(act: String) -> void:
	if act == "menu": gamepad.cancel_remap(); hud.toggle_gamepad_modal(); hud.update_gamepad_ui(gamepad); return
	if hud.is_modal_open:
		if hud.is_gamepad_modal_open():
			if act == "crouch" or act == "interact":
				gamepad.cancel_remap(); hud.close_gamepad_modal()
		elif player.is_dead:
			if act == "interact":
				hud.hide_death_screen(); _on_respawn_player()
		else:
			if act == "interact" or act == "crouch": hud.close_note()
		return
	match act:
		"interact": _on_interact()
		"crouch": player.toggle_crouch()
		"reload": player.trigger_reload()
		"switch": player.cycle_weapon()
		"flashlight": player.toggle_flashlight()
		"heal": _on_quick_heal()
		"sprint": _gp_sprint_toggle = not _gp_sprint_toggle
