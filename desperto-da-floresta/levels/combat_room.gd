# levels/combat_room.gd
class_name CombatRoom
extends Node2D
## Sala de combate: nasce com um inimigo em cada ponto de "Spawns" (EnemySpawn, que escolhe
## o tipo de inimigo; ou um Marker2D simples, que usa o padrão da sala) e, quando todos
## morrem, libera a porta de saída. Não conhece o mapa nem o RunState: só avisa pelo
## EventBus (room_exit_requested) e o SceneManager decide para onde ir.

signal cleared

## Inimigo padrão: nasce nos pontos que não escolhem o próprio (ex.: corpo_seco.tscn).
## Pode ficar vazio se todo ponto de nascimento for um EnemySpawn com inimigo definido.
@export var enemy_scene: PackedScene
## Folhas que a sala dá de bônus ao ser limpa (além das que os inimigos soltam).
@export var clear_bonus_leaves: int = 10
## Ao limpar a sala, aparecem `reward_choices` relíquias sobre pedestais perto da porta e o
## jogador leva UMA (as outras somem). As raras só na loja e no Curupira.
@export var give_relic_reward: bool = true
@export var reward_choices: int = 2
## Distância entre os pedestais da escolha.
@export var reward_spacing: float = 56.0
@export var relic_pool: RelicPool = preload("res://relics/relic_pool.tres")
@export var reward_rarities: Array[RelicData.Rarity] = [RelicData.Rarity.COMMON, RelicData.Rarity.UNCOMMON]
## Onde o CENTRO do grupo de pedestais fica, relativo à porta de saída.
@export var reward_offset: Vector2 = Vector2(-80.0, 22.0)
## Sala de Elite (nó "Elite" do mapa): UM dos inimigos nasce reforçado e com um afixo (ver
## EnemyAffix). A recompensa é maior e a escolha de relíquia vem de raridades melhores.
@export var elite_bonus_leaves: int = 25
@export var elite_choices: int = 2
@export var elite_rarities: Array[RelicData.Rarity] = [RelicData.Rarity.UNCOMMON, RelicData.Rarity.RARE]
## Quanto tempo o aviso do elite fica na tela ao entrar (s).
@export var elite_banner_time: float = 4.0
## Ambiente da sala (ver RoomModifier). Dentro de uma run quem decide é o mapa
## (RunState.room_modifier); fora dela (sala aberta com F6) vale este valor.
@export var modifier: RoomModifier.Id = RoomModifier.Id.NONE
## Limites da arena em coordenadas do mundo (o ambiente se posiciona por eles).
@export var arena_left: float = 0.0
@export var arena_right: float = 640.0
@export var floor_y: float = 310.0
## Quanto tempo o aviso do ambiente fica na tela ao entrar (s).
@export var env_banner_time: float = 3.0
## O mapa pode sortear um ambiente aleatório (RoomModifier) para esta sala? Falso nas salas
## com hazards desenhados à mão. Um `modifier` definido na própria cena vale sempre.
@export var allow_modifier: bool = true
## Levas (EnemySpawn.wave): a leva seguinte vem quando os vivos (contando quem ainda vai
## nascer) caem a este número ou menos.
@export var wave_trigger_alive: int = 0
## Aviso no chão antes de um inimigo de leva/atraso nascer (s).
@export var spawn_warning: float = 0.6
## Depois destes segundos na sala TODOS os inimigos passam a perseguir o Valtair, mesmo fora do
## raio de detecção (ninguém fica esquecido num canto). Quem nasce depois (levas) já nasce
## alertado. 0 = desligado (vale só o raio de detecção de cada um).
@export var aggro_delay: float = 2.0
## Proteção do começo da luta: os inimigos se aproximam, mas NÃO atacam, para o jogador se
## preparar. Dura `grace_time` s ou, se vier antes, `grace_after_move` s depois de o Valtair se
## mexer. Quem já entra andando ainda ganha `grace_after_move`. 0 = sem proteção.
@export var grace_time: float = 1.5
@export var grace_after_move: float = 0.5
## Quanto o Valtair precisa se afastar de onde começou para contar como "se mexeu" (px).
const GRACE_MOVE_DISTANCE: float = 4.0

@onready var _spawns: Node = $Spawns
@onready var _exit: Area2D = $ExitDoor
@onready var _message: Label = $Overlay/Message

