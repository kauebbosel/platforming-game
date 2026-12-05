# entities/effects/blast.gd
class_name Blast
extends Node2D
## Explosão em área COM AVISO, usada pelo Corpo-Seco ao morrer (ver EnemyData.explodes_on_death).
## O corpo que se desfaz é a animação do próprio inimigo (EnemyData.explosion_sheet, tocada pelo
## estado Dead); aqui ficam o aviso, o dano, a onda e a tremida de câmera. Desenhado em código,
## com as cores dos sprites (contorno #231a1f) e o âmbar da interface (#ffb62e).
##
## Fase 1, o AVISO (`fuse_time` s): um círculo com a ÁREA EXATA do dano. O disco de dentro cresce
## até encostar na borda (é o relógio), a borda vai de âmbar para vermelho e pisca cada vez mais
## rápido. Quem estiver fora da borda na hora H não leva nada.
## Fase 2, a EXPLOSÃO: a área pisca uma vez, uma onda de choque sai até a borda e a câmera treme
## de leve. O dano é aplicado uma única vez, em quem estiver dentro do círculo.
##
## Uso: var blast: Blast = Blast.spawn(parent, posição_global, raio, dano, knockback, aviso)
## `follow` (opcional): o aviso acompanha esse nó até explodir (o corpo pode cair de uma plataforma).

## Emitido no instante da explosão (o corpo começa a se desfazer aqui).
signal detonated

## Só leva dano quem NÃO é deste time (como no Hitbox).
const TEAM: StringName = &"enemy"
const SEGMENTS: int = 40
const FLASH_TIME: float = 0.4  # quanto tempo o flash da área e a onda de choque aparecem
const SHAKE_PIXELS: float = 3.0
const SHAKE_STEPS: int = 5
const SHAKE_STEP_TIME: float = 0.035

const COLOR_OUTLINE := Color(0.137, 0.102, 0.122)  # #231a1f, o contorno dos sprites
const COLOR_AMBER := Color(1.0, 0.714, 0.18)  # #ffb62e
const COLOR_RED := Color(0.91, 0.267, 0.165)  # #e8442a
const COLOR_CORE := Color(1.0, 0.957, 0.839)  # #fff4d6

static var _shake_tween: Tween
static var _shake_base: Vector2 = Vector2.ZERO

var radius: float = 40.0
var damage: int = 8
## Para quem está à direita do centro; o X é espelhado para quem está à esquerda.
var knockback: Vector2 = Vector2(180.0, -120.0)
var fuse_time: float = 1.0
var follow: Node2D
var follow_offset: Vector2 = Vector2.ZERO

var _elapsed: float = 0.0
var _boomed: bool = false
var _boom_elapsed: float = 0.0


static func spawn(parent: Node, at: Vector2, blast_radius: float, blast_damage: int, blast_knockback: Vector2, fuse: float) -> Blast:
	if parent == null:
		return null
	var blast: Blast = Blast.new()
	blast.radius = blast_radius
	blast.damage = blast_damage
	blast.knockback = blast_knockback
	blast.fuse_time = maxf(0.05, fuse)
	blast.z_index = 10
	parent.add_child(blast)
	blast.global_position = at
	return blast


## 0 no começo do aviso, 1 na hora da explosão.
func fuse_progress() -> float:
	return clampf(_elapsed / fuse_time, 0.0, 1.0)


func _process(delta: float) -> void:
	if _boomed:
		_boom_elapsed += delta
		if _boom_elapsed >= FLASH_TIME:
			queue_free()
			return
	else:
		if is_instance_valid(follow):
			global_position = follow.global_position + follow_offset
		_elapsed += delta
		if _elapsed >= fuse_time:
			_detonate()
	queue_redraw()


func _detonate() -> void:
	_boomed = true
	_boom_elapsed = 0.0
	detonated.emit()
	_shake_camera()
	_apply_damage()


