# entities/enemies/boitata/boitata.gd
class_name Boitata
extends Node2D
## Boitatá, o chefe final (GDD 9.5): serpente de fogo, UMA fase, dois ataques dele e uma chuva.
##   Sopro de fogo      - vai a um lado da arena, avisa e solta uma rajada reta (baixa ou alta).
##   Investida serpentina - recua, avisa, e avança rápido na posição onde o Valtair ESTAVA.
##   Incêndio da copa   - NÃO é um ataque dele: é uma chuva que roda sozinha, em paralelo, de tempos
##                        em tempos (marca colunas no chão e deixa cair brasas só nelas). O chefe
##                        segue livre para sopros, investidas e voo enquanto ela cai.
## Entre os ataques voa em serpentina pela arena. Só a CABEÇA recebe dano. Ela fica baixa e
## parada (vulnerável) depois do Sopro e da Investida; o resto do tempo voa na altura que um pulo
## de plataforma alcança. O corpo é uma lista de segmentos que seguem o caminho da cabeça:
## `segment_count = 0` deixa só a cabeça (útil se o corpo virar um sprite inteiro).
## Tudo é montado por código com formas coloridas (provisórias). Todos os números são @export:
## ajuste no Inspetor da cena boitata.tscn. A origem do nó fica em (0, 0); as coordenadas das
## ações são do MUNDO (arena de 640x360, chão em y=310, plataformas em y=251).

signal died

@export_group("Vida e dano")
@export var max_health: int = 300
@export var damage_sopro: int = 20
@export var damage_investida: int = 25
@export var damage_brasas: int = 15
## Encostar na cabeça enquanto ela voa.
@export var damage_contato: int = 10
## Quanto do dano o CORPO (os segmentos) recebe: 0.5 = metade. Cabeça e cauda levam o dano inteiro.
@export_range(0.0, 1.0, 0.05) var body_damage_multiplier: float = 0.5

@export_group("Corpo")
@export var segment_count: int = 14
@export var segment_spacing: float = 9.0

@export_group("Ritmo geral")
@export var roam_time: float = 2.4
@export var roam_speed: float = 150.0
@export var attack_pause: float = 0.5
## A cada tantos ataques (a investida NÃO conta) vem a investida; depois a contagem recomeça.
@export var attacks_before_investida: int = 2
## Altura da cabeça enquanto voa (um pulo de plataforma alcança).
@export var roam_height: float = 165.0

@export_group("Sopro de fogo")
@export var sopro_windup: float = 1.1
@export var sopro_duration: float = 0.9
## Quanto tempo a cabeça fica parada (vulnerável) depois do sopro.
@export var sopro_rest: float = 0.9

@export_group("Investida serpentina")
@export var investida_windup: float = 0.95
@export var investida_speed: float = 340.0
@export var investida_rest: float = 1.0

@export_group("Incêndio da copa")
## A chuva de brasas é INDEPENDENTE do Boitatá: roda sozinha, em paralelo, enquanto ele sopra,
## investe ou voa; ele não vai a lugar nenhum para provocá-la. Aqui ficam só os tempos dela.
## Depois da entrada do chefe, até a primeira chuva:
@export var incendio_first_delay: float = 4.0
## Do fim de uma chuva até o começo da próxima:
@export var incendio_cooldown: float = 8.0
## Do começo da chuva até a primeira marca aparecer e a primeira onda cair:
@export var incendio_windup: float = 1.2
@export var ember_columns: int = 10
@export var embers_per_wave: int = 4
@export var incendio_waves: int = 2
@export var ember_fall_speed: float = 320.0
## Aviso (marcas no chão) antes de cada brasa cair.
@export var ember_warning: float = 1.0
@export var wave_gap: float = 1.1

@export_group("Chão em chamas")
## As brasas que tocam o chão deixam fogo por um tempo. Tempo e largura crescem conforme a vida do
## chefe cai (de *_start com a vida cheia até *_end com a vida no fim): a arena aperta sem precisar
## de uma segunda fase.
@export var burn_time_start: float = 2.0
@export var burn_time_end: float = 4.5
@export var burn_width_start: float = 22.0
@export var burn_width_end: float = 38.0
@export var damage_queimadura: int = 8

@export_group("Plataformas em chamas")
## Nomes (filhos da sala, o pai do chefe) das plataformas que podem pegar fogo.
@export var burnable_platforms: Array[StringName] = [&"PlatformLeft", &"PlatformRight"]
## Frações da vida (1.0 = cheia) em que, no próximo Incêndio da copa, a plataforma MAIS PRÓXIMA do
## Valtair pega fogo: pisca (aviso), some por um tempo e volta. Uma por vez.
@export var platform_burn_at: Array[float] = [0.66, 0.33]
@export var platform_burn_warning: float = 1.4
@export var platform_burn_down_time: float = 6.0

@export_group("Arte")
## Usa os sprites de assets/art/boitata/ no lugar das formas provisórias. Se algum arquivo faltar,
## volta sozinho para as formas.
@export var use_art: bool = true
## Escala dos sprites (cabeça, corpo e cauda). A arte é grande: 0.6 deixa a cabeça com ~50 px.
@export var art_scale: float = 0.6
## Com arte o corpo tem poucos segmentos grandes (cada um é uma "pedra" de ~42 px). Sem arte,
## valem `segment_count` e `segment_spacing` de cima.
@export var art_segment_count: int = 5
@export var art_segment_spacing: float = 30.0