var _alive: int = 0
## Pontos de nascimento que esperam leva ou atraso, e quantos já estão agendados.
var _pending: Array[EnemySpawn] = []
var _scheduled: int = 0
var _alerted: bool = false
var _grace_active: bool = false
var _grace_elapsed: float = 0.0
var _grace_moved_at: float = -1.0
var _grace_start_set: bool = false
var _grace_start_pos: Vector2 = Vector2.ZERO
var _is_cleared: bool = false
var _player_at_exit: bool = false
var _exit_requested: bool = false
## Inimigos que nasceram (para escolher quem vira elite).
var _enemies: Array[EnemyBase] = []
## Afixo do elite desta sala (-1 = sala comum). O mapa decide, via RunState.
var _elite_affix: int = -1
var _elite_name: String = ""


func _ready() -> void:
	_grace_active = grace_time > 0.0  # liga antes de os inimigos nascerem: nascem travados
	MusicManager.play_music(preload("res://soundtrack/Floresta.mp3"))
	_exit.visible = false
	_exit.monitoring = false
	_exit.body_entered.connect(_on_exit_body_entered)
	_exit.body_exited.connect(_on_exit_body_exited)
	_message.visible = false

	for marker in _spawns.get_children():
		if not marker is Marker2D:
			continue
		var spawn: EnemySpawn = marker as EnemySpawn
		if spawn != null and (spawn.wave > 0 or spawn.delay > 0.0):
			_pending.append(spawn)
		else:
			_spawn_at(marker as Marker2D)
	if _alive == 0 and _pending.is_empty():
		_clear()
	elif EnemyAffix.is_valid(RunState.elite_affix):
		_make_elite(RunState.elite_affix, RunState.elite_slot)  # sala de Elite
	if _alive > 0 or not _pending.is_empty():
		_apply_environment()
		if aggro_delay > 0.0:
			get_tree().create_timer(aggro_delay).timeout.connect(_alert_all)


## Conta a proteção do começo: acaba em `grace_time` s, ou `grace_after_move` s depois de o
## Valtair se mexer (o que vier primeiro). Se ele já entra andando, o movimento conta desde o início.
func _update_grace(delta: float) -> void:
	_grace_elapsed += delta
	var player: Node2D = get_tree().get_first_node_in_group(&"player") as Node2D
	if player != null:
		if not _grace_start_set:
			_grace_start_set = true
			_grace_start_pos = player.global_position
		if _grace_moved_at < 0.0:
			var body: CharacterBody2D = player as CharacterBody2D
			var walking: bool = body != null and absf(body.velocity.x) > 10.0
			if walking or player.global_position.distance_to(_grace_start_pos) > GRACE_MOVE_DISTANCE:
				_grace_moved_at = _grace_elapsed
	var moved_long_enough: bool = _grace_moved_at >= 0.0 and _grace_elapsed - _grace_moved_at >= grace_after_move
	if _grace_elapsed >= grace_time or moved_long_enough:
		_end_grace()


func _end_grace() -> void:
	_grace_active = false
	for enemy in _enemies:
		if is_instance_valid(enemy):
			enemy.attack_locked = false


## Alerta todos os inimigos vivos (e os que ainda vão nascer).
func _alert_all() -> void:
	_alerted = true
	for enemy in _enemies:
		if is_instance_valid(enemy) and not enemy.is_dead():
			enemy.alert()


## Enquanto um pedestal mostra nome e descrição, esconde a mensagem do alto da tela para os dois
## textos não ficarem um em cima do outro (ela volta quando o Valtair se afasta).
func _process(_delta: float) -> void:
	if _is_cleared:
		_message.visible = not RelicPedestal.any_focused(get_tree())


func _physics_process(delta: float) -> void:
	if _grace_active:
		_update_grace(delta)
	if _pending.is_empty() or _is_cleared:
		return
	var next_wave: int = 1000000
	for spawn in _pending:
		if spawn.wave > 0:
			next_wave = mini(next_wave, spawn.wave)
	var player: Node2D = get_tree().get_first_node_in_group(&"player") as Node2D
	for spawn in _pending.duplicate():
		var release: bool = spawn.wave <= 0  # leva 0 só com atraso: agenda já
		if not release and spawn.trigger_x >= 0.0 and player != null and player.global_position.x >= spawn.trigger_x:
			release = true
		if not release and spawn.wave == next_wave and _alive + _scheduled <= wave_trigger_alive:
			release = true
		if release:
			_pending.erase(spawn)
			_schedule(spawn)


