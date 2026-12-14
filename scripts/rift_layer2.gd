extends Node3D
class_name RiftLayer2

# ==================== THE RIFT PROTOCOL — LAYER 02: THE DEAD FOG FOREST ====================
# Wakes player beside their warm 4x4 Jeep inside a misty, raining dark pine forest.
# Activate 2 Power Relays while evading/fighting 2 Blind Stalkers (death_forest) to open Sector 03!

var world: RiftLayer2World
var player: RiftPlayerController
var vehicle: RiftVehicle
var sound: SoundEngine
var hud: RiftHUD
var gamepad: RiftGamepad

var _world_env: WorldEnvironment
var _rain_particles: GPUParticles3D
var _moon_light: DirectionalLight3D

var creatures: Array[RiftCreature] = []
var _nearest_interactable: Dictionary = {}
var _near_vehicle: bool = false
var _last_safe_spawn: Vector3 = Vector3.ZERO
var _kills_count: int = 0
var _notes_found: int = 0
var _finale_triggered: bool = false
var _heartbeat_timer: float = 0.0
var _glitch_ambient_timer: float = 18.0
var _mouse_captured: bool = false
var _gp_sprint_toggle: bool = false
var _quality_level: int = 0

func _ready() -> void:
	_quality_level = 0 if (OS.has_feature("android") or OS.has_feature("ios")) else 1

	sound = SoundEngine.new()
	add_child(sound)
	sound.update_wind_audio("storm")

	_setup_fog_and_rain()

	world = RiftLayer2World.new()
	add_child(world)

	var sx: float = RiftLayer2World.POS_ARRIVAL.x - 2.2
	var sz: float = RiftLayer2World.POS_ARRIVAL.y + 3.2
	_last_safe_spawn = Vector3(sx, RiftLayer2World.get_height(sx, sz), sz)

	player = RiftPlayerController.new()
	add_child(player)
	player.setup(world, sound, _last_safe_spawn)
	# Carry over Shotgun + Revolver from Layer 01!
	player.unlock_shotgun(10)
	player.add_ammo("pistol", 12)
	player.toggle_flashlight()
	player.fired_shot.connect(_on_player_fired_shot)
	player.player_damaged.connect(_on_player_damaged)
	player.player_died.connect(_on_player_died)

	# Same 4x4 Expedition Jeep — already repaired & warm from Layer 01!
	vehicle = RiftVehicle.new()
	add_child(vehicle)
	vehicle.setup(world, sound, Vector3(RiftLayer2World.POS_ARRIVAL.x + 4.2, 0.0, RiftLayer2World.POS_ARRIVAL.y - 1.5), 180.0)
	vehicle.has_fuel_installed = true
	vehicle.has_battery_installed = true
	vehicle.headlights_on = true

	_spawn_layer2_horrors()

	hud = RiftHUD.new()
	add_child(hud)
	hud.set_custom_intro("بروتوكول الهُوّة — الطبقة 02", "غابة الضباب الميتة — استيقظتَ داخل المحاكاة")
	hud.set_custom_clock("القطاع 02  •  ضباب ومطر  03:14")
	hud.set_objective("استمع لتسجيل د. طارق واتجه لمحطة الأبحاث 09 غرباً")
	hud.interact_pressed.connect(_on_interact)
	hud.flashlight_pressed.connect(_on_flashlight_or_headlights)
	hud.crouch_pressed.connect(func(): if not player.in_vehicle: player.toggle_crouch())
	hud.reload_pressed.connect(func(): if not player.in_vehicle: player.trigger_reload())
	hud.switch_weapon_pressed.connect(func(): if not player.in_vehicle: player.cycle_weapon())
	hud.heal_pressed.connect(_on_quick_heal)
	hud.horn_pressed.connect(_on_vehicle_horn)
	hud.sleep_in_car_pressed.connect(func(): hud.show_toast("لا يمكنك النوم في الطبقة 02 — الزمن متوقف هنا!", 3.2))
	hud.quality_cycle_pressed.connect(_on_cycle_quality)
	hud.fast_forward_time_pressed.connect(func(): hud.show_toast("الزمن مجمّد في القطاع 02 عند الساعة 03:14...", 3.0))
	hud.respawn_requested.connect(_on_respawn_player)
	hud.free_roam_requested.connect(func(): hud.show_toast("استكشاف حر في غابة الضباب الميتة", 3.5))
	hud.replay_chapter_requested.connect(func(): get_tree().reload_current_scene())
	hud.next_layer_requested.connect(func(): get_tree().change_scene_to_file("res://scenes/the_rift_ch3.tscn"))
	hud.gamepad_toggle_requested.connect(_on_toggle_gamepad)
	hud.rumble_toggle_requested.connect(_on_toggle_rumble)
	hud.gamepad_profile_cycle_requested.connect(_on_cycle_gamepad_profile)
	hud.gamepad_calibrate_requested.connect(_on_calibrate_gamepad)
	hud.gamepad_remap_requested.connect(_on_begin_gamepad_remap)
	hud.fade_in_intro()

	_init_gamepad_support()
	_apply_quality(_quality_level)
	sound.play_glitch_sfx(false)
	hud.trigger_glitch(0.65)
	hud.show_toast("الصحراء اختفت... وسيارتك ما زالت دافئة في وسط غابة الضباب!", 5.0)

