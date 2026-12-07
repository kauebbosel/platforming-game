# entities/hazards/spikes.gd
class_name Spikes
extends Area2D
## Faixa de espinhos (GDD 10.1, nó Parkour). A ORIGEM é o centro da BASE; os espinhos apontam
## para cima. Encostar causa `damage` e avisa `player_touched`; quem monta a sala (ParkourRoom)
## então devolve o Valtair ao último ponto seguro, para ele não ficar preso nos espinhos.

signal player_touched(player: Node2D)

@export var width: float = 40.0
@export var damage: int = 15
## Combate (RoomModifier): os espinhos também machucam os inimigos de chão. No Parkour fica falso.
@export var hurts_enemies: bool = false
## Dano que os inimigos levam (menor que o do Valtair: eles andam reto até ele, então é o jeito
## de atraí-los, não de matá-los sozinho).
@export var enemy_damage: int = 5
## Intervalo entre danos em quem continua em cima dos espinhos.
@export var enemy_tick: float = 0.8
## Combate: depois do dano, empurra o Valtair para cima para ele sair dos espinhos (no Parkour
## quem faz isso é a sala, que o teleporta para o ponto seguro).
@export var launch_player: bool = false

const LAUNCH_SPEED: float = -190.0

## Inimigo -> instante (s) em que pode levar dano de novo.
var _enemy_next_hit: Dictionary = {}

## Altura da área que machuca (px). A arte tem 12; os 2 de cima são só a ponta dos espinhos.
const HEIGHT: float = 10.0
const TEXTURE: Texture2D = preload("res://assets/art/props/espinhos.png")
## A faixa de espinhos ocupa as linhas 61 a 72 do PNG (128 de largura, emenda sem corte ao repetir).
const STRIP_Y: float = 61.0
const STRIP_HEIGHT: float = 12.0


func _ready() -> void:
	collision_layer = 64
	collision_mask = 2 | (4 if hurts_enemies else 0)  # 2 = Valtair, 4 = inimigos
	add_to_group(&"hazards")
	body_entered.connect(_on_body_entered)
	set_physics_process(hurts_enemies)

	var shape: CollisionShape2D = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = Vector2(width, HEIGHT)
	shape.shape = rect
	shape.position = Vector2(0.0, -HEIGHT / 2.0)
	add_child(shape)

	# A faixa se repete na horizontal até cobrir `width`; a base fica na origem.
	var strip: Sprite2D = Sprite2D.new()
	strip.texture = TEXTURE
	strip.centered = false
	strip.region_enabled = true
	strip.region_rect = Rect2(0.0, STRIP_Y, width, STRIP_HEIGHT)
	strip.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	strip.position = Vector2(-width / 2.0, -STRIP_HEIGHT)
	add_child(strip)


## O ponto (global) está em cima ou muito perto destes espinhos? (para não salvar o "ponto seguro" ali)
func is_near(point: Vector2, margin: float = 24.0) -> bool:
	# No espaço local da faixa, para valer também quando ela está girada (espinhos nas paredes).
	var local: Vector2 = to_local(point)
	return absf(local.x) <= width / 2.0 + margin and absf(local.y) <= 40.0


func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group(&"player"):
		return
	var hurtbox: Hurtbox = body.get_node_or_null("Hurtbox") as Hurtbox
	if hurtbox != null:
		hurtbox.receive_hit(damage, self, Vector2.ZERO)
	player_touched.emit(body)
	# Combate: não há sala para teleportar o Valtair, então o empurrão o tira dos espinhos.
	var player_body: CharacterBody2D = body as CharacterBody2D
	if launch_player and player_body != null:
		player_body.velocity.y = minf(player_body.velocity.y, LAUNCH_SPEED)


## Inimigos de chão em cima dos espinhos levam dano a cada `enemy_tick` segundos (só com hurts_enemies).
func _physics_process(_delta: float) -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	for body in get_overlapping_bodies():
		var enemy: EnemyBase = body as EnemyBase
		if enemy == null or enemy.is_dead():
			continue
		if now < float(_enemy_next_hit.get(enemy, 0.0)):
			continue
		_enemy_next_hit[enemy] = now + enemy_tick
		# Dano direto na vida, sem passar pela Hurtbox: não dispara o estado Hurt, então o inimigo
		# não é interrompido nem empurrado (a Mula atravessa os espinhos em vez de ficar presa).
		enemy.health.take_damage(enemy_damage, self)
		enemy._flash_hit()
	# Esquece inimigos que já saíram da cena.
	for key in _enemy_next_hit.keys():
		if not is_instance_valid(key):
			_enemy_next_hit.erase(key)


## Desarma: ninguém mais é machucado (a sala foi limpa) e os espinhos ficam esmaecidos.
func disarm() -> void:
	set_deferred("monitoring", false)
	set_physics_process(false)
	modulate.a = 0.3