func alive_enemies() -> int:
	return _alive


func is_cleared() -> bool:
	return _is_cleared


## O ponto escolhe o inimigo (EnemySpawn); sem escolha, vale o padrão da sala.
func _spawn_at(marker: Marker2D) -> void:
	var scene: PackedScene = enemy_scene
	if marker is EnemySpawn and (marker as EnemySpawn).enemy_scene != null:
		scene = (marker as EnemySpawn).enemy_scene
	if scene == null:
		push_warning("CombatRoom: o ponto '%s' não tem inimigo (defina Enemy Scene nele ou na sala)." % marker.name)
		return
	_spawn_enemy(scene, to_local(marker.global_position))


func _spawn_enemy(scene: PackedScene, at: Vector2) -> void:
	var enemy: EnemyBase = scene.instantiate() as EnemyBase
	enemy.position = at
	add_child(enemy)
	_enemies.append(enemy)
	enemy.health.died.connect(_on_enemy_died)
	_alive += 1
	if _alerted:
		enemy.alert()
	enemy.attack_locked = _grace_active


func _on_enemy_died() -> void:
	_alive -= 1
	_check_clear()


## A sala só é limpa quando não há vivo, nem agendado, nem leva por vir.
func _check_clear() -> void:
	if not _is_cleared and _alive <= 0 and _scheduled <= 0 and _pending.is_empty():
		_clear()


## Atraso -> aviso no chão -> nascimento. As funções são ligadas por bind (e não por await)
## para nada rodar depois que a sala sair da cena.
func _schedule(spawn: EnemySpawn) -> void:
	_scheduled += 1
	get_tree().create_timer(maxf(spawn.delay, 0.0)).timeout.connect(_begin_spawn.bind(spawn))


func _begin_spawn(spawn: EnemySpawn) -> void:
	_telegraph(to_local(spawn.global_position))
	get_tree().create_timer(spawn_warning).timeout.connect(_finish_spawn.bind(spawn))


func _finish_spawn(spawn: EnemySpawn) -> void:
	_scheduled -= 1
	DeathPuff.spawn(self, spawn.global_position, 0.8)
	_spawn_at(spawn)


## Marca pulsante onde um inimigo vai nascer.
func _telegraph(at: Vector2) -> void:
	var mark: Polygon2D = Polygon2D.new()
	mark.color = Color(1.0, 0.6, 0.2, 0.7)
	mark.polygon = PackedVector2Array([Vector2(-10.0, -15.0), Vector2(10.0, -15.0), Vector2(10.0, 15.0), Vector2(-10.0, 15.0)])
	mark.position = at
	mark.z_index = 10
	add_child(mark)
	var tween: Tween = mark.create_tween()
	tween.set_loops(maxi(1, int(spawn_warning / 0.2)))
	tween.tween_property(mark, "modulate:a", 0.15, 0.1)
	tween.tween_property(mark, "modulate:a", 1.0, 0.1)
	get_tree().create_timer(spawn_warning).timeout.connect(mark.queue_free)


func _clear() -> void:
	_is_cleared = true
	_exit.visible = true
	_exit.set_deferred("monitoring", true)
	var key: String = InputHint.key_name(&"interact")
	var player: Player = get_tree().get_first_node_in_group(&"player") as Player
	var is_elite: bool = _elite_affix >= 0
	var base_bonus: int = elite_bonus_leaves if is_elite else clear_bonus_leaves
	var title: String = "Elite derrotado!" if is_elite else "Sala limpa!"
	var bonus: int = base_bonus
	if player != null:
		bonus = roundi(base_bonus * player.stats.leaf_bonus_mult)  # Amuleto de Madeira
		player.on_room_cleared()  # Flor da Vitória-Régia
	if bonus > 0:
		EventBus.leaves_gained.emit(bonus)
		_message.text = "%s  +%d Folhas  [%s] na porta para sair" % [title, bonus, key]
	else:
		_message.text = "%s  [%s] na porta para sair" % [title, key]
	# As Folhas que ficaram no chão vão até o Valtair (dá um instante para as últimas caírem).
	get_tree().create_timer(0.6).timeout.connect(_attract_leaves)
	var offered: int = _spawn_relic_reward()
	if offered > 1:
		_message.text += "\nEscolha 1 de %d relíquias: [%s] sobre a que quiser (as outras somem)" % [offered, key]
	elif offered == 1:
		_message.text += "\nUma relíquia apareceu: [%s] sobre ela para pegar" % key
	_message.visible = true
	# Hazards de cena (espinhos) ficam inofensivos com a sala limpa.
	for hazard in get_tree().get_nodes_in_group(&"hazards"):
		if is_ancestor_of(hazard) and hazard.has_method("disarm"):
			hazard.call("disarm")
	cleared.emit()


