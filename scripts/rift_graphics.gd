extends Node3D
class_name RiftGraphics

# ==================== THE RIFT (الهُوّة) — CINEMATIC MOBILE GRAPHICS ENGINE ====================
# - Smooth real-time Day / Sunset / Moonlit Night cycle with Poly Haven HDRI blending
# - Multi-layer Desert & Stratified Canyon Cliff Shader (breaks tiling + crisp vertical cliffs)
# - GPU Wind Dust Particles + Quality Presets (Low / Medium / Ultra) for smooth 60 FPS on Android

var sun_light: DirectionalLight3D
var moon_light: DirectionalLight3D
var world_env: WorldEnvironment
var env: Environment
var _sky_mat_hdr: PanoramaSkyMaterial = null
var _sky_mat_proc: ProceduralSkyMaterial = null
var _dust_particles: GPUParticles3D

# 0.0 .. 24.0 hours (starts at Golden Dawn 6.8h right after the crash!)
var time_of_day: float = 6.8
var day_count: int = 1
var time_speed_hours_per_sec: float = 0.018 # ~13 minutes per full 24h cycle (relaxed immersive pace)
var quality_level: int = 1 # 0 = خفيف (60 FPS), 1 = متوسط, 2 = سينمائي (Ultra)
var horror_fog_boost: float = 0.0
var loaded_sky_label: String = "سماء الوادي الإجرائية"

func _ready() -> void:
	if OS.has_feature("android") or OS.has_feature("ios"):
		quality_level = 0
	_setup_lights_and_sky()
	_setup_wind_dust_particles()
	apply_quality_preset(quality_level)
	_apply_time_lighting()

func _setup_lights_and_sky() -> void:
	sun_light = DirectionalLight3D.new()
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun_light.directional_shadow_max_distance = 85.0
	sun_light.shadow_bias = 0.04
	sun_light.shadow_blur = 1.6
	add_child(sun_light)

	moon_light = DirectionalLight3D.new()
	moon_light.shadow_enabled = false
	moon_light.light_color = Color(0.55, 0.70, 0.96)
	moon_light.light_energy = 0.0
	moon_light.rotation_degrees = Vector3(-42.0, 140.0, 0.0)
	add_child(moon_light)

	var sky := Sky.new()
	var hdr_files: Array[String] = AssetScanner.find_files("res://assets_drop", ["hdr", "exr"], ["weapons", "plane", "vehicles", "sfx"], true)
	if not hdr_files.is_empty():
		var htex: Resource = load(hdr_files[0])
		if htex is Texture2D:
			_sky_mat_hdr = PanoramaSkyMaterial.new()
			_sky_mat_hdr.panorama = htex as Texture2D
			_sky_mat_hdr.energy_multiplier = 0.85
			sky.sky_material = _sky_mat_hdr
			loaded_sky_label = hdr_files[0].get_file()

	if _sky_mat_hdr == null:
		_sky_mat_proc = ProceduralSkyMaterial.new()
		_sky_mat_proc.sky_top_color = Color(0.16, 0.38, 0.68)
		_sky_mat_proc.sky_horizon_color = Color(0.94, 0.68, 0.44)
		_sky_mat_proc.sky_curve = 0.18
		_sky_mat_proc.ground_horizon_color = Color(0.76, 0.56, 0.38)
		_sky_mat_proc.ground_bottom_color = Color(0.38, 0.25, 0.16)
		sky.sky_material = _sky_mat_proc

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.98
	env.glow_enabled = true
	env.glow_intensity = 0.32
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.15
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.0042
	env.fog_light_color = Color(0.92, 0.72, 0.52)

	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

func _setup_wind_dust_particles() -> void:
	_dust_particles = GPUParticles3D.new()
	_dust_particles.amount = 70
	_dust_particles.lifetime = 4.5
	_dust_particles.visibility_aabb = AABB(Vector3(-35, -10, -35), Vector3(70, 24, 70))

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(22.0, 5.5, 22.0)
	pm.direction = Vector3(1.0, 0.06, 0.35)
	pm.spread = 18.0
	pm.initial_velocity_min = 2.2
	pm.initial_velocity_max = 4.8
	pm.gravity = Vector3(0.0, -0.08, 0.0)
	pm.scale_min = 0.04
	pm.scale_max = 0.11
	pm.color = Color(0.92, 0.78, 0.58, 0.36)
	_dust_particles.process_material = pm

	var qm := QuadMesh.new()
	qm.size = Vector2(0.18, 0.18)
	var dmat := StandardMaterial3D.new()
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dmat.albedo_color = Color(0.94, 0.80, 0.62, 0.38)
	qm.material = dmat
	_dust_particles.draw_pass_1 = qm
	add_child(_dust_particles)

func follow_player_particles(player_pos: Vector3) -> void:
	if _dust_particles != null:
		_dust_particles.global_position = player_pos + Vector3(0.0, 3.2, 0.0)

func _process(delta: float) -> void:
	time_of_day += delta * time_speed_hours_per_sec
	if time_of_day >= 24.0:
		time_of_day -= 24.0
		day_count += 1
	_apply_time_lighting()

