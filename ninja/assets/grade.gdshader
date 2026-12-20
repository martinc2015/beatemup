shader_type canvas_item;

uniform float vignette_strength = 0.85;
uniform float grain_amount = 0.035;
uniform vec3 tint = vec3(1.0, 0.98, 0.96);
uniform float scanline = 0.06;
uniform float pulse = 0.0;

float hash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
    vec2 uv = UV;
    float d = distance(uv * vec2(1.15, 1.5), vec2(0.575, 0.75));
    float vig = smoothstep(0.42, 1.08, d) * vignette_strength;
    vig *= 1.0 - smoothstep(0.80, 0.94, uv.y) * 0.72;
    // subtle top/bottom cinematic bars feel via darkening edges
    float edge = smoothstep(0.0, 0.08, uv.y) * smoothstep(1.0, 0.92, uv.y);
    float line = 0.5 + 0.5 * sin(uv.y * 360.0 * 3.14159);
    float scan = mix(1.0, 0.92 + 0.08 * line, scanline);
    vec3 grade = tint * scan;
    // warm center, cooler corners
    grade *= mix(vec3(0.90, 0.93, 1.02), vec3(1.02, 0.99, 0.95), 1.0 - d * 0.45);
    COLOR = vec4(vec3(0.02, 0.015, 0.05) * grade, vig * 0.74);
    // danger pulse (boss/low hp) subtly reddens edges
    COLOR.r += pulse * vig * 0.10;
    float g = hash(floor(uv * vec2(640.0, 360.0)) + floor(TIME * 24.0)) - 0.5;
    COLOR.rgb += vec3(g) * grain_amount * (1.0 - COLOR.a);
    COLOR.a += abs(g) * grain_amount;
    COLOR.rgb *= mix(1.0, edge, 0.08);
}
