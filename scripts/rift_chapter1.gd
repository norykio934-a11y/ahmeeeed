extends Node3D
class_name RiftChapter1

# ==================== THE RIFT (الهُوّة) — CHAPTER 1 COMPLETE (STEPS 1 + 2 + 3) ====================
# - Step 1: Canyon Shader, Day/Night HDRI, Smooth Controller, Crash Site, 1974 Camp, North Pass, Sleep & Notes
# - Step 2: Auto-Aligned Wolves + Night Blind Stalker (death_forest) + Hunting Rewards (Raw Meat + Ammo Recovery!)
# - Step 3: Fuel Canister + 12V Battery -> Repair & Drive 1974 4x4 Jeep with Headlights -> Sleep in Car -> East Cliff Escape Finale!

var graphics: RiftGraphics
var world: RiftWorldCh1
var player: RiftPlayerController
var vehicle: RiftVehicle
var sound: SoundEngine
var hud: RiftHUD

var creatures: Array[RiftCreature] = []
var _nearest_interactable: Dictionary = {}
var _near_vehicle: bool = false
var _last_safe_spawn: Vector3 = Vector3.ZERO
var _notes_found: int = 0
var _kills_count: int = 0
var _visited_camp: bool = false
var _visited_pass: bool = false
var _finale_triggered: bool = false
var _ambient_roar_timer: float = 36.0
var _heartbeat_timer: float = 0.0
var _wall_anomaly_cd: float = 0.0
var _wall_anomaly_seen: bool = false
var _mouse_captured: bool = false

var gamepad: RiftGamepad
var _gp_sprint_toggle: bool = false

func _ready() -> void:
	sound = SoundEngine.new()
	add_child(sound)
	sound.update_wind_audio("desert")

	graphics = RiftGraphics.new()
	add_child(graphics)

	world = RiftWorldCh1.new()
	add_child(world)

	var spawn_x: float = RiftWorldCh1.POS_CRASH.x - 4.2
	var spawn_z: float = RiftWorldCh1.POS_CRASH.y + 6.4
	var spawn_y: float = RiftWorldCh1.get_height(spawn_x, spawn_z)
	_last_safe_spawn = Vector3(spawn_x, spawn_y, spawn_z)

	player = RiftPlayerController.new()
	add_child(player)
	player.setup(world, sound, _last_safe_spawn)
	player.fired_shot.connect(_on_player_fired_shot)
	player.player_damaged.connect(_on_player_damaged)
	player.player_died.connect(_on_player_died)

	# Spawn Repairable & Drivable 1974 Expedition 4x4 Jeep at the Camp!
	vehicle = RiftVehicle.new()
	add_child(vehicle)
	var jeep_spawn := Vector3(RiftWorldCh1.POS_CAMP.x + 7.5, 0.0, RiftWorldCh1.POS_CAMP.y + 3.8)
	vehicle.setup(world, sound, jeep_spawn, -52.0)

	_spawn_chapter1_creatures()

	hud = RiftHUD.new()
	add_child(hud)
	hud.interact_pressed.connect(_on_interact)
	hud.flashlight_pressed.connect(_on_flashlight_or_headlights)
	hud.crouch_pressed.connect(func(): if not player.in_vehicle: player.toggle_crouch())
	hud.reload_pressed.connect(func(): if not player.in_vehicle: player.trigger_reload())
	hud.switch_weapon_pressed.connect(func(): if not player.in_vehicle: player.cycle_weapon())
	hud.heal_pressed.connect(_on_quick_heal)
	hud.horn_pressed.connect(_on_vehicle_horn)
	hud.sleep_in_car_pressed.connect(_on_sleep_in_vehicle)
	hud.quality_cycle_pressed.connect(_on_cycle_quality)
	hud.fast_forward_time_pressed.connect(_on_fast_forward_time)
	hud.respawn_requested.connect(_on_respawn_player)
	hud.free_roam_requested.connect(func(): hud.show_toast("وضع الاستكشاف الحر — الوادي كله مفتوح لك بالسيارة!", 4.0))
	hud.replay_chapter_requested.connect(func(): get_tree().reload_current_scene())
	hud.next_layer_requested.connect(func(): get_tree().change_scene_to_file("res://scenes/the_rift_ch2.tscn"))
	hud.gamepad_toggle_requested.connect(_on_toggle_gamepad)
	hud.rumble_toggle_requested.connect(_on_toggle_rumble)
	hud.gamepad_profile_cycle_requested.connect(_on_cycle_gamepad_profile)
	hud.gamepad_calibrate_requested.connect(_on_calibrate_gamepad)
	hud.gamepad_remap_requested.connect(_on_begin_gamepad_remap)
	hud.update_quality_button(graphics.get_quality_label())
	hud.fade_in_intro()
	_init_gamepad_support()

	var loaded_info: String = "المخلوقات: %s  |  %s" % [RiftCreature.wolf_file_label, RiftCreature.stalker_file_label]
	hud.show_toast(loaded_info, 4.8)

