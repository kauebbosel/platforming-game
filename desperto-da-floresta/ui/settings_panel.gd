# ui/settings_panel.gd
class_name SettingsPanel
extends Control
## Tela de CONFIGURAÇÕES GRÁFICAS do menu principal. Cada linha tem um valor que muda com A/D (ou
## ←/→), com Enter/[E] ou com o clique (botão direito volta); W/S (ou ↑/↓) trocam de linha. Tudo
## vale na hora e fica salvo (ver DisplaySettings). Esc ou "Voltar" fecham.
## Montada por código sobre uma mesa de 480x270 (a tela do jogo), como a tela de controles.

signal closed

const INPUT_LOCK_MS: int = 250
const BOARD: Vector2 = Vector2(480, 270)
const PANEL_RECT: Rect2 = Rect2(60, 56, 360, 148)
const ROW_SIZE: Vector2 = Vector2(332, 22)
const ROW_GAP: float = 4.0

const ROWS: Array[Dictionary] = [
	{ "id": &"mode", "label": "Modo de tela" },
	{ "id": &"size", "label": "Tamanho da janela" },
	{ "id": &"pixels", "label": "Escala da imagem" },
	{ "id": &"vsync", "label": "Sincronia vertical (VSync)" },
	{ "id": &"back", "label": "Voltar" },
]

var _selected: int = 0
var _opened_ms: int = 0
var _rows: Array[Panel] = []
var _name_labels: Array[Label] = []
var _value_labels: Array[Label] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()


func open() -> void:
	DisplaySettings.ensure_loaded()
	_selected = 0
	_rebuild()
	_refresh()
	show()
	_opened_ms = Time.get_ticks_msec()


func _close() -> void:
	hide()
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	# Enquanto aberta, engole o input: o menu por trás não deve reagir.
	get_viewport().set_input_as_handled()
	if Time.get_ticks_msec() - _opened_ms < INPUT_LOCK_MS:
		return
	if event.is_action_pressed(&"ui_up") or _is_key(event, KEY_W):
		_select(posmod(_selected - 1, ROWS.size()))
	elif event.is_action_pressed(&"ui_down") or _is_key(event, KEY_S):
		_select(posmod(_selected + 1, ROWS.size()))
	elif event.is_action_pressed(&"ui_left") or _is_key(event, KEY_A):
		_change(-1)
	elif event.is_action_pressed(&"ui_right") or _is_key(event, KEY_D):
		_change(1)
	elif event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"interact"):
		_activate()
	elif event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"pause"):
		_close()


func _is_key(event: InputEvent, keycode: Key) -> bool:
	return event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == keycode


func _select(index: int) -> void:
	_selected = index
	_refresh()


func _activate() -> void:
	if ROWS[_selected]["id"] == &"back":
		_close()
	else:
		_change(1)


## Muda o valor da linha escolhida (delta = +1 / -1), aplica na hora e salva.
func _change(delta: int) -> void:
	# Modo e tamanho não funcionam com a janela embutida no editor (ver DisplaySettings).
	if not DisplaySettings.windowing_supported() and ROWS[_selected]["id"] in [&"mode", &"size"]:
		return
	match ROWS[_selected]["id"]:
		&"mode":
			DisplaySettings.fullscreen = not DisplaySettings.fullscreen
		&"size":
			var index: int = DisplaySettings.SCALES.find(DisplaySettings.window_scale)
			index = posmod(index + delta, DisplaySettings.SCALES.size())
			DisplaySettings.window_scale = DisplaySettings.SCALES[index]
		&"pixels":
			DisplaySettings.integer_scale = not DisplaySettings.integer_scale
		&"vsync":
			DisplaySettings.vsync = not DisplaySettings.vsync
		_:
			return
	DisplaySettings.apply()
	DisplaySettings.save()
	_refresh()


func _value_text(id: StringName) -> String:
	if not DisplaySettings.windowing_supported() and id in [&"mode", &"size"]:
		return "Indisponível aqui"
	match id:
		&"mode":
			return "Tela cheia" if DisplaySettings.fullscreen else "Janela"
		&"size":
			return DisplaySettings.size_label()
		&"pixels":
			return "Nítida (pixels inteiros)" if DisplaySettings.integer_scale else "Preencher a tela"
		&"vsync":
			return "Ligada" if DisplaySettings.vsync else "Desligada"
	return ""


