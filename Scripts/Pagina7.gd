extends Control

# --- Variáveis de Exportação (conecte os nós no Inspector) ---
@export var icone_proxima: TextureButton
@export var icone_anterior: TextureButton
@export var icone_audio: TextureButton
@export var icone_audio_desativado: Texture2D
@export var icone_audio_ativado: Texture2D

@export var bola_node: RigidBody2D
@export var cesta_node: Node         # pode ser TextureRect, Sprite2D, etc.
@export var cesta_area: Area2D
@export var luz_animacao_node: AnimationPlayer

# Sprite extra: imagem da cesta com a bola dentro (TextureRect ou Sprite2D)
@export var cesta_com_bola: Node

# --- Estado ---
var gerenciador_ebook: Control
var current_bola_tween: Tween = null
var bola_posicao_inicial: Vector2 = Vector2.ZERO
var esta_na_cesta: bool = false

# --- Física / constantes (com tipagem explícita) ---
const FORCA_MOVIMENTO_DEFAULT: float = 2500.0
var FORCA_MOVIMENTO: float = FORCA_MOVIMENTO_DEFAULT
const FATOR_QUEDA: float = 1.0
const LIMITE_FORCA_TWEEN: float = 5.0
const LIMITE_VELOCIDADE_REINICIAR: float = 5.0

# Distâncias/limites para evitar sumir da tela
const BOUNDS_MARGIN_X: float = 300.0
const BOUNDS_MARGIN_Y: float = 600.0

# distância máxima permitida desde a posição inicial (proteção extra)
const BOUNDS_MAX_DISTANCE: float = 2500.0

# multiplicador usado no check por distância para detectar "na cesta"
const CAIXA_DETECT_THRESHOLD: float = 0.6

# -------------------------------------------------------------------
func _ready() -> void:
	gerenciador_ebook = get_parent()
	_configurar_navegacao_e_audio()

	# Garante propriedades de monitoramento (reduz problemas de timing)
	if cesta_area != null and is_instance_valid(cesta_area):
		if not cesta_area.monitoring:
			cesta_area.monitoring = true

	# força o body ser monitorable (na física pode ajudar)
	if bola_node != null and is_instance_valid(bola_node):
		bola_node.set_deferred("monitorable", true)

	# Conectar sinal da cesta (se existir) - correção: usar Callable e garantir monitoring
	if cesta_area != null and is_instance_valid(cesta_area):
		var cb: Callable = Callable(self, "_on_cesta_area_body_entered")
		if not cesta_area.body_entered.is_connected(cb):
			cesta_area.body_entered.connect(cb)
			print("Conectado: body_entered -> _on_cesta_area_body_entered")

	# LOG: mostrar layers/masks e status para debug
	if bola_node != null and is_instance_valid(bola_node):
		print("DEBUG bola_node - collision_layer:", bola_node.collision_layer, "collision_mask:", bola_node.collision_mask, "monitorable set (deferred).")
	if cesta_area != null and is_instance_valid(cesta_area):
		print("DEBUG cesta_area - collision_layer:", cesta_area.collision_layer, "collision_mask:", cesta_area.collision_mask, "monitoring:", cesta_area.monitoring)

	# Toca animação de luz
	if luz_animacao_node != null and is_instance_valid(luz_animacao_node):
		if luz_animacao_node.has_animation("piscar"):
			luz_animacao_node.play("piscar")

	# Ativa sensores no Project Settings (útil para builds e para garantir)
	if ProjectSettings.has_setting("input_devices/sensors/enable_accelerometer"):
		ProjectSettings.set_setting("input_devices/sensors/enable_accelerometer", true)
	if ProjectSettings.has_setting("input_devices/sensors/enable_gravity"):
		ProjectSettings.set_setting("input_devices/sensors/enable_gravity", true)

	# Se houver o sprite da cesta+bola, inicia escondido
	if cesta_com_bola != null and is_instance_valid(cesta_com_bola):
		cesta_com_bola.visible = false

	# Espera 2 frames para garantir layout aplicado
	await get_tree().process_frame
	await get_tree().process_frame

	inicializar_layout_bola()

	# Ajuste de força para mobile: reduz intensidade em dispositivos Android/iOS
	var os_name: String = OS.get_name()
	if os_name == "Android" or os_name == "iOS":
		# reduz força para evitar que a bola seja imediatamente lançada com grande velocidade
		FORCA_MOVIMENTO = FORCA_MOVIMENTO_DEFAULT * 0.45
	else:
		FORCA_MOVIMENTO = FORCA_MOVIMENTO_DEFAULT


