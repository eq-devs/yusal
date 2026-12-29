// One corner of the thin strip an edge of the form is drawn as. The strip
// is turned to the eye here, so the edges stay on the GPU while the view
// turns.
uniform EdgeInfo {
  mat4 mvp;
  vec4 eye;      // the eye; w: half the line's width at one metre
  vec4 forward;  // the way the eye looks; w: nearest drawn
  vec4 ink;      // alpha multiplied in
}
edge_info;

in vec3 start;
in vec3 end;
in vec3 n1;
in vec3 n2;
// Which end (0, 1), which side (-1, 1), lift, 1 when the edge is soft.
in vec4 kind;

out vec4 v_ink;

void main() {
  v_ink = edge_info.ink;
  vec3 eye = edge_info.eye.xyz;
  vec3 forward = edge_info.forward.xyz;
  float near = edge_info.forward.w;
  vec3 a = start;
  vec3 b = end;
  vec4 hidden = vec4(2.0, 2.0, 2.0, 1.0);
  if (kind.w > 0.5 && (dot(n1, eye - a) > 0.0) == (dot(n2, eye - a) > 0.0)) {
    gl_Position = hidden;
    return;
  }
  float da = dot(a - eye, forward);
  float db = dot(b - eye, forward);
  if (da < near && db < near) {
    gl_Position = hidden;
    return;
  }
  if (da < near) {
    a = mix(a, b, (near - da) / (db - da));
    da = near;
  } else if (db < near) {
    b = mix(b, a, (near - db) / (da - db));
    db = near;
  }
  vec3 to_a = eye - a;
  vec3 to_b = eye - b;
  float la = length(to_a);
  float lb = length(to_b);
  float near_a = 0.012 + 0.0016 * la;
  float near_b = 0.012 + 0.0016 * lb;
  vec3 run = b - a;
  float len = length(run);
  if (len <= (near_a + near_b) * 1.5) {
    gl_Position = hidden;
    return;
  }
  a += run * (near_a / len) + to_a * ((kind.z + near_a) / la);
  b += -run * (near_b / len) + to_b * ((kind.z + near_b) / lb);
  vec3 side = cross(b - a, eye - (a + b) * 0.5);
  float sl = length(side);
  if (sl < 1e-9) {
    gl_Position = hidden;
    return;
  }
  side *= kind.y * edge_info.eye.w / sl;
  vec3 at = kind.x < 0.5 ? a + side * da : b + side * db;
  gl_Position = edge_info.mvp * vec4(at, 1.0);
}
