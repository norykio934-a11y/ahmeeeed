extends Node
class_name SoundEngine

# ==================== HABOB PRO — FULL IN-GAME AUDIO ENGINE ====================
# Synthesizes realistic looping Vehicle Engine, Cargo Plane Propellers, Desert/Skydive Wind,
# Gunshots (AK-47, Shotgun, Sniper, Revolver, Distant), Footsteps, Reload, Hit/Headshot,
# Grenade Explosion, Horn, Tire Screech, Parachute Open, Loot, Heal, and Booyah Fanfare.
# Automatically upgrades any sound if the user places matching .mp3/.wav/.ogg in assets_drop/sfx/!

const MIX_RATE: int = 22050

var _streams: Dictionary = {}
var _one_shot_pool: Array[AudioStreamPlayer] = []
var _pool_cursor: int = 0

var _p_engine: AudioStreamPlayer
var _p_plane: AudioStreamPlayer
var _p_wind: AudioStreamPlayer

var _muted: bool = false
var _engine_target_db: float = -60.0
var _engine_target_pitch: float = 0.72
var _plane_target_db: float = -60.0
var _wind_target_db: float = -24.0
var _wind_target_pitch: float = 0.85

func _ready() -> void:
	_build_procedural_library()
	_load_custom_sfx_overrides()
	_setup_players()

func _setup_players() -> void:
	for _i in range(10):
		var p := AudioStreamPlayer.new()
		p.volume_db = -4.0
		add_child(p)
		_one_shot_pool.append(p)

	_p_engine = AudioStreamPlayer.new()
	_p_engine.stream = _streams.get("engine_loop")
	_p_engine.volume_db = -60.0
	add_child(_p_engine)
	_p_engine.play()

	_p_plane = AudioStreamPlayer.new()
	_p_plane.stream = _streams.get("plane_loop")
	_p_plane.volume_db = -60.0
	add_child(_p_plane)
	_p_plane.play()

	_p_wind = AudioStreamPlayer.new()
	_p_wind.stream = _streams.get("wind_loop")
	_p_wind.volume_db = -26.0
	add_child(_p_wind)
	_p_wind.play()

func set_muted(m: bool) -> void:
	_muted = m
	if _muted:
		_p_engine.volume_db = -80.0
		_p_plane.volume_db = -80.0
		_p_wind.volume_db = -80.0

func is_muted() -> bool:
	return _muted

func _process(delta: float) -> void:
	if _muted:
		return
	var k: float = minf(1.0, delta * 7.5)
	_p_engine.volume_db = lerpf(_p_engine.volume_db, _engine_target_db, k)
	_p_engine.pitch_scale = lerpf(_p_engine.pitch_scale, clampf(_engine_target_pitch, 0.50, 2.25), k)
	_p_plane.volume_db = lerpf(_p_plane.volume_db, _plane_target_db, k)
	_p_wind.volume_db = lerpf(_p_wind.volume_db, _wind_target_db, k)
	_p_wind.pitch_scale = lerpf(_p_wind.pitch_scale, clampf(_wind_target_pitch, 0.65, 1.85), k)

func update_vehicle_engine(active: bool, speed_abs: float, turbo: bool) -> void:
	if not active:
		_engine_target_db = -65.0
		_engine_target_pitch = 0.65
		return
	var norm: float = clampf(speed_abs / 32.0, 0.0, 1.0)
	_engine_target_db = lerpf(-11.0, -2.0, norm) + (2.0 if turbo else 0.0)
	_engine_target_pitch = lerpf(0.70, 1.72, norm) + (0.24 if turbo else 0.0)

func update_plane_audio(active: bool, dist: float = 0.0) -> void:
	if not active:
		_plane_target_db = -65.0
		return
	var atten: float = clampf(1.0 - dist / 280.0, 0.0, 1.0)
	_plane_target_db = lerpf(-50.0, -5.0, atten)

func update_wind_audio(mode: String) -> void:
	match mode:
		"skydive":
			_wind_target_db = -4.0
			_wind_target_pitch = 1.45
		"parachute":
			_wind_target_db = -11.0
			_wind_target_pitch = 1.08
		"vehicle":
			_wind_target_db = -18.0
			_wind_target_pitch = 1.15
		"plane":
			_wind_target_db = -14.0
			_wind_target_pitch = 0.95
		_:
			_wind_target_db = -23.0
			_wind_target_pitch = 0.82

