# levels/tutorial_room.gd
class_name TutorialRoom
extends Node2D
## Tutorial pré-run (opcional): uma sala comprida com 8 passos. Cada passo pede UMA ação e uma
## barreira de pedra só abre quando o jogador a faz; a Caipora é quem fala (banner embaixo).
## Roda FORA de uma run (RunState.run_active = false): nada daqui persiste, porque o
## SceneManager.start_run() zera o RunState. Morrer volta ao último checkpoint: a cena
## recarrega (SceneManager.restart_room) e lê `checkpoint`. Dura uns 3 minutos.
##
## A geometria (chão, plataformas, cipó, espinhos, Caipora, fogueira, porta e os marcadores em
## "Markers") está na cena; este script cuida dos passos, das barreiras, dos inimigos de treino
## e das interações. Para mudar um texto ou uma posição, veja _step_text e os Marker2D.

enum Step { ANDAR, PULAR, CIPO, DASH, ATACAR, PEDRAS, DESVIAR, FINAL, FIM }

## Checkpoint atual (0 = começo, 1 = depois do dash, 2 = antes da Mula). static: sobrevive ao
## recarregar a cena quando o Valtair morre.
static var checkpoint: int = 0

const CORPO_SECO: PackedScene = preload("res://entities/enemies/corpo_seco/corpo_seco.tscn")
const CUCA: PackedScene = preload("res://entities/enemies/cuca/cuca_sentinela.tscn")
const MULA: PackedScene = preload("res://entities/enemies/mula/mula.tscn")
const LEAF: PackedScene = preload("res://entities/pickups/leaf_pickup.tscn")
const RELIC_POOL: RelicPool = preload("res://relics/relic_pool.tres")

## Quanto o Valtair precisa andar no 1º passo (px).
const WALK_DISTANCE: float = 70.0
## Quanto tempo no cipó conta como "subiu" (s).
const CLIMB_TIME: float = 0.6
## Pausa com "Muito bem!" entre um passo e o seguinte (s).
const FLASH_TIME: float = 0.9
## A Mula só ataca depois disto (s), para o jogador se preparar.
const MULA_GRACE: float = 1.5
## Sem pedras no passo da Cuca: reabastece depois disto (s).
const REFILL_DELAY: float = 1.5
## Tempo de cada fala da Caipora no final (s).
const LINE_TIME: float = 3.8
const GATE_SIZE: Vector2 = Vector2(32.0, 170.0)

## Passo -> marcador da barreira que abre quando ele termina.
const GATE_MARKERS: Dictionary = {
	Step.PULAR: "GateJump",
	Step.CIPO: "GateClimb",
	Step.DASH: "GateDash",
	Step.ATACAR: "GateAttack",
	Step.PEDRAS: "GateShoot",
	Step.DESVIAR: "GateMula",
}
## Cada checkpoint: passo em que o jogador recomeça e marcador de onde ele sai.
const CHECKPOINTS: Array[Dictionary] = [
	{ "step": Step.ANDAR, "marker": "Start" },
	{ "step": Step.ATACAR, "marker": "CP1" },
	{ "step": Step.DESVIAR, "marker": "CP2" },
]

var _player: Player
var _markers: Node2D
var _step: Step = Step.ANDAR
var _gates: Dictionary = {}
var _transition: bool = false
var _start_x: float = 0.0
var _climb_time: float = 0.0
var _dummy: EnemyBase
var _cuca: EnemyBase
var _mula: EnemyBase
var _refill_pending: bool = false
var _near_fire: bool = false
var _near_door: bool = false
var _fire_used: bool = false
var _relic_taken: bool = false
var _door_open: bool = false
var _leaving: bool = false
var _label: Label
var _counter: Label
var _prompt: Label


