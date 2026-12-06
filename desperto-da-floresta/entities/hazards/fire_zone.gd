# entities/hazards/fire_zone.gd
class_name FireZone
extends Node2D
## Chão em chamas: uma poça de fogo que fica um tempo e queima quem estiver nela. É o que as brasas
## do Boitatá deixam ao tocar o chão (ver BoitataEmber). A ORIGEM é o centro da BASE da poça.
## Sem arte: chamas de Polygon2D. O dano vem em pulsos a cada `tick` s (a Hurtbox do Valtair ainda
## tem a invulnerabilidade dela) e a chama pisca no fim, avisando que vai apagar.
## É baixa (HEIGHT) de propósito: dá para pular por cima.

const HEIGHT: float = 14.0
const FLICKER_TIME: float = 0.7
const ART: String = "res://assets/art/boitata/chao_em_chamas_4f.png"

var width: float = 24.0
var lifetime: float = 3.0
var damage: int = 8
var tick: float = 0.7
## Quem causou (para a Escama do Boitatá reduzir o dano de fogo).
var source: Node

var _hitbox: Hitbox
var _sprite: Sprite2D
var _age: float = 0.0
var _tick_left: float = 0.0


static func spawn(parent: Node, at: Vector2, zone_width: float, zone_lifetime: float, zone_damage: int, zone_source: Node) -> FireZone:
	var zone: FireZone = FireZone.new()
	zone.width = zone_width
	zone.lifetime = zone_lifetime
	zone.damage = zone_damage
	zone.source = zone_source
	parent.add_child(zone)
	zone.global_position = at
	return zone


func _ready() -> void:
	z_index = 9
	add_to_group(&"fire_zones")
	add_to_group(&"hazards")
	if ResourceLoader.exists(ART):
		# Com arte: poça de fogo (4 quadros), achatada para ficar baixa como a hitbox.
		_sprite = Sprite2D.new()
		_sprite.texture = load(ART)
		_sprite.hframes = 4
		_sprite.scale = Vector2(maxf(width / 40.0 * 1.15, 0.5), 0.55)
		_sprite.position = Vector2(0.0, -8.0)
		add_child(_sprite)
	else:
		# Chamas: triângulos lado a lado, alternando duas cores.
		var x: float = -width / 2.0
		var index: int = 0
		while x < width / 2.0 - 0.5:
			var right: float = minf(x + 8.0, width / 2.0)
			var flame: Polygon2D = Polygon2D.new()
			flame.color = Color(1.0, 0.5, 0.1, 0.9) if index % 2 == 0 else Color(1.0, 0.8, 0.3, 0.9)
			flame.polygon = PackedVector2Array([Vector2(x, 0.0), Vector2((x + right) / 2.0, -HEIGHT), Vector2(right, 0.0)])
			add_child(flame)
			x += 8.0
			index += 1
	_hitbox = Hitbox.new()
	_hitbox.team = &"enemy"
	_hitbox.damage = damage
	_hitbox.source = source
	_hitbox.knockback = Vector2(0.0, -70.0)
	var shape: CollisionShape2D = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = Vector2(width, HEIGHT)
	shape.shape = rect
	shape.position = Vector2(0.0, -HEIGHT / 2.0)
	_hitbox.add_child(shape)
	add_child(_hitbox)
	_hitbox.activate()
	_tick_left = tick


func _physics_process(delta: float) -> void:
	_age += delta
	if _sprite != null:
		_sprite.frame = int(_age * 10.0) % 4
	if _age >= lifetime:
		queue_free()
		return
	_tick_left -= delta
	if _tick_left <= 0.0:
		_tick_left = tick
		_hitbox.activate()  # limpa a lista de acertos: quem continua dentro leva de novo
	if lifetime - _age < FLICKER_TIME:
		visible = int(_age * 16.0) % 2 == 0


## Apaga na hora (o chefe morreu).
func extinguish() -> void:
	queue_free()


## Sala vencida (ver Hazards): a poça some.
func disarm() -> void:
	extinguish()
