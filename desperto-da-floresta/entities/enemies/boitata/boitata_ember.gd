# entities/enemies/boitata/boitata_ember.gd
class_name BoitataEmber
extends Node2D
## Brasa do "Incêndio da copa" (GDD 9.5.2). Cai reto até o chão, machuca quem estiver no caminho
## (inclusive em plataformas) e some numa pequena nuvem. A origem é o centro da brasa.

var speed: float = 320.0
var floor_y: float = 310.0

## Chão em chamas: se `burn_time` > 0, ao tocar o chão a brasa deixa uma FireZone.
var burn_time: float = 0.0
var burn_width: float = 24.0
var burn_damage: int = 8

const ART: String = "res://assets/art/boitata/brasa_3f.png"

var _hitbox: Hitbox
var _source: Node
var _sprite: Sprite2D
var _age: float = 0.0


static func spawn(parent: Node, x: float, top_y: float, floor_y: float, fall_speed: float, damage: int, source: Node, burn_for: float = 0.0, burn_wide: float = 24.0, burn_dmg: int = 8) -> BoitataEmber:
	var ember: BoitataEmber = BoitataEmber.new()
	ember.speed = fall_speed
	ember.floor_y = floor_y
	ember.burn_time = burn_for
	ember.burn_width = burn_wide
	ember.burn_damage = burn_dmg
	ember._source = source
	parent.add_child(ember)
	ember.global_position = Vector2(x, top_y)
	ember._hitbox.damage = damage
	ember._hitbox.source = source
	ember._hitbox.activate()
	return ember


func _ready() -> void:
	z_index = 15
	add_to_group(&"hazards")
	var body: Polygon2D = Polygon2D.new()
	body.color = Color(1.0, 0.55, 0.12)
	body.polygon = PackedVector2Array([Vector2(0, -11), Vector2(8, 0), Vector2(0, 11), Vector2(-8, 0)])
	add_child(body)
	var core: Polygon2D = Polygon2D.new()
	core.color = Color(1.0, 0.9, 0.45)
	core.polygon = PackedVector2Array([Vector2(0, -5), Vector2(4, 0), Vector2(0, 5), Vector2(-4, 0)])
	add_child(core)
	if ResourceLoader.exists(ART):  # com arte: o sprite (3 quadros) substitui as formas
		body.visible = false
		core.visible = false
		_sprite = Sprite2D.new()
		_sprite.texture = load(ART)
		_sprite.hframes = 3
		_sprite.scale = Vector2(1.4, 1.4)
		add_child(_sprite)
	_hitbox = Hitbox.new()
	_hitbox.team = &"enemy"
	_hitbox.knockback = Vector2(0.0, -110.0)
	var shape: CollisionShape2D = CollisionShape2D.new()
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = 9.0
	shape.shape = circle
	_hitbox.add_child(shape)
	add_child(_hitbox)


func _physics_process(delta: float) -> void:
	if _sprite != null:
		_age += delta
		_sprite.frame = int(_age * 12.0) % 3
	global_position.y += speed * delta
	if global_position.y >= floor_y - 4.0:
		DeathPuff.spawn(get_parent(), Vector2(global_position.x, floor_y - 6.0), 0.8)
		if burn_time > 0.0:
			FireZone.spawn(get_parent(), Vector2(global_position.x, floor_y), burn_width, burn_time, burn_damage, _source)
		queue_free()


## Sala vencida (ver Hazards): a brasa some.
func disarm() -> void:
	queue_free()
