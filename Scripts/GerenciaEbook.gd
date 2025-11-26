extends Control

# --- Dicionário Mapeando Páginas para Cenas ---
const CAMINHOS_PAGINAS = {
	1: "res://Cenas/Paginas/Capa.tscn",
	2: "res://Cenas/Paginas/Pagina2.tscn",
	3: "res://Cenas/Paginas/Pagina3.tscn",
	4: "res://Cenas/Paginas/Pagina4.tscn",
	5: "res://Cenas/Paginas/Pagina5.tscn",
	6: "res://Cenas/Paginas/Pagina6.tscn",
	7: "res://Cenas/Paginas/Pagina7.tscn",
	8: "res://Cenas/Paginas/contracapa.tscn"
}

# --- Dicionário Mapeando Páginas para Áudios ---
# 
const CAMINHOS_AUDIOS = {
	1: "res://Audios_Convertidos/Capa.ogg", 
	2: "res://Audios_Convertidos/Pagina2.ogg",
	3: "res://Audios_Convertidos/Pagina3.ogg",
	4: "res://Audios_Convertidos/AudioPagina4Adaptado.ogg",
	5: "res://Audios_Convertidos/AudioPagina5Adaptado.ogg",
	6: "res://Audios_Convertidos/Pagina6.ogg", 
	7: "res://Audios_Convertidos/Pagina7.ogg",  
	8: "res://Audios_Convertidos/Contracapa.ogg", 

}

# Variável de estado para rastrear a página atual
var pagina_atual: int = 1
var cena_atual: Node = null

# Estado global do áudio
var audio_ativo: bool = true

# Referência ao Player Único
var ebook_audio_player: AudioStreamPlayer = null

func _ready():
	
	ebook_audio_player = get_node_or_null("EbookAudioPlayer")
	if ebook_audio_player == null:
		push_error("ERRO CRÍTICO: Nó AudioStreamPlayer não encontrado. Verifique se o nome do nó é 'EbookAudioPlayer' na cena GerenciEbook.tscn.")
		return
		
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	carregar_pagina(pagina_atual)

# Função principal para carregar uma cena de página
func carregar_pagina(numero_pagina: int):
	# ... (código existente, sem alteração) ...
	if not CAMINHOS_PAGINAS.has(numero_pagina):
		print("Erro: A página %s não está definida no dicionário CAMINHOS_PAGINAS." % numero_pagina)
		return
		
	# 1. Pare o áudio da cena ATUAL
	if cena_atual != null and cena_atual.is_inside_tree():
		stop_audio_pagina() 
		cena_atual.queue_free()


	var caminho = CAMINHOS_PAGINAS[numero_pagina]
	var cena_nova_recurso = load(caminho)
	
	if cena_nova_recurso == null:
		print("Erro: Não foi possível carregar a cena do caminho: %s. Verifique se o nome do arquivo e da pasta estão corretos (case-sensitive)." % caminho)
		return

	var nova_cena_instancia = cena_nova_recurso.instantiate()

	add_child(nova_cena_instancia)
	cena_atual = nova_cena_instancia
	pagina_atual = numero_pagina
	
	print("Página carregada com sucesso: %s" % numero_pagina)
	
	if cena_atual is Control:
		cena_atual.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		
		# 2. Inicializa o áudio e o ícone APÓS o carregamento da cena
		_inicializar_audio_e_icone()


# Função para inicializar o áudio e o ícone após a cena estar pronta
func _inicializar_audio_e_icone():
	if cena_atual != null:
		# Envia o estado do áudio para atualizar o ícone da página
		if cena_atual.has_method("atualizar_icone_audio"):
			cena_atual.atualizar_icone_audio(audio_ativo)
			
		# NOVO: Carrega o Stream e Inicia a reprodução
		play_audio_pagina()


# --- Funções de Navegação Chamadas pelas Páginas ---

func avancar_pagina():
	var proxima_pagina = pagina_atual + 1
	if CAMINHOS_PAGINAS.has(proxima_pagina):
		carregar_pagina(proxima_pagina)
	else:
		print("Fim do eBook ou página %s ainda não criada." % proxima_pagina)

func voltar_pagina():
	var pagina_anterior = pagina_atual - 1
	if CAMINHOS_PAGINAS.has(pagina_anterior) and pagina_anterior >= 1:
		carregar_pagina(pagina_anterior)
	else:
		print("Você está na primeira página (Capa).")
		
# Chamado pela Contracapa para retornar à Página 1
func voltar_ao_inicio():
	print("Voltando à Capa (Página 1)...")
	carregar_pagina(1)
	
# --- Funções de Áudio (Global) ---

# Toca o áudio da cena atual se o áudio estiver ativo e não estiver tocando
func play_audio_pagina():
	# Checagem de segurança contra null
	if ebook_audio_player == null:
		push_error("Player de áudio não inicializado. Não é possível tocar o áudio.")
		return
		
	if CAMINHOS_AUDIOS.has(pagina_atual):
		var audio_path = CAMINHOS_AUDIOS[pagina_atual]
		
		# 1. Carrega o Stream do arquivo
		var audio_stream = load(audio_path)
		
		# 2. Atribui o stream ao player centralizado
		ebook_audio_player.stream = audio_stream
		
		if audio_ativo:
			# 3. Inicia a reprodução (se o áudio estiver ativo)
			if not ebook_audio_player.is_playing():
				ebook_audio_player.play()
	else:
		print("AVISO: Nenhuma narração encontrada para a página %s." % pagina_atual)


# Para o áudio da cena atual (usado para pausar ou na troca de página)
func stop_audio_pagina():
	# Checagem de segurança contra null
	if ebook_audio_player == null:
		return
		
	# Usa o player centralizado
	ebook_audio_player.stop()

# Chamado pelo botão Ativar/Desativar
func alternar_audio():
	audio_ativo = !audio_ativo
	print("Estado do Áudio: %s" % ("ATIVADO" if audio_ativo else "DESATIVADO"))
	
	# Checagem de segurança contra null
	if ebook_audio_player == null:
		return
		
	if audio_ativo:
		# Se ativado, tenta tocar o áudio da página atual
		play_audio_pagina()
	else:
		# Se desativado, para o player centralizado imediatamente
		ebook_audio_player.stop() 
	
	# Notifica a cena atual para mudar o ícone
	if cena_atual != null and cena_atual.has_method("atualizar_icone_audio"):
		cena_atual.atualizar_icone_audio(audio_ativo)

func audio_esta_ativo() -> bool:
	return audio_ativo
