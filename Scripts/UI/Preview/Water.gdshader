// Вода в затопленной комнате, как WaterRenderer в игре: то, что за водой (стены), искажается картой нормалей
// waterbump.png, которая медленно течёт в двух направлениях, и окрашивается цветом воды; у поверхности — светлая кромка
shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear;
uniform sampler2D bump : repeat_enable, filter_linear;
uniform vec2 world_origin;          // мировые пиксели в левом верхнем углу (ось Y вверх)
uniform float zoom = 1.0;
uniform vec2 wave_pos;              // сдвиг течения
uniform float surface_y;            // где поверхность и дно (локальные пиксели превью)
uniform float bottom_y;
uniform vec2 distortion = vec2(0.012, 0.012);
uniform vec4 water_color : source_color = vec4(0.42, 0.58, 0.66, 1.0);
uniform vec4 deep_color : source_color = vec4(0.02, 0.07, 0.10, 1.0);
uniform vec4 surface_color : source_color = vec4(0.55, 0.70, 0.70, 1.0);

varying vec2 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	if (local.y < surface_y || local.y > bottom_y) discard;
	vec2 world = vec2(world_origin.x + local.x / zoom, world_origin.y - local.y / zoom);
	vec2 uv = world / 1024.0;
	vec2 n1 = texture(bump, uv * vec2(2.0, 1.5) + wave_pos).rg;
	vec2 n2 = texture(bump, uv * vec2(1.4, 1.1) - wave_pos * 2.0).rg;
	vec2 offset = ((n1 + n2) * 0.5 - 0.5) * distortion;
	vec3 behind = texture(screen_texture, SCREEN_UV + offset).rgb;
	vec3 col = behind * water_color.rgb + deep_color.rgb;
	float edge = local.y - surface_y;
	col = mix(col, surface_color.rgb, (1.0 - smoothstep(0.0, 3.0 * zoom, edge)) * 0.6);
	COLOR = vec4(col, 1.0);
}