func inicializar_layout_bola() -> void:
	if bola_node == null or not is_instance_valid(bola_node):
		return

	# Reseta o estado da cesta
	esta_na_cesta = false

	# Salva a posição inicial depois do layout (usamos global_position)
	bola_posicao_inicial = bola_node.global_position

	# Reseta física
	bola_node.global_position = bola_posicao_inicial
	bola_node.linear_velocity = Vector2.ZERO
	bola_node.angular_velocity = 0
	# Garante visibilidade/colisão padrão
	bola_node.visible = true
	var cs: CollisionShape2D = bola_node.get_node_or_null("CollisionShape2D")
	if cs != null:
		cs.disabled = false
	
	# Garante que a imagem da cesta vazia está sendo usada
	if cesta_com_bola != null:
		cesta_com_bola.visible = false

	iniciar_quique_bola()


func _physics_process(delta: float) -> void:
	if bola_node == null or not is_instance_valid(bola_node):
		return

	# Se já entrou na cesta e finalizou, nada mais faz
	if esta_na_cesta:
		return

	var forca_aplicada: Vector2 = _calcular_forca_acelerometro()

	# Se estivesse no "quique" (freeze), detecta força suficiente para liberar
	if bola_node.freeze:
		if forca_aplicada.length() > LIMITE_FORCA_TWEEN:
			_transicionar_para_modo_fisico(forca_aplicada)
	else:
		# Aplica força enquanto em modo físico
		bola_node.apply_central_force(forca_aplicada)

		# Se a bola praticamente parou, reinicia quique
		if bola_node.linear_velocity.length_squared() < LIMITE_VELOCIDADE_REINICIAR * LIMITE_VELOCIDADE_REINICIAR:
			iniciar_quique_bola()

	# Proteção: se a bola sair muito da tela, reset para posição inicial (evita sumir no mobile)
	_proteger_boundaries()

	# --- Checagem de segurança: se o sinal não estiver acionando, tenta detectar sobreposição manualmente
	if cesta_area != null and is_instance_valid(cesta_area) and not esta_na_cesta:
		var overlapping: Array = cesta_area.get_overlapping_bodies()
		if overlapping.size() > 0:
			for b in overlapping:
				if b == bola_node:
					print("DEBUG: get_overlapping_bodies detectou bola -> chamando handler manualmente")
					_on_cesta_area_body_entered(b)
					break

	# --- Checagem por distância como fallback (robusta)
	if cesta_node != null and is_instance_valid(cesta_node) and not esta_na_cesta and bola_node != null and is_instance_valid(bola_node):
		var cesta_pos: Vector2 = cesta_node.global_position
		# tenta obter tamanho de referência da cesta
		var cesta_size: Vector2 = _get_node_size(cesta_node)
		var cesta_extent: float = max(cesta_size.x, cesta_size.y)
		if cesta_extent <= 0.0:
			cesta_extent = 64.0
		var dist: float = bola_node.global_position.distance_to(cesta_pos)
		# threshold relativo ao tamanho da cesta (tipado explicitamente)
		var threshold: float = cesta_extent * CAIXA_DETECT_THRESHOLD
		if dist <= threshold:
			print("DEBUG: detecção por distância -> dist:", dist, "threshold:", threshold, "chamando handler")
			_on_cesta_area_body_entered(bola_node)


