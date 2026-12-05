# entities/effects/hitbox_fx.gd
class_name HitboxFX
extends Node2D
## Mostra a ÁREA EXATA de uma hitbox em três momentos, sem nenhum sprite (tudo desenhado em código,
## com as cores do jogo: contorno #231a1f, âmbar #ffb62e, vermelho #e8442a):
##   PREPARAÇÃO (begin_fuse): o contorno da área aparece, pisca cada vez mais rápido e vai de âmbar
##       para vermelho e branco-quente; o preenchimento cresce a partir do lado de quem ataca e
##       fica completo exatamente quando a hitbox liga (a direção do golpe se lê pelo preenchimento).
##   GOLPE ATIVO (flash): a área acende e o brilho some em 0,12 s; fica só o contorno enquanto a
##       hitbox está ligada.
##   RECUPERAÇÃO (fade): o contorno some. É o sinal de que o golpe acabou e é hora de atacar.
##
## Dois jeitos de usar:
##   - preso a uma Hitbox (HitboxFX.attach): lê o CollisionShape2D dela e acompanha o dono. O
##     AttackComponent cria e comanda este efeito sozinho nos golpes de inimigos.
##   - solto no mundo (HitboxFX.spawn_zone): uma área qualquer num ponto qualquer, para avisar
##     onde o golpe vai cair (o pouso do Curupira).
## O efeito é filho da SALA, e não do inimigo, para não herdar a cor dele (afixos de elite).
## Formas: retângulo e círculo; a cápsula é desenhada como o retângulo que a envolve.

enum Phase { OFF, FUSE, ACTIVE, FADE }

const FLASH_TIME: float = 0.12
const FADE_TIME: float = 0.12
const COLOR_OUTLINE := Color(0.137, 0.102, 0.122)  # #231a1f, o contorno dos sprites
const COLOR_AMBER := Color(1.0, 0.714, 0.18)  # #ffb62e
const COLOR_RED := Color(0.91, 0.267, 0.165)  # #e8442a
const COLOR_CORE := Color(1.0, 0.957, 0.839)  # #fff4d6
const SEGMENTS: int = 32

## A Hitbox acompanhada (modo preso). Em branco no modo solto.
var host: Hitbox
## Modo solto: tamanho do retângulo, centrado na posição deste nó.
var manual_size: Vector2 = Vector2.ZERO

var _phase: Phase = Phase.OFF
var _t: float = 0.0
var _duration: float = 0.5
var _free_when_off: bool = false


## Cria o efeito para uma Hitbox. `world_parent` é quem o recebe (a sala).
static func attach(hitbox: Hitbox, world_parent: Node) -> HitboxFX:
	var fx: HitboxFX = HitboxFX.new()
	fx.host = hitbox
	fx.z_index = 10
	# Adiado: a sala pode estar no meio do _ready, criando inimigos.
	world_parent.add_child.call_deferred(fx)
	return fx


## Área solta no mundo: `size` é o retângulo; já começa a preparação (`duration` s).
static func spawn_zone(world_parent: Node, at: Vector2, size: Vector2, duration: float) -> HitboxFX:
	var fx: HitboxFX = HitboxFX.new()
	fx.manual_size = size
	fx.z_index = 10
	world_parent.add_child(fx)
	fx.global_position = at
	fx.begin_fuse(duration)
	return fx


## Tamanho do primeiro CollisionShape2D da hitbox (para quem precisa desenhar a mesma área).
static func shape_size(hitbox: Hitbox) -> Vector2:
	for child in hitbox.get_children():
		var cs: CollisionShape2D = child as CollisionShape2D
		if cs == null or cs.shape == null:
			continue
		if cs.shape is RectangleShape2D:
			return (cs.shape as RectangleShape2D).size
		if cs.shape is CircleShape2D:
			var d: float = (cs.shape as CircleShape2D).radius * 2.0
			return Vector2(d, d)
		if cs.shape is CapsuleShape2D:
			var cap: CapsuleShape2D = cs.shape as CapsuleShape2D
			return Vector2(cap.radius * 2.0, cap.height)
	return Vector2.ZERO


func begin_fuse(duration: float) -> void:
	_phase = Phase.FUSE
	_t = 0.0
	_duration = maxf(0.05, duration)
	queue_redraw()


func flash() -> void:
	_phase = Phase.ACTIVE
	_t = 0.0
	queue_redraw()


func fade() -> void:
	if _phase == Phase.OFF:
		return
	_phase = Phase.FADE
	_t = 0.0


## Some na hora (golpe interrompido ou acabado).
func clear() -> void:
	_phase = Phase.OFF
	queue_redraw()
	if _free_when_off:
		queue_free()


## Modo solto: apaga com o fade e se remove.
func finish() -> void:
	_free_when_off = true
	fade()


func _process(delta: float) -> void:
	if host != null:
		if not is_instance_valid(host):
			queue_free()  # o dono foi removido
			return
		global_position = host.global_position
		scale = Vector2(signf(host.global_transform.x.x), 1.0)
	if _phase == Phase.OFF:
		return
	_t += delta
	if _phase == Phase.FADE and _t >= FADE_TIME:
		clear()
		return
	queue_redraw()


# ---------------------------------------------------------------------- formas