func _setup_fog_and_rain() -> void:
	_moon_light = DirectionalLight3D.new()
	_moon_light.light_color = Color(0.42, 0.56, 0.72)
	_moon_light.light_energy = 0.68
	_moon_light.rotation_degrees = Vector3(-48.0, 35.0, 0.0)
	_moon_light.shadow_enabled = false
	add_child(_moon_light)

	var sky := Sky.new()
	var smat := ProceduralSkyMaterial.new()
	smat.sky_top_color = Color(0.02, 0.04, 0.06)
	smat.sky_horizon_color = Color(0.07, 0.11, 0.14)
	smat.ground_horizon_color = Color(0.05, 0.08, 0.10)
	smat.ground_bottom_color = Color(0.02, 0.03, 0.04)
	sky.sky_material = smat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.56
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.017
	env.fog_light_color = Color(0.07, 0.11, 0.14)

	_world_env = WorldEnvironment.new()
	_world_env.environment = env
	add_child(_world_env)

	# Mobile-friendly Rain Particles
	_rain_particles = GPUParticles3D.new()
	_rain_particles.amount = 65 if (OS.has_feature("android") or OS.has_feature("ios")) else 140
	_rain_particles.lifetime = 1.2
	_rain_particles.visibility_aabb = AABB(Vector3(-25, -10, -25), Vector3(50, 26, 50))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(16.0, 1.0, 16.0)
	pm.direction = Vector3(-0.1, -1.0, 0.05)
	pm.spread = 4.0
	pm.initial_velocity_min = 14.0
	pm.initial_velocity_max = 19.0
	pm.gravity = Vector3(0, -12.0, 0)
	_rain_particles.process_material = pm
	var qm := QuadMesh.new(); qm.size = Vector2(0.03, 0.72)
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	rmat.albedo_color = Color(0.68, 0.78, 0.88, 0.36)
	qm.material = rmat
	_rain_particles.draw_pass_1 = qm
	add_child(_rain_particles)

func _spawn_layer2_horrors() -> void:
	RiftCreature.ensure_creature_models_cached()
	# 2 Blind Stalkers prowling the foggy forest!
	for sp in [Vector2(-24.0, -34.0), Vector2(36.0, -48.0)]:
		var st := RiftCreature.new()
		add_child(st)
		st.setup(RiftCreature.CreatureKind.DEATH_FOREST, Vector3(sp.x, 0.0, sp.y), world, sound, null)
		st.creature_attacked_player.connect(_on_creature_attacked_player)
		st.creature_died.connect(_on_creature_died)
		creatures.append(st)

