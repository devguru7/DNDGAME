extends RefCounted
## One light for the game, the wardrobe and the pictures, so an outfit looks the same.

const Settings := preload("res://view/settings.gd")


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