func set_time_of_day(hour: float, advance_day: bool = false) -> void:
	if advance_day:
		day_count += 1
	time_of_day = fposmod(hour, 24.0)
	_apply_time_lighting()

func fast_forward_hours(hours: float) -> void:
	time_of_day += hours
	while time_of_day >= 24.0:
		time_of_day -= 24.0
		day_count += 1
	_apply_time_lighting()

func is_night() -> bool:
	return time_of_day < 5.8 or time_of_day >= 19.2

func get_time_period_arabic() -> String:
	if time_of_day >= 5.5 and time_of_day < 8.5:
		return "الفجر"
	elif time_of_day >= 8.5 and time_of_day < 15.8:
		return "النهار"
	elif time_of_day >= 15.8 and time_of_day < 19.2:
		return "الغروب"
	return "الليل"

func get_clock_string() -> String:
	var hh: int = int(floor(time_of_day)) % 24
	var mm: int = int(floor((time_of_day - floor(time_of_day)) * 60.0)) % 60
	return "%02d:%02d" % [hh, mm]

func _apply_time_lighting() -> void:
	if sun_light == null or env == null:
		return

	# Sun arc: rises at 6:00, peaks at 12:30, sets at 19:00
	var sun_phase: float = (time_of_day - 6.0) / 13.0 # 0 at sunrise, 0.5 noon, 1.0 sunset
	var daylight: float = clampf(sin(clampf(sun_phase, 0.0, 1.0) * PI), 0.0, 1.0)
	if time_of_day < 5.3 or time_of_day > 19.7:
		daylight = 0.0

	var sun_pitch: float = lerpf(-8.0, -64.0, daylight)
	var sun_yaw: float = lerpf(-78.0, 78.0, clampf(sun_phase, 0.0, 1.0))
	sun_light.rotation_degrees = Vector3(sun_pitch, sun_yaw, 0.0)

	# Color transition: warm golden dawn/sunset -> crisp desert midday -> cool moonlit night
	var golden_factor: float = clampf(1.0 - absf(daylight - 0.35) * 2.4, 0.0, 1.0) * (1.0 if daylight > 0.02 else 0.0)
	var noon_col := Color(1.0, 0.95, 0.86)
	var golden_col := Color(1.0, 0.62, 0.32)
	sun_light.light_color = noon_col.lerp(golden_col, golden_factor)
	sun_light.light_energy = lerpf(0.0, 1.28, pow(daylight, 0.72))

	# Moon kicks in smoothly at night so player still sees silhouette of cliffs & terrain
	var night_factor: float = clampf(1.0 - daylight * 2.5, 0.0, 1.0)
	moon_light.light_energy = lerpf(0.0, 0.24, night_factor)

	# Sky & Ambient balance
	if _sky_mat_hdr != null:
		_sky_mat_hdr.energy_multiplier = lerpf(0.06, 0.88, pow(daylight, 0.65))
	elif _sky_mat_proc != null:
		var top_day := Color(0.16, 0.40, 0.72)
		var top_gold := Color(0.24, 0.22, 0.42)
		var top_night := Color(0.02, 0.04, 0.09)
		var hor_day := Color(0.92, 0.74, 0.54)
		var hor_gold := Color(0.96, 0.44, 0.22)
		var hor_night := Color(0.05, 0.08, 0.14)
		_sky_mat_proc.sky_top_color = top_night.lerp(top_day.lerp(top_gold, golden_factor), daylight)
		_sky_mat_proc.sky_horizon_color = hor_night.lerp(hor_day.lerp(hor_gold, golden_factor), daylight)
		_sky_mat_proc.ground_horizon_color = Color(0.04, 0.05, 0.08).lerp(Color(0.78, 0.58, 0.40), daylight)

	env.ambient_light_energy = lerpf(0.14, 0.62, daylight)
	env.tonemap_exposure = lerpf(0.84, 0.98, daylight)

	# Atmospheric depth fog (thicker eerie blue-gray mist at night, warm dusty gold at sunset)
	var fog_day := Color(0.90, 0.74, 0.56)
	var fog_gold := Color(0.86, 0.46, 0.26)
	var fog_night := Color(0.04, 0.06, 0.11)
	env.fog_light_color = fog_night.lerp(fog_day.lerp(fog_gold, golden_factor), daylight)
	env.fog_density = lerpf(0.0155, 0.0040, daylight) + horror_fog_boost * 0.012

