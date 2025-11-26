extends Control

# --- Exportações e On-ready Variáveis ---
@export var icone_proxima: TextureButton
@export var icone_anterior: TextureButton
@export var icone_audio: TextureButton
@export var icone_audio_desativado: Texture2D
@export var icone_audio_ativado: Texture2D

# --- VARIÁVEIS DE INTERAÇÃO ---
@export var animacao_pensamento_a: AnimationPlayer
@export var animacao_pensamento_b: AnimationPlayer

# --- BALÕES DE FALA (OS QUE DEVEM SUMIR) ---
@export var balao_a: CanvasItem
@export var balao_b: CanvasItem

# Variáveis de estado
var gerenciador_ebook = null
var falacia_derrubada = false
var pagina_passada = false

# Variáveis de rastreamento de interação
var interacao_a_concluida: bool = false # Zoom no Candidato A (Acerto)
var interacao_b_concluida: bool = false # Zoom no Candidato B (Falácia)

# --- Variáveis de Controle de Pinça ---
var toques_ativos: Dictionary = {}
var distancia_inicial: float = -1.0 
var _polling_pincha_ativo: bool = true
var _ultima_distancia_pinch: float = -1.0
var _pinch_debounce_tempo: float = 0.25
var _ultimo_pinch_tempo: float = -999.0
var _last_pinch_center: Vector2 = Vector2(-1, -1)
var _pinch_marker_time: float = 0.0 
const PINCH_MARKER_DURATION := 1.2
var _balao_em_uso: CanvasItem = null

# caminhos (corrigido)
@onready var candidato_b_area: Area2D = $ConteudoContainer/CorpoDaPagina/AreaInterativa/ControleDebate/Area2DCandidatoB
# O espantalho pai é o PanelContainer, que será removido no final
@onready var espantalho_pai: Node = $ConteudoContainer/CorpoDaPagina/AreaInterativa/PanelContainer 
@onready var candidato_a_area: Area2D = $ConteudoContainer/CorpoDaPagina/AreaInterativa/ControleDebate/Area2DCandidatoA

var animador = null

# --- Parâmetros Físicos / Temporais AJUSTADOS ---
# Reduza o impulso gradual para compensar a gravidade/massa
const IMPULSO_FORCA := 150.0
const IMPULSO_GRADUAL := 10.0 # Reduzido para queda mais lenta
const DELAY_ENTRE_PARTES := 0.25
const DELAY_ENTRE_CICLOS := 0.1

# ordem manual opcional (nomes) - Ajuste para seus nomes exatos
var ORDEM_PARTES = ["Cabeca", "BracoEsq", "BracoDir", "Corpo"]

# caches e flags
var partes = []
var estados_iniciais = []
var queda_iniciada = false
var queda_completa = false
var contador_iteracoes = 0
var timer_proxima_rodada = null

