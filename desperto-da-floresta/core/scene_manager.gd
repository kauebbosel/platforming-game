# core/scene_manager.gd
extends Node
## Troca de cenas do jogo: mapa <-> salas, morte e reinício. Registre como Autoload
## "SceneManager", DEPOIS do EventBus e do RunState, e SEM `class_name`.
## O mapa e as salas não se conhecem: só avisam (sinais/EventBus) e este arquivo decide.

const MAP_SCENE: String = "res://map/map_screen.tscn"
const TUTORIAL_SCENE: String = "res://levels/tutorial_room.tscn"
const COMBAT_ROOM_SCENE: String = "res://levels/combat_room.tscn"
const REST_SITE_SCENE: String = "res://levels/rest_site.tscn"
const SHOP_SCENE: String = "res://levels/shop_clearing.tscn"
const CURUPIRA_ROOM_SCENE: String = "res://levels/curupira_room.tscn"
const PARKOUR_ROOM_SCENE: String = "res://levels/parkour_room.tscn"
## Troque pelo caminho do menu quando ele existir. Enquanto o arquivo não existir,
## a morte definitiva só avisa no Output e começa uma run nova.
const MAIN_MENU_PATH: String = "res://ui/main_menu.tscn"
const GAME_OVER_SCENE: String = "res://ui/game_over.tscn"
const VICTORY_SCENE: String = "res://ui/victory.tscn"
## Sala do Boitatá (ainda não existe). Quando criar, é só colocar o caminho certo aqui.
const BOSS_ROOM_SCENE: String = "res://levels/boitata_room.tscn"

var _map: MapScreen
## Tipo do nó do mapa em que o Valtair está agora (-1 = nenhum). Serve para saber se a sala
## que acabou de ser concluída era o chefe final.
var _current_kind: int = -1


func _ready() -> void:
	add_child(UiTheme.new())  # fonte de pixel e ajuste dos textos da interface (ver UiTheme)
	InputSetup.apply_controls()  # pulo só no Espaço; W/S sobem e descem (GDD seção 4)
	EventBus.player_death_finished.connect(_on_player_death_finished)
	EventBus.room_exit_requested.connect(_on_room_exit_requested)


## Começa uma run nova no início do mapa.
## Tutorial pré-run (opcional): roda FORA de uma run (RunState.run_active = false), então nada
## dele persiste: o RunState é zerado aqui e de novo em start_run(), que o tutorial chama no fim.
## Morrer no tutorial recarrega a sala (restart_room) e ele volta ao último checkpoint.
func start_tutorial() -> void:
	RunState.reset()
	TutorialRoom.checkpoint = 0
	get_tree().change_scene_to_file(TUTORIAL_SCENE)


func start_run() -> void:
	_current_kind = -1
	RunState.start_run()
	# Sorteia a semente do mapa desta run (ou usa a forçada, para testes).
	RunState.map_seed = MapLayout.DEBUG_FORCED_SEED if MapLayout.DEBUG_FORCED_SEED != 0 else randi_range(100000, 999999)
	print("[Run] semente do mapa: %d" % RunState.map_seed)
	await go_to_map()
	# Introdução de cada partida (GDD 7.1): poema pulável por cima do mapa.
	if _map != null:
		await DialogueBox.play(_map, Dialogues.INTRO)


func go_to_map() -> void:
	# O mapa precisa estar sorteado ANTES de a cena do mapa ler o MapLayout. É idempotente:
	# a mesma semente sempre dá o mesmo mapa, então chamar a cada volta ao mapa é seguro.
	if RunState.run_active:
		MapLayout.generate(RunState.map_seed)
	get_tree().change_scene_to_file(MAP_SCENE)
	await get_tree().scene_changed
	_map = get_tree().current_scene as MapScreen
	if _map == null:
		push_warning("SceneManager: a cena do mapa não é um MapScreen (%s)." % MAP_SCENE)
		return
	if not RunState.map_progress.is_empty():
		_map.import_progress(RunState.map_progress)
	_map.node_chosen.connect(_on_map_node_chosen)


func enter_room(scene_path: String) -> void:
	RunState.begin_room()
	get_tree().change_scene_to_file(scene_path)


## Reinicia a sala atual. Dentro de uma run, o Valtair volta com a vida e as pedras
## que tinha ao entrar nela (não dá para "farmar" munição morrendo).
func restart_room() -> void:
	if RunState.run_active:
		RunState.restore_room_entry()
	get_tree().reload_current_scene()


## Final da run: epílogo e tela de vitória, depois o menu principal.
func go_to_victory() -> void:
	if ResourceLoader.exists(VICTORY_SCENE):
		get_tree().change_scene_to_file(VICTORY_SCENE)
	else:
		push_warning("SceneManager: a tela de vitória não existe (%s). Indo direto ao menu." % VICTORY_SCENE)
		go_to_main_menu()


