# levels/room_modifier.gd
class_name RoomModifier
extends Node2D
## Ambiente de uma sala de combate: um perigo do cenário que o jogador precisa levar em conta na
## luta, além dos inimigos. Quem decide qual: o mapa sorteia por nó (MapLayout, campo "env"), o
## SceneManager guarda em RunState.room_modifier e a CombatRoom aplica ao nascer com
## RoomModifier.apply(). Sem arte nova: tudo é montado por código com formas simples.
##
##   ESPINHOS - duas faixas de espinhos no chão. Machucam o Valtair (e o empurram para cima, para
##              ele sair) E os inimigos de chão, que andam reto até ele: dá para atraí-los.
##   BRASAS   - de tempos em tempos caem brasas do alto. Uma cai onde o Valtair está agora; as
##              marcas no chão avisam EMBER_WARNING segundos antes (mesmo código das brasas do Boitatá).
##
## Ao limpar a sala o ambiente se desliga (as brasas param e os espinhos ficam inofensivos).
## Para ajustar a dificuldade, mexa nas constantes abaixo.

enum Id { NONE, ESPINHOS, BRASAS }

const INFO := {
	Id.ESPINHOS: {
		"name": "Espinhos",
		"desc": "Espinhos no chão machucam você e os inimigos.",
	},
	Id.BRASAS: {
		"name": "Brasas",
		"desc": "Brasas caem do alto. Fuja das marcas no chão.",
	},
}

# --- Espinhos
const STRIP_WIDTH: float = 40.0
const STRIP_DAMAGE: int = 10
const STRIP_ENEMY_DAMAGE: int = 5
## Onde ficam as faixas, como fração da largura da arena (longe da porta e do início).
const STRIP_FRACTIONS: Array[float] = [0.27, 0.5]
## Folga mínima entre a borda da faixa e um ponto de nascimento (ninguém nasce em cima).
const SPAWN_CLEARANCE: float = 28.0

# --- Brasas
const EMBER_DAMAGE: int = 10
const EMBER_SPEED: float = 300.0
## Aviso no chão antes de a brasa cair (o Boitatá usa 1.0).
const EMBER_WARNING: float = 1.0
const EMBER_FIRST_DELAY: float = 2.5
const EMBER_INTERVAL: float = 3.6
const EMBER_JITTER: float = 0.8
const EMBER_PER_WAVE: int = 2
const EMBER_MIN_SPACING: float = 56.0
const EMBER_MARGIN: float = 30.0
const MARKER_WIDTH: float = 22.0

var id: int = Id.NONE
var arena_left: float = 0.0
var arena_right: float = 640.0
var floor_y: float = 310.0

## Para a Escama do Boitatá: as brasas contam como dano de fogo (lido por HealthComponent._is_fire).
var data: EnemyData = EnemyData.new()

var _active: bool = true
var _strips: Array[Spikes] = []
var _markers: Array[Polygon2D] = []
var _wave_xs: Array[float] = []
var _clock: float = 0.0
var _wave_at: float = EMBER_FIRST_DELAY


static func is_valid(modifier_id: int) -> bool:
	return INFO.has(modifier_id)


static func name_of(modifier_id: int) -> String:
	return String(INFO[modifier_id]["name"]) if INFO.has(modifier_id) else ""


static func description_of(modifier_id: int) -> String:
	return String(INFO[modifier_id]["desc"]) if INFO.has(modifier_id) else ""


## Cria o ambiente dentro da sala (a CombatRoom chama isto). Os limites são da arena, em coordenadas
## do mundo. Devolve null se o id não for válido. O ambiente se desliga sozinho no sinal `cleared`.
static func apply(room: Node2D, modifier_id: int, left: float = 0.0, right: float = 640.0, floor_height: float = 310.0) -> RoomModifier:
	if room == null or not is_valid(modifier_id):
		return null
	var modifier: RoomModifier = RoomModifier.new()
	modifier.name = "RoomModifier"
	modifier.id = modifier_id
	modifier.arena_left = left
	modifier.arena_right = right
	modifier.floor_y = floor_height
	room.add_child(modifier)
	if room.has_signal(&"cleared"):
		room.connect(&"cleared", modifier.deactivate)
	return modifier


func _ready() -> void:
	data.deals_fire = true
	if id == Id.ESPINHOS:
		_build_strips()
	set_physics_process(id == Id.BRASAS)
	set_process(id == Id.BRASAS)


func _physics_process(delta: float) -> void:
	if not _active:
		return
	_clock += delta
	if _wave_xs.is_empty() and _clock >= _wave_at - EMBER_WARNING:
		_wave_xs = _pick_columns()
		_show_markers(_wave_xs)
	elif not _wave_xs.is_empty() and _clock >= _wave_at:
		_drop_embers(_wave_xs)
		_wave_xs.clear()
		_clear_markers()
		_wave_at = _clock + EMBER_INTERVAL + randf_range(-EMBER_JITTER, EMBER_JITTER)