@export_group("Arena")
@export var arena_width: float = 640.0
@export var floor_y: float = 310.0
@export var platform_y: float = 251.0

enum State { PARKED, INTRO, ROAM, SOPRO_GO, SOPRO_WIND, SOPRO_FIRE, SOPRO_REST, INVEST_GO, INVEST_WIND, INVEST_DASH, INVEST_REST, DEAD }
## Parte do chefe que recebeu o golpe: a cabeça e a cauda levam o dano inteiro, o corpo leva só parte.
enum Part { HEAD, BODY, TAIL }

const BEAM_HEIGHT: float = 28.0
const ART_DIR: String = "res://assets/art/boitata/"
## Tamanho do PNG do jato de fogo e metade da largura da cauda (para encaixar na ponta do corpo).
const JET_WIDTH: float = 206.0
const JET_HEIGHT: float = 42.0
const TAIL_ANCHOR: float = 61.0
const COLOR_HEAD: Color = Color(0.98, 0.5, 0.1)
const COLOR_TAIL: Color = Color(0.42, 0.08, 0.05)
const COLOR_HOT: Color = Color(1.0, 0.95, 0.5)

var health: HealthComponent
## Para a Escama do Boitatá: o dano deste chefe é de fogo (lido por HealthComponent._is_fire).
var data: EnemyData = EnemyData.new()

var state: State = State.PARKED
var _state_time: float = 0.0
var _last_attack: StringName = &""
## Ataques feitos desde a última investida (a investida zera; ver _choose_attack).
var _attacks_since_investida: int = 0
var _roam_clock: float = 0.0
var _roam_origin_x: float = 320.0
var _contact_timer: float = 0.0
var _body_hit_left: float = 0.0
var _glow: float = 0.0

var _head: Node2D
var _head_polys: Array[Polygon2D] = []
var _art: Dictionary = {}
var _use_art: bool = false
var _head_sprite: Sprite2D
var _head_pose: int = -1
var _segment_sprites: Array[Sprite2D] = []
var _tail: Node2D
var _tail_sprite: Sprite2D
var _beam_sprite: Sprite2D
var _head_hurtbox: Hurtbox
var _tail_hurtbox: Hurtbox
var _hurtboxes: Array[Hurtbox] = []  # cabeça, segmentos e cauda
# Um golpe pode tocar várias partes no mesmo instante: só o MAIOR dano vale (ver _on_part_hit).
var _pending_damage: int = 0
var _pending_source: Node
var _pending_part: Node2D
var _pending_scheduled: bool = false
var _head_hitbox: Hitbox
var _segments: Array[Node2D] = []
var _segment_polys: Array[Polygon2D] = []
var _segment_hitboxes: Array[Hitbox] = []
var _trail: Array[Vector2] = []

var _beam: Hitbox
var _beam_shape: CollisionShape2D
var _beam_visual: Polygon2D
var _tele_line: Polygon2D
var _markers: Array[Polygon2D] = []

var _sopro_side: int = 1
var _sopro_low: bool = true
var _beam_from: float = 0.0
var _beam_to: float = 0.0
var _dash_dir: Vector2 = Vector2.RIGHT
var _dash_left: float = 0.0
var _dash_target: Vector2 = Vector2.ZERO
var _dash_locked: bool = false
var _waves: Array = []
var _wave_index: int = 0
var _wave_clock: float = 0.0
var _marked_waves: Array[bool] = []
var _burn_stage: int = 0
## A chuva roda em paralelo aos estados do chefe: ligada, ela avança sozinha (ver _update_rain).
var _rain_active: bool = false
var _rain_cooldown: float = 0.0
var _tween_dead: Tween


func _ready() -> void:
	data.deals_fire = true
	health = HealthComponent.new()
	health.name = "Health"
	health.max_health = max_health
	add_child(health)
	health.died.connect(_on_died)
	_use_art = use_art and _load_art()
	_build()


## Coloca a cabeça (e o rastro do corpo) num ponto do mundo. Chamado pela sala.
func place(pos: Vector2) -> void:
	_head.global_position = pos
	_trail.clear()
	for i in 60:
		_trail.append(pos + Vector2(-float(i) * 3.0, 0.0))
	_place_segments()


## A luta começa: a cabeça desce até a altura de voo e os ataques começam.
func begin() -> void:
	if state == State.PARKED:
		_set_state(State.INTRO)


func is_dead() -> bool:
	return state == State.DEAD


func head_position() -> Vector2:
	return _head.global_position


## Para testes e ajuste fino: força um ataque agora. nome: &"sopro_baixo", &"sopro_alto",
## &"investida" ou &"incendio" (a chuva começa em paralelo, sem tirar o chefe do que ele faz).
func force_attack(attack_name: StringName) -> void:
	if attack_name == &"incendio":
		if not _rain_active:
			_start_rain()
		return
	_stop_attack_effects()
	match attack_name:
		&"sopro_baixo":
			_sopro_low = true
			_sopro_side = 1 if _head.global_position.x >= arena_width / 2.0 else -1
			_set_state(State.SOPRO_GO)
		&"sopro_alto":
			_sopro_low = false
			_sopro_side = 1 if _head.global_position.x >= arena_width / 2.0 else -1
			_set_state(State.SOPRO_GO)
		&"investida":
			_set_state(State.INVEST_GO)


