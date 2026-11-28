// Port of src/features/rnbw-rewards/components/SpinnableCoin.tsx
#include <metal_stdlib>
#include <SwiftUI/SwiftUI.h>
using namespace metal;

[[ stitchable ]] half4 rewardsCoin(float2 position, SwiftUI::Layer layer, float angle, half4 edgeColor) {
  float2 p = position - float2(80.0);
  float cosA = abs(cos(angle));
  float sinA = abs(sin(angle));
  float maxX = 80.0 * cosA + 6.0 * sinA;
  p.x *= maxX > 80.0 ? 80.0 / maxX : 1.0;

  float3 ro = float3(p, 92.0);
  float3 rd = float3(0.0, 0.0, -1.0);
  float s = sin(-angle), c = cos(-angle);
  float3 roL = float3(c * ro.x + s * ro.z, ro.y, -s * ro.x + c * ro.z);
  float3 rdL = float3(c * rd.x + s * rd.z, rd.y, -s * rd.x + c * rd.z);
  float t = 1e9, surface = 0.0, capSign = 1.0;
  float a = dot(rdL.xy, rdL.xy);
  float b = 2.0 * dot(roL.xy, rdL.xy);
  float c2 = dot(roL.xy, roL.xy) - 6400.0;
  float disc = b * b - 4.0 * a * c2;
  if (disc >= 0.0 && a > 1e-6) {
    float root = sqrt(disc);
    float t0 = (-b - root) / (2.0 * a);
    float t1 = (-b + root) / (2.0 * a);
    if (t0 > 0.0 && abs(roL.z + t0 * rdL.z) <= 6.0) { t = t0; surface = 1.0; }
    if (t1 > 0.0 && abs(roL.z + t1 * rdL.z) <= 6.0 && t1 < t) { t = t1; surface = 1.0; }
  }
  if (abs(rdL.z) > 1e-6) {
    float front = (6.0 - roL.z) / rdL.z;
    float2 frontPoint = roL.xy + front * rdL.xy;
    if (front > 0.0 && dot(frontPoint, frontPoint) <= 6400.0 && front < t) {
      t = front; surface = 2.0; capSign = 1.0;
    }
    float back = (-6.0 - roL.z) / rdL.z;
    float2 backPoint = roL.xy + back * rdL.xy;
    if (back > 0.0 && dot(backPoint, backPoint) <= 6400.0 && back < t) {
      t = back; surface = 2.0; capSign = -1.0;
    }
  }
  if (t > 1e8) return half4(0.0);
  if (surface < 1.5) return edgeColor;
  float3 hit = roL + t * rdL;
  float2 uv = hit.xy / 160.0 + 0.5;
  if (capSign < 0.0) uv.x = 1.0 - uv.x;
  half4 face = layer.sample(clamp(uv, 0.0, 1.0) * 160.0);
  return half4(mix(edgeColor.rgb, face.rgb, face.a), 1.0);
}