func _process(_delta: float) -> void:
	# As marcas piscam (mesmo ritmo das do Boitatá).
	var pulse: float = 0.55 + 0.35 * sin(Time.get_ticks_msec() / 70.0)
	for marker in _markers:
		marker.modulate.a = pulse


## O ambiente acaba (sala limpa): as brasas param e os espinhos deixam de machucar.
func deactivate() -> void:
	_active = false
	_clear_markers()
	for strip in _strips:
		if is_instance_valid(strip):
			strip.disarm()


# --------------------------------------------------------------------------- espinhos

func _build_strips() -> void:
	var spawn_xs: Array[float] = _spawn_xs()
	var width: float = arena_right - arena_left
	for fraction in STRIP_FRACTIONS:
		var x: float = _nudge_from_spawns(arena_left + width * fraction, spawn_xs)
		var strip: Spikes = Spikes.new()
		strip.width = STRIP_WIDTH
		strip.damage = STRIP_DAMAGE
		strip.hurts_enemies = true
		strip.enemy_damage = STRIP_ENEMY_DAMAGE
		strip.launch_player = true
		add_child(strip)
		strip.global_position = Vector2(x, floor_y)
		_strips.append(strip)


## x (mundo) dos pontos de nascimento da sala, para as faixas não ficarem embaixo de ninguém.
func _spawn_xs() -> Array[float]:
	var out: Array[float] = []
	var parent: Node = get_parent()
	var spawns: Node = parent.get_node_or_null("Spawns") if parent != null else null
	if spawns == null:
		return out
	for marker in spawns.get_children():
		var point: Node2D = marker as Node2D
		if point != null:
			out.append(point.global_position.x)
	return out


## Se a faixa cairia em cima de um ponto de nascimento, empurra para o lado do Valtair.
func _nudge_from_spawns(x: float, spawn_xs: Array[float]) -> float:
	for attempt in 6:
		var clear: bool = true
		for spawn_x in spawn_xs:
			if absf(spawn_x - x) < STRIP_WIDTH / 2.0 + SPAWN_CLEARANCE:
				clear = false
				break
		if clear:
			break
		x -= 64.0
	return maxf(x, arena_left + 90.0)


# --------------------------------------------------------------------------- brasas

## Uma coluna no x do Valtair (o obriga a se mexer; o aviso dá tempo) e as outras sorteadas.
func _pick_columns() -> Array[float]:
	var xs: Array[float] = []
	var player: Node2D = get_tree().get_first_node_in_group(&"player") as Node2D
	if player != null:
		xs.append(clampf(player.global_position.x, arena_left + EMBER_MARGIN, arena_right - EMBER_MARGIN))
	var tries: int = 0
	while xs.size() < EMBER_PER_WAVE and tries < 20:
		tries += 1
		var x: float = randf_range(arena_left + EMBER_MARGIN, arena_right - EMBER_MARGIN)
		var far_enough: bool = true
		for other in xs:
			if absf(other - x) < EMBER_MIN_SPACING:
				far_enough = false
		if far_enough:
			xs.append(x)
	return xs


func _show_markers(xs: Array[float]) -> void:
	for x in xs:
		var marker: Polygon2D = Polygon2D.new()
		marker.color = Color(1.0, 0.35, 0.1, 0.8)
		marker.polygon = _rect_points(MARKER_WIDTH, 6.0)
		marker.z_index = 10
		add_child(marker)
		marker.global_position = Vector2(x, floor_y - 3.0)
		_markers.append(marker)
		# Coluna fraquinha de cima até o chão, para ler por onde a brasa vai passar.
		var column: Polygon2D = Polygon2D.new()
		column.color = Color(1.0, 0.45, 0.15, 0.12)
		column.polygon = _rect_points(MARKER_WIDTH * 0.5, floor_y + 20.0)
		column.z_index = 9
		add_child(column)
		column.global_position = Vector2(x, (floor_y - 20.0) / 2.0)
		_markers.append(column)


func _clear_markers() -> void:
	for marker in _markers:
		if is_instance_valid(marker):
			marker.queue_free()
	_markers.clear()


func _drop_embers(xs: Array[float]) -> void:
	for x in xs:
		BoitataEmber.spawn(get_parent(), x, -20.0, floor_y, EMBER_SPEED, EMBER_DAMAGE, self)


func _rect_points(width: float, height: float) -> PackedVector2Array:
	var w: float = width / 2.0
	var h: float = height / 2.0
	return PackedVector2Array([Vector2(-w, -h), Vector2(w, -h), Vector2(w, h), Vector2(-w, h)])
