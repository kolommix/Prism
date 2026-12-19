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
  float edge = exp(-24.0 * thickness);
  vec3 hit = origin + ray * front;
  vec2 shift = normal.xy * (0.27 + thickness) * (0.13 + 0.19 * uCharacter);
  float beam = 10.0 * (hit.x + hit.y * 0.76 + 0.063 * phase);
  float colorAmount = saturation();
  vec3 split = spectrum(beam + thickness * 9.0, colorAmount);
  float fresnel = 1.0 - max(0.0, dot(-ray, normal));
  vec3 source = studio(p + shift);
  // Distance to the second nearest face, including the end caps. The
  // intersection catches a fine highlight even on a face-on facet.
  vec3 planes = vec3(0.17 + hit.y, 0.17 - hit.y * 0.5 - abs(hit.x) * 0.866, 0.22 - abs(hit.z));
  float bevel = min(max(planes.x, planes.y), min(max(planes.y, planes.z), max(planes.x, planes.z)));
  float seam = exp(-240.0 * abs(bevel));
  float face = 0.42 + 0.28 * normal.x - 0.37 * normal.y;
  vec3 glass = mix(behind, tint(face) * (0.11 + 0.44 * fresnel + 0.18 * edge), 0.74);
  vec3 fire = mix(tint(face), split, 0.77 * colorAmount);
  float cut = exp(-14.0 * abs(hit.x + hit.z * 0.6 - 0.07 * sin(phase)));
  glass += source * (0.29 + 0.47 * split) + fire * (0.14 + 0.46 * cut + uSound.z * 0.15);
  glass += (vec3(0.62) + fire * 0.51) * (seam + 0.42 * edge);
  return mix(behind, glass, smoothstep(0.0, 0.005, thickness));
}

vec3 prismatic(vec2 p) {
  float t = uTime * 0.33;
  vec2 q = p / (0.78 + 0.30 * uScale + 0.045 * uSound.x);
  q = turn(-0.13 + 0.09 * sin(t)) * q;
  float x = max(0.0, q.x);
  float y = q.y - 0.018 * sin(t * 0.7);
  float width = 0.014 + x * 0.43 * uCharacter;
  float f = y / width;
  float fan = exp(-2.8 * f * f) * smoothstep(0.0, 0.21, q.x);
  float shaft = exp(-72.0 * abs(y)) * (1.0 - smoothstep(-0.15, 0.24, q.x));
  float lines = 0.72 + 0.11 * sin(f * 18.0 + t) + 0.12 * sin(f * (36.0 + 29.0 * uDensity) - t);
  vec3 rainbow = mix(tint(0.58), spectrum(f * 4.65 + 1.1, 1.0), saturation() * 0.85);
  vec3 c = uColorA * (0.04 + 0.21 * exp(-4.2 * length(q)));
  c += tint(0.64) * (0.15 * exp(-9.0 * abs(y)) + 0.66 * shaft);
  c += rainbow * fan * lines * (0.87 + uSound.y * 0.28);
  return crystal(q, c, t);
}

float starLayer(vec2 p, float scale, float threshold) {
  vec2 cell = floor(p * scale);
  float seed = hash(cell);
  vec2 at = vec2(hash(cell + vec2(7.1, 4.8)), hash(cell + vec2(0.8, 8.3)));
  float d = length(fract(p * scale) - mix(vec2(0.25), vec2(0.75), at));
  return smoothstep(threshold, 1.0, seed) * (1.0 - smoothstep(0.014, 0.098, d));
}

// Bright threads in the disk are advected at different speeds. Polar
// coordinates stay continuous across the seam via sin/cos.
vec3 accretion(float r, float angle, float outer) {
  float band = smoothstep(1.02, 1.24, r) * (1.0 - smoothstep(1.45, outer, r));
  if (band < 0.001) return vec3(0);
  float phase = angle - uTime * 0.74 / max(0.65, r - 0.5);
  float turbulent = noise(vec2(r * 16.0 + 1.27 * sin(phase * 2.0), cos(phase) * 4.7));
  float detail = smoothstep(320.0, 980.0, min(uSize.x, uSize.y));
  float fine = 0.5 + 0.5 * sin(r * (18.0 + 16.0 * detail) + 2.8 * turbulent + sin(phase * 3.0) * 1.5);
  float bright = 0.36 + 0.65 * turbulent + 0.23 * fine;
  float approaching = 0.91 - 0.39 * cos(angle);
  float heat = 1.0 - smoothstep(1.05, outer * 0.78, r);
  vec3 gas = tint(heat * 0.91) + vec3(0.26 * heat * heat);
  return gas * bright * band * approaching * (1.04 + 0.31 * uSound.x);
}

