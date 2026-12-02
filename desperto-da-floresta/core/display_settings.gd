# core/display_settings.gd
class_name DisplaySettings
extends RefCounted
## Configurações de tela do jogador: modo (janela / tela cheia), tamanho da janela, escala da imagem
## e VSync. Ficam salvas em user://settings.cfg e valem na hora.
## O jogo é desenhado em 480x270 e ampliado; o tamanho da janela é sempre um múltiplo dele (3x =
## 1440x810 era o valor fixo do projeto). "Automático" escolhe o maior múltiplo que cabe no monitor.
## Quem aplica ao abrir o jogo é o menu principal (apply_saved_once); a tela de opções chama
## apply() e save() a cada mudança.

const PATH: String = "user://settings.cfg"
const BASE_SIZE: Vector2i = Vector2i(480, 270)
## Tamanhos de janela oferecidos (múltiplos da tela). 0 = automático.
const SCALES: Array[int] = [0, 2, 3, 4, 5]

static var fullscreen: bool = false
static var window_scale: int = 0
## true = pixels nítidos, só em múltiplos inteiros (sobram faixas pretas); false = preenche a tela.
static var integer_scale: bool = true
static var vsync: bool = true
static var _loaded: bool = false
static var _started: bool = false


## Lê o arquivo salvo e aplica, uma vez por execução (voltar ao menu não redimensiona a janela).
static func apply_saved_once() -> void:
	if _started:
		return
	_started = true
	ensure_loaded()
	apply()


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var config: ConfigFile = ConfigFile.new()
	if config.load(PATH) != OK:
		return
	fullscreen = bool(config.get_value("display", "fullscreen", fullscreen))
	window_scale = int(config.get_value("display", "window_scale", window_scale))
	if not SCALES.has(window_scale):
		window_scale = 0
	integer_scale = bool(config.get_value("display", "integer_scale", integer_scale))
	vsync = bool(config.get_value("display", "vsync", vsync))


static func save() -> void:
	var config: ConfigFile = ConfigFile.new()
	config.load(PATH)  # preserva outras seções, se houver
	config.set_value("display", "fullscreen", fullscreen)
	config.set_value("display", "window_scale", window_scale)
	config.set_value("display", "integer_scale", integer_scale)
	config.set_value("display", "vsync", vsync)
	config.save(PATH)


## Múltiplo inteiro de 480x270 que a janela usa: o escolhido ou, no automático, o maior que cabe no
## monitor (com folga para a barra de título e a barra de tarefas).
static func resolved_scale() -> int:
	if window_scale > 0:
		return window_scale
	var usable: Rect2i = DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	var by_width: int = int(floorf(float(usable.size.x - 16) / float(BASE_SIZE.x)))
	var by_height: int = int(floorf(float(usable.size.y - 64) / float(BASE_SIZE.y)))
	return clampi(mini(by_width, by_height), 1, 6)


## Texto do tamanho da janela para a tela de opções.
static func size_label() -> String:
	var scale: int = resolved_scale()
	var size_text: String = "%dx%d" % [BASE_SIZE.x * scale, BASE_SIZE.y * scale]
	if window_scale == 0:
		return "Automático (%s)" % size_text
	return "%dx (%s)" % [scale, size_text]


## No editor (Godot 4.4+) o jogo pode rodar "embutido" na aba Game: aí a janela não pode ser movida,
## redimensionada nem ir para tela cheia (o log mostra "Embedded window can't be resized"). Fora do
## editor, ou com a janela separada, funciona normalmente.
static func windowing_supported() -> bool:
	if OS.has_feature("web"):
		return false
	return not (Engine.has_method(&"is_embedded_in_editor") and bool(Engine.call(&"is_embedded_in_editor")))


static func apply() -> void:
	if OS.has_feature("web"):
		return  # no navegador quem manda é a página
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.root.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER if integer_scale else Window.CONTENT_SCALE_STRETCH_FRACTIONAL
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	if not windowing_supported():
		return  # janela embutida no editor: nada de modo/tamanho (só escala da imagem e VSync)
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var size: Vector2i = BASE_SIZE * resolved_scale()
	DisplayServer.window_set_size(size)
	var usable: Rect2i = DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	DisplayServer.window_set_position(usable.position + (usable.size - size) / 2)
