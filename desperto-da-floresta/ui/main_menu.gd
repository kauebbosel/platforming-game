# ui/main_menu.gd
class_name MainMenu
extends Control
## Menu principal. Monta tudo por código. Navegação: W/S ou setas, [E] ou Enter confirma,
## o mouse também funciona. "Jogar" começa uma run (SceneManager.start_run) e "Sair" fecha o jogo.
## Pode ser rodado direto com F6, ou ser a Main Scene do projeto.
## Arte usada se existir (senão cai num visual simples): botao, botao-selecionado e cursor.

const BUTTON_ART: String = "res://assets/art/hud/usar-jogo/botao.png"
const BUTTON_SELECTED_ART: String = "res://assets/art/hud/usar-jogo/botao-selecionado.png"
const CURSOR_ART: String = "res://assets/art/hud/usar-jogo/cursor.png"
## Ignora o input logo ao abrir (evita que o [E] da tela anterior ative um botão).
const INPUT_LOCK_MS: int = 300

var _buttons: Array[Button] = []
var _selected: int = 0
var _cursor: TextureRect
var _opened_ms: int = 0
var _busy: bool = false
var _controls: ControlsPanel
var _settings: SettingsPanel
var _style_normal: StyleBox
var _style_selected: StyleBox
## Duas páginas: a principal e a pergunta do tutorial (aparece depois de "Jogar", em toda run).
var _main_buttons: Array[Button] = []
var _choice_buttons: Array[Button] = []
var _main_column: VBoxContainer
var _choice_column: VBoxContainer


func _ready() -> void:
	DisplaySettings.apply_saved_once()  # tamanho da janela / tela cheia salvos (uma vez por execução)
	_opened_ms = Time.get_ticks_msec()
	_style_normal = _make_style(BUTTON_ART, Color(0.30, 0.20, 0.14))
	_style_selected = _make_style(BUTTON_SELECTED_ART, Color(0.62, 0.40, 0.20))
	_build()
	_select(0)
	# O cursor só pode ser posicionado depois que o layout calcula o tamanho dos botões.
	await get_tree().process_frame
	_place_cursor()
	MusicManager.play_music(preload("res://soundtrack/Menu_principal.mp3"))


func _unhandled_input(event: InputEvent) -> void:
	if (_controls != null and _controls.visible) or (_settings != null and _settings.visible):
		return  # as telas de controles e de opções tratam o input
	if _busy or Time.get_ticks_msec() - _opened_ms < INPUT_LOCK_MS:
		return
	if event.is_action_pressed(&"ui_cancel") and _buttons == _choice_buttons:
		_on_choice_back()  # Esc volta para o menu
		return
	if event.is_action_pressed(&"ui_up") or _is_key(event, KEY_W):
		_select(posmod(_selected - 1, _buttons.size()))
	elif event.is_action_pressed(&"ui_down") or _is_key(event, KEY_S):
		_select(posmod(_selected + 1, _buttons.size()))
	elif event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"interact"):
		_buttons[_selected].pressed.emit()


func _is_key(event: InputEvent, keycode: Key) -> bool:
	return event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == keycode


func _on_play() -> void:
	_play_click_sfx()
	if _busy:
		return
	_show_page(true)  # pergunta se quer fazer o tutorial


func _on_tutorial_yes() -> void:
	_play_click_sfx()
	if _busy:
		return
	_busy = true
	SceneManager.start_tutorial()


func _on_tutorial_no() -> void:
	_play_click_sfx()
	if _busy:
		return
	_busy = true
	SceneManager.start_run()


func _on_choice_back() -> void:
	_play_click_sfx()
	if _busy:
		return
	_show_page(false)


## Troca entre a página principal e a pergunta do tutorial.
func _show_page(choice: bool) -> void:
	_main_column.visible = not choice
	_choice_column.visible = choice
	_buttons = _choice_buttons if choice else _main_buttons
	_opened_ms = Time.get_ticks_msec()  # trava curta: o [E] que abriu a página não ativa um botão dela
	_select(0)
	await get_tree().process_frame
	_place_cursor()


func _on_controls() -> void:
	_play_click_sfx()
	if _busy:
		return
	_controls.open()


func _on_settings() -> void:
	if _busy:
		return
	_settings.open()


func _on_quit() -> void:
	_play_click_sfx()
	if _busy:
		return
	_busy = true
	get_tree().quit()


func _select(index: int) -> void:
	_selected = index
	for i in _buttons.size():
		var chosen: bool = i == _selected
		_buttons[i].add_theme_stylebox_override("normal", _style_selected if chosen else _style_normal)
		_buttons[i].add_theme_color_override("font_color", Color(1.0, 0.95, 0.75) if chosen else Color(0.8, 0.75, 0.65))
	_place_cursor()


