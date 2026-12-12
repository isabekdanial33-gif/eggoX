shader_type spatial;
// Shared surface shader for the stairwell: PBR textures with brightness/tint control,
// wall scratches, wear grime. Uses the mesh UV (template models from Blender, 1 UV = 1 m)
// or, with use_world, a world-space box projection for code-built geometry.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D scratch_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform bool use_world = false;
uniform float tile = 1.0;
uniform vec3 tint = vec3(1.0);
uniform float gray_mix = 0.0;
uniform float bright = 1.0;
uniform float contrast = 1.0;
uniform float pivot = 0.18;
uniform float rough_lo = 0.5;
uniform float rough_hi = 0.9;
uniform float normal_strength = 1.0;
uniform float scratch_scale = 0.32;
uniform float scratch_amount = 0.0;
uniform vec3 scratch_color = vec3(0.4, 0.42, 0.34);
uniform float metallic = 0.0;
uniform float grime = 0.0;
// baked Cycles lighting (tools/blender/bake_lightmaps.py): irradiance with all lamps on + each lamp's share
uniform bool use_lightmap = false;
uniform sampler2D lm_all : hint_default_black, filter_linear, repeat_disable;
uniform sampler2D lm_frac : hint_default_black, filter_linear, repeat_disable;
uniform sampler2D lm_frac2 : hint_default_black, filter_linear, repeat_disable;
uniform float lm_scale = 1.0;
uniform sampler2D lm_ao : hint_default_white, filter_linear, repeat_disable;
uniform float dirt = 0.0;        // dust/grime collected in corners (from the baked AO mask)
uniform float waves = 0.0;       // large, soft unevenness of hand-plastered walls
instance uniform vec4 lamp_b = vec4(1.0);    // L(f), M(f), L(f-1), M(f-1) brightness 0..1
instance uniform vec4 lamp_b2 = vec4(1.0);   // L(f+1), M(f+1)

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = UV;
	if (use_world) {
		vec3 an = abs(wnrm);
		if (an.y > an.x && an.y > an.z) uv = wpos.xz;
		else if (an.x > an.z) uv = wpos.zy;
		else uv = wpos.xy;
	}
	vec2 tuv = uv / tile;
	vec3 c = texture(albedo_tex, tuv).rgb;
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(c, vec3(l), gray_mix);
	c = max(mix(vec3(pivot), c, contrast), vec3(0.0));
	c *= bright * tint;
	float s = texture(scratch_tex, uv * scratch_scale).r * scratch_amount;
	c = mix(c, scratch_color, clamp(s, 0.0, 1.0));
	// grime: low on the wall and in large-scale blotches, grows with wear
	float blot = texture(albedo_tex, uv * 0.11 + vec2(0.37, 0.61)).r;
	c *= 1.0 - grime * (0.35 * smoothstep(0.35, 0.75, blot));
	float dirt_k = 0.0;
	if (use_lightmap && dirt > 0.0) {
		float ao = texture(lm_ao, UV2).r;
		dirt_k = clamp(dirt * pow(1.0 - ao, 0.8) * (0.5 + 1.0 * blot), 0.0, 0.85);
		c = mix(c, c * vec3(0.52, 0.48, 0.42), dirt_k);
	}
	ALBEDO = c;
	if (use_lightmap) {
		vec3 irr = texture(lm_all, UV2).rgb * (dot(texture(lm_frac, UV2), lamp_b) + dot(texture(lm_frac2, UV2), lamp_b2));
		EMISSION = c * irr * lm_scale;
	}
	float r = texture(rough_tex, tuv).r;
	ROUGHNESS = clamp(mix(rough_lo, rough_hi, r) - s * 0.25 + dirt_k * 0.2, 0.02, 1.0);
	METALLIC = metallic;
	vec3 nm = texture(normal_tex, tuv).rgb;
	if (waves > 0.0) {
		vec2 big = texture(normal_tex, uv * 0.085 + vec2(0.31, 0.17)).rg * 2.0 - 1.0;
		nm.rg = clamp(nm.rg + big * waves, 0.0, 1.0);
	}
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = normal_strength;
}