func _process(delta: float) -> void:
	_feed_inputs(delta)
	if _rain_particles != null:
		_rain_particles.global_position = player.global_position + Vector3(0.0, 12.0, 0.0)
	_update_creatures_and_horror(delta)
	_scan_interactables()
	_check_gate_finale()
	hud.update_hud_stats(null, player)
	hud.set_custom_clock("القطاع 02  •  أبراج الطاقة: %d / 2" % world.relays_activated)
	hud.update_survival_backpack(player, _build_compass())
	hud.set_driving_mode(player.in_vehicle, vehicle.get_speed_kmh(), vehicle.fuel_percent)

	# Random simulation glitches in Layer 02
	_glitch_ambient_timer -= delta
	if _glitch_ambient_timer <= 0.0:
		_glitch_ambient_timer = randf_range(24.0, 46.0)
		hud.trigger_glitch(0.32)
		sound.play_whisper_drone()

func _feed_inputs(delta: float) -> void:
	if gamepad != null and gamepad.waiting_remap_action != "" and not hud.is_gamepad_modal_open():
		gamepad.cancel_remap()
	player.controls_locked = hud.is_modal_open or player.is_dead
	if player.controls_locked:
		player.move_input = Vector2.ZERO
		player.fire_held = false
		if player.in_vehicle: vehicle.update_driving(delta, 0.0, 0.0, false, player.camera)
		return

	var kb := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): kb.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): kb.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): kb.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): kb.x += 1.0

	var gp_m := Vector2.ZERO
	var gp_l := Vector2.ZERO
	var gp_aim: float = 0.0
	var gp_fire: float = 0.0
	var gp_boost: bool = false
	if gamepad != null and gamepad.is_active():
		gp_m = gamepad.get_left_stick()
		gp_l = gamepad.get_right_stick()
		gp_aim = gamepad.get_action_strength("aim")
		gp_fire = gamepad.get_action_strength("fire")
		if gp_m.length() < 0.20: _gp_sprint_toggle = false
		gp_boost = _gp_sprint_toggle or (gamepad.get_action_strength("sprint") > 0.5)

	var mv: Vector2 = kb if kb.length() > 0.05 else (gp_m if gp_m.length() > 0.05 else hud.touch_move_vec)
	var boost: bool = Input.is_key_pressed(KEY_SHIFT) or hud.touch_sprint_held or gp_boost

	if player.in_vehicle:
		if hud.touch_look_delta.length_squared() > 0.0001:
			vehicle.add_cam_orbit(hud.touch_look_delta.x); hud.touch_look_delta = Vector2.ZERO
		if gp_l.length_squared() > 0.001:
			vehicle.add_cam_orbit(gp_l.x * gamepad.look_sensitivity * delta)
		var thr: float = (gp_fire - gp_aim) if (gp_fire > 0.08 or gp_aim > 0.08) else -mv.y
		vehicle.update_driving(delta, thr, mv.x, boost, player.camera)
		player.global_position = vehicle.global_position + Vector3(0.0, 0.9, 0.0)
		player.noise_level = 78.0 if absf(vehicle.speed) > 1.0 else 36.0
		for c in creatures:
			if c.is_alive():
				if vehicle.is_point_in_headlight_beam(c.global_position): c.apply_headlight_dazzle(0.55)
				if absf(vehicle.speed) > 5.5 and c.global_position.distance_to(vehicle.global_position) < 2.85:
					c.apply_vehicle_ram(absf(vehicle.speed), vehicle.global_position)
					sound.play_hit(true)
	else:
		vehicle.update_driving(delta, 0.0, 0.0, false, null)
		player.move_input = mv
		player.sprint_held = boost
		player.is_aiming = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or hud.touch_aim_held or (gp_aim > 0.28)
		player.fire_held = (_mouse_captured and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)) or hud.touch_fire_held or (gp_fire > 0.30)
		if hud.touch_look_delta.length_squared() > 0.0001:
			player.add_look_delta(hud.touch_look_delta.x, hud.touch_look_delta.y); hud.touch_look_delta = Vector2.ZERO
		if gp_l.length_squared() > 0.001:
			player.add_look_delta(gp_l.x * gamepad.look_sensitivity * delta, gp_l.y * gamepad.look_sensitivity * 0.78 * delta)

