// One vertex of the 3D view. The faces stay on the GPU while the view
// turns: what depends on where the eye is (which faces look away from it,
// how far a finish is lifted toward it, how much haze lies between) is
// worked out here.
uniform FrameInfo {
  mat4 mvp;
  vec4 eye;  // where the eye is
  vec4 sky;  // the colour far faces fade into
}
frame_info;

in vec3 position;
// The lit colour, alpha multiplied in.
in vec4 color;
in vec2 uv;
// The normal of the side drawn, and the share of its light lost in shadow
// (below zero: it faces away from the sun and is always in it). A normal
// of zero is drawn from both sides and takes no shadow.
in vec4 shade;
// The middle of the face: every vertex of a face has the same, so that a
// face is shown or hidden whole.
in vec3 middle;
// Metres it is drawn nearer the eye, metres along the normal to where it
// truly is, and 1 when haze covers it.
in vec3 lay;

out vec4 v_color;
out vec2 v_uv;
out vec4 v_shade;
out vec3 v_world;
out vec4 v_clip;

void main() {
  vec3 eye = frame_info.eye.xyz;
  vec3 to_eye = eye - middle;
  float distance = length(to_eye);
  float haze = lay.z * clamp((distance - 45.0) / 65.0, 0.0, 1.0);
  v_color = vec4(mix(color.rgb, frame_info.sky.rgb * color.a, haze), color.a);
  v_uv = uv;
  // Glass takes no shadow.
  v_shade = color.a < 1.0 ? vec4(0.0) : shade;
  v_world = position + shade.xyz * lay.y;
  bool sided = dot(shade.xyz, shade.xyz) > 0.25;
  if (sided && dot(shade.xyz, to_eye) < 0.012 * distance) {
    // Seen from behind or edge-on: outside the view.
    gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
  } else {
    vec3 sight = eye - position;
    // Along the line of sight, so it lands on the same pixels.
    vec3 at = position + sight * (lay.x / max(length(sight), 0.0001));
    gl_Position = frame_info.mvp * vec4(at, 1.0);
  }
  v_clip = gl_Position;
}
