extends Node3D
class_name RiftPlayerController

# ==================== THE RIFT (الهُوّة) — SMOOTH SURVIVAL CONTROLLER ====================
# - Inertia-based acceleration & deceleration (zero robotic snapping)
# - Over-the-shoulder cinematic camera with smooth ADS zoom, walk bob & wall collision raycast
# - Crouch stealth mode, Stamina, Fatigue, Noise Meter & Smooth Aiming Flashlight (SpotLight3D)

signal fired_shot(origin: Vector3, dir: Vector3, weapon_cat: String, damage: float, range_m: float, pellets: int, spread: float)
signal weapon_state_changed()
signal player_damaged(new_hp: float, amount: float)
signal player_died()

var character: CombatCharacter
var camera: Camera3D
var flashlight: SpotLight3D
var muzzle_light: OmniLight3D

# Look & Smooth Motion
var cam_yaw: float = 0.45
var cam_pitch: float = -0.14
var body_yaw: float = 0.45
var velocity_xz: Vector2 = Vector2.ZERO
var _cam_current_pos: Vector3 = Vector3.ZERO
var _bob_phase: float = 0.0
var _recoil_pitch: float = 0.0
var _muzzle_flash_t: float = 0.0
var _step_timer: float = 0.0
var _anim_moving_latch: bool = false

# Survival Stats
var health: float = 100.0
var max_health: float = 100.0
var stamina: float = 100.0
var fatigue: float = 12.0 # 0 = rested, 100 = exhausted
var noise_level: float = 0.0 # 0..100 (used by Blind Stalker in Step 2!)

# States
var is_crouched: bool = false
var is_aiming: bool = false
var is_sprinting: bool = false
var flashlight_on: bool = false
var controls_locked: bool = false
var is_dead: bool = false
var in_vehicle: bool = false
var _shake_trauma: float = 0.0

# Survival Backpack & Repair Parts
var raw_meat: int = 0
var cooked_meat: int = 0
var medkits: int = 1
var has_fuel_can: bool = false
var has_battery: bool = false

# Scarcity Weapons (Starts with Revolver .44 ONLY; Shotgun unlocks at 1974 Camp!)
var unlocked_weapons: Array[String] = ["pistol"]
var active_weapon_key: String = "pistol"
var weapon_stats: Dictionary = {
	"pistol":  {"name": "ريفولفر .44", "mag": 6, "mag_max": 6, "res": 6, "dmg": 48.0, "rpm": 2.2, "reload": 1.6, "range": 95.0, "pellets": 1, "spread": 0.010, "recoil": 0.045, "noise": 88.0},
	"shotgun": {"name": "شوتقن M870", "mag": 0, "mag_max": 6, "res": 0, "dmg": 24.0, "rpm": 1.25,"reload": 2.1, "range": 48.0, "pellets": 6, "spread": 0.055, "recoil": 0.072, "noise": 100.0},
	"assault": {"name": "كلاش AK-47", "mag": 0, "mag_max": 30, "res": 0, "dmg": 36.0, "rpm": 8.5, "reload": 1.7, "range": 145.0, "pellets": 1, "spread": 0.016, "recoil": 0.025, "noise": 95.0}
}
var _fire_cd: float = 0.0
var _reload_t: float = 0.0
var _fire_pose_t: float = 0.0

# Input Feed (unified PC keyboard + Android touch HUD)
var move_input: Vector2 = Vector2.ZERO
var sprint_held: bool = false
var fire_held: bool = false

var _world: Node3D
var _sound: SoundEngine

func setup(world: Node3D, sound: SoundEngine, start_pos: Vector3) -> void:
	_world = world
	_sound = sound
	global_position = start_pos

	# Create & Activate Cinematic Third-Person Camera FIRST (guarantees 3D view is always active!)
	camera = Camera3D.new()
	camera.top_level = true
	camera.cull_mask = 1048575
	camera.fov = 56.0
	camera.near = 0.15
	camera.far = 220.0
	add_child(camera)
	camera.global_position = start_pos + Vector3(0.45, 2.1, 3.4)
	camera.look_at(start_pos + Vector3(0.0, 1.4, -10.0), Vector3.UP)
	camera.current = true
	camera.make_current()
	camera.call_deferred("make_current")

	character = CombatCharacter.new()
	add_child(character)
	character.setup_character()
	character._strip_embedded_cameras(character)
	_equip_active_weapon_visual()
	character.play_state_smooth("idle", 0.2, 1.0, true)

	# Realistic Tactical Flashlight (SpotLight3D)
	flashlight = SpotLight3D.new()
	flashlight.light_color = Color(1.0, 0.94, 0.82)
	flashlight.light_energy = 4.2
	flashlight.spot_range = 34.0
	flashlight.spot_angle = 30.0
	flashlight.spot_attenuation = 1.4
	flashlight.shadow_enabled = false
	flashlight.visible = false
	add_child(flashlight)

	# Muzzle Flash Point Light
	muzzle_light = OmniLight3D.new()
	muzzle_light.light_color = Color(1.0, 0.72, 0.30)
	muzzle_light.light_energy = 0.0
	muzzle_light.omni_range = 8.0
	add_child(muzzle_light)

	_cam_current_pos = global_position + Vector3(0.0, 2.0, 3.8)
	weapon_state_changed.emit()

