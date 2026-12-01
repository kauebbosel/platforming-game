# entities/hazards/platform_burn.gd
class_name PlatformBurn
extends Node
## Plataforma que pega fogo: pisca em laranja (aviso), fica escura e SEM colisão por um tempo e
## depois volta. Uso: PlatformBurn.ignite(plataforma, aviso, tempo_apagada).
## A plataforma é um StaticBody2D; o efeito liga/desliga os CollisionShape2D filhos e mexe no
## `modulate` dela. Quem estiver em cima na hora que ela some simplesmente cai.

const BURNING_META: StringName = &"burning"
const COLOR_WARNING: Color = Color(1.0, 0.45, 0.2)
const COLOR_BURNT: Color = Color(0.35, 0.12, 0.08, 0.3)

var _platform: StaticBody2D


static func is_burning(platform: Node) -> bool:
	return platform != null and platform.has_meta(BURNING_META)


static func ignite(platform: StaticBody2D, warning: float, down_time: float) -> void:
	if platform == null or is_burning(platform):
		return
	platform.set_meta(BURNING_META, true)
	var burn: PlatformBurn = PlatformBurn.new()
	burn.name = "PlatformBurn"
	platform.add_child(burn)
	burn._run(platform, warning, down_time)


func _run(platform: StaticBody2D, warning: float, down_time: float) -> void:
	_platform = platform
	var tween: Tween = create_tween()
	var flashes: int = maxi(1, int(warning / 0.2))
	for i in flashes:
		tween.tween_property(platform, "modulate", COLOR_WARNING, 0.1)
		tween.tween_property(platform, "modulate", Color.WHITE, 0.1)
	tween.tween_callback(_burn_out)
	tween.tween_interval(down_time)
	tween.tween_callback(_restore)


func _burn_out() -> void:
	_set_collision(false)
	_platform.modulate = COLOR_BURNT


func _restore() -> void:
	_set_collision(true)
	_platform.remove_meta(BURNING_META)
	var tween: Tween = create_tween()
	tween.tween_property(_platform, "modulate", Color.WHITE, 0.3)
	tween.tween_callback(queue_free)


func _set_collision(enabled: bool) -> void:
	for child in _platform.get_children():
		var shape: CollisionShape2D = child as CollisionShape2D
		if shape != null:
			shape.set_deferred("disabled", not enabled)
