# entities/player/states/climb.gd
extends PlayerState
## Subir e descer em cipós. [W] sobe, [S] desce, [Espaço] solta o cipó com um pulo (e dá para
## pular para o lado segurando A/D), [Shift] (dash) também solta. Ao chegar no topo o Valtair
## sobe para a plataforma; ao chegar embaixo, cai ou pousa no chão.
## Quem inicia este estado é o Player (_try_start_climb), perto de um Vine.

const CLIMB_SPEED: float = 70.0
## Impulso para cima ao chegar no topo, para passar da borda da plataforma.
const TOP_HOP: float = -90.0
## Tempo em que não dá para agarrar o cipó de novo depois de soltá-lo.
const REGRAB_COOLDOWN: float = 0.3

## Animação de subir: 9 quadros de 48x48 lado a lado. Só toca enquanto o Valtair se mexe no cipó
## (parado, o quadro fica congelado); descendo, toca ao contrário.
const SHEET: Texture2D = preload("res://assets/art/anim/valtair_subindo_cipo.png")
const SHEET_FRAMES: int = 9
const SHEET_FPS: float = 10.0
## Os pés estão na linha 40 da célula de 48x48: sobe 16 para ficarem na origem do Valtair.
const SHEET_OFFSET: Vector2 = Vector2(0.0, -16.0)

var _vine: Node2D
var _anim_time: float = 0.0
# O sprite normal do Valtair (imagem única), guardado para devolver ao sair do cipó.
var _saved_texture: Texture2D
var _saved_hframes: int = 1
var _saved_vframes: int = 1
var _saved_frame: int = 0
var _saved_offset: Vector2 = Vector2.ZERO


func enter() -> void:
	_vine = player.nearby_vine
	player.velocity = Vector2.ZERO
	player.jump_cut_available = false
	player.air_dashes_left = player.stats.max_air_dashes
	if _vine != null:
		player.global_position.x = _vine.global_position.x
	# Começou a descer em cima de uma plataforma fina: atravessa ela para poder descer.
	if player.is_on_floor() and Input.is_action_pressed(&"move_down"):
		player.drop_through_floor(0.45)
	_start_animation()


func exit() -> void:
	player.climb_regrab_left = REGRAB_COOLDOWN
	_stop_animation()


func physics_update(delta: float) -> void:
	if _vine == null or not is_instance_valid(_vine) or player.nearby_vine != _vine:
		state_machine.transition_to("fall")
		return

	if Input.is_action_just_pressed(&"jump"):
		state_machine.transition_to("jump")  # o estado Jump dá o pulo e aceita A/D no ar
		return

	var dir: float = Input.get_axis(&"move_up", &"move_down")
	player.velocity = Vector2(0.0, dir * CLIMB_SPEED)
	player.move_and_slide()
	_animate(dir, delta)

	var feet_y: float = player.global_position.y
	if dir < 0.0 and feet_y <= _vine.get_top_y():
		player.velocity = Vector2(0.0, TOP_HOP)
		state_machine.transition_to("fall")
	elif dir > 0.0 and (feet_y >= _vine.get_bottom_y() or player.is_on_floor()):
		state_machine.transition_to("fall" if not player.is_on_floor() else "idle")


## Troca a imagem única do Valtair pela folha de subir cipó.
func _start_animation() -> void:
	var sprite: Sprite2D = player.sprite
	_saved_texture = sprite.texture
	_saved_hframes = sprite.hframes
	_saved_vframes = sprite.vframes
	_saved_frame = sprite.frame
	_saved_offset = sprite.offset
	_anim_time = 0.0
	sprite.texture = SHEET
	sprite.hframes = SHEET_FRAMES
	sprite.vframes = 1
	sprite.frame = 0
	sprite.offset = SHEET_OFFSET


## Devolve a imagem normal (também quando o estado acaba por pulo, queda, dano ou morte).
func _stop_animation() -> void:
	var sprite: Sprite2D = player.sprite
	if _saved_texture == null:
		return
	sprite.texture = _saved_texture
	sprite.hframes = _saved_hframes
	sprite.vframes = _saved_vframes
	sprite.frame = _saved_frame
	sprite.offset = _saved_offset
	_saved_texture = null


func _animate(dir: float, delta: float) -> void:
	if is_zero_approx(dir):
		return  # parado no cipó: o quadro fica congelado
	_anim_time += delta
	var step: int = int(_anim_time * SHEET_FPS) % SHEET_FRAMES
	player.sprite.frame = step if dir < 0.0 else SHEET_FRAMES - 1 - step
