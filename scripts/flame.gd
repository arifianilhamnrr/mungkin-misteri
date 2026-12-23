## A small upright flame that always faces the viewer. The node origin is the wick.
extends RefCounted

const CODE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;
uniform float seed = 0.0;
uniform float strength = 1.0;
// Clear cone at the base, so a wick standing inside the flame stays visible.
uniform float hollow = 0.0;
// Things held in the hand are drawn as if closer, so walls never cut into them.
uniform float held = 1.0;
void vertex() {
	vec3 base = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	// Seen from above, "up" points into the eye and the flame would shrink to a blob on
	// the case. In the hand it then follows the wick instead and keeps its shape.
	if (held < 1.0) {
		vec3 wick = normalize(MODELVIEW_MATRIX[1].xyz);
		up = normalize(mix(up, wick, smoothstep(0.25, 0.75, abs(up.z))));
		up = normalize(vec3(up.xy, clamp(up.z, -0.35, 0.35)));
	}
	vec3 side = normalize(cross(up, -base));
	float tall = length(MODEL_MATRIX[1].xyz);
	float wide = length(MODEL_MATRIX[0].xyz);
	float h = max(0.0, 1.0 - UV.y);
	float sway = (sin(TIME * 9.0 + seed) * 0.6 + sin(TIME * 23.0 + seed * 3.0) * 0.4) * 0.16 * h * h;
	VERTEX = base + side * (VERTEX.x + sway * 0.01) * wide + up * VERTEX.y * tall;
	NORMAL = vec3(0.0, 0.0, 1.0);
	Z_CLIP_SCALE = held;
}
void fragment() {
	float h = 1.0 - UV.y;
	float x = (UV.x - 0.5) * 2.0;
	x += sin(h * 9.0 - TIME * 13.0 + seed) * 0.07 * h;
	float width = 1.45 * sqrt(max(h - 0.04, 0.0)) * pow(max(1.0 - h, 0.0), 0.85);
	float body = 1.0 - smoothstep(width * 0.45, width + 0.02, abs(x));
	float core = 1.0 - smoothstep(width * 0.1, width * 0.65 + 0.01, abs(x));
	core *= smoothstep(0.1, 0.3, h) * (1.0 - smoothstep(0.4, 0.75, h));
	vec3 colour = mix(vec3(1.0, 0.33, 0.04), vec3(1.0, 0.62, 0.14), 1.0 - h);
	colour = mix(colour, vec3(1.0, 0.93, 0.72), core);
	colour = mix(vec3(0.18, 0.34, 0.95), colour, smoothstep(0.03, 0.24, h));
	ALBEDO = colour * strength;
	float cone = (1.0 - smoothstep(0.24, 0.42, h)) * (1.0 - smoothstep(0.18, 0.55, abs(x)));
	ALPHA = body * (1.0 - smoothstep(0.82, 1.0, h)) * (1.0 - hollow * cone);
}
"""

static var _shader: Shader

static func create(height: float, width: float, seed: float = 0.0) -> MeshInstance3D:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	var quad := QuadMesh.new()
	quad.size = Vector2(width, height)
	quad.center_offset = Vector3(0, height * 0.5, 0)
	var material := ShaderMaterial.new()
	material.shader = _shader
	material.set_shader_parameter("seed", seed)
	var flame := MeshInstance3D.new()
	flame.mesh = quad
	flame.material_override = material
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return flame