# --------------------------------------------------------------------------- loop

func _physics_process(delta: float) -> void:
	_state_time += delta
	_record_trail()
	match state:
		State.PARKED:
			pass
		State.INTRO:
			if _move_head(Vector2(arena_width / 2.0, roam_height), 140.0, delta):
				_set_state(State.ROAM)
		State.ROAM:
			_roam(delta)
			if _state_time >= roam_time:
				_choose_attack()
		State.SOPRO_GO:
			if _move_head(Vector2(_sopro_edge_x(), _beam_y()), 420.0, delta):
				_set_state(State.SOPRO_WIND)
		State.SOPRO_WIND:
			_set_glow(minf(1.0, _state_time / sopro_windup))
			_tele_line.visible = int(_state_time * 10.0) % 2 == 0 or _state_time < 0.3
			if _state_time >= sopro_windup:
				_set_state(State.SOPRO_FIRE)
		State.SOPRO_FIRE:
			if _state_time >= sopro_duration:
				_set_state(State.SOPRO_REST)
		State.SOPRO_REST:
			if _state_time >= sopro_rest:
				_after_attack()
		State.INVEST_GO:
			if _move_head(_invest_start(), 420.0, delta):
				_set_state(State.INVEST_WIND)
		State.INVEST_WIND:
			_invest_windup(delta)
		State.INVEST_DASH:
			_invest_dash(delta)
		State.INVEST_REST:
			if _state_time >= investida_rest:
				_after_attack()
		State.DEAD:
			pass
	_update_rain(delta)
	_tick_contact(delta)
	_place_segments()
	_place_tail()
	_update_art()
	for sfx in [$RoarSFX, $ChargeSFX, $BreathSFX,
			$DashSFX, $DeathSFX]:
		sfx.global_position = _head.global_position
	# A chuva não vem da cabeça: o som fica no meio da arena.
	$RainSFX.global_position = Vector2(arena_width / 2.0, floor_y * 0.5)


func _process(_delta: float) -> void:
	# Chamas das marcas piscando.
	var pulse: float = 0.55 + 0.35 * sin(Time.get_ticks_msec() / 70.0)
	for marker in _markers:
		if marker.visible:
			marker.modulate.a = pulse


# --------------------------------------------------------------------------- estados

func _set_state(new_state: State) -> void:
	state = new_state
	_state_time = 0.0
	$ChargeSFX.stop()
	$BreathSFX.stop()
	$DashSFX.stop()

	match new_state:
		State.INTRO:
			$RoarSFX.play()

		State.SOPRO_WIND:
			$ChargeSFX.play()

		State.SOPRO_FIRE:
			$BreathSFX.play()

		State.INVEST_WIND:
			$RoarSFX.play()

		State.INVEST_DASH:
			$DashSFX.play()

		State.DEAD:
			$RoarSFX.stop()
			$RainSFX.stop()
			$DeathSFX.play()
	match new_state:
		State.INTRO:
			_rain_cooldown = incendio_first_delay
		State.ROAM:
			_roam_clock = 0.0
			_roam_origin_x = _head.global_position.x
			_set_glow(0.0)
		State.SOPRO_WIND:
			_beam_from = _head.global_position.x
			_beam_to = 8.0 if _sopro_side > 0 else arena_width - 8.0
			_show_line(_beam_from, _beam_to, _beam_y())
			_face(-_sopro_side)
		State.SOPRO_FIRE:
			_tele_line.visible = false
			_set_glow(1.0)
			_fire_beam(true)
		State.SOPRO_REST:
			_fire_beam(false)
			_set_glow(0.0)
		State.INVEST_WIND:
			_dash_locked = false
			_tele_line.visible = true
		State.INVEST_DASH:
			_tele_line.visible = false
			_set_glow(1.0)
			_head_hitbox.damage = damage_investida
			_head_hitbox.activate()
			_body_hit_left = 99.0
			_set_body_hitboxes(true)
		State.INVEST_REST:
			_set_glow(0.0)
			_head_hitbox.damage = damage_contato
			_body_hit_left = 0.5
		State.DEAD:
			_enter_dead()


func _choose_attack() -> void:
	# Cadência fixa: depois de `attacks_before_investida` ataques vem a investida (ela não entra
	# na conta). A chuva de brasas não é ataque dele: roda em paralelo (ver _update_rain).
	var pick: StringName
	if _attacks_since_investida >= attacks_before_investida:
		pick = &"investida"
		_attacks_since_investida = 0
	else:
		pick = &"sopro"
		_attacks_since_investida += 1
	_last_attack = pick
	match pick:
		&"sopro":
			var low: bool = randf() < 0.5
			var side: int = 1 if randf() < 0.5 else -1
			if low == _sopro_low and side == _sopro_side:
				low = not low  # não repete a mesma rajada
			_sopro_low = low
			_sopro_side = side
			_set_state(State.SOPRO_GO)
		&"investida":
			_set_state(State.INVEST_GO)


func _after_attack() -> void:
	_stop_attack_effects()
	_set_state(State.ROAM)
	_state_time = -attack_pause  # uma pausa curta antes do próximo ataque


