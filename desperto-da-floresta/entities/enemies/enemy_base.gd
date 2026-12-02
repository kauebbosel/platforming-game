# entities/enemies/enemy_base.gd
class_name EnemyBase
extends CharacterBody2D
## Base dos inimigos: estado compartilhado e utilidades usadas pelos estados.
## O que muda de um inimigo para outro fica em dois lugares: o EnemyData (números de
## comportamento) e o AttackData do AttackComponent (o golpe). Estrutura exigida da cena
## (nomes exatos): Sprite2D, Health, Hurtbox e StateMachine (EnemyStateMachine) com os
## estados Idle, Chase, Hurt e Dead, mais o que o ataque pedir: AttackComponent (com Hitbox
## filho) para corpo a corpo e/ou RangedAttackComponent para tiro. Ambos são opcionais.
## Para voador: basta marcar EnemyData.flying (o modo de movimento é ajustado em _ready).

const LEAF_SCENE: PackedScene = preload("res://entities/pickups/leaf_pickup.tscn")
## Mostra o número de dano sobre o inimigo atingido (laranja com "!" = golpe potencializado).
const SHOW_DAMAGE_NUMBERS: bool = true
## Quanto o corpo é deslocado à frente (px) e até que profundidade (px) o chão conta como "chão à frente".
const EDGE_PROBE: float = 8.0
const EDGE_DROP: float = 10.0
## Alertado: persegue o Valtair de qualquer distância (a CombatRoom alerta todos 2 s depois da entrada).
var alerted: bool = false
## Proteção do começo da luta: enquanto true o inimigo anda e persegue, mas NÃO ataca (a CombatRoom liga
## e desliga; ver CombatRoom.grace_time).
var attack_locked: bool = false

@export var data: EnemyData
## Marque se a arte original olha para a direita (desmarque se olhar para a esquerda).
@export var art_faces_right: bool = true

@onready var state_machine: EnemyStateMachine = $StateMachine
@onready var health: HealthComponent = $Health
@onready var hurtbox: Hurtbox = $Hurtbox
@onready var attack: AttackComponent = get_node_or_null("AttackComponent") as AttackComponent
@onready var ranged: RangedAttackComponent = get_node_or_null("RangedAttackComponent") as RangedAttackComponent
@onready var sprite: Sprite2D = $Sprite2D

var facing: int = 1
## Tempo restante até poder iniciar outro ataque.
var attack_cooldown_left: float = 0.0
## Último knockback recebido (o estado Hurt aplica).
var last_knockback: Vector2 = Vector2.ZERO

var _target: Node2D


func _ready() -> void:
	assert(data != null, "EnemyBase precisa de um EnemyData atribuído no Inspetor!")
	# A vida vem do EnemyData (uma fonte só); o max_health do Health na cena é ignorado.
	# Voador flutua (sem chão nem gravidade); os demais andam no chão. Uma fonte só: o EnemyData.
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING if data.flying else CharacterBody2D.MOTION_MODE_GROUNDED
	health.max_health = data.max_health
	health.reset()
	hurtbox.hit_received.connect(_on_hit_received)
	health.died.connect(_on_died)
	health.damaged.connect(_show_damage_number)
	state_machine.init(self)


func _physics_process(delta: float) -> void:
	if attack_cooldown_left > 0.0:
		attack_cooldown_left -= delta


## Inimigos de chão não andam no vazio: Chase e Charge usam isto para parar na borda de
## plataformas e fossos em vez de cair. Testa se haveria chão logo à frente (o corpo
## deslocado EDGE_PROBE px). Voadores e quem está no ar não são afetados (sempre true).
func has_ground_ahead(direction: float) -> bool:
	if data.flying or is_zero_approx(direction) or not is_on_floor():
		return true
	var shifted: Transform2D = global_transform.translated(Vector2(signf(direction) * EDGE_PROBE, 0.0))
	return test_move(shifted, Vector2(0.0, EDGE_DROP))


func apply_gravity(delta: float) -> void:
	# Voador vivo flutua; morto, cai como qualquer corpo.
	if data.flying and not is_dead():
		return
	if not is_on_floor():
		velocity.y = move_toward(velocity.y, data.max_fall_speed, data.gravity * delta)


