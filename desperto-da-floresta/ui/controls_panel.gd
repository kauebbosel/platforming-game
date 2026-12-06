# ui/controls_panel.gd
class_name ControlsPanel
extends Control
## Tela de CONTROLES do menu principal, no layout da imagem de referência: placa de título,
## teclado com as teclas usadas em destaque e, embaixo, uma faixa com cada comando (ícone, nome
## e tecla). Tudo é montado por código sobre uma "mesa" de 480x270 (a tela do jogo), centralizada.
## As teclas vêm do Input Map (se forem remapeadas, a tela acompanha); `fallback` vale quando a
## ação não existe. Ícones e título: assets/art/hud/controles/ (se faltarem, cai em texto).
## Fecha com Esc, Enter, [E] ou o botão Voltar.

signal closed

const ART_DIR: String = "res://assets/art/hud/controles/"
const BUTTON_ART: String = "res://assets/art/hud/usar-jogo/botao-selecionado.png"
## Ignora o input logo ao abrir (evita que o [E] que abriu a tela já a feche).
const INPUT_LOCK_MS: int = 250

## Tamanho da "mesa" (a tela do jogo) e posição de cada bloco dentro dela.
const BOARD: Vector2 = Vector2(480, 270)
const TITLE_Y: float = 6.0
const KEYBOARD_RECT: Rect2 = Rect2(55, 36, 370, 106)
const STRIP_RECT: Rect2 = Rect2(5, 148, 470, 86)

## Como o Godot chama algumas teclas -> como aparece na tela.
const KEY_NAMES := { "Space": "Espaço", "Escape": "Esc" }

## Faixa de baixo: nome, ícone (arquivo em ART_DIR), ações cujas teclas aparecem (uma tecla por
## ação) e teclas de reserva, na mesma ordem. As teclas daqui também ficam acesas no teclado.
const COMMANDS: Array[Dictionary] = [
	{ "label": "Pular", "icon": "pular.png", "actions": [&"jump"], "fallback": ["Espaço"] },
	{ "label": "Mover para a esquerda", "icon": "esquerda.png", "actions": [&"move_left"], "fallback": ["A"] },
	{ "label": "Mover para a direita", "icon": "direita.png", "actions": [&"move_right"], "fallback": ["D"] },
	{ "label": "Atacar corpo a corpo", "icon": "espada.png", "actions": [&"attack"], "fallback": ["J"] },
	{ "label": "Atacar à distância", "icon": "bodoque.png", "actions": [&"ranged_attack"], "fallback": ["K"] },
	{ "label": "Dash (esquiva)", "icon": "dash.png", "actions": [&"dodge"], "fallback": ["Shift"] },
	{ "label": "Interagir", "icon": "interagir.png", "actions": [&"interact"], "fallback": ["E"] },
	{ "label": "Subir / descer no cipó", "icon": "cipo.png", "actions": [&"move_up", &"move_down"], "fallback": ["W", "S"] },
	{ "label": "Pausar o jogo", "icon": "pausa.png", "actions": [&"pause"], "fallback": ["Esc"] },
]

## Resumo curto do rodapé do menu (ver legend()): short = nome curto do comando.
const LEGEND_ROWS: Array[Dictionary] = [
	{ "short": "mover", "actions": [&"move_left", &"move_right"], "fallback": ["A", "D"] },
	{ "short": "pular", "actions": [&"jump"], "fallback": ["Espaço"] },
	{ "short": "atacar", "actions": [&"attack"], "fallback": ["J"] },
	{ "short": "bodoque", "actions": [&"ranged_attack"], "fallback": ["K"] },
	{ "short": "esquivar", "actions": [&"dodge"], "fallback": ["Shift"] },
	{ "short": "interagir", "actions": [&"interact"], "fallback": ["E"] },
]

