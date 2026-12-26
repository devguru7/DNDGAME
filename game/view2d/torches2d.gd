extends Node2D
## The lamps of the place in the flat picture: a pool of light on the floor under every lamp of view/decor.gd, in its colour and as far as its
## strength says, that comes and goes a little. It lies under every danger, so nothing that warns gets paler. Without "flashes" in the
## settings the light stays even. The numbers are in feel2d.gd.

const Feel := preload("res://view2d/feel2d.gd")
const Settings := preload("res://view/settings.gd")
const Token := preload("res://view2d/token2d.gd")
const World := preload("res://view2d/world2d.gd")

const BANDS := [[0.0, 1.0], [0.25, 0.65], [0.5, 0.35], [0.75, 0.15]] # from this part of the way on, this part of the light
const EVEN := 1.0 - Feel.FLICKER / 2.0

var pools: Array[Sprite2D] = []

var _clock := 0.0


func _init(lamps: Array[OmniLight3D]) -> void:
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var rings := {} # pixels -> its picture
	for lamp in lamps:
		var far := roundi(lamp.omni_range * Feel.LIGHT_FAR * World.METRE)
		if not rings.has(far):
			rings[far] = _ring(far)
		var pool := Sprite2D.new()
		pool.texture = rings[far]
		pool.material = add
		pool.position = World.whole(World.spot(lamp.position))
		pool.modulate = Color(lamp.light_color, 1.0)
		pool.self_modulate.a = lamp.light_energy * Feel.LIGHT
		add_child(pool)
		pools.append(pool)


## How bright the lamp of this number is at this time, 1.0 at the most. Each at its own pace.
static func flicker(clock: float, number: int) -> float:
	return 1.0 - Feel.FLICKER * (0.5 + 0.3 * sin(clock * Feel.FLICKERS[0] + number * 1.7) + 0.2 * sin(clock * Feel.FLICKERS[1] + number * 2.9))


func _process(delta: float) -> void:
	_clock += delta
	var lively: bool = Settings.read("flashes")
	for i in pools.size():
		pools[i].modulate.a = flicker(_clock, i) if lively else EVEN


static func _ring(far: int) -> GradientTexture2D:
	var fades := Gradient.new()
	fades.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	fades.offsets = PackedFloat32Array(BANDS.map(func(band: Array) -> float: return band[0]) + [1.0])
	fades.colors = PackedColorArray(BANDS.map(func(band: Array) -> Color: return Color(1, 1, 1, band[1])) + [Color(1, 1, 1, 0)])
	var out := GradientTexture2D.new()
	out.gradient = fades
	out.fill = GradientTexture2D.FILL_RADIAL
	out.fill_from = Vector2(0.5, 0.5)
	out.fill_to = Vector2(1.0, 0.5)
	out.width = far * 2
	out.height = far * 2
	return out


## The lamps themselves, drawn once.
func _draw() -> void:
	for pool in pools:
		var at := pool.position
		draw_rect(Rect2(at + Vector2(-2, -4), Vector2(5, 7)), Token.INK)
		draw_rect(Rect2(at + Vector2(-1, -3), Vector2(3, 5)), Color(pool.modulate, 1.0))
		draw_rect(Rect2(at + Vector2(0, -2), Vector2(1, 3)), Color(pool.modulate, 1.0).lightened(0.7))
