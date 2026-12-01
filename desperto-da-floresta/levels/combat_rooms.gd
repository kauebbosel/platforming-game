# levels/combat_rooms.gd
class_name CombatRooms
extends RefCounted
## Catálogo das salas de combate. O MapLayout sorteia uma por nó de combate (campo "room"), o
## SceneManager guarda em RunState.combat_room e carrega a cena daqui. Cada sala é uma cena
## com o próprio desenho (plataformas, cipós, fossos, posição de cada inimigo).
##   min_layer / max_layer = em que camadas do mapa pode aparecer;  weight = peso no sorteio;
##   env = o mapa pode somar um ambiente aleatório (RoomModifier)? Falso nas salas que já têm
##         o cenário desenhado à mão.
## Para criar uma sala nova: faça a cena (copie uma de levels/rooms) e registre aqui.

const DEFAULT: StringName = &"clareira"

const ROOMS := {
	&"clareira": {
		"scene": "res://levels/combat_room.tscn", "name": "Clareira", "min_layer": 0, "weight": 2.0, "env": true,
		"hint": "",
	},
	&"duelo": {
		"scene": "res://levels/rooms/duelo.tscn", "name": "Duelo do Mapinguari", "min_layer": 0, "max_layer": 1, "weight": 2.0, "env": false,
		"hint": "Um Mapinguari sozinho: aprenda o ritmo dele.",
	},
	&"horda": {
		"scene": "res://levels/rooms/horda.tscn", "name": "Horda de Corpos Secos", "min_layer": 0, "max_layer": 1, "weight": 2.0, "env": false,
		"hint": "Corpos Secos em duas levas.",
	},
	&"atalaia": {
		"scene": "res://levels/rooms/atalaia.tscn", "name": "Atalaia da Cuca", "min_layer": 2, "weight": 2.0, "env": false,
		"hint": "Uma Cuca de guarda no alto; sobe a escada sob fogo.",
	},
	&"travessia": {
		"scene": "res://levels/rooms/travessia.tscn", "name": "Travessia", "min_layer": 2, "weight": 2.0, "env": false,
		"hint": "Espinhos no meio do caminho: use as pedras para cruzar.",
	},
	&"tanque": {
		"scene": "res://levels/rooms/tanque.tscn", "name": "Arena do Tanque", "min_layer": 2, "weight": 2.0, "env": false,
		"hint": "Mapinguari com escolta; use a plataforma central e os cipós.",
	},
	&"sanduiche": {
		"scene": "res://levels/rooms/sanduiche.tscn", "name": "Sanduíche", "min_layer": 2, "weight": 2.0, "env": false,
		"hint": "Mula no centro, Corpos Secos nas plataformas e espinhos embaixo.",
	},
	&"curral": {
		"scene": "res://levels/rooms/curral.tscn", "name": "Curral das Mulas", "min_layer": 3, "weight": 2.0, "env": false,
		"hint": "Duas Mulas e espinhos no chão.",
	},
	&"desfiladeiro": {
		"scene": "res://levels/rooms/desfiladeiro.tscn", "name": "Desfiladeiro", "min_layer": 3, "weight": 2.0, "env": false,
		"hint": "Duas rotas: o túnel baixo ou a passarela alta.",
	},
	&"corredor": {
		"scene": "res://levels/rooms/corredor.tscn", "name": "Corredor de Carga", "min_layer": 3, "weight": 2.0, "env": false,
		"hint": "A Mula manda no chão; o cipó leva à linha de tiro da Cuca.",
	},
	&"fosso": {
		"scene": "res://levels/rooms/fosso.tscn", "name": "Fosso Dividido", "min_layer": 3, "weight": 2.0, "env": false,
		"hint": "Mula e Mapinguari separados por um fosso de espinhos.",
	},
	&"emboscada": {
		"scene": "res://levels/rooms/emboscada.tscn", "name": "Emboscada em Dois Andares", "min_layer": 3, "weight": 2.0, "env": false,
		"hint": "Mapinguari embaixo, Cuca e Corpo Seco em cima.",
	},
	&"cerco": {
		"scene": "res://levels/rooms/cerco.tscn", "name": "Cerco de Brasas", "min_layer": 6, "weight": 2.0, "env": false,
		"hint": "Brasas caindo; cipós levam a um refúgio no alto.",
	},
	&"chamine": {
		"scene": "res://levels/rooms/chamine.tscn", "name": "Chaminé", "min_layer": 6, "weight": 2.0, "env": false,
		"hint": "Subida sob fogo cruzado, com chão de espinhos.",
	},
}


static func is_valid(room_id: StringName) -> bool:
	return ROOMS.has(room_id)


## Cena da sala. Se o id for inválido ou a cena ainda não existir, volta para a Clareira.
static func scene_of(room_id: StringName) -> String:
	var path: String = String(ROOMS[DEFAULT]["scene"])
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


## Salas que podem aparecer nesta camada (e cuja cena existe).
static func candidates(layer: int) -> Array:
	var out: Array = []
	for room_id: StringName in ROOMS:
		var room: Dictionary = ROOMS[room_id]
		if int(room["min_layer"]) <= layer and layer <= int(room.get("max_layer", 99)) and ResourceLoader.exists(String(room["scene"])):
			out.append(room_id)
	return out