func _spawn_chapter1_creatures() -> void:
	RiftCreature.ensure_creature_models_cached()

	# 4 Desert Wolves guarding key hunting & resource zones (Trail, Fuel Ravine, Camp Outskirts, North Pass)
	var wolf_spawns: Array[Vector2] = [
		Vector2(28.0, -24.0),
		Vector2(-24.0, -38.0),
		Vector2(68.0, -44.0),
		Vector2(-10.0, -86.0)
	]
	for wp in wolf_spawns:
		var c := RiftCreature.new()
		add_child(c)
		c.setup(RiftCreature.CreatureKind.WOLF, Vector3(wp.x, 0.0, wp.y), world, sound, graphics)
		c.creature_attacked_player.connect(_on_creature_attacked_player)
		c.creature_died.connect(_on_creature_died)
		creatures.append(c)

	# 1 Blind Night Stalker (death_forest)
	var stalker := RiftCreature.new()
	add_child(stalker)
	stalker.setup(RiftCreature.CreatureKind.DEATH_FOREST, Vector3(24.0, 0.0, -46.0), world, sound, graphics)
	stalker.creature_attacked_player.connect(_on_creature_attacked_player)
	stalker.creature_died.connect(_on_creature_died)
	creatures.append(stalker)

func _is_mobile() -> bool:
	return OS.has_feature("android") or OS.has_feature("ios")

func _process(delta: float) -> void:
	_feed_inputs_and_vehicle(delta)
	graphics.follow_player_particles(player.global_position)
	_update_creatures_and_tension(delta)
	_scan_nearest_interactable()
	_check_story_milestones()
	hud.update_hud_stats(graphics, player)
	hud.update_survival_backpack(player, _build_compass_string())
	hud.set_driving_mode(player.in_vehicle, vehicle.get_speed_kmh(), vehicle.fuel_percent)

	if graphics.is_night():
		_ambient_roar_timer -= delta
		if _ambient_roar_timer <= 0.0:
			_ambient_roar_timer = randf_range(34.0, 62.0)
			sound.play_eerie_distant_roar()
			hud.show_toast("أنفاس ثقيلة وطقطقة تتردد في الظلام... امشِ منحنياً أو شغّل أنوار السيارة!", 4.0)

func _feed_inputs_and_vehicle(delta: float) -> void:
	if gamepad != null and gamepad.waiting_remap_action != "" and not hud.is_gamepad_modal_open():
		gamepad.cancel_remap()
	player.controls_locked = hud.is_modal_open or player.is_dead
	if player.controls_locked:
		player.move_input = Vector2.ZERO
		player.fire_held = false
		if player.in_vehicle:
			vehicle.update_driving(delta, 0.0, 0.0, false, player.camera)
		return

	var kb_move := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): kb_move.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): kb_move.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): kb_move.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): kb_move.x += 1.0

	# Read Auto-Calibrated PlayStation Controller (ZERO auto-scope bug!)
	var gp_move := Vector2.ZERO
	var gp_look := Vector2.ZERO
	var gp_aim: float = 0.0
	var gp_fire: float = 0.0
	var gp_boost: bool = false
	if gamepad != null and gamepad.is_active():
		gp_move = gamepad.get_left_stick()
		gp_look = gamepad.get_right_stick()
		gp_aim = gamepad.get_action_strength("aim")
		gp_fire = gamepad.get_action_strength("fire")
		if gp_move.length() < 0.20:
			_gp_sprint_toggle = false
		gp_boost = _gp_sprint_toggle or (gamepad.get_action_strength("sprint") > 0.5)

	var move_vec: Vector2 = kb_move
	if move_vec.length() <= 0.05:
		move_vec = gp_move if gp_move.length() > 0.05 else hud.touch_move_vec
	var boost: bool = Input.is_key_pressed(KEY_SHIFT) or hud.touch_sprint_held or gp_boost

	if player.in_vehicle:
		if hud.touch_look_delta.length_squared() > 0.0001:
			vehicle.add_cam_orbit(hud.touch_look_delta.x)
			hud.touch_look_delta = Vector2.ZERO
		if gp_look.length_squared() > 0.001:
			vehicle.add_cam_orbit(gp_look.x * gamepad.look_sensitivity * delta)
		var throttle: float = -move_vec.y
		if gp_fire > 0.08 or gp_aim > 0.08:
			throttle = gp_fire - gp_aim
		vehicle.update_driving(delta, throttle, move_vec.x, boost, player.camera)
		player.global_position = vehicle.global_position + Vector3(0.0, 0.9, 0.0)
		player.noise_level = 78.0 if absf(vehicle.speed) > 1.0 else 36.0
		_check_vehicle_ramming_and_lights()
	else:
		vehicle.update_driving(delta, 0.0, 0.0, false, null)
		player.move_input = move_vec
		player.sprint_held = boost
		player.is_aiming = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or hud.touch_aim_held or (gp_aim > 0.28)
		player.fire_held = (_mouse_captured and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)) or hud.touch_fire_held or (gp_fire > 0.30)
		if hud.touch_look_delta.length_squared() > 0.0001:
			player.add_look_delta(hud.touch_look_delta.x, hud.touch_look_delta.y)
			hud.touch_look_delta = Vector2.ZERO
		if gp_look.length_squared() > 0.001:
			var curved_x: float = gp_look.x * (0.35 + 0.65 * absf(gp_look.x))
			var curved_y: float = gp_look.y * (0.35 + 0.65 * absf(gp_look.y))
			player.add_look_delta(curved_x * gamepad.look_sensitivity * delta, curved_y * gamepad.look_sensitivity * 0.78 * delta)

