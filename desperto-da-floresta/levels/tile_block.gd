# levels/tile_block.gd
class_name TileBlock
extends Node2D
## Visual de chão ou plataforma feito com tiles 16x16. Fica como filho do StaticBody2D, centrado
## como o CollisionShape2D (só desenha: a colisão continua sendo a do corpo).
##   style  : TILES = tiles.png (grama + pedra), TERRA = tileset2.png (grama + terra laranja),
##            ROCHA = Floor Tiles1.png (rocha escura com borda, em "9 fatias").
##   width  : largura em px;  surface_y : y local da superfície (topo da colisão);
##   depth  : quanto o visual desce a partir da superfície (px; plataforma 32, chão 48).
## TILES e TERRA repetem as colunas da folha na horizontal; a linha 0 da folha é o capim que
## sobra por cima da superfície. ROCHA usa cantos, bordas e miolo da folha.

enum Style { TILES, TERRA, ROCHA }

const TILE: float = 16.0
const SHEETS: Dictionary = {
	Style.TILES: "res://assets/art/tiles/tiles.png",
	Style.TERRA: "res://assets/art/tiles/tileset2.png",
	Style.ROCHA: "res://assets/art/tiles/floor_tiles1.png",
}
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


func _ready() -> void:
	var path: String = String(SHEETS[style])
	if ResourceLoader.exists(path):
		_tex = load(path) as Texture2D
	queue_redraw()


func _draw() -> void:
	if _tex == null:
		# Sem a textura (arquivo faltando): um retângulo simples, para a sala continuar legível.
		draw_rect(Rect2(-width / 2.0, surface_y, width, depth), Color(0.3, 0.24, 0.17, 1.0))
		return
	if style == Style.ROCHA:
		_draw_slice()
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
