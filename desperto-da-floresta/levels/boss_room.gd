# levels/boss_room.gd
class_name BossRoom
extends Node2D
## Sala do chefe do meio (Curupira, GDD 7.2 e 9.4). Fluxo:
##   1. Ao entrar: diálogo "antes do combate" (jogo pausado), depois o chefe luta.
##   2. Se o Valtair morre: diálogo "após a derrota" e segue o fluxo normal de morte.
##   3. Se o chefe morre: diálogo "após a vitória", +Folhas, a Benção do Curupira (sempre) e
##      3 relíquias para ESCOLHER UMA (ao pegar uma, as outras somem). A porta libera a saída.
## Como a CombatRoom, não conhece o mapa: avisa pelo EventBus (room_exit_requested).

signal cleared

const PEDESTAL_SCENE: PackedScene = preload("res://entities/pickups/relic_pedestal.tscn")
## Recompensa fixa de quem derrota o Curupira (GDD 12.4). Não está no RelicPool de propósito.
const BLESSING: RelicData = preload("res://relics/bencao_do_curupira.tres")

@export var boss_scene: PackedScene
@export var boss_name: String = "Curupira"
## Folhas de bônus ao derrotar o chefe (GDD 12.1: 50).
@export var clear_bonus_leaves: int = 50
@export var relic_pool: RelicPool = preload("res://relics/relic_pool.tres")
@export var choice_count: int = 3
## Onde fica o primeiro pedestal, relativo à porta; os outros seguem para a direita.
@export var choice_offset: Vector2 = Vector2(-190.0, 22.0)
@export var choice_spacing: float = 56.0
## Pausa entre o último golpe e o diálogo da vitória.
@export var victory_delay: float = 1.0
## Pausa antes de o chefe começar a atacar.
@export var boss_start_delay: float = 1.2
## Segundos, depois da vitória, em que os pedestais e a porta ainda não aceitam o [E].
## Protege quem estava apertando [E] para pular o diálogo de pegar/sair sem querer.
@export var reward_arm_delay: float = 1.2

@export_group("Alinhamento por Quadrante (0.0 a 1.0)")
## Posição normalizada (u, v) da barra do chefe na tela:
## u: 0.0 = esquerda, 0.5 = centro, 1.0 = direita | v: 0.0 = topo, 0.5 = meio, 1.0 = base.
@export var bar_quadrant_uv: Vector2 = Vector2(0.5, 0.92)
## Largura estimada da BossBar para centralizar horizontalmente no ponto u.
@export var bar_estimated_width: float = 242.0
## Se marcado, aplica âncoras normalizadas (bg_anchor_min..bg_anchor_max) ao nó Background/Image.
@export var override_background_quadrant: bool = false
@export var bg_anchor_min: Vector2 = Vector2(0.0, 0.0)
@export var bg_anchor_max: Vector2 = Vector2(1.0, 1.0)
## Se marcado, posiciona o Curupira pelo quadrante da arena (640x310) em vez do marcador BossSpawn.
@export var use_spawn_quadrant: bool = false
@export var spawn_quadrant_uv: Vector2 = Vector2(0.75, 1.0)
@export var arena_size: Vector2 = Vector2(640.0, 310.0)

@onready var _spawn: Marker2D = $BossSpawn
@onready var _exit: Area2D = $ExitDoor
@onready var _message: Label = $Overlay/Message

var _boss: EnemyBase
var _bar: BossBar
var _is_cleared: bool = false
var _defeat_shown: bool = false
var _player_at_exit: bool = false
var _exit_requested: bool = false
var _exit_warned: bool = false
var _reward_ready_ms: int = 0


func _ready() -> void:
	_exit.visible = false
	_exit.monitoring = false
	_exit.body_entered.connect(_on_exit_body_entered)
	_exit.body_exited.connect(_on_exit_body_exited)
	_message.visible = false
	EventBus.player_died.connect(_on_player_died)
	if override_background_quadrant:
		_apply_background_quadrant()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_on_viewport_resized)
	_spawn_boss()
	await DialogueBox.play(self, Dialogues.CURUPIRA_ANTES)

	MusicManager.play_music(preload("res://soundtrack/Curupira.mp3"))

func is_cleared() -> bool:
	return _is_cleared


func boss() -> EnemyBase:
	return _boss


func _spawn_boss() -> void:
	assert(boss_scene != null, "BossRoom precisa de uma Boss Scene no Inspetor!")
	_boss = boss_scene.instantiate() as EnemyBase
	if use_spawn_quadrant:
		_boss.position = Vector2(
			arena_size.x * clampf(spawn_quadrant_uv.x, 0.0, 1.0),
			arena_size.y * clampf(spawn_quadrant_uv.y, 0.0, 1.0)
		)
	else:
		_boss.position = _spawn.position
	add_child(_boss)
	_boss.attack_cooldown_left = boss_start_delay
	_boss.health.died.connect(_on_boss_died)
	_bar = BossBar.new()
	add_child(_bar)
	_bar.setup(boss_name, _boss.health)
	_update_boss_bar_position()


func _on_viewport_resized() -> void:
	if override_background_quadrant:
		_apply_background_quadrant()
	_update_boss_bar_position()


