#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float sweep;      // -0.25 -> 1.48
    float darkHour;   // 0.0 = FeMC Pink, 1.0 = Dark Hour Emerald
    float hasCapture; // 1.0 = reveal captured window pixels on L->R, 0.0 = peel curtain over live window
    float reverseDir; // 0.0 = Left->Right (peel curtain away to DRAW window), 1.0 = Right->Left (wipe curtain IN to HIDE window)
};

layout(binding = 1) uniform sampler2D winTex;

void main() {
    vec2 uv = qt_TexCoord0;
    float xCoord = mix(uv.x, 1.0 - uv.x, reverseDir);
    float diag = xCoord + uv.y * 0.24;
    float dist = sweep - diag;

    vec3 curtainCol = mix(vec3(0.95, 0.22, 0.50), vec3(0.08, 0.78, 0.48), darkHour);
    vec3 edgeLight  = mix(vec3(1.00, 0.72, 0.84), vec3(0.68, 1.00, 0.84), darkHour);

    // Crisp lighter leading edge right along the diagonal slash (0.0 .. 0.042)
    float inEdge = smoothstep(0.0, 0.008, dist) * (1.0 - smoothstep(0.036, 0.046, dist));
    // Passed side (dist > 0.038) vs Unpassed side (dist < 0.006)
    float passed   = smoothstep(0.034, 0.044, dist);
    float unpassed = 1.0 - smoothstep(0.0, 0.010, dist);

    vec3 col = vec3(0.0);
    float outA = 0.0;

    if (reverseDir < 0.5) {
        // LEFT -> RIGHT (Reveal / Draw Window):
        // Left of diagonal (passed) = drawn window (live transparent OR captured winTex)
        // Right of diagonal (unpassed) = solid FeMC Pink / Dark Hour Emerald blank curtain!
        if (hasCapture > 0.5 && passed > 0.001) {
            col = texture(winTex, uv).rgb;
            outA = passed;
        }
        if (unpassed > 0.001) {
            col = mix(col, curtainCol, unpassed);
            outA = max(outA, unpassed);
        }
    } else {
        // RIGHT -> LEFT (Hide / Wipe Out Old Window):
        // Right of diagonal (passed) = solid FeMC Pink / Dark Hour Emerald curtain wiping over it!
        // Left of diagonal (unpassed) = transparent (old window still visible until wiped)
        if (passed > 0.001) {
            col = curtainCol;
            outA = passed;
        }
    }

    // Leading lighter diagonal blade sits cleanly between drawn & blank regions
    if (inEdge > 0.001) {
        col = mix(col, edgeLight, inEdge);
        outA = max(outA, inEdge);
    }

    outA *= qt_Opacity;
    fragColor = vec4(col * outA, outA);
}