func _refresh() -> void:
	for i in _rows.size():
		var chosen: bool = i == _selected
		var id: StringName = ROWS[i]["id"]
		_rows[i].add_theme_stylebox_override("panel", _row_style(chosen))
		_name_labels[i].add_theme_color_override("font_color", Color(1.0, 0.95, 0.75) if chosen else Color(0.84, 0.74, 0.58))
		if id == &"back":
			continue
		var text: String = _value_text(id)
		# No modo tela cheia o tamanho da janela não vale (fica guardado para quando voltar).
		var dimmed: bool = (id == &"size" and DisplaySettings.fullscreen) or (not DisplaySettings.windowing_supported() and id in [&"mode", &"size"])
		_value_labels[i].text = "<  %s  >" % text if chosen else text
		_value_labels[i].add_theme_color_override("font_color", Color(0.55, 0.5, 0.45) if dimmed else (Color(1.0, 0.9, 0.5) if chosen else Color(0.96, 0.84, 0.62)))


func _rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_rows.clear()
	_name_labels.clear()
	_value_labels.clear()

	var background: ColorRect = ColorRect.new()
	background.color = Color(0.04, 0.11, 0.08)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(background)

	var board: Control = Control.new()
	board.size = BOARD
	board.position = ((get_viewport_rect().size - BOARD) / 2.0).round()
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(board)

	var title: Label = _label("Configurações", 14, Color(1.0, 0.88, 0.62), HORIZONTAL_ALIGNMENT_CENTER)
	title.position = Vector2(0, 24)
	title.size = Vector2(BOARD.x, 20)
	board.add_child(title)

	var panel: Panel = Panel.new()
	panel.position = PANEL_RECT.position
	panel.size = PANEL_RECT.size
	panel.add_theme_stylebox_override("panel", _flat(Color(0.20, 0.11, 0.07), Color(0.62, 0.38, 0.20), 2, 4))
	board.add_child(panel)

	for i in ROWS.size():
		var row: Panel = Panel.new()
		row.position = Vector2(14.0, 12.0 + i * (ROW_SIZE.y + ROW_GAP))
		row.size = ROW_SIZE
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.mouse_entered.connect(_select.bind(i))
		row.gui_input.connect(_on_row_input.bind(i))
		panel.add_child(row)
		_rows.append(row)
		var is_back: bool = ROWS[i]["id"] == &"back"
		var name_label: Label = _label(ROWS[i]["label"], 8, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER if is_back else HORIZONTAL_ALIGNMENT_LEFT)
		name_label.position = Vector2(0.0 if is_back else 10.0, 0.0)
		name_label.size = Vector2(ROW_SIZE.x if is_back else 160.0, ROW_SIZE.y)
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(name_label)
		_name_labels.append(name_label)
		var value_label: Label = _label("", 8, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
		value_label.position = Vector2(150.0, 0.0)
		value_label.size = Vector2(ROW_SIZE.x - 160.0, ROW_SIZE.y)
		value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(value_label)
		_value_labels.append(value_label)

	var hint: Label = _label("A/D muda o valor   ·   W/S escolhe a linha   ·   Esc volta", 7, Color(0.65, 0.62, 0.55), HORIZONTAL_ALIGNMENT_CENTER)
	hint.position = Vector2(0, PANEL_RECT.end.y + 8.0)
	hint.size = Vector2(BOARD.x, 12)
	board.add_child(hint)
	if not DisplaySettings.windowing_supported():
		var note: Label = _label("O jogo está embutido no editor: tela cheia e tamanho da janela só funcionam numa janela separada (aba Game > desmarque \"Embed Game on Next Play\") ou no jogo exportado.", 7, Color(1.0, 0.78, 0.4), HORIZONTAL_ALIGNMENT_CENTER)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.position = Vector2(40, PANEL_RECT.end.y + 24.0)
		note.size = Vector2(BOARD.x - 80.0, 30)
		board.add_child(note)


func _on_row_input(event: InputEvent, index: int) -> void:
	if not (event is InputEventMouseButton and event.pressed):
		return
	_selected = index
	if event.button_index == MOUSE_BUTTON_LEFT:
		_activate()
	elif event.button_index == MOUSE_BUTTON_RIGHT:
		_change(-1)


func _label(text: String, size: int, color: Color, align: HorizontalAlignment) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = align
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 2)
	label.add_theme_color_override("font_outline_color", Color(0.04, 0.06, 0.1))
	return label


func _flat(fill: Color, border: Color, border_width: int, radius: int) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	return style


func _row_style(chosen: bool) -> StyleBoxFlat:
	if chosen:
		return _flat(Color(0.36, 0.22, 0.12), Color(1.0, 0.82, 0.35), 1, 3)
	return _flat(Color(0.14, 0.08, 0.05), Color(0.42, 0.26, 0.16), 1, 3)
