#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform float uScene;
uniform vec3 uSound; // bass, mids, treble
uniform vec2 uLook;
uniform vec4 uWave; // position in short-side coordinates, radius, strength
uniform vec3 uColorA;
uniform vec3 uColorB;
uniform float uBrightness;
uniform float uDensity;
uniform float uScale;
uniform float uCharacter;
uniform float uLowDetail;

out vec4 fragColor;

const float pi = 3.14159265;
vec3 tint(float x) { return mix(uColorA, uColorB, clamp(x, 0.0, 1.0)); }
mat2 turn(float a) { return mat2(cos(a), sin(a), -sin(a), cos(a)); }

float hash(vec2 p) {
  vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
  q += dot(q, q.yzx + 33.33);
  return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
             mix(hash(i + vec2(0, 1)), hash(i + vec2(1)), f.x), f.y);
}

float chroma(vec3 c) {
  return max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b));
}

float saturation() {
  return smoothstep(0.03, 0.27, max(chroma(uColorA), chroma(uColorB)));
}

vec3 spectrum(float phase, float colorAmount) {
  vec3 split = 0.63 + 0.37 * cos(phase + vec3(0.0, 2.0944, 4.1888));
  return mix(vec3(0.66), split, colorAmount);
}

vec3 studio(vec2 p) {
  float stripe = exp(-22.0 * abs(p.y + 0.15 * sin(p.x * 2.0)));
  float softbox = exp(-2.2 * dot(p + vec2(-0.2, 0.23), p + vec2(-0.2, 0.23)));
  return uColorA * (0.032 + softbox * 0.22) + uColorB * stripe * 0.67;
}

void slab(vec3 n, float plane, vec3 origin, vec3 ray, inout float nearT,
          inout float farT, inout vec3 normal) {
  float project = dot(n, ray);
  float separation = plane - dot(n, origin);
  float t = separation / (abs(project) + 0.0001);
  if (project < 0.0) {
    if (-t > nearT) normal = n;
    nearT = max(nearT, -t);
  } else {
    farT = min(farT, t);
  }
}

vec3 crystal(vec2 p, vec3 behind, float phase) {
  vec3 ray = vec3(0.0, 0.0, 1.0);
  vec3 origin = vec3(p, -1.6);
  mat2 xy = turn(0.24 * sin(phase) - 0.28);
  mat2 zy = turn(0.48 * sin(phase * 0.68) + 0.49);
  origin.xy = xy * origin.xy;
  ray.zy = zy * ray.zy;
  origin.zy = zy * origin.zy;
  float front = -10.0, back = 10.0;
  vec3 normal = vec3(0.0);
  slab(vec3(0, -1, 0), 0.17, origin, ray, front, back, normal);
  slab(vec3(0.866, 0.5, 0), 0.17, origin, ray, front, back, normal);
  slab(vec3(-0.866, 0.5, 0), 0.17, origin, ray, front, back, normal);
  slab(vec3(0, 0, 1), 0.22, origin, ray, front, back, normal);
  slab(vec3(0, 0, -1), 0.22, origin, ray, front, back, normal);
  slab(vec3(0.32, 0.55, -0.75), 0.30, origin, ray, front, back, normal);
  float thickness = back - front;
  if (thickness <= 0.0) return behind;
  float edge = exp(-27.0 * thickness);
  vec3 hit = origin + ray * front;
  vec2 shift = normal.xy * (0.3 + thickness) * (0.13 + 0.19 * uCharacter);
  vec2 image = p + shift;
  float beam = 12.0 * (hit.x + hit.y * 0.76 + 0.19 * phase);
  float colorAmount = saturation();
  vec3 split = spectrum(beam + thickness * 9.0, colorAmount);
  float fresnel = 1.0 - max(0.0, dot(-ray, normal));
  vec3 source = studio(image);
  vec2 separation = shift * (0.26 * colorAmount);
  vec3 dispersion = vec3(studio(image + separation).r, source.g,
                         studio(image - separation).b);
  float face = 0.42 + 0.22 * normal.x - 0.25 * normal.y;
  vec3 glass = tint(face) * (0.11 + 0.35 * fresnel + 0.3 * edge);
  glass += dispersion * (0.42 + 0.62 * split) + split * tint(face + 0.19)
           * (0.20 + 0.32 * uSound.z) * (0.4 + 0.6 * sin(beam) * sin(beam));
  return mix(behind, glass, smoothstep(0.0, 0.014, thickness));
}