# ---------- Inicialização ----------
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS

	print_debug("\n===== DEBUG: AnimationPlayers de Pensamento =====")
	if animacao_pensamento_a != null:
		print_debug("animacao_pensamento_a: " + str(animacao_pensamento_a.get_path()) + " => " + str(animacao_pensamento_a.get_animation_list()))
	else:
		print_debug("animacao_pensamento_a == null")
	if animacao_pensamento_b != null:
		print_debug("animacao_pensamento_b: " + str(animacao_pensamento_b.get_path()) + " => " + str(animacao_pensamento_b.get_animation_list()))
	else:
		print_debug("animacao_pensamento_b == null")
	print_debug("===== FIM DEBUG AnimationPlayers =====\n")

	gerenciador_ebook = get_parent()

	if espantalho_pai != null and espantalho_pai is Control:
		espantalho_pai.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if espantalho_pai != null and espantalho_pai.has_node("AnimadorEspantalho"):
		animador = espantalho_pai.get_node("AnimadorEspantalho")

	if not _validar_espantalho_pai():
		espantalho_pai = _procurar_espantalho_pai_automatico()
		if espantalho_pai != null and espantalho_pai.has_node("AnimadorEspantalho"):
			animador = espantalho_pai.get_node("AnimadorEspantalho")

	if espantalho_pai == null:
		print_debug("espantalho_pai continua null — buscando RigidBody2D sob ConteudoContainer...")
		_coletar_rigidbodies_fallback()
	else:
		_coletar_rigidbodies_do_pai()

	if partes.size() == 0:
		print_debug("AVISO: nenhuma parte (RigidBody2D) encontrada. Verifique sua cena.")
	else:
		_salvar_estados_iniciais()

	if icone_proxima != null:
		icone_proxima.pressed.connect(Callable(self, "on_icone_proxima_pressed"))
		icone_proxima.disabled = true
		icone_proxima.modulate.a = 0.5

	if icone_anterior != null:
		icone_anterior.pressed.connect(Callable(self, "voltar_pagina"))
		icone_anterior.disabled = false

	if icone_audio != null:
		icone_audio.pressed.connect(Callable(self, "_on_icone_audio_pressed"))

	if gerenciador_ebook != null and gerenciador_ebook.has_method("audio_esta_ativo"):
		atualizar_icone_audio(gerenciador_ebook.audio_esta_ativo())

	timer_proxima_rodada = Timer.new()
	timer_proxima_rodada.one_shot = true
	timer_proxima_rodada.autostart = false
	add_child(timer_proxima_rodada)
	timer_proxima_rodada.timeout.connect(Callable(self, "_on_timer_proxima_rodada_timeout"))

	_hide_default_animation_visuals()

	call_deferred("_start_controller")


# CHAVE: Função revisada para a nova hierarquia (AnimationPlayer é filho do Container Visual)
func _hide_default_animation_visuals() -> void:
	for player in [animacao_pensamento_a, animacao_pensamento_b]:
		if is_instance_valid(player):
			# O visual_container AGORA é o PARENT do AnimationPlayer
			var visual_container = player.get_parent() 
			
			if visual_container != null and visual_container is CanvasItem:
				visual_container.modulate = Color(visual_container.modulate.r, visual_container.modulate.g, visual_container.modulate.b, 0.0)
				visual_container.visible = false 


# --------------------------------------------------------------------------
# --- Entrada e Pinch (captura e debugging) ---
# --------------------------------------------------------------------------
func _input(event: InputEvent) -> void:
	if falacia_derrubada:
		return

	if event is InputEventScreenTouch:
		var touch_id = event.index
		if event.pressed:
			toques_ativos[touch_id] = event.position
		else:
			if toques_ativos.has(touch_id):
				toques_ativos.erase(touch_id)
		if toques_ativos.size() < 2:
			distancia_inicial = -1.0

	elif event is InputEventScreenDrag:
		var touch_id = event.index
		toques_ativos[touch_id] = event.position
		if toques_ativos.size() == 2:
			var toques = toques_ativos.values()
			var toque1 = toques[0]
			var toque2 = toques[1]
			var distancia_atual = toque1.distance_to(toque2)
			if distancia_inicial < 0:
				distancia_inicial = distancia_atual
				return
			var fator_zoom = distancia_atual / distancia_inicial
			if fator_zoom > 1.3:
				var centro = (toques[0] + toques[1]) / 2
				_on_pinch_detected(centro)
				distancia_inicial = -1.0

	elif event is InputEventMouseButton:
		if event.pressed and (event.button_index == 4 or event.button_index == 5):
			var centro = event.position
			_on_pinch_detected(centro)
		elif event.pressed and event.button_index == 2:
			var centro2 = event.position
			_on_pinch_detected(centro2)

	elif event is InputEventMouseMotion:
		pass