func _roam(delta: float) -> void:
	_roam_clock += delta
	var amplitude: float = arena_width / 2.0 - 80.0
	var target: Vector2 = Vector2(
		arena_width / 2.0 + amplitude * sin(_roam_clock * 0.9),
		roam_height + 28.0 * sin(_roam_clock * 1.9))
	_move_head(target, roam_speed, delta)


# --------------------------------------------------------------------------- sopro

func _beam_y() -> float:
	return (floor_y - 14.0) if _sopro_low else (platform_y - 14.0)


## O lado em que a cabeça fica (_sopro_side = 1 → direita) e o sopro vai para o outro lado.
func _sopro_edge_x() -> float:
	return arena_width - 30.0 if _sopro_side > 0 else 30.0


func _show_line(from_x: float, to_x: float, y: float) -> void:
	var length: float = absf(to_x - from_x)
	_tele_line.global_position = Vector2((from_x + to_x) / 2.0, y)
	_tele_line.polygon = _rect_points(length, BEAM_HEIGHT)
	_tele_line.visible = true


func _fire_beam(on: bool) -> void:
	if on:
		var length: float = absf(_beam_to - _beam_from)
		_beam.global_position = Vector2((_beam_from + _beam_to) / 2.0, _beam_y())
		(_beam_shape.shape as RectangleShape2D).size = Vector2(length, BEAM_HEIGHT)
		_beam_visual.polygon = _rect_points(length, BEAM_HEIGHT)
		_beam_visual.visible = _beam_sprite == null
		if _beam_sprite != null:
			# O jato nasce grosso (na boca) e afina para o outro lado; espelha conforme a direção.
			_beam_sprite.scale = Vector2(length / JET_WIDTH, BEAM_HEIGHT * 1.2 / JET_HEIGHT)
			_beam_sprite.flip_h = _beam_to < _beam_from
			_beam_sprite.visible = true
		_beam.damage = damage_sopro
		_beam.activate()
	else:
		_beam.deactivate()
		_beam_visual.visible = false
		if _beam_sprite != null:
			_beam_sprite.visible = false


# --------------------------------------------------------------------------- investida

func _player() -> Node2D:
	return get_tree().get_first_node_in_group(&"player") as Node2D


## De onde ela recua para investir: do lado de cá do Valtair, no alto.
func _invest_start() -> Vector2:
	var player: Node2D = _player()
	var px: float = player.global_position.x if player != null else arena_width / 2.0
	var side: float = 1.0 if px < arena_width / 2.0 else -1.0
	return Vector2(clampf(px + side * 250.0, 40.0, arena_width - 40.0), 110.0)


func _invest_windup(delta: float) -> void:
	_set_glow(minf(1.0, _state_time / investida_windup))
	var player: Node2D = _player()
	# Acompanha o Valtair e TRAVA o alvo um pouco antes de investir (dá tempo de reagir).
	if player != null and _state_time < investida_windup - 0.25:
		_dash_target = Vector2(player.global_position.x, minf(player.global_position.y - 12.0, floor_y - 12.0))
	elif not _dash_locked:
		_dash_locked = true
	var to: Vector2 = _dash_target - _head.global_position
	if to.length() > 1.0:
		_face(signf(to.x))
		_show_line_between(_head.global_position, _dash_target)
	if _state_time >= investida_windup:
		_dash_dir = (_dash_target - _head.global_position).normalized()
		_dash_left = (_dash_target - _head.global_position).length() + 130.0
		_set_state(State.INVEST_DASH)


func _show_line_between(a: Vector2, b: Vector2) -> void:
	var length: float = a.distance_to(b)
	_tele_line.global_position = (a + b) / 2.0
	_tele_line.rotation = (b - a).angle()
	_tele_line.polygon = _rect_points(length, 8.0)
	_tele_line.visible = int(_state_time * 12.0) % 2 == 0 or _state_time < 0.3


func _invest_dash(delta: float) -> void:
	var step: float = minf(investida_speed * delta, _dash_left)
	var next: Vector2 = _head.global_position + _dash_dir * step
	next.y = minf(next.y, floor_y - 12.0)
	next.x = clampf(next.x, 16.0, arena_width - 16.0)
	var blocked: bool = next.is_equal_approx(_head.global_position) and step > 0.0
	_head.global_position = next
	_dash_left -= step
	if _dash_left <= 0.01 or blocked or next.x <= 16.0 or next.x >= arena_width - 16.0 or next.y >= floor_y - 12.0:
		_tele_line.rotation = 0.0
		_set_state(State.INVEST_REST)


# --------------------------------------------------------------------------- incêndio

func _prepare_waves() -> void:
	_maybe_burn_platform()
	_waves.clear()
	_marked_waves.clear()
	for w in incendio_waves:
		_waves.append(_pick_columns())
		_marked_waves.append(false)
	_wave_index = 0
	_wave_clock = -incendio_windup


## Sorteia colunas sem 3 vizinhas seguidas, para sempre sobrar um vão seguro.
func _pick_columns() -> Array:
	var order: Array = range(ember_columns)
	order.shuffle()
	var chosen: Array = []
	for column in order:
		if chosen.size() >= embers_per_wave:
			break
		if chosen.has(column - 1) and chosen.has(column + 1):
			continue
		chosen.append(column)
	return chosen


