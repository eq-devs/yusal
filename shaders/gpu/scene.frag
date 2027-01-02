// A face's colour, darker where the sun does not reach it and in the
// corners where little sky does.

// How far from the eye the nearest thing is, seen from the eye.
uniform sampler2D depth_map;

#include "sun.glsl"

in vec4 v_color;
in vec4 v_shade;
in vec3 v_world;
in vec4 v_clip;

out vec4 frag_color;

// The circle the samples are taken on: each turned by the golden angle from
// the one before and farther out, so that they cover it evenly.
const vec2 circle[12] = vec2[12](
    vec2(0.204124, 0.000000),
    vec2(-0.260699, 0.238822),
    vec2(0.039904, -0.454688),
    vec2(0.328595, 0.428593),
    vec2(-0.603011, -0.106664),
    vec2(0.571225, -0.363367),
    vec2(-0.191063, 0.710747),
    vec2(-0.364379, -0.701590),
    vec2(0.790557, 0.288710),
    vec2(-0.822442, 0.339493),
    vec2(0.396471, -0.847237),
    vec2(0.292983, 0.934074));

// The share of the sky this point sees: less in corners and under eaves.
// Worked out as the eye sees it: right, up and away from it.
float open_sky(vec3 normal) {
  mat3 seen = mat3(info.right_sx.xyz, info.up_sy.xyz, info.forward_ao.xyz);
  vec3 at = (v_world - info.eye_far.xyz) * seen;
  vec3 n = normal * seen;
  vec2 scale = vec2(info.right_sx.w, info.up_sy.w);
  float far = info.eye_far.w;
  float radius = info.corner.x;
  float limit = 4.0 * radius * radius;
  float margin = 0.02 + 0.004 * at.z;
  vec2 ndc = v_clip.xy / v_clip.w;
  // Turned a little differently from pixel to pixel in a pattern the eye
  // reads as even, so a dozen samples do for many.
  float turn = fract(52.9829189 *
      fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))) * 6.2831853;
  float c = cos(turn);
  float s = sin(turn);
  vec2 reach = radius * scale / max(at.z, 0.05);
  // From a step on the circle to one on the map.
  mat2 to_ndc = mat2(c * reach.x, s * reach.y, -s * reach.x, c * reach.y);
  float sum = 0.0;
  for (int i = 0; i < 12; i++) {
    vec2 there = ndc + to_ndc * circle[i];
    float z = texture(depth_map, map_uv(there)).r * far;
    vec3 v = vec3(there / scale * z, z) - at;
    float dd = dot(v, v);
    // Nothing there is as far as anything can be: too far to count.
    float above = max(dot(n, v) - margin, 0.0);
    sum += above / (sqrt(dd) + 0.02) * max(1.0 - dd / limit, 0.0);
  }
  return 1.0 - clamp(sum / 12.0 * 1.7, 0.0, 1.0);
}

void main() {
  vec4 color = v_color;
  vec3 normal = v_shade.xyz;
  if (dot(normal, normal) > 0.25) {
    float dim = 1.0;
    if (info.shadow.x > 0.0 && v_shade.w != 0.0) {
      float sun = v_shade.w < 0.0 ? 0.0 : sunlight(v_world + normal * 0.05);
      dim *= 1.0 - abs(v_shade.w) * (1.0 - sun) * info.shadow.x;
    }
    if (info.forward_ao.w > 0.0) {
      dim *= 1.0 - info.forward_ao.w * (1.0 - open_sky(normal));
    }
    color.rgb *= dim;
  }
  frag_color = color;
}
