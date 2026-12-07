# entities/player/states/dash.gd
extends PlayerState
## Dash horizontal curto, COM i-frames: nos primeiros `dash_iframes` s (até o fim do dash) a Hurtbox
## ignora qualquer golpe, em silêncio (sem pisca), e o sprite fica translúcido para o jogador ler
## que está intangível.
## Cancela o golpe corpo a corpo (decisão provisória): ao sair do estado Attack, o
## attack.gd chama cancel() no componente. A entrada neste estado é feita pelo Player
## (ver Player._physics_process), por isso nenhum outro estado precisa checar o botão.

## Cor do sprite enquanto está intangível (azulado e translúcido). Usa self_modulate para não
## brigar com o pisca de depois de um golpe, que mexe no modulate do nó Visual.
const GHOST_TINT: Color = Color(0.8, 0.95, 1.0, 0.5)

var _time_left: float = 0.0
var _direction: float = 1.0
var _iframes_left: float = 0.0

func enter() -> void:
	# Direção: a do input, se houver; senão, a que o Valtair está olhando.
	var input_x: float = Input.get_axis("move_left", "move_right")
	_direction = signf(input_x) if input_x != 0.0 else float(player.facing)
	player.update_facing_direction(_direction)

	_time_left = player.stats.dash_duration
	_iframes_left = minf(player.stats.dash_iframes, player.stats.dash_duration)
	_set_intangible(_iframes_left > 0.0)
	player.dash_cooldown_left = player.stats.dash_cooldown
	if not player.is_on_floor():
		player.air_dashes_left -= 1
	player.get_node("DashSFX").play()

func exit() -> void:
	_set_intangible(false)  # qualquer saída (dash acabou, dano, morte) devolve o corpo ao normal


func physics_update(delta: float) -> void:
	if _iframes_left > 0.0:
		_iframes_left -= delta
		if _iframes_left <= 0.0:
			_set_intangible(false)
	player.velocity.x = _direction * (player.stats.dash_distance / player.stats.dash_duration)

	# 0 = dash reto, sem cair durante ele.
	if player.stats.dash_gravity_multiplier <= 0.0:
		player.velocity.y = 0.0
	else:
		player.apply_gravity(delta * player.stats.dash_gravity_multiplier)

	_time_left -= delta
	if _time_left <= 0.0:
		if not player.is_on_floor():
			state_machine.transition_to("fall")
		elif Input.get_axis("move_left", "move_right") != 0.0:
			state_machine.transition_to("run")
		else:
			state_machine.transition_to("idle")
		return

	player.move_and_slide()


func _set_intangible(on: bool) -> void:
	player.hurtbox.hold_invulnerable(on)
	player.sprite.self_modulate = GHOST_TINT if on else Color.WHITE
