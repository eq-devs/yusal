// The ground: its colour, fading into the sky toward the horizon, and the
// shadow the house casts on it.
#include "sun.glsl"

uniform GroundInfo {
  vec4 ground;
  vec4 sky;
  // How much of it is ground at clip height 0 and how that grows with the
  // height; how dark the shadow is.
  vec4 fade;
}
ground_info;

in vec3 v_world;
in vec4 v_clip;

out vec4 frag_color;

void main() {
  float near = ground_info.fade.x + ground_info.fade.y * v_clip.y / v_clip.w;
  vec3 color =
      mix(ground_info.sky.rgb, ground_info.ground.rgb, clamp(near, 0.0, 1.0));
  if (ground_info.fade.z > 0.0) {
    color *= 1.0 - ground_info.fade.z * (1.0 - sunlight(v_world));
  }
  // Half a step of grain, or the long fade shows as bands.
  float grain = fract(52.9829189 *
      fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
  frag_color = vec4(color + (grain - 0.5) / 255.0, 1.0);
}
