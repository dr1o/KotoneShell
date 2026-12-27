#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float uTime;
    float uDarkHour;
};

layout(binding = 1) uniform sampler2D uWordTex;

void main() {
    vec2 uv = qt_TexCoord0;

    // Soft horizontal edge feather on left & right ends of the liquid ribbons
    float edgeFade = smoothstep(0.0, 0.11, uv.x) * (1.0 - smoothstep(0.89, 1.0, uv.x));

    // Wave 1 (Upper/Back liquid ribbon — lowered ~12% so more of WEEKDAY/DARKHOUR peeks above!)
    float y1Top = 0.29 + 0.085 * sin(uv.x * 7.2 - uTime * 1.25)
                       + 0.028 * sin(uv.x * 13.5 + uTime * 0.75);
    float y1Bot = 0.85 + 0.050 * sin(uv.x * 6.0 + uTime * 1.05 + 0.7);
    float w1Mask = smoothstep(y1Top - 0.014, y1Top + 0.014, uv.y)
                 * (1.0 - smoothstep(y1Bot - 0.035, y1Bot + 0.035, uv.y));
    float d1 = clamp((uv.y - y1Top) / max(0.05, y1Bot - y1Top), 0.0, 1.0);

    // Wave 2 (Lower/Front overlapping liquid ribbon — lowered ~12%)
    float y2Top = 0.44 + 0.075 * sin(uv.x * 6.6 + uTime * 1.50 + 2.1)
                       + 0.025 * sin(uv.x * 11.8 - uTime * 1.10);
    float y2Bot = 0.94 + 0.045 * sin(uv.x * 7.4 - uTime * 1.30 + 1.2);
    float w2Mask = smoothstep(y2Top - 0.014, y2Top + 0.014, uv.y)
                 * (1.0 - smoothstep(y2Bot - 0.045, y2Bot + 0.045, uv.y));
    float d2 = clamp((uv.y - y2Top) / max(0.05, y2Bot - y2Top), 0.0, 1.0);

    // Exact FeMC Reloaded Config.json colors vs. Dark Hour toxic emerald
    vec3 topTextCol   = mix(vec3(0.314, 0.039, 0.208), vec3(0.043, 0.290, 0.078), uDarkHour); // #500A35 / #0B4A14
    vec3 inTextCol    = mix(vec3(1.000, 0.839, 0.682), vec3(0.420, 1.000, 0.360), uDarkHour); // #FFD6AE / #6BFF5C
    vec3 waterCrest   = mix(vec3(0.920, 0.280, 0.520), vec3(0.080, 0.650, 0.160), uDarkHour);
    vec3 waterDeep    = mix(vec3(1.000, 0.545, 0.545), vec3(0.280, 0.960, 0.240), uDarkHour); // #FF8B8B / #47F53D
    vec3 waterPink    = mix(vec3(1.000, 0.361, 0.580), vec3(0.102, 0.910, 0.169), uDarkHour); // #FF5C94 / #1AE82B

    // Map word sprite neatly into upper-middle 82% of box so top peeks cleanly above wave
    vec2 wordUv = vec2((uv.x - 0.04) / 0.92, (uv.y - 0.02) / 0.78);
    float inWordBounds = step(0.0, wordUv.x) * step(wordUv.x, 1.0)
                       * step(0.0, wordUv.y) * step(wordUv.y, 1.0);

    // Above-wave straight text sample
    float textStraight = texture(uWordTex, clamp(wordUv, 0.0, 1.0)).a * inWordBounds;

    // Inside-wave underwater S-wave horizontal UV refraction!
    float inWater = clamp(max(w1Mask, w2Mask) * edgeFade, 0.0, 1.0);
    float refractOffset = 0.011 * sin(uv.y * 22.0 - uTime * 3.2)
                        + 0.005 * sin(uv.y * 37.0 + uTime * 2.1);
    vec2 refUv = vec2(wordUv.x + refractOffset * inWater, wordUv.y);
    float refBounds = step(0.0, refUv.x) * step(refUv.x, 1.0)
                    * step(0.0, refUv.y) * step(refUv.y, 1.0);
    float textRefract = texture(uWordTex, clamp(refUv, 0.0, 1.0)).a * refBounds;

    // Start with above-wave dark plum / dark green straight letters
    vec3 col = topTextCol;
    float alpha = textStraight * (1.0 - inWater * 0.85) * 0.92;

    // Wave 1 (back ribbon): deeper = brighter!
    vec3 w1Col = mix(waterCrest, waterDeep, pow(d1, 0.82));
    float w1A = w1Mask * edgeFade * mix(0.50, 0.78, d1);

    // Subtle dark ambient occlusion right under Wave 2's top crest where it overlaps Wave 1!
    float aoBand = smoothstep(0.0, 0.03, uv.y - y2Top) * (1.0 - smoothstep(0.03, 0.11, uv.y - y2Top));
    float aoDarken = 1.0 - (aoBand * w1Mask * w2Mask * edgeFade * 0.34);

    // Composite Wave 1 over above-wave text
    col = mix(col, w1Col * aoDarken, w1A);
    alpha = max(alpha, w1A);

    // Composite refracted warm peach / glowing lime letters inside the water!
    float inTextA = textRefract * inWater * 0.86;
    col = mix(col, inTextCol, inTextA);
    alpha = max(alpha, inTextA);

    // Wave 2 (front ribbon): luminous pink/emerald deeper glow over refracted letters
    vec3 w2Col = mix(waterPink, waterDeep, pow(d2, 0.9));
    float w2A = w2Mask * edgeFade * mix(0.32, 0.68, d2);
    col = mix(col, w2Col, w2A * 0.65);
    alpha = max(alpha, w2A);

    // Premultiplied alpha output for Qt6 D3D11
    float outA = clamp(alpha, 0.0, 1.0) * qt_Opacity;
    fragColor = vec4(col * outA, outA);
}