func _equip_active_weapon_visual() -> void:
	if character == null:
		return
	var idx: int = character.get_slot_index_by_category(active_weapon_key)
	character.equip_slot(idx)

func unlock_shotgun(ammo_amount: int) -> void:
	if not unlocked_weapons.has("shotgun"):
		unlocked_weapons.append("shotgun")
	var st: Dictionary = weapon_stats["shotgun"] as Dictionary
	var to_mag: int = mini(int(st["mag_max"]) - int(st["mag"]), ammo_amount)
	st["mag"] = int(st["mag"]) + to_mag
	st["res"] = int(st["res"]) + (ammo_amount - to_mag)
	active_weapon_key = "shotgun"
	_equip_active_weapon_visual()
	weapon_state_changed.emit()

func unlock_assault(ammo_amount: int) -> void:
	if not unlocked_weapons.has("assault"):
		unlocked_weapons.append("assault")
	var st: Dictionary = weapon_stats["assault"] as Dictionary
	var to_mag: int = mini(int(st["mag_max"]) - int(st["mag"]), ammo_amount)
	st["mag"] = int(st["mag"]) + to_mag
	st["res"] = int(st["res"]) + (ammo_amount - to_mag)
	active_weapon_key = "assault"
	_equip_active_weapon_visual()
	weapon_state_changed.emit()

func add_ammo(wkey: String, amount: int) -> void:
	if weapon_stats.has(wkey):
		var st: Dictionary = weapon_stats[wkey] as Dictionary
		st["res"] = int(st["res"]) + amount
		weapon_state_changed.emit()

func cycle_weapon() -> void:
	if unlocked_weapons.size() <= 1 or _reload_t > 0.0:
		return
	var cur_i: int = unlocked_weapons.find(active_weapon_key)
	active_weapon_key = unlocked_weapons[(cur_i + 1) % unlocked_weapons.size()]
	_equip_active_weapon_visual()
	if _sound != null: _sound.play_ui_click()
	weapon_state_changed.emit()

func toggle_crouch() -> void:
	is_crouched = not is_crouched
	if is_crouched:
		is_sprinting = false

func toggle_flashlight() -> void:
	flashlight_on = not flashlight_on
	if flashlight != null:
		flashlight.visible = flashlight_on
	if _sound != null:
		_sound.play_flashlight_click()

func trigger_reload() -> void:
	if _reload_t > 0.0:
		return
	var st: Dictionary = weapon_stats[active_weapon_key] as Dictionary
	if int(st["mag"]) >= int(st["mag_max"]) or int(st["res"]) <= 0:
		return
	_reload_t = float(st["reload"])
	character.play_state_smooth("reload", 0.16, 1.0, true)
	if _sound != null:
		_sound.play_reload()
	weapon_state_changed.emit()

func add_look_delta(dx: float, dy: float) -> void:
	if controls_locked:
		return
	var sens: float = 0.0024 if is_aiming else 0.0040
	cam_yaw -= dx * sens
	cam_pitch = clampf(cam_pitch - dy * sens, -0.78, 0.62)

func rest_until_dawn() -> void:
	fatigue = 0.0
	stamina = 100.0
	health = minf(max_health, health + 22.0)

func heal(amount: float) -> void:
	health = minf(max_health, health + amount)
	if _sound != null:
		_sound.play_heal()

func _process(delta: float) -> void:
	_update_timers(delta)
	if in_vehicle:
		# Vehicle controller handles position, camera & engine noise while driving
		flashlight.visible = false
		_update_survival_meters(delta)
		return
	if not controls_locked:
		_update_movement(delta)
		_update_shooting(delta)
	else:
		velocity_xz = velocity_xz.lerp(Vector2.ZERO, minf(1.0, delta * 8.0))
		character.play_state_smooth("idle", 0.25, 1.0)
	_update_camera_and_flashlight(delta)
	_update_survival_meters(delta)