func _column_x(column: int) -> float:
	return (float(column) + 0.5) * (arena_width / float(ember_columns))


## Liga a chuva: ela passa a avançar sozinha a cada quadro, em paralelo ao que o chefe estiver fazendo.
func _start_rain() -> void:
	_rain_active = true
	_prepare_waves()


func _end_rain() -> void:
	_rain_active = false
	_rain_cooldown = incendio_cooldown


## Desliga na hora (o chefe morreu): apaga as marcas e o som.
func _stop_rain() -> void:
	_rain_active = false
	_clear_markers()
	$RainSFX.stop()


## Roda todo quadro, qualquer que seja o estado do chefe. Fora da luta (parado ou na entrada) e
## depois de morto não faz nada.
func _update_rain(delta: float) -> void:
	if state == State.PARKED or state == State.INTRO or state == State.DEAD:
		return
	if _rain_active:
		_fire_rain(delta)
		return
	_rain_cooldown -= delta
	if _rain_cooldown <= 0.0:
		_start_rain()


func _fire_rain(delta: float) -> void:
	_wave_clock += delta
	# Marcas aparecem `ember_warning` antes de cada onda; as brasas caem na hora marcada.
	for w in _waves.size():
		var drop_at: float = float(w) * wave_gap
		if not _marked_waves[w] and _wave_clock >= drop_at - ember_warning:
			_marked_waves[w] = true
			for column in _waves[w]:
				_add_marker(_column_x(column))
	if _wave_index < _waves.size() and _wave_clock >= float(_wave_index) * wave_gap:
		$RainSFX.play()
		for column in _waves[_wave_index]:
			BoitataEmber.spawn(get_parent(), _column_x(column), -20.0, floor_y, ember_fall_speed, damage_brasas, self, _burn_time(), _burn_width(), damage_queimadura)
		_clear_markers()
		_wave_index += 1
	var landing: float = (floor_y + 20.0) / ember_fall_speed
	if _wave_index >= _waves.size() and _wave_clock >= float(_waves.size() - 1) * wave_gap + landing + 0.3:
		_end_rain()


func _add_marker(x: float) -> void:
	var marker: Polygon2D = Polygon2D.new()
	marker.color = Color(1.0, 0.35, 0.1, 0.8)
	marker.polygon = _rect_points(arena_width / float(ember_columns) - 6.0, 6.0)
	marker.z_index = 10
	add_child(marker)
	marker.global_position = Vector2(x, floor_y - 3.0)
	_markers.append(marker)


## 0.0 com a vida cheia, 1.0 com a vida no fim.
func _damage_progress() -> float:
	if health == null or health.max_health <= 0:
		return 0.0
	return clampf(1.0 - float(health.health) / float(health.max_health), 0.0, 1.0)


func _burn_time() -> float:
	return lerpf(burn_time_start, burn_time_end, _damage_progress())


func _burn_width() -> float:
	return lerpf(burn_width_start, burn_width_end, _damage_progress())


## Quando a vida cruza uma das frações, a plataforma mais perto do Valtair pega fogo. Roda no
## começo do Incêndio da copa, então o aviso da plataforma coincide com o das brasas.
func _maybe_burn_platform() -> void:
	if _burn_stage >= platform_burn_at.size() or _any_platform_burning():
		return
	if 1.0 - _damage_progress() > platform_burn_at[_burn_stage]:
		return
	var platform: StaticBody2D = _nearest_platform()
	if platform == null:
		return
	_burn_stage += 1
	PlatformBurn.ignite(platform, platform_burn_warning, platform_burn_down_time)


func _platform_nodes() -> Array[StaticBody2D]:
	var out: Array[StaticBody2D] = []
	var room: Node = get_parent()
	if room == null:
		return out
	for platform_name in burnable_platforms:
		var platform: StaticBody2D = room.get_node_or_null(NodePath(platform_name)) as StaticBody2D
		if platform != null:
			out.append(platform)
	return out


func _any_platform_burning() -> bool:
	for platform in _platform_nodes():
		if PlatformBurn.is_burning(platform):
			return true
	return false


func _nearest_platform() -> StaticBody2D:
	var player: Node2D = _player()
	var target_x: float = player.global_position.x if player != null else arena_width / 2.0
	var best: StaticBody2D = null
	var best_distance: float = INF
	for platform in _platform_nodes():
		var distance: float = absf(platform.global_position.x - target_x)
		if distance < best_distance:
			best = platform
			best_distance = distance
	return best


func _clear_markers() -> void:
	for marker in _markers:
		marker.queue_free()
	_markers.clear()


# --------------------------------------------------------------------------- comuns

func _stop_attack_effects() -> void:
	_fire_beam(false)
	_tele_line.visible = false
	_tele_line.rotation = 0.0
	_set_body_hitboxes(false)
	_head_hitbox.damage = damage_contato
	_set_glow(0.0)


func _move_head(target: Vector2, speed: float, delta: float) -> bool:
	var to: Vector2 = target - _head.global_position
	var dist: float = to.length()
	if absf(to.x) > 6.0:
		_face(signf(to.x))
	if dist <= speed * delta:
		_head.global_position = target
		return true
	_head.global_position += to / dist * speed * delta
	return false


func _face(direction: float) -> void:
	if direction != 0.0:
		_head.scale.x = signf(direction)


