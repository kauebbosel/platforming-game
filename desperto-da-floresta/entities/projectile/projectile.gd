# entities/projectiles/projectile.gd
class_name Projectile
extends Area2D
## Projétil reto genérico. Quem dispara chama setup() logo após adicioná-lo à cena.
## Some ao acertar uma Hurtbox, ao bater no cenário ou quando o tempo de vida acaba.
## Estrutura da cena: Projectile (Area2D, mask = camada do cenário) com os filhos
## Sprite2D e Hitbox (com CollisionShape2D, configurada como a Hitbox do Player).
## Obs.: acima de ~600 px/s um alvo muito fino pode ser atravessado entre dois frames.

@onready var hitbox: Hitbox = $Hitbox as Hitbox
@onready var sprite: Sprite2D = $Sprite2D

var _velocity: Vector2 = Vector2.ZERO
var _life: float = 1.0
var _anim_time: float = 0.0
var _anim_fps: float = 10.0
var _pierces_one_way: bool = false


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	hitbox.hit_landed.connect(func(_h: Hurtbox) -> void: impact())
	hitbox.activate()


## `direction` não precisa estar normalizado. Horizontal (y = 0) espelha o projétil; mirado
## (diagonal) gira o projétil inteiro. Nos dois casos o knockback da Hitbox acompanha o rumo.
func setup(data: ProjectileData, direction: Vector2, shooter: CharacterBody2D, damage_mult: float = 1.0, speed_mult: float = 1.0) -> void:
	var dir: Vector2 = direction.normalized()
	_velocity = dir * data.speed * speed_mult
	sprite.modulate = data.tint
	if data.texture != null:
		sprite.texture = data.texture
		sprite.hframes = maxi(1, data.hframes)
		sprite.scale = Vector2.ONE * data.sprite_scale
		sprite.offset = data.sprite_offset
		_anim_fps = data.fps
	_life = data.lifetime
	hitbox.damage = roundi(data.damage * damage_mult)
	hitbox.team = data.team
	hitbox.knockback = data.knockback
	hitbox.source = shooter  # a Hitbox usa isso para não acertar quem atirou
	_pierces_one_way = data.pierces_one_way
	if is_zero_approx(dir.y):
		scale.x = signf(dir.x)  # espelha o projétil inteiro (sprite, formas e knockback)
	else:
		rotation = dir.angle()


func _physics_process(delta: float) -> void:
	global_position += _velocity * delta
	if sprite.hframes > 1:
		_anim_time += delta
		sprite.frame = int(_anim_time * _anim_fps) % sprite.hframes
	_life -= delta
	if _life <= 0.0:
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if _pierces_one_way and _is_one_way(body):
		return
	impact()


## Plataforma fina: algum CollisionShape2D filho dela é one-way.
func _is_one_way(body: Node) -> bool:
	for child in body.get_children():
		var shape: CollisionShape2D = child as CollisionShape2D
		if shape != null and shape.one_way_collision:
			return true
	return false
	
var _impacted: bool = false

func impact() -> void:
	if _impacted:
		return

	_impacted = true

	var sfx = $ImpactSFX
	sfx.reparent(get_tree().current_scene)
	sfx.pitch_scale = randf_range(0.9, 1.1)
	sfx.finished.connect(sfx.queue_free)
	sfx.play(0.2)

	queue_free()