func _update_creatures_and_horror(delta: float) -> void:
	var closest: float = 999.0
	var msg: String = ""
	for c in creatures:
		c.update_ai(delta, player)
		if not c.is_alive(): continue
		var d: float = c.global_position.distance_to(player.global_position)
		closest = minf(closest, d)
		if c.state == RiftCreature.AIState.CHASE or c.state == RiftCreature.AIState.ATTACK:
			msg = "⚠ الكيان الأعمى سمعك في الضباب!"
		elif c.state == RiftCreature.AIState.INVESTIGATE and d < 24.0:
			msg = "⚠ الكيان يتتبع صوتك... تسلل بهدوء!"
	hud.set_danger_banner(msg != "", msg)

	var stress: float = maxf(clampf((38.0 - player.health) / 38.0, 0.0, 1.0), clampf((22.0 - closest) / 20.0, 0.0, 1.0))
	hud.set_horror_vignette(0.34 + stress * 0.38)
	if stress > 0.14 and not player.is_dead:
		_heartbeat_timer -= delta
		if _heartbeat_timer <= 0.0:
			_heartbeat_timer = lerpf(1.0, 0.42, stress)
			sound.play_heartbeat(stress)

func _scan_interactables() -> void:
	_nearest_interactable = {}
	_near_vehicle = false
	if player.is_dead or player.in_vehicle:
		hud.set_interact_prompt(false)
		return
	if player.global_position.distance_to(vehicle.global_position) <= 4.0:
		_near_vehicle = true
		hud.set_interact_prompt(true, "قيادة سيارة البعثة 4x4")
		return
	var best_d: float = 999.0
	for item in world.interactables:
		if bool(item.get("consumed", false)): continue
		var d: float = player.global_position.distance_to(item["pos"] as Vector3)
		if d <= float(item["radius"]) and d < best_d:
			best_d = d; _nearest_interactable = item
	hud.set_interact_prompt(not _nearest_interactable.is_empty(), str(_nearest_interactable.get("prompt", "")))

func _on_interact() -> void:
	if hud.is_modal_open or player.is_dead: return
	if player.in_vehicle:
		player.global_position = vehicle.exit_vehicle()
		player.set_in_vehicle(false)
		return
	if _near_vehicle:
		player.set_in_vehicle(true)
		vehicle.enter_vehicle()
		return
	if _nearest_interactable.is_empty(): return

	var itype: String = str(_nearest_interactable["type"])
	var data: Dictionary = _nearest_interactable["data"] as Dictionary
	if itype == "note":
		sound.play_whisper_drone()
		hud.trigger_glitch(0.45)
		hud.open_note(str(data["heading"]), str(data["body"]))
		_notes_found += 1
	elif itype == "weapon_assault":
		player.unlock_assault(int(data.get("ammo", 60)))
		sound.play_loot()
		_consume(_nearest_interactable)
		hud.show_toast("حصلت على كلاش AK-47! (+60 طلقة)", 3.5)
	elif itype == "save_terminal":
		player.health = player.max_health
		_last_safe_spawn = player.global_position
		sound.play_system_beep()
		hud.show_toast("تم حفظ نقطة الأمان في محطة 09 واستعادة صحتك!", 3.2)
	elif itype == "relay":
		var cnt: int = world.activate_relay(str(data["relay_id"]))
		_consume(_nearest_interactable)
		sound.play_simulation_hum()
		hud.trigger_glitch(0.60)
		for c in creatures: c.alert_to_sound(player.global_position, 95.0)
		if cnt >= 2:
			hud.set_objective("انفتح حاجز القطاع 03 شمالاً! توجه إلى البوابة الآن!")
			hud.show_toast("تم تفعيل البرجين! بوابة القطاع 03 مفتوحة شمال الغابة!", 5.0)
		else:
			hud.set_objective("فعّل برج الطاقة المتبقي (%d / 2) ثم توجه لبوابة القطاع 03" % cnt)
			hud.show_toast("تم تشغيل البرج! صوت الطاقة جذب الكيان الأعمى!", 4.2)
	elif itype == "creature_loot":
		player.add_ammo(str(data["ammo_weapon"]), int(data["ammo_amount"]))
		player.medkits += int(data.get("medkit", 1))
		sound.play_loot()
		_consume(_nearest_interactable)
		hud.show_toast("التقطت ذخيرة وحقيبة إسعافات!", 2.8)