func _update_timers(delta: float) -> void:
	if _fire_cd > 0.0: _fire_cd = maxf(0.0, _fire_cd - delta)
	if _fire_pose_t > 0.0: _fire_pose_t = maxf(0.0, _fire_pose_t - delta)
	if _recoil_pitch > 0.0: _recoil_pitch = lerpf(_recoil_pitch, 0.0, minf(1.0, delta * 9.0))
	if _shake_trauma > 0.0: _shake_trauma = maxf(0.0, _shake_trauma - delta * 2.4)
	if _muzzle_flash_t > 0.0:
		_muzzle_flash_t -= delta
		muzzle_light.light_energy = 5.5 if _muzzle_flash_t > 0.0 else 0.0
	if _reload_t > 0.0:
		_reload_t -= delta
		if _reload_t <= 0.0:
			_finish_reload()

func _finish_reload() -> void:
	var st: Dictionary = weapon_stats[active_weapon_key] as Dictionary
	var need: int = int(st["mag_max"]) - int(st["mag"])
	var take: int = mini(need, int(st["res"]))
	st["mag"] = int(st["mag"]) + take
	st["res"] = int(st["res"]) - take
	character.is_reloading_pose = false
	weapon_state_changed.emit()

func _update_movement(delta: float) -> void:
	var inp: Vector2 = move_input
	if inp.length() > 1.0:
		inp = inp.normalized()

	var tired_mult: float = 0.78 if fatigue > 80.0 else 1.0
	is_sprinting = sprint_held and inp.length() > 0.45 and not is_crouched and not is_aiming and stamina > 8.0 and _reload_t <= 0.0
	var target_speed: float = 3.1
	if is_crouched:
		target_speed = 1.85
	elif is_aiming:
		target_speed = 2.1
	elif is_sprinting:
		target_speed = 5.65 * tired_mult
	else:
		target_speed = 3.25 * tired_mult

	# Camera-relative world movement direction
	var fwd := Vector2(-sin(cam_yaw), -cos(cam_yaw))
	var right := Vector2(cos(cam_yaw), -sin(cam_yaw))
	var wish_dir: Vector2 = (fwd * (-inp.y) + right * inp.x)
	if wish_dir.length() > 0.01:
		wish_dir = wish_dir.normalized()

	var accel: float = 9.5 if wish_dir.length() > 0.01 else 11.0
	velocity_xz = velocity_xz.lerp(wish_dir * target_speed * inp.length(), minf(1.0, delta * accel))

	var next_x: float = global_position.x + velocity_xz.x * delta
	var next_z: float = global_position.z + velocity_xz.y * delta

	# Keep player inside the enclosed Canyon Basin (steep cliffs act as natural boundary!)
	var next_h: float = RiftWorldCh1.get_height(next_x, next_z)
	var cur_h: float = RiftWorldCh1.get_height(global_position.x, global_position.z)
	var slope: float = (next_h - cur_h) / maxf(velocity_xz.length() * delta, 0.05)
	if next_h > 11.5 and slope > 0.65:
		next_x = global_position.x
		next_z = global_position.z
		velocity_xz *= 0.25

	# Smooth circle obstacle slide around plane, tents, jeep & large boulders
	if _world != null:
		var p2 := Vector2(next_x, next_z)
		for ob in _world.obstacle_colliders:
			var op: Vector2 = ob["pos"] as Vector2
			var rad: float = float(ob["r"]) + 0.45
			var diff: Vector2 = p2 - op
			var d: float = diff.length()
			if d < rad and d > 0.001:
				p2 = op + diff.normalized() * rad
		next_x = p2.x
		next_z = p2.y

	var ground_y: float = RiftWorldCh1.get_height(next_x, next_z)
	global_position = Vector3(next_x, lerpf(global_position.y, ground_y, minf(1.0, delta * 18.0)), next_z)

	# Smooth Red-Dead-style character facing: faces camera when aiming/firing, faces walk direction when exploring
	var speed_abs: float = velocity_xz.length()
	var want_body_yaw: float = body_yaw
	if is_aiming or _fire_pose_t > 0.0:
		want_body_yaw = cam_yaw + PI
	elif speed_abs > 0.22:
		want_body_yaw = atan2(velocity_xz.x, velocity_xz.y)
	body_yaw = lerp_angle(body_yaw, want_body_yaw, minf(1.0, delta * (14.0 if is_aiming else 9.5)))
	character.rotation.y = body_yaw

	# Smooth Animation State Machine with Hysteresis (zero walk/idle flickering on gentle touch drag!)
	if speed_abs > 0.36:
		_anim_moving_latch = true
	elif speed_abs < 0.16:
		_anim_moving_latch = false

	if _reload_t > 0.0:
		pass
	elif _fire_pose_t > 0.0:
		character.play_state_smooth("fire", 0.08, 1.15)
	elif is_crouched:
		if _anim_moving_latch:
			character.play_state_smooth("walk", 0.24, clampf(speed_abs / 2.2, 0.52, 0.88))
		else:
			character.play_state_smooth("crouch", 0.24, 1.0)
	elif is_sprinting and speed_abs > 3.8:
		character.play_state_smooth("run", 0.20, clampf(speed_abs / 4.9, 0.92, 1.28))
	elif _anim_moving_latch:
		character.play_state_smooth("walk", 0.24, clampf(speed_abs / 2.9, 0.58, 1.15))
	else:
		character.play_state_smooth("idle", 0.28, 1.0)

	# Footstep cadence & walk head-bob
	if speed_abs > 0.45:
		var freq: float = 9.2 if is_sprinting else (5.0 if is_crouched else 6.8)
		_bob_phase += delta * freq
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_timer = 0.32 if is_sprinting else (0.64 if is_crouched else 0.46)
			if _sound != null:
				_sound.play_footstep(is_sprinting, is_crouched)
	else:
		_step_timer = 0.12

