extends RefCounted
## Значки меток компаса. Векторы лежат здесь же: белая заливка (красится цветом метки) с тёмной обводкой.

const PX := 72
const SHAPES := {
	"enemy": [
		"M32 5C17 5 8 15 8 28c0 8 4 13 10 16v12h8v-6h3v6h6v-6h3v6h8V44c6-3 10-8 10-16C56 15 47 5 32 5z",
		'<circle cx="22" cy="30" r="7" fill="#151310"/><circle cx="42" cy="30" r="7" fill="#151310"/><path d="M32 36l-5 8h10z" fill="#151310"/>',
	],
	"goal": [
		"M11 5h8v54h-8z M19 8l39 6-12 11 12 13-39-4z",
		'',
	],
	"note": [
		"M12 5h29l13 13v41H12z",
		'<path d="M20 26h24M20 36h24M20 46h16" stroke="#151310" stroke-width="5"/><path d="M40 6v13h13" fill="none" stroke="#151310" stroke-width="4"/>',
	],
	"stash": [
		"M24 6h16a5 5 0 0 1 5 5v5c5 2 8 6 8 13l2 24c0 4-3 6-7 6H16c-4 0-7-2-7-6l2-24c0-7 3-11 8-13v-5a5 5 0 0 1 5-5z M26 12v3h12v-3z",
		'<path d="M13 31h38M20 58V42h24v16M29 31v7h6v-7" fill="none" stroke="#151310" stroke-width="4.5"/>',
	],
	"danger": [
		"M32 4L61 57H3z",
		'<path d="M28 21h8l-1.5 20h-5z" fill="#151310"/><circle cx="32" cy="49" r="4.5" fill="#151310"/>',
	],
	"rad": [
		"M18.0 7.8 A28 28 0 0 1 46.0 7.8 L36.5 24.2 A9 9 0 0 0 27.5 24.2 Z M60.0 32.0 A28 28 0 0 1 46.0 56.2 L36.5 39.8 A9 9 0 0 0 41.0 32.0 Z M18.0 56.2 A28 28 0 0 1 4.0 32.0 L23.0 32.0 A9 9 0 0 0 27.5 39.8 Z M26 32 a6 6 0 1 0 12 0 a6 6 0 1 0 -12 0 Z",
		'',
	],
	"target": [
		"M32 3h0 M29 3h6v10.5a19 19 0 0 1 15.5 15.5H61v6H50.500A19 19 0 0 1 35 50.500V61h-6V50.500A19 19 0 0 1 13.500 35H3v-6h10.500A19 19 0 0 1 29 13.500z M32 20a12 12 0 1 0 .1 0z M32 27a5 5 0 1 1-.1 0z",
		'',
	],
}

static var _cache := {}


static func texture(id: String) -> Texture2D:
	if not _cache.has(id):
		var shape: Array = SHAPES[id]
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="-6 -6 76 76">' % [PX, PX]
		svg += '<path d="%s" fill="none" stroke="#151310" stroke-width="9" stroke-linejoin="round"/>' % shape[0]
		svg += '<path d="%s" fill="#ffffff" fill-rule="evenodd"/>' % shape[0]
		svg += String(shape[1]) + "</svg>"
		var img := Image.new()
		img.load_svg_from_string(svg)
		img.generate_mipmaps()
		_cache[id] = ImageTexture.create_from_image(img)
	return _cache[id]