func _check_vehicle_ramming_and_lights() -> void:
	for c in creatures:
		if not c.is_alive():
			continue
		# Bright 4x4 Headlights dazzle & slow down Death Forest at night!
		if vehicle.is_point_in_headlight_beam(c.global_position):
			c.apply_headlight_dazzle(0.55)
		# Roadkill / Vehicle ramming at speed!
		if absf(vehicle.speed) > 5.5 and c.global_position.distance_to(vehicle.global_position) < 2.85:
			var died: bool = c.apply_vehicle_ram(absf(vehicle.speed), vehicle.global_position)
			sound.play_hit(true)
			_rumble_gamepad(0.60, 0.88, 0.24)
			if died:
				hud.show_toast("دهستَ %s بسيارة البعثة!" % c.display_name, 3.0)

func _update_creatures_and_tension(delta: float) -> void:
	var closest_stalker_dist: float = 999.0
	var danger_msg: String = ""

	for c in creatures:
		c.update_ai(delta, player)
		if not c.is_alive():
			continue
		var d: float = c.global_position.distance_to(player.global_position)
		if c.kind == RiftCreature.CreatureKind.DEATH_FOREST:
			closest_stalker_dist = minf(closest_stalker_dist, d)
			if c.state == RiftCreature.AIState.CHASE or c.state == RiftCreature.AIState.ATTACK:
				danger_msg = "⚠ المفترس الأعمى سمعك ويطاردك!"
			elif c.state == RiftCreature.AIState.INVESTIGATE and d < 24.0:
				danger_msg = "⚠ المفترس الأعمى يتتبع صوتك... تسلل بهدوء!"
		elif c.is_actively_hostile() and d < 26.0 and danger_msg == "":
			danger_msg = "⚠ ذئب الهُوّة يهاجمك!"

	hud.set_danger_banner(danger_msg != "", danger_msg)

	var stress: float = 0.0
	if not player.is_dead:
		if player.health < 38.0:
			stress = maxf(stress, (38.0 - player.health) / 38.0)
		if closest_stalker_dist < 22.0:
			stress = maxf(stress, 1.0 - (closest_stalker_dist / 22.0))

	if graphics != null:
		var stalk_close: float = clampf((26.0 - closest_stalker_dist) / 22.0, 0.0, 1.0)
		graphics.horror_fog_boost = lerpf(graphics.horror_fog_boost, stalk_close, minf(1.0, delta * 3.0))
		hud.set_horror_vignette(0.28 + maxf(stress, stalk_close) * 0.42)
		if stalk_close > 0.55 and randf() < delta * 1.6:
			hud.trigger_glitch(0.32 + stalk_close * 0.30)
			sound.play_glitch_sfx(false)

	if stress > 0.12:
		_heartbeat_timer -= delta
		if _heartbeat_timer <= 0.0:
			_heartbeat_timer = lerpf(1.05, 0.42, clampf(stress, 0.0, 1.0))
			sound.play_heartbeat(stress)

	# Simulation Wall Anomaly: approaching steep outer canyon wall triggers eerie metallic hum + brief glitch!
	if _wall_anomaly_cd > 0.0:
		_wall_anomaly_cd -= delta
	elif not player.is_dead and not _finale_triggered:
		var cur_h: float = RiftWorldCh1.get_height(player.global_position.x, player.global_position.z)
		if cur_h > 9.4:
			_wall_anomaly_cd = 28.0
			hud.trigger_glitch(0.52)
			sound.play_simulation_hum()
			if not _wall_anomaly_seen:
				_wall_anomaly_seen = true
				hud.show_toast("سمعتَ همهمة كهرباء باردة خلف الصخور... هذا الجدار ليس طبيعياً!", 4.6)