func _update_shooting(_delta: float) -> void:
	if not fire_held or _fire_cd > 0.0 or _reload_t > 0.0:
		return
	var st: Dictionary = weapon_stats[active_weapon_key] as Dictionary
	if int(st["mag"]) <= 0:
		if int(st["res"]) > 0:
			trigger_reload()
		else:
			_fire_cd = 0.4
			if _sound != null: _sound.play_flashlight_click()
		return

	st["mag"] = int(st["mag"]) - 1
	_fire_cd = 1.0 / float(st["rpm"])
	_fire_pose_t = 0.28
	_recoil_pitch = minf(0.14, _recoil_pitch + float(st["recoil"]))
	noise_level = maxf(noise_level, float(st["noise"]))

	# Muzzle flash & audio
	var mpos: Vector3 = character.get_muzzle_global_pos()
	muzzle_light.global_position = mpos
	_muzzle_flash_t = 0.055
	if _sound != null:
		_sound.play_gunshot(active_weapon_key)

	var aim_dir: Vector3 = -camera.global_transform.basis.z.normalized()
	fired_shot.emit(camera.global_position, aim_dir, active_weapon_key, float(st["dmg"]), float(st["range"]), int(st["pellets"]), float(st["spread"]))
	weapon_state_changed.emit()

func _update_camera_and_flashlight(delta: float) -> void:
	var pivot_y: float = 1.18 if is_crouched else 1.56
	var bob_y: float = sin(_bob_phase) * (0.048 if is_sprinting else 0.024) * clampf(velocity_xz.length() / 3.0, 0.0, 1.0)
	var pivot := global_position + Vector3(0.0, pivot_y + bob_y, 0.0)

	var shoulder_right: float = 0.56 if is_aiming else 0.44
	var dist_back: float = 1.55 if is_aiming else 3.15
	var shake_x: float = sin(float(Time.get_ticks_msec()) * 0.048) * _shake_trauma * 0.07
	var shake_y: float = cos(float(Time.get_ticks_msec()) * 0.062) * _shake_trauma * 0.06
	var eff_pitch: float = clampf(cam_pitch + _recoil_pitch + shake_y, -0.82, 0.68)

	var rot_basis := Basis.from_euler(Vector3(eff_pitch, cam_yaw + shake_x, 0.0))
	var offset: Vector3 = rot_basis * Vector3(shoulder_right, 0.14, dist_back)
	var desired_pos: Vector3 = pivot + offset

	# Camera wall-collision raycast so canyon rocks never block player's view
	var space := get_world_3d().direct_space_state
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(pivot, desired_pos)
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			var hp: Vector3 = hit["position"] as Vector3
			if pivot.distance_to(hp) > 0.75:
				desired_pos = pivot.lerp(hp, 0.86)

	var min_y: float = RiftWorldCh1.get_height(desired_pos.x, desired_pos.z) + 0.35
	if desired_pos.y < min_y:
		desired_pos.y = min_y

	if not desired_pos.is_finite():
		desired_pos = global_position + Vector3(0.0, 2.2, 3.5)
	if not _cam_current_pos.is_finite():
		_cam_current_pos = desired_pos
	_cam_current_pos = _cam_current_pos.lerp(desired_pos, minf(1.0, delta * 14.0))
	if not camera.current:
		camera.make_current()
	camera.global_position = _cam_current_pos
	var look_target: Vector3 = pivot + rot_basis * Vector3(shoulder_right * 0.65, 0.04, -14.0)
	if look_target.is_finite() and _cam_current_pos.distance_squared_to(look_target) > 0.01:
		camera.look_at(look_target, Vector3.UP)
	camera.fov = lerpf(camera.fov, 40.0 if is_aiming else (61.0 if is_sprinting else 55.0), minf(1.0, delta * 10.0))

	# Smooth hand-aimed Flashlight
	if flashlight != null and flashlight.visible:
		var fl_pos: Vector3 = global_position + Vector3(0.0, 1.38 if not is_crouched else 0.98, 0.0) + rot_basis * Vector3(0.22, 0.0, -0.35)
		flashlight.global_position = fl_pos
		var fl_target: Vector3 = fl_pos + rot_basis * Vector3(0.0, -0.04, -22.0)
		flashlight.look_at(fl_target, Vector3.UP)

