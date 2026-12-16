//!HOOK SCALED
//!BIND HOOKED
//!DESC ZPLAY V3 fine grain cleanup and coherent detail
float zf_luma(vec3 c){return dot(c,vec3(0.2126,0.7152,0.0722));}
vec4 hook(){
    vec4 src=HOOKED_tex(HOOKED_pos);
    vec3 rgb=src.rgb;
    float y=zf_luma(rgb);
    float lo=min(min(rgb.r,rgb.g),rgb.b),hi=max(max(rgb.r,rgb.g),rgb.b);
    if(lo<0.0 || hi>1.0 || y<=0.0 || y>=1.0)return src;
    float dark=1.0-smoothstep(0.20,0.72,y);
    float warm=smoothstep(0.015,0.10,rgb.r-rgb.g)*smoothstep(-0.015,0.075,rgb.g-rgb.b)*
               smoothstep(0.12,0.28,y)*(1.0-smoothstep(0.73,0.94,y));
    float cutoff=mix(0.050,0.078,dark)+0.008*warm;
    float sum=y,weights=1.0,all=0.0,minY=y,maxY=y;
    float L=zf_luma(HOOKED_texOff(vec2(-1.0,0.0)).rgb);
    float R=zf_luma(HOOKED_texOff(vec2(1.0,0.0)).rgb);
    float U=zf_luma(HOOKED_texOff(vec2(0.0,-1.0)).rgb);
    float D=zf_luma(HOOKED_texOff(vec2(0.0,1.0)).rgb);
    for(int j=-1;j<=1;j++){
        for(int i=-1;i<=1;i++){
            if(i==0 && j==0)continue;
            vec3 n=HOOKED_texOff(vec2(float(i),float(j))).rgb;
            float ny=zf_luma(n);
            vec3 d=abs(n-rgb);
            float dist=max(abs(ny-y),0.85*max(max(d.r,d.g),d.b));
            float spatial=(i==0 || j==0)?1.0:0.65;
            float w=spatial*(1.0-smoothstep(cutoff*0.25,cutoff,dist));
            sum+=w*ny;weights+=w;all+=ny;minY=min(minY,ny);maxY=max(maxY,ny);
        }
    }
    float cleaned=y+(sum/weights-y)*mix(0.60,0.80,max(dark,warm));
    // Only sharpen coherent directional transitions; don't amplify isolated pixels.
    float gradient=max(abs(L-R),abs(U-D));
    float detail=cleaned-all*0.125;
    float gate=smoothstep(0.075,0.17,gradient)*(1.0-smoothstep(0.20,0.42,gradient));
    float edge=clamp(0.20*detail*gate*(1.0-0.60*warm),-0.012,0.012);
    float target=clamp(cleaned+edge,minY,maxY);
    float delta=clamp(target-y,-lo,1.0-hi);
    return vec4(rgb+vec3(delta),src.a);
}