func _process(delta: float) -> void:
	if _pinch_marker_time > 0.0:
		_pinch_marker_time -= delta
		if _pinch_marker_time <= 0.0:
			_last_pinch_center = Vector2(-1, -1)
		queue_redraw()

	if not _polling_pincha_ativo or falacia_derrubada:
		return

	if toques_ativos.size() == 2:
		var toques = toques_ativos.values()
		var p0: Vector2 = toques[0]
		var p1: Vector2 = toques[1]
		var distancia: float = p0.distance_to(p1)
		if _ultima_distancia_pinch < 0:
			_ultima_distancia_pinch = distancia
			return

		var now: float = Time.get_ticks_msec() / 1000.0
		if now - _ultimo_pinch_tempo < _pinch_debounce_tempo:
			_ultima_distancia_pinch = distancia
			return

		var fator: float = distancia / _ultima_distancia_pinch

		if fator > 1.3:
			var centro: Vector2 = (p0 + p1) / 2
			_on_pinch_detected(centro)
			_ultimo_pinch_tempo = now
			_ultima_distancia_pinch = -1.0
		else:
			_ultima_distancia_pinch = distancia
	else:
		_ultima_distancia_pinch = -1.0


func _on_pinch_detected(centro: Vector2) -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	if now - _ultimo_pinch_tempo < _pinch_debounce_tempo:
		return
	_ultimo_pinch_tempo = now

	_last_pinch_center = centro
	_pinch_marker_time = PINCH_MARKER_DURATION
	queue_redraw()

	var area_tocada: Area2D = null
	if candidato_a_area != null:
		var rect_a: Rect2 = _area_global_rect(candidato_a_area)
		if rect_a.has_point(centro):
			area_tocada = candidato_a_area

	if area_tocada == null and candidato_b_area != null:
		var rect_b: Rect2 = _area_global_rect(candidato_b_area)
		if rect_b.has_point(centro):
			area_tocada = candidato_b_area

	if area_tocada != null:
		print_debug("PINCH detectado sobre: " + area_tocada.name + " | centro: " + str(centro))
		_iniciar_interacao(area_tocada.name)
	else:
		print_debug("PINCH detectado, mas nenhuma area encontrada no centro: " + str(centro))


# --------------------------------------------------------------------------
# --- Lógica de Interação e VITÓRIA ---
# --------------------------------------------------------------------------
func _iniciar_interacao(area_name: String) -> void:
	if falacia_derrubada:
		return

	parar_loop()

	if candidato_a_area != null and area_name == candidato_a_area.name and not interacao_a_concluida:
		# Imposição de Ordem (B -> A)
		if not interacao_b_concluida:
			print_debug("AVISO: Tente interagir primeiro com o Candidato B (Falácia).")
			_programar_proxima_rodada(0.5) 
			return

		print_debug("Zoom detectado em Candidato A (Acerto).")
		interacao_a_concluida = true
		_play_pensamento(animacao_pensamento_a, "default", candidato_a_area, balao_a)

	elif candidato_b_area != null and area_name == candidato_b_area.name and not interacao_b_concluida:
		print_debug("Zoom detectado em Candidato B (Falácia).")
		interacao_b_concluida = true
		_play_pensamento(animacao_pensamento_b, "default", candidato_b_area, balao_b)

	# Checagem Final
	if interacao_a_concluida and interacao_b_concluida:
		print_debug("Interação completa! Iniciando queda total.")
		_derrubar_espantalho_final()
	else:
		_programar_proxima_rodada(2.0)


func _derrubar_espantalho_final() -> void:
	if falacia_derrubada:
		return
	falacia_derrubada = true

	if animador != null:
		animador.stop()

	# CHAVE: Iniciar o Fade-out do espantalho (PanelContainer)
	if is_instance_valid(espantalho_pai):
		var tw = espantalho_pai.create_tween()
		tw.tween_property(espantalho_pai, "modulate:a", 0.0, 0.5)
		tw.tween_callback(Callable(espantalho_pai, "queue_free")) # Remove o nó após o fade-out

	await forcar_queda_total() # Aguarda a aplicação do impulso

	if icone_proxima != null:
		icone_proxima.disabled = false
		icone_proxima.modulate.a = 1.0

	_animar_vitoria_derrota()