func _ready() -> void:
	_player = $Player as Player
	_markers = $Markers as Node2D
	_build_ui()
	_build_gates()
	($Campfire as Area2D).body_entered.connect(_on_fire_entered)
	($Campfire as Area2D).body_exited.connect(_on_fire_exited)
	($ExitDoor as Area2D).body_entered.connect(_on_door_entered)
	($ExitDoor as Area2D).body_exited.connect(_on_door_exited)
	_set_door_open(false)
	MusicManager.play_music(preload("res://soundtrack/Clareira.mp3"))
	_start_from_checkpoint()


func _physics_process(delta: float) -> void:
	if _player == null or _transition or _step >= Step.FIM or _player.is_dead():
		return
	var state: String = String(_player.state_machine.current_state.name)
	match _step:
		Step.ANDAR:
			if absf(_player.global_position.x - _start_x) > WALK_DISTANCE:
				_complete_step()
		Step.PULAR:
			if state == "Jump":
				_complete_step()
		Step.CIPO:
			if state == "Climb":
				_climb_time += delta
				if _climb_time >= CLIMB_TIME:
					_complete_step()
		Step.DASH:
			if state == "Dash":
				_complete_step()
		Step.PEDRAS:
			_watch_ammo()


func _process(_delta: float) -> void:
	_update_prompt()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"interact") or _player == null or _player.is_dead():
		return
	if RelicPedestal.any_focused(get_tree()):
		return  # o pedestal usa o [E]
	if _near_fire and _step >= Step.FINAL and not _fire_used:
		_use_fire()
	elif _near_door and _door_open and not _leaving:
		_leaving = true
		SceneManager.start_run()


# --------------------------------------------------------------------------- passos

## Texto (da Caipora) de cada passo. As teclas vêm do Mapa de Entrada, então remapear não quebra.
func _step_text(step: Step) -> String:
	match step:
		Step.ANDAR:
			return "Bem-vindo, forasteiro! Ande com [%s] e [%s]." % [_key(&"move_left", "A"), _key(&"move_right", "D")]
		Step.PULAR:
			return "Pule com [%s]. Segure para pular mais alto." % _key(&"jump", "Espaço")
		Step.CIPO:
			return "Suba no cipó com [%s] e desça com [%s]. [%s] também atravessa plataformas finas." % [_key(&"move_up", "W"), _key(&"move_down", "S"), _key(&"move_down", "S")]
		Step.DASH:
			return "Evite os espinhos pulando sobre eles e dê um dash com [%s]." % _key(&"dodge", "Shift")
		Step.ATACAR:
			return "Inimigos não tem dano de colisão. Ataque o Corpo Seco com [%s]." % _key(&"attack", "J")
		Step.PEDRAS:
			return "Jogue pedras na Cuca com [%s]. Cada arremeso gasta uma pedra." % _key(&"ranged_attack", "K")
		Step.DESVIAR:
			return "A Mula avisa antes de investir. Desvie com [%s] ou pulando e derrote-a!" % _key(&"dodge", "Shift")
		Step.FINAL:
			return "Cuidado com elites! Fazer salas te recompensa com relíquias, pegue-as com [%s] e descanse na fogueira com [%s]." % [_key(&"interact", "E"), _key(&"interact", "E")]
	return ""


func _key(action: StringName, fallback: String) -> String:
	if InputMap.has_action(action):
		return InputHint.key_name(action)
	return fallback


func _start_from_checkpoint() -> void:
	var cp: Dictionary = CHECKPOINTS[clampi(checkpoint, 0, CHECKPOINTS.size() - 1)]
	_step = cp["step"] as Step
	_player.global_position = (_markers.get_node(cp["marker"] as String) as Node2D).global_position
	var camera: CameraRig = $CameraRig as CameraRig
	camera.global_position = _player.global_position + camera.follow_offset
	_start_x = _player.global_position.x
	for step in _gates:
		if int(step) < int(_step):
			(_gates[step] as TutorialGate).open_instantly()
	_begin_step()


