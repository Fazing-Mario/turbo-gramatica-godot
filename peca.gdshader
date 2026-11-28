// Ícone de peça como sprite de console: contorno escuro de 1 pixel, relevo (luz de cima à esquerda),
// sombra projetada e, na vitrine da loja (brilho = 1), a peça flutua e um reflexo passa por cima.
shader_type canvas_item;

uniform float brilho = 0.0;
uniform float altura = 64.0;  // altura do ícone na tela, para o degradê de volume ir de cima a baixo
uniform vec4 contorno : source_color = vec4(0.03, 0.03, 0.07, 1.0);

varying vec2 local;

void vertex() {
	local = VERTEX;
	VERTEX.y += sin(TIME * 2.2) * 4.0 * brilho;
}

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec4 c = texture(TEXTURE, UV);
	if (c.a < 0.5) {
		float viz = max(max(texture(TEXTURE, UV + vec2(px.x, 0.0)).a, texture(TEXTURE, UV - vec2(px.x, 0.0)).a),
			max(texture(TEXTURE, UV + vec2(0.0, px.y)).a, texture(TEXTURE, UV - vec2(0.0, px.y)).a));
		if (viz > 0.5) {
			COLOR = contorno;
		} else if (texture(TEXTURE, UV - px * 2.0).a > 0.5) {
			COLOR = vec4(0.0, 0.0, 0.0, 0.45);  // sombra projetada para baixo e para a direita
		} else {
			COLOR = vec4(0.0);
		}
	} else {
		vec3 rgb = c.rgb;
		// volume: mais claro em cima, mais escuro embaixo, em faixas pontilhadas (pixel do atlas, como sprite de console)
		float bayer[16] = {0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0};
		ivec2 q = ivec2(floor(UV / px)) % 4;
		float luz = mix(1.2, 0.74, clamp(local.y / altura, 0.0, 1.0)) + (bayer[q.y * 4 + q.x] / 16.0 - 0.5) * 0.09;
		rgb *= floor(luz * 10.0 + 0.5) / 10.0;
		if (texture(TEXTURE, UV - px).a < 0.5) {
			rgb = mix(rgb, vec3(1.0), 0.38);   // borda que pega luz
		} else if (texture(TEXTURE, UV + px).a < 0.5) {
			rgb *= 0.62;                       // borda na sombra
		}
		if (brilho > 0.0) {  // faixa de reflexo atravessando na diagonal a cada ~3 s
			float onda = fract(TIME * 0.33) * 3.2 - 1.0;
			float d = (local.x + local.y * 0.6) / 360.0 - onda;
			rgb += vec3(smoothstep(0.07, 0.0, abs(d)) * 0.5 * brilho);
		}
		COLOR = vec4(rgb, 1.0);
	}
}
