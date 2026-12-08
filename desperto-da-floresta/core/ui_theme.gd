# core/ui_theme.gd
class_name UiTheme
extends Node
## Fonte de pixel do jogo (Pixel Operator, CC0) e ajuste automático de TODOS os textos da interface.
##
## Por que existe: o jogo é desenhado em 480x270 e ampliado (3x = 1440x810). A fonte padrão da Godot
## é vetorial e suavizada: em 8-10 px ela vira borrão. Uma fonte de pixel, sem suavização e só em
## tamanhos múltiplos do nativo dela, fica nítida.
##
## O que faz (instalado pelo SceneManager, que é autoload, então vale também nas cenas abertas com F6):
##  1) Define a fonte padrão da interface: Pixel Operator 8 (texto comum, 8 px).
##  2) Para cada Label / Button / LineEdit que entra na árvore: ajusta o tamanho para um valor nativo
##     (até 11 -> 8 | 12 a 20 -> 16, fonte grande | acima disso -> 32), tira contornos grossos
##     (outline_size) e normaliza entrelinhas negativas. Ou seja, as cenas e scripts antigos não
##     precisam ser editados.
##  3) Troca o contorno por uma sombra de 1 px (tema dos Labels).
## Se os arquivos de fonte não existirem, avisa no Output e o jogo segue com a fonte padrão.

const FONT_SMALL_PATH: String = "res://assets/fonts/PixelOperator8.ttf"  # 8 px: texto comum
const FONT_LARGE_PATH: String = "res://assets/fonts/PixelOperator.ttf"   # 16 px: títulos
const SMALL_SIZE: int = 8
const LARGE_SIZE: int = 16
const HUGE_SIZE: int = 32
## A fonte vem com 2 px de folga entre letras; -1 deixa 1 px (padrão das fontes de pixel) e
## economiza ~14% de largura, o que importa nos botões e colunas apertadas.
const GLYPH_SPACING: int = -1
const SHADOW_COLOR: Color = Color(0.0, 0.0, 0.0, 0.8)
const FIXED_META: StringName = &"ui_theme_fixed"

static var font_small: Font
static var font_large: Font
static var installed: bool = false


func _ready() -> void:
	if installed:
		queue_free()
		return
	font_small = _load_font(FONT_SMALL_PATH)
	font_large = _load_font(FONT_LARGE_PATH)
	if font_small == null or font_large == null:
		push_warning("UiTheme: fontes não encontradas em assets/fonts/ (PixelOperator8.ttf e PixelOperator.ttf). Usando a fonte padrão da Godot.")
		queue_free()
		return
	installed = true
	_install_default_theme()
	get_tree().node_added.connect(_on_node_added)


## Tamanho nativo mais próximo: 8 (texto), 16 (título) ou 32 (título grande).
static func snap_size(size: int) -> int:
	if size <= 11:
		return SMALL_SIZE
	if size <= 20:
		return LARGE_SIZE
	return HUGE_SIZE


## Carrega a fonte sem suavização, sem hinting e com posição em pixels inteiros: é isso que a deixa
## nítida (os mesmos ajustes da aba Importar, feitos por código para não depender de clique).
func _load_font(path: String) -> Font:
	if not ResourceLoader.exists(path):
		return null
	var base: FontFile = load(path) as FontFile
	if base == null:
		return null
	base.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	base.hinting = TextServer.HINTING_NONE
	base.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	base.generate_mipmaps = false
	base.force_autohinter = false
	var variation: FontVariation = FontVariation.new()
	variation.base_font = base
	variation.spacing_glyph = GLYPH_SPACING
	return variation


func _install_default_theme() -> void:
	var theme: Theme = ThemeDB.get_default_theme()
	theme.default_font = font_small
	theme.default_font_size = SMALL_SIZE
	ThemeDB.fallback_font = font_small
	ThemeDB.fallback_font_size = SMALL_SIZE
	# Sombra de 1 px no lugar dos contornos grossos; entrelinha de 1 px (a fonte tem 8 px de altura).
	theme.set_color(&"font_shadow_color", &"Label", SHADOW_COLOR)
	theme.set_constant(&"shadow_offset_x", &"Label", 1)
	theme.set_constant(&"shadow_offset_y", &"Label", 1)
	theme.set_constant(&"line_spacing", &"Label", 1)


func _on_node_added(node: Node) -> void:
	if node is Label or node is Button or node is LineEdit:
		# Adiado: quem cria o nó pode definir tamanho/contorno logo depois de add_child().
		_fix.call_deferred(node)


func _fix(node: Node) -> void:
	var control: Control = node as Control if is_instance_valid(node) else null
	if control == null or control.has_meta(FIXED_META):
		return
	control.set_meta(FIXED_META, true)
	var current: int = control.get_theme_font_size(&"font_size")
	var target: int = snap_size(current)
	if target != current or control.has_theme_font_size_override(&"font_size"):
		control.add_theme_font_size_override(&"font_size", target)
	if target > SMALL_SIZE and not control.has_theme_font_override(&"font"):
		control.add_theme_font_override(&"font", font_large)
	if control.has_theme_constant_override(&"outline_size"):
		control.add_theme_constant_override(&"outline_size", 0)
	if control.has_theme_constant_override(&"line_spacing") and control.get_theme_constant(&"line_spacing") < 0:
		control.add_theme_constant_override(&"line_spacing", 1)  # entrelinha negativa era para a fonte antiga
