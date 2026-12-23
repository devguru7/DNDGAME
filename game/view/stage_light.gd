extends RefCounted
## One light for the game, the wardrobe and the pictures, so an outfit looks the same.

const Settings := preload("res://view/settings.gd")


## The day grows colder from the pier to the gallery: [sun, its power, ambient, horizon, zenith].
const PLACES := {
	"pier": [Color(1.0, 0.84, 0.62), 1.3, Color(0.66, 0.62, 0.62), Color(0.88, 0.72, 0.56), Color(0.34, 0.45, 0.60)],
	"yard": [Color(1.0, 0.93, 0.82), 1.25, Color(0.58, 0.66, 0.75), Color(0.70, 0.74, 0.76), Color(0.27, 0.42, 0.60)],
	"gallery": [Color(0.80, 0.88, 1.0), 0.95, Color(0.46, 0.58, 0.74), Color(0.42, 0.54, 0.66), Color(0.12, 0.22, 0.38)],
}


## Sky and haze for the real place; the wardrobe keeps its plain backdrop.
static func open_sky(stage: Dictionary) -> void:
	var settings: Environment = stage["environment"]
	var sky := Sky.new()
	var look := ProceduralSkyMaterial.new()
	look.sun_angle_max = 12.0
	look.sun_curve = 0.1
	look.sky_curve = 0.12
	sky.sky_material = look
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	settings.sky = sky
	settings.background_mode = Environment.BG_SKY
	settings.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	settings.fog_enabled = true
	settings.fog_density = 0.006
	settings.fog_sky_affect = 0.0
	stage["sky"] = look
	stage["at"] = -1.0


## x: how far along the way from the pier the camera is.
static func follow(stage: Dictionary, x: float) -> void:
	var at := clampf((x + 16.0) / 8.0, 0.0, 1.0) + clampf((x - 12.0) / 8.0, 0.0, 1.0)
	if absf(at - float(stage["at"])) < 0.01:
		return # a new sky is not free: only when the place really changes
	stage["at"] = at
	var from: Array = PLACES["pier"] if at < 1.0 else PLACES["yard"]
	var to: Array = PLACES["yard"] if at < 1.0 else PLACES["gallery"]
	var mix := []
	for i in 5:
		mix.append(lerp(from[i], to[i], at if at < 1.0 else at - 1.0))
	var sun: DirectionalLight3D = stage["sun"]
	sun.light_color = mix[0]
	sun.light_energy = mix[1]
	var settings: Environment = stage["environment"]
	settings.ambient_light_color = mix[2]
	settings.fog_light_color = mix[3]
	var sky: ProceduralSkyMaterial = stage["sky"]
	sky.sky_horizon_color = mix[3]
	sky.ground_horizon_color = mix[3]
	sky.ground_bottom_color = (mix[3] as Color).darkened(0.3)
	sky.sky_top_color = mix[4]


static func light(parent: Node, dark := false) -> Dictionary:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.95, 0.55, 0)
	sun.light_energy = 0.55 if dark else 1.25
	sun.light_color = Color(0.70, 0.80, 1.0) if dark else Color(1.0, 0.93, 0.82)
	sun.shadow_enabled = Settings.read("shadows")
	sun.add_to_group("sun")
	sun.directional_shadow_max_distance = 60.0
	parent.add_child(sun)
	var fill := DirectionalLight3D.new() # a cool edge from behind tells figures from walls
	fill.rotation = Vector3(-0.35, 0.55 + PI * 0.85, 0)
	fill.light_energy = 0.35
	fill.light_color = Color(0.62, 0.78, 1.0)
	fill.shadow_enabled = false
	fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY # or it hangs in the sky as a black sun
	parent.add_child(fill)
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color(0.10, 0.17, 0.23)
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color(0.55, 0.65, 0.75)
	settings.ambient_light_energy = 0.42 if dark else 0.6
	settings.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.environment = settings
	parent.add_child(environment)
	return {"sun": sun, "fill": fill, "environment": settings}
