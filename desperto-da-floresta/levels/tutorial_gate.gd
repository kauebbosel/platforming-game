# levels/tutorial_gate.gd
class_name TutorialGate
extends StaticBody2D
## Barreira de pedra do tutorial: fecha o caminho até o jogador fazer a ação pedida. O
## TutorialRoom a abre (open) quando o passo termina. Visual: bloco de rocha do TileBlock.

@export var size: Vector2 = Vector2(32.0, 170.0)

var is_open: bool = false
var _shape: CollisionShape2D


func _ready() -> void:
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = size
	_shape = CollisionShape2D.new()
	_shape.shape = rect
	add_child(_shape)
	var tiles: TileBlock = TileBlock.new()
	tiles.style = TileBlock.Style.ROCHA
	tiles.width = size.x
	tiles.surface_y = -size.y / 2.0
	tiles.depth = size.y
	add_child(tiles)


## Some com um fade (o caminho fica livre na hora; o visual só desaparece em seguida).
func open() -> void:
	if is_open:
		return
	is_open = true
	_shape.set_deferred("disabled", true)
	var tween: Tween = create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.5)
	tween.tween_callback(queue_free)


## Para quando o jogador volta de um checkpoint: as barreiras já vencidas nem aparecem.
func open_instantly() -> void:
	is_open = true
	queue_free()
