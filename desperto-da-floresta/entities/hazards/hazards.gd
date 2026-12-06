# entities/hazards/hazards.gd
class_name Hazards
extends RefCounted
## Desliga os perigos do cenário quando a sala é vencida, para nada interromper a escolha de
## relíquia (espinhos que teleportam o Valtair, brasas, poças de fogo...).
## Todo hazard entra no grupo "hazards" e tem um método `disarm()`:
##   - Spikes: inofensivos e esmaecidos;
##   - FireZone e BoitataEmber: somem.
## Só mexe nos que estão DENTRO da sala dada. Cair no vazio é outra proteção (ver ParkourRoom).


static func disarm_all(room: Node) -> void:
	if room == null or not room.is_inside_tree():
		return
	for hazard in room.get_tree().get_nodes_in_group(&"hazards"):
		if room.is_ancestor_of(hazard) and hazard.has_method(&"disarm"):
			hazard.call(&"disarm")
