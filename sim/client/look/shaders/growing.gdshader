shader_type spatial;
// A part that people are still building: everything above a line isn't there yet. Both sides
// show, because you can look into it from above.
render_mode specular_disabled, cull_disabled;

#define GROWING
#include "painted.gdshaderinc"
