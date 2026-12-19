shader_type canvas_item;

uniform float vignette_strength = 0.85;
uniform float grain_amount = 0.035;

float hash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
    vec2 uv = UV;
    float d = distance(uv * vec2(1.15, 1.5), vec2(0.575, 0.75));
    float vig = smoothstep(0.45, 1.05, d) * vignette_strength;
    vig *= 1.0 - smoothstep(0.80, 0.94, uv.y) * 0.72;
    COLOR = vec4(vec3(0.02, 0.015, 0.05), vig * 0.72);
    float g = hash(floor(uv * vec2(640.0, 360.0)) + floor(TIME * 24.0)) - 0.5;
    COLOR.rgb += vec3(g) * grain_amount * (1.0 - COLOR.a);
    COLOR.a += abs(g) * grain_amount;
}