# ---------- Função robusta para tocar animações de pensamento ----------
func _play_pensamento(anim_player: AnimationPlayer, anim_name: String, hint_node: Node, expected_balao: CanvasItem) -> void:
	if anim_player == null or not is_instance_valid(anim_player) or not anim_player.is_inside_tree():
		push_error("AnimationPlayer não é válido ou não está na árvore.")
		if _balao_em_uso != null and not (interacao_a_concluida and interacao_b_concluida):
			_balao_em_uso.visible = true
			_balao_em_uso = null
		return

	var player: AnimationPlayer = anim_player
	# CORREÇÃO DE SINTAXE: Removido 'var' duplicado.
	var anim_to_play: String = anim_name
	_balao_em_uso = null

	if expected_balao != null and is_instance_valid(expected_balao):
		_balao_em_uso = expected_balao
		_balao_em_uso.visible = false

	if not player.animation_finished.is_connected(Callable(self, "_on_pensamento_finished")):
		player.animation_finished.connect(Callable(self, "_on_pensamento_finished"))

	# 4. CORREÇÃO DE ANIMAÇÃO: Verifica se a animação existe e procura a primeira disponível se falhar.
	if not player.has_animation(anim_name):
		push_error("AnimationPlayer encontrado mas não contém a animação '" + str(anim_name) + "'. Verifique o nome da animação.")
		var available_anims = player.get_animation_list()
		if available_anims.size() > 0:
			anim_to_play = available_anims[0]
			print_debug("CORREÇÃO: Usando a primeira animação encontrada: " + anim_to_play)
		else:
			push_error("Não foi encontrada nenhuma animação válida para tocar.")
			if _balao_em_uso != null and not (interacao_a_concluida and interacao_b_concluida):
				_balao_em_uso.visible = true
				_balao_em_uso = null
			return
	
	# 5. Tocar animação e fazer Fade-in no container
	player.play(anim_to_play)
	await get_tree().process_frame
	print_debug("Tocando animacao '" + str(anim_to_play) + "' no AnimationPlayer: " + str(player.get_path()))
	
	# CHAVE: Agora o PAI do AnimationPlayer é o container visual (PensamentosBons/Ruins)
	var visual_container: CanvasItem = player.get_parent() 

	if visual_container != null and is_instance_valid(visual_container) and visual_container is CanvasItem:
		visual_container.visible = true
		visual_container.modulate = Color(visual_container.modulate.r, visual_container.modulate.g, visual_container.modulate.b, 0.0)
		var tw = visual_container.create_tween()
		tw.tween_property(visual_container, "modulate:a", 1.0, 0.20)


# Callback quando qualquer AnimationPlayer termina de tocar uma animação
func _on_pensamento_finished(anim_name: String) -> void:
	print_debug("Animacao finalizada: " + str(anim_name))

	for player in [animacao_pensamento_a, animacao_pensamento_b]:
		if is_instance_valid(player) and player.get_animation_list().has(anim_name):
			
			# CHAVE: O PAI do AnimationPlayer é o container visual
			var visual_container: CanvasItem = player.get_parent()
				
			if visual_container != null and is_instance_valid(visual_container) and visual_container is CanvasItem:
				var tw2 = visual_container.create_tween()
				tw2.tween_property(visual_container, "modulate:a", 0.0, 0.20)
				tw2.finished.connect(Callable(self, "_on_fadeout_parent_finished").bind(visual_container))

	if _balao_em_uso != null and is_instance_valid(_balao_em_uso):
		if not (interacao_a_concluida and interacao_b_concluida):
			await _await_seconds(0.3) 
			_balao_em_uso.visible = true
			print_debug("Restaurando balão de fala: " + str(_balao_em_uso.get_path()))
		else:
			_balao_em_uso.visible = false
		_balao_em_uso = null

	if not (interacao_a_concluida and interacao_b_concluida) and not pagina_passada and not falacia_derrubada:
		_programar_proxima_rodada(0.8)


func _on_fadeout_parent_finished(parent_node):
	if parent_node != null and parent_node is CanvasItem:
		parent_node.visible = false


