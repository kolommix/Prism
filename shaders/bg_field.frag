#version 460 core
#include <flutter/runtime_effect.glsl>

// Procedural backgrounds on the GPU, one draw call per frame.
// uMode: 0 mesh gradient, 1 aurora, 2 liquid blobs.

uniform vec2 uSize;
uniform float uTime;
uniform float uMode;
uniform float uBass;
uniform vec2 uPointer;
uniform vec3 uColorA;
uniform vec3 uColorB;
uniform float uBright;
uniform float uDensity;
uniform float uScale;

out vec4 fragColor;

float hash(vec2 p) {
  vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
  q += dot(q, q.yzx + 33.33);
  return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
             mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
  float v = 0.0;
  float a = 0.5;
  for (int i = 0; i < 4; i++) {
    v += a * noise(p);
    p = p * 2.03 + vec2(13.1, 7.7);
    a *= 0.5;
  }
  return v;
}

vec3 mesh(vec2 uv) {
  uv += vec2(sin(uv.y * 5.2 + uTime * 0.19), cos(uv.x * 4.1 - uTime * 0.21)) * 0.12;
  float total = 0.0;
  vec3 sum = vec3(0.0);
  for (int i = 0; i < 5; i++) {
    float fi = float(i);
    vec2 p = vec2(0.5 + 0.45 * sin(uTime * (0.11 + fi * 0.023) + fi * 2.1),
                  0.5 + 0.45 * cos(uTime * (0.13 + fi * 0.017) + fi * 1.3));
    float d = distance(uv, p);
    float w = 1.0 / (0.02 + d * d * 6.0);
    vec3 tone = mix(uColorA, uColorB, 0.5 + 0.5 * sin(fi * 1.7 + uTime * 0.05));
    tone *= 0.19 + 0.78 * (0.5 + 0.5 * cos(fi * 2.45 + 0.71));
    sum += tone * w;
    total += w;
  }
  vec3 field = sum / total;
  float soft = 0.72 + 0.29 * sin(uv.x * 4.1 - 2.4 * uv.y + uTime * 0.23);
  return field * (soft + 0.17 * uBass);
}

vec3 aurora(vec2 uv) {
  vec3 col = uColorB * (0.053 + 0.11 * uv.y);
  vec2 stars = uv * uSize / min(uSize.x, uSize.y) * 67.0;
  vec2 cell = floor(stars);
  vec2 origin = .18 + .64 * vec2(hash(cell + 17.4), hash(cell + 1.35));
  float glint = smoothstep(0.94, 1.0, hash(cell));
  col += vec3(glint * (1.0 - smoothstep(0.0, 0.144, length(fract(stars) - origin)))) * .72;
  for (int i = 0; i < 3; i++) {
    float n = float(i);
    float x = (uv.x + 0.17 * (uv.y - 0.4) * (uv.x - 0.5)) * (1.32 + n * 0.36) * uDensity;
    float t = uTime * (0.053 + n * 0.021);
    float wave = fbm(vec2(x + t, n * 3.0 + uTime * 0.032));
    float base = 0.34 + n * 0.14 + (wave - 0.5) * 0.68 + 0.10 * sin(x * 3.61 + n + t);
    float d = uv.y - base;
    float curtain = exp(-max(0.0, d) * 35.0 - max(0.0, -d) * 7.4);
    float rays = 0.45 + 0.35 * noise(vec2(x * 35.0 - t, n + t))
                       + 0.2 * noise(vec2(x * 157.0 + t, n + t));
    float glow = curtain * (0.29 + 0.83 * rays) * (0.42 + 0.73 * wave);
    vec3 hue = mix(uColorA, uColorB, clamp(0.34 * n - 2.15 * d, 0.0, 1.0));
    col += hue * glow * (0.93 + 0.31 * uBass) + uColorA * 0.09 * exp(-4.3 * abs(d));
  }
  float ridge = .85 + .057 * sin(uv.x * 9.0) + .05 * noise(vec2(uv.x * 9.0, 42.0))
      - .047 * noise(vec2(uv.x * 33.0, 9.0)) + .014 * noise(vec2(uv.x * 93.0, 4.0));
  return mix(col, uColorB * 0.033, smoothstep(ridge - .002, ridge + .002, uv.y));
}