func _begin_step() -> void:
	_transition = false
	_climb_time = 0.0
	_say(_step_text(_step))
	_counter.text = "Tutorial %d/%d" % [mini(int(_step) + 1, int(Step.FINAL) + 1), int(Step.FINAL) + 1]
	match _step:
		Step.ATACAR:
			_dummy = _spawn_enemy(CORPO_SECO, "Dummy", true)
		Step.PEDRAS:
			_cuca = _spawn_enemy(CUCA, "CucaSpot", true)
		Step.DESVIAR:
			_mula = _spawn_enemy(MULA, "MulaSpot", true)
			_mula.alert()
			get_tree().create_timer(MULA_GRACE).timeout.connect(_release_mula)
		Step.FINAL:
			_spawn_rewards()


func _complete_step() -> void:
	if _transition:
		return
	_transition = true
	var done: Step = _step
	var gate: TutorialGate = _gates.get(done) as TutorialGate
	if is_instance_valid(gate):
		gate.open()
	var message: String = "Muito bem!"
	if done == Step.DASH:
		checkpoint = 1
		message = "Muito bem! (checkpoint)"
	elif done == Step.PEDRAS:
		checkpoint = 2
		message = "Muito bem! (checkpoint)"
	_say(message)
	_step = (int(done) + 1) as Step
	get_tree().create_timer(FLASH_TIME).timeout.connect(_begin_step)


# --------------------------------------------------------------------------- inimigos e recompensas

func _spawn_enemy(scene: PackedScene, marker_name: String, locked: bool) -> EnemyBase:
	var enemy: EnemyBase = scene.instantiate() as EnemyBase
	add_child(enemy)
	enemy.global_position = (_markers.get_node(marker_name) as Node2D).global_position
	enemy.attack_locked = locked  # inimigo de treino: anda, mas não ataca
	enemy.health.died.connect(_on_enemy_died.bind(enemy))
	return enemy


func _release_mula() -> void:
	if is_instance_valid(_mula):
		_mula.attack_locked = false


func _on_enemy_died(enemy: EnemyBase) -> void:
	if enemy == _dummy and _step == Step.ATACAR:
		_complete_step()
	elif enemy == _cuca and _step == Step.PEDRAS:
		_complete_step()
	elif enemy == _mula and _step == Step.DESVIAR:
		_complete_step()


## Sem pedras e com a Cuca viva: reabastece depois de um instante (ninguém trava aqui).
func _watch_ammo() -> void:
	if _refill_pending or not is_instance_valid(_cuca) or _player.ammo.current > 0:
		return
	_refill_pending = true
	get_tree().create_timer(REFILL_DELAY).timeout.connect(_refill_ammo)


func _refill_ammo() -> void:
	_refill_pending = false
	if _player != null and _step == Step.PEDRAS:
		_player.ammo.refill()
		_say("As pedras acabaram! Reabasteci: mire e atire de novo.")


func _spawn_rewards() -> void:
	var spot: Vector2 = (_markers.get_node("LeafSpot") as Node2D).global_position
	for i in 3:
		var leaf: LeafPickup = LEAF.instantiate() as LeafPickup
		leaf.value = 5
		add_child(leaf)
		leaf.global_position = spot + Vector2((i - 1) * 14.0, 0.0)
		leaf.pop(Vector2((i - 1) * 40.0, -140.0))
	var anchor: Vector2 = (_markers.get_node("RelicSpot") as Node2D).global_position
	var pedestals: Array = RelicDraft.spawn(self, RELIC_POOL, [RelicData.Rarity.COMMON], 2, anchor, 56.0)
	for pedestal in pedestals:
		(pedestal as RelicPedestal).taken.connect(_on_relic_taken)


func _on_relic_taken(_relic: RelicData) -> void:
	_relic_taken = true
	_check_final()


func _use_fire() -> void:
	_fire_used = true
	_player.health.heal(_player.health.max_health)
	_player.ammo.refill()
	_say("Descansou: vida e pedras cheias. Na run você escolhe UMA das duas.")
	_check_final()