## Morte dentro de uma run é definitiva (GDD 10): Game Over e, depois, o menu principal.
func go_to_game_over() -> void:
	if ResourceLoader.exists(GAME_OVER_SCENE):
		get_tree().change_scene_to_file(GAME_OVER_SCENE)
	else:
		push_warning("SceneManager: a tela de Game Over não existe (%s). Indo direto ao menu." % GAME_OVER_SCENE)
		go_to_main_menu()


func go_to_main_menu() -> void:
	var was_in_run: bool = RunState.run_active
	RunState.end_run()
	if ResourceLoader.exists(MAIN_MENU_PATH):
		get_tree().change_scene_to_file(MAIN_MENU_PATH)
	elif was_in_run:
		push_warning("SceneManager: o menu principal ainda não existe (%s). Começando uma run nova no lugar." % MAIN_MENU_PATH)
		start_run()
	else:
		push_warning("SceneManager: o menu principal ainda não existe (%s). Reiniciando a sala no lugar." % MAIN_MENU_PATH)
		restart_room()


## Esc abre o menu de pausa com inventário (durante a run ou numa sala de teste com o Valtair).
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause") and _can_pause():
		get_viewport().set_input_as_handled()
		PauseMenu.open(get_tree().current_scene)


func _can_pause() -> bool:
	var scene: Node = get_tree().current_scene
	if scene == null or get_tree().paused:
		return false
	# Compara pelo caminho da cena (e não pelas classes) para não depender de os arquivos
	# main_menu/game_over/victory existirem: telas que não pausam.
	if scene.scene_file_path in [MAIN_MENU_PATH, GAME_OVER_SCENE, VICTORY_SCENE]:
		return false
	var player: Node = get_tree().get_first_node_in_group(&"player")
	if player != null:
		return not player.is_dead()
	return RunState.run_active  # no mapa, durante a run


## Uma sala pediu para sair. Se era o chefe final, a run termina em vitória; senão volta ao mapa.
func _on_room_exit_requested() -> void:
	if _current_kind == MapLayout.Kind.BOSS:
		go_to_victory()
	else:
		go_to_map()


func _on_map_node_chosen(id: String, kind: int) -> void:
	_current_kind = kind
	RunState.map_progress = _map.export_progress()
	# Elite: qual afixo e qual inimigo da sala vira o elite (-1 = sala comum).
	RunState.elite_affix = -1
	# Ambiente da sala de combate (RoomModifier): sorteado pelo mapa, campo "env" do nó.
	RunState.room_modifier = RoomModifier.Id.NONE
	RunState.combat_room = CombatRooms.DEFAULT
	if kind == MapLayout.Kind.COMBATE or kind == MapLayout.Kind.MINIBOSS:
		RunState.room_modifier = int(MapLayout.NODES.get(id, {}).get("env", RoomModifier.Id.NONE))
		# Sala de combate sorteada pelo mapa (campo "room"); o elite usa a Clareira.
		RunState.combat_room = StringName(MapLayout.NODES.get(id, {}).get("room", CombatRooms.DEFAULT))
	if kind == MapLayout.Kind.MINIBOSS:
		var info: Dictionary = MapLayout.NODES.get(id, {})
		RunState.elite_affix = int(info.get("affix", -1))
		RunState.elite_slot = int(info.get("elite_slot", 0))
	match kind:
		MapLayout.Kind.COMBATE, MapLayout.Kind.MINIBOSS:  # o elite usa a mesma sala de combate
			enter_room(CombatRooms.scene_of(RunState.combat_room))
		MapLayout.Kind.DESCANSO:
			enter_room(REST_SITE_SCENE)
		MapLayout.Kind.MERCADORA:
			enter_room(SHOP_SCENE)
		MapLayout.Kind.PARKOUR:
			enter_room(PARKOUR_ROOM_SCENE)
		MapLayout.Kind.MID_BOSS:
			enter_room(CURUPIRA_ROOM_SCENE)
		MapLayout.Kind.BOSS:
			if ResourceLoader.exists(BOSS_ROOM_SCENE):
				enter_room(BOSS_ROOM_SCENE)
			elif OS.is_debug_build():
				push_warning("SceneManager: a sala do Boitatá ainda não existe (%s). Indo direto à vitória (só em build de debug)." % BOSS_ROOM_SCENE)
				go_to_victory()
			else:
				push_warning("SceneManager: a sala do Boitatá ainda não existe (%s)." % BOSS_ROOM_SCENE)
		_:
			push_warning("SceneManager: o nó '%s' (%s) ainda não tem sala. Siga para o próximo nó." % [id, MapLayout.KIND_NAMES[kind]])


func _on_player_death_finished(permanent: bool) -> void:
	# Dentro de uma run a morte é sempre definitiva. Fora dela (ex.: test_arena) a sala reinicia.
	if permanent or RunState.run_active:
		go_to_game_over()
	else:
		restart_room()
