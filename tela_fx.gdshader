// Efeitos de tela do modo 3D, aplicados antes do HUD (que fica nítido por cima): borrão de velocidade
// nas bordas, aberração cromática no nitro, neve caindo (pistas de neve) e vinheta.
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, skip_vertex_transform;

uniform sampler2D tela : hint_screen_texture, filter_nearest;
uniform float vel = 0.0;     // velocidade / máxima
uniform float nitro = 0.0;   // 0..1 enquanto o nitro queima
uniform float neve = 0.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.0, 1.0);  // QuadMesh 2x2 cobrindo a tela inteira
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 d = uv - vec2(0.5, 0.55);
	float r2 = dot(d, d);
	float k = (vel * vel * 0.05 + nitro * 0.12) * r2;
	vec3 c = vec3(0.0);
	for (int i = 0; i < 4; i++) {
		c += texture(tela, uv - d * k * float(i)).rgb;
	}
	c /= 4.0;
	if (nitro > 0.01) {
		c.r = mix(c.r, texture(tela, uv + d * 0.03 * nitro).r, 0.85);
		c.b = mix(c.b, texture(tela, uv - d * 0.03 * nitro).b, 0.85);
	}
	if (neve > 0.0) {  // três camadas de flocos, as de perto maiores e mais rápidas, com vento
		for (int l = 0; l < 3; l++) {
			float fl = float(l);
			float esc = 34.0 - fl * 9.0;
			vec2 p = vec2(uv.x * esc * 1.78, uv.y * esc - TIME * (1.2 + fl * 0.9));
			p.x += sin(TIME * 0.8 + p.y * 0.35 + fl) * 0.5 + TIME * 0.4;
			vec2 cel = floor(p);
			float h = fract(sin(dot(cel, vec2(12.9898, 78.233)) + fl * 3.1) * 43758.5);
			if (h > 0.8) {
				vec2 centro = vec2(fract(h * 7.0), fract(h * 13.0)) * 0.6 + 0.2;
				if (length(fract(p) - centro) < 0.08 + 0.04 * fl) {
					c = mix(c, vec3(1.0), 0.85 * neve);
				}
			}
		}
	}
	c *= 1.0 - r2 * 0.75;
	ALBEDO = c;
}