func _unhandled_input(event: InputEvent) -> void:
	if _is_cleared and _player_at_exit and not _exit_requested and event.is_action_pressed(&"interact"):
		_exit_requested = true
		EventBus.room_exit_requested.emit()


## Cria os pedestais da escolha (relíquias que o jogador ainda não tem). Retorna quantos criou.
func _spawn_relic_reward() -> int:
	if not give_relic_reward:
		return 0
	var anchor: Vector2 = _exit.global_position + reward_offset
	var is_elite: bool = _elite_affix >= 0
	var choices: int = elite_choices if is_elite else reward_choices
	var rarities: Array = elite_rarities if is_elite else reward_rarities
	return RelicDraft.spawn(self, relic_pool, rarities, choices, anchor, reward_spacing).size()


## Sala de Elite: entre os inimigos que nasceram, escolhe quem vira elite (só os que têm
## EnemyData.can_be_elite; se nenhum tiver, vale qualquer um) e aplica o afixo. O `slot` vem do
## mapa e desempata de forma reproduzível (mesma semente = mesmo elite).
func _make_elite(affix: int, slot: int) -> void:
	var eligible: Array[EnemyBase] = []
	for enemy in _enemies:
		if enemy.data != null and enemy.data.can_be_elite:
			eligible.append(enemy)
	if eligible.is_empty():
		eligible = _enemies.duplicate()
	if eligible.is_empty():
		return
	var elite: EnemyBase = eligible[slot % eligible.size()]
	EnemyAffix.apply(elite, affix)
	_elite_affix = affix
	_elite_name = elite.scene_file_path.get_file().get_basename().capitalize()  # "corpo_seco" -> "Corpo Seco"
	if _elite_name.is_empty():
		_elite_name = String(elite.name)
	_show_elite_banner()


## Aviso ao entrar numa sala de Elite: nome do inimigo + afixo e o que ele faz.
func _show_elite_banner() -> void:
	_message.text = "ELITE: %s %s\n%s" % [_elite_name, EnemyAffix.name_of(_elite_affix), EnemyAffix.description_of(_elite_affix)]
	_message.visible = true
	get_tree().create_timer(elite_banner_time).timeout.connect(_hide_elite_banner)


## Ambiente da sala: espinhos, brasas... (ver RoomModifier). O aviso do elite tem prioridade.
func _apply_environment() -> void:
	var env_id: int = int(modifier)  # definido na própria cena: vale sempre
	if env_id == RoomModifier.Id.NONE and allow_modifier and RunState.run_active:
		env_id = RunState.room_modifier  # sorteado pelo mapa
	if not RoomModifier.is_valid(env_id):
		return
	RoomModifier.apply(self, env_id, arena_left, arena_right, floor_y)
	if _elite_affix < 0:
		_show_env_banner(env_id)


func _show_env_banner(env_id: int) -> void:
	_message.text = "AMBIENTE: %s\n%s" % [RoomModifier.name_of(env_id), RoomModifier.description_of(env_id)]
	_message.visible = true
	get_tree().create_timer(env_banner_time).timeout.connect(_hide_elite_banner)  # some se a sala ainda não foi limpa


func _hide_elite_banner() -> void:
	if not _is_cleared:
		_message.visible = false


func _attract_leaves() -> void:
	get_tree().call_group(&"leaf_pickups", &"attract")


func _on_exit_body_entered(body: Node2D) -> void:
	if body.is_in_group(&"player"):
		_player_at_exit = true


func _on_exit_body_exited(body: Node2D) -> void:
	if body.is_in_group(&"player"):
		_player_at_exit = false
