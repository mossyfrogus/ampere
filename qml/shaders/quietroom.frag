#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    float coverExtent;
    float punch;
    float artworkReady;
    vec4 audio;
    vec4 tint;
    vec4 bandA;
    vec4 bandB;
    vec4 bandC;
};
layout(binding = 1) uniform sampler2D artwork;
float hash(vec2 p) {
    return fract(sin(dot(p,vec2(12.9898,78.233)))*43758.5453);
}
float band(int i) {
    if (i < 4) return bandA[i];
    if (i < 8) return bandB[i-4];
    return bandC[i-8];
}
void main() {
    float unit = max(coverExtent,1.0);
    vec2 p = (qt_TexCoord0-0.5)*itemSize/unit;
    float bass = audio.x;
    float flash = punch*0.35;
    vec3 light = vec3(0.0);
    // Twelve overlapping sources along the real artwork boundary.
    // No time/phase input: identical audio produces identical geometry.
    for (int i=0;i<12;i++) {
        float along = (mod(float(i),3.0)+0.5)/3.0;
        int side = i/3;
        vec2 edge;
        vec2 normal;
        if (side == 0) { edge=vec2(along-0.5,-0.5); normal=vec2(0,-1); }
        else if (side == 1) { edge=vec2(0.5,along-0.5); normal=vec2(1,0); }
        else if (side == 2) { edge=vec2(0.5-along,0.5); normal=vec2(0,1); }
        else { edge=vec2(-0.5,0.5-along); normal=vec2(-1,0); }
        vec2 tangent=vec2(-normal.y,normal.x);
        // Interleave frequencies around the artwork rather than one side per octave.
        int index = int(mod(float(i)*5.0,12.0));
        float local = band(index);
        float neighbor = band(int(mod(float(index)+1.0,12.0)));
        vec2 delta=p-edge;
        float outward=dot(delta,normal);
        float across=dot(delta,tangent);
        vec2 sampleUV = clamp(edge+0.5-normal*0.045,vec2(0.025),vec2(0.975));
        vec3 color = texture(artwork,sampleUV).rgb*0.5
                   +texture(artwork,clamp(sampleUV+tangent*0.045,vec2(0.025),vec2(0.975))).rgb*0.25
                   +texture(artwork,clamp(sampleUV-tangent*0.045,vec2(0.025),vec2(0.975))).rgb*0.25;
        color = mix(tint.rgb,color,artworkReady);
        // Lift dark cover colors gently without whitening each bass hit.
        color = pow(max(color,vec3(0.0)),vec3(0.72));
        float reach=0.13+local*0.43+bass*0.16+flash*0.10;
        float spread=0.17+neighbor*0.13;
        float bend=(local-neighbor)*0.30*max(outward,0.0);
        float plume=exp(-pow((across-bend)/spread,2.0)-max(outward,0.0)/reach);
        float nearEdge=smoothstep(-0.10,0.02,outward);
        float detail=exp(-abs(across-bend)/(0.035+neighbor*0.04)-max(outward,0.0)/0.14);
        light += color*(plume*(0.025+local*0.38+bass*0.045+flash*0.12)
                      +detail*audio.z*0.035)*nearEdge;
    }
    vec2 edgeDistance=min(qt_TexCoord0,1.0-qt_TexCoord0)*itemSize;
    vec2 edgeGlow=exp(-edgeDistance/max(24.0,min(itemSize.x,itemSize.y)*0.075));
    light += tint.rgb*max(edgeGlow.x,edgeGlow.y)*flash*0.10;
    light=1.0-exp(-light*1.6);
    light=max(vec3(0.0),light+(hash(gl_FragCoord.xy)-0.5)/255.0);
    float alpha=clamp(max(light.r,max(light.g,light.b)),0.0,1.0);
    fragColor=vec4(light,alpha)*qt_Opacity;
}
