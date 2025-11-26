extends Control

# Variáveis para a UI (conectadas via Inspector)
@export var icone_proxima: TextureButton
@export var icone_anterior: TextureButton
@export var icone_audio: TextureButton
@export var icone_audio_desativado: Texture2D
@export var icone_audio_ativado: Texture2D

# --- Variáveis para a Interação de Arrastar e Soltar ---
@export var premissa_1: Control # Bloco 'Todos os seres humanos são mortais'
@export var premissa_2: Control # Bloco 'Sócrates é um ser humano'
@export var barra_container: Node2D
# Certifique-se de que DropZone_P1 e DropZone_P2 são nós do tipo Control ou Area2D,
# e que eles estão com o tipo correto no Inspector. A lógica atual usa métodos de Control.
@export var drop_zone_p1: Control 
@export var drop_zone_p2: Control 

# Referência para o Gerenciador de Ebook (o nó pai)
var gerenciador_ebook: Control

# Estado da Interação
var premissas_no_lugar: int = 0
var arrastando: bool = false
var bloco_arrastado: Control = null
var pos_inicial_p1: Vector2
var pos_inicial_p2: Vector2

# Rastreamento para impedir arrastes duplicados e retornos
var premissa1_colocada: bool = false
var premissa2_colocada: bool = false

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

	# --- Configuração da Interação ---
	if premissa_1 != null:
		pos_inicial_p1 = premissa_1.position
	if premissa_2 != null:
		pos_inicial_p2 = premissa_2.position
		
	# Inicia a Balança Desequilibrada
	if barra_container != null:
		barra_container.rotation_degrees = -16.0 

# --- Funções de Arrastar e Soltar ---

func _input(event):
	# 1. Lógica de Soltar
	if arrastando:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			soltar_bloco()

	# 2. Lógica de Iniciar o Arraste
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		
		# Inicia arraste se o clique foi na Premissa 1 E ela NÃO está colocada
		if premissa_1 != null and not premissa1_colocada and premissa_1.get_global_rect().has_point(event.global_position):
			self.iniciar_arraste(premissa_1)
		
		# Inicia arraste se o clique foi na Premissa 2 E ela NÃO está colocada
		elif premissa_2 != null and not premissa2_colocada and premissa_2.get_global_rect().has_point(event.global_position):
			self.iniciar_arraste(premissa_2)

func iniciar_arraste(bloco: Control):
	arrastando = true
	bloco_arrastado = bloco
	# Traz para a frente (z-index)
	bloco_arrastado.get_parent().move_child(bloco_arrastado, get_child_count() - 1)

func _process(_delta): 
	if arrastando and bloco_arrastado != null:
		# Centraliza o bloco sob o cursor
		bloco_arrastado.global_position = get_global_mouse_position() - (bloco_arrastado.size / 2)

func soltar_bloco():
	if bloco_arrastado == null:
		return

	arrastando = false
	var soltou_na_drop_zone: bool = false
	var zona_alvo: Control = null # Explicitamente Control para uso de get_global_rect()

	# Verifica a Drop Zone 1
	if drop_zone_p1 != null and drop_zone_p1.get_global_rect().has_point(get_global_mouse_position()):
		zona_alvo = drop_zone_p1
		soltou_na_drop_zone = true
		
	# Verifica a Drop Zone 2
	elif drop_zone_p2 != null and drop_zone_p2.get_global_rect().has_point(get_global_mouse_position()):
		zona_alvo = drop_zone_p2
		soltou_na_drop_zone = true
		
	# Reposiciona o bloco
	if soltou_na_drop_zone:
		self.colocar_bloco_na_zona(bloco_arrastado, zona_alvo)
	else:
		# Retorna à posição original se soltar fora E se não estiver 'colocado'
		if bloco_arrastado == premissa_1 and not premissa1_colocada:
			bloco_arrastado.position = pos_inicial_p1
		elif bloco_arrastado == premissa_2 and not premissa2_colocada:
			bloco_arrastado.position = pos_inicial_p2
			
	bloco_arrastado = null

func colocar_bloco_na_zona(bloco: Control, zona: Control):
	
	# SÓ POSICIONA E CONTA SE O BLOCO AINDA NÃO FOI COLOCADO.
	# Lógica corrigida para o erro de indentação "Expected indented block".
	if (bloco == premissa_1 and not premissa1_colocada) or \
	   (bloco == premissa_2 and not premissa2_colocada):
		
		# Reposiciona o bloco no centro da Drop Zone
		var centro_zona = zona.global_position + (zona.size / 2)
		bloco.global_position = centro_zona - (bloco.size / 2)
		
		# Marca a premissa como colocada
		if bloco == premissa_1:
			premissa1_colocada = true
		elif bloco == premissa_2:
			premissa2_colocada = true
		
		premissas_no_lugar += 1
		
		# LINHA CRUCIAL: Impede que o bloco seja arrastado novamente e fixe sua posição
		bloco.mouse_filter = Control.MOUSE_FILTER_IGNORE
		
		if premissas_no_lugar == 2:
			equilibrar_balanca()

# --- Funções de Animação ---

func equilibrar_balanca():
	if barra_container == null:
		return
		
	# Cria um NOVO Tween local para a ANIMAÇÃO DE EQUILÍBRIO
	var novo_tween = create_tween()
	novo_tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	
	# Anima a rotação de -16.0 para -1.2 graus (Equilíbrio) em 1.0 segundo
	novo_tween.tween_property(barra_container, "rotation_degrees", -1.2, 1.0)
	print("Balança Equilibrada: Conclusão suportada pelas Premissas.")

# --- Funções de Navegação e Áudio (existentes) ---

func avancar_pagina():
	if gerenciador_ebook != null and gerenciador_ebook.has_method("avancar_pagina"):
		gerenciador_ebook.avancar_pagina()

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
