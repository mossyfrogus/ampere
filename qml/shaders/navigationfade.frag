#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float tint;
};

// Stable screen-pixel noise: no animation or repeated vertical contour.
// Evaluate the curve directly, avoiding an intermediate 8-bit canvas.
void main() {
    float x = clamp(qt_TexCoord0.x, 0.0, 1.0);
    float falloff = 0.5 * (1.0 + cos(3.141592653589793 * x));
    float alpha = tint * falloff;
    float noise = fract(52.9829189 * fract(dot(floor(gl_FragCoord.xy),
                                               vec2(0.06711056, 0.00583715))));
    // +/- one alpha code value breaks up quantization boundaries.
    // Taper at both endpoints so the transparent edge stays invisible.
    float envelope = smoothstep(0.0, 0.02, falloff)
                   * (1.0 - smoothstep(0.98, 1.0, falloff));
    alpha = clamp(alpha + (noise - 0.5) * (2.0 / 255.0) * envelope, 0.0, tint);
    fragColor = vec4(0.0, 0.0, 0.0, alpha * qt_Opacity);
}