func _apply_background_quadrant() -> void:
	var bg_image: Control = get_node_or_null("Background/Image") as Control
	if bg_image == null:
		return
	bg_image.anchor_left = clampf(bg_anchor_min.x, 0.0, 1.0)
	bg_image.anchor_top = clampf(bg_anchor_min.y, 0.0, 1.0)
	bg_image.anchor_right = clampf(bg_anchor_max.x, 0.0, 1.0)
	bg_image.anchor_bottom = clampf(bg_anchor_max.y, 0.0, 1.0)
	bg_image.offset_left = 0.0
	bg_image.offset_top = 0.0
	bg_image.offset_right = 0.0
	bg_image.offset_bottom = 0.0


## Calcula a posição da BossBar via quadrante normalizado (u, v) proporcional à resolução atual.
func _update_boss_bar_position() -> void:
	if _bar == null or not is_instance_valid(_bar):
		return
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(480.0, 270.0)
	var u: float = clampf(bar_quadrant_uv.x, 0.0, 1.0)
	var v: float = clampf(bar_quadrant_uv.y, 0.0, 1.0)
	var bar_x: float = clampf(vp.x * u - bar_estimated_width * 0.5, 8.0, maxf(8.0, vp.x - bar_estimated_width - 8.0))
	var bar_y: float = clampf(vp.y * v, 8.0, maxf(8.0, vp.y - 22.0))
	_bar.move_bar_to(bar_x, bar_y)


func _on_player_died() -> void:
	if _defeat_shown or _is_cleared:
		return
	_defeat_shown = true
	# O Valtair morreu: o diálogo toca com o jogo pausado e depois a morte segue o fluxo normal.
	await DialogueBox.play(self, Dialogues.CURUPIRA_DERROTA)


func _on_boss_died() -> void:
	if _is_cleared:
		return
	_is_cleared = true
	Hazards.disarm_all(self)  # nada interrompe a escolha da relíquia
	await get_tree().create_timer(victory_delay).timeout
	await DialogueBox.play(self, Dialogues.CURUPIRA_VITORIA)
	_give_rewards()


func _give_rewards() -> void:
	var player: Player = get_tree().get_first_node_in_group(&"player") as Player
	if player != null:
		player.grant_relic(BLESSING)
	if clear_bonus_leaves > 0:
		EventBus.leaves_gained.emit(clear_bonus_leaves)
	_reward_ready_ms = Time.get_ticks_msec() + int(reward_arm_delay * 1000.0)
	var spawned: int = _spawn_relic_choices()
	if _bar != null:
		_bar.queue_free()
		_bar = null

	var key: String = InputHint.key_name(&"interact")
	_message.text = "Curupira derrotado!  +%d Folhas  e a Benção do Curupira" % clear_bonus_leaves
	if spawned > 0:
		_message.text += "\nEscolha UMA relíquia: [%s] sobre ela para pegar" % key
	_message.text += "\n[%s] na porta para sair" % key
	_message.visible = true

	_exit.visible = true
	_exit.set_deferred("monitoring", true)
	get_tree().create_timer(0.6).timeout.connect(_attract_leaves)
	cleared.emit()


## Cria os pedestais com relíquias que o Valtair ainda não tem. Ao pegar uma, as outras somem.
func _spawn_relic_choices() -> int:
	if relic_pool == null:
		return 0
	var options: Array[RelicData] = relic_pool.available(RunState.relics)
	options.shuffle()
	var count: int = mini(choice_count, options.size())
	var pedestals: Array[RelicPedestal] = []
	for i in count:
		var pedestal: RelicPedestal = PEDESTAL_SCENE.instantiate() as RelicPedestal
		pedestal.relic = options[i]
		pedestal.arm_delay = reward_arm_delay
		add_child(pedestal)
		pedestal.global_position = _exit.global_position + choice_offset + Vector2(choice_spacing * i, 0.0)
		pedestals.append(pedestal)
	for pedestal in pedestals:
		pedestal.taken.connect(func(_relic: RelicData) -> void:
			for other in pedestals:
				if other != pedestal and is_instance_valid(other):
					other.queue_free()
		)
	return count


## Enquanto um pedestal mostra nome e descrição, esconde a mensagem do alto da tela para os dois
## textos não ficarem um em cima do outro (ela volta quando o Valtair se afasta).
func _process(_delta: float) -> void:
	if _is_cleared:
		_message.visible = not RelicPedestal.any_focused(get_tree())


func _unhandled_input(event: InputEvent) -> void:
	if not (_is_cleared and _exit.visible and _player_at_exit and not _exit_requested):
		return
	if not event.is_action_pressed(&"interact"):
		return
	# Logo depois da vitória o [E] ainda é do diálogo: não deixa sair por engano.
	if Time.get_ticks_msec() < _reward_ready_ms:
		return
	# Sair sem escolher uma relíquia perde a recompensa: pede para confirmar uma vez.
	if not _exit_warned and not get_tree().get_nodes_in_group(&"relic_pedestals").is_empty():
		_exit_warned = true
		_message.text = "Você ainda não escolheu uma relíquia!\n[%s] de novo na porta para sair assim mesmo" % InputHint.key_name(&"interact")
		return
	_exit_requested = true
	EventBus.room_exit_requested.emit()


func _attract_leaves() -> void:
	get_tree().call_group(&"leaf_pickups", &"attract")


func _on_exit_body_entered(body: Node2D) -> void:
	if body.is_in_group(&"player"):
		_player_at_exit = true


func _on_exit_body_exited(body: Node2D) -> void:
	if body.is_in_group(&"player"):
		_player_at_exit = false