vec3 prismatic(vec2 p) {
  float t = uTime * 0.48;
  vec2 q = p / (0.73 + 0.30 * uScale + 0.08 * uSound.x);
  float ray = exp(-8.0 * abs(q.y + q.x * 0.38 + 0.1));
  vec3 c = studio(q * 0.72) * 0.30 + tint(0.4) * ray * 0.12;
  c = crystal((q - vec2(-0.30, 0.19)) * 1.4, c, t + 2.1);
  if (uDensity > 0.4 && uLowDetail < 0.5) {
    vec3 last = crystal((q - vec2(0.35, -0.19)) * 1.54, c, t + 4.7);
    c = mix(c, last, smoothstep(0.4, 1.45, uDensity));
  }
  return crystal(q - vec2(0.035, -0.035), c, t);
}

float starLayer(vec2 p, float scale, float threshold) {
  vec2 cell = floor(p * scale);
  float seed = hash(cell);
  vec2 at = vec2(hash(cell + vec2(7.1, 4.8)), hash(cell + vec2(0.8, 8.3)));
  float d = length(fract(p * scale) - mix(vec2(0.25), vec2(0.75), at));
  return smoothstep(threshold, 1.0, seed) * (1.0 - smoothstep(0.014, 0.098, d));
}

vec3 blackHole(vec2 p) {
  p = turn(-0.19 + 0.035 * sin(uTime * 0.22)) * p;
  float radius = 0.12 * uScale + 0.044;
  float dist = length(p);
  float lens = 0.29 * radius * radius / max(dot(p, p), radius * radius * 0.72);
  vec2 bend = p * (1.0 - lens) + vec2(0.005 * uTime, 0);
  vec3 stars = tint(0.75) * starLayer(bend, 62.0, 1.0 - 0.13 * uDensity) * 0.65;
  if (uLowDetail < 0.5) stars += tint(0.38) * starLayer(bend, 117.0, 0.77) * 0.33;
  float atmosphere = exp(-6.0 * abs(dist - radius)) * 0.09;
  vec3 c = uColorA * atmosphere + stars;
  float inclination = 0.19 + 0.047 * sin(uTime * 0.3);
  vec2 ring = p / vec2(1.0, inclination);
  float disk = length(ring);
  float width = radius * (0.90 + uCharacter * 0.86);
  float envelope = smoothstep(radius * 1.02, radius * 1.34, disk) *
                   (1.0 - smoothstep(radius + width * 0.48, radius + width, disk));
  float a = atan(ring.y, ring.x);
  float flow = a * 2.0 - uTime * 0.74 + 0.23 * uSound.y * sin(a + uTime * 0.6);
  float gas = noise(vec2(disk * 49.0 + 1.6 * sin(flow), 3.0 * cos(flow) + disk * 19.0));
  float streak = 0.49 + 0.28 * sin(disk * 136.0 + gas * 3.9) + gas * 0.35;
  float hotspot = 0.72 - 0.33 * cos(a);
  vec3 hot = tint(1.0 - smoothstep(radius * 1.13, radius + width, disk)) *
             envelope * streak * hotspot * (1.3 + 0.42 * uSound.x);
  float arc = exp(-60.0 * abs(length(vec2(p.x, p.y * 1.13)) - radius * 1.15));
  float rim = exp(-135.0 * abs(dist - radius)) * (0.34 + 0.3 * uSound.z);
  c *= smoothstep(radius - 0.005, radius + 0.014, dist);
  c += hot * (p.y > 0.0 ? 1.0 : smoothstep(radius, radius + 0.027, dist));
  return c + tint(0.9) * (rim + arc * (0.22 - 0.16 * sign(p.y)));
}

