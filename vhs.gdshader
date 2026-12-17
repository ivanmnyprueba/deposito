shader_type canvas_item;
// Filtro VHS / baja resolución. Se aplica sobre toda la pantalla.

uniform sampler2D pantalla : hint_screen_texture, repeat_disable, filter_nearest;
uniform vec2 resolucion = vec2(640.0, 360.0);   // más bajo = más pixelado
uniform float aberracion : hint_range(0.0, 0.01) = 0.0015;
uniform float scanlines : hint_range(0.0, 1.0) = 0.18;
uniform float ruido : hint_range(0.0, 0.3) = 0.07;
uniform float vineta : hint_range(0.0, 1.0) = 0.6;

void fragment() {
	// Bajar la resolución
	vec2 uv = (floor(SCREEN_UV * resolucion) + 0.5) / resolucion;

	// Temblor horizontal ocasional, como una cinta gastada
	float temblor = step(0.985, sin(TIME * 2.0 + uv.y * 25.0)) * 0.004;
	uv.x += temblor;

	// Aberración cromática
	float r = texture(pantalla, uv + vec2(aberracion, 0.0)).r;
	float g = texture(pantalla, uv).g;
	float b = texture(pantalla, uv - vec2(aberracion, 0.0)).b;
	vec3 col = vec3(r, g, b);

	// Líneas de escaneo (una fila sí, una no)
	float fila = mod(floor(SCREEN_UV.y * resolucion.y), 2.0);
	col *= 1.0 - scanlines * fila;

	// Ruido de cinta
	float n = fract(sin(dot(uv + fract(TIME), vec2(12.9898, 78.233))) * 43758.5453);
	col += (n - 0.5) * ruido;

	// Colores un poco lavados
	float gris = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(gris), col, 0.8);

	// Viñeta en los bordes
	float d = distance(SCREEN_UV, vec2(0.5));
	col *= 1.0 - vineta * smoothstep(0.35, 0.95, d);

	COLOR = vec4(col, 1.0);
}
