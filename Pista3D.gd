extends Node3D
## Modo 3D retrô (PS1/N64): monta um mundo 3D com os mesmos dados da pista 2D (curva, y1, y2, spr, pk) e,
## a cada quadro, põe câmera, carros e caixas onde o Race.gd diz. A corrida (física, IA, perguntas, HUD)
## continua toda no Race.gd; aqui só se desenha. Cenário = recortes do atlas 2D em pé, de frente para a pista.

const S := 0.01         # unidades da pista 2D -> metros
const KC := 0.002       # giro do rumo por unidade de curva, por segmento (curva 6 = raio de ~170 m)
const LADO := 12.0      # chão de cada lado, em meias-larguras de pista
const BLOCO := 60       # segmentos por pedaço de malha (recorte por distância)
const SHADER := preload("res://ps1.gdshader")
# colunas da faixa transversal: [x0, x1, tipo] em meias-larguras de pista (c chão, z zebra, d zebra do box, p pista)
const COLS := [[-LADO, -6.0, "c"], [-6.0, -2.5, "c"], [-2.5, -1.13, "c"], [-1.13, -1.0, "z"], [-1.0, -0.5, "p"],
	[-0.5, 0.0, "p"], [0.0, 0.5, "p"], [0.5, 1.0, "p"], [1.0, 1.13, "d"], [1.13, 2.5, "c"], [2.5, 6.0, "c"], [6.0, LADO, "c"]]

var r                               # a corrida (Race.gd)
var P := PackedVector3Array()       # centro da pista no início de cada segmento; passa de N para a volta emendar
var H := PackedFloat32Array()       # rumo no início de cada segmento
var NT := 0
var nev := 300.0
var cam: Camera3D
var ceu: MeshInstance3D
var eu: Node3D
var rivais: Array = []
var caixas: Array = []
var blocos: Array = []
var m_mundo: ShaderMaterial
var m_cen: ShaderMaterial
var m_cor: ShaderMaterial
var cenario_ok := false
var _v := PackedVector3Array()      # buffers de montagem (ver _quad e _bloco)
var _c := PackedColorArray()
var _u := PackedVector2Array()
var _u2 := PackedVector2Array()     # só no cenário: distância no atlas até o próximo quadro de animação
var pos_fx: ShaderMaterial          # efeitos de tela por cima do 3D (velocidade, nitro, neve, vinheta)
const PLANTAS := ["arvore", "pinheiro", "palmeira", "arbusto"]


func monta(race) -> void:
	r = race
	nev = r.DRAW * r.SEG * S * 0.9
	# shortcut: a pista 2D não fecha um circuito de verdade; ela segue reto depois do fim com uma cópia do começo,
	# então a câmera pula do fim para o início sem ver diferença. Trechos distantes podem se cruzar no mapa.
	NT = r.N + r.DRAW + 20
	P.resize(NT + 1)
	H.resize(NT + 1)
	var p := Vector3.ZERO
	var h := 0.0
	for k in NT + 1:
		var i: int = k % r.N
		P[k] = Vector3(p.x, r.y1[i] * S, p.z)
		H[k] = h
		h += r.curva[i] * KC
		p += Vector3(sin(h), 0.0, -cos(h)) * r.SEG * S
	m_mundo = _mat(0, _textura_detalhe())
	m_mundo.set_shader_parameter("linhas", 0.0 if r.terra else 1.0)
	m_mundo.set_shader_parameter("sulcos", 1.0 if r.terra else 0.0)
	m_cen = _mat(1, null)
	m_cor = _mat(2, null)
	for k0 in range(0, NT, BLOCO):
		var mi := MeshInstance3D.new()
		mi.mesh = _malha_pista(k0, mini(NT, k0 + BLOCO))
		mi.visibility_range_end = nev + BLOCO * r.SEG * S
		add_child(mi)
		blocos.append([mi, k0])
	eu = _no_carro(r.cor, r.faixa)
	for c in r.cars:
		rivais.append(_no_carro(c.cor, c.faixa))
	cam = Camera3D.new()
	cam.fov = 62.0
	cam.near = 0.3
	cam.far = 1000.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = r.C.ceu0
	cam.environment = env
	add_child(cam)
	cam.current = true
	ceu = MeshInstance3D.new()
	ceu.mesh = _malha_ceu()
	var mc := _mat(3, _textura_ceu())
	mc.render_priority = -10
	ceu.material_override = mc
	add_child(ceu)
	var noite := 1.0 if r.T[6] else 0.0
	for m in [m_mundo, m_cen, m_cor]:
		m.set_shader_parameter("noite", noite)
	mc.set_shader_parameter("nuvens", 1.0 - noite)
	# efeitos de tela: um quadrado na frente da câmera, desenhado antes do HUD (2D), que fica nítido
	pos_fx = ShaderMaterial.new()
	pos_fx.shader = preload("res://tela_fx.gdshader")
	var g0: Color = r.C.g0
	pos_fx.set_shader_parameter("neve", 1.0 if g0.get_luminance() > 0.75 else 0.0)
	pos_fx.render_priority = 100
	var fx := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(2, 2)
	fx.mesh = qm
	fx.material_override = pos_fx
	fx.extra_cull_margin = 16384.0
	cam.add_child(fx)
	var crt := ShaderMaterial.new()
	crt.shader = preload("res://crt.gdshader")
	r.get_node("Tela").material = crt