# ---------- UI / áudio (MANTIDO) ----------
func atualizar_icone_audio(audio_ativo) -> void:
	if icone_audio == null or icone_audio_ativado == null or icone_audio_desativado == null:
		return
	if audio_ativo:
		icone_audio.texture_normal = icone_audio_ativado
	else:
		icone_audio.texture_normal = icone_audio_desativado


func on_icone_proxima_pressed() -> void:
	if falacia_derrubada:
		pagina_passada = true
		avancar_pagina()
	else:
		print_debug("Navegação bloqueada: derrube a falácia primeiro!")


func avancar_pagina() -> void:
	if gerenciador_ebook != null and gerenciador_ebook.has_method("avancar_pagina"):
		gerenciador_ebook.avancar_pagina()
	else:
		print_debug("avancar_pagina chamado, mas gerenciador_ebook não está disponível.")
	pagina_passada = true


func voltar_pagina() -> void:
	if name == "Contracapa" and gerenciador_ebook != null and gerenciador_ebook.has_method("voltar_ao_inicio"):
		gerenciador_ebook.voltar_ao_inicio()
	elif gerenciador_ebook != null and gerenciador_ebook.has_method("voltar_pagina"):
		gerenciador_ebook.voltar_pagina()


func _on_icone_audio_pressed() -> void:
	if gerenciador_ebook != null:
		if gerenciador_ebook.has_method("alternar_audio"):
			gerenciador_ebook.alternar_audio()
		if gerenciador_ebook.has_method("audio_esta_ativo"):
			atualizar_icone_audio(gerenciador_ebook.audio_esta_ativo())


# ---------- descoberta / estado (MANTIDO) ----------
func _validar_espantalho_pai() -> bool:
	if espantalho_pai == null:
		print_debug("espantalho_pai é null - caminho original não encontrado.")
		return false
	for c in espantalho_pai.get_children():
		if c is RigidBody2D:
			return true
	print_debug("espantalho_pai foi encontrado mas não contém RigidBody2D. Caminho pode estar incorreto.")
	return false


func _coletar_rigidbodies_do_pai() -> void:
	partes.clear()
	if espantalho_pai != null:
		for c in espantalho_pai.get_children():
			if c is RigidBody2D:
				partes.append(c)
	print_debug("Coletadas partes a partir do espantalho_pai: partes.size()=" + str(partes.size()))


func _procurar_espantalho_pai_automatico():
	var root_search = $ConteudoContainer if has_node("ConteudoContainer") else self
	for node in root_search.get_children():
		var candidate = _find_node_recursive_for_espantalho(node)
		if candidate != null:
			print_debug("Encontrado espantalho_pai automaticamente: " + candidate.name)
			for child in candidate.get_children():
				if child is RigidBody2D:
					partes.append(child)
			return candidate
	for node in root_search.get_children():
		if _node_has_multiple_rigidbodies(node):
			print_debug("Encontrado candidato a espantalho_pai (sem 'espantalho' no nome): " + node.name)
			for child in node.get_children():
				if child is RigidBody2D:
					partes.append(child)
			return node
	print_debug("Busca automática não encontrou um pai específico para espantalho.")
	return null


func _find_node_recursive_for_espantalho(node):
	if node == null:
		return null
	if str(node.name).to_lower().find("espantalho") != -1:
		for c in node.get_children():
			if c is RigidBody2D:
				return node
	for c in node.get_children():
		var res = _find_node_recursive_for_espantalho(c)
		if res != null:
			return res
	return null


func _node_has_multiple_rigidbodies(node) -> bool:
	if node == null:
		return false
	var contador = 0
	for c in node.get_children():
		if c is RigidBody2D:
			contador += 1
	return contador >= 2


func _coletar_rigidbodies_fallback() -> void:
	var root_search = null
	if has_node("ConteudoContainer/CorpoDaPagina/AreaInterativa"):
		root_search = get_node("ConteudoContainer/CorpoDaPagina/AreaInterativa")
	elif has_node("ConteudoContainer"):
		root_search = get_node("ConteudoContainer")
	else:
		root_search = self
	var found_any = false
	for n in root_search.get_children():
		if _collect_rigidbodies_recursive(n):
			found_any = true
	if found_any:
		print_debug("Fallback coletou RigidBody2D sob " + str(root_search.name))
	else:
		print_debug("Fallback não encontrou RigidBody2D em " + str(root_search.name))


