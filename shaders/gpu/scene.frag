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

// The share of the sky this point sees: less in corners and under eaves.
float open_sky(vec3 normal) {
  vec3 eye = info.eye_far.xyz;
  vec3 forward = info.forward_ao.xyz;
  float far = info.eye_far.w;
  float z = dot(v_world - eye, forward);
  vec2 ndc = v_clip.xy / v_clip.w;
  float radius = info.corner.x;
  vec2 reach = radius * vec2(info.right_sx.w, info.up_sy.w) / max(z, 0.05);
  // Turned a little differently from pixel to pixel in a pattern the eye
  // reads as even, so a dozen samples do for many.
  float turn = fract(52.9829189 *
      fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))) * 6.2831853;
  // The first sample's way; each next one is turned by the golden angle
  // from it, farther out, so that they cover the circle evenly.
  vec2 way = vec2(cos(turn), sin(turn));
  const mat2 golden = mat2(-0.7373688, 0.6754903, -0.6754903, -0.7373688);
  float sum = 0.0;
  for (int i = 0; i < 12; i++) {
    vec2 s = ndc + way * sqrt((float(i) + 0.5) / 12.0) * reach;
    way = golden * way;
    float zs = texture(depth_map, map_uv(s)).r * far;
    if (zs >= far) continue;
    vec3 there = eye + (info.right_sx.xyz * (s.x / info.right_sx.w) +
        info.up_sy.xyz * (s.y / info.up_sy.w) + forward) * zs;
    vec3 v = there - v_world;
    float dd = dot(v, v);
    float above = dot(normal, v) - 0.02 - 0.004 * z;
    if (above <= 0.0 || dd > radius * radius * 4.0) continue;
    sum += above / (sqrt(dd) + 0.02) * (1.0 - dd / (radius * radius * 4.0));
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
