extends RefCounted
## Общий стиль интерфейса (всё, кроме КПК): палитра, шрифты, текстуры.

const BONE := Color(0.83, 0.80, 0.67)
const MUTED := Color(0.56, 0.54, 0.43)
const AMBER := Color(0.88, 0.69, 0.28)
const BLOOD := Color(0.66, 0.18, 0.12)
const BAD := Color(0.88, 0.34, 0.24)
const OCHRE := Color(0.72, 0.61, 0.27)
const TOXIC := Color(0.62, 0.75, 0.25)
const GOOD := Color(0.58, 0.69, 0.36)
const LINE := Color(0.42, 0.39, 0.26)
const DARK := Color(0.045, 0.047, 0.036)

const TEX := "res://assets/ui/tex/%s.png"
const FONTS := "res://assets/ui/fonts/%s.ttf"

static var _cache: Dictionary = {}


static func tex(name: String) -> Texture2D:
	if not _cache.has(name):
		_cache[name] = load(TEX % name)
	return _cache[name]


## Заголовки и цифры (Oswald)
static func head(weight: int = 500, spacing: int = 1) -> Font:
	var key := "head%d_%d" % [weight, spacing]
	if not _cache.has(key):
		var f := FontVariation.new()
		f.base_font = load(FONTS % "Oswald")
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		f.spacing_glyph = spacing
		_cache[key] = f
	return _cache[key]


## Основной текст (PT Sans Narrow)
static func body() -> Font:
	if not _cache.has("body"):
		_cache["body"] = load(FONTS % "PTSansNarrow-Regular")
	return _cache["body"]


static func bold() -> Font:
	if not _cache.has("bold"):
		_cache["bold"] = load(FONTS % "PTSansNarrow-Bold")
	return _cache["bold"]


## Рамка из текстуры (nine-patch). tile: середину не растягивать, а повторять.
static func box(name: String, margin: int, pad_x: float, pad_y: float, tile: bool = false) -> StyleBoxTexture:
	var b := StyleBoxTexture.new()
	b.texture = tex(name)
	b.set_texture_margin_all(margin)
	b.content_margin_left = pad_x
	b.content_margin_right = pad_x
	b.content_margin_top = pad_y
	b.content_margin_bottom = pad_y
	if tile:
		b.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
		b.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	return b


static func flat(bg: Color, border: Color = Color(0, 0, 0, 0), width: int = 0, pad: float = 0.0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = border
	b.set_border_width_all(width)
	b.set_content_margin_all(pad)
	return b


static func font_to(c: Control, font: Font, size: int, color: Color) -> void:
	c.add_theme_font_override("font", font)
	c.add_theme_font_size_override("font_size", size)
	c.add_theme_color_override("font_color", color)


## Текст с тенью для рисования в _draw(). align: 0 слева, 1 по центру, 2 справа (pos.x = точка привязки)
static func text(ci: CanvasItem, font: Font, pos: Vector2, s: String, size: int, color: Color, align: int = 0) -> void:
	var x := pos.x
	if align != 0:
		var wdt := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x
		x -= wdt * (0.5 if align == 1 else 1.0)
	var p := Vector2(x, pos.y)
	ci.draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, 4, Color(0, 0, 0, 0.55 * color.a))
	ci.draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)


## Надпись над объектом в мире
static func style_label3d(l: Label3D, size: int, color: Color) -> void:
	l.font = head(500, 1)
	l.font_size = size
	l.modulate = color
	l.outline_modulate = Color(0.02, 0.02, 0.01, 0.95)
	l.outline_size = 12