# CALCULA FORÇA (ACELERÔMETRO + TECLADO SE NO PC)
func _calcular_forca_acelerometro() -> Vector2:
	var inclinacao_raw: Vector3 = Input.get_accelerometer()

	if inclinacao_raw.length_squared() < 0.0001:
		inclinacao_raw = Input.get_gravity()

	if inclinacao_raw.length_squared() < 0.0001:
		var x: float = 0.0
		var y: float = 0.0
		if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
			x = -0.5
		elif Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
			x = 0.5
		if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W):
			y = -0.5
		elif Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S):
			y = 0.5
		inclinacao_raw = Vector3(x, y, 0)

	var inclinacao: Vector2 = Vector2(inclinacao_raw.x, inclinacao_raw.y)

	var forca: Vector2 = Vector2(
		-inclinacao.x * FORCA_MOVIMENTO,
		inclinacao.y * FORCA_MOVIMENTO * FATOR_QUEDA
	)

	var max_force: float = FORCA_MOVIMENTO * 3.5
	if forca.length() > max_force:
		forca = forca.normalized() * max_force

	return forca


func _transicionar_para_modo_fisico(forca_inicial: Vector2) -> void:
	if current_bola_tween != null:
		current_bola_tween.kill()
		current_bola_tween = null

	bola_node.set_deferred("freeze", false)
	bola_node.linear_velocity = Vector2.ZERO
	bola_node.angular_velocity = 0

	bola_node.apply_central_force(forca_inicial * 4.0)


func iniciar_quique_bola() -> void:
	if bola_node == null or not is_instance_valid(bola_node) or esta_na_cesta:
		return

	bola_node.set_deferred("freeze", true)
	bola_node.linear_velocity = Vector2.ZERO
	bola_node.angular_velocity = 0

	bola_node.visible = true
	var cs: CollisionShape2D = bola_node.get_node_or_null("CollisionShape2D")
	if cs != null:
		cs.disabled = false

	if current_bola_tween != null and current_bola_tween.is_running():
		current_bola_tween.kill()
		current_bola_tween = null

	current_bola_tween = create_tween()

	var pos_baixa: Vector2 = bola_posicao_inicial
	var pos_alta: Vector2 = pos_baixa - Vector2(0, 20)

	current_bola_tween.set_loops()
	current_bola_tween.tween_property(bola_node, "global_position", pos_alta, 0.5)\
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	current_bola_tween.tween_property(bola_node, "global_position", pos_baixa, 0.5)\
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD).set_delay(0.05)


func _on_cesta_area_body_entered(body: Node) -> void:
	# evita reentrada
	if esta_na_cesta:
		return

	# aceita a bola ou um filho dela
	if body == bola_node or (body != null and body.get_parent() == bola_node):
		esta_na_cesta = true
	else:
		print("DEBUG: body_entered chamado, mas body != bola_node ->", body)
		return

	print("Bola acertou a cesta! (entrada detectada na Area2D ou fallback)")

	if current_bola_tween != null:
		current_bola_tween.kill()
		current_bola_tween = null

	bola_node.set_deferred("freeze", true)
	bola_node.linear_velocity = Vector2.ZERO
	bola_node.angular_velocity = 0

	# Move a bola para o centro da cesta usando tamanho seguro
	var center: Vector2 = cesta_node.global_position if cesta_node != null else Vector2.ZERO
	if cesta_node != null and is_instance_valid(cesta_node):
		var csize: Vector2 = _get_node_size(cesta_node)
		if csize.length() > 0.0:
			center = cesta_node.global_position + Vector2(csize.x, csize.y) * 0.5

	bola_node.global_position = center

	# Mostra sprite da cesta_com_bola e esconde a bola física
	if cesta_com_bola != null and is_instance_valid(cesta_com_bola) and cesta_node != null and is_instance_valid(cesta_node):
		cesta_com_bola.global_position = cesta_node.global_position
		var cnode_size: Vector2 = _get_node_size(cesta_node)
		# ajusta cesta_com_bola dependendo do tipo (tenta .size, senão usa textura)
		if cesta_com_bola is TextureRect:
			if cnode_size.length() > 0.0:
				cesta_com_bola.set_deferred("size", cnode_size)
		else:
			# outros tipos que tenham 'size'
			if cesta_com_bola.has_method("set_size"):
				cesta_com_bola.set_deferred("set_size", cnode_size)

	cesta_com_bola.visible = true if cesta_com_bola != null and is_instance_valid(cesta_com_bola) else false

	bola_node.visible = false

	var collision_shape: CollisionShape2D = bola_node.get_node_or_null("CollisionShape2D")
	if collision_shape != null:
		collision_shape.disabled = true

	_finalizar_parada_tween()


