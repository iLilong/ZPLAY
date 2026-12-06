// ZPLAY Action Detail: bounded, single-frame inverse-blur approximation.
// Enhances residual luminance detail; does not reconstruct missing information.
// No frame blending, AI face reconstruction, or source modification.
// Runs before scaling at native resolution as well as on resized video.
// SPDX-License-Identifier: GPL-2.0-or-later
//!HOOK MAIN
//!BIND HOOKED
//!DESC ZPLAY Action Detail - restrained local deblur
vec4 hook() {
    vec4 s = HOOKED_tex(HOOKED_pos);
    vec2 x = vec2(HOOKED_pt.x, 0.0);
    vec2 y = vec2(0.0, HOOKED_pt.y);
    const vec3 k = vec3(0.2126, 0.7152, 0.0722);
    float c = dot(s.rgb, k);
    float a = dot(HOOKED_tex(HOOKED_pos-x).rgb,k);
    float b = dot(HOOKED_tex(HOOKED_pos+x).rgb,k);
    float d = dot(HOOKED_tex(HOOKED_pos-y).rgb,k);
    float e = dot(HOOKED_tex(HOOKED_pos+y).rgb,k);
    float f = dot(HOOKED_tex(HOOKED_pos-2.0*x).rgb,k);
    float g = dot(HOOKED_tex(HOOKED_pos+2.0*x).rgb,k);
    float h = dot(HOOKED_tex(HOOKED_pos-2.0*y).rgb,k);
    float i = dot(HOOKED_tex(HOOKED_pos+2.0*y).rgb,k);
    float lo = min(min(c,min(min(a,b),min(d,e))),min(min(f,g),min(h,i)));
    float hi = max(max(c,max(max(a,b),max(d,e))),max(max(f,g),max(h,i)));
    float range = hi-lo;
    // High-pass compensation approximates a small isotropic blur inverse.
    // Suppress tiny noise and reduce gain around already high-contrast edges.
    float blur_near = (a+b+d+e)*0.25;
    float blur_far = (f+g+h+i)*0.25;
    float detail = c-mix(blur_near,blur_far,0.42);
    float gain = 0.85 * smoothstep(0.003,0.015,range)
                        * (1.0-0.50*smoothstep(0.15,0.45,range));
    float correction = clamp(detail*gain,-0.045,0.045);
    // Bound halos and avoid bringing clipped highlights/shadows out of range.
    float allowance = min(range*0.08,0.012);
    float restored = clamp(c+correction,lo-allowance,hi+allowance);
    vec3 out_rgb = s.rgb + vec3(restored-c);
    // Preserve source chroma and alpha, limiting any new negative component.
    if (restored<c) out_rgb=max(out_rgb,min(s.rgb,vec3(0.0)));
    return vec4(out_rgb,s.a);
}