func _play_one_shot(key: String, vol_db: float = -4.0, pitch: float = 1.0) -> void:
	if _muted or not _streams.has(key):
		return
	var p: AudioStreamPlayer = _one_shot_pool[_pool_cursor]
	_pool_cursor = (_pool_cursor + 1) % _one_shot_pool.size()
	p.stream = _streams[key]
	p.volume_db = vol_db
	p.pitch_scale = clampf(pitch, 0.45, 2.2)
	p.play()

func play_gunshot(cat: String) -> void:
	var jitter: float = randf_range(0.94, 1.06)
	match cat:
		"shotgun":
			_play_one_shot("gun_shotgun", -1.5, jitter)
		"sniper":
			_play_one_shot("gun_sniper", -1.0, jitter)
		"pistol":
			_play_one_shot("gun_pistol", -3.0, jitter)
		_:
			_play_one_shot("gun_rifle", -2.5, jitter)

func play_distant_shot(dist: float) -> void:
	if dist > 230.0:
		return
	var atten: float = clampf(1.0 - dist / 230.0, 0.05, 1.0)
	var db: float = lerpf(-28.0, -8.5, atten)
	_play_one_shot("gun_distant", db, randf_range(0.84, 1.14))

func play_reload() -> void:
	_play_one_shot("reload", -4.0, randf_range(0.96, 1.04))

func play_footstep(sprinting: bool, crouched: bool) -> void:
	var db: float = -9.5 if sprinting else (-19.0 if crouched else -13.5)
	_play_one_shot("footstep", db, randf_range(0.84, 1.18))

func play_hit(is_headshot: bool) -> void:
	if is_headshot:
		_play_one_shot("headshot", -1.0, 1.05)
	else:
		_play_one_shot("hit", -5.0, randf_range(0.95, 1.08))

func play_explosion(dist: float = 0.0) -> void:
	var atten: float = clampf(1.0 - dist / 200.0, 0.12, 1.0)
	_play_one_shot("explosion", lerpf(-22.0, 0.0, atten), randf_range(0.92, 1.06))

func play_chute_open() -> void:
	_play_one_shot("chute_open", -2.0, 1.0)

func play_horn() -> void:
	_play_one_shot("horn", -3.5, 1.0)

func play_tire_screech() -> void:
	_play_one_shot("tire_screech", -9.0, randf_range(0.92, 1.08))

func play_loot() -> void:
	_play_one_shot("loot", -5.0, randf_range(0.96, 1.06))

func play_heal() -> void:
	_play_one_shot("heal", -5.5, 1.0)

func play_booyah() -> void:
	_play_one_shot("booyah", -2.0, 1.0)

func play_ui_click() -> void:
	_play_one_shot("hit", -10.0, 1.35)

func _mk_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var n: int = samples.size()
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in range(n):
		var v: int = clampi(int(samples[i] * 32767.0), -32768, 32767)
		bytes.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = n
	return wav