func _update_survival_meters(delta: float) -> void:
	if is_sprinting:
		stamina = maxf(0.0, stamina - delta * 18.0)
	else:
		var regen: float = 16.0 if velocity_xz.length() < 0.4 else 9.0
		stamina = minf(100.0, stamina + delta * regen)

	# Gradual fatigue buildup over the day
	fatigue = minf(100.0, fatigue + delta * (0.28 if is_sprinting else 0.09))

	# Noise calculation (decays smoothly after gunshots; crouch is nearly silent!)
	var speed_abs: float = velocity_xz.length()
	var move_noise: float = 0.0
	if speed_abs > 0.3:
		if is_crouched: move_noise = 12.0
		elif is_sprinting: move_noise = 68.0
		else: move_noise = 32.0
	if noise_level > move_noise:
		noise_level = maxf(move_noise, noise_level - delta * 38.0)
	else:
		noise_level = lerpf(noise_level, move_noise, minf(1.0, delta * 6.0))

func take_damage(amount: float, source_pos: Vector3) -> void:
	if is_dead or controls_locked:
		return
	health = maxf(0.0, health - amount)
	_shake_trauma = minf(1.0, _shake_trauma + 0.72)
	# Knockback nudge away from creature
	var away := Vector2(global_position.x - source_pos.x, global_position.z - source_pos.z)
	if away.length() > 0.01:
		velocity_xz += away.normalized() * 3.8
	if _sound != null:
		_sound.play_player_hurt()
	player_damaged.emit(health, amount)
	if health <= 0.0:
		is_dead = true
		controls_locked = true
		character.play_state_smooth("die", 0.14, 1.0, true)
		player_died.emit()

func respawn_at(pos: Vector3) -> void:
	is_dead = false
	controls_locked = false
	health = max_health
	stamina = 100.0
	fatigue = 15.0
	velocity_xz = Vector2.ZERO
	_shake_trauma = 0.0
	global_position = Vector3(pos.x, RiftWorldCh1.get_height(pos.x, pos.z), pos.z)
	# Ensure player always has at least 6 revolver rounds so they are never soft-locked!
	var pst: Dictionary = weapon_stats["pistol"] as Dictionary
	if int(pst["mag"]) + int(pst["res"]) < 6:
		pst["mag"] = 6
	character.play_state_smooth("idle", 0.2, 1.0, true)
	weapon_state_changed.emit()

func set_in_vehicle(driving: bool) -> void:
	in_vehicle = driving
	character.visible = not driving
	if driving:
		velocity_xz = Vector2.ZERO
		is_aiming = false
		fire_held = false
		flashlight_on = false
		if flashlight != null: flashlight.visible = false

func get_total_heal_items() -> int:
	return cooked_meat + medkits + raw_meat

func use_quick_heal() -> String:
	if is_dead:
		return ""
	if cooked_meat > 0:
		cooked_meat -= 1
		health = minf(max_health, health + 70.0)
		stamina = 100.0
		fatigue = maxf(0.0, fatigue - 45.0)
		if _sound != null: _sound.play_heal()
		return "أكلت لحماً مشوياً (+70 صحة، طاقة كاملة، نشاط!)"
	elif medkits > 0:
		medkits -= 1
		health = minf(max_health, health + 55.0)
		if _sound != null: _sound.play_heal()
		return "استخدمت ضمادة إسعافات (+55 صحة)"
	elif raw_meat > 0:
		raw_meat -= 1
		health = minf(max_health, health + 28.0)
		stamina = minf(100.0, stamina + 40.0)
		if _sound != null: _sound.play_heal()
		return "أكلت لحماً نيئاً (+28 صحة — شويه على النار يعطي +70!)"
	return "لا يوجد علاج أو لحم في حقيبتك! اصطد الذئاب أو فتّش الحطام"
