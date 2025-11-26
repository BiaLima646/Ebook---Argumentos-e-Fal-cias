extends Control

# Variáveis para a UI (conectadas no Inspector)
@export var icone_proxima: TextureButton 
@export var icone_anterior: TextureButton 
@export var icone_audio: TextureButton
@export var icone_audio_desativado: Texture2D # Conecte o ícone de 'mudo' no Inspector
@export var icone_audio_ativado: Texture2D # Conecte o ícone de 'som' no Inspector

# Referência para o Gerenciador de Ebook (o nó pai)
var gerenciador_ebook: Control

func _ready():
	# 1. Encontra o GerenciadorDeEbook
	gerenciador_ebook = get_parent() 

	# 2. Configura o botão Próxima (deve estar sempre habilitado na Capa)
	if icone_proxima != null:
		icone_proxima.pressed.connect(Callable(self, "avancar_pagina"))
		icone_proxima.disabled = false

	# 3. Configura o botão Anterior (deve estar oculto/desabilitado na Capa)
	if icone_anterior != null:
		icone_anterior.modulate.a = 0.0 # Torna transparente
		icone_anterior.disabled = true
		
	# 4. Configura o botão de Áudio
	if icone_audio != null:
		icone_audio.pressed.connect(Callable(self, "_on_icone_audio_pressed"))
		# Define o estado inicial do ícone (sincroniza com o Gerenciador)
		if gerenciador_ebook != null and gerenciador_ebook.has_method("audio_esta_ativo"):
			atualizar_icone_audio(gerenciador_ebook.audio_esta_ativo())
			
	print("Página Capa carregada.")

# --- Funções de Navegação ---

func avancar_pagina():
	if gerenciador_ebook != null and gerenciador_ebook.has_method("avancar_pagina"):
		gerenciador_ebook.avancar_pagina()

func voltar_pagina():
	# Não deve fazer nada na Capa
	pass

# --- Funções de Áudio da UI ---

func _on_icone_audio_pressed():
	if gerenciador_ebook != null and gerenciador_ebook.has_method("alternar_audio"):
		gerenciador_ebook.alternar_audio()

# Chamado pelo GerenciadorDeEbook para atualizar a UI
func atualizar_icone_audio(audio_ativo: bool):
	if icone_audio != null and icone_audio_ativado != null and icone_audio_desativado != null:
		if audio_ativo:
			icone_audio.texture_normal = icone_audio_ativado
			icone_audio.tooltip_text = "Desativar Áudio"
		else:
			icone_audio.texture_normal = icone_audio_desativado
			icone_audio.tooltip_text = "Ativar Áudio"

# OBS: Não é mais necessário obter_player_audio()