## Teclado (15 unidades de largura por linha). Só as teclas usadas levam texto e brilho.
const KEYBOARD: Array = [
	[["Esc", 1.5], ["", 1.0], ["", 1.0], ["", 1.0], ["", 1.0], ["", 1.0], ["", 1.0], ["", 1.0], ["", 1.0], ["", 1.0], ["", 1.0], ["", 1.0], ["", 1.0], ["", 1.5]],
	[["", 1.5], ["Q", 1.0], ["W", 1.0], ["E", 1.0], ["R", 1.0], ["T", 1.0], ["Y", 1.0], ["U", 1.0], ["I", 1.0], ["O", 1.0], ["P", 1.0], ["", 1.0], ["", 1.0], ["", 1.5]],
	[["", 1.75], ["A", 1.0], ["S", 1.0], ["D", 1.0], ["F", 1.0], ["G", 1.0], ["H", 1.0], ["J", 1.0], ["K", 1.0], ["L", 1.0], ["", 1.0], ["", 1.0], ["", 2.25]],
	[["Shift", 2.25], ["Z", 1.0], ["X", 1.0], ["C", 1.0], ["V", 1.0], ["B", 1.0], ["N", 1.0], ["M", 1.0], ["", 1.0], ["", 1.0], ["", 1.0], ["", 2.75]],
	[["", 1.25], ["", 1.25], ["", 1.25], ["Espaço", 6.25], ["", 1.25], ["", 1.25], ["", 1.25], ["", 1.25]],
]

var _opened_ms: int = 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()


## Mostra a tela (remonta tudo, para refletir teclas remapeadas).
func open() -> void:
	_rebuild()
	show()
	_opened_ms = Time.get_ticks_msec()


func _close() -> void:
	get_parent()._play_click_sfx()
	hide()
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	# Enquanto aberta, engole o input: o menu por trás não deve reagir.
	get_viewport().set_input_as_handled()
	if Time.get_ticks_msec() - _opened_ms < INPUT_LOCK_MS:
		return
	if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"ui_accept") \
			or event.is_action_pressed(&"interact") or event.is_action_pressed(&"pause"):
		_close()


# --------------------------------------------------------------------------- dados
## Nomes das teclas de uma linha (uma por ação).
static func keys_of(row: Dictionary) -> Array[String]:
	var result: Array[String] = []
	var actions: Array = row["actions"]
	var fallback: Array = row["fallback"]
	for i in actions.size():
		var text: String = ""
		var action: StringName = actions[i]
		if InputMap.has_action(action):
			for event in InputMap.action_get_events(action):
				var key: InputEventKey = event as InputEventKey
				if key != null:
					text = key.as_text_physical_keycode()
					break
		if text.is_empty():
			text = String(fallback[i])
		result.append(String(KEY_NAMES.get(text, text)))
	return result


## Resumo curto em duas linhas, para o rodapé do menu: "A/D mover  ·  Espaço pular  ·  ...".
static func legend() -> String:
	var parts: Array[String] = []
	for row in LEGEND_ROWS:
		parts.append("%s %s" % ["/".join(keys_of(row)), row["short"]])
	var half: int = ceili(parts.size() / 2.0)
	return "  ·  ".join(parts.slice(0, half)) + "\n" + "  ·  ".join(parts.slice(half))


## Teclas acesas no teclado (em maiúsculas, para comparar com os rótulos do layout).
static func _used_keys() -> Dictionary:
	var used: Dictionary = {}
	for command in COMMANDS:
		for key_name in keys_of(command):
			used[key_name.to_upper()] = true
	return used


# --------------------------------------------------------------------------- visual
func _rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()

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

	_build_title(board)
	_build_keyboard(board)
	_build_strip(board)
	_build_back_button(board)


func _build_title(board: Control) -> void:
	var texture: Texture2D = _texture("titulo.png")
	if texture == null:
		var label: Label = _label("Controles do Jogo", 14, Color(1.0, 0.88, 0.62))
		label.position = Vector2(0, TITLE_Y)
		label.size = Vector2(BOARD.x, 22)
		board.add_child(label)
		return
	var plate: TextureRect = TextureRect.new()
	plate.texture = texture
	plate.size = texture.get_size()
	plate.position = Vector2(roundf((BOARD.x - plate.size.x) / 2.0), TITLE_Y)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(plate)


func _build_keyboard(board: Control) -> void:
	var panel: Panel = Panel.new()
	panel.position = KEYBOARD_RECT.position
	panel.size = KEYBOARD_RECT.size
	panel.add_theme_stylebox_override("panel", _flat(Color(0.13, 0.14, 0.13), Color(0.42, 0.44, 0.42), 1, 6))
	board.add_child(panel)

	var used: Dictionary = _used_keys()
	var pad: float = 6.0
	var unit: float = (KEYBOARD_RECT.size.x - pad * 2.0) / 15.0
	var row_height: float = (KEYBOARD_RECT.size.y - pad * 2.0) / float(KEYBOARD.size())
	for r in KEYBOARD.size():
		var x: float = pad
		for entry in KEYBOARD[r]:
			var text: String = entry[0]
			var width: float = entry[1]
			var lit: bool = not text.is_empty() and used.has(text.to_upper())
			var key: Panel = Panel.new()
			key.position = Vector2(x + 1.0, pad + r * row_height + 1.0)
			key.size = Vector2(width * unit - 2.0, row_height - 2.0)
			key.add_theme_stylebox_override("panel", _key_style(lit))
			panel.add_child(key)
			if lit:
				var label: Label = _label(text, 8, Color(1.0, 1.0, 1.0))
				label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				key.add_child(label)
			x += width * unit