func _finalizar_parada_tween() -> void:
	print("Bola travada na cesta (visualmente com 'cesta_com_bola').")


# PREVENÇÃO: se a bola sair da viewport por muito, reseta para posição inicial
func _proteger_boundaries() -> void:
	if bola_node == null or not is_instance_valid(bola_node):
		return
		
	if esta_na_cesta:
		return

	var vp_rect := get_viewport().get_visible_rect()
	var pos: Vector2 = bola_node.global_position

	if pos.x < -BOUNDS_MARGIN_X or pos.x > vp_rect.size.x + BOUNDS_MARGIN_X or pos.y > vp_rect.size.y + BOUNDS_MARGIN_Y:
		print("Bola saiu dos limites — resetando para posição inicial. pos:", pos)
		bola_node.global_position = bola_posicao_inicial
		bola_node.linear_velocity = Vector2.ZERO
		bola_node.angular_velocity = 0
		iniciar_quique_bola()
		return

	if bola_node.global_position.distance_to(bola_posicao_inicial) > BOUNDS_MAX_DISTANCE:
		print("Bola muito longe da posição inicial -> reset (dist):", bola_node.global_position.distance_to(bola_posicao_inicial))
		bola_node.global_position = bola_posicao_inicial
		bola_node.linear_velocity = Vector2.ZERO
		bola_node.angular_velocity = 0
		iniciar_quique_bola()
		return


# -------------------------------------------------------------------
# Funções de Navegação e Áudio (mantidas)
# -------------------------------------------------------------------
func _configurar_navegacao_e_audio() -> void:
	if icone_proxima != null and is_instance_valid(icone_proxima):
		icone_proxima.pressed.connect(avancar_pagina)
		icone_proxima.modulate.a = 1.0
		icone_proxima.disabled = false

	if icone_anterior != null and is_instance_valid(icone_anterior):
		icone_anterior.pressed.connect(voltar_pagina)
		icone_anterior.modulate.a = 1.0
		icone_anterior.disabled = false

	if icone_audio != null and is_instance_valid(icone_audio):
		icone_audio.pressed.connect(_on_icone_audio_pressed)
		if gerenciador_ebook != null and gerenciador_ebook.has_method("audio_esta_ativo"):
			atualizar_icone_audio(gerenciador_ebook.audio_esta_ativo())


func avancar_pagina() -> void:
	if gerenciador_ebook != null and gerenciador_ebook.has_method("avancar_pagina"):
		gerenciador_ebook.avancar_pagina()


func voltar_pagina() -> void:
	if name == "Contracapa" and gerenciador_ebook != null and gerenciador_ebook.has_method("voltar_ao_inicio"):
		gerenciador_ebook.voltar_ao_inicio()
	elif gerenciador_ebook != null and gerenciador_ebook.has_method("voltar_pagina"):
		gerenciador_ebook.voltar_pagina()


func _on_icone_audio_pressed() -> void:
	if gerenciador_ebook != null and gerenciador_ebook.has_method("alternar_audio"):
		gerenciador_ebook.alternar_audio()


func atualizar_icone_audio(audio_ativo: bool) -> void:
	if icone_audio != null:
		if audio_ativo and icone_audio_ativado != null:
			icone_audio.texture_normal = icone_audio_ativado
		elif icone_audio_desativado != null:
			icone_audio.texture_normal = icone_audio_desativado


# -------------------------
# Helper: tenta obter tamanho útil de um nó (robusto)
func _get_node_size(n: Node) -> Vector2:
	if n == null or not is_instance_valid(n):
		return Vector2.ZERO
	# Se tem método get_size()
	if n.has_method("get_size"):
		var s = n.get_size()
		if typeof(s) == TYPE_VECTOR2:
			return s
	# TextureRect: tentar pegar do texture
	if n is TextureRect:
		if n.texture != null and n.texture is Texture2D:
			return n.texture.get_size()
	# Tentar acessar 'size' via get (silencioso)
	if n.get("size") != null:
		var s2 = n.get("size")
		if typeof(s2) == TYPE_VECTOR2:
			return s2
	return Vector2.ZERO