func _consume(item: Dictionary) -> void:
	item["consumed"] = true
	var n: Variant = item.get("node")
	if n is Node3D and is_instance_valid(n): (n as Node3D).queue_free()

func _check_gate_finale() -> void:
	if _finale_triggered or not world.gate_unlocked:
		return
	var p2 := Vector2(player.global_position.x, player.global_position.z)
	if p2.distance_to(RiftLayer2World.POS_GATE) < 8.5:
		_finale_triggered = true
		sound.play_glitch_sfx(true)
		sound.play_system_beep()
		hud.trigger_glitch(1.0)
		_mouse_captured = false
		hud.configure_finale_text(
			"[ بروتوكول الهُوّة ] اكتملت الطبقة 02",
			"عبرتَ بوابة القطاع 03 وسط انهيار غابة الضباب... وتجمّدت قطرات المطر في منتصف الهواء!\n\n«جاري تحميل الطبقة 03: الذاكرة المجمّدة»",
			"الدخول إلى الطبقة 03: الذاكرة المجمّدة ➔",
			true
		)
		hud.show_finale_screen(2, _kills_count, _notes_found)

func _build_compass() -> String:
	var tname: String = "محطة الأبحاث 09"
	var tv2: Vector2 = RiftLayer2World.POS_OUTPOST
	if world.gate_unlocked:
		tname = "بوابة القطاع 03"; tv2 = RiftLayer2World.POS_GATE
	elif world.relays_activated == 1:
		tname = "برج الطاقة المتبقي"; tv2 = RiftLayer2World.POS_RELAY_E
	elif player.unlocked_weapons.has("assault"):
		tname = "برج الطاقة الغربي"; tv2 = RiftLayer2World.POS_RELAY_W
	var p2 := Vector2(player.global_position.x, player.global_position.z)
	return "◈ %s (%dم)" % [tname, int(round(p2.distance_to(tv2)))]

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
					hit_any = true
					if ih:
						head = true
					cr.apply_bullet_hit(dmg, ih, player.global_position)
	if hit_any:
		hud.show_hitmarker(head); sound.play_hit(head)

func _on_creature_attacked_player(damage: float, source_pos: Vector3, cname: String) -> void:
	player.take_damage(damage * (0.35 if player.in_vehicle else 1.0), source_pos)
	if not player.is_dead: hud.show_toast("أصابك %s في الضباب!" % cname, 2.0)

func _on_creature_died(cr: RiftCreature) -> void:
	_kills_count += 1
	world.spawn_creature_loot_drop(cr.global_position, true, player.active_weapon_key)
	hud.show_toast("أسقطتَ الكيان الأعمى مؤقتاً! اجمع غنائمه", 3.5)

func _on_player_damaged(_hp: float, _amt: float) -> void:
	hud.flash_damage(); hud.trigger_glitch(0.45)

func _on_player_died() -> void:
	if player.in_vehicle:
		vehicle.exit_vehicle()
		player.set_in_vehicle(false)
	_mouse_captured = false; hud.show_death_screen()

func _on_respawn_player() -> void:
	player.respawn_at(_last_safe_spawn)
	for c in creatures:
		if c.is_alive() and c.global_position.distance_to(_last_safe_spawn) < 28.0:
			c.state = RiftCreature.AIState.PATROL
			c.global_position = Vector3(c._home_pos.x, RiftLayer2World.get_height(c._home_pos.x, c._home_pos.z), c._home_pos.z)
	hud.show_toast("عدتَ إلى آخر نقطة أمان في الطبقة 02", 3.0)

func _on_flashlight_or_headlights() -> void:
	if player.in_vehicle: vehicle.toggle_headlights()
	else: player.toggle_flashlight()

func _on_quick_heal() -> void:
	var msg: String = player.use_quick_heal()
	if msg != "": hud.show_toast(msg, 2.8)

func _on_vehicle_horn() -> void:
	if player.in_vehicle: vehicle.honk_horn()

func _on_cycle_quality() -> void:
	_apply_quality((_quality_level + 1) % 3)