func apply_quality_preset(level: int) -> void:
	quality_level = clampi(level, 0, 2)
	var vp: Viewport = get_viewport()
	if quality_level == 0:
		# خفيف (سلاسة 60 FPS حتى على الهواتف الضعيفة والمتوسطة)
		sun_light.shadow_enabled = false
		env.glow_enabled = false
		if _dust_particles != null: _dust_particles.amount = 18
		if vp != null: vp.scaling_3d_scale = 0.72
	elif quality_level == 1:
		# متوسط (توازن مثالي للأندرويد القوي واللابتوب)
		sun_light.shadow_enabled = true
		sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun_light.directional_shadow_max_distance = 56.0
		env.glow_enabled = true
		env.glow_intensity = 0.30
		if _dust_particles != null: _dust_particles.amount = 48
		if vp != null: vp.scaling_3d_scale = 0.86
	else:
		# سينمائي Ultra (إضاءة وتوهج سينمائي للسوشال ميديا)
		sun_light.shadow_enabled = true
		sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun_light.directional_shadow_max_distance = 95.0
		env.glow_enabled = true
		env.glow_intensity = 0.44
		env.glow_bloom = 0.14
		if _dust_particles != null: _dust_particles.amount = 96
		if vp != null: vp.scaling_3d_scale = 1.0

func get_quality_label() -> String:
	match quality_level:
		0: return "خفيف (60 FPS)"
		1: return "متوسط (متوازن)"
		_: return "سينمائي (Ultra)"

static func create_canyon_terrain_shader_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D sand_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;

uniform vec4 sand_tint : source_color = vec4(0.95, 0.80, 0.62, 1.0);
uniform vec4 trail_tint : source_color = vec4(0.58, 0.44, 0.32, 1.0);
uniform vec4 rock_tint : source_color = vec4(0.62, 0.40, 0.28, 1.0);
uniform vec4 scorch_tint : source_color = vec4(0.11, 0.09, 0.08, 1.0);
uniform float has_sand_tex = 0.0;
uniform float has_rock_tex = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_nrm;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Dual-scale sand sampling breaks visible tiling completely
	vec2 uv_near = v_world_pos.xz * 0.13;
	vec2 uv_far = v_world_pos.xz * 0.028;
	vec3 s_near = mix(vec3(1.0), texture(sand_albedo, uv_near).rgb, has_sand_tex);
	vec3 s_far = mix(vec3(1.0), texture(sand_albedo, uv_far).rgb, has_sand_tex);
	vec3 sand_col = mix(s_near, s_far, 0.44) * sand_tint.rgb;

	// Subtle procedural desert wind ripples
	float ripple = sin(v_world_pos.x * 1.45 + sin(v_world_pos.z * 0.35) * 2.4) * 0.045;
	float macro_var = sin(v_world_pos.x * 0.045) * cos(v_world_pos.z * 0.045) * 0.07;
	sand_col *= (1.0 + ripple + macro_var);

	// Triplanar canyon rock projection (crisp cliffs, zero stretching!)
	vec3 w_abs = abs(v_world_nrm);
	vec3 bw = pow(w_abs, vec3(4.0));
	bw /= max(bw.x + bw.y + bw.z, 0.001);
	vec3 rx = texture(rock_albedo, v_world_pos.zy * 0.085).rgb;
	vec3 ry = texture(rock_albedo, v_world_pos.xz * 0.085).rgb;
	vec3 rz = texture(rock_albedo, v_world_pos.xy * 0.085).rgb;
	vec3 rock_sample = mix(vec3(0.85), rx * bw.x + ry * bw.y + rz * bw.z, has_rock_tex);
	float strata = 0.84 + 0.16 * sin(v_world_pos.y * 1.35 + sin(v_world_pos.x * 0.07 + v_world_pos.z * 0.05) * 2.0);
	vec3 rock_col = rock_sample * rock_tint.rgb * strata;

	// Slope-based blend: flat = desert sand, steep canyon walls = stratified red rock
	float rock_mask = 1.0 - smoothstep(0.62, 0.88, v_world_nrm.y);
	rock_mask = clamp(rock_mask + smoothstep(7.5, 16.0, v_world_pos.y) * 0.45, 0.0, 1.0);

	// Vertex color channels: R = packed dirt trail, G = crash scorch mark
	float trail_w = COLOR.r * (1.0 - rock_mask);
	float scorch_w = COLOR.g;

	vec3 col = mix(sand_col, trail_tint.rgb * (0.92 + ripple), trail_w * 0.72);
	col = mix(col, rock_col, rock_mask);
	col = mix(col, scorch_tint.rgb, scorch_w * 0.85);

	ALBEDO = col;
	ROUGHNESS = mix(0.93, 0.84, rock_mask);
	METALLIC = 0.0;
	NORMAL_MAP = texture(sand_normal, uv_near).rgb;
	NORMAL_MAP_DEPTH = 0.65 * (1.0 - rock_mask * 0.5);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var dtex: Dictionary = AssetScanner.find_desert_textures()
	if dtex.get("albedo") is Texture2D:
		mat.set_shader_parameter("sand_albedo", dtex["albedo"])
		mat.set_shader_parameter("has_sand_tex", 1.0)
		if str(dtex.get("albedo_name", "")).to_lower() != "sand_red.png":
			mat.set_shader_parameter("sand_tint", Color(1.0, 1.0, 1.0))
	if dtex.get("normal") is Texture2D:
		mat.set_shader_parameter("sand_normal", dtex["normal"])
	if dtex.get("rock") is Texture2D:
		mat.set_shader_parameter("rock_albedo", dtex["rock"])
		mat.set_shader_parameter("has_rock_tex", 1.0)
	return mat
