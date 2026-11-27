// Port of src/components/rainbow-coin-effect/RainbowCoinEffect.tsx
#include <metal_stdlib>
#include <SwiftUI/SwiftUI.h>
using namespace metal;

inline float coinErfc(float x) {
    float z = abs(x);
    float t = 1.0 / (1.0 + 0.3275911 * z);
    float polynomial = (((((1.061405429 * t - 1.453152027) * t + 1.421413741) * t
                         - 0.284496736) * t + 0.254829592) * t);
    float complement = polynomial * exp(-z * z);
    return x < 0.0 ? 2.0 - complement : complement;
}

[[stitchable]] half4 rainbowCoinInnerShadow(float2 position, SwiftUI::Layer layer, float size) {
    half4 image = layer.sample(position);
    if (image.a == 0) return image;
    float radius = size * 0.5;
    float2 center = float2(radius);
    float whiteDistance = radius - length(position - (center + float2(0.0, 1.5)));
    float darkDistance = radius - length(position - (center + float2(0.0, 0.4)));
    half whiteShadow = half(0.4 * 0.5 * coinErfc(whiteDistance / (2.0 * sqrt(2.0))));
    half darkShadow = half(0.5 * coinErfc(darkDistance / (0.6 * sqrt(2.0))));
    half3 rgb = min(image.rgb + whiteShadow * image.a, image.a);
    half3 straight = image.a > 0 ? rgb / image.a : half3(0);
    // Soft-light blend with the dark inner shadow, followed by premultiplication.
    straight = mix(straight, straight * straight, darkShadow);
    return half4(straight * image.a, image.a);
}
