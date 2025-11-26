extends Control

# Variáveis de UI e Navegação (conectadas via Inspector)
@export var icone_proxima: TextureButton 
@export var icone_anterior: TextureButton 
@export var icone_audio: TextureButton
@export var icone_audio_desativado: Texture2D 
@export var icone_audio_ativado: Texture2D 

# Variáveis de Interação e Animação
@export var animacao_debate: AnimationPlayer
@export var botao_seu_barriga: TextureButton 
@export var botao_seu_madruga: TextureButton 

# REFERÊNCIA CORRIGIDA: Usa o nó raiz da reação (CenaReacaoAcerto)
@export var cena_reacao_acerto: Control 

# Variáveis de Controle
var gerenciador_ebook: Control
var acerto_concluido: bool = false # Impede múltiplas reações

# Referências internas para a animação de acerto
var animacao_joinha_player: AnimationPlayer = null

# ----------------------------------------------------------------------------------------------------
# --- Inicialização ---
# ----------------------------------------------------------------------------------------------------

func _ready():
	# 1. Encontra o GerenciadorDeEbook
	gerenciador_ebook = get_parent() 

	# 2. Conexões de Navegação
	if icone_proxima != null:
		icone_proxima.pressed.connect(avancar_pagina)
		# Desabilita o Próximo até o acerto
		icone_proxima.disabled = true 
		icone_proxima.modulate.a = 0.5 
		
	if icone_anterior != null:
		icone_anterior.pressed.connect(voltar_pagina)
		icone_anterior.modulate.a = 1.0
		icone_anterior.disabled = false

	# 3. Conexão do Botão de Áudio
	if icone_audio != null:
		icone_audio.pressed.connect(_on_icone_audio_pressed)
		if gerenciador_ebook != null and gerenciador_ebook.has_method("audio_esta_ativo"):
			atualizar_icone_audio(gerenciador_ebook.audio_esta_ativo())
	
	# 4. Iniciar a Animação de Discussão em loop
	if animacao_debate != null:
		animacao_debate.play("Discussao") 
	
	# 5. Conexões dos Botões de Interação
	if botao_seu_barriga != null:
		botao_seu_barriga.pressed.connect(_on_botao_seu_barriga_pressed)
	if botao_seu_madruga != null:
		botao_seu_madruga.pressed.connect(_on_botao_seu_madruga_pressed)
		
	# 6. Configuração da Animação de Acerto
	if cena_reacao_acerto != null:
		# Encontra a animação de Joinha dentro do nó CenaReacaoAcerto
		animacao_joinha_player = cena_reacao_acerto.find_child("AnimacaoJoinha", true) 
		# Torna o nó CenaReacaoAcerto invisível inicialmente
		cena_reacao_acerto.visible = false 
		
# ----------------------------------------------------------------------------------------------------
# --- Lógica de Interação ---
# ----------------------------------------------------------------------------------------------------

func _on_botao_seu_barriga_pressed():
	if acerto_concluido:
		return
		
	acerto_concluido = true
	print("Acerto! Exibindo animação de Joinha.")
	
	# 1. PARAR ANIMAÇÃO DE DEBATE E ÁUDIO
	if animacao_debate != null:
		animacao_debate.stop()
		
	if gerenciador_ebook != null and gerenciador_ebook.has_method("stop_audio_pagina"):
		gerenciador_ebook.stop_audio_pagina()
	
	# 2. DESABILITAR OS BOTÕES DE ESCOLHA
	if botao_seu_barriga != null:
		botao_seu_barriga.disabled = true
	if botao_seu_madruga != null:
		botao_seu_madruga.disabled = true
		
	# 3. INICIAR A ANIMAÇÃO DE REAÇÃO (JOINHA)
	if cena_reacao_acerto != null:
		cena_reacao_acerto.visible = true # Torna o container visível
		
		if animacao_joinha_player != null:
			# CHAMA A ANIMAÇÃO CORRETAMENTE
			animacao_joinha_player.play("Joinha")
			
			# Conecta para saber quando a animação acabou e liberar o avanço
			# O sinal só precisa ser conectado uma vez, mas reconectar é seguro
			if not animacao_joinha_player.animation_finished.is_connected(_on_animacao_joinha_finished):
				animacao_joinha_player.animation_finished.connect(_on_animacao_joinha_finished)
		else:
			push_error("ERRO: AnimationPlayer 'AnimacaoJoinha' não encontrado!")
			_on_animacao_joinha_finished("Joinha") # Em caso de erro, libera avanço
	else:
		_on_animacao_joinha_finished("Joinha") # Libera avanço se o nó estiver faltando


func _on_botao_seu_madruga_pressed():
	if acerto_concluido:
		return
		
	print("Erro: Falácia detectada! Tentando novamente.")
	# Efeito visual de erro (pisca em vermelho)
	if botao_seu_madruga != null:
		var tween = create_tween()
		tween.set_loops(2)
		tween.tween_property(botao_seu_madruga, "modulate", Color(1, 0.5, 0.5, 1), 0.1) 
		tween.tween_property(botao_seu_madruga, "modulate", Color(1, 1, 1, 1), 0.1) 


# ----------------------------------------------------------------------------------------------------
# --- Eventos da Animação de Reação ---
# ----------------------------------------------------------------------------------------------------

func _on_animacao_joinha_finished(anim_name: String):
	if anim_name == "Joinha":
		print("Animação de Joinha finalizada. Liberando navegação.")
		
		# Habilitar navegação para o botão "Próximo"
		if icone_proxima != null:
			icone_proxima.disabled = false
			icone_proxima.modulate.a = 1.0


# ----------------------------------------------------------------------------------------------------
# --- Funções de Navegação e Áudio ---
# ----------------------------------------------------------------------------------------------------

func avancar_pagina():
	# Só avança se o acerto tiver sido concluído e a animação de reação tiver terminado
	if acerto_concluido and gerenciador_ebook != null and gerenciador_ebook.has_method("avancar_pagina"):
		gerenciador_ebook.avancar_pagina()
	elif not acerto_concluido:
		print("Você deve primeiro acertar a falácia para avançar!")

func voltar_pagina():
	if name == "Contracapa" and gerenciador_ebook != null and gerenciador_ebook.has_method("voltar_ao_inicio"):
		gerenciador_ebook.voltar_ao_inicio()
	elif gerenciador_ebook != null and gerenciador_ebook.has_method("voltar_pagina"):
		gerenciador_ebook.voltar_pagina()

func _on_icone_audio_pressed():
	if gerenciador_ebook != null and gerenciador_ebook.has_method("alternar_audio"):
		gerenciador_ebook.alternar_audio()

func atualizar_icone_audio(audio_ativo: bool):
	if icone_audio != null and icone_audio_ativado != null and icone_audio_desativado != null:
		if audio_ativo:
			icone_audio.texture_normal = icone_audio_ativado
		else:
			icone_audio.texture_normal = icone_audio_desativado
