# entities/enemies/states/kick.gd
extends EnemyState
## Coice da Mula (GDD 9.2.2). Quem entra aqui é o Chase, quando o Valtair está colado nela
## (EnemyData.kick_range) na mesma altura. Ela vira as costas e chuta para trás:
##   STARTUP  = preparação curta (sprite alaranjado): o jogador lê e se afasta.
##   ACTIVE   = a hitbox liga ATRÁS dela, do lado do Valtair.
##   RECOVERY = parada e acinzentada.
## Reaproveita o AttackComponent da Mula trocando o AttackData só durante o coice (o da
## investida volta ao sair). Usa o mesmo cooldown de ataque: logo depois da investida ela
## não coiceia, então a janela de ataque na recuperação da investida continua segura.

const TELEGRAPH_COLOR: Color = Color(1.0, 0.45, 0.2)
const RECOVERY_COLOR: Color = Color(0.7, 0.7, 0.7)

## O AttackData do coice (dano, tempos). Atribuído no Inspetor (mula_kick.tres).
@export var attack_data: AttackData

var _saved_attack: AttackData


func enter() -> void:
	var side: int = 1
	if enemy.is_target_alive():
		side = 1 if enemy.get_target().global_position.x >= enemy.global_position.x else -1
	# O corpo vira as costas para o Valtair; a hitbox fica do lado dele (atrás do corpo).
	enemy.set_facing(-side)
	enemy.attack.set_facing(side)
	_saved_attack = enemy.attack.attack_data
	enemy.attack.attack_data = attack_data
	enemy.velocity.x = 0.0
	enemy.attack.start()


func exit() -> void:
	enemy.attack.cancel()
	enemy.attack.attack_data = _saved_attack
	enemy.sprite.modulate = Color.WHITE


func physics_update(delta: float) -> void:
	enemy.apply_gravity(delta)
	match enemy.attack.state:
		AttackComponent.State.ACTIVE:
			enemy.sprite.modulate = Color.WHITE
		AttackComponent.State.RECOVERY:
			enemy.sprite.modulate = RECOVERY_COLOR
		_:
			enemy.sprite.modulate = TELEGRAPH_COLOR
	enemy.velocity.x = move_toward(enemy.velocity.x, 0.0, enemy.data.friction * delta)
	enemy.attack.update(delta)
	enemy.move_and_slide()

	if not enemy.attack.is_attacking():
		enemy.attack_cooldown_left = enemy.data.attack_cooldown
		state_machine.transition_to("chase")