func _collect_rigidbodies_recursive(node) -> bool:
	var found_flag = false
	for c in node.get_children():
		if c is RigidBody2D:
			partes.append(c)
			found_flag = true
		if _collect_rigidbodies_recursive(c):
			found_flag = true
	return found_flag


func _salvar_estados_iniciais() -> void:
	estados_iniciais.clear()
	for p in partes:
		var s = {
			"position": p.position,
			"rotation": p.rotation,
			"linear_velocity": Vector2.ZERO,
			"angular_velocity": 0.0
		}
		estados_iniciais.append(s)
	print_debug("Estados iniciais salvos para " + str(partes.size()) + " partes.")


func _congelar_parte(p) -> void:
	if not (p is RigidBody2D):
		return
	p.sleeping = true
	p.linear_velocity = Vector2.ZERO
	p.angular_velocity = 0.0
	print_debug("Congelada parte: " + p.name)


func _start_controller() -> void:
	if animador != null:
		print_debug("Parando AnimationPlayer antes do loop.")
	if queda_iniciada:
		print_debug("Controller já iniciado.")
		return
	queda_iniciada = true
	contador_iteracoes = 0
	_programar_proxima_rodada(0.2)


func _programar_proxima_rodada(delay_sec) -> void:
	if pagina_passada or falacia_derrubada:
		print_debug("Não programando próxima rodada (pagina_passada=" + str(pagina_passada) + ", falacia_derrubada=" + str(falacia_derrubada) + ").")
		return
	if is_instance_valid(timer_proxima_rodada):
		timer_proxima_rodada.wait_time = delay_sec
		timer_proxima_rodada.start()
		print_debug("Agendada próxima rodada em " + str(delay_sec) + "s.")


func _on_timer_proxima_rodada_timeout() -> void:
	print_debug("_on_timer_proxima_rodada_timeout() disparou.")
	_start_round_async()


func _start_round_async() -> void:
	print_debug("_start_round_async() iniciado.")
	if pagina_passada or falacia_derrubada:
		print_debug("Start round abortado por flags pagina_passada=" + str(pagina_passada) + ", falacia_derrubada=" + str(falacia_derrubada))
		return
	if partes.size() == 0:
		_coletar_rigidbodies_fallback()
		if partes.size() == 0:
			print_debug("Sem partes para rodar; abortando rodada.")
			return
	contador_iteracoes += 1
	print_debug("=== Iniciando rodada #" + str(contador_iteracoes) + " ===")
	queda_completa = false
	await _iniciar_queda_lenta_once_async()
	if pagina_passada or falacia_derrubada:
		print_debug("Rodada finalizada e não será repetida (pagina_passada=" + str(pagina_passada) + ", falacia_derrubada=" + str(falacia_derrubada) + ")")
		return
	await _await_seconds(DELAY_ENTRE_CICLOS)
	await _resetar_partes_para_estado_inicial_async()
	
	var nomes = []
	for p in partes:
		nomes.append(str(p.name) + ":sleeping=" + str(p.sleeping) + ",inside=" + str(p.is_inside_tree()))
	print_debug("Após reset (rodada #" + str(contador_iteracoes) + "): partes.size()=" + str(partes.size()) + " | " + str(nomes))
	_programar_proxima_rodada(0.5)