vec3 blackHole(vec2 p) {
  p = turn(-0.15 + 0.038 * sin(uTime * 0.22)) * p;
  float radius = 0.113 * uScale + 0.056;
  vec2 q = p / radius;
  float r = length(q);
  vec2 bend = p * (1.0 - 0.68 / max(r * r, 0.69)) + vec2(0.0026 * uTime, 0);
  vec3 stars = tint(0.73) * starLayer(bend, 42.0, 1.0 - 0.15 * uDensity) * 0.89;
  if (uLowDetail < 0.5) stars += tint(0.4) * starLayer(bend, 98.0, 0.78) * 0.60;
  float wide = 2.64 + uCharacter * 1.28;
  float incline = 0.113 + 0.037 * sin(uTime * 0.3);
  float halo = exp(-1.85 * abs(r - 1.0));
  vec3 c = (stars + uColorA * (0.024 + 0.17 * halo)) * smoothstep(1.0, 1.11, r);
  float orbit = length(q * vec2(1.0, 1.0 / incline));
  // The far side of the disk is seen again as a lensed arc. It is
  // compressed below the equator and opens out above the shadow.
  float curve = length(vec2(q.x * 0.75, q.y * (q.y < 0.0 ? 1.0 : 1.14)));
  float folded = 1.06 + (curve - 1.07) * (q.y < 0.0 ? 3.9 : 8.4);
  float arc = smoothstep(0.07, 0.64, abs(q.y));
  c += accretion(folded, atan(q.y, q.x + 0.0001), wide) * arc * (q.y < 0.0 ? 0.8 : 0.36);
  float face = smoothstep(-0.045, 0.045, q.y);
  float limit = mix(smoothstep(1.06, 1.44, r), 1.0, face);
  c += accretion(orbit, atan(q.y / incline, q.x + 0.0001), wide) * limit;
  float line = exp(-abs(q.y) * 6.7) * exp(-abs(q.x) * 0.43);
  c += uColorA * line * (0.44 + uSound.y * 0.19) * smoothstep(0.08, 0.42, r);
  float rim = exp(-116.0 * abs(r - 1.0)) + 0.37 * exp(-15.0 * abs(r - 1.0));
  return c + tint(0.96) * rim * (0.77 + 0.16 * uSound.z);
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
  float threads = exp(-trap * (10.0 + uDensity * 8.0));
  float filaments = exp(-trap * (52.0 + uDensity * 42.0));
  float palette = depth * 16.0 - t * 0.5 + threads * (1.6 + uSound.y);
  vec3 ink = tint(0.5 + 0.5 * sin(palette));
  float cloud = 0.42 + 0.58 * (0.5 + 0.5 * cos(depth * 10.0 + t));
  vec3 pool = tint(0.07) * (0.13 + 0.18 * depth + 0.20 * exp(-trap * 6.0));
  vec3 fringe = mix(ink, tint(0.91), filaments * 0.63);
  return pool + fringe * (threads * (0.28 + cloud * 0.43) + filaments * (0.42 + uSound.z * 0.28));
}

