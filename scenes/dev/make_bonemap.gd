extends SceneTree
# Genera res://assets/animations/bonemaps/mixamo_bonemap.tres (mixamorig -> perfil humanoide) y humanoid_identity_bonemap.tres
func _init() -> void:
	var prof := SkeletonProfileHumanoid.new()
	var m := {"Hips":"Hips","Spine":"Spine","Spine1":"Chest","Spine2":"UpperChest","Neck":"Neck","Head":"Head",
		"LeftShoulder":"LeftShoulder","LeftArm":"LeftUpperArm","LeftForeArm":"LeftLowerArm","LeftHand":"LeftHand",
		"LeftUpLeg":"LeftUpperLeg","LeftLeg":"LeftLowerLeg","LeftFoot":"LeftFoot","LeftToeBase":"LeftToes"}
	var full := {}
	for k in m:
		full["mixamorig_" + k] = m[k]
		if k.begins_with("Left"):
			full["mixamorig_" + k.replace("Left", "Right")] = String(m[k]).replace("Left", "Right")
	var fingers := {"Thumb1":"ThumbMetacarpal","Thumb2":"ThumbProximal","Thumb3":"ThumbDistal","Index1":"IndexProximal","Index2":"IndexIntermediate","Index3":"IndexDistal","Middle1":"MiddleProximal","Middle2":"MiddleIntermediate","Middle3":"MiddleDistal","Ring1":"RingProximal","Ring2":"RingIntermediate","Ring3":"RingDistal","Pinky1":"LittleProximal","Pinky2":"LittleIntermediate","Pinky3":"LittleDistal"}
	for side in ["Left", "Right"]:
		for f in fingers:
			full["mixamorig_%sHand%s" % [side, f]] = side + fingers[f]
	var bm := BoneMap.new()
	bm.profile = prof
	for src in full:
		bm.set_skeleton_bone_name(full[src], src)
	ResourceSaver.save(bm, "res://assets/animations/bonemaps/mixamo_bonemap.tres")
	var id := BoneMap.new()
	id.profile = prof
	for n in ["Hips","Spine","Chest","Neck","Head","LeftShoulder","LeftUpperArm","LeftLowerArm","LeftHand","LeftUpperLeg","LeftLowerLeg","LeftFoot","LeftToes"]:
		id.set_skeleton_bone_name(n, n)
		var r: String = n.replace("Left", "Right")
		if r != n: id.set_skeleton_bone_name(r, r)
	ResourceSaver.save(id, "res://assets/animations/bonemaps/humanoid_identity_bonemap.tres")
	print("ok")
	quit()
