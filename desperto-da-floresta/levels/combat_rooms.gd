# levels/combat_rooms.gd
class_name CombatRooms
extends RefCounted
## Catálogo das salas de combate. O MapLayout sorteia uma por nó de combate (campo "room"), o
## SceneManager guarda em RunState.combat_room e carrega a cena daqui. Cada sala é uma cena
## com o próprio desenho (plataformas, cipós, fossos, posição de cada inimigo).
##   weight   = peso no sorteio;
##   tutorial = sala fácil: só estas aparecem nas primeiras camadas (TUTORIAL_LAYERS), para
##              ensinar o jogo; a partir daí QUALQUER sala pode aparecer em qualquer nó;
##   env      = o mapa pode somar um ambiente aleatório (RoomModifier)? Falso nas salas que já
##              têm o cenário desenhado à mão.
## Para criar uma sala nova: faça a cena (copie uma de levels/rooms) e registre aqui.

const DEFAULT: StringName = &"clareira"

## Quantas camadas do início (0 = a primeira) só sorteiam salas fáceis.
const TUTORIAL_LAYERS: int = 2

const ROOMS := {
	&"duelo": {
		"scene": "res://levels/rooms/duelo.tscn", "name": "Duelo do Mapinguari", "weight": 2.0, "tutorial": true, "env": false,
		"hint": "Um Mapinguari sozinho: aprenda o ritmo dele.",
	},
	&"horda": {
		"scene": "res://levels/rooms/horda.tscn", "name": "Horda de Corpos Secos", "weight": 2.0, "tutorial": true, "env": false,
		"hint": "Corpos Secos em duas levas.",
	},
	&"tanque": {
		"scene": "res://levels/rooms/tanque.tscn", "name": "Arena do Tanque", "weight": 2.0, "tutorial": true, "env": false,
		"hint": "Mapinguari com escolta; use a plataforma central e os cipós.",
	},
	&"clareira": {
		"scene": "res://levels/combat_room.tscn", "name": "Clareira", "weight": 2.0, "env": true,
		"hint": "",
	},
	&"atalaia": {
		"scene": "res://levels/rooms/atalaia.tscn", "name": "Atalaia da Cuca", "weight": 2.0, "env": false,
		"hint": "Uma Cuca de guarda no alto; sobe a escada sob fogo.",
	},
	&"travessia": {
		"scene": "res://levels/rooms/travessia.tscn", "name": "Travessia", "weight": 2.0, "env": false,
		"hint": "Espinhos no meio do caminho: use as pedras para cruzar.",
	},
	&"sanduiche": {
		"scene": "res://levels/rooms/sanduiche.tscn", "name": "Sanduíche", "weight": 2.0, "env": false,
		"hint": "Mula no centro, Corpos Secos nas plataformas e espinhos embaixo.",
	},
	&"curral": {
		"scene": "res://levels/rooms/curral.tscn", "name": "Curral das Mulas", "weight": 2.0, "env": false,
		"hint": "Duas Mulas e espinhos no chão.",
	},
	&"desfiladeiro": {
		"scene": "res://levels/rooms/desfiladeiro.tscn", "name": "Desfiladeiro", "weight": 2.0, "env": false,
		"hint": "Duas rotas: o túnel baixo ou a passarela alta.",
	},
	&"corredor": {
		"scene": "res://levels/rooms/corredor.tscn", "name": "Corredor de Carga", "weight": 2.0, "env": false,
		"hint": "A Mula manda no chão; o cipó leva à linha de tiro da Cuca.",
	},
	&"fosso": {
		"scene": "res://levels/rooms/fosso.tscn", "name": "Fosso Dividido", "weight": 2.0, "env": false,
		"hint": "Mula e Mapinguari separados por um fosso de espinhos.",
	},
	&"emboscada": {
		"scene": "res://levels/rooms/emboscada.tscn", "name": "Emboscada em Dois Andares", "weight": 2.0, "env": false,
		"hint": "Mapinguari embaixo, Cuca e Corpo Seco em cima.",
	},
	&"cerco": {
		"scene": "res://levels/rooms/cerco.tscn", "name": "Cerco de Brasas", "weight": 2.0, "env": false,
		"hint": "Brasas caindo; cipós levam a um refúgio no alto.",
	},
	&"chamine": {
		"scene": "res://levels/rooms/chamine.tscn", "name": "Chaminé", "weight": 2.0, "env": false,
		"hint": "Subida sob fogo cruzado, com chão de espinhos.",
	},
}


static func is_valid(room_id: StringName) -> bool:
	return ROOMS.has(room_id)


## Cena da sala. Se o id for inválido ou a cena ainda não existir, volta para a Clareira.
static func scene_of(room_id: StringName) -> String:
	var path: String = "res://levels/combat_room.tscn"
	if ROOMS.has(room_id) and ResourceLoader.exists(String(ROOMS[room_id]["scene"])):
		path = String(ROOMS[room_id]["scene"])
	return path


static func name_of(room_id: StringName) -> String:
	return String(ROOMS[room_id]["name"]) if ROOMS.has(room_id) else ""


static func hint_of(room_id: StringName) -> String:
	return String(ROOMS[room_id]["hint"]) if ROOMS.has(room_id) else ""


static func weight_of(room_id: StringName) -> float:
	return float(ROOMS[room_id]["weight"]) if ROOMS.has(room_id) else 0.0


static func allows_env(room_id: StringName) -> bool:
	return bool(ROOMS[room_id]["env"]) if ROOMS.has(room_id) else true


## Salas que podem aparecer nesta camada (e cuja cena existe): nas primeiras TUTORIAL_LAYERS
## camadas só as fáceis; depois, todas.
static func candidates(layer: int) -> Array:
	var out: Array = []
	var tutorial_only: bool = layer < TUTORIAL_LAYERS
	for room_id: StringName in ROOMS:
		var room: Dictionary = ROOMS[room_id]
		if tutorial_only and not bool(room.get("tutorial", false)):
			continue
		if ResourceLoader.exists(String(room["scene"])):
			out.append(room_id)
	return out
