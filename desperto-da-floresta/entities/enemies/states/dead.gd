# entities/enemies/states/dead.gd
extends EnemyState
## Morte do inimigo: solta uma nuvem de pedaços, fica parado e cinza e vai sumindo aos poucos
## durante `death_linger`; depois é removido.
## Inimigo com `EnemyData.explodes_on_death` (Corpo-Seco): o corpo fica de pé, parado, por
## `explosion_delay` segundos, com o aviso da área (ver Blast); pisca e incha cada vez mais. Na
## explosão toca a animação `explosion_sheet` (o corpo se desfazendo) e só então some.

## Cores do pisca do corpo: vermelho de aviso e branco-quente (a fração de tom acima de 1 clareia).
const WARN_TINT: Color = Color(1.0, 0.4, 0.25)
const HOT_TINT: Color = Color(2.2, 1.9, 1.6)
## Quanto o corpo incha até a explosão (1.12 = 12% maior).
const SWELL: float = 0.12
## Quadros por segundo do vai-e-vem dos quadros parados do aviso.
const HOLD_FPS: float = 6.0

var _time_left: float = 0.0
var _total: float = 1.0
var _blast: Blast
var _exploding: bool = false
var _uses_sheet: bool = false
var _boom_started: bool = false
var _boom_time: float = 0.0


func enter() -> void:
	if enemy.data.explodes_on_death:
		_enter_explosive()
		return
	_time_left = enemy.data.death_linger
	_total = maxf(0.01, _time_left)
	enemy.velocity.x = 0.0
	enemy.sprite.modulate = Color(0.45, 0.45, 0.45)
	DeathPuff.spawn(enemy.get_parent(), enemy.global_position + Vector2(0.0, -12.0), 2.0 if enemy.data.max_health >= 100 else 1.0)
	# O corpo deixa de ser alvo. Adiado: a morte acontece dentro de um callback de física.
	enemy.hurtbox.set_deferred("monitorable", false)
	
	var fly_sfx = enemy.get_node_or_null("FlySFX")

	if fly_sfx != null:
		fly_sfx.stop()


func physics_update(delta: float) -> void:
	enemy.apply_gravity(delta)
	enemy.move_and_slide()
	if _exploding:
		if _boom_started:
			_update_boom(delta)
		else:
			_update_fuse(delta)
		return
	_time_left -= delta
	# Some aos poucos: nos primeiros 40% do tempo fica inteiro, depois vai sumindo.
	var fade: float = clampf(_time_left / (_total * 0.6), 0.0, 1.0)
	enemy.sprite.modulate = Color(0.45, 0.45, 0.45, fade)
	if _time_left <= 0.0:
		enemy.queue_free()


## Corpo que explode: o aviso (círculo no chão) e o dano ficam por conta do Blast.
func _enter_explosive() -> void:
	_exploding = true
	_time_left = enemy.data.explosion_delay
	_total = maxf(0.01, _time_left)
	enemy.velocity.x = 0.0
	# O corpo deixa de ser alvo. Adiado: a morte acontece dentro de um callback de física.
	enemy.hurtbox.set_deferred("monitorable", false)
	var fly_sfx: Node = enemy.get_node_or_null("FlySFX")
	if fly_sfx != null and fly_sfx.has_method(&"stop"):
		fly_sfx.call(&"stop")
	_blast = Blast.spawn(
		enemy.get_parent(),
		enemy.global_position + Vector2(0.0, -14.0),
		enemy.data.explosion_radius,
		enemy.data.explosion_damage,
		enemy.data.explosion_knockback,
		enemy.data.explosion_delay
	)
	if _blast == null:
		enemy.queue_free()
		return
	_blast.follow = enemy
	_blast.follow_offset = Vector2(0.0, -14.0)
	_blast.detonated.connect(_on_blast_detonated)
	_use_explosion_sheet()


## Troca o sprite pela folha da explosão e pára o SpriteAnimator (senão ele volta a trocar o quadro).
func _use_explosion_sheet() -> void:
	var data: EnemyData = enemy.data
	if data.explosion_sheet == null or data.explosion_hframes < 2:
		return  # sem animação: o corpo fica como está e some na explosão
	_uses_sheet = true
	for child in enemy.get_children():
		if child is SpriteAnimator:
			child.set_process(false)
	var sprite: Sprite2D = enemy.sprite
	sprite.texture = data.explosion_sheet
	sprite.hframes = data.explosion_hframes
	sprite.vframes = 1
	sprite.frame = 0
	sprite.scale = Vector2.ONE
	sprite.position = Vector2.ZERO
	_apply_sprite_shift()


## O Godot não espelha o `offset` junto com o flip_h: espelha na mão, como o SpriteAnimator.
func _apply_sprite_shift() -> void:
	var shift: Vector2 = enemy.data.explosion_sprite_shift
	enemy.sprite.offset = Vector2(shift.x * (-1.0 if enemy.sprite.flip_h else 1.0), shift.y)


## Aviso: pisca (vermelho <-> branco-quente, cada vez mais rápido) e incha enquanto o tempo corre.
func _update_fuse(delta: float) -> void:
	_time_left -= delta
	var elapsed: float = _total - _time_left
	var progress: float = clampf(elapsed / _total, 0.0, 1.0)
	# Mesmo ritmo do pisca da borda do Blast (3 a 14 vezes por segundo).
	var hot: bool = fmod(elapsed * lerpf(3.0, 14.0, progress), 1.0) >= 0.5
	enemy.sprite.modulate = HOT_TINT if hot else WARN_TINT
	if _uses_sheet:
		enemy.sprite.frame = int(elapsed * HOLD_FPS) % maxi(1, enemy.data.explosion_hold_frames)
		# Incha a partir do centro da célula; sobe o sprite para os pés não afundarem.
		var swell: float = 1.0 + SWELL * progress
		enemy.sprite.scale = Vector2.ONE * swell
		enemy.sprite.position.y = -enemy.data.explosion_feet_below_center * (swell - 1.0)
	# Rede de segurança: se o Blast sumiu sem avisar, o corpo não fica para sempre.
	if _time_left <= -0.5:
		enemy.queue_free()


func _on_blast_detonated() -> void:
	if not _uses_sheet:
		enemy.sprite.visible = false
		enemy.queue_free()
		return
	_boom_started = true
	_boom_time = 0.0
	enemy.sprite.modulate = Color.WHITE
	enemy.sprite.scale = Vector2.ONE
	enemy.sprite.position = Vector2.ZERO
	enemy.sprite.frame = enemy.data.explosion_hold_frames


## O corpo se desfazendo: toca os quadros depois dos parados, uma vez, e some no último.
func _update_boom(delta: float) -> void:
	_boom_time += delta
	var data: EnemyData = enemy.data
	var frame: int = data.explosion_hold_frames + int(_boom_time * data.explosion_fps)
	if frame >= data.explosion_hframes:
		enemy.queue_free()
		return
	enemy.sprite.frame = frame
