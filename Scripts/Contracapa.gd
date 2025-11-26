extends Control

# Variáveis para a UI (conectadas via Inspector)
@export var icone_proxima: TextureButton   # Este é o botão "Voltar ao Início"
@export var icone_anterior: TextureButton  # Este é o botão "Anterior"
@export var icone_audio: TextureButton
@export var icone_audio_desativado: Texture2D 
@export var icone_audio_ativado: Texture2D 

# Referência para o Gerenciador de Ebook (o nó pai)
var gerenciador_ebook: Control

func _ready():
	# 1. Encontra o GerenciadorDeEbook
	gerenciador_ebook = get_parent() 

	# 2. Conexões de navegação
	if icone_proxima != null:
		# Correção: Usando Callable para conectar função
		icone_proxima.pressed.connect(Callable(self, "_on_voltar_ao_inicio_pressed"))
		icone_proxima.disabled = false
		
	if icone_anterior != null:
		# Correção: Usando Callable para conectar função
		icone_anterior.pressed.connect(Callable(self, "_on_voltar_pagina_pressed"))
		icone_anterior.disabled = false

	# 3. Configuração do Botão de Áudio
	if icone_audio != null:
		icone_audio.pressed.connect(Callable(self, "_on_icone_audio_pressed"))
		if gerenciador_ebook != null and gerenciador_ebook.has_method("audio_esta_ativo"):
			atualizar_icone_audio(gerenciador_ebook.audio_esta_ativo())

# --- Funções de Navegação ---

func _on_voltar_ao_inicio_pressed():
	if gerenciador_ebook != null and gerenciador_ebook.has_method("voltar_ao_inicio"):
		gerenciador_ebook.voltar_ao_inicio()

func _on_voltar_pagina_pressed():
	if gerenciador_ebook != null and gerenciador_ebook.has_method("voltar_pagina"):
		gerenciador_ebook.voltar_pagina()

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

# --- Função para o Gerenciador acessar o player de áudio ---

func obter_player_audio() -> AudioStreamPlayer:
	# Ajuste o nome do nó se for diferente de "Naracao_Contracapa"
	if is_instance_valid($Naracao_Contracapa):
		return $Naracao_Contracapa
	return null
