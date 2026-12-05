# entities/enemies/states/slam.gd
extends EnemyState
## Salto descendente do Curupira (GDD 9.4.2). Três fases:
##   WINDUP = agacha e se prepara: uma área no chão mostra ONDE ele vai pousar (acompanha o Valtair
##            e trava no salto; HitboxFX). Dá tempo de ler o ataque e de sair de lá.
##   AIR    = salta em arco até onde o Valtair ESTAVA no fim da preparação.
##   LAND   = ao pousar, a SlamAttack (AttackComponent chamado "SlamAttack") machuca uma área
##            ao redor; depois fica parado e acinzentado, a janela para o Valtair atacar.

const RECOVERY_COLOR: Color = Color(0.7, 0.7, 0.7)
## Se não pousar nesse tempo (preso em algo), considera que pousou.
const MAX_AIR_TIME: float = 1.6

enum Phase { WINDUP, AIR, LAND }

var _slam: AttackComponent
var _phase: Phase = Phase.WINDUP
var _time: float = 0.0
## A área de aviso no ponto de pouso, e a distância dela até a origem do Curupira.
var _zone: HitboxFX
var _zone_offset: Vector2 = Vector2.ZERO


func enter() -> void:
	_slam = enemy.get_node_or_null("SlamAttack") as AttackComponent
	if _slam == null:
		push_warning("Slam: o inimigo precisa de um AttackComponent chamado SlamAttack.")
		state_machine.transition_to("chase")
		return
	_phase = Phase.WINDUP
	_time = enemy.data.slam_windup
	enemy.velocity.x = 0.0
	_zone_offset = _slam.hitbox.global_position - enemy.global_position
	_zone = HitboxFX.spawn_zone(
		enemy.get_parent(),
		_zone_position(),
		HitboxFX.shape_size(_slam.hitbox),
		enemy.data.slam_windup
	)
	var sfx = enemy.get_node_or_null("PrepareSFX")
	if sfx != null:
		sfx.play()

func exit() -> void:
	if _slam != null:
		_slam.cancel()
	_end_zone()
	enemy.sprite.modulate = Color.WHITE


func physics_update(delta: float) -> void:
	enemy.apply_gravity(delta)

	match _phase:
		Phase.WINDUP:
			enemy.velocity.x = move_toward(enemy.velocity.x, 0.0, enemy.data.friction * delta)
			_face_target()
			if _zone != null:
				_zone.global_position = _zone_position()  # acompanha o Valtair até o salto
			_time -= delta
			if _time <= 0.0:
				_launch()
		Phase.AIR:
			_time += delta
			var landed: bool = enemy.is_on_floor() and enemy.velocity.y >= 0.0 and _time > 0.1
			if landed or _time > MAX_AIR_TIME:
				_land()
		Phase.LAND:
			enemy.velocity.x = move_toward(enemy.velocity.x, 0.0, enemy.data.friction * delta)
			_slam.update(delta)
			var recovering: bool = _slam.state == AttackComponent.State.RECOVERY
			enemy.sprite.modulate = RECOVERY_COLOR if recovering else Color.WHITE
			if not _slam.is_attacking():
				enemy.attack_cooldown_left = enemy.data.attack_cooldown
				state_machine.transition_to("chase")
				return

	enemy.move_and_slide()


func _face_target() -> void:
	if not enemy.is_target_alive():
		return
	var dx: float = enemy.get_target().global_position.x - enemy.global_position.x
	if absf(dx) > 2.0:
		enemy.set_facing(1 if dx > 0.0 else -1)


## Velocidade horizontal que faz o salto pousar em cima de onde o Valtair está agora.
func _aim_vx() -> float:
	var target_x: float = enemy.global_position.x
	if enemy.is_target_alive():
		target_x = enemy.get_target().global_position.x
	var max_vx: float = enemy.data.slam_max_air_speed
	return clampf((target_x - enemy.global_position.x) / _flight_time(), -max_vx, max_vx)


func _flight_time() -> float:
	return 2.0 * absf(enemy.data.slam_jump_speed) / enemy.data.gravity


## Onde ele vai pousar se saltasse agora (mesma conta do _launch): é onde a área de aviso fica.
func _zone_position() -> Vector2:
	var landing_x: float = enemy.global_position.x + _aim_vx() * _flight_time()
	return Vector2(landing_x, enemy.global_position.y) + _zone_offset


## Salta de modo a pousar em cima de onde o Valtair está agora.
func _launch() -> void:
	# A área de aviso fica parada no ponto de pouso durante o salto (só a preparação a move).
	enemy.velocity = Vector2(_aim_vx(), enemy.data.slam_jump_speed)
	enemy.sprite.modulate = Color.WHITE
	_phase = Phase.AIR
	_time = 0.0
	var sfx = enemy.get_node_or_null("JumpSFX")
	if sfx != null:
		sfx.play()


func _end_zone() -> void:
	if _zone != null:
		_zone.finish()
		_zone = null


func _land() -> void:
	_end_zone()
	enemy.velocity.x = 0.0
	_phase = Phase.LAND
	_slam.start()
	var sfx = enemy.get_node_or_null("SlamSFX")
	if sfx != null:
		sfx.play(0.7)