func _iniciar_queda_lenta_once_async() -> void:
	var ordem = []
	if ORDEM_PARTES.size() > 0:
		for nome in ORDEM_PARTES:
			for p in partes:
				if p.name == nome:
					ordem.append(p)
	else:
		ordem = partes.duplicate()
	if ordem.size() > 1:
		ordem.sort_custom(Callable(self, "_compare_node_name"))
	var ordem_valida = []
	for p in ordem:
		if is_instance_valid(p) and p.is_inside_tree():
			ordem_valida.append(p)
		else:
			print_debug("Parte ignorada no início da rodada (inválida ou fora da árvore): " + str(p))
	var nomes = []
	for x in ordem_valida:
		nomes.append(x.name)
	var nomes_originais = []
	for u in ordem:
		if is_instance_valid(u):
			nomes_originais.append(u.name)
		else:
			nomes_originais.append(str(u))
	print_debug("Ordem de liberação (filtrada): %s (originais %s)" % [nomes, nomes_originais])
	for parte in ordem_valida:
		if pagina_passada or falacia_derrubada:
			print_debug("Abortando rodada por flag durante iteração.")
			return
		if not is_instance_valid(parte) or not parte.is_inside_tree():
			print_debug("Parte tornou-se inválida/detestada durante iteração — pulando: " + str(parte))
			continue
		if not (parte is RigidBody2D):
			print_debug("Parte não é RigidBody2D — pulando: " + str(parte))
			continue
			
		if parte.sleeping == true: 
			
			parte.sleeping = false
			await get_tree().process_frame
			await _await_seconds(0.05)
			if not is_instance_valid(parte) or not parte.is_inside_tree():
				print_debug("Parte saiu da árvore após descongelar — pulando: " + parte.name)
				continue
			_fade_in_parte(parte)
			var impulso = Vector2(
				randf_range(-IMPULSO_GRADUAL * 0.5, IMPULSO_GRADUAL * 0.5),
				randf_range(-IMPULSO_GRADUAL * 1.2, -IMPULSO_GRADUAL * 2.0)
			)
			parte.apply_central_impulse(impulso)
			parte.apply_torque_impulse(randf_range(-10.0, 10.0))
			await _await_seconds(0.05)
		else:
			print_debug("Parte já ativa (pulada): " + parte.name)
		await _await_seconds(DELAY_ENTRE_PARTES)
	print_debug("Uma rodada de queda lenta concluída.")


func _fade_in_parte(parte) -> void:
	var sprite_node: Sprite2D = parte.get_node_or_null("Sprite2D")
	var target_node = sprite_node if sprite_node != null else parte
	if not is_instance_valid(target_node):
		return
	var tween = target_node.create_tween()
	tween.tween_property(target_node, "modulate:a", 1.0, 0.3)


func _resetar_partes_para_estado_inicial_async() -> void:
	if estados_iniciais.size() != partes.size():
		print_debug("Aviso: estados_iniciais.size() != partes.size() — tentando reconstruir estados.")
		_salvar_estados_iniciais()
		if estados_iniciais.size() != partes.size():
			print_debug("Erro: Reconstrução falhou. Abortando reset.")
			return
	var joints_desativados := []
	if espantalho_pai != null:
		for node in espantalho_pai.get_children():
			if node is Joint2D:
				joints_desativados.append(node)
				node.disabled = true
	for p in partes:
		if not (p is RigidBody2D) or not is_instance_valid(p) or not p.is_inside_tree():
			continue
		p.linear_velocity = Vector2.ZERO
		p.angular_velocity = 0.0
		
		p.sleeping = true
		p.visible = false
		var sprite = p.get_node_or_null("Sprite2D")
		if sprite:
			sprite.visible = false
	await get_tree().process_frame
	for i in range(partes.size()):
		var p = partes[i]
		if not (p is RigidBody2D) or not is_instance_valid(p) or not p.is_inside_tree():
			continue
		var s = estados_iniciais[i]
		if s.has("position"):
			p.position = s["position"]
		if s.has("rotation"):
			p.rotation = s["rotation"]
		p.linear_velocity = Vector2.ZERO
		p.angular_velocity = 0.0
		p.sleeping = true
		
	await _await_seconds(0.1)
	for j in joints_desativados:
		if is_instance_valid(j):
			j.disabled = false
	for p in partes:
		if is_instance_valid(p):
			p.visible = true
			var sprite = p.get_node_or_null("Sprite2D")
			if sprite != null:
				sprite.visible = true
				sprite.modulate = Color(1, 1, 1, 0)
	print_debug("Partes resetadas e prontas para a próxima rodada (iniciando transparente).")


