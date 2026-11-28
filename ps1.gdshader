// Visual PS1/N64: sem luz (as cores já vêm sombreadas), vértices presos numa grade grossa (tremem),
// textura afim (entorta como no PS1), névoa por distância e cor de 15 bits com pontilhado 4x4.
// Extras: cenário vivo (plantas balançam, torcida e bandeiras trocam de quadro), faróis à noite, nuvens.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

uniform sampler2D tex : filter_nearest, repeat_enable;
// 0 = detalhe (R ruído, G linha branca, B sulco) sobre a cor do vértice; 1 = cor do atlas, com recorte;
// 2 = só a cor do vértice; 3 = céu (sem névoa, sem tremor)
uniform int modo = 0;
uniform float linhas = 1.0;
uniform float sulcos = 0.0;
uniform vec4 nevoa : source_color = vec4(1.0);
uniform float nev_ini = 60.0;
uniform float nev_fim = 320.0;
uniform vec2 grade = vec2(120.0, 68.0);
uniform float noite = 0.0;                        // 1 = GP noturno: mundo mais escuro e faróis
uniform vec3 farol = vec3(0.0);                   // carro do jogador e para onde ele aponta
uniform vec3 farol_dir = vec3(0.0, 0.0, -1.0);
uniform float nuvens = 0.0;                       // nuvens andando no céu (modo 3)

varying vec3 uvw;
varying float dist;
varying vec3 mundo;

float ruido(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = fract(sin(dot(i, vec2(127.1, 311.7))) * 43758.5);
	float b = fract(sin(dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7))) * 43758.5);
	float c = fract(sin(dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7))) * 43758.5);
	float d = fract(sin(dot(i + vec2(1.0, 1.0), vec2(127.1, 311.7))) * 43758.5);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 uv = UV;
	if (modo == 1) {
		// cenário: COLOR.r = balança (plantas), COLOR.g = quadros de animação / 4, COLOR.b = vértice de cima,
		// COLOR.a = fase do objeto; UV2 = distância no atlas de um quadro para o seguinte
		float fase = COLOR.a * 6.2831;
		w.xz += vec2(sin(TIME * 1.6 + fase), cos(TIME * 1.1 + fase)) * 0.35 * COLOR.r * COLOR.b;
		float nq = round(COLOR.g * 4.0);
		if (nq > 1.5) {
			uv += UV2 * floor(mod(TIME * (nq > 2.5 ? 9.0 : 5.0) + COLOR.a * 4.0, nq));
		}
	}
	mundo = w;
	vec4 v = VIEW_MATRIX * vec4(w, 1.0);
	dist = length(v.xyz);
	vec4 p = PROJECTION_MATRIX * v;
	if (modo != 3 && p.w > 0.0) {
		p.xy = round(p.xy / p.w * grade) / grade * p.w;
	}
	POSITION = p;
	uvw = vec3(uv * p.w, p.w);  // dividido no fragmento: interpolação linear na tela (afim)
}

void fragment() {
	vec2 uv = uvw.xy / uvw.z;
	vec3 c = COLOR.rgb;
	if (modo == 0) {
		vec4 t = texture(tex, uv);
		c *= t.r;
		c = mix(c, vec3(0.92), t.g * linhas);
		c = mix(c, c * 0.72, t.b * sulcos);
	} else if (modo == 1) {
		vec4 t = texture(tex, uv);
		if (t.a < 0.5) {
			discard;
		}
		c = t.rgb;
	} else if (modo == 3) {
		c = texture(tex, uv).rgb;
		if (nuvens > 0.0 && uv.y < 0.3) {  // blocos de nuvem andando devagar, só no alto do céu
			vec2 q = floor(vec2(uv.x * 512.0 + TIME * 3.0, uv.y * 128.0) / vec2(5.0, 2.0));
			float n = ruido(q * vec2(0.16, 0.45)) * 0.65 + ruido(q * vec2(0.4, 1.1)) * 0.35;
			c = mix(c, vec3(1.0), smoothstep(0.55, 0.7, n) * smoothstep(0.3, 0.12, uv.y) * 0.85 * nuvens);
		}
	}
	if (noite > 0.0 && modo != 3) {  // faróis: cone de luz quente na frente do carro do jogador
		vec3 d = mundo - farol;
		float frente = dot(d, farol_dir);
		float lado = length(d - farol_dir * frente);
		float luz = step(0.0, frente) * smoothstep(50.0, 6.0, frente) * smoothstep(3.0 + frente * 0.35, 1.0 + frente * 0.12, lado);
		c = c * (1.0 - 0.25 * noite) + c * luz * noite * vec3(1.5, 1.4, 1.1);
	}
	if (modo != 3) {
		c = mix(c, nevoa.rgb, smoothstep(nev_ini, nev_fim, dist));
	}
	float bayer[16] = {0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0};
	ivec2 q = ivec2(FRAGCOORD.xy) % 4;
	float d = (bayer[q.y * 4 + q.x] / 16.0 - 0.5) / 31.0;
	c = floor(clamp(c + d, 0.0, 1.0) * 31.0 + 0.5) / 31.0;
	ALBEDO = c;
}
