// The ground the house stands on. It lies as far back as anything can, so
// it shows only where nothing of the house was drawn and never fights with
// what lies on it.
uniform GroundPlace {
  mat4 mvp;
}
ground_place;

in vec3 position;

out vec3 v_world;
out vec4 v_clip;

void main() {
  v_world = position;
  gl_Position = ground_place.mvp * vec4(position, 1.0);
  gl_Position.z = gl_Position.w;
  v_clip = gl_Position;
}