func _build_procedural_library() -> void:
	# 1. Vehicle Engine Loop (1.0s seamless V8/diesel pickup rumble)
	var eng_n: int = MIX_RATE
	var eng := PackedFloat32Array()
	eng.resize(eng_n)
	var lp_e: float = 0.0
	for i in range(eng_n):
		var t: float = float(i) / float(MIX_RATE)
		var f0: float = 44.0
		var cyl: float = sin(TAU * f0 * t) * 0.44 + sin(TAU * f0 * 2.0 * t) * 0.28 + sin(TAU * f0 * 3.0 * t) * 0.16 + sin(TAU * f0 * 0.5 * t) * 0.24
		var exhaust: float = tanh(cyl * 2.2) * 0.62
		lp_e = lerpf(lp_e, randf_range(-1.0, 1.0), 0.12)
		var mod: float = 0.85 + 0.15 * sin(TAU * 11.0 * t)
		eng[i] = clampf((exhaust + lp_e * 0.25) * mod * 0.72, -0.95, 0.95)
	_streams["engine_loop"] = _mk_wav(eng, true)

	# 2. Cargo Plane Propeller Loop
	var pln := PackedFloat32Array()
	pln.resize(MIX_RATE)
	var lp_p: float = 0.0
	for i in range(MIX_RATE):
		var t: float = float(i) / float(MIX_RATE)
		var prop: float = sin(TAU * 36.0 * t) * 0.36 + sin(TAU * 72.0 * t) * 0.22 + sin(TAU * 108.0 * t) * 0.12
		var blade_beat: float = 0.74 + 0.26 * sin(TAU * 18.0 * t)
		lp_p = lerpf(lp_p, randf_range(-1.0, 1.0), 0.16)
		pln[i] = clampf((prop * blade_beat + lp_p * 0.42) * 0.75, -0.95, 0.95)
	_streams["plane_loop"] = _mk_wav(pln, true)

	# 3. Desert & Skydive Wind Loop
	var wn: int = int(MIX_RATE * 1.5)
	var wnd := PackedFloat32Array()
	wnd.resize(wn)
	var lp1: float = 0.0
	var lp2: float = 0.0
	for i in range(wn):
		var t: float = float(i) / float(MIX_RATE)
		lp1 = lerpf(lp1, randf_range(-1.0, 1.0), 0.075)
		lp2 = lerpf(lp2, lp1, 0.12)
		var gust: float = 0.75 + 0.25 * sin(TAU * (1.0 / 1.5) * t)
		wnd[i] = clampf((lp2 * 2.1 + lp1 * 0.35) * gust * 0.68, -0.95, 0.95)
	_streams["wind_loop"] = _mk_wav(wnd, true)

	# 4-8. Weapons & Distant Shots
	_streams["gun_rifle"] = _synth_gun(0.28, 135.0, 18.0, 0.88, 1.0)
	_streams["gun_shotgun"] = _synth_gun(0.42, 78.0, 10.5, 1.0, 1.15)
	_streams["gun_sniper"] = _synth_gun(0.62, 110.0, 6.5, 0.95, 1.35)
	_streams["gun_pistol"] = _synth_gun(0.24, 195.0, 22.0, 0.78, 0.92)
	_streams["gun_distant"] = _synth_distant_gun(0.34)

	# 9. Reload Click-Clack
	var rn: int = int(MIX_RATE * 0.48)
	var rld := PackedFloat32Array()
	rld.resize(rn)
	for i in range(rn):
		var t: float = float(i) / float(MIX_RATE)
		var s: float = 0.0
		if t < 0.09:
			var e: float = exp(-t * 52.0)
			s = (randf_range(-1.0, 1.0) * 0.55 + sin(TAU * 920.0 * t) * 0.45) * e
		elif t > 0.20 and t < 0.31:
			var dt: float = t - 0.20
			var e: float = exp(-dt * 45.0)
			s = (randf_range(-1.0, 1.0) * 0.5 + sin(TAU * 1350.0 * dt) * 0.5) * e
		elif t > 0.34:
			var dt: float = t - 0.34
			var e: float = exp(-dt * 38.0)
			s = (randf_range(-1.0, 1.0) * 0.6 + sin(TAU * 680.0 * dt) * 0.4) * e
		rld[i] = clampf(s * 0.82, -0.95, 0.95)
	_streams["reload"] = _mk_wav(rld, false)

	# 10. Sand Footstep
	var fn: int = int(MIX_RATE * 0.14)
	var fst := PackedFloat32Array()
	fst.resize(fn)
	var lp_f: float = 0.0
	for i in range(fn):
		var t: float = float(i) / float(MIX_RATE)
		var env: float = sin(minf(1.0, t / 0.025) * PI * 0.5) * exp(-t * 26.0)
		lp_f = lerpf(lp_f, randf_range(-1.0, 1.0), 0.38)
		var thump: float = sin(TAU * 92.0 * t) * exp(-t * 42.0) * 0.45
		fst[i] = clampf((lp_f * 0.85 + thump) * env * 1.15, -0.95, 0.95)
	_streams["footstep"] = _mk_wav(fst, false)

	# 11. Hitmarker Tick
	var hn: int = int(MIX_RATE * 0.08)
	var hit := PackedFloat32Array()
	hit.resize(hn)
	for i in range(hn):
		var t: float = float(i) / float(MIX_RATE)
		var e: float = exp(-t * 68.0)
		hit[i] = clampf((sin(TAU * 1750.0 * t) * 0.6 + randf_range(-1.0, 1.0) * 0.4) * e * 0.8, -0.95, 0.95)
	_streams["hit"] = _mk_wav(hit, false)

	# 12. Headshot Helmet Dink
	var hsn: int = int(MIX_RATE * 0.24)
	var hs := PackedFloat32Array()
	hs.resize(hsn)
	for i in range(hsn):
		var t: float = float(i) / float(MIX_RATE)
		var e: float = exp(-t * 17.0)
		var bell: float = sin(TAU * 2180.0 * t) * 0.5 + sin(TAU * 3260.0 * t) * 0.35 + sin(TAU * 1420.0 * t) * 0.25
		var crack: float = randf_range(-1.0, 1.0) * exp(-t * 85.0) * 0.55
		hs[i] = clampf((bell * e + crack) * 0.82, -0.95, 0.95)
	_streams["headshot"] = _mk_wav(hs, false)

	# 13. Grenade Explosion
	var exn: int = int(MIX_RATE * 1.05)
	var exp_s := PackedFloat32Array()
	exp_s.resize(exn)
	var lp_ex: float = 0.0
	for i in range(exn):
		var t: float = float(i) / float(MIX_RATE)
		var sub: float = sin(TAU * lerpf(85.0, 26.0, minf(1.0, t * 2.4)) * t) * exp(-t * 3.8)
		lp_ex = lerpf(lp_ex, randf_range(-1.0, 1.0), lerpf(0.55, 0.08, minf(1.0, t * 1.4)))
		var rumble: float = lp_ex * exp(-t * 3.2) * 1.35
		exp_s[i] = clampf(tanh((sub * 0.85 + rumble) * 1.65) * 0.92, -0.95, 0.95)
	_streams["explosion"] = _mk_wav(exp_s, false)

	# 14. Parachute Canopy Whoosh-Snap
	var cn: int = int(MIX_RATE * 0.45)
	var ch := PackedFloat32Array()
	ch.resize(cn)
	var lp_c: float = 0.0
	for i in range(cn):
		var t: float = float(i) / float(MIX_RATE)
		lp_c = lerpf(lp_c, randf_range(-1.0, 1.0), 0.18)
		var whoosh: float = sin(minf(1.0, t / 0.14) * PI * 0.5) * exp(-t * 6.0)
		var snap: float = exp(-absf(t - 0.15) * 48.0) * 0.75 * sin(TAU * 130.0 * t)
		ch[i] = clampf((lp_c * whoosh * 1.4 + snap) * 0.85, -0.95, 0.95)
	_streams["chute_open"] = _mk_wav(ch, false)

	# 15. Pickup Truck Dual-Tone Horn
	var hrn_n: int = int(MIX_RATE * 0.38)
	var hrn := PackedFloat32Array()
	hrn.resize(hrn_n)
	for i in range(hrn_n):
		var t: float = float(i) / float(MIX_RATE)
		var env: float = minf(1.0, t * 35.0) * minf(1.0, (0.38 - t) * 28.0)
		var w1: float = sin(TAU * 415.0 * t) + 0.45 * sin(TAU * 830.0 * t)
		var w2: float = sin(TAU * 523.0 * t) + 0.45 * sin(TAU * 1046.0 * t)
		hrn[i] = clampf(tanh((w1 + w2) * 0.48) * env * 0.65, -0.95, 0.95)
	_streams["horn"] = _mk_wav(hrn, false)

	# 16. Tire Brake Screech
	var tn: int = int(MIX_RATE * 0.32)
	var tir := PackedFloat32Array()
	tir.resize(tn)
	for i in range(tn):
		var t: float = float(i) / float(MIX_RATE)
		var env: float = sin(minf(1.0, t / 0.04) * PI * 0.5) * exp(-t * 5.5)
		var sq: float = sin(TAU * (1280.0 + 90.0 * sin(TAU * 28.0 * t)) * t) * 0.42 + randf_range(-0.35, 0.35)
		tir[i] = clampf(sq * env * 0.55, -0.95, 0.95)
	_streams["tire_screech"] = _mk_wav(tir, false)

	# 17. Loot Pickup Chime
	var ln: int = int(MIX_RATE * 0.20)
	var loot := PackedFloat32Array()
	loot.resize(ln)
	for i in range(ln):
		var t: float = float(i) / float(MIX_RATE)
		var f: float = 880.0 if t < 0.09 else 1320.0
		var e: float = exp(-fmod(t, 0.09) * 24.0)
		loot[i] = clampf(sin(TAU * f * t) * e * 0.55, -0.95, 0.95)
	_streams["loot"] = _mk_wav(loot, false)

	# 18. Medkit Heal Pulse
	var hln: int = int(MIX_RATE * 0.45)
	var heal := PackedFloat32Array()
	heal.resize(hln)
	for i in range(hln):
		var t: float = float(i) / float(MIX_RATE)
		var f: float = lerpf(440.0, 880.0, t / 0.45)
		var e: float = sin((t / 0.45) * PI)
		heal[i] = clampf((sin(TAU * f * t) * 0.6 + sin(TAU * f * 1.5 * t) * 0.3) * e * 0.48, -0.95, 0.95)
	_streams["heal"] = _mk_wav(heal, false)

	# 19. Booyah Victory Fanfare
	var bn: int = int(MIX_RATE * 1.10)
	var boo := PackedFloat32Array()
	boo.resize(bn)
	var notes: Array[float] = [523.25, 659.25, 783.99, 1046.5]
	for i in range(bn):
		var t: float = float(i) / float(MIX_RATE)
		var idx: int = mini(3, int(t / 0.16))
		var s: float = 0.0
		for k in range(idx + 1):
			var dt: float = maxf(0.0, t - float(k) * 0.16)
			s += (sin(TAU * notes[k] * dt) * 0.5 + sin(TAU * notes[k] * 2.0 * dt) * 0.2) * exp(-dt * 2.6)
		boo[i] = clampf(s * 0.34, -0.95, 0.95)
	_streams["booyah"] = _mk_wav(boo, false)