## Dano em quem estiver dentro do círculo. Espera o próximo quadro de física para consultar o
## espaço (e dá tempo de o inimigo ser removido).
func _apply_damage() -> void:
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	var shape: CircleShape2D = CircleShape2D.new()
	shape.radius = radius
	var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, global_position)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	query.collision_mask = 0xFFFFFFFF
	var hits: Array[Dictionary] = get_world_2d().direct_space_state.intersect_shape(query, 16)
	var already: Array[Hurtbox] = []
	for hit in hits:
		var hurtbox: Hurtbox = hit["collider"] as Hurtbox
		if hurtbox == null or hurtbox.team == TEAM or already.has(hurtbox):
			continue
		already.append(hurtbox)
		var side: float = signf(hurtbox.global_position.x - global_position.x)
		if is_zero_approx(side):
			side = 1.0
		hurtbox.receive_hit(damage, self, Vector2(knockback.x * side, knockback.y))


func _draw() -> void:
	if _boomed:
		_draw_boom()
	else:
		_draw_fuse()


func _draw_fuse() -> void:
	var p: float = fuse_progress()
	# Pisca cada vez mais rápido (3 a 14 vezes por segundo); no final fica branco-quente.
	var pulse: bool = fmod(_elapsed * lerpf(3.0, 14.0, p), 1.0) < 0.5
	var ring_color: Color = COLOR_AMBER.lerp(COLOR_RED, p)
	if pulse:
		ring_color = ring_color.lerp(COLOR_CORE, 0.55)
	if p > 0.85:
		ring_color = COLOR_CORE
	# Área do dano (suave) e relógio (cresce até a borda).
	draw_circle(Vector2.ZERO, radius, Color(COLOR_RED, 0.10 + 0.10 * p))
	draw_circle(Vector2.ZERO, radius * p, Color(COLOR_RED, 0.25 + 0.30 * p))
	# Borda com contorno escuro: lê bem sobre qualquer cenário.
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, SEGMENTS, COLOR_OUTLINE, 5.0, false)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, SEGMENTS, ring_color, 3.0, false)


func _draw_boom() -> void:
	var q: float = clampf(_boom_elapsed / FLASH_TIME, 0.0, 1.0)
	if q >= 1.0:
		return
	var out: float = 1.0 - pow(1.0 - q, 3.0)  # sai rápido e desacelera
	var fade: float = 1.0 - q
	# A área inteira acende e apaga: mostra, no instante do dano, o que foi atingido.
	draw_circle(Vector2.ZERO, radius, Color(COLOR_AMBER, fade * 0.3))
	draw_circle(Vector2.ZERO, radius * lerpf(0.3, 0.8, out), Color(COLOR_CORE, clampf(1.0 - q * 2.5, 0.0, 1.0) * 0.6))
	# Onda de choque até a borda (nunca passa do raio do dano).
	var wave_radius: float = radius * lerpf(0.3, 1.0, out)
	var wave_width: float = lerpf(5.0, 1.0, q)
	draw_arc(Vector2.ZERO, wave_radius, 0.0, TAU, SEGMENTS, Color(COLOR_OUTLINE, fade), wave_width + 3.0, false)
	draw_arc(Vector2.ZERO, wave_radius, 0.0, TAU, SEGMENTS, Color(COLOR_CORE, fade), wave_width, false)


## Tremida curta da câmera (para qualquer câmera ativa; sem câmera, não faz nada).
func _shake_camera() -> void:
	var camera: Camera2D = get_viewport().get_camera_2d()
	if camera == null:
		return
	if _shake_tween != null and _shake_tween.is_running():
		_shake_tween.kill()  # outra explosão ao mesmo tempo: reinicia, mantendo a posição base
	else:
		_shake_base = camera.offset
	_shake_tween = camera.create_tween()
	for i in SHAKE_STEPS:
		var strength: float = SHAKE_PIXELS * (1.0 - float(i) / float(SHAKE_STEPS))
		var jolt: Vector2 = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * strength
		_shake_tween.tween_property(camera, "offset", _shake_base + jolt, SHAKE_STEP_TIME)
	_shake_tween.tween_property(camera, "offset", _shake_base, SHAKE_STEP_TIME)