vec3 blobs(vec2 uv, float aspect) {
  vec2 q = vec2((uv.x - 0.5) * aspect, uv.y);
  float field = 0.0;
  vec2 slope = vec2(0.0);
  float tone = 0.0;
  float clock = uTime * 0.16;
  for (int i = 0; i < 7; i++) {
    float n = float(i);
    float cycle = fract(clock * (0.32 + n * 0.04) + n * 0.618);
    float y = mix(1.25, -0.26, cycle);
    float convection = sin(clock + n * 2.4 + cycle * 4.0);
    float lane = n < 4.0 ? -0.21 : 0.27;
    float x = lane * min(aspect, 1.65) + convection * (0.12 + 0.035 * n);
    vec2 d = q - vec2(x, y);
    float stretch = 0.36 + 0.49 * (0.5 + 0.5 * convection);
    vec2 metric = vec2(1.0, stretch);
    float radius = (0.097 + 0.069 * fract(n * 0.38)) * uScale * (1.0 + 0.15 * uBass);
    float s = dot(d * metric, d) + 0.0007;
    float weight = smoothstep(n, n + 1.0, 3.0 + 2.0 * uDensity);
    float f = weight * radius * radius / s;
    field += f;
    slope -= 2.0 * d * metric * (f / s);
    tone += f * (0.5 + 0.5 * sin(n * 2.3 + cycle * 5.0));
  }
  float body = smoothstep(0.95, 1.035, field);
  float contour = exp(-12.0 * abs(field - 0.98));
  float interior = max(field, 1.0);
  vec3 normal = normalize(vec3(-slope * (0.082 / (interior * interior)), 1.0));
  float facing = max(0.0, dot(normal, normalize(vec3(-0.45, -0.8, 0.65))));
  float reflection = pow(max(0.0, dot(normal, normalize(vec3(-0.25, -0.35, 1.0)))), 8.0);
  float heat = clamp(tone / max(field, 0.001) * 0.65 + uv.y * 0.35, 0.0, 1.0);
  vec3 wax = mix(uColorA, uColorB, heat);
  vec3 glass = mix(uColorA * 0.025, uColorB * 0.13, uv.y * uv.y);
  float rim = pow(1.0 - abs(normal.z), 1.6);
  float caustic = exp(-7.0 * abs(field - 1.34));
  glass += uColorA * 0.18 * exp(-3.1 * length(q - vec2(0, 0.52)));
  return glass + wax * (body * (0.21 + 0.61 * facing) + contour * 0.24)
         + uColorB * (body * reflection * 0.24 + 0.14 * smoothstep(0.23, 0.95, field))
         + mix(uColorB, vec3(1), 0.5) * (rim * 0.44 * body + 0.23 * caustic * facing);
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 uv = frag / uSize;
  float aspect = uSize.x / uSize.y;
  vec3 c;
  if (uMode < 0.5) {
    c = mesh(uv);
  } else if (uMode < 1.5) {
    c = aurora(uv);
  } else {
    c = blobs(uv, aspect);
  }
  // A little light follows the mouse.
  if (uPointer.x >= 0.0) {
    float d = distance(vec2(uv.x * aspect, uv.y), vec2(uPointer.x * aspect, uPointer.y));
    c += uColorB * 0.05 * (1.0 - smoothstep(0.0, 0.45, d));
  }
  // A touch of noise stops gradients from banding.
  c += (hash(frag) - 0.5) / 128.0;
  fragColor = vec4(clamp(c * uBright, 0.0, 1.0), 1.0);
}