func _synth_gun(dur: float, punch_hz: float, decay: float, noise_mix: float, drive: float) -> AudioStreamWAV:
	var n: int = int(MIX_RATE * dur)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var lp: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var env: float = exp(-t * decay)
		var crack: float = exp(-t * 72.0)
		var freq: float = lerpf(punch_hz * 1.7, punch_hz * 0.48, minf(1.0, t * 14.0))
		var thump: float = sin(TAU * freq * t) * exp(-t * (decay * 0.95))
		lp = lerpf(lp, randf_range(-1.0, 1.0), lerpf(0.88, 0.16, minf(1.0, t * 6.0)))
		var tail: float = lp * exp(-t * (decay * 0.42)) * 0.32
		var sample: float = (lp * noise_mix * env + thump * 0.72 + randf_range(-1.0, 1.0) * crack * 0.65 + tail)
		arr[i] = clampf(tanh(sample * drive) * 0.90, -0.95, 0.95)
	return _mk_wav(arr, false)

func _synth_distant_gun(dur: float) -> AudioStreamWAV:
	var n: int = int(MIX_RATE * dur)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var lp: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(MIX_RATE)
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.14)
		var e: float = exp(-t * 11.0)
		arr[i] = clampf((lp * 1.6 + sin(TAU * 115.0 * t) * 0.4) * e * 0.75, -0.95, 0.95)
	return _mk_wav(arr, false)

