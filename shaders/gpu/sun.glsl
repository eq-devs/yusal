// The light every face and the ground stand in, and whether the sun reaches
// a point.

// How far from the sun the nearest thing is, seen from the sun.
uniform sampler2D shadow_map;

uniform LightInfo {
  // From the house to the sun's view: x and y from -1 to 1, depth 0 to 1.
  mat4 light;
  vec4 eye_far;     // the eye; how far the depth map reaches, in metres
  vec4 forward_ao;  // the way the eye looks; how strong the corners are
  vec4 right_sx;    // the eye's right; clip x for one metre at one metre
  vec4 up_sy;       // the eye's up; clip y for one metre at one metre
  vec4 shadow;      // strength, one texel, which way up maps are, bias
  vec4 corner;      // how far a corner reaches, in metres
}
info;

vec2 map_uv(vec2 ndc) {
  return vec2(0.5 + 0.5 * ndc.x, 0.5 + 0.5 * ndc.y * info.shadow.z);
}

// The share of the sun that reaches [at]: 1 in the open.
float sunlight(vec3 at) {
  vec4 p = info.light * vec4(at, 1.0);
  // Beside everything the sun sees. What lies farther than all of it, as
  // the ground may, is still behind it.
  if (abs(p.x) > 1.0 || abs(p.y) > 1.0) return 1.0;
  float depth = min(p.z, 1.0) - info.shadow.w;
  float texel = info.shadow.y;
  vec2 place = map_uv(p.xy) / texel - 0.5;
  vec2 f = fract(place);
  vec2 base = (floor(place) + 0.5) * texel;
  float sum = 0.0;
  // Nine texels, weighted as four overlapping squares: a soft edge about
  // a texel and a half wide.
  for (int j = -1; j <= 1; j++) {
    for (int i = -1; i <= 1; i++) {
      float wx = i < 0 ? 1.0 - f.x : (i > 0 ? f.x : 1.0);
      float wy = j < 0 ? 1.0 - f.y : (j > 0 ? f.y : 1.0);
      vec2 uv = base + vec2(float(i), float(j)) * texel;
      sum += wx * wy * step(depth, texture(shadow_map, uv).r);
    }
  }
  return sum / 4.0;
}
