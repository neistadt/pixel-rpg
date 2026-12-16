#ifdef GL_ES
precision mediump float;
#endif

// Draws the sprite's shape in solid white: the classic "got hit" flash.
varying vec4 v_color;
varying vec2 v_texCoords;
uniform sampler2D u_texture;

void main() {
    vec4 tex = texture2D(u_texture, v_texCoords);
    gl_FragColor = vec4(1.0, 1.0, 1.0, tex.a * v_color.a);
}