func _load_custom_sfx_overrides() -> void:
	var files: Array[String] = AssetScanner.find_files("res://assets_drop/sfx", ["mp3", "wav", "ogg"], [], true)
	for full in files:
		var low: String = full.get_file().to_lower()
		var res: Resource = load(full)
		if res is AudioStream:
			var st: AudioStream = res as AudioStream
			if low.contains("reload"):
				_streams["reload"] = st
			elif low.contains("shotgun"):
				_streams["gun_shotgun"] = st
			elif low.contains("sniper"):
				_streams["gun_sniper"] = st
			elif low.contains("shot") or low.contains("gun") or low.contains("ak") or low.contains("rifle") or low.contains("fire"):
				_streams["gun_rifle"] = st
			elif low.contains("foot") or low.contains("step"):
				_streams["footstep"] = st
			elif low.contains("explos") or low.contains("boom") or low.contains("grenade"):
				_streams["explosion"] = st
			elif low.contains("car") or low.contains("engine") or low.contains("motor"):
				_streams["engine_loop"] = st
			elif low.contains("plane") or low.contains("prop") or low.contains("air"):
				_streams["plane_loop"] = st

func play_flashlight_click() -> void:
	if not _streams.has("flashlight"):
		_streams["flashlight"] = _synth_click_sfx()
	_play_one_shot("flashlight", -5.0, randf_range(0.95, 1.05))