func _tick_contact(delta: float) -> void:
	if state == State.DEAD:
		return
	# Encostar na cabeça machuca: a hitbox liga de novo a cada 0,8 s (a Hurtbox do Valtair
	# tem a própria invulnerabilidade).
	_contact_timer -= delta
	if _contact_timer <= 0.0 and state != State.INVEST_DASH:
		_contact_timer = 0.8
		_head_hitbox.damage = damage_contato
		_head_hitbox.activate()
	if _body_hit_left > 0.0 and state != State.INVEST_DASH:
		_body_hit_left -= delta
		if _body_hit_left <= 0.0:
			_set_body_hitboxes(false)


func _set_body_hitboxes(on: bool) -> void:
	for hitbox in _segment_hitboxes:
		hitbox.damage = int(damage_investida * 0.8)
		if on:
			hitbox.activate()
		else:
			hitbox.deactivate()


func _set_glow(amount: float) -> void:
	_glow = clampf(amount, 0.0, 1.0)
	for i in _head_polys.size():
		_head_polys[i].color = COLOR_HEAD.lerp(COLOR_HOT, _glow) if i == 0 else _head_polys[i].color
	for i in _segment_polys.size():
		var t: float = float(i) / maxf(1.0, float(_segment_polys.size() - 1))
		_segment_polys[i].color = COLOR_HEAD.lerp(COLOR_TAIL, t).lerp(COLOR_HOT, _glow * (1.0 - t * 0.5))
	# Com arte: o brilho vira um tom quente por cima do sprite.
	var warm: Color = Color.WHITE.lerp(Color(1.0, 0.8, 0.55), _glow)
	if _head_sprite != null:
		_head_sprite.self_modulate = warm
	for rock in _segment_sprites:
		rock.self_modulate = warm


func _record_trail() -> void:
	var pos: Vector2 = _head.global_position
	if _trail.is_empty() or pos.distance_to(_trail[0]) >= 2.0:
		_trail.push_front(pos)
		if _trail.size() > 700:
			_trail.resize(700)


func _place_segments() -> void:
	if _segments.is_empty():
		return
	var spacing: float = art_segment_spacing if _use_art else segment_spacing
	var placed: int = 0
	var accumulated: float = 0.0
	var previous: Vector2 = _head.global_position
	for point in _trail:
		var step: float = previous.distance_to(point)
		while placed < _segments.size() and accumulated + step >= spacing * float(placed + 1):
			var t: float = (spacing * float(placed + 1) - accumulated) / maxf(step, 0.001)
			_segments[placed].global_position = previous.lerp(point, t)
			placed += 1
		accumulated += step
		previous = point
		if placed >= _segments.size():
			return
	while placed < _segments.size():
		_segments[placed].global_position = previous
		placed += 1


# --------------------------------------------------------------------------- morte

func _on_died() -> void:
	if state != State.DEAD:
		_set_state(State.DEAD)


func _enter_dead() -> void:
	_stop_attack_effects()
	_stop_rain()
	get_tree().call_group(&"fire_zones", &"extinguish")
	_head_hitbox.deactivate()
	for hurtbox in _hurtboxes:
		hurtbox.set_deferred("monitorable", false)
	_tele_line.visible = false
	died.emit()
	# O corpo explode da cabeça para a cauda, um segmento de cada vez, e some.
	DeathPuff.spawn(get_parent(), _head.global_position, 3.0)
	for i in _segments.size():
		var segment: Node2D = _segments[i]
		get_tree().create_timer(0.07 * float(i + 1)).timeout.connect(func() -> void:
			if is_instance_valid(segment) and is_instance_valid(self):
				DeathPuff.spawn(get_parent(), segment.global_position, 1.5)
				segment.visible = false
		)
	get_tree().create_timer(0.07 * float(_segments.size() + 2)).timeout.connect(func() -> void:
		if is_instance_valid(self):
			_head.visible = false
			if _tail != null:
				_tail.visible = false
	)
	get_tree().create_timer(0.07 * float(_segments.size() + 6)).timeout.connect(func() -> void:
		if is_instance_valid(self):
			queue_free()
	)


# --------------------------------------------------------------------------- montagem

func _circle_points(radius: float, count: int = 10) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	for i in count:
		var angle: float = TAU * float(i) / float(count)
		points.append(Vector2(cos(angle), sin(angle)) * radius)
	return points


func _rect_points(width: float, height: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(-width / 2.0, -height / 2.0), Vector2(width / 2.0, -height / 2.0), Vector2(width / 2.0, height / 2.0), Vector2(-width / 2.0, height / 2.0)])


func _make_hitbox(radius: float, damage: int) -> Hitbox:
	var hitbox: Hitbox = Hitbox.new()
	hitbox.team = &"enemy"
	hitbox.damage = damage
	hitbox.source = self
	hitbox.knockback = Vector2(120.0, -90.0)
	var shape: CollisionShape2D = CollisionShape2D.new()
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = radius
	shape.shape = circle
	hitbox.add_child(shape)
	return hitbox