## Tudo feito: a Caipora se despede e a porta abre.
func _check_final() -> void:
	if not (_relic_taken and _fire_used) or _step != Step.FINAL:
		return
	_step = Step.FIM
	_counter.text = "Tutorial completo"
	_set_door_open(true)
	var lines: Array[String] = [
		"Na loja, Folhas compram relíquias, pedras e cura. Os elites são  muito mais fortes!",
		"Boa sorte, garoto. Lembre-se de checar as descrições das salas passando o mouse por cima."
	]
	_say_sequence(lines, 0)


func _say_sequence(lines: Array[String], index: int) -> void:
	if index >= lines.size():
		return
	_say(lines[index])
	get_tree().create_timer(LINE_TIME).timeout.connect(_say_sequence.bind(lines, index + 1))


# --------------------------------------------------------------------------- barreiras e interações

func _build_gates() -> void:
	for step in GATE_MARKERS:
		var marker: Node2D = _markers.get_node(GATE_MARKERS[step] as String) as Node2D
		var gate: TutorialGate = TutorialGate.new()
		gate.size = GATE_SIZE
		add_child(gate)
		gate.global_position = marker.global_position  # o marcador fica no centro da barreira
		_gates[step] = gate


func _set_door_open(open: bool) -> void:
	_door_open = open
	($ExitDoor/Polygon2D as CanvasItem).modulate = Color.WHITE if open else Color(0.45, 0.45, 0.45, 0.6)


func _on_fire_entered(body: Node2D) -> void:
	if body is Player:
		_near_fire = true


func _on_fire_exited(body: Node2D) -> void:
	if body is Player:
		_near_fire = false


func _on_door_entered(body: Node2D) -> void:
	if body is Player:
		_near_door = true


func _on_door_exited(body: Node2D) -> void:
	if body is Player:
		_near_door = false


func _update_prompt() -> void:
	var text: String = ""
	if _near_fire and _step == Step.FINAL and not _fire_used:
		text = "[%s] Descansar" % _key(&"interact", "E")
	elif _near_door:
		text = "[%s] Começar a run" % _key(&"interact", "E") if _door_open else "Termine o tutorial para sair"
	_prompt.text = text
	_prompt.visible = text != ""


# --------------------------------------------------------------------------- banner da Caipora

func _say(text: String) -> void:
	_label.text = "Caipora: " + text


func _build_ui() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 5
	add_child(layer)

	var panel: PanelContainer = PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -205.0
	panel.offset_right = 205.0
	panel.offset_top = -52.0
	panel.offset_bottom = -6.0
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN  # se o texto for maior, o banner cresce para cima
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.09, 0.08, 0.85)
	style.border_color = Color(0.78, 0.95, 0.45)
	style.set_border_width_all(1)
	style.content_margin_left = 6.0
	style.content_margin_right = 6.0
	style.content_margin_top = 3.0
	style.content_margin_bottom = 3.0
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)

	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 1)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(column)

	_counter = _make_label(7, Color(0.65, 0.62, 0.55))
	column.add_child(_counter)
	_label = _make_label(9, Color(1.0, 0.97, 0.85))
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.custom_minimum_size = Vector2(390.0, 0.0)
	column.add_child(_label)

	_prompt = _make_label(9, Color(1.0, 0.95, 0.6))
	_prompt.anchor_left = 0.5
	_prompt.anchor_right = 0.5
	_prompt.anchor_top = 1.0
	_prompt.anchor_bottom = 1.0
	_prompt.offset_left = -150.0
	_prompt.offset_right = 150.0
	_prompt.offset_top = -70.0
	_prompt.offset_bottom = -56.0
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.visible = false
	layer.add_child(_prompt)


func _make_label(size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 2)
	label.add_theme_color_override("font_outline_color", Color(0.04, 0.06, 0.1))
	return label