func play_paper_rustle() -> void:
	if not _streams.has("paper"):
		_streams["paper"] = _synth_paper_sfx()
	_play_one_shot("paper", -6.0, randf_range(0.92, 1.08))

func play_eerie_distant_roar() -> void:
	if not _streams.has("rift_roar"):
		_streams["rift_roar"] = _synth_distant_roar_sfx()
	_play_one_shot("rift_roar", -7.0, randf_range(0.88, 1.04))

func _synth_click_sfx() -> AudioStreamWAV:
	var sr: int = 22050
	var n: int = int(sr * 0.08)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t: float = float(i) / float(sr)
		var env: float = exp(-t * 68.0)
		buf[i] = (sin(TAU * 1950.0 * t) * 0.5 + randf_range(-0.5, 0.5) * 0.5) * env * 0.85
	return _mk_wav(buf, false)

func _synth_paper_sfx() -> AudioStreamWAV:
	var sr: int = 22050
	var n: int = int(sr * 0.28)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(sr)
		var env: float = sin(clampf(t / 0.28, 0.0, 1.0) * PI)
		var raw: float = randf_range(-1.0, 1.0)
		lp = lerpf(lp, raw, 0.35)
		buf[i] = (raw - lp * 0.65) * env * 0.42
	return _mk_wav(buf, false)

func _synth_distant_roar_sfx() -> AudioStreamWAV:
	var sr: int = 22050
	var n: int = int(sr * 2.4)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(sr)
		var env: float = sin(clampf(t / 2.4, 0.0, 1.0) * PI)
		var f0: float = lerpf(92.0, 54.0, t / 2.4)
		var growl: float = sin(TAU * f0 * t + sin(TAU * 18.0 * t) * 1.4) * 0.55
		var raw: float = randf_range(-1.0, 1.0)
		lp = lerpf(lp, raw, 0.08)
		buf[i] = clampf((growl + lp * 0.45) * env * 0.72, -0.95, 0.95)
	return _mk_wav(buf, false)

func play_wolf_growl(dist: float = 10.0) -> void:
	if not _streams.has("wolf_growl"):
		_streams["wolf_growl"] = _synth_wolf_growl()
	var atten: float = clampf(-dist * 0.45, -24.0, 0.0)
	_play_one_shot("wolf_growl", -3.0 + atten, randf_range(0.88, 1.14))

func play_wolf_bark(dist: float = 10.0) -> void:
	if not _streams.has("wolf_bark"):
		_streams["wolf_bark"] = _synth_wolf_bark()
	var atten: float = clampf(-dist * 0.42, -24.0, 0.0)
	_play_one_shot("wolf_bark", -2.0 + atten, randf_range(0.90, 1.16))

func play_stalker_click(dist: float = 12.0) -> void:
	if not _streams.has("stalker_click"):
		_streams["stalker_click"] = _synth_stalker_click()
	var atten: float = clampf(-dist * 0.38, -24.0, 0.0)
	_play_one_shot("stalker_click", -3.5 + atten, randf_range(0.86, 1.18))

func play_stalker_shriek(dist: float = 12.0) -> void:
	if not _streams.has("stalker_shriek"):
		_streams["stalker_shriek"] = _synth_stalker_shriek()
	var atten: float = clampf(-dist * 0.30, -20.0, 0.0)
	_play_one_shot("stalker_shriek", -1.0 + atten, randf_range(0.92, 1.08))

func play_player_hurt() -> void:
	if not _streams.has("player_hurt"):
		_streams["player_hurt"] = _synth_player_hurt()
	_play_one_shot("player_hurt", -2.0, randf_range(0.92, 1.06))

