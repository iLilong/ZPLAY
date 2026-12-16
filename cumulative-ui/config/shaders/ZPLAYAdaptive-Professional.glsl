//!HOOK MAIN
//!BIND HOOKED
//!DESC ZPLAY adaptive Professional SDR
float z_luma(vec3 c) { return dot(c, vec3(0.2126,0.7152,0.0722)); }
vec4 hook() {
    vec4 src=HOOKED_tex(HOOKED_pos);
    vec3 rgb=src.rgb;
    float y=z_luma(rgb);
    if (y<=0.0 || y>=1.0 || min(min(rgb.r,rgb.g),rgb.b)<0.0 || max(max(rgb.r,rgb.g),rgb.b)>1.0) return src;
    float avg=0.25*(z_luma(HOOKED_texOff(vec2(-1.0,0.0)).rgb)+z_luma(HOOKED_texOff(vec2(1.0,0.0)).rgb)+z_luma(HOOKED_texOff(vec2(0.0,-1.0)).rgb)+z_luma(HOOKED_texOff(vec2(0.0,1.0)).rgb));
    float edge=y-avg;
    float shadow=smoothstep(0.015,0.10,y)*(1.0-smoothstep(0.25,0.75,y));
    float headroom=1.0-smoothstep(0.65,0.96,y);
    float mid=4.0*y*(1.0-y);
    float sharpen=smoothstep(0.008,0.035,abs(edge))*(1.0-smoothstep(0.12,0.32,abs(edge)));
    float delta=0.075*shadow+0.055*(y-0.43)*mid*headroom+0.075*edge*sharpen*mid;
    // Preserve true blacks, highlights and chroma direction; bound RGB to available headroom.
    delta=clamp(delta,-min(min(rgb.r,rgb.g),rgb.b),1.0-max(max(rgb.r,rgb.g),rgb.b));
    return vec4(rgb+vec3(delta),src.a);
}
