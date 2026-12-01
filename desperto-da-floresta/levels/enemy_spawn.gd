# levels/enemy_spawn.gd
class_name EnemySpawn
extends Marker2D
## Ponto de nascimento de UM inimigo numa sala de combate. Coloque dentro do nó "Spawns"
## da sala e escolha o inimigo no Inspetor (Enemy Scene). A posição do ponto é onde o
## inimigo nasce, então um voador vai mais alto que um inimigo de chão.
## Se Enemy Scene ficar vazio, vale o Enemy Scene padrão da própria sala.

@export var enemy_scene: PackedScene

## Leva em que nasce (0 = ao entrar na sala). A leva N+1 vem quando os vivos (contando quem ainda
## vai nascer) caem a CombatRoom.wave_trigger_alive ou menos, ou antes, por `trigger_x`.
@export var wave: int = 0
## Atraso (s) entre a leva ser liberada (ou a sala começar, na leva 0) e o aviso de nascimento.
@export var delay: float = 0.0
## Leva > 0: nasce assim que o Valtair passar deste x (mundo). -1 = só pela regra de vivos.
@export var trigger_x: float = -1.0