func play_heartbeat(intensity: float = 0.7) -> void:
	if not _streams.has("heartbeat"):
		_streams["heartbeat"] = _synth_heartbeat()
	var db: float = lerpf(-14.0, -3.5, clampf(intensity, 0.0, 1.0))
	_play_one_shot("heartbeat", db, lerpf(0.95, 1.15, clampf(intensity, 0.0, 1.0)))

func _synth_wolf_growl() -> AudioStreamWAV:
	var sr: int = 22050
	var n: int = int(sr * 0.95)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(sr)
		var env: float = sin(clampf(t / 0.95, 0.0, 1.0) * PI)
		var rasp: float = sin(TAU * 36.0 * t) * 0.5 + 0.5
		var base: float = sin(TAU * lerpf(118.0, 86.0, t) * t) * 0.55 + sin(TAU * 210.0 * t) * 0.25
		var nse: float = randf_range(-1.0, 1.0)
		lp = lerpf(lp, nse, 0.14)
		buf[i] = clampf((base * (0.65 + 0.35 * rasp) + lp * 0.40) * env * 0.78, -0.95, 0.95)
	return _mk_wav(buf, false)

func _synth_wolf_bark() -> AudioStreamWAV:
	var sr: int = 22050
	var n: int = int(sr * 0.34)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t: float = float(i) / float(sr)
		var env: float = sin(minf(1.0, t / 0.03) * PI * 0.5) * exp(-t * 9.5)
		var f: float = lerpf(320.0, 155.0, minf(1.0, t * 4.5))
		var sig: float = sin(TAU * f * t) * 0.65 + sin(TAU * f * 1.9 * t) * 0.25 + randf_range(-0.35, 0.35)
		buf[i] = clampf(tanh(sig * 1.6) * env * 0.82, -0.95, 0.95)
	return _mk_wav(buf, false)

func _synth_stalker_click() -> AudioStreamWAV:
	var sr: int = 22050
	var n: int = int(sr * 0.52)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t: float = float(i) / float(sr)
		var pulse: float = 0.0
		for ct in [0.02, 0.11, 0.19, 0.31, 0.39]:
			if t >= ct:
				var dt: float = t - ct
				pulse += sin(TAU * 1450.0 * dt) * exp(-dt * 95.0)
		var breath: float = randf_range(-0.22, 0.22) * sin(clampf(t / 0.52, 0.0, 1.0) * PI)
		buf[i] = clampf((pulse * 0.78 + breath) * 0.82, -0.95, 0.95)
	return _mk_wav(buf, false)

func _synth_stalker_shriek() -> AudioStreamWAV:
	var sr: int = 22050
	var n: int = int(sr * 1.35)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t: float = float(i) / float(sr)
		var env: float = sin(minf(1.0, t / 0.08) * PI * 0.5) * exp(-maxf(0.0, t - 0.18) * 2.3)
		var f: float = lerpf(580.0, 940.0, sin(minf(1.0, t * 1.8) * PI)) + sin(TAU * 32.0 * t) * 65.0
		var sig: float = sin(TAU * f * t) * 0.48 + sin(TAU * (f * 0.49) * t) * 0.34 + randf_range(-0.45, 0.45)
		buf[i] = clampf(tanh(sig * 1.9) * env * 0.80, -0.95, 0.95)
	return _mk_wav(buf, false)

func _synth_player_hurt() -> AudioStreamWAV:
	var sr: int = 22050
	var n: int = int(sr * 0.32)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t: float = float(i) / float(sr)
		var env: float = exp(-t * 11.0)
		var thump: float = sin(TAU * lerpf(130.0, 46.0, minf(1.0, t * 6.0)) * t) * 0.72
		var slash: float = randf_range(-0.55, 0.55) * exp(-t * 22.0)
		buf[i] = clampf((thump + slash) * env * 0.90, -0.95, 0.95)
	return _mk_wav(buf, false)