// A continuous liquid surface reflects two long studio lights, a soft
// window and a dark floor. The field bends the normal, not the output image.
vec3 liquidChrome(vec2 p) {
  float t = uTime * 0.38;
  vec2 q = turn(0.62 + 0.1 * sin(t)) * p / (0.57 + 0.45 * uScale + 0.04 * uSound.x);
  float slope = 0.17 * sin(4.0 * q.x - t) + 0.068 * sin(8.7 * q.x + t);
  q.y -= slope;
  float a = q.y * (6.1 + uDensity * 1.55) - t * 0.57 + 0.77 * sin(q.x * 5.2 + t);
  float b = 4.8 * q.x - 3.7 * q.y + 0.65 * cos(a) + t;
  float ripple = sin(2.4 * b + 0.73 * a + t) * 0.13;
  vec3 normal = normalize(vec3(0.78 * cos(b) + 0.29 * sin(a) + ripple,
                               1.13 * cos(a) + 0.32 * sin(b) + ripple, 1.04));
  vec3 v = reflect(vec3(0, 0, -1), normal);
  float light = v.y + 0.31 * v.x + 0.21 * sin(v.x * 4.0 - t);
  float sky = smoothstep(-0.07, 0.014, light);
  float edge = exp(-18.0 * abs(light - 0.01));
  float strip = exp(-15.0 * abs(light + 0.43 + v.z * 0.28));
  float window = exp(-4.4 * abs(v.x + 0.31 * v.y - 0.28)) * smoothstep(0.05, 0.84, v.z);
  float bounce = 0.28 * exp(-4.5 * abs(v.y - 0.81)) + 0.07 * (1.0 + v.x);
  float mask = 1.0 - smoothstep(0.16, 0.66, abs(q.y));
  vec3 metal = uColorA * (0.055 + bounce) + tint(0.75) * sky * (0.37 - 0.26 * abs(light));
  metal += mix(tint(0.92), vec3(1), 0.27) * (0.78 * edge + 0.64 * strip + 0.55 * window)
           * (0.49 + 0.52 * uCharacter + 0.22 * uSound.z);
  return mix(tint(0.09) * 0.056, metal, 0.22 + 0.78 * mask);
}

// Soft discs are out-of-focus street lights. Keep their size and roundness
// independent of window aspect and vary the focus between depth layers.
vec3 lanterns(vec2 p, float scale, float seed, float focus) {
  vec2 q = p * scale;
  vec2 cell = floor(q);
  float pick = hash(cell + seed);
  vec2 offset = vec2(hash(cell + seed + 2.67), hash(cell + seed + 0.13));
  vec2 d = fract(q) - 0.5 + 0.42 * (offset - 0.5);
  float r = length(d);
  float size = 0.068 + 0.15 * pick;
  float soft = 1.0 - smoothstep(size * focus, size * 1.47, r);
  float flare = exp(-12.0 * r * r) * 0.33;
  vec3 bulb = mix(tint(step(0.52, offset.x)), vec3(1), 0.19);
  return bulb * smoothstep(0.34, 0.96, pick) * (0.66 * soft + flare);
}

vec3 city(vec2 p) {
  float y = p.y;
  float skyline = -0.084 - 0.27 * noise(vec2(p.x * 12.0, 2.4));
  float towers = smoothstep(skyline - 0.038, skyline + 0.038, y);
  float street = exp(-6.3 * abs(y - 0.12));
  float haze = exp(-2.2 * abs(p.x + 0.38 + sin(uTime * 0.13) * 0.08));
  vec3 c = uColorA * (0.17 + 0.39 * haze + 0.29 * street - towers * 0.12);
  c += uColorB * (0.15 * street + 0.10 * (1.0 - haze));
  float mirror = smoothstep(0.11, 0.23, y);
  vec2 q = vec2(p.x, mix(y, 0.16 - (y - 0.16) * 0.28, mirror));
  vec3 lights = lanterns(q + vec2(0.011 * uTime, 0.34), 5.2, 4.7, 0.72) * street;
  lights += lanterns(q - vec2(0.016 * uTime, 0.07), 4.25, 16.3, 0.36) * street * 0.69;
  lights += lanterns(q, 9.3, 5.9, 0.33) * (0.26 + 0.35 * street) * towers;
  if (uLowDetail < 0.5) lights += lanterns(q, 16.8, 1.3, 0.22) * 0.22 * towers;
  return c + lights * (1.0 - 0.57 * mirror) * (1.06 + 0.22 * uSound.y);
}