func _mat(modo: int, tex: Texture2D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("modo", modo)
	m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("nevoa", _cor_nevoa())
	m.set_shader_parameter("nev_ini", nev * 0.2)
	m.set_shader_parameter("nev_fim", nev)
	return m


## Névoa = pé das serras clareado pelo ar: o chão distante se funde com a base do céu.
func _cor_nevoa() -> Color:
	return r.C.serra2.lerp(r.C.ceu1, 0.45)


## Posição a s segmentos do início (fracionário), deslocada lat metros para a direita.
func _ponto(s: float, lat: float) -> Vector3:
	var k := clampi(int(s), 0, NT - 1)
	var f := s - k
	var h := lerpf(H[k], H[k + 1], f)
	return P[k].lerp(P[k + 1], f) + Vector3(cos(h), 0.0, sin(h)) * lat


func _quad(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, cor: Color, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	_v.append_array([a, b, cc, a, cc, d])
	_u.append_array([ua, ub, uc, ua, uc, ud])
	for n in 6:
		_c.append(cor)


func _fecha(mat: Material, malha: ArrayMesh = null) -> ArrayMesh:
	var m := malha if malha else ArrayMesh.new()
	if _v.size():
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = _v
		arr[Mesh.ARRAY_COLOR] = _c
		arr[Mesh.ARRAY_TEX_UV] = _u if _u.size() == _v.size() else null
		arr[Mesh.ARRAY_TEX_UV2] = _u2 if _u2.size() == _v.size() else null
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		m.surface_set_material(m.get_surface_count() - 1, mat)
	_v = PackedVector3Array()
	_c = PackedColorArray()
	_u = PackedVector2Array()
	_u2 = PackedVector2Array()
	return m


## Pista, zebras e chão dos segmentos k0..k1-1; cores alternam de 3 em 3 segmentos, como no 2D.
func _malha_pista(k0: int, k1: int) -> ArrayMesh:
	var L: float = r.RW * S
	var C: Dictionary = r.C
	for k in range(k0, k1):
		var i: int = k % r.N
		var alt: bool = (i / 3) % 2 == 1
		var box: bool = i >= r.N - r.BOX0 and i < r.N - r.BOX1
		var va := k / 6.0
		var vb := (k + 1) / 6.0
		var ra := Vector3(cos(H[k]), 0.0, sin(H[k])) * L
		var rb := Vector3(cos(H[k + 1]), 0.0, sin(H[k + 1])) * L
		for col in COLS:
			var x0: float = col[0]
			var x1: float = col[1]
			var cor: Color
			var u0 := 0.5
			var u1 := 0.999
			match col[2]:
				"c": cor = C.g1 if alt else C.g0
				"z": cor = C.z1 if alt else C.z0
				"d": cor = (Color.WHITE if alt else Color("#2a6cf0")) if box else (C.z1 if alt else C.z0)
				"p":
					cor = Color.WHITE if i < 3 else (C.p1 if alt else C.p0)
					u0 = (x0 + 1.0) * 0.249
					u1 = (x1 + 1.0) * 0.249
			_quad(P[k] + ra * x0, P[k] + ra * x1, P[k + 1] + rb * x1, P[k + 1] + rb * x0, cor,
				Vector2(u0, va), Vector2(u1, va), Vector2(u1, vb), Vector2(u0, vb))
	return _fecha(m_mundo)


## Cenário dos segmentos k0..k1-1: cada objeto é um recorte do atlas em pé, virado para quem vem pela pista.
func _poe_cenario() -> void:
	cenario_ok = true
	var reg: Dictionary = r._reg
	for b in blocos:
		var k0: int = b[1]
		for k in range(k0, mini(NT, k0 + BLOCO)):
			var ra := Vector3(cos(H[k]), 0.0, sin(H[k]))
			for e in r.spr[k % r.N]:
				var rg = reg.get(e.k[0])
				if rg == null:
					continue
				var dd: Array = e.dd
				var w: float = dd[2] * r.ESC * S
				var alto: float = w * dd[1] / dd[0]
				var base: Vector3 = P[k] + ra * (e.off * r.RW * S)
				var a := base - ra * (w / 2.0)
				var z := base + ra * (w / 2.0)
				var u0: float = rg.position.x / 2048.0
				var u1: float = rg.end.x / 2048.0
				if e.d < 0:
					var tu := u0
					u0 = u1
					u1 = tu
				var v0: float = rg.position.y / 2048.0
				var v1: float = rg.end.y / 2048.0
				# animação no shader: plantas balançam; torcida (2 quadros) e bandeira (4) trocam de quadro
				var nq := _quadros(e.k, reg)
				var passo := Vector2.ZERO
				if nq > 1:
					passo = (reg[e.k[1]].position - rg.position) / 2048.0
				var fase := fposmod(k * 0.618 + e.off, 1.0)
				var sob := Color(1.0 if e.t in PLANTAS else 0.0, nq / 4.0, 0.0, fase)
				_quad(a, z, z + Vector3.UP * alto, a + Vector3.UP * alto, sob,
					Vector2(u0, v1), Vector2(u1, v1), Vector2(u1, v0), Vector2(u0, v0))
				var n := _c.size()
				for t in [2, 4, 5]:  # vértices de cima (ver a ordem em _quad)
					_c[n - 6 + t] = Color(sob.r, sob.g, 1.0, fase)
				for t in 6:
					_u2.append(passo)
		_fecha(m_cen, b[0].mesh)
	m_cen.set_shader_parameter("tex", r._atlas)
	# caixas "?": cubos com a arte da caixa em todas as faces
	var rc = reg.get("caixa")
	if rc == null:
		return
	var uv := [Vector2(rc.position.x, rc.end.y) / 2048.0, rc.end / 2048.0, Vector2(rc.end.x, rc.position.y) / 2048.0, rc.position / 2048.0]
	var t := 0.9
	var cantos := [Vector3(-t, -t, -t), Vector3(t, -t, -t), Vector3(t, t, -t), Vector3(-t, t, -t),
		Vector3(-t, -t, t), Vector3(t, -t, t), Vector3(t, t, t), Vector3(-t, t, t)]
	for f in [[0, 1, 2, 3], [5, 4, 7, 6], [4, 0, 3, 7], [1, 5, 6, 2], [3, 2, 6, 7], [4, 5, 1, 0]]:
		_quad(cantos[f[0]], cantos[f[1]], cantos[f[2]], cantos[f[3]], Color(0, 0, 0, 0), uv[0], uv[1], uv[2], uv[3])
	var cubo := _fecha(m_cen)
	for pk in r.pk:
		var mi := MeshInstance3D.new()
		mi.mesh = cubo
		mi.position = _ponto(pk.i, pk.off * r.RW * S) + Vector3.UP * 1.6
		add_child(mi)
		caixas.append(mi)


## Quantos quadros o shader alterna: os do atlas, desde que fiquem a passos iguais (senão, só os 2 primeiros).
func _quadros(ks: Array, reg: Dictionary) -> int:
	if ks.size() < 2 or not reg.has(ks[1]):
		return 1
	var passo: Vector2 = reg[ks[1]].position - reg[ks[0]].position
	for j in range(2, ks.size()):
		if not reg.has(ks[j]) or reg[ks[j]].position - reg[ks[0]].position != passo * j:
			return 2
	return ks.size()


## Caixa colorida com sombreado fixo por face (topo claro, laterais médias, frente/trás mais escuras).
func _bloco(centro: Vector3, tam: Vector3, cor: Color) -> void:
	var h := tam / 2.0
	var p := []
	for n in 8:
		p.append(centro + Vector3(h.x if n & 1 else -h.x, h.y if n & 2 else -h.y, h.z if n & 4 else -h.z))
	var nada := Vector2.ZERO
	for f in [[2, 3, 7, 6, 1.0], [0, 1, 5, 4, 0.45], [1, 3, 7, 5, 0.8], [0, 2, 6, 4, 0.8], [0, 1, 3, 2, 0.9], [4, 5, 7, 6, 0.65]]:
		_quad(p[f[0]], p[f[1]], p[f[2]], p[f[3]], cor * Color(f[4], f[4], f[4]), nada, nada, nada, nada)


## Carro low-poly da categoria (frente = -Z), com chama de nitro escondida ("nitro").
func _no_carro(cor: Color, fx: Color) -> Node3D:
	var preto := Color("#151515")
	var vidro := Color("#1c2850")
	if r.cat == "formula":
		_bloco(Vector3(0, 0.45, 0), Vector3(0.9, 0.5, 4.6), cor)
		_bloco(Vector3(0, 0.35, -2.6), Vector3(0.6, 0.3, 0.8), cor)
		for sx in [-1.0, 1.0]:
			_bloco(Vector3(sx * 0.75, 0.4, 0.3), Vector3(0.6, 0.4, 1.8), cor.darkened(0.15))
			_bloco(Vector3(sx * 0.6, 0.8, 2.2), Vector3(0.1, 0.7, 0.1), Color("#222222"))
			for sz in [-1.6, 1.5]:
				_bloco(Vector3(sx * 1.3, 0.42, sz), Vector3(0.55, 0.84, 0.8), preto)
		_bloco(Vector3(0, 0.75, 0.0), Vector3(0.6, 0.25, 1.0), Color("#111111"))
		_bloco(Vector3(0, 0.92, 0.1), Vector3(0.36, 0.3, 0.4), fx)
		_bloco(Vector3(0, 0.2, -2.95), Vector3(2.6, 0.08, 0.5), fx)
		_bloco(Vector3(0, 1.15, 2.2), Vector3(2.2, 0.1, 0.6), fx)
	else:
		var ride := 0.6 if r.cat == "rali" else 0.35
		var roda := 0.9 if r.cat == "rali" else 0.7
		var comp_ := 5.0 if r.cat == "stock" else 4.7
		_bloco(Vector3(0, ride + 0.35, 0), Vector3(2.4, 0.7, comp_), cor)
		_bloco(Vector3(0, ride + 0.72, 0), Vector3(0.6, 0.04, comp_ + 0.02), fx)
		_bloco(Vector3(0, ride + 0.95, 0.4), Vector3(2.0, 0.5, 2.3), cor.darkened(0.2))
		_bloco(Vector3(0, ride + 0.95, -0.77), Vector3(1.9, 0.42, 0.04), vidro)
		_bloco(Vector3(0, ride + 0.95, 1.57), Vector3(1.9, 0.42, 0.04), vidro)
		for sx in [-1.0, 1.0]:
			_bloco(Vector3(sx * 0.8, ride + 0.45, comp_ / 2.0 + 0.01), Vector3(0.5, 0.18, 0.04), Color("#ff3030"))
			_bloco(Vector3(sx * 0.8, ride + 0.45, -comp_ / 2.0 - 0.01), Vector3(0.5, 0.18, 0.04), Color("#ffe9a0"))
			for sz in [-1.5, 1.5]:
				_bloco(Vector3(sx * 1.15, roda / 2.0, sz), Vector3(0.45, roda, 0.8), preto)
	var raiz := Node3D.new()
	var corpo := MeshInstance3D.new()
	corpo.mesh = _fecha(m_cor)
	raiz.add_child(corpo)
	for sx in [-0.6, 0.6]:
		_bloco(Vector3(sx, 0.5, 2.7), Vector3(0.3, 0.3, 0.7), Color("#ff7a1a"))
	var chama := MeshInstance3D.new()
	chama.name = "nitro"
	chama.mesh = _fecha(m_cor)
	chama.visible = false
	raiz.add_child(chama)
	add_child(raiz)
	return raiz


func _poe_carro(no: Node3D, s: float, lat: float, giro: float, nitro: bool) -> void:
	var a := _ponto(s, lat)
	no.look_at_from_position(a, _ponto(s + 1.5, lat))
	no.rotate_object_local(Vector3.UP, -giro)
	no.get_node("nitro").visible = nitro and Time.get_ticks_msec() % 120 < 80


## Chamado pelo Race._desenha a cada quadro.
func quadro() -> void:
	if not cenario_ok and r._atlas:
		_poe_cenario()
	var L: float = r.RW * S
	var sc: float = r.pos / r.SEG
	var s_eu: float = sc + r.PZ / r.SEG
	var pc := _ponto(sc, r.x * L * 0.85) + Vector3.UP * 3.4
	cam.look_at_from_position(pc, _ponto(s_eu + 6.0, r.x * L * 0.6) + Vector3.UP * 1.2)
	ceu.position = pc
	_poe_carro(eu, s_eu, r.x * L, r.steer * 0.25, r.nitro_t > 0)
	var vel: float = clampf(r.speed / r.VMAX, 0.0, 1.5)
	var nit: float = clampf(r.nitro_t, 0.0, 1.0)  # some no último segundo do nitro
	cam.fov = 62.0 + vel * 5.0 + nit * 10.0
	pos_fx.set_shader_parameter("vel", vel)
	pos_fx.set_shader_parameter("nitro", nit)
	var dir := -eu.global_transform.basis.z
	for m in [m_mundo, m_cen, m_cor]:
		m.set_shader_parameter("farol", eu.global_position)
		m.set_shader_parameter("farol_dir", dir)
	for j in rivais.size():
		var c: Dictionary = r.cars[j]
		var sz: float = c.z / r.SEG
		if sz < sc - 20.0:  # já deu a volta: está na cópia do começo, depois do fim
			sz += r.N
		_poe_carro(rivais[j], sz, c.off * L, c.vir * 0.06, c.nit_t > 0)
	for j in caixas.size():
		caixas[j].visible = r.pk[j].t <= r.t
		caixas[j].rotation.y = r.t * 2.0


## Textura de detalhe 64x64: metade esquerda = asfalto (R ruído, G linhas, B sulcos do rali); direita = chão.
func _textura_detalhe() -> ImageTexture:
	var im := Image.create(64, 64, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for y in 64:
		for x in 64:
			var lin := 0.0
			var sul := 0.0
			var ru: float
			if x < 32:
				ru = 0.84 + rng.randf() * 0.16
				if x == 1 or x == 30 or ((x == 10 or x == 21) and y < 32):
					lin = 1.0
				if x in [8, 11, 20, 23]:
					sul = 1.0
			else:
				ru = 0.86 + 0.14 * fposmod(sin(float((x / 2) * 37 + (y / 2) * 91)) * 4375.85, 1.0)
			im.set_pixel(x, y, Color(ru, lin, sul))
	return ImageTexture.create_from_image(im)


## Cilindro do céu em volta da câmera: degradê, sol/lua, estrelas (pistas noturnas) e duas serras.
func _textura_ceu() -> ImageTexture:
	var W := 512
	var im := Image.create(W, 128, false, Image.FORMAT_RGB8)
	var C: Dictionary = r.C
	var rng := RandomNumberGenerator.new()
	rng.seed = 50 + r.g
	var fs := []
	for n in 6:
		fs.append(rng.randf() * TAU)
	for y in 128:  # abaixo do horizonte, a cor da névoa: a pista some na distância sem deixar fresta de céu
		var cor: Color = C.ceu0.lerp(C.ceu1, y / 63.0) if y < 64 else _cor_nevoa()
		for x in W:
			im.set_pixel(x, y, cor)
	if r.T[6]:
		for n in 90:
			im.set_pixel(rng.randi() % W, rng.randi() % 40, Color("#ffe9a0") if n % 3 else Color.WHITE)
	for y in range(-9, 10):
		for x in range(-9, 10):
			if x * x + y * y <= 72:
				im.set_pixel(posmod(16 + x, W), 34 + y, C.astro)
	for x in W:
		var a := x * TAU / W
		var h1 := 16.0 + 9.0 * sin(a * 3.0 + fs[0]) + 5.0 * sin(a * 7.0 + fs[1]) + 2.0 * sin(a * 17.0 + fs[2])
		var h2 := 7.0 + 4.0 * sin(a * 5.0 + fs[3]) + 2.5 * sin(a * 11.0 + fs[4]) + 1.0 * sin(a * 23.0 + fs[5])
		for y in range(64 - int(h1), 64):
			im.set_pixel(x, y, C.serra1)
		for y in range(64 - int(h2), 64):
			im.set_pixel(x, y, C.serra2)
	return ImageTexture.create_from_image(im)


func _malha_ceu() -> ArrayMesh:
	var R := 700.0
	var hh := R * tan(deg_to_rad(25.0))
	for i in 32:
		var a0 := i * TAU / 32.0
		var a1 := (i + 1) * TAU / 32.0
		var p0 := Vector3(sin(a0) * R, 0.0, -cos(a0) * R)
		var p1 := Vector3(sin(a1) * R, 0.0, -cos(a1) * R)
		_quad(p0 + Vector3.UP * hh, p1 + Vector3.UP * hh, p1 - Vector3.UP * hh, p0 - Vector3.UP * hh, Color.WHITE,
			Vector2(i / 32.0, 0.0), Vector2((i + 1) / 32.0, 0.0), Vector2((i + 1) / 32.0, 1.0), Vector2(i / 32.0, 1.0))
	return _fecha(null)
