// Visual PS1/N64: sem luz (as cores já vêm sombreadas), vértices presos numa grade grossa (tremem),
// textura afim (entorta como no PS1), névoa por distância e cor de 15 bits com pontilhado 4x4.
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

varying vec3 uvw;
varying float dist;

void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	dist = length(v.xyz);
	vec4 p = PROJECTION_MATRIX * v;
	if (modo != 3 && p.w > 0.0) {
		p.xy = round(p.xy / p.w * grade) / grade * p.w;
	}
	POSITION = p;
	uvw = vec3(UV * p.w, p.w);  // dividido no fragmento: interpolação linear na tela (afim)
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
