extends Control

# Variáveis para a UI (conectadas via Inspector)
@export var icone_proxima: TextureButton 
@export var icone_anterior: TextureButton 
@export var icone_audio: TextureButton
@export var icone_audio_desativado: Texture2D 
@export var icone_audio_ativado: Texture2D 

# --- Variáveis para Interação (Conectar no Inspetor) ---
@export var container_valido: Control # ContainerArgVal
@export var label_conteudo_valido: Label # LabelConteudoValido (Texto original)
@export var label_forma_valido: Label # LabelFormaValido (Fórmula)
@export var particles_valido: GPUParticles2D # Para dispersão do conteúdo válido

@export var container_invalido: Control # ContainerArgInv
@export var label_conteudo_invalido: Label # LabelConteudoInvalido (Texto original)
@export var label_forma_invalido: Label # LabelFormaInvalido (Fórmula)
@export var rachadura: TextureRect # Rachadura (do argumento inválido)
@export var particles_invalido: GPUParticles2D # Para dispersão do conteúdo inválido

# --- Variáveis para Foco e Fading (Conectar no Inspetor) ---
# Contém Título, Número, etc.
@export var header_container: Control 
# Contém o texto introdutório da página e as caixas de instruções
@export var texto_instrucoes: Control 
# Partículas que saem da linha da rachadura (vapor/falha)
@export var particles_rachadura: GPUParticles2D 

# Variável de estado para rastrear qual container está sendo tocado/segurado
var container_sendo_tocado: Control = null
# Usado para simular o "rachar" suave do argumento inválido
var tween_rachadura: Tween = null
# --------------------------------------------------------

# Referência para o Gerenciador de Ebook (o nó pai)
var gerenciador_ebook: Control

func _ready():
	# 1. Encontra o GerenciadorDeEbook
	gerenciador_ebook = get_parent() 

	# 2. Conexões de navegação
	if icone_proxima != null:
		icone_proxima.pressed.connect(avancar_pagina)
		icone_proxima.modulate.a = 1.0 
		icone_proxima.disabled = false
		
	if icone_anterior != null:
		icone_anterior.pressed.connect(voltar_pagina)
		icone_anterior.modulate.a = 1.0 
		icone_anterior.disabled = false

	# 3. Configuração do Botão de Áudio
	if icone_audio != null:
		icone_audio.pressed.connect(_on_icone_audio_pressed)
		if gerenciador_ebook != null and gerenciador_ebook.has_method("audio_esta_ativo"):
			atualizar_icone_audio(gerenciador_ebook.audio_esta_ativo())
			
	# Configuração inicial: garantir que a rachadura comece invisível (modulate.a = 0)
	if rachadura:
		rachadura.modulate.a = 0.0
		# Garante que o nó da Rachadura comece invisível, não apenas transparente
		rachadura.visible = false


# --- Funções de Navegação e Áudio ---

func avancar_pagina():
	if gerenciador_ebook != null and gerenciador_ebook.has_method("avancar_pagina"):
		gerenciador_ebook.avancar_pagina()

func voltar_pagina():
	if gerenciador_ebook != null and gerenciador_ebook.has_method("voltar_pagina"):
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

# =========================================================
# --- LÓGICA DE FOCO VISUAL (ALPHA = 0.0 PARA DESAPARECER) ---
# =========================================================

# Função para desbotar a interface para focar no argumento inválido
func animar_foco_ui(focar_no_invalido: bool):
	# Cria um Tween para gerenciar a animação
	var foco_tween = create_tween().set_trans(Tween.TRANS_LINEAR).set_ease(Tween.EASE_IN_OUT)
	var opacidade_foco = 0.0 # Alterado para 0.0: Desaparece completamente
	var opacidade_normal = 1.0
	var duracao = 0.4
	
	# Determina o nível de opacidade alvo
	var target_alpha = opacidade_foco if focar_no_invalido else opacidade_normal

	# 1. Desbota o Header
	if header_container:
		foco_tween.tween_property(header_container, "modulate:a", target_alpha, duracao)

	# 2. Desbota o Argumento Válido
	if container_valido:
		foco_tween.tween_property(container_valido, "modulate:a", target_alpha, duracao)

	# 3. Desbota Textos e Instruções (Texto Principal)
	if texto_instrucoes:
		foco_tween.tween_property(texto_instrucoes, "modulate:a", target_alpha, duracao)
		
	# 4. Assegura que o Container Inválido (o foco) tenha opacidade total
	if container_invalido:
		foco_tween.tween_property(container_invalido, "modulate:a", opacidade_normal, duracao)


# =========================================================
# --- LÓGICA DE INTERAÇÃO "Tocar e Segurar" (COMPLETA) ---
# =========================================================

func alternar_visualizacao(tipo_argumento: String, segurando: bool):
	if tipo_argumento == "valido":
		# Garante que o foco da UI seja desfeito se o argumento válido for tocado
		if segurando:
			animar_foco_ui(false) 
		
		# Argumento Válido: Mostra a forma sólida e oculta o conteúdo
		if label_conteudo_valido:
			label_conteudo_valido.visible = not segurando
		if label_forma_valido:
			label_forma_valido.visible = segurando
		
		# Animação: Dispersão do Conteúdo Válido
		if particles_valido:
			particles_valido.emitting = segurando 
		
	elif tipo_argumento == "invalido":
		
		# Chama a função de foco
		animar_foco_ui(segurando) 

		# Argumento Inválido: Mostra a forma rachada (e rachadura) e oculta o conteúdo
		if label_conteudo_invalido:
			label_conteudo_invalido.visible = not segurando
		if label_forma_invalido:
			label_forma_invalido.visible = segurando
		
		# Animação 1: Dispersão do Conteúdo Inválido (matéria volátil)
		if particles_invalido:
			particles_invalido.emitting = segurando 
			
		# Animação 2: Partículas saindo da Rachadura
		if particles_rachadura:
			particles_rachadura.emitting = segurando 

		# Animação 3: Rachadura (Tween)
		if rachadura:
			if tween_rachadura and tween_rachadura.is_valid():
				tween_rachadura.kill()
			
			if segurando:
				# Aparece a rachadura e inicia o fade in
				rachadura.visible = true 
				tween_rachadura = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
				tween_rachadura.tween_property(rachadura, "modulate:a", 1.0, 0.5) 
			else:
				# Desaparece a rachadura e faz o fade out
				tween_rachadura = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
				tween_rachadura.tween_property(rachadura, "modulate:a", 0.0, 0.3)
				# Após o fade out, desliga o nó
				tween_rachadura.tween_callback(func(): rachadura.visible = false) 


# Função conectada ao sinal 'gui_input' do ContainerArgValido
func _on_container_arg_valido_gui_input(event: InputEvent):
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		if event.is_pressed():
			container_sendo_tocado = container_valido
			alternar_visualizacao("valido", true)
			get_viewport().set_input_as_handled() 
		elif event.is_released():
			if container_sendo_tocado == container_valido:
				alternar_visualizacao("valido", false)
				container_sendo_tocado = null


# Função conectada ao sinal 'gui_input' do ContainerArgInvalido
func _on_container_arg_invalido_gui_input(event: InputEvent):
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		if event.is_pressed():
			container_sendo_tocado = container_invalido
			alternar_visualizacao("invalido", true)
			get_viewport().set_input_as_handled()
		elif event.is_released():
			if container_sendo_tocado == container_invalido:
				alternar_visualizacao("invalido", false)
				container_sendo_tocado = null