vec3 fractalDream(vec2 p) {
  float t = uTime * 0.24;
  float zoom = exp(-1.35 - 1.15 * sin(t * 0.53)) / (uScale * 0.60 + 0.44);
  vec2 z = vec2(-0.23, 0.61) + turn(t * 0.22) * p * zoom * (1.0 - 0.1 * uSound.x);
  vec2 c = vec2(-0.748, 0.157) + vec2(sin(t * 0.69), cos(t * 0.57)) * (0.013 + 0.018 * uCharacter);
  float trap = 2.0;
  float depth = 1.0;
  int budget = uLowDetail > 0.5 ? 13 : 23;
  for (int i = 0; i < 23; i++) {
    if (i >= budget) break;
    z = vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y) + c;
    float mag = dot(z, z);
    trap = min(trap, abs(length(z - vec2(0.18, 0.28)) - 0.38));
    if (mag > 9.0) {
      depth = (float(i) + 1.0 - log2(log2(mag))) / float(budget);
      break;
    }
  }
  float threads = exp(-trap * (13.0 + uDensity * 10.0));
  float palette = depth * 16.0 - t * 0.5 + threads * (1.6 + uSound.y);
  vec3 ink = tint(0.5 + 0.5 * sin(palette));
  float cloud = 0.42 + 0.58 * (0.5 + 0.5 * cos(depth * 10.0 + t));
  return uColorA * (0.032 + 0.10 * depth) + ink * threads * cloud * (0.70 + uSound.z * 0.35);
}

vec3 liquidChrome(vec2 p) {
  float t = uTime * 0.68;
  float s = 0.75 + 0.27 * uScale + 0.07 * uSound.x;
  vec2 q = turn(0.62 + 0.08 * sin(t)) * p / s;
  float phase = q.x * 7.0 - t;
  float wave = 0.08 * sin(phase) + 0.033 * sin(q.x * 14.0 + t * 1.11);
  float height = q.y - wave;
  float width = 0.12 + 0.045 * cos(q.x * 6.0 + t) + 0.036 * uDensity;
  float shape = height / width;
  vec3 background = studio(p * 0.7) * 0.24;
  if (abs(shape) >= 1.0) return background;
  float curve = sqrt(max(0.0, 1.0 - shape * shape));
  float fold = sin(q.x * 13.0 + t) * 0.19 + cos(q.x * 8.0 - t * 0.68 + shape * 4.1) * 0.16;
  vec3 normal = normalize(vec3(-0.52 * cos(phase) * curve + fold, shape, curve + 0.04));
  vec3 mirror = reflect(vec3(0, 0, -1), normal);
  float reflection = 0.38 + uCharacter * 0.34;
  float softbox = exp(-22.0 * abs(mirror.y + 0.26 + 0.16 * mirror.x));
  float rim = pow(1.0 - curve, 2.0);
  float horizon = smoothstep(-0.10, 0.02, mirror.y + 0.16);
  float panels = exp(-12.0 * abs(mirror.x + 0.28 + 0.28 * mirror.y));
  vec3 metal = tint(horizon) * (0.09 + 0.42 * horizon) * reflection;
  metal += tint(0.94) * (softbox * (0.89 + uSound.z * 0.26) + rim * 0.25);
  metal += tint(0.73) * panels * (0.38 + reflection * 0.43);
  metal += studio(mirror.xy * 0.93 + vec2(t * 0.08, 0)) * reflection * 0.56;
  return mix(background, metal, 1.0 - smoothstep(0.955, 1.0, abs(shape)));
}