func _build() -> void:
	# --- corpo (atrás da cabeça)
	var count: int = art_segment_count if _use_art else segment_count
	for i in count:
		var t: float = float(i) / maxf(1.0, float(count - 1))
		var segment: Node2D = Node2D.new()
		segment.z_index = 4 - i
		var hitbox: Hitbox = _make_hitbox(lerpf(16.0, 8.0, t) if _use_art else lerpf(10.0, 4.0, t), int(damage_investida * 0.8))
		if _use_art:
			var rock: Sprite2D = Sprite2D.new()
			rock.texture = _art["segment"]
			rock.hframes = 4
			rock.scale = Vector2.ONE * art_scale * lerpf(1.0, 0.7, t)  # o corpo afina até a cauda
			segment.add_child(rock)
			_segment_sprites.append(rock)
		else:
			var poly: Polygon2D = Polygon2D.new()
			poly.polygon = _circle_points(lerpf(12.0, 5.0, t))
			poly.color = COLOR_HEAD.lerp(COLOR_TAIL, t)
			segment.add_child(poly)
			_segment_polys.append(poly)
		segment.add_child(hitbox)
		var body_circle: CircleShape2D = CircleShape2D.new()
		body_circle.radius = 38.0 * art_scale * lerpf(1.0, 0.7, t) * 0.85 if _use_art else lerpf(12.0, 6.0, t)
		segment.add_child(_make_hurtbox(body_circle, Part.BODY, segment))
		add_child(segment)
		_segments.append(segment)
		_segment_hitboxes.append(hitbox)
	if _use_art:
		_build_tail(count)

	# --- cabeça
	_head = Node2D.new()
	_head.z_index = 6
	add_child(_head)
	if _use_art:
		_head_sprite = Sprite2D.new()
		_head_sprite.texture = _art["head_closed"]
		_head_sprite.scale = Vector2.ONE * art_scale
		_head.add_child(_head_sprite)
	else:
		var skull: Polygon2D = Polygon2D.new()
		skull.color = COLOR_HEAD
		skull.polygon = PackedVector2Array([Vector2(-16, -11), Vector2(8, -13), Vector2(22, -4), Vector2(22, 7), Vector2(8, 12), Vector2(-16, 11)])
		_head.add_child(skull)
		_head_polys.append(skull)
		var crest: Polygon2D = Polygon2D.new()
		crest.color = Color(1.0, 0.85, 0.3)
		crest.polygon = PackedVector2Array([Vector2(-12, -11), Vector2(-4, -22), Vector2(2, -12), Vector2(8, -20), Vector2(10, -12)])
		_head.add_child(crest)
		var eye: Polygon2D = Polygon2D.new()
		eye.color = Color(1.0, 1.0, 0.7)
		eye.polygon = PackedVector2Array([Vector2(6, -6), Vector2(14, -6), Vector2(14, -1), Vector2(6, -1)])
		_head.add_child(eye)
		var pupil: Polygon2D = Polygon2D.new()
		pupil.color = Color(0.15, 0.02, 0.02)
		pupil.polygon = PackedVector2Array([Vector2(11, -5), Vector2(14, -5), Vector2(14, -2), Vector2(11, -2)])
		_head.add_child(pupil)

	# --- Hurtbox da cabeça (dano inteiro; cada parte avisa _on_part_hit)
	var hurt_circle: CircleShape2D = CircleShape2D.new()
	hurt_circle.radius = 22.0 if _use_art else 16.0
	_head_hurtbox = _make_hurtbox(hurt_circle, Part.HEAD, _head)
	_head.add_child(_head_hurtbox)

	# --- contato da cabeça
	_head_hitbox = _make_hitbox(18.0 if _use_art else 14.0, damage_contato)
	_head.add_child(_head_hitbox)

	# --- rajada e aviso
	_beam = Hitbox.new()
	_beam.team = &"enemy"
	_beam.source = self
	_beam.damage = damage_sopro
	_beam.knockback = Vector2(0.0, -90.0)
	_beam_shape = CollisionShape2D.new()
	var beam_rect: RectangleShape2D = RectangleShape2D.new()
	beam_rect.size = Vector2(100.0, BEAM_HEIGHT)
	_beam_shape.shape = beam_rect
	_beam.add_child(_beam_shape)
	add_child(_beam)
	_beam_visual = Polygon2D.new()
	_beam_visual.color = Color(1.0, 0.55, 0.12, 0.9)
	_beam_visual.z_index = 12
	_beam_visual.visible = false
	_beam.add_child(_beam_visual)
	if _use_art:
		_beam_sprite = Sprite2D.new()
		_beam_sprite.texture = _art["jet"]
		_beam_sprite.z_index = 12
		_beam_sprite.visible = false
		_beam.add_child(_beam_sprite)

	_tele_line = Polygon2D.new()
	_tele_line.color = Color(1.0, 0.25, 0.1, 0.35)
	_tele_line.z_index = 11
	_tele_line.visible = false
	add_child(_tele_line)


## Uma Hurtbox por parte. Elas não tiram vida sozinhas: avisam _on_part_hit, que aplica o dano.
func _make_hurtbox(shape: Shape2D, part: Part, visual: Node2D) -> Hurtbox:
	var hurtbox: Hurtbox = Hurtbox.new()
	hurtbox.team = &"enemy"
	var collision: CollisionShape2D = CollisionShape2D.new()
	collision.shape = shape
	hurtbox.add_child(collision)
	hurtbox.hit_received.connect(_on_part_hit.bind(part, visual))
	_hurtboxes.append(hurtbox)
	return hurtbox


