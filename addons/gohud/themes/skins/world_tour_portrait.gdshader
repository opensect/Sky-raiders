shader_type canvas_item;

// Rounded-corner clip + top/bottom edge fade for GoWorldTourPortrait.
// Uniforms are set by addons/gohud/widgets/go_world_tour_portrait.gd.
uniform vec2 control_size = vec2(100.0, 100.0);
uniform float corner_radius = 0.0;
uniform float edge_fade = 0.0;
uniform float image_top = 0.0;
uniform float image_height = 100.0;

float rounded_box_sdf(vec2 p, vec2 half_size, float radius) {
	vec2 q = abs(p) - half_size + radius;
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
}

void fragment() {
	vec4 col = texture(TEXTURE, UV);
	vec2 px = UV * control_size;
	// Softly rounded corners of the painted frame.
	if (corner_radius > 0.0) {
		float d = rounded_box_sdf(px - control_size * 0.5, control_size * 0.5, corner_radius);
		col.a *= 1.0 - smoothstep(0.0, 1.0, d);
	}
	// Blend the picture's top and bottom edges into the artwork behind.
	// edge_fade is a share of the image height; zero leaves it unchanged.
	if (edge_fade > 0.0) {
		float fade_px = edge_fade * image_height;
		float top_fade = smoothstep(image_top, image_top + fade_px, px.y);
		float bottom_fade = 1.0 - smoothstep(image_top + image_height - fade_px, image_top + image_height, px.y);
		col.a *= top_fade * bottom_fade;
	}
	COLOR = col;
}
