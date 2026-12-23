shader_type spatial;
// Somebody who dies of old age turns to warm light and gets thinner, until nothing is left. A
// shader of its own, because whatever can have holes costs more to draw.
render_mode specular_disabled;

#define FADING
#include "painted.gdshaderinc"
