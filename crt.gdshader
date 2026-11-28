// Linhas de TV de tubo sobre a imagem ampliada (modo 3D): escurece o terço de baixo de cada pixel interno.
shader_type canvas_item;

uniform float linhas = 240.0;  // altura interna da imagem (o VP da corrida)

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	c.rgb *= fract(UV.y * linhas) > 0.66 ? 0.86 : 1.0;
	COLOR = c;
}