## Cabeça e cauda: dano inteiro. Corpo: `body_damage_multiplier`. Um mesmo golpe pode encostar em
## várias partes ao mesmo tempo; para o dano não somar, guarda-se só o maior e aplica-se uma vez.
func _on_part_hit(damage: int, source: Node, _knockback: Vector2, part: Part, visual: Node2D) -> void:
	if state == State.DEAD:
		return
	var factor: float = body_damage_multiplier if part == Part.BODY else 1.0
	var applied: int = maxi(1, roundi(float(damage) * factor))
	_flash_part(visual)
	if applied > _pending_damage:
		_pending_damage = applied
		_pending_source = source
		_pending_part = visual
	if not _pending_scheduled:
		_pending_scheduled = true
		_apply_pending_hit.call_deferred()


func _apply_pending_hit() -> void:
	_pending_scheduled = false
	var amount: int = _pending_damage
	var source: Node = _pending_source
	var part: Node2D = _pending_part
	_pending_damage = 0
	_pending_source = null
	_pending_part = null
	if amount <= 0 or state == State.DEAD:
		return
	health.take_damage(amount, source)
	_show_damage_number(amount, source, part)


## Número de dano sobre a parte atingida, como nos outros inimigos (EnemyBase.SHOW_DAMAGE_NUMBERS).
func _show_damage_number(amount: int, source: Node, part: Node2D) -> void:
	if not EnemyBase.SHOW_DAMAGE_NUMBERS or not is_instance_valid(part):
		return
	var empowered: bool = source != null and "last_hit_empowered" in source and source.last_hit_empowered
	DamageNumber.spawn(get_parent(), part.global_position + Vector2(0.0, -30.0), amount, empowered)


## Piscada avermelhada curta na parte atingida (o chefe não é interrompido).
func _flash_part(part: Node2D) -> void:
	if state == State.DEAD or not is_instance_valid(part):
		return
	part.modulate = Color(1.0, 0.6, 0.6)
	get_tree().create_timer(0.08).timeout.connect(func() -> void:
		if is_instance_valid(part):
			part.modulate = Color.WHITE
	)


# --------------------------------------------------------------------------- arte

## Carrega os sprites. Se qualquer arquivo faltar, devolve false e o chefe usa as formas.
func _load_art() -> bool:
	var files: Dictionary = {
		"head_closed": "cabeca_fechada.png",
		"head_prep": "cabeca_preparacao.png",
		"head_open": "cabeca_boca_aberta.png",
		"segment": "segmento_4f.png",
		"tail": "cauda.png",
		"jet": "jato_de_fogo.png",
	}
	for key in files:
		var path: String = ART_DIR + String(files[key])
		if not ResourceLoader.exists(path):
			push_warning("Boitata: arte não encontrada (%s). Usando as formas provisórias." % path)
			return false
		_art[key] = load(path)
	return true


## A cauda é um sprite longo preso ao último segmento: a ponta (a chama) aponta para longe do corpo.
func _build_tail(count: int) -> void:
	_tail = Node2D.new()
	_tail.z_index = 4 - count
	_tail.scale = Vector2.ONE * art_scale
	_tail_sprite = Sprite2D.new()
	_tail_sprite.texture = _art["tail"]
	_tail_sprite.offset = Vector2(-TAIL_ANCHOR, 0.0)
	_tail.add_child(_tail_sprite)
	var tail_shape: RectangleShape2D = RectangleShape2D.new()
	tail_shape.size = Vector2(TAIL_ANCHOR * 1.8, 34.0)
	_tail_hurtbox = _make_hurtbox(tail_shape, Part.TAIL, _tail)
	_tail.add_child(_tail_hurtbox)
	add_child(_tail)


func _place_tail() -> void:
	if _tail == null or _segments.is_empty():
		return
	var last: Vector2 = _segments[_segments.size() - 1].global_position
	var before: Vector2 = _segments[_segments.size() - 2].global_position if _segments.size() > 1 else _head.global_position
	_tail.global_position = last
	var away: Vector2 = last - before
	if away.length() < 0.5:
		return
	# A arte tem a ponta para a esquerda: gira (e espelha, para não ficar de cabeça para baixo).
	if away.x < 0.0:
		_tail_sprite.flip_h = false
		_tail_sprite.offset.x = -TAIL_ANCHOR
		_tail.rotation = away.angle() + PI
	else:
		_tail_sprite.flip_h = true
		_tail_sprite.offset.x = TAIL_ANCHOR
		_tail.rotation = away.angle()
	_tail_hurtbox.position = Vector2(_tail_sprite.offset.x, 0.0)  # acompanha o lado da sprite


## Pose da cabeça pelo estado (fechada / preparando / boca aberta) e rolagem das rachaduras do corpo.
func _update_art() -> void:
	if _head_sprite == null:
		return
	var pose: int = 0
	match state:
		State.SOPRO_WIND, State.INVEST_WIND:
			pose = 1
		State.SOPRO_FIRE, State.INVEST_DASH:
			pose = 2
	if pose != _head_pose:
		_head_pose = pose
		_head_sprite.texture = _art[["head_closed", "head_prep", "head_open"][pose]]
	var tick: int = int(Time.get_ticks_msec() / 140.0)
	for i in _segment_sprites.size():
		_segment_sprites[i].frame = (tick + i) % 4
