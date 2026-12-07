# levels/tile_block.gd
class_name TileBlock
extends Node2D
## Visual de chão ou plataforma feito com tiles 16x16. Fica como filho do StaticBody2D, centrado
## como o CollisionShape2D (só desenha: a colisão continua sendo a do corpo).
##   style  : TILES = tiles.png (grama + pedra), TERRA = tileset2.png (grama + terra laranja),
##            ROCHA = Floor Tiles1.png (rocha escura com borda, em "9 fatias"),
##            LAJE_VERDE / LAJE_LARANJA = a laje fina de Floor Tiles1, cortada no meio na horizontal
##            (16 px de altura): é o visual das PLATAFORMAS, para não se confundirem com o chão,
##            CHAO = terra laranja da arte de referência (ground.png), com vegetação (props) a cada
##            ~100 px na superfície; o chão desce até o limite de baixo da câmera, para nunca
##            aparecer uma cor sólida embaixo.
##   width  : largura em px;  surface_y : y local da superfície (topo da colisão);
##   depth  : quanto o visual desce a partir da superfície (px; plataforma 32, chão 48).
## TILES e TERRA repetem as colunas da folha na horizontal; a linha 0 da folha é o capim que
## sobra por cima da superfície. ROCHA usa cantos, bordas e miolo da folha.

enum Style { TILES, TERRA, ROCHA, LAJE_VERDE, LAJE_LARANJA, CHAO }

const TILE: float = 16.0
const SHEETS: Dictionary = {
	Style.TILES: "res://assets/art/tiles/tiles.png",
	Style.TERRA: "res://assets/art/tiles/tileset2.png",
	Style.ROCHA: "res://assets/art/tiles/floor_tiles1.png",
	Style.LAJE_VERDE: "res://assets/art/tiles/floor_tiles1.png",
	Style.LAJE_LARANJA: "res://assets/art/tiles/floor_tiles1.png",
	Style.CHAO: "res://assets/art/tiles/ground.png",
}
## CHAO: ground.png tem 3 trechos de 48x32 lado a lado (o topo de cada um é a superfície). Abaixo
## das 32 linhas, as 16 últimas se repetem, escurecendo.
const GROUND_SEG_W: float = 48.0
const GROUND_H: float = 32.0
const GROUND_ORDER: Array[int] = [0, 1, 2, 1, 0, 2]
const GROUND_SHADE: Color = Color(0.0, 0.0, 0.0, 0.28)
## Vegetação: de ~100 em ~100 px (com variação). As plantas ficam em cima da superfície;
## o musgo fica "colado" no corpo do chão, como na arte de referência.
const PROP_PATHS: Array[String] = [
	"res://assets/art/props/plant.png",
	"res://assets/art/props/moss-1.png",
	"res://assets/art/props/plant.png",
	"res://assets/art/props/moss-2.png",
]
const PROP_ON_TOP: Array[bool] = [true, false, true, false]
const PROP_STEP: float = 100.0
const PROP_JITTER: float = 28.0
const PROP_MARGIN: float = 26.0
## Laje fina em Floor Tiles1: 94x30 px. Origem x e y de cada tema na folha.
const SLAB_X: float = 193.0
const SLAB_W: float = 94.0
const SLAB_H: float = 30.0
const SLAB_Y: Dictionary = { Style.LAJE_VERDE: 160.0, Style.LAJE_LARANJA: 352.0 }
## Corte horizontal no meio: ficam as 10 linhas de cima (grama) e as 6 de baixo (borda de pedra).
const SLAB_TOP: float = 10.0
const SLAB_BOTTOM: float = 6.0
const SLAB_CAP: float = 8.0
## Trechos de 16 px do miolo da laje que se repetem entre as pontas.
const SLAB_MID_STARTS: Array[float] = [201.0, 217.0, 233.0, 249.0]
## Colunas (da folha) que se repetem, e linhas de "corpo" abaixo da linha de grama (linha 1).
const STRIP_COLS: Dictionary = {
	Style.TILES: [1, 2, 3, 4],
	Style.TERRA: [0, 1, 2],
}
const STRIP_BODY_ROWS: Array[int] = [2, 3]

@export var style: Style = Style.TILES
@export var width: float = 64.0
@export var surface_y: float = -4.0
@export var depth: float = 32.0

var _tex: Texture2D = null
var _props: Array[Texture2D] = []
var _draw_depth: float = 0.0


func _ready() -> void:
	var path: String = String(SHEETS[style])
	if ResourceLoader.exists(path):
		_tex = load(path) as Texture2D
	_draw_depth = depth
	if style == Style.CHAO:
		for prop_path in PROP_PATHS:
			_props.append(load(prop_path) as Texture2D if ResourceLoader.exists(prop_path) else null)
		# O limite de baixo da câmera só é definido depois que a sala fica pronta.
		_fit_to_camera.call_deferred()
	queue_redraw()


## Chão: desce até o limite de baixo da câmera (ninguém vê cor sólida embaixo).
func _fit_to_camera() -> void:
	var camera: Camera2D = get_viewport().get_camera_2d()
	if camera == null or camera.limit_bottom > 100000:
		return
	var need: float = float(camera.limit_bottom) - (global_position.y + surface_y) + 2.0
	if need > _draw_depth:
		_draw_depth = need
		queue_redraw()


func _draw() -> void:
	if _tex == null:
		# Sem a textura (arquivo faltando): um retângulo simples, para a sala continuar legível.
		draw_rect(Rect2(-width / 2.0, surface_y, width, depth), Color(0.3, 0.24, 0.17, 1.0))
		return
	if style == Style.CHAO:
		_draw_ground()
		_draw_props()
	elif style == Style.ROCHA:
		_draw_slice()
	elif style == Style.LAJE_VERDE or style == Style.LAJE_LARANJA:
		_draw_slab()
	else:
		_draw_strip()


