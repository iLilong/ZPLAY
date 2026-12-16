//!HOOK MAIN
//!BIND HOOKED
//!DESC ZPLAY V3 strong luma and chroma grain reduction
float zp_luma(vec3 c){return dot(c,vec3(0.2126,0.7152,0.0722));}
float zp_warm(vec3 c,float y){
    return smoothstep(0.015,0.10,c.r-c.g)*smoothstep(-0.015,0.075,c.g-c.b)*
           smoothstep(0.12,0.28,y)*(1.0-smoothstep(0.73,0.94,y));
}
vec4 hook(){
    vec4 src=HOOKED_tex(HOOKED_pos);
    vec3 rgb=src.rgb;
    float y=zp_luma(rgb);
    float lo=min(min(rgb.r,rgb.g),rgb.b),hi=max(max(rgb.r,rgb.g),rgb.b);
    if(lo<0.0 || hi>1.0 || y<=0.0 || y>=1.0)return src;
    float dark=1.0-smoothstep(0.20,0.72,y);
    float warm=zp_warm(rgb,y);
    float cutoff=mix(0.100,0.150,dark)+0.016*warm;
    vec3 sum=rgb;
    float weights=1.0;
    for(int j=-2;j<=2;j++){
        for(int i=-2;i<=2;i++){
            int r2=i*i+j*j;
            if(r2==0 || r2>5)continue;
            vec3 n=HOOKED_texOff(vec2(float(i),float(j))).rgb;
            float ny=zp_luma(n);
            vec3 diff=abs(n-rgb);
            float distance=max(abs(ny-y),0.85*max(max(diff.r,diff.g),diff.b));
            float spatial=r2==1?1.0:(r2==2?0.82:(r2==4?0.54:0.41));
            float w=spatial*(1.0-smoothstep(cutoff*0.30,cutoff,distance));
            sum+=w*n;
            weights+=w;
        }
    }
    vec3 average=sum/weights;
    float dy=zp_luma(average)-y;
    // Strong luminance cleanup and gentler chroma cleanup; preserve local color edges.
    vec3 dc=average-rgb-vec3(dy);
    vec3 outc=rgb+vec3(dy*mix(0.94,0.985,dark))+dc*mix(0.48,0.66,max(dark,warm));
    return vec4(clamp(outc,0.0,1.0),src.a);
}
