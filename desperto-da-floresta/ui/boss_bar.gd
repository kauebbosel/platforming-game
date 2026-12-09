# ui/boss_bar.gd
class_name BossBar
extends CanvasLayer
## Barra de vida do chefe, centralizada embaixo (GDD 6). Só escuta o HealthComponent do chefe.
## Usa a arte `vida-boss.png` (242x12) via TextureRect (com fallback para retângulos se faltar).
## Uso: var bar := BossBar.new(); add_child(bar); bar.setup("Curupira", boss.health)

const BAR_WIDTH: float = 242.0
const BAR_HEIGHT: float = 12.0
const ART_PATH: String = "res://assets/art/ui/vida-boss.png"
var _frame: Control
var _fill_clip: Control
var _fill_rect: ColorRect
var _name_label: Label
var _health: HealthComponent


func _ready() -> void:
	layer = 10
	_build()


func setup(boss_name: String, health: HealthComponent) -> void:
	if _health != null and _health.changed.is_connected(_on_health_changed):
		_health.changed.disconnect(_on_health_changed)
	_name_label.text = boss_name
	_health = health
	if _health != null:
		_health.changed.connect(_on_health_changed)
		_on_health_changed(_health.health, _health.max_health)


func _on_health_changed(current: int, maximum: int) -> void:
	var ratio: float = clampf(float(current) / maxf(1.0, float(maximum)), 0.0, 1.0)
	var target_width: float = BAR_WIDTH * ratio
	if _fill_clip != null:
		_fill_clip.size.x = target_width
	elif _fill_rect != null:
		_fill_rect.size.x = target_width


## Compatibilidade com chamadas de posicionamento explícito (em pixels da viewport).
func move_bar_to(x: float, y: float) -> void:
	if _frame == null:
		return
	_frame.anchor_left = 0.0
	_frame.anchor_right = 0.0
	_frame.anchor_top = 0.0
	_frame.anchor_bottom = 0.0
	_frame.offset_left = x - 2.0
	_frame.offset_top = y - 2.0
	_frame.offset_right = x + BAR_WIDTH + 2.0
	_frame.offset_bottom = y + BAR_HEIGHT + 2.0


func _build() -> void:
	_frame = Control.new()
	_frame.anchor_left = 0.5
	_frame.anchor_right = 0.5
	_frame.anchor_top = 1.0
	_frame.anchor_bottom = 1.0
	_frame.offset_left = -BAR_WIDTH / 2.0 - 2.0
	_frame.offset_right = BAR_WIDTH / 2.0 + 2.0
	_frame.offset_top = -BAR_HEIGHT - 12.0
	_frame.offset_bottom = -10.0
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_frame)

	if ResourceLoader.exists(ART_PATH):
		var tex: Texture2D = load(ART_PATH)

		# Fundo escurecido da mesma textura (242x12)
		var back_tex: TextureRect = TextureRect.new()
		back_tex.texture = tex
		back_tex.modulate = Color(0.3, 0.12, 0.12, 0.85)
		back_tex.position = Vector2(2, 2)
		back_tex.size = Vector2(BAR_WIDTH, BAR_HEIGHT)
		back_tex.stretch_mode = TextureRect.STRETCH_KEEP
		back_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_frame.add_child(back_tex)

		# Recorte horizontal proporcional à vida atual sem esticar/distorcer o pixel art
		_fill_clip = Control.new()
		_fill_clip.clip_contents = true
		_fill_clip.position = Vector2(2, 2)
		_fill_clip.size = Vector2(BAR_WIDTH, BAR_HEIGHT)
		_fill_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_frame.add_child(_fill_clip)

		var fill_tex: TextureRect = TextureRect.new()
		fill_tex.texture = tex
		fill_tex.size = Vector2(BAR_WIDTH, BAR_HEIGHT)
		fill_tex.stretch_mode = TextureRect.STRETCH_KEEP
		fill_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fill_clip.add_child(fill_tex)
	else:
		# Fallback caso o caminho da arte seja diferente de res://assets/art/ui/vida-boss.png
		var border: ColorRect = ColorRect.new()
		border.color = Color(0.08, 0.05, 0.05)
		border.size = Vector2(BAR_WIDTH + 4.0, BAR_HEIGHT + 4.0)
		border.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_frame.add_child(border)

		var back: ColorRect = ColorRect.new()
		back.color = Color(0.28, 0.08, 0.1)
		back.position = Vector2(2, 2)
		back.size = Vector2(BAR_WIDTH, BAR_HEIGHT)
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_frame.add_child(back)

		_fill_rect = ColorRect.new()
		_fill_rect.color = Color(0.78, 0.16, 0.2)
		_fill_rect.size = Vector2(BAR_WIDTH, BAR_HEIGHT)
		_fill_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.add_child(_fill_rect)

	_name_label = Label.new()
	_name_label.add_theme_font_size_override("font_size", 8)
	_name_label.add_theme_constant_override("outline_size", 2)
	_name_label.add_theme_color_override("font_outline_color", Color(0.08, 0.1, 0.16))
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.custom_minimum_size = Vector2(BAR_WIDTH, 0)
	_name_label.position = Vector2(2, -11)
	_frame.add_child(_name_label)
