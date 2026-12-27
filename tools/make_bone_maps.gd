extends SceneTree
## Writes the two BoneMap resources that let Godot retarget the CC0 animation
## library (Quaternius, Rigify bone names) onto the MPFB character
## ("game_engine" rig) through the humanoid profile. Run once:
##   godot --headless --path . -s tools/make_bone_maps.gd

const FINGERS := {"Thumb": ["Metacarpal", "Proximal", "Distal"], "Index": ["Proximal", "Intermediate", "Distal"],
		"Middle": ["Proximal", "Intermediate", "Distal"], "Ring": ["Proximal", "Intermediate", "Distal"],
		"Little": ["Proximal", "Intermediate", "Distal"]}


func _init() -> void:
	var mpfb := {"Root": "Root", "Hips": "pelvis", "Spine": "spine_01", "Chest": "spine_02", "UpperChest": "spine_03",
			"Neck": "neck_01", "Head": "head"}
	var ual := {"Root": "root", "Hips": "DEF-hips", "Spine": "DEF-spine.001", "Chest": "DEF-spine.002",
			"UpperChest": "DEF-spine.003", "Neck": "DEF-neck", "Head": "DEF-head"}
	for side in [["Left", "l", "L"], ["Right", "r", "R"]]:
		var s: String = side[0]
		for pair in [["Shoulder", "clavicle", "shoulder"], ["UpperArm", "upperarm", "upper_arm"],
				["LowerArm", "lowerarm", "forearm"], ["Hand", "hand", "hand"], ["UpperLeg", "thigh", "thigh"],
				["LowerLeg", "calf", "shin"], ["Foot", "foot", "foot"], ["Toes", "ball", "toe"]]:
			mpfb[s + pair[0]] = "%s_%s" % [pair[1], side[1]]
			ual[s + pair[0]] = "DEF-%s.%s" % [pair[2], side[2]]
		for f in FINGERS:
			var mp: String = "pinky" if f == "Little" else (f as String).to_lower()
			var ua: String = "thumb" if f == "Thumb" else "f_" + mp
			for i in 3:
				mpfb[s + f + FINGERS[f][i]] = "%s_0%d_%s" % [mp, i + 1, side[1]]
				ual[s + f + FINGERS[f][i]] = "DEF-%s.0%d.%s" % [ua, i + 1, side[2]]
	_save(mpfb, "res://assets/characters/bonemap_mpfb.tres", "res://assets/characters/adult_m01.glb")
	_save(ual, "res://assets/characters/bonemap_ual.tres", "res://assets/characters/anim_ual_standard.glb")
	quit()


func _save(names: Dictionary, path: String, check_scene: String) -> void:
	var have := {}
	if ResourceLoader.exists(check_scene):
		var sc: Node = load(check_scene).instantiate()
		var sk: Skeleton3D = sc.find_children("*", "Skeleton3D", true, false)[0]
		for i in sk.get_bone_count():
			have[sk.get_bone_name(i)] = true
		sc.free()
	var bm := BoneMap.new()
	bm.profile = SkeletonProfileHumanoid.new()
	var missing := []
	for k in names:
		var n: String = names[k]
		if not have.is_empty() and not have.has(n):
			# Godot may have replaced characters in the bone name on import
			var alt := n.replace(".", "_")
			if have.has(alt):
				n = alt
			else:
				missing.push_back(n)
				continue
		bm.set_skeleton_bone_name(k, n)
	ResourceSaver.save(bm, path)
	print(path, " mapped ", names.size() - missing.size(), " missing ", missing)