func is_dead() -> bool:
	return health.health <= 0


## O alvo é quem estiver no grupo "player" (o Player entra nele sozinho).
func get_target() -> Node2D:
	if _target == null or not is_instance_valid(_target):
		_target = get_tree().get_first_node_in_group(&"player") as Node2D
	return _target


func is_target_alive() -> bool:
	var target: Node2D = get_target()
	if target == null:
		return false
	return not (target.has_method("is_dead") and target.is_dead())


func can_see_target() -> bool:
	if not is_target_alive():
		return false
	return alerted or global_position.distance_to(get_target().global_position) <= data.detect_range


## Passa a perseguir o Valtair mesmo fora do raio de detecção (ver CombatRoom.aggro_delay).
func alert() -> void:
	alerted = true


func set_facing(dir: int) -> void:
	facing = dir
	sprite.flip_h = (dir < 0) if art_faces_right else (dir > 0)
	# A hitbox não pode virar no meio do golpe.
	if attack != null and not attack.is_attacking():
		attack.set_facing(dir)


func _on_hit_received(_damage: int, _source: Node, knockback: Vector2) -> void:
	# O golpe fatal emite `died` antes deste sinal; não deixa o Hurt sobrescrever o Dead.
	if is_dead():
		return
	# Chefe: só pisca, não perde o ataque em andamento (EnemyData.hurt_interrupts).
	if not data.hurt_interrupts:
		_flash_hit()
		return
	last_knockback = knockback
	state_machine.transition_to("hurt")


## Pisca de vermelho sem mexer no `modulate` (que os estados usam para indicar o ataque).
func _flash_hit() -> void:
	sprite.self_modulate = Color(1.0, 0.4, 0.4)
	create_tween().tween_property(sprite, "self_modulate", Color.WHITE, 0.12)


## Número de dano sobre o inimigo (desligue com SHOW_DAMAGE_NUMBERS = false).
func _show_damage_number(amount: int, source: Node) -> void:
	if not SHOW_DAMAGE_NUMBERS:
		return
	var empowered: bool = source != null and "last_hit_empowered" in source and source.last_hit_empowered
	DamageNumber.spawn(get_parent(), global_position + Vector2(0.0, -30.0), amount, empowered)


func _on_died() -> void:
	get_tree().call_group(&"player", &"on_enemy_killed")  # Maldição do Mapinguari
	_drop_leaves()
	state_machine.transition_to("dead")


## Solta as Folhas. Adiado porque a morte costuma acontecer dentro de um callback de física,
## e não dá para criar corpos de colisão nesse momento.
func _drop_leaves() -> void:
	var count: int = randi_range(data.leaves_min, maxi(data.leaves_min, data.leaves_max))
	for i in count:
		_spawn_leaf.call_deferred(global_position + Vector2(0.0, -12.0))


func _spawn_leaf(at: Vector2) -> void:
	var parent: Node = get_parent()
	if parent == null:
		return
	var leaf: LeafPickup = LEAF_SCENE.instantiate() as LeafPickup
	parent.add_child(leaf)
	leaf.global_position = at
	leaf.pop(Vector2(randf_range(-60.0, 60.0), randf_range(-160.0, -110.0)))


func _on_attack_component_active_started() -> void:
	if has_node("AttackSFX"):
		$AttackSFX.pitch_scale = randf_range(0.9, 1.1)
		$AttackSFX.play(1)

	if has_node("ChargeSFX"):
		$ChargeSFX.play(1)

	if has_node("FireSFX"):
		$FireSFX.stop()


func _on_attack_component_active_ended() -> void:
	if has_node("ChargeSFX"):
		$ChargeSFX.stop()


func _on_attack_component_attack_started() -> void:
	if has_node("FireSFX"):
		$FireSFX.play()
		
func _on_attack_component_attack_finished() -> void:
	if has_node("ChargeSFX"):
		$ChargeSFX.stop()

	if has_node("FireSFX"):
		$FireSFX.stop()