func _input(event: InputEvent) -> void:
	if gamepad != null and (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		if gamepad.handle_input_event(event):
			get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var kc: Key = (event as InputEventKey).keycode
		if hud.is_modal_open:
			if hud.is_gamepad_modal_open() and (kc == KEY_ESCAPE or kc == KEY_E or kc == KEY_SPACE):
				if gamepad != null: gamepad.cancel_remap()
				hud.close_gamepad_modal()
			elif not player.is_dead and not _finale_triggered and (kc == KEY_E or kc == KEY_ESCAPE or kc == KEY_SPACE):
				hud.close_note()
			return
		match kc:
			KEY_E: _on_interact()
			KEY_F: _on_flashlight_or_headlights()
			KEY_H: _on_quick_heal()
			KEY_C:
				if not player.in_vehicle: player.toggle_crouch()
			KEY_R:
				if not player.in_vehicle: player.trigger_reload()
			KEY_Q, KEY_1, KEY_2:
				if not player.in_vehicle: player.cycle_weapon()
			KEY_B:
				if player.in_vehicle: _on_vehicle_horn()
			KEY_V:
				if player.in_vehicle: _on_sleep_in_vehicle()
			KEY_T: _on_fast_forward_time()
			KEY_ESCAPE:
				_mouse_captured = false
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and not _is_mobile() and not hud.is_modal_open:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not _mouse_captured:
			_mouse_captured = true
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and _mouse_captured and not hud.is_modal_open:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if player.in_vehicle:
			vehicle.add_cam_orbit(mm.relative.x)
		else:
			player.add_look_delta(mm.relative.x, mm.relative.y)


func _scan_nearest_interactable() -> void:
	_nearest_interactable = {}
	_near_vehicle = false

	if player.is_dead or player.in_vehicle:
		hud.set_interact_prompt(false)
		return

	# Check proximity to 4x4 Expedition Vehicle first
	var d_car: float = player.global_position.distance_to(vehicle.global_position)
	if d_car <= 4.0:
		_near_vehicle = true
		hud.set_interact_prompt(true, vehicle.get_status_prompt(player.has_fuel_can, player.has_battery))
		return

	var best_d: float = 999.0
	for item in world.interactables:
		if bool(item.get("consumed", false)):
			continue
		var p: Vector3 = item["pos"] as Vector3
		var d: float = player.global_position.distance_to(p)
		if d <= float(item["radius"]) and d < best_d:
			best_d = d
			_nearest_interactable = item

	if not _nearest_interactable.is_empty():
		var ptxt: String = str(_nearest_interactable["prompt"])
		if str(_nearest_interactable["type"]) == "campfire" and world.campfire_lit and player.raw_meat > 0:
			ptxt = "شوي اللحم البري على نار المخيم (+70 صحة)"
		hud.set_interact_prompt(true, ptxt)
	else:
		hud.set_interact_prompt(false)

func _on_interact() -> void:
	if hud.is_modal_open or player.is_dead:
		return

	# Exit vehicle if currently driving
	if player.in_vehicle:
		var exit_pos: Vector3 = vehicle.exit_vehicle()
		player.set_in_vehicle(false)
		player.global_position = exit_pos
		hud.show_toast("نزلتَ من سيارة البعثة", 2.0)
		return

	# Interact with 4x4 Expedition Vehicle (Install Fuel / Battery / Drive!)
	if _near_vehicle:
		_interact_with_vehicle()
		return

	if _nearest_interactable.is_empty():
		return

	var itype: String = str(_nearest_interactable["type"])
	var data: Dictionary = _nearest_interactable["data"] as Dictionary

	if itype == "medkit":
		player.medkits += 1
		sound.play_loot()
		_consume_interactable(_nearest_interactable)
		hud.show_toast("التقطت حقيبة إسعافات! اضغط [H] أو زر علاج للاستخدام", 3.2)
	elif itype == "ammo":
		var wkey: String = str(data.get("weapon", "pistol"))
		var amt: int = int(data.get("amount", 6))
		player.add_ammo(wkey, amt)
		sound.play_loot()
		_consume_interactable(_nearest_interactable)
		var wn: String = "شوتقن" if wkey == "shotgun" else "ريفولفر .44"
		hud.show_toast("التقطت +%d ذخيرة %s" % [amt, wn])
	elif itype == "weapon_shotgun":
		player.unlock_shotgun(int(data.get("ammo", 6)))
		sound.play_loot()
		_consume_interactable(_nearest_interactable)
		hud.show_toast("حصلت على شوتقن M870! ممتاز لإيقاف المفترسات")
	elif itype == "fuel":
		player.has_fuel_can = true
		sound.play_loot()
		_consume_interactable(_nearest_interactable)
		hud.show_toast("حصلتَ على جالون البنزين! ارجع لسيارة البعثة في المخيم", 4.0)
		_refresh_objective()
	elif itype == "battery":
		player.has_battery = true
		sound.play_loot()
		_consume_interactable(_nearest_interactable)
		hud.show_toast("حصلتَ على البطارية 12V! ارجع لسيارة البعثة في المخيم", 4.0)
		_refresh_objective()
	elif itype == "creature_loot":
		var meat_n: int = int(data.get("meat", 1))
		var aw: String = str(data.get("ammo_weapon", "pistol"))
		var aa: int = int(data.get("ammo_amount", 4))
		var med_n: int = int(data.get("medkit", 0))
		player.raw_meat += meat_n
		player.add_ammo(aw, aa)
		player.medkits += med_n
		sound.play_loot()
		_consume_interactable(_nearest_interactable)
		var wn2: String = "شوتقن" if aw == "shotgun" else "ريفولفر .44"
		hud.show_toast("غنائم الصيد: +%d لحم بري (اشوِه على النار!) و +%d ذخيرة %s" % [meat_n, aa, wn2], 4.2)
	elif itype == "note":
		sound.play_paper_rustle()
		sound.play_whisper_drone()
		hud.trigger_glitch(0.38)
		hud.open_note(str(data.get("heading", "مذكرة")), str(data.get("body", "")))
		_notes_found += 1
	elif itype == "campfire":
		if not world.campfire_lit:
			world.ignite_campfire()
			_last_safe_spawn = world.get_campfire_world_pos() + Vector3(-2.6, 0.0, 2.8)
			sound.play_loot()
			hud.show_toast("أشعلت نار المخيم! الذئاب تخاف النار، وتقدر تشوي اللحم هنا", 4.2)
		elif player.raw_meat > 0:
			var n_cook: int = player.raw_meat
			player.cooked_meat += n_cook
			player.raw_meat = 0
			sound.play_heal()
			hud.show_toast("شويت %d قطعة لحم بري! اضغط [H] أو زر علاج (+70 صحة وطاقة)" % n_cook, 4.0)
		else:
			_trigger_sleep(str(data.get("place", "مخيم البعثة")))
	elif itype == "sleep":
		_trigger_sleep(str(data.get("place", "قمرة الطائرة")))

func _interact_with_vehicle() -> void:
	if vehicle.is_repaired():
		player.set_in_vehicle(true)
		vehicle.enter_vehicle()
		hud.show_toast("ركبتَ سيارة البعثة 4x4! [F] أنوار  •  [V] نوم داخل السيارة  •  [E] نزول", 4.2)
		return

	if player.has_fuel_can and not vehicle.has_fuel_installed:
		player.has_fuel_can = false
		vehicle.has_fuel_installed = true
		sound.play_loot()
		if vehicle.is_repaired():
			_on_vehicle_fully_repaired()
		else:
			hud.show_toast("تمت تعبئة البنزين! المتبقي: بطارية 12V عند الممر الشمالي", 4.2)
			_refresh_objective()
		return

	if player.has_battery and not vehicle.has_battery_installed:
		player.has_battery = false
		vehicle.has_battery_installed = true
		sound.play_loot()
		if vehicle.is_repaired():
			_on_vehicle_fully_repaired()
		else:
			hud.show_toast("تم تركيب البطارية! المتبقي: جالون البنزين غرب المخيم", 4.2)
			_refresh_objective()
		return

	# Missing parts -> guide player cleanly!
	hud.show_toast("السيارة تحتاج: جالون بنزين (غرب المخيم) + بطارية 12V (الممر الشمالي)", 4.5)
	_refresh_objective()

func _on_vehicle_fully_repaired() -> void:
	sound.play_horn()
	world.set_east_beacon_active(true)
	# Engine roar alerts nearby creatures for exciting escape tension!
	for c in creatures:
		c.alert_to_sound(vehicle.global_position, 85.0)
	hud.show_toast("اشتغل محرك السيارة 4x4! اركبها [E] وانطلق نحو الإشارة الخضراء في الجرف الشرقي!", 5.5)
	_refresh_objective()

func _on_flashlight_or_headlights() -> void:
	if player.in_vehicle:
		vehicle.toggle_headlights()
		hud.show_toast("أنوار السيارة: %s" % ("مفتوحة" if vehicle.headlights_on else "مطفأة"), 2.0)
	else:
		player.toggle_flashlight()

func _on_quick_heal() -> void:
	if player.is_dead:
		return
	var msg: String = player.use_quick_heal()
	if msg != "":
		hud.show_toast(msg, 3.2)

func _on_vehicle_horn() -> void:
	if not player.in_vehicle:
		return
	vehicle.honk_horn()
	for c in creatures:
		c.alert_to_sound(vehicle.global_position, 92.0)

func _on_sleep_in_vehicle() -> void:
	if not player.in_vehicle:
		return
	if absf(vehicle.speed) > 1.2:
		hud.show_toast("أوقف السيارة تماماً أولاً حتى تتمكن من النوم داخلها!", 2.5)
		return
	_last_safe_spawn = vehicle.global_position + Vector3(-2.6, 0.0, 0.0)
	_trigger_sleep("المقعد الخلفي للسيارة 4x4")

func _consume_interactable(item: Dictionary) -> void:
	item["consumed"] = true
	var n: Variant = item.get("node")
	if n is Node3D and is_instance_valid(n):
		(n as Node3D).queue_free()

func _trigger_sleep(place_name: String) -> void:
	for c in creatures:
		if c.is_actively_hostile() and c.global_position.distance_to(player.global_position) < 16.0:
			hud.show_toast("لا يمكنك النوم الآن — هناك مفترس قريب يطاردك!", 3.2)
			return

	player.controls_locked = true
	if place_name == "مخيم البعثة":
		_last_safe_spawn = world.get_campfire_world_pos() + Vector3(-2.6, 0.0, 2.8)
	var wake_msg: String = "استيقظت مع شروق الشمس... والهدوء يخيم على الهُوّة."
	if place_name == "قمرة الطائرة":
		wake_msg = "سمعت حركة ثقيلة حول الطائرة ليلاً... انظر للرمل حول الحطام!"
	elif place_name.contains("السيارة"):
		wake_msg = "أقفلت الأبواب ونمت بأمان داخل السيارة حتى أشرقت الشمس..."

	hud.play_fade_sequence("نوم في " + place_name, wake_msg, 2.2, func():
		graphics.set_time_of_day(6.4, true)
		player.rest_until_dawn()
		if place_name == "قمرة الطائرة":
			world.reveal_sleep_claw_marks()
		sound.play_eerie_distant_roar()
	)
	get_tree().create_timer(3.6).timeout.connect(func():
		if not player.is_dead:
			player.controls_locked = false
	)

func _refresh_objective() -> void:
	if _finale_triggered:
		hud.set_objective("استكشاف حر في وادي الهُوّة")
		return
	if vehicle.is_repaired():
		hud.set_objective("قُد سيارة البعثة نحو الإشارة الخضراء في الجرف الشرقي واخترق الحاجز!")
	elif not vehicle.has_fuel_installed and not player.has_fuel_can:
		hud.set_objective("ابحث عن جالون البنزين (الوادي الغربي) والبطارية 12V (الممر الشمالي)")
	elif not vehicle.has_battery_installed and not player.has_battery:
		hud.set_objective("ابحث عن البطارية 12V عند الممر الشمالي المنهار")
	else:
		hud.set_objective("عُد لسيارة البعثة في مخيم 1974 لتركيب القطع وتشغيلها")

func _build_compass_string() -> String:
	var target_name: String = ""
	var target_v2: Vector2 = RiftWorldCh1.POS_CAMP
	if vehicle.is_repaired():
		target_name = "مخرج الجرف الشرقي"
		target_v2 = RiftWorldCh1.POS_EAST_CLIFF
	elif player.has_fuel_can or player.has_battery:
		target_name = "سيارة البعثة 4x4"
		target_v2 = Vector2(vehicle.global_position.x, vehicle.global_position.z)
	elif not _visited_camp:
		target_name = "مخيم 1974"
		target_v2 = RiftWorldCh1.POS_CAMP
	elif not vehicle.has_fuel_installed:
		target_name = "جالون البنزين"
		target_v2 = RiftWorldCh1.POS_FUEL_CACHE
	elif not vehicle.has_battery_installed:
		target_name = "البطارية 12V (الممر الشمالي)"
		target_v2 = RiftWorldCh1.POS_NORTH_PASS + Vector2(-4.4, 2.2)

	var p2 := Vector2(player.global_position.x, player.global_position.z)
	var dist_m: int = int(round(p2.distance_to(target_v2)))
	var to_t: Vector2 = (target_v2 - p2).normalized()
	var cam_fwd3: Vector3 = -player.camera.global_transform.basis.z
	var cam_fwd := Vector2(cam_fwd3.x, cam_fwd3.z).normalized()
	var cross_v: float = cam_fwd.x * to_t.y - cam_fwd.y * to_t.x
	var dot_v: float = cam_fwd.dot(to_t)
	var arrow: String = "▲"
	if dot_v < -0.5: arrow = "▼"
	elif cross_v > 0.35: arrow = "▶"
	elif cross_v < -0.35: arrow = "◀"
	return "◈ %s %s (%dم)" % [arrow, target_name, dist_m]

func _check_story_milestones() -> void:
	var p2 := Vector2(player.global_position.x, player.global_position.z)
	if not _visited_camp and p2.distance_to(RiftWorldCh1.POS_CAMP) < 16.0:
		_visited_camp = true
		_refresh_objective()
		hud.show_toast("وصلت إلى مخيم 1974 — افحص السيارة 4x4 وأشعل نار المخيم!", 4.5)
	elif not _visited_pass and p2.distance_to(RiftWorldCh1.POS_NORTH_PASS) < 16.0:
		_visited_pass = true
		hud.show_toast("الممر الشمالي مسدود! التقط البطارية 12V واقرأ التحذير بجانب الديناميت", 4.5)

	# CHAPTER 1 CLIMAX FINALE: Break through East Cliff Barricade in the repaired 4x4!
	if not _finale_triggered and vehicle.is_repaired() and player.in_vehicle:
		if p2.distance_to(RiftWorldCh1.POS_EAST_CLIFF) < 9.5:
			_trigger_chapter1_finale()

func _trigger_chapter1_finale() -> void:
	_finale_triggered = true
	world.shatter_east_barricade()
	sound.play_explosion(0.0)
	sound.play_glitch_sfx(true)
	hud.trigger_glitch(1.0)
	_rumble_gamepad(0.95, 1.0, 0.70)
	vehicle.speed = 0.0
	_mouse_captured = false
	_refresh_objective()
	hud.show_toast("خطأ حرج في حدود القطاع 01 — جاري إيقاف المحاكاة...", 2.2)
	get_tree().create_timer(1.5).timeout.connect(func():
		sound.play_system_beep()
		sound.play_whisper_drone()
		hud.show_finale_screen(graphics.day_count, _kills_count, _notes_found)
	)

func _on_player_fired_shot(origin: Vector3, dir: Vector3, wcat: String, dmg: float, range_m: float, pellets: int, spread: float) -> void:
	if wcat == "shotgun":
		_rumble_gamepad(0.55, 0.90, 0.22)
	else:
		_rumble_gamepad(0.24, 0.55, 0.13)
	for c in creatures:
		c.alert_to_sound(player.global_position, 95.0)

	var space := get_world_3d().direct_space_state
	if space == null:
		return

	var hit_any_creature: bool = false
	var hit_headshot: bool = false

	for _i in range(pellets):
		var sdir: Vector3 = (dir + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
		var q := PhysicsRayQueryParameters3D.create(origin, origin + sdir * range_m)
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			var hp: Vector3 = hit["position"] as Vector3
			var col_obj: Variant = hit.get("collider")
			if col_obj is Node and (col_obj as Node).has_meta("creature"):
				var cr: RiftCreature = (col_obj as Node).get_meta("creature") as RiftCreature
				var is_head: bool = bool((col_obj as Node).get_meta("is_head", false))
				if cr != null and cr.is_alive():
					hit_any_creature = true
					if is_head: hit_headshot = true
					cr.apply_bullet_hit(dmg, is_head, player.global_position)
					_spawn_impact_puff(hp, Color(0.68, 0.06, 0.05, 0.88))
			else:
				_spawn_impact_puff(hp, Color(0.86, 0.72, 0.54, 0.72))

	if hit_any_creature:
		hud.show_hitmarker(hit_headshot)
		sound.play_hit(hit_headshot)

func _on_creature_attacked_player(damage: float, source_pos: Vector3, creature_name: String) -> void:
	# Being inside the steel 4x4 Jeep reduces bite/claw damage by 70%!
	var eff_dmg: float = damage * (0.30 if player.in_vehicle else 1.0)
	player.take_damage(eff_dmg, source_pos)
	if not player.is_dead:
		var extra: String = " ضرب هيكل السيارة!" if player.in_vehicle else (" أصابك! (-%d صحة)" % int(eff_dmg))
		hud.show_toast(creature_name + extra, 2.2)

func _on_creature_died(cr: RiftCreature) -> void:
	_kills_count += 1
	var is_st: bool = (cr.kind == RiftCreature.CreatureKind.DEATH_FOREST)
	world.spawn_creature_loot_drop(cr.global_position, is_st, player.active_weapon_key)
	hud.show_toast("قضيت على %s! اقترب منه لجمع اللحم البري وتعويض الذخيرة" % cr.display_name, 3.8)

func _on_player_damaged(_new_hp: float, _amount: float) -> void:
	hud.flash_damage()
	_rumble_gamepad(0.72, 0.96, 0.28)

func _on_player_died() -> void:
	if player.in_vehicle:
		vehicle.exit_vehicle()
		player.set_in_vehicle(false)
	_mouse_captured = false
	hud.show_death_screen()

func _on_respawn_player() -> void:
	player.respawn_at(_last_safe_spawn)
	for c in creatures:
		if c.is_alive() and c.global_position.distance_to(_last_safe_spawn) < 26.0:
			c.state = RiftCreature.AIState.PATROL
			c.global_position = Vector3(c._home_pos.x, RiftWorldCh1.get_height(c._home_pos.x, c._home_pos.z), c._home_pos.z)
	hud.show_toast("عدتَ إلى آخر نقطة أمان", 3.0)

func _spawn_impact_puff(pos: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.14; sm.height = 0.28
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = col
	mi.mesh = sm; mi.material_override = m; mi.global_position = pos
	add_child(mi)
	var tw := create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * 3.2, 0.28)
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, 0.28)
	tw.tween_callback(mi.queue_free)

func _on_cycle_quality() -> void:
	graphics.apply_quality_preset((graphics.quality_level + 1) % 3)
	hud.update_quality_button(graphics.get_quality_label())
	hud.show_toast("جودة الجرافيك: " + graphics.get_quality_label(), 2.2)

func _on_fast_forward_time() -> void:
	graphics.fast_forward_hours(3.0)
	var extra: String = "  — المفترس الأعمى يخرج ليلاً!" if graphics.is_night() else ""
	hud.show_toast("الوقت الآن: %s (%s)%s" % [graphics.get_clock_string(), graphics.get_time_period_arabic(), extra], 3.0)

# ==============================================================================
# PLAYSTATION CONTROLLER (AUTO-CALIBRATED & REMAPPABLE) COORDINATOR
# ==============================================================================
func _init_gamepad_support() -> void:
	gamepad = RiftGamepad.new()
	add_child(gamepad)
	gamepad.connection_changed.connect(_on_gamepad_conn_changed)
	gamepad.action_triggered.connect(_on_gamepad_action)
	gamepad.remap_completed.connect(_on_gamepad_remap_done)
	gamepad.live_input_detected.connect(func(txt: String): hud.set_gamepad_live_text(txt))
	if gamepad.is_connected_pad() and not _is_mobile():
		hud.set_touch_ui_hidden(true)
	_sync_gamepad_hud()

func _on_gamepad_conn_changed(connected: bool, joy_name: String) -> void:
	if connected:
		if not _is_mobile():
			hud.set_touch_ui_hidden(true)
		hud.show_toast("تم توصيل اليد (%s) • النمط: %s" % [joy_name, gamepad.get_profile_label()], 4.8)
	else:
		hud.show_toast("تم فصل يد التحكم — يمكنك اللعب بالكيبورد والماوس", 3.2)
	_sync_gamepad_hud()

func _sync_gamepad_hud() -> void:
	if hud != null and gamepad != null:
		hud.update_gamepad_ui(gamepad)

func _on_toggle_gamepad() -> void:
	gamepad.enabled = not gamepad.enabled
	gamepad.save_config()
	_sync_gamepad_hud()
	hud.show_toast("يد البلايستيشن: %s" % ("مفعّلة" if gamepad.enabled else "متوقفة"), 2.4)

func _on_toggle_rumble() -> void:
	gamepad.rumble_enabled = not gamepad.rumble_enabled
	gamepad.save_config()
	_sync_gamepad_hud()
	if gamepad.rumble_enabled:
		_rumble_gamepad(0.45, 0.45, 0.16)

func _on_cycle_gamepad_profile() -> void:
	gamepad.cycle_profile()
	_sync_gamepad_hud()
	hud.show_toast("نمط اليد الآن: " + gamepad.get_profile_label(), 3.0)

func _on_calibrate_gamepad() -> void:
	gamepad.start_calibration(0.45)
	hud.set_gamepad_live_text("تمت المعايرة! اترك العصا و L2/R2 لنصف ثانية...")
	hud.show_toast("تمت إعادة معايرة السكوب والمحاور بنجاح!", 2.8)

func _on_begin_gamepad_remap(action_name: String) -> void:
	gamepad.begin_remap(action_name)
	_sync_gamepad_hud()
	hud.set_gamepad_live_text("اضغط الآن على الزر المطلوب في يد البلايستيشن...")

func _on_gamepad_remap_done(action_name: String, bind_label: String) -> void:
	_sync_gamepad_hud()
	var ar: String = str(RiftGamepad.ACTION_ARABIC.get(action_name, action_name))
	hud.set_gamepad_live_text("تم الربط وحفظ الإعداد: %s ➔ [ %s ]" % [ar, bind_label])
	hud.show_toast("تم ضبط زر %s ➔ [ %s ]" % [ar, bind_label], 2.8)

func _rumble_gamepad(weak: float, strong: float, dur: float) -> void:
	if gamepad != null:
		gamepad.rumble(weak, strong, dur)

func _on_gamepad_action(act: String) -> void:
	if act == "menu":
		gamepad.cancel_remap()
		hud.toggle_gamepad_modal()
		_sync_gamepad_hud()
		return

	if hud.is_modal_open:
		if hud.is_gamepad_modal_open():
			if act == "crouch":
				gamepad.cancel_remap()
				hud.close_gamepad_modal()
		elif player.is_dead:
			if act == "interact":
				hud.hide_death_screen()
				_on_respawn_player()
		elif _finale_triggered:
			if act == "interact":
				hud.hide_finale_screen()
				hud.free_roam_requested.emit()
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
			if player.in_vehicle:
				_on_sleep_in_vehicle()
			else:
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
		"time_ff":
			_on_fast_forward_time()
		"quality":
			_on_cycle_quality()