## Lista de formas no espaço deste nó: {kind, center, size|radius, dir}.
## `dir` diz de que lado o preenchimento cresce: +1 (da esquerda), -1 (da direita), 0 (do centro).
func _shape_list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if host == null:
		if manual_size != Vector2.ZERO:
			out.append({"kind": "rect", "center": Vector2.ZERO, "size": manual_size, "dir": 0})
		return out
	# Onde está o dono do golpe, no espaço deste nó (a hitbox é filha do AttackComponent).
	var owner_x: float = -host.position.x
	for child in host.get_children():
		var cs: CollisionShape2D = child as CollisionShape2D
		if cs == null or cs.shape == null:
			continue
		if cs.shape is CircleShape2D:
			out.append({"kind": "circle", "center": cs.position, "radius": (cs.shape as CircleShape2D).radius, "dir": 0})
			continue
		var size: Vector2 = Vector2.ZERO
		if cs.shape is RectangleShape2D:
			size = (cs.shape as RectangleShape2D).size
		elif cs.shape is CapsuleShape2D:
			var cap: CapsuleShape2D = cs.shape as CapsuleShape2D
			size = Vector2(cap.radius * 2.0, cap.height)
		if size == Vector2.ZERO:
			continue
		var half: float = size.x * 0.5
		var dir: int = 0
		if owner_x <= cs.position.x - half + 0.5:
			dir = 1
		elif owner_x >= cs.position.x + half - 0.5:
			dir = -1
		out.append({"kind": "rect", "center": cs.position, "size": size, "dir": dir})
	return out


func _draw() -> void:
	if _phase == Phase.OFF:
		return
	for shape in _shape_list():
		match _phase:
			Phase.FUSE:
				_draw_fuse(shape)
			Phase.ACTIVE:
				_draw_active(shape)
			Phase.FADE:
				_draw_fade(shape)


func _draw_fuse(shape: Dictionary) -> void:
	var p: float = clampf(_t / _duration, 0.0, 1.0)
	# Pisca cada vez mais rápido (3 a 14 vezes por segundo); no final fica branco-quente.
	var pulse: bool = fmod(_t * lerpf(3.0, 14.0, p), 1.0) < 0.5
	var ring: Color = COLOR_AMBER.lerp(COLOR_RED, p)
	if pulse:
		ring = ring.lerp(COLOR_CORE, 0.55)
	if p > 0.85:
		ring = COLOR_CORE
	_fill(shape, 1.0, Color(COLOR_RED, 0.10 + 0.10 * p))
	_fill(shape, p, Color(COLOR_RED, 0.25 + 0.30 * p))
	_ring(shape, ring, 1.0)


func _draw_active(shape: Dictionary) -> void:
	var q: float = clampf(_t / FLASH_TIME, 0.0, 1.0)
	var fade_q: float = 1.0 - q
	_fill(shape, 1.0, Color(COLOR_AMBER, 0.55 * fade_q + 0.12))
	_fill(shape, 1.0, Color(COLOR_CORE, clampf(1.0 - q * 2.2, 0.0, 1.0) * 0.8))
	_ring(shape, COLOR_CORE, 0.55 + 0.45 * fade_q)


func _draw_fade(shape: Dictionary) -> void:
	var a: float = 1.0 - clampf(_t / FADE_TIME, 0.0, 1.0)
	_fill(shape, 1.0, Color(COLOR_AMBER, 0.12 * a))
	_ring(shape, COLOR_CORE, 0.55 * a)


# ------------------------------------------------------------------ primitivas

## Preenche a forma (de 0 a 1 do tamanho, crescendo do lado indicado por `dir`).
func _fill(shape: Dictionary, frac: float, color: Color) -> void:
	var center: Vector2 = shape["center"]
	if shape["kind"] == "circle":
		draw_circle(center, float(shape["radius"]) * maxf(frac, 0.05), color)
		return
	var size: Vector2 = shape["size"]
	var rect: Rect2 = Rect2(center - size * 0.5, size)
	var w: float = maxf(1.0, size.x * clampf(frac, 0.0, 1.0))
	match int(shape["dir"]):
		1:
			rect = Rect2(rect.position, Vector2(w, size.y))
		-1:
			rect = Rect2(Vector2(rect.end.x - w, rect.position.y), Vector2(w, size.y))
		_:
			rect = Rect2(Vector2(center.x - w * 0.5, rect.position.y), Vector2(w, size.y))
	draw_rect(rect, color)


## Contorno: uma linha escura por fora (lê bem sobre qualquer cenário) e a cor por dentro.
func _ring(shape: Dictionary, color: Color, alpha: float) -> void:
	var center: Vector2 = shape["center"]
	var dark: Color = Color(COLOR_OUTLINE, alpha)
	var light: Color = Color(color, alpha)
	if shape["kind"] == "circle":
		var r: float = shape["radius"]
		draw_arc(center, r + 1.0, 0.0, TAU, SEGMENTS, dark, 3.0, false)
		draw_arc(center, r, 0.0, TAU, SEGMENTS, light, 1.0, false)
		return
	var size: Vector2 = shape["size"]
	var rect: Rect2 = Rect2(center - size * 0.5, size)
	draw_rect(rect.grow(1.0), dark, false, 3.0)
	draw_rect(rect, light, false, 1.0)