func _draw_strip() -> void:
	var cols: Array = STRIP_COLS[style]
	var x0: float = -width / 2.0
	var count: int = ceili(width / TILE)
	var rows: int = maxi(1, ceili(depth / TILE))
	for i in count:
		var col: int = cols[i % cols.size()]
		var dx: float = x0 + i * TILE
		var w: float = minf(TILE, x0 + width - dx)
		_tile(col, 0, dx, surface_y - TILE, w)  # capim solto acima da superfície
		for r in rows:
			var src_row: int = 1 if r == 0 else STRIP_BODY_ROWS[(r - 1) % STRIP_BODY_ROWS.size()]
			_tile(col, src_row, dx, surface_y + r * TILE, w)


func _draw_slice() -> void:
	var x0: float = -width / 2.0
	var count: int = maxi(1, ceili(width / TILE))
	var rows: int = maxi(2, ceili(depth / TILE))
	for r in rows:
		var src_row: int = 0
		if r == rows - 1:
			src_row = 5
		elif r > 0:
			src_row = 1 + ((r - 1) % 4)
		for i in count:
			var dx: float = x0 + i * TILE
			var src_col: int = 1 + ((i - 1) % 4)
			if i == 0:
				src_col = 0
			elif i == count - 1:
				src_col = 5
				dx = x0 + width - TILE  # a borda direita encosta no fim, mesmo se a largura não for múltipla de 16
			_tile(src_col, src_row, dx, surface_y + r * TILE, TILE)


func _tile(col: int, row: int, dx: float, dy: float, w: float) -> void:
	draw_texture_rect_region(_tex, Rect2(dx, dy, w, TILE), Rect2(col * TILE, row * TILE, w, TILE))


## Plataforma fina: ponta esquerda, miolo repetido e ponta direita da laje, só com o topo e a borda de baixo.
func _draw_slab() -> void:
	var y0: float = SLAB_Y[style]
	var x0: float = -width / 2.0
	var cap: float = minf(SLAB_CAP, width / 2.0)
	_slab_piece(SLAB_X, x0, cap, y0)
	_slab_piece(SLAB_X + SLAB_W - cap, x0 + width - cap, cap, y0)
	var dx: float = x0 + cap
	var end: float = x0 + width - cap
	var i: int = 0
	while dx < end - 0.01:
		var w: float = minf(TILE, end - dx)
		_slab_piece(SLAB_MID_STARTS[i % SLAB_MID_STARTS.size()], dx, w, y0)
		dx += w
		i += 1


func _slab_piece(sx: float, dx: float, w: float, y0: float) -> void:
	draw_texture_rect_region(_tex, Rect2(dx, surface_y, w, SLAB_TOP), Rect2(sx, y0, w, SLAB_TOP))
	draw_texture_rect_region(_tex, Rect2(dx, surface_y + SLAB_TOP, w, SLAB_BOTTOM), Rect2(sx, y0 + SLAB_H - SLAB_BOTTOM, w, SLAB_BOTTOM))


func _draw_ground() -> void:
	var x0: float = -width / 2.0
	var count: int = ceili(width / GROUND_SEG_W)
	var bottom: float = surface_y + maxf(_draw_depth, GROUND_H)
	for i in count:
		var seg: int = GROUND_ORDER[i % GROUND_ORDER.size()]
		var dx: float = x0 + i * GROUND_SEG_W
		var w: float = minf(GROUND_SEG_W, x0 + width - dx)
		draw_texture_rect_region(_tex, Rect2(dx, surface_y, w, GROUND_H), Rect2(seg * GROUND_SEG_W, 0.0, w, GROUND_H))
		var y: float = surface_y + GROUND_H
		while y < bottom - 0.01:
			var h: float = minf(16.0, bottom - y)
			draw_texture_rect_region(_tex, Rect2(dx, y, w, h), Rect2(seg * GROUND_SEG_W, GROUND_H - 16.0, w, h))
			y += 16.0
		if bottom > surface_y + GROUND_H:
			draw_rect(Rect2(dx, surface_y + GROUND_H, w, bottom - surface_y - GROUND_H), GROUND_SHADE)


## Vegetação na superfície, de ~100 em ~100 px. A posição vem de um hash do x do bloco, então
## é sempre a mesma (não pisca nem muda a cada vez que a sala abre).
func _draw_props() -> void:
	var x: float = -width / 2.0 + PROP_MARGIN + 18.0
	var end_x: float = width / 2.0 - PROP_MARGIN
	var n: int = 0
	while x < end_x:
		var which: int = n % PROP_PATHS.size()
		var tex: Texture2D = _props[which] if which < _props.size() else null
		if tex != null:
			var h: int = absi(hash(Vector2i(int(global_position.x) + int(x), n)))
			var jitter: float = (float(h % 1000) / 1000.0 - 0.5) * 2.0 * PROP_JITTER
			var px: float = clampf(x + jitter, -width / 2.0 + PROP_MARGIN, end_x)
			var size: Vector2 = tex.get_size()
			var py: float = surface_y - size.y + 2.0 if PROP_ON_TOP[which] else surface_y + 4.0
			var flip: float = -1.0 if (h / 1000) % 2 == 0 else 1.0
			draw_texture_rect(tex, Rect2(px - size.x / 2.0 * flip, py, size.x * flip, size.y), false)
		x += PROP_STEP
		n += 1