func _apply_quality(lv: int) -> void:
	_quality_level = clampi(lv, 0, 2)
	var vp: Viewport = get_viewport()
	var lbl: String = "خفيف (60 FPS)" if _quality_level == 0 else ("متوسط" if _quality_level == 1 else "سينمائي Ultra")
	if vp != null: vp.scaling_3d_scale = 1.0
	if hud != null: hud.update_quality_button(lbl)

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
			elif not player.is_dead and not _finale_triggered and (kc == KEY_E or kc == KEY_ESCAPE or kc == KEY_SPACE):
				hud.close_note()
			return
		match kc:
			KEY_E: _on_interact()
			KEY_F: _on_flashlight_or_headlights()
			KEY_H: _on_quick_heal()
			KEY_C: if not player.in_vehicle: player.toggle_crouch()
			KEY_R: if not player.in_vehicle: player.trigger_reload()
			KEY_Q, KEY_1, KEY_2, KEY_3: if not player.in_vehicle: player.cycle_weapon()
			KEY_B: _on_vehicle_horn()
			KEY_ESCAPE: _mouse_captured = false; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and not (OS.has_feature("android") or OS.has_feature("ios")) and not hud.is_modal_open:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not _mouse_captured:
			_mouse_captured = true; Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and _mouse_captured and not hud.is_modal_open:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if player.in_vehicle: vehicle.add_cam_orbit(mm.relative.x)
		else: player.add_look_delta(mm.relative.x, mm.relative.y)

func _init_gamepad_support() -> void:
	gamepad = RiftGamepad.new()
	add_child(gamepad)
	gamepad.connection_changed.connect(func(_c: bool, _n: String): hud.update_gamepad_ui(gamepad))
	gamepad.action_triggered.connect(_on_gp_action)
	gamepad.remap_completed.connect(func(_a: String, _b: String): hud.update_gamepad_ui(gamepad))
	gamepad.live_input_detected.connect(func(t: String): hud.set_gamepad_live_text(t))
	if gamepad.is_connected_pad() and not (OS.has_feature("android") or OS.has_feature("ios")):
		hud.set_touch_ui_hidden(true)
	hud.update_gamepad_ui(gamepad)

func _on_toggle_gamepad() -> void: gamepad.enabled = not gamepad.enabled; gamepad.save_config(); hud.update_gamepad_ui(gamepad)
func _on_toggle_rumble() -> void: gamepad.rumble_enabled = not gamepad.rumble_enabled; gamepad.save_config(); hud.update_gamepad_ui(gamepad)
func _on_cycle_gamepad_profile() -> void: gamepad.cycle_profile(); hud.update_gamepad_ui(gamepad)
func _on_calibrate_gamepad() -> void: gamepad.start_calibration(0.45)
func _on_begin_gamepad_remap(a: String) -> void: gamepad.begin_remap(a); hud.update_gamepad_ui(gamepad)

func _on_gp_action(act: String) -> void:
	if act == "menu":
		gamepad.cancel_remap()
		hud.toggle_gamepad_modal()
		hud.update_gamepad_ui(gamepad)
		return
	if hud.is_modal_open:
		if hud.is_gamepad_modal_open():
			if act == "crouch" or act == "interact":
				gamepad.cancel_remap()
				hud.close_gamepad_modal()
		elif player.is_dead:
			if act == "interact":
				hud.hide_death_screen()
				_on_respawn_player()
		elif _finale_triggered:
			if act == "interact":
				hud.hide_finale_screen()
				get_tree().change_scene_to_file("res://scenes/the_rift_ch3.tscn")
			elif act == "reload":
				get_tree().reload_current_scene()
		else:
			if act == "interact" or act == "crouch":
				hud.close_note()
		return
	match act:
		"interact":
			_on_interact()
		"crouch":
			if player.in_vehicle:
				_on_interact()
			else:
				player.toggle_crouch()
		"reload":
			if not player.in_vehicle:
				player.trigger_reload()
		"switch":
			if player.in_vehicle or _near_vehicle:
				_on_interact()
			else:
				player.cycle_weapon()
		"flashlight":
			_on_flashlight_or_headlights()
		"heal":
			if player.in_vehicle:
				_on_vehicle_horn()
			else:
				_on_quick_heal()
		"sprint":
			_gp_sprint_toggle = not _gp_sprint_toggle
