extends AudioStreamPlayer

func play_music(music: AudioStream) -> void:
	if stream == music and playing:
		return

	stream = music
	play()

func stop_music() -> void:
	stop()
