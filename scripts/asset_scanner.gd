extends Node
class_name AssetScanner

# ==================== HABOB PRO — ANDROID-SAFE RESOURCE SCANNER & PBR DESERT LOADER ====================
# Fixes the classic Godot 4 Android APK export issue where DirAccess only lists ".import" / ".remap"
# files instead of raw ".fbx" / ".glb" / ".mp3" / ".png" files inside the exported .pck!
# Works identically in Windows Editor AND exported Android APKs (with optional assets_manifest.json).

static var _manifest_loaded: bool = false
static var _manifest_files: Array[String] = []

static func _ensure_manifest() -> void:
	if _manifest_loaded:
		return
	_manifest_loaded = true
	var mp: String = "res://assets_manifest.json"
	if FileAccess.file_exists(mp):
		var f := FileAccess.open(mp, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Array:
				for item in (parsed as Array):
					var s: String = str(item)
					if s != "":
						_manifest_files.append(s)

static func find_files(base_dir: String, exts: Array[String], skip_dirs: Array[String] = [], recursive: bool = true) -> Array[String]:
	_ensure_manifest()
	var norm_base: String = base_dir.trim_suffix("/")
	var prefix: String = norm_base + "/"
	var skip_low: Array[String] = []
	for sd in skip_dirs:
		skip_low.append(sd.to_lower())

	var seen: Dictionary = {}
	var out: Array[String] = []

	# 1. Manifest lookup (100% immune to any Android PCK directory quirks!)
	for p in _manifest_files:
		if not p.begins_with(prefix):
			continue
		var rel: String = p.substr(prefix.length())
		var parts: PackedStringArray = rel.split("/")
		if not recursive and parts.size() > 1:
			continue
		var skipped: bool = false
		for pi in range(parts.size() - 1):
			if skip_low.has(parts[pi].to_lower()):
				skipped = true
				break
		if skipped:
			continue
		var ext: String = p.get_extension().to_lower()
		if exts.has(ext) and ResourceLoader.exists(p):
			if not seen.has(p):
				seen[p] = true
				out.append(p)

	# 2. Live DirAccess scan (strips ".import" & ".remap" so Android APK exports find every asset!)
	_scan_dir_live(norm_base, exts, skip_low, recursive, seen, out)

	out.sort()
	return out

static func _scan_dir_live(dir_path: String, exts: Array[String], skip_low: Array[String], recursive: bool, seen: Dictionary, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var fn: String = dir.get_next()
	while fn != "":
		if not fn.begins_with("."):
			if dir.current_is_dir():
				if recursive and not skip_low.has(fn.to_lower()):
					_scan_dir_live(dir_path.path_join(fn), exts, skip_low, true, seen, out)
			else:
				var clean_fn: String = fn
				if clean_fn.ends_with(".import"):
					clean_fn = clean_fn.trim_suffix(".import")
				elif clean_fn.ends_with(".remap"):
					clean_fn = clean_fn.trim_suffix(".remap")
				var ext: String = clean_fn.get_extension().to_lower()
				if exts.has(ext):
					var full: String = dir_path.path_join(clean_fn)
					if not seen.has(full) and ResourceLoader.exists(full):
						seen[full] = true
						out.append(full)
		fn = dir.get_next()
	dir.list_dir_end()

static func apply_realistic_desert_material(mat: StandardMaterial3D, uv_scale: Vector3) -> String:
	# Searches res://assets_drop and res://textures for user's downloaded realistic PBR desert ground!
	var imgs: Array[String] = []
	imgs.append_array(find_files("res://assets_drop", ["png", "jpg", "jpeg", "webp"], ["weapons", "plane", "vehicles", "sfx", "bots", "creature npc pack", "creatures"], true))
	imgs.append_array(find_files("res://textures", ["png", "jpg", "jpeg", "webp"], [], true))

	var best_albedo: String = ""
	var best_score: int = -1

	for p in imgs:
		var low: String = p.get_file().to_lower()
		var p_low: String = p.to_lower()
		# Exclude UI images, walls, rocks, normal/roughness/displacement utility maps
		if low.contains("login") or low.contains("icon") or low.contains("logo") or low.contains("splash") or low.contains("ui") or low.contains("remy") or low.contains("alpha"):
			continue
		if low.contains("mud") or low.contains("rock") or low.contains("wall") or low.contains("bark") or low.contains("leaf"):
			continue
		if low.contains("normal") or low.contains("nor_gl") or low.contains("nor_dx") or low.contains("_nrm") or low.contains("_n."):
			continue
		if low.contains("rough") or low.contains("disp") or low.contains("height") or low.contains("_ao") or low.contains("ambient") or low.contains("bump") or low.contains("metal") or low.contains("spec"):
			continue

		var score: int = 0
		var in_drop: bool = p_low.begins_with("res://assets_drop/")
		var is_default_sand: bool = (low == "sand_red.png")
		var has_ground_kw: bool = (
			low.contains("sand") or low.contains("desert") or low.contains("ground") or
			low.contains("terrain") or low.contains("dirt") or low.contains("soil") or
			low.contains("dune") or low.contains("color") or low.contains("albedo") or
			low.contains("diff") or low.contains("basecolor")
		)

		if in_drop and has_ground_kw:
			score = 120
		elif in_drop:
			score = 80
		elif not is_default_sand and has_ground_kw:
			score = 95
		elif is_default_sand:
			score = 20

		if score > best_score:
			best_score = score
			best_albedo = p

	if best_albedo == "" and ResourceLoader.exists("res://textures/sand_red.png"):
		best_albedo = "res://textures/sand_red.png"

	var applied_name: String = "لون رملي افتراضي"
	if best_albedo != "":
		var tex: Resource = load(best_albedo)
		if tex is Texture2D:
			mat.albedo_texture = tex as Texture2D
			mat.uv1_scale = uv_scale
			# Use crisp white tint for user's realistic photo texture so its natural colors shine!
			var is_custom_photo: bool = (best_albedo.get_file().to_lower() != "sand_red.png")
			mat.albedo_color = Color(1.0, 1.0, 1.0) if is_custom_photo else Color(0.92, 0.78, 0.62)
			applied_name = best_albedo.get_file()

			# Auto-pair matching Normal & Roughness maps from the same directory (or fallback sand_red_n.png)
			var base_folder: String = best_albedo.get_base_dir()
			var best_normal: String = ""
			var best_rough: String = ""
			for p2 in imgs:
				if p2.get_base_dir() != base_folder:
					continue
				var low2: String = p2.get_file().to_lower()
				if best_normal == "" and (low2.contains("normal") or low2.contains("nor_gl") or low2.contains("_nrm") or low2.contains("_n.")):
					if not low2.contains("nor_dx"):
						best_normal = p2
				elif best_rough == "" and low2.contains("rough"):
					best_rough = p2

			if best_normal == "" and not is_custom_photo and ResourceLoader.exists("res://textures/sand_red_n.png"):
				best_normal = "res://textures/sand_red_n.png"

			if best_normal != "":
				var ntex: Resource = load(best_normal)
				if ntex is Texture2D:
					mat.normal_enabled = true
					mat.normal_texture = ntex as Texture2D
					mat.normal_scale = 0.85

			if best_rough != "":
				var rtex: Resource = load(best_rough)
				if rtex is Texture2D:
					mat.roughness_texture = rtex as Texture2D
					mat.roughness = 1.0

	return applied_name

static func find_desert_textures() -> Dictionary:
	# Returns {"albedo": Texture2D|null, "normal": Texture2D|null, "rock": Texture2D|null, "albedo_name": String}
	var res: Dictionary = {"albedo": null, "normal": null, "rock": null, "albedo_name": ""}
	var mat := StandardMaterial3D.new()
	var aname: String = apply_realistic_desert_material(mat, Vector3.ONE)
	res["albedo"] = mat.albedo_texture
	res["normal"] = mat.normal_texture
	res["albedo_name"] = aname
	if ResourceLoader.exists("res://textures/rock_desert.png"):
		res["rock"] = load("res://textures/rock_desert.png") as Texture2D
	return res
