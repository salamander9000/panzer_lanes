class_name WorldLight
extends RefCounted
## Applies `data/view/world.json` `light` to a sun and an Environment (duel and boot scene share it): sun direction,
## energy, soft shadow edge, shadow splits and range; ambient light from the procedural sky; tonemapper and exposure; SSAO.
## The recipe and why: design/specs/art_style.md "In game". The sky colours stay in the .tscn.


## [param light] = `world.json` `light`.
static func apply(sun: DirectionalLight3D, env: Environment, light: Dictionary) -> void:
	sun.rotation_degrees = Vector3(float(light["sun_pitch_deg"]), float(light["sun_yaw_deg"]), 0.0)
	sun.light_energy = float(light["sun_energy"])
	sun.light_angular_distance = float(light["sun_angular_distance_deg"])
	sun.shadow_enabled = bool(light["shadows"])
	sun.shadow_blur = float(light["shadow_blur"])
	sun.directional_shadow_mode = _split_mode(int(light["shadow_splits"]))
	sun.directional_shadow_max_distance = float(light["shadow_max_distance_m"])
	sun.directional_shadow_split_1 = float(light["shadow_split_1"])
	sun.directional_shadow_split_2 = float(light["shadow_split_2"])
	sun.directional_shadow_split_3 = float(light["shadow_split_3"])
	sun.directional_shadow_blend_splits = bool(light["shadow_blend_splits"])
	sun.directional_shadow_fade_start = float(light["shadow_fade_start"])
	sun.directional_shadow_pancake_size = float(light["shadow_pancake_size_m"])
	sun.shadow_bias = float(light["shadow_bias"])
	sun.shadow_normal_bias = float(light["shadow_normal_bias"])
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY if String(light["ambient_source"]) == "sky" \
		else Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_sky_contribution = float(light["ambient_sky_contribution"])
	env.ambient_light_energy = float(light["ambient_energy"])
	env.tonemap_mode = _tonemapper(String(light["tonemap"]))
	env.tonemap_exposure = float(light["exposure"])
	var ao: Dictionary = light["ssao"]
	env.ssao_enabled = bool(ao["enabled"])
	env.ssao_radius = float(ao["radius"])
	env.ssao_intensity = float(ao["intensity"])
	env.ssao_power = float(ao["power"])
	env.ssao_detail = float(ao["detail"])
	env.ssao_horizon = float(ao["horizon"])
	env.ssao_sharpness = float(ao["sharpness"])
	env.ssao_light_affect = float(ao["light_affect"])


## Shadow range (m from the camera) for the camera as it is: the visible ground lies between about 0.85 and 1.45 camera
## distances away (55 deg pitch, 40 deg fov), so the range follows the camera distance times `shadow_range_cam_factor`
## (0 = always `shadow_max_distance_m`), never above `shadow_max_distance_m`; [param follow] false (third person) uses
## `shadow_third_person_m`. A short range keeps the shadow map's texels small on the ground the player sees.
static func shadow_range(light: Dictionary, cam_distance: float, follow: bool) -> float:
	var cap := float(light["shadow_max_distance_m"])
	if not follow:
		return minf(float(light["shadow_third_person_m"]), cap)
	var k := float(light["shadow_range_cam_factor"])
	if k <= 0.0 or cam_distance <= 0.0:
		return cap
	return minf(cam_distance * k, cap)


## `shadow_splits` 1 / 2 / 4 -> the directional shadow mode (orthogonal, 2 splits, 4 splits).
static func _split_mode(splits: int) -> DirectionalLight3D.ShadowMode:
	match splits:
		1:
			return DirectionalLight3D.SHADOW_ORTHOGONAL
		4:
			return DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	return DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS


## `tonemap` name -> mapper (`linear`, `reinhard`, `filmic`, `aces`, `agx`; unknown = AgX).
static func _tonemapper(name: String) -> Environment.ToneMapper:
	match name:
		"linear":
			return Environment.TONE_MAPPER_LINEAR
		"reinhard":
			return Environment.TONE_MAPPER_REINHARDT
		"filmic":
			return Environment.TONE_MAPPER_FILMIC
		"aces":
			return Environment.TONE_MAPPER_ACES
	return Environment.TONE_MAPPER_AGX
