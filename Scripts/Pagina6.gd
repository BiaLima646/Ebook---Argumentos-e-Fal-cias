extends Control

# Variáveis de Navegação e Áudio (conectadas via Inspector)
@export var icone_proxima: TextureButton
@export var icone_anterior: TextureButton
@export var icone_audio: TextureButton
@export var icone_audio_desativado: Texture2D
@export var icone_audio_ativado: Texture2D

# Variáveis de VÍDEO (conectadas via Inspector)
@export var video_player: VideoStreamPlayer
@export var botao_alternar_video: TextureButton 
@export var icone_play: Texture2D # Icone de Play (▶️)
@export var icone_pause: Texture2D # Icone de Pause (⏸️)
@export var video_stream_resource: VideoStream # Recurso do arquivo de vídeo

# Referência para o Gerenciador de Ebook
var gerenciador_ebook: Control

func _ready():
	gerenciador_ebook = get_parent()

	# --- Configuração de Navegação e Áudio (MANTER) ---
	if icone_proxima != null:
		icone_proxima.pressed.connect(avancar_pagina)
		icone_proxima.modulate.a = 1.0
		icone_proxima.disabled = false
		
	if icone_anterior != null:
		icone_anterior.pressed.connect(voltar_pagina)
		icone_anterior.modulate.a = 1.0
		icone_anterior.disabled = false

	if icone_audio != null:
		icone_audio.pressed.connect(_on_icone_audio_pressed)
		if gerenciador_ebook != null and gerenciador_ebook.has_method("audio_esta_ativo"):
			atualizar_icone_audio(gerenciador_ebook.audio_esta_ativo())

	# --- Configuração de Vídeo Local ---
	if video_player != null:
		
		# Força o carregamento do recurso de stream ao iniciar a página
		if video_stream_resource != null:
			video_player.stream = video_stream_resource
			print("Recurso de vídeo carregado no player.")
		else:
			push_error("ERRO: O recurso de vídeo (video_stream_resource) não está conectado!")
			
		# Conecta o sinal 'finished' para resetar
		video_player.finished.connect(_on_video_finished)
		
		if botao_alternar_video != null:
			botao_alternar_video.pressed.connect(_on_botao_alternar_video_pressed)
			
			# Garante que o ícone inicial seja PLAY
			if icone_play != null:
				botao_alternar_video.texture_normal = icone_play
			else:
				push_error("ERRO: icone_play não está conectado no Inspector no _ready!")


# --- Funções de Navegação (MANTER) ---
func avancar_pagina():
	if gerenciador_ebook != null and gerenciador_ebook.has_method("avancar_pagina"):
		gerenciador_ebook.avancar_pagina()

func voltar_pagina():
	if gerenciador_ebook != null and gerenciador_ebook.has_method("voltar_pagina"):
		gerenciador_ebook.voltar_pagina()

# --- Controle de VÍDEO (Play/Pause e Troca de Ícone) ---

func _on_botao_alternar_video_pressed():
	print("!!! BOTÃO CLICADO !!!")
	if video_player == null: return
	if botao_alternar_video == null: return

	# Reabre o stream se tiver sido perdido
	if video_player.stream == null and video_stream_resource != null:
		video_player.stream = video_stream_resource
		print("Stream de vídeo reaberto.")

	# --- ESTADO: SE ESTIVER TOCANDO E NÃO ESTIVER PAUSADO -> PAUSAR ---
	# Nota: Usamos is_playing() e is_paused() quando disponível.
	var esta_playing = video_player.is_playing()
	var esta_paused = false
	if "is_paused" in video_player:
		esta_paused = video_player.is_paused()
	# Se estiver tocando e não estiver pausado -> Pausar
	if esta_playing and not esta_paused:
		video_player.set_paused(true)
		if icone_play != null:
			botao_alternar_video.texture_normal = icone_play
			print("Ícone mudou para PLAY (▶️) — vídeo pausado")
		else:
			push_error("ERRO: icone_play não está conectado no Inspector!")
		return

	# --- ESTADO: SE ESTIVER PAUSADO -> RETOMAR SEM CHAMAR stop() ---
	if esta_paused:
		video_player.set_paused(false)
		# Garantir que play() seja chamado caso necessário (algumas versões/tipos de stream)
		if not video_player.is_playing():
			video_player.play()
		if icone_pause != null:
			botao_alternar_video.texture_normal = icone_pause
			print("Ícone mudou para PAUSE (⏸️) — vídeo retomado (despausado)")
		else:
			push_error("ERRO: icone_pause não está conectado no Inspector!")
		return

	# --- ESTADO: NÃO ESTÁ TOCANDO (stopped) -> INICIAR DO ZERO ---
	# Aqui usamos play() sem um stop() prévio
	if not esta_playing and not esta_paused:
		# Garante que tenha stream
		if video_player.stream == null and video_stream_resource != null:
			video_player.stream = video_stream_resource
			print("Stream atribuído antes de dar play.")
		video_player.play()
		if icone_pause != null:
			botao_alternar_video.texture_normal = icone_pause
			print("Ícone mudou para PAUSE (⏸️) — iniciando reprodução")
		else:
			push_error("ERRO: icone_pause não está conectado no Inspector!")
		return

		
	else:
		# 2. ESTADO: DAR PLAY / RETOMAR
		
		# ** NOVO: FORÇA REINÍCIO **
		video_player.stop() 
		video_player.play()
		
		print("Tentando retomar/iniciar o vídeo.")
		
		# MOSTRA o ícone de PAUSE.
		if icone_pause != null:
			# * VERIFIQUE ESTA LINHA: deve ser icone_pause para o PAUSE! *
			botao_alternar_video.texture_normal = icone_pause
			print("Ícone mudou para PAUSE (⏸️)")
		else:
			push_error("ERRO: icone_pause não está conectado no Inspector!")
			
			
# Função para resetar o vídeo ao final (Finished Signal)
func _on_video_finished():
	if video_player == null: return
	video_player.stop() # para garantir que terminou
	if botao_alternar_video != null and icone_play != null:
		botao_alternar_video.texture_normal = icone_play
	print("Vídeo concluído e visualização resetada.")



# --- Funções de Áudio Global (MANTER) ---

func _on_icone_audio_pressed():
	if gerenciador_ebook != null and gerenciador_ebook.has_method("alternar_audio"):
		gerenciador_ebook.alternar_audio()

func atualizar_icone_audio(audio_ativo: bool):
	if icone_audio != null and icone_audio_ativado != null and icone_audio_desativado != null:
		if audio_ativo:
			icone_audio.texture_normal = icone_audio_ativado
		else:
			icone_audio.texture_normal = icone_audio_desativado
