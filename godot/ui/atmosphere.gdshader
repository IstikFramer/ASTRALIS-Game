shader_type canvas_item;
render_mode unshaded;

void fragment() {
    vec2 p = UV - vec2(0.52, 0.39);
    p.x *= 1.7778;
    float t = TIME * 0.12;
    float veil = exp(-dot(p,p)*3.9);
    float wave = (p.y + 0.12 * sin(p.x*2.7 + t))*5.0;
    float band = exp(-wave*wave);
    vec3 col = vec3(0.012,0.023,0.035);
    col += vec3(0.022,0.064,0.076)*veil;
    col += vec3(0.022,0.035,0.028)*band*veil;
    float grain = fract(sin(dot(FRAGCOORD.xy,vec2(12.9898,78.233)))*43758.5453);
    col += (grain-0.5)*0.008;
    COLOR = vec4(col,1.0);
}