func _build_strip(board: Control) -> void:
	var panel: Panel = Panel.new()
	panel.position = STRIP_RECT.position
	panel.size = STRIP_RECT.size
	panel.add_theme_stylebox_override("panel", _flat(Color(0.20, 0.11, 0.07), Color(0.62, 0.38, 0.20), 2, 4))
	board.add_child(panel)

	var pad: float = 6.0
	var column_width: float = (STRIP_RECT.size.x - pad * 2.0) / float(COMMANDS.size())
	for i in COMMANDS.size():
		var command: Dictionary = COMMANDS[i]
		var x: float = pad + i * column_width
		if i > 0:
			var divider: ColorRect = ColorRect.new()
			divider.color = Color(0.42, 0.26, 0.16)
			divider.position = Vector2(x, 9.0)
			divider.size = Vector2(1.0, STRIP_RECT.size.y - 18.0)
			panel.add_child(divider)

		var icon_texture: Texture2D = _texture(command["icon"])
		if icon_texture != null:
			var icon: TextureRect = TextureRect.new()
			icon.texture = icon_texture
			icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			icon.position = Vector2(x, 7.0)
			icon.size = Vector2(column_width, 21.0)
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			panel.add_child(icon)

		var name_label: Label = _label(command["label"], 8, Color(0.96, 0.84, 0.62))
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_label.position = Vector2(x, 29.0)  # coluna inteira: a fonte de pixel é mais larga
		name_label.size = Vector2(column_width, 34.0)
		panel.add_child(name_label)

		var caps: Array[String] = keys_of(command)
		var cap_widths: Array[float] = []
		var total: float = 0.0
		for text in caps:
			cap_widths.append(maxf(14.0, text.length() * 6.0 + 8.0))
			total += cap_widths[-1]
		total += 3.0 * (caps.size() - 1)
		var cap_x: float = x + (column_width - total) / 2.0
		for j in caps.size():
			var cap: Panel = Panel.new()
			cap.position = Vector2(roundf(cap_x), 67.0)
			cap.size = Vector2(cap_widths[j], 14.0)
			cap.add_theme_stylebox_override("panel", _flat(Color(0.14, 0.08, 0.05), Color(0.96, 0.92, 0.85), 1, 3))
			var cap_label: Label = _label(caps[j], 8, Color(1.0, 1.0, 1.0))
			cap_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			cap_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			cap.add_child(cap_label)
			panel.add_child(cap)
			cap_x += cap_widths[j] + 3.0


func _build_back_button(board: Control) -> void:
	var back: Button = Button.new()
	back.text = "Voltar"
	back.custom_minimum_size = Vector2(92, 21)
	back.size = Vector2(92, 21)
	back.position = Vector2(roundf((BOARD.x - 92.0) / 2.0), BOARD.y - 27.0)
	back.focus_mode = Control.FOCUS_NONE
	back.add_theme_font_size_override("font_size", 10)
	back.add_theme_color_override("font_color", Color(1.0, 0.95, 0.75))
	var style: StyleBox = _button_style()
	for state in ["normal", "hover", "pressed"]:
		back.add_theme_stylebox_override(state, style)
	back.pressed.connect(_close)
	board.add_child(back)


func _texture(file: String) -> Texture2D:
	var path: String = ART_DIR + file
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


func _label(text: String, size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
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


## Tecla do teclado: apagada (cinza) ou acesa (verde).
func _key_style(lit: bool) -> StyleBoxFlat:
	if lit:
		return _flat(Color(0.10, 0.30, 0.13), Color(0.35, 0.95, 0.40), 1, 2)
	return _flat(Color(0.21, 0.21, 0.21), Color(0.28, 0.28, 0.28), 1, 2)


func _button_style() -> StyleBox:
	if ResourceLoader.exists(BUTTON_ART):
		var textured: StyleBoxTexture = StyleBoxTexture.new()
		textured.texture = load(BUTTON_ART)
		return textured
	return _flat(Color(0.62, 0.40, 0.20), Color(0.1, 0.06, 0.05), 1, 0)