// xy is the lens normal, z is its meniscus and w the reflected skylight.
vec4 droplet(vec2 p, float scale, float speed, float seedOffset) {
  vec2 q = p * vec2(scale, scale * 0.64);
  float column = floor(q.x);
  float seed = hash(vec2(column, seedOffset));
  float phase = uTime * speed * (0.17 + 0.84 * seed);
  q.y -= phase + 0.153 * sin(phase * 5.7) + seed * 31.0;
  vec2 id = floor(q);
  float pick = hash(id + seedOffset);
  vec2 d = fract(q) - vec2(0.5 + 0.33 * (pick - 0.5), 0.5);
  float occupancy = smoothstep(1.0 - 0.62 * uDensity, 1.0 - 0.42 * uDensity, hash(id + 7.21));
  float radius = (0.044 + 0.105 * pick) * uScale;
  float drift = 0.5 + 0.5 * sin(phase * 5.7);
  d.x += 0.032 * sin(d.y * 8.0 + seed * 19.0 + phase);
  d.y *= 1.19 - 0.36 * drift;
  vec2 bead = d / radius;
  float r = length(bead);
  vec2 tail = (d + vec2(0.016 * sin(phase), 0.21 + 0.07 * drift)) / (radius * 0.34);
  if (length(tail) < r) {
    bead = tail;
    r = length(tail);
  }
  float cover = occupancy * (1.0 - smoothstep(0.84, 1.04, r));
  float rim = smoothstep(0.53, 1.02, r);
  float highlight = exp(-8.5 * length(bead + vec2(0.32, 0.56)));
  float glint = pow(max(0.0, bead.y), 3.0) * rim;
  return vec4(bead * cover, cover * (0.19 + 0.52 * rim), cover * (highlight + 0.54 * glint));
}

vec3 rainyWindow(vec2 p) {
  vec4 lens = droplet(p + vec2(0.17, 0.13), 9.4, 0.37, 1.4);
  if (uLowDetail < 0.5) lens += droplet(p + vec2(-0.27, 0.33), 28.0, 0.08, 8.6) * 0.69;
  lens += droplet(p + vec2(0.21, -0.17), 16.2, 0.19, 13.2) * 0.89;
  vec3 c = city(p - lens.xy * (0.035 + 0.14 * uCharacter));
  float light = clamp(lens.z, 0.0, 0.9);
  return c * (1.0 - light) + mix(uColorA, vec3(1), 0.65) * lens.w * (0.92 + 0.28 * uSound.z);
}

// Sky and its reflection share a horizon. Distant headlands are layered
// silhouettes, while the near water stretches towards the viewer.
float terrain(float x, float seed) {
  return 0.6 * noise(vec2(x * 5.3, seed)) + 0.27 * noise(vec2(x * 13.0, seed))
       + 0.13 * noise(vec2(x * 44.0, seed));
}