vec3 city(vec2 uv) {
  float horizon = smoothstep(0.33, 0.82, uv.y);
  float skyline = 0.54 + 0.12 * noise(vec2(uv.x * 13.0, 2.6));
  float buildings = smoothstep(skyline - 0.01, skyline + 0.05, uv.y);
  vec3 c = uColorA * (0.048 + horizon * 0.24 - buildings * 0.13);
  vec2 grid = vec2(29, 17) * uv;
  vec2 tile = floor(grid);
  float seed = hash(tile);
  vec2 glow = fract(grid) - vec2(0.29 + hash(tile + 2.7) * 0.43, 0.5);
  float bokeh = exp(-13.0 * dot(glow, glow)) * smoothstep(0.63, 0.98, seed);
  c += tint(seed) * bokeh * (0.12 + 0.49 * buildings) * (1.0 + uSound.y * 0.20);
  float street = exp(-5.3 * abs(uv.y - 0.86)) * noise(vec2(uv.x * 20.0, uv.y * 3.0));
  return c + uColorB * 0.16 * street;
}

vec3 droplet(vec2 p, float scale, float speed, float seedOffset) {
  vec2 q = p * vec2(scale, scale * 0.68);
  float column = floor(q.x);
  float seed = hash(vec2(column, seedOffset));
  float phase = uTime * speed * (0.70 + 0.62 * seed);
  q.y -= phase;
  vec2 id = floor(q);
  float pick = hash(id + seedOffset);
  vec2 d = fract(q) - vec2(0.48 + 0.24 * (pick - 0.5), 0.5);
  float radius = (0.07 + 0.095 * pick) * uScale;
  float drift = 0.45 + 0.5 * sin(phase + seed * 23.0);
  float body = length(d * vec2(1.0, 0.73 + drift * 0.24));
  // A small satellite catches the tail as both drops descend.
  float satellite = length((d + vec2(0.022 * sin(phase), 0.16 + 0.09 * drift)) * vec2(1, 0.89));
  float join = max(radius * 0.58 - abs(body - satellite), 0.0);
  float shape = min(body - radius, satellite - radius * 0.46) - join * join / max(radius * 2.0, 0.001);
  float occupancy = smoothstep(1.0 - 0.48 * uDensity, 1.0 - 0.34 * uDensity, pick);
  float cover = (1.0 - smoothstep(-0.022, 0.009, shape)) * occupancy;
  float trickle = exp(-72.0 * abs(d.x)) * (1.0 - smoothstep(0.06, 0.42, abs(d.y + 0.29))) * cover;
  return vec3(d * cover * 0.19, cover * (0.36 + 0.25 * (1.0 - smoothstep(-0.04, 0.03, shape))) + trickle * 0.12);
}

vec3 rainyWindow(vec2 p, vec2 uv) {
  vec3 lens = droplet(p + vec2(0.17, 0.13), 11.0, 0.8, 1.4);
  if (uLowDetail < 0.5) lens += droplet(p + vec2(-0.27, 0.33), 23.0, 1.05, 8.6) * 0.59;
  lens += droplet(p + vec2(0.21, -0.17), 6.2, 0.42, 13.2) * 0.83;
  vec2 refraction = lens.xy * (0.55 + 0.53 * uCharacter);
  vec3 c = city(uv + refraction);
  float light = clamp(lens.z, 0.0, 0.84);
  return c * (1.0 + light * 0.47) + tint(0.87) * light * (0.11 + uSound.z * 0.04);
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 uv = frag / uSize;
  float side = min(uSize.x, uSize.y);
  vec2 p = (frag - uSize * 0.5) / side;
  vec2 d = p - uWave.xy;
  float radius = length(d);
  float ring = 1.0 - smoothstep(0.0, 0.09, abs(radius - uWave.z));
  vec2 displacement = uLook * 0.092 + d * ring * uWave.w * 0.025 / max(0.03, radius);
  p -= displacement;
  vec3 scene;
  if (uScene < 0.5) scene = prismatic(p);
  else if (uScene < 1.5) scene = blackHole(p);
  else if (uScene < 2.5) scene = fractalDream(p);
  else if (uScene < 3.5) scene = liquidChrome(p);
  else scene = rainyWindow(p, uv - displacement * 0.71);
  float vignette = 1.0 - 0.25 * smoothstep(0.16, 0.98, length(uv - 0.5) * 1.48);
  float grain = (hash(frag) - 0.5) / 210.0;
  fragColor = vec4(clamp(scene * uBrightness * vignette + grain, 0.0, 1.0), 1.0);
}
