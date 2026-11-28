extends "res://Pista3D.gd"
## Vitrine dos menus, no mesmo visual PS1 da corrida: o carro do jogador (categoria, pintura, equipe e asa
## atuais) na linha de largada, com o céu do próximo GP e a câmera girando devagar em volta.
## com_fundo = false: só o carro, em fundo transparente (prévia da garagem).

var com_fundo := true
var _chave := ""
var _ang := 0.0


func _ready() -> void:
	atualiza()


## Remonta a cena se o carro ou a pista mudaram desde a última vez (barato: chamada a cada tela).
func atualiza() -> void:
	var g := clampi(Game.gp, 0, Game.PISTAS.size() - 1)
	var cat: String = Game.s.cat
	var cor := Color(Game.PINT[int(Game.s.cor)][1])
	var eq := Color(Game.EQUIPES[Game.equipe_de(Game.EU)][1])
	var k := "%s|%d|%s|%s" % [cat, g, cor.to_html(), eq.to_html()]
	if k == _chave:
		return
	_chave = k
	for c in get_children():
		c.queue_free()
	var T: Array = Game.PISTAS[g]
	r = {"C": Game.paleta(T, cat), "cat": cat, "T": T, "g": g, "terra": cat == "rali", "RW": 1100.0, "N": 33, "BOX0": 0, "BOX1": 0}
	nev = 140.0
	m_mundo = _mat(0, _textura_detalhe())
	m_mundo.set_shader_parameter("linhas", 0.0 if r.terra else 1.0)
	m_mundo.set_shader_parameter("sulcos", 1.0 if r.terra else 0.0)
	m_cor = _mat(2, null)
	eu = _no_carro(cor, eq)
	eu.position = Vector3(0, 0, 4.0)  # parado logo antes da faixa de largada (segmento 33 = N: começo da volta)
	cam = Camera3D.new()
	cam.fov = 50.0
	add_child(cam)
	cam.current = true
	if not com_fundo:
		return
	# um trecho reto de pista (a largada fica logo atrás do carro) e o céu da pista
	NT = 60
	P.resize(NT + 1)
	H.resize(NT + 1)
	for i in NT + 1:
		P[i] = Vector3(0, 0, 6.0 - i * 2.0)
		H[i] = 0.0
	var chao := MeshInstance3D.new()
	chao.mesh = _malha_pista(3, NT)  # começa no 3 para só haver uma faixa de largada
	chao.position.z = 60.0           # segmento 33 em z = 0
	add_child(chao)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = r.C.ceu0
	cam.environment = env
	ceu = MeshInstance3D.new()
	ceu.mesh = _malha_ceu()
	var mc := _mat(3, _textura_ceu())
	mc.render_priority = -10
	mc.set_shader_parameter("nuvens", 0.0 if r.T[6] else 1.0)
	ceu.material_override = mc
	add_child(ceu)


func _process(dt: float) -> void:
	if cam == null or not is_visible_in_tree():
		return
	_ang += dt * (0.22 if com_fundo else 0.6)
	var raio := 15.0 if com_fundo else 6.0
	var p := eu.position + Vector3(sin(_ang) * raio, 3.4 if com_fundo else 1.8, cos(_ang) * raio)
	var alvo := eu.position + Vector3.UP * 0.7
	if com_fundo:  # mira à direita do carro: ele aparece à esquerda, fora da coluna de botões do menu
		alvo += (alvo - p).cross(Vector3.UP).normalized() * 7.5
	cam.fov = 50.0 if com_fundo else 36.0
	cam.look_at_from_position(p, alvo)
	if ceu:
		ceu.position = cam.position