func _compare_node_name(a, b) -> int:
	var na = str(a.name)
	var nb = str(b.name)
	if na < nb:
		return -1
	elif na > nb:
		return 1
	return 0


func _animar_vitoria_derrota() -> void:
	pass


func parar_loop() -> void:
	if timer_proxima_rodada != null:
		timer_proxima_rodada.stop()
	print_debug("parar_loop() chamado — loop finalizado.")


func forcar_queda_total() -> void:
	if timer_proxima_rodada != null:
		timer_proxima_rodada.stop()
	if animador != null:
		animador.stop()
	for child in partes:
		if child is RigidBody2D:
			child.sleeping = false

			await get_tree().process_frame
			var impulso = Vector2(
				randf_range(-IMPULSO_FORCA, IMPULSO_FORCA),
				randf_range(-IMPULSO_FORCA * 2.0, -IMPULSO_FORCA)
			)
			child.apply_central_impulse(impulso)
			child.apply_torque_impulse(randf_range(-30.0, 30.0))
			print_debug("forcar_queda_total: impulso aplicado a " + child.name)
	await _await_seconds(2.0)


func _notification(what) -> void:
	if what == NOTIFICATION_PREDELETE or what == NOTIFICATION_EXIT_TREE:
		if timer_proxima_rodada != null:
			timer_proxima_rodada.stop()


func _await_seconds(seconds) -> void:
	await get_tree().create_timer(seconds).timeout


func randf_range(a, b):
	return randf() * (b - a) + a


func print_debug(msg) -> void:
	print("[Pagina5_DEBUG] " + str(msg))


# ====================================================================
# Função para obter um Rect global aproximado de uma Area2D
# ====================================================================
func _area_global_rect(area: Area2D) -> Rect2:
	if area == null:
		return Rect2()
	var shape_node: CollisionShape2D = null
	for c in area.get_children():
		if c is CollisionShape2D:
			shape_node = c
			break
		if c is Node:
			var found = c.find_child("CollisionShape2D", true, false)
			if found != null and found is CollisionShape2D:
				shape_node = found
				break
	if shape_node == null:
		var pos = area.get_global_position()
		var fallback_size = Vector2(220, 220)
		return Rect2(pos - fallback_size * 0.5, fallback_size)
	var shape = shape_node.shape
	if shape is RectangleShape2D:
		var size = shape.size
		var center = shape_node.get_global_transform().origin
		return Rect2(center - size * 0.5, size)
	var center2 = shape_node.get_global_transform().origin
	var approx = Vector2(220, 220)
	return Rect2(center2 - approx * 0.5, approx)


func _find_balao_recursive(start_node: Node) -> CanvasItem:
	if start_node == null:
		return null
	for c in start_node.get_children():
		if c is CanvasItem:
			var nm = str(c.name).to_lower()
			if nm.find("balao") != -1 or nm.find("balão") != -1 or nm.find("fala") != -1:
				return c
		var res = _find_balao_recursive(c)
		if res != null:
			return res
	return null


func _draw() -> void:
	if candidato_a_area != null:
		var ra = _area_global_rect(candidato_a_area)
		draw_rect(ra, Color(1, 0, 0, 0.06), true)
		draw_rect(ra, Color(1, 0, 0, 0.6), false, 2)
	if candidato_b_area != null:
		var rb = _area_global_rect(candidato_b_area)
		draw_rect(rb, Color(0, 0, 1, 0.06), true)
		draw_rect(rb, Color(0, 0, 1, 0.6), false, 2)
	if _last_pinch_center.x >= 0 and _last_pinch_center.y >= 0:
		draw_circle(_last_pinch_center, 10, Color(1, 0.7, 0.0, 0.9))
		draw_line(_last_pinch_center + Vector2(-14, 0), _last_pinch_center + Vector2(14, 0), Color(1, 0.7, 0.0, 0.9), 2)
		draw_line(_last_pinch_center + Vector2(0, -14), _last_pinch_center + Vector2(0, 14), Color(1, 0.7, 0.0, 0.9), 2)