vec3 afterglow(vec2 p) {
  float y = p.y - 0.075;
  float t = uTime * 0.27;
  vec2 sun = vec2(0.165, -0.116);
  float r = 0.091 * uScale + uSound.x * 0.006;
  float x = p.x;
  vec2 v = vec2(x, -abs(y));
  float flicker = 0.0;
  if (y > 0.0) {
    float z = 1.0 / (0.105 + y);
    vec2 sea = vec2(x * z * 3.2, z * 8.3) * (0.62 + uDensity);
    float ripple = noise(sea + vec2(t, 1.7 * t)) - 0.5;
    if (uLowDetail < 0.5) ripple += 0.38 * (noise(sea * 2.67 - t) - 0.5);
    v.y += ripple * (0.016 + y * 0.59) * uCharacter;
    v.x += ripple * (0.08 + y * 1.2) * uCharacter;
    flicker = smoothstep(0.12, 0.55, ripple);
  }
  float d = length(v - sun);
  vec3 warm = mix(uColorB, vec3(1), 0.18);
  float haze = exp(-abs(v.y) * 5.2);
  vec3 sky = uColorA * (0.19 + 0.57 * haze);
  sky = mix(sky, tint(0.76), 0.9 * haze);
  sky += warm * (0.58 * exp(-d * 4.5) + 0.17 * exp(-abs(d - r) * 19.0));
  float disc = 1.0 - smoothstep(r - 0.0014, r + 0.0014, d);
  sky = mix(sky, 0.63 * warm + vec3(0.57), disc);
  if (uLowDetail < 0.5 && y <= 0.0) {
    vec2 cloudUv = v * vec2(2.6, 21.0) + vec2(-t * 0.084, 15.0);
    float clouds = noise(cloudUv) + 0.28 * noise(cloudUv * 2.4);
    float veil = smoothstep(0.65, 1.12, clouds) * smoothstep(0.0, 0.17, -y);
    sky = mix(sky, tint(0.53) * (0.48 + 0.45 * haze), 0.43 * veil);
    sky += warm * veil * 0.28 * exp(-abs(v.y + 0.19) * 8.0);
  }
  float shore = smoothstep(0.02, 0.92, abs(x - sun.x));
  float farHill = (terrain(x, 3.52) * 0.22 + 0.012) * (0.09 + shore);
  float nearHill = terrain(x, 7.3) * 0.17 * shore;
  vec3 distant = tint(0.3) * (0.54 + 0.16 * exp(-d * 5.0));
  sky = mix(sky, distant, smoothstep(-0.002, 0.002, v.y + farHill));
  sky = mix(sky, tint(0.08) * 0.24, smoothstep(-0.002, 0.002, v.y + nearHill));
  if (y <= 0.0) return sky;
  float path = exp(-abs(v.x - sun.x) / (r * .7 + y * .21));
  vec3 sea = sky * (0.63 - min(y, 0.41));
  sea += tint(0.22) * (0.11 + 0.17 * flicker) * exp(-y * 2.0);
  sea += warm * path * (0.19 + flicker * (0.94 + uSound.z * 0.35)) * exp(-y * 2.2);
  return sea;
}

// Strips of fabric turn through the light. Each strip has a lit hem,
// fine pleats aligned to the hem, and a shaded reverse face.
vec3 silk(vec2 p) {
  float t = uTime * 0.26;
  vec2 q = turn(0.29 + 0.11 * sin(t * 0.56)) * p;
  vec3 c = uColorA * (0.065 + 0.17 * exp(-3.2 * dot(q, q)));
  for (int i = 0; i < 5; i++) {
    float n = float(i);
    float phase = t + n * 0.69;
    float fold = q.x * (2.72 + 0.58 * uDensity) + phase;
    float bend = sin(fold) * (0.135 + 0.04 * uSound.x);
    bend += cos(5.2 * q.x - t * 0.73 + n * 0.37) * 0.083 * uCharacter;
    float width = uScale * (0.112 + 0.078 * sin(fold + n * 0.76 - 0.9));
    float v = (q.y - bend - (n - 2.0) * 0.092) / width;
    float edge = 1.0 - smoothstep(0.93, 1.0, abs(v));
    float facing = 0.5 + 0.5 * cos(fold + 1.2 * v + n);
    float hem = exp(-18.0 * abs(v + 0.9));
    float crest = exp(-5.4 * abs(v + 0.51 - 0.32 * sin(fold)));
    float threads = 0.0;
    if (uLowDetail < 0.5) threads = 0.026 * sin(v * 78.0 + n * 6.0);
    vec3 dye = tint(0.46 + 0.43 * sin(n * 1.24 + q.x * 2.2 + t));
    float light = 0.13 + 0.23 * (1.0 - v) + facing * 0.20 + threads;
    vec3 fabric = dye * light + tint(0.92) * (hem * 0.35 + crest * 0.44) * (0.28 + facing);
    fabric += vec3(0.35 + 0.13 * uSound.y) * hem * facing;
    c = mix(c, fabric, edge * (0.51 + 0.33 * facing));
    c += dye * 0.06 * exp(-1.6 * abs(v));
  }
  return c;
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
  else if (uScene < 4.5) scene = rainyWindow(p);
  else if (uScene < 5.5) scene = afterglow(p);
  else scene = silk(p);
  float vignette = 1.0 - 0.25 * smoothstep(0.16, 0.98, length(uv - 0.5) * 1.48);
  float grain = (hash(frag) - 0.5) / 145.0;
  fragColor = vec4(clamp(scene * uBrightness * vignette + grain, 0.0, 1.0), 1.0);
}
