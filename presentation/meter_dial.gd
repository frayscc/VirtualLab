class_name MeterDial
extends RefCounted
## Shared printed face: remove only the baked unit glyph, keeping the scale intact.
const PATHS: Dictionary = {
	&"ammeter": "res://assets/textures/equipment/ammeter_dial.png",
	&"voltmeter": "res://assets/textures/equipment/voltmeter_dial.png",
	&"galvanometer": "res://assets/textures/equipment/galvanometer_dial.png"
}
const DIAL_THEME: Theme = preload("res://assets/classroom_theme.tres")
static var FONT: Font = DIAL_THEME.default_font
const CROP: Rect2 = Rect2(0, 300, 2048, 1024)
const UNIT_CENTRE: Vector2 = Vector2(1050, 1150)
static var faces: Dictionary[StringName, Texture2D] = {}

static func texture(kind: StringName) -> Texture2D:
	if not faces.has(kind):
		var original: Texture2D = load(PATHS[kind])
		var image: Image = original.get_image()
		if image.is_compressed():
			image.decompress()
		image.fill_rect(Rect2i(820, 990, 500, 280), image.get_pixel(800, 1100))
		image.generate_mipmaps()
		faces[kind] = ImageTexture.create_from_image(image)
	return faces[kind]

static func prefix(kind: StringName) -> String:
	return {&"ammeter": "A", &"voltmeter": "V", &"galvanometer": "G"}.get(kind, "")