func _synth_heartbeat() -> AudioStreamWAV:
	var sr: int = 22050
	var n: int = int(sr * 0.48)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t: float = float(i) / float(sr)
		var b1: float = sin(TAU * 52.0 * t) * exp(-t * 22.0)
		var b2: float = 0.0
		if t > 0.16:
			var t2: float = t - 0.16
			b2 = sin(TAU * 46.0 * t2) * exp(-t2 * 26.0) * 0.75
		buf[i] = clampf((b1 + b2) * 0.95, -0.95, 0.95)
	return _mk_wav(buf, false)

func play_glitch_sfx(heavy: bool = false) -> void:
	var key: String = "glitch_heavy" if heavy else "glitch_light"
	if not _streams.has(key):
		_streams[key] = _synth_glitch_sfx(heavy)
	_play_one_shot(key, -2.5 if heavy else -6.5, randf_range(0.92, 1.12))

func play_simulation_hum() -> void:
	if not _streams.has("sim_hum"):
		_streams["sim_hum"] = _synth_sim_hum()
	_play_one_shot("sim_hum", -6.0, randf_range(0.96, 1.04))

func play_whisper_drone() -> void:
	if not _streams.has("whisper_drone"):
		_streams["whisper_drone"] = _synth_whisper_drone()
	_play_one_shot("whisper_drone", -5.5, randf_range(0.90, 1.08))

func play_system_beep() -> void:
	if not _streams.has("sys_beep"):
		_streams["sys_beep"] = _synth_system_beep()
	_play_one_shot("sys_beep", -4.0, 1.0)

func _synth_glitch_sfx(heavy: bool) -> AudioStreamWAV:
	var sr: int = 22050
	var dur: float = 0.85 if heavy else 0.26
	var n: int = int(sr * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var hold: float = 0.0
	var step_sz: int = 18 if heavy else 10
	for i in range(n):
		var t: float = float(i) / float(sr)
		var env: float = (1.0 - t / dur) * (0.65 + 0.35 * sin(TAU * 42.0 * t))
		if i % step_sz == 0:
			hold = randf_range(-1.0, 1.0)
		var buzz: float = sin(TAU * (180.0 + fmod(t * 1400.0, 620.0)) * t) * 0.45
		var gate: float = 1.0 if sin(TAU * (26.0 if heavy else 54.0) * t) > -0.3 else 0.15
		buf[i] = clampf((hold * 0.65 + buzz) * env * gate * 0.86, -0.95, 0.95)
	return _mk_wav(buf, false)

func _synth_sim_hum() -> AudioStreamWAV:
	var sr: int = 22050
	var dur: float = 2.0
	var n: int = int(sr * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t: float = float(i) / float(sr)
		var env: float = sin(clampf(t / dur, 0.0, 1.0) * PI)
		var h1: float = sin(TAU * 60.0 * t) * 0.52
		var h2: float = sin(TAU * 120.5 * t) * 0.28
		var h3: float = sin(TAU * 181.2 * t) * 0.14
		var pulse: float = 0.78 + 0.22 * sin(TAU * 3.5 * t)
		buf[i] = clampf((h1 + h2 + h3) * pulse * env * 0.82, -0.95, 0.95)
	return _mk_wav(buf, false)

func _synth_whisper_drone() -> AudioStreamWAV:
	var sr: int = 22050
	var dur: float = 2.6
	var n: int = int(sr * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(sr)
		var env: float = sin(clampf(t / dur, 0.0, 1.0) * PI)
		var raw: float = randf_range(-1.0, 1.0)
		lp = lerpf(lp, raw, 0.09)
		var airy: float = (raw - lp) * (0.4 + 0.6 * absf(sin(TAU * 2.1 * t)))
		var sub: float = sin(TAU * lerpf(74.0, 52.0, t / dur) * t) * 0.46
		var eerie: float = sin(TAU * 412.0 * t + sin(TAU * 5.0 * t) * 1.8) * 0.14
		buf[i] = clampf((sub + eerie + airy * 0.35) * env * 0.80, -0.95, 0.95)
	return _mk_wav(buf, false)

func _synth_system_beep() -> AudioStreamWAV:
	var sr: int = 22050
	var dur: float = 0.32
	var n: int = int(sr * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t: float = float(i) / float(sr)
		var env: float = exp(-t * 9.5)
		var f: float = 980.0 if t < 0.11 else 640.0
		buf[i] = sin(TAU * f * t) * env * 0.62
	return _mk_wav(buf, false)