func _place_cursor() -> void:
	if _cursor == null or _buttons.is_empty():
		return
	var button: Button = _buttons[_selected]
	_cursor.global_position = button.global_position + Vector2(-_cursor.size.x - 6.0, (button.size.y - _cursor.size.y) / 2.0)


func _make_style(path: String, fallback: Color) -> StyleBox:
	if ResourceLoader.exists(path):
		var textured: StyleBoxTexture = StyleBoxTexture.new()
		textured.texture = load(path)
		return textured
	var flat: StyleBoxFlat = StyleBoxFlat.new()
	flat.bg_color = fallback
	flat.border_color = Color(0.1, 0.06, 0.05)
	flat.set_border_width_all(1)
	return flat


func _add_button(label: String, on_pressed: Callable, parent: Control) -> void:
	var button: Button = Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(92, 21)
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 10)
	button.add_theme_stylebox_override("hover", _style_selected)
	button.add_theme_stylebox_override("pressed", _style_selected)
	var index: int = _buttons.size()
	button.mouse_entered.connect(func() -> void: _select(index))
	button.pressed.connect(on_pressed)
	parent.add_child(button)
	_buttons.append(button)


func _build() -> void:
	var background: ColorRect = ColorRect.new()
	background.color = Color(0.05, 0.10, 0.09)
	background.anchor_right = 1.0
	background.anchor_bottom = 1.0
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var center: CenterContainer = CenterContainer.new()
	center.anchor_right = 1.0
	center.anchor_bottom = 1.0
	add_child(center)

	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	center.add_child(column)
	_main_column = column

	column.add_child(_label("Desperto na Floresta", 24, Color(0.78, 0.95, 0.45)))
	column.add_child(_label("entre o sonho e a realidade", 8, Color(0.65, 0.62, 0.55)))
	var spacer: Control = Control.new()
	spacer.custom_minimum_size = Vector2(0, 22)
	column.add_child(spacer)

	_add_button("Jogar", _on_play, column)
	_add_button("Controles", _on_controls, column)
	_add_button("Opções", _on_settings, column)
	if not OS.has_feature("web"):
		_add_button("Sair", _on_quit, column)
	# Segunda página: depois de "Jogar", pergunta se quer fazer o tutorial (em toda run, sem lembrar).
	_main_buttons = _buttons
	_buttons = []
	_choice_column = VBoxContainer.new()
	_choice_column.add_theme_constant_override("separation", 6)
	_choice_column.visible = false
	center.add_child(_choice_column)
	_choice_column.add_child(_label("Fazer o tutorial?", 16, Color(0.78, 0.95, 0.45)))
	_choice_column.add_child(_label("Ensina o básico em uns 3 minutos e não afeta a sua run.", 8, Color(0.65, 0.62, 0.55)))
	var choice_spacer: Control = Control.new()
	choice_spacer.custom_minimum_size = Vector2(0, 14)
	_choice_column.add_child(choice_spacer)
	_add_button("Fazer o tutorial", _on_tutorial_yes, _choice_column)
	_add_button("Pular o tutorial", _on_tutorial_no, _choice_column)
	_add_button("Voltar", _on_choice_back, _choice_column)
	_choice_buttons = _buttons
	_buttons = _main_buttons
	# Resumo das teclas, para quem joga pela primeira vez já ver sem abrir nada.
	var legend_spacer: Control = Control.new()
	legend_spacer.custom_minimum_size = Vector2(0, 14)
	column.add_child(legend_spacer)
	column.add_child(_label(ControlsPanel.legend(), 8, Color(0.65, 0.62, 0.55)))

	if ResourceLoader.exists(CURSOR_ART):
		_cursor = TextureRect.new()
		_cursor.texture = load(CURSOR_ART)
		_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_cursor)

	# Por último: fica por cima de tudo e recebe o input primeiro.
	_controls = ControlsPanel.new()
	add_child(_controls)
	_settings = SettingsPanel.new()
	add_child(_settings)


func _label(text: String, size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 3)
	label.add_theme_color_override("font_outline_color", Color(0.04, 0.06, 0.1))
	return label



func _play_click_sfx() -> void:
	var sfx = AudioStreamPlayer.new()
	sfx.stream = $ClickSFX.stream
	sfx.volume_db = -5.0
	sfx.process_mode = Node.PROCESS_MODE_ALWAYS

	get_tree().root.add_child(sfx)
	sfx.finished.connect(sfx.queue_free)
	sfx.play()
