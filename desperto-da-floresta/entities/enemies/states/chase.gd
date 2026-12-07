# entities/enemies/states/chase.gd
extends EnemyState
## Anda em linha reta até o Valtair, sem flanquear. Ao chegar no alcance, para e ataca
## (se o cooldown deixar). Uma vez que percebeu, só desiste se o Valtair morrer.

## Perto demais do centro do alvo, não troca o lado (evita ficar virando).
const FACING_DEADZONE: float = 2.0


func physics_update(delta: float) -> void:
	enemy.apply_gravity(delta)

	if not enemy.is_target_alive():
		state_machine.transition_to("idle")
		return

	var target: Node2D = enemy.get_target()
	var offset: Vector2 = target.global_position - enemy.global_position
	# Para onde correr: com chase_lead_time > 0 ele mira onde o alvo estará (interceptar).
	var aim_x: float = offset.x
	if enemy.data.chase_lead_time > 0.0 and target is CharacterBody2D:
		aim_x += (target as CharacterBody2D).velocity.x * enemy.data.chase_lead_time
	if absf(aim_x) > FACING_DEADZONE:
		enemy.set_facing(1 if aim_x > 0.0 else -1)

	if absf(offset.x) <= enemy.data.attack_range:
		enemy.velocity.x = move_toward(enemy.velocity.x, 0.0, enemy.data.friction * delta)
		var level: bool = absf(offset.y) <= enemy.data.attack_vertical_range
		if level and enemy.attack_cooldown_left <= 0.0 and not enemy.attack_locked:
			# Colado nele: coice em vez do ataque normal (só quem tem kick_range, a Mula).
			var use_kick: bool = enemy.data.kick_range > 0.0 and absf(offset.x) <= enemy.data.kick_range
			state_machine.transition_to(enemy.data.kick_state if use_kick else enemy.data.attack_state)
			return
	else:
		# Inimigo de chão para na borda de plataformas e fossos (não anda no vazio).
		if enemy.has_ground_ahead(enemy.facing):
			enemy.velocity.x = enemy.facing * enemy.data.move_speed
		else:
			enemy.velocity.x = move_toward(enemy.velocity.x, 0.0, enemy.data.friction * delta)

	enemy.move_and_slide()
	update_walk_sfx()
	
func update_walk_sfx() -> void:
	var walk_sfx = enemy.get_node_or_null("WalkSFX")

	if walk_sfx == null:
		return

	if absf(enemy.velocity.x) > 1.0 and not enemy.is_dead():
		if not walk_sfx.playing:
			walk_sfx.play()
	else:
		walk_sfx.stop()


