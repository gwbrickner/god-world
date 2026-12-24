// Palette colours, painted: brush strokes, a darker foot, and bevels worn a
// little lighter. A mesh marks its bevels in the vertex colour: red is 1 on flat
// parts and 0 in the middle of a bevel. Where blue is 0, green is the part's own
// tone, so no two stones or planks are quite the same.
#include "paint.gdshaderinc"
#include "world.gdshaderinc"
#include "wind.gdshaderinc"
#include "land.gdshaderinc"

global uniform float lamps;
global uniform float moonlit;
global uniform vec4 sky_light : source_color;
global uniform float bare;
global uniform float turning;

// What only the camera of portrait.gd looks at: layer 20.
const uint PORTRAIT = 524288u;

// The palette, one column for each paint. Rows: its colour and snow line, the colour
// at its foot, its strokes per metre along each axis and their strength, and then
// where the foot starts and ends, how strong it is, and how much it glows as a lamp.
uniform sampler2D palette : filter_nearest, repeat_disable;

const float WEAR = 0.13;
// How bright a window or lamp still is when nobody has it lit.
const float UNLIT = 0.42;
// How many shades each paint has in a row: Paints.SUFFIXES.
const int SUFFIXES = 6;
// The UV's own count of columns, which stays when the palette grows: COLUMNS in kit.py.
const float COLUMNS = 180.0;

// 1 on people, who get a little moonlight so their faces can be found at night.
instance uniform float person = 0.0;
instance uniform float catches_snow = 1.0;
// 1 on plants, which go up and down with the land they stand on.
instance uniform float follows_land = 0.0;
// How far it leans in a storm, per metre of height.
instance uniform float sways = 0.0;
// How much of a tree is still green in autumn.
instance uniform float late = 0.0;
// How much its lamps and windows glow. In the game, 0 where nobody has a lamp lit.
instance uniform float lit = 1.0;
#ifdef FADING
// How much of somebody who dies is gone already.
instance uniform float gone = 0.0;
#endif
#ifdef GROWING
// How high it's built so far, in the model's own metres. What's above isn't there yet.
instance uniform float built = 0.0;
#endif
// A tree that comes out of the ground: 0 is nothing yet, and 1 all of it. growing.gd counts it up.
instance uniform float grown = 1.0;
// Where the axe went through a tree: how high, and how thick the trunk is there, both in the model's
// own metres. What's below isn't there any more, because that's the stump. felling.gd sets it.
instance uniform vec2 cut = vec2(0.0);
// Each villager's own colours, as their place in the palette's order: skin, hair, top and
// legs, and then the family's. -1 leaves the model's.
instance uniform ivec4 own = ivec4(-1);
instance uniform int own_accent = -1;
// How much less light there is on a home that he has turned away from.
instance uniform float shaded = 0.0;
// The columns that hold leaves, and the green they start from.
uniform ivec2 leaf_columns = ivec2(-1);
uniform vec3 still_green : source_color;
// What glass shows when there's a lamp behind it.
uniform vec3 lamp_color : source_color;
// How much somebody blushes and smiles, 0 to 1. stance_layer.gd and gesture_layer.gd set them.
instance uniform float blush = 0.0;
instance uniform float smile = 0.0;
// SMILE in kit.py: how thick the mouth is, where the vertex colour's blue is 1.
const float SMILE = 0.008;
// How much more moonlight dark skin, hair and clothes get, in their own colour, or nobody would
// find those people in the shade of a house.
const float DARK_CLOTHES = 2.0;
const vec3 BLUSH = vec3(0.80, 0.16, 0.13);

varying vec3 local;
varying flat vec3 origin;
varying float stroke;
// How far this is above the land.
varying float off_ground;
varying float up;
// 1 where a roof slopes along z, so its strokes have to turn to run down it.
varying float turned;
varying flat int column;

// It shoots up thin, a little too high, and opens from below, the crown last. It nods on the way.
vec3 growing_up(vec3 at) {
	// What hasn't begun to open is still folded up in the tip.
	at.y = min(at.y, max(grown - 0.08, 0.0) * 25.0);
	float high = clamp(at.y / 5.0, 0.0, 1.4);
	float rise = min(grown / 0.62, 1.0) - 1.0;
	float tall = 1.0 + 2.4 * rise * rise * rise + 1.4 * rise * rise;
	float open = clamp((grown - 0.08 - 0.20 * high) / 0.60, 0.0, 1.0) - 1.0;
	float wide = 1.0 + 2.2 * open * open * open + 1.2 * open * open;
	float nods = sin(grown * 15.0) * (1.0 - grown) * (1.0 - grown) * high * high;
	return vec3(at.x * wide + nods * 0.55, at.y * tall, at.z * wide + nods * 0.25);
}

void vertex() {
	local = VERTEX;
	turned = step(abs(NORMAL.x) * 1.15, abs(NORMAL.z));
	column = int(UV.x * COLUMNS);
	int slot = int(round((UV.y - 0.5) * 16.0));
	if (person > 0.0) {
		VERTEX -= NORMAL * COLOR.b * SMILE * (1.0 - smile);
		// Cheeks and a mouth that aren't needed fold up into one point.
		if ((COLOR.a < 0.995 && blush <= 0.0) || (COLOR.b > 0.0 && smile <= 0.0)) {
			VERTEX = vec3(0.0, 0.3, 0.0);
		}
	}
#ifdef MOVED
	// Drawn many at a time: the first number of each is the colour of its own.
	if (slot > 0) {
		column = int(INSTANCE_CUSTOM.x);
	}
	vec3 moved_to = VERTEX;
	vec3 moved_normal = NORMAL;
	moved(moved_to, moved_normal, INSTANCE_CUSTOM, TIME);
	VERTEX = moved_to;
	NORMAL = moved_normal;
#else
	if (slot > 0) {
		int mine = slot == 1 ? own.x : slot == 2 ? own.y : slot == 3 ? own.z : slot == 4 ? own.w : own_accent;
		column = mine < 0 ? column : mine * SUFFIXES + column % SUFFIXES;
	}
#endif
	if (grown < 1.0) {
		VERTEX = growing_up(VERTEX);
	}
	if (VERTEX.y < cut.x) {
		VERTEX = vec3(VERTEX.xz * min(1.0, cut.y / max(length(VERTEX.xz), 0.001)), cut.x).xzy;
	}
	origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 lean = vec3(0.0);
	if (sways > 0.0) {
		lean.xz = WIND_WAY * wind * leaning(at.xz, gust(at.xz)) * sways * abs(VERTEX.y);
	}
	if (follows_land > 0.0 && land_size.x > 0.0) {
		lean.y += land_at(origin.xz) - origin.y;
	}
	VERTEX += transpose(mat3(MODEL_MATRIX)) * lean / dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
	up = normalize(mat3(MODEL_MATRIX) * NORMAL).y;
	off_ground = 9.0;
#ifndef MOVED
	if (land_size.x > 0.0 && person < 0.5) {
		off_ground = at.y - land_at(at.xz);
	}
#endif
}

#ifdef LEAF
#include "foliage.gdshaderinc"
#endif

void fragment() {
#ifdef GROWING
	if (local.y > built) {
		discard;
	}
#endif
#ifdef FADING
	// Fewer and fewer pixels, so nothing inside shows through as it would with a real glass body.
	float pixel = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
	if (pixel < smoothstep(0.15, 1.0, gone)) {
		discard;
	}
#endif
#ifdef LEAF
	if ((column < leaf_columns.x || column >= leaf_columns.x + SUFFIXES) && noise3(local * 3.1 + 3.0) < bare * 1.01) {
		discard;
	}
#endif
	vec4 base = texelFetch(palette, ivec2(column, 0), 0);
#ifdef LEAF
	base.rgb = foliage(base.rgb, normalize(cross(dFdx(local), dFdy(local))), -VERTEX.z);
#endif
	if (column >= leaf_columns.x && column < leaf_columns.y) {
		base.rgb = mix(base.rgb, still_green, late * turning);
	}
	vec4 more = texelFetch(palette, ivec2(column, 3), 0);
	if (more.w > 0.0) {
		base.rgb *= mix(UNLIT, 1.0, lit);
	} else if (more.w < 0.0) {
		// Each small pane sits a little askew in its lead, so each shows another bit of sky.
		vec3 away = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
		float shine = smoothstep(-0.35, 0.75, away.y + (COLOR.g - 0.5) * 0.9);
		base.rgb = mix(base.rgb * mix(0.42, 1.35, shine), lamp_color, min(lamps * lit, 1.0));
		more.w = -more.w;
	}
	// Dark skin turns warmer, light skin turns pink.
	vec3 pink = mix(base.rgb * vec3(1.35, 0.80, 0.78), BLUSH, 0.34);
	base.rgb = mix(base.rgb, pink, person * blush * (1.0 - COLOR.a));
	vec3 foot_color = texelFetch(palette, ivec2(column, 1), 0).rgb;
	vec4 brush = texelFetch(palette, ivec2(column, 2), 0);
	if (brush.z > brush.x * 4.0 && turned > 0.5) {
		brush.xz = brush.zx;
	}
	// In the shape's own space, so the paint moves with whatever it's on.
	stroke = strokes(local + origin * 0.37, brush.xyz, -VERTEX.z);
	float height = clamp((local.y - more.x) / max(more.y - more.x, 0.001), 0.0, 1.0);
	float foot = more.z * (1.0 - smoothstep(0.0, 1.0, height + (stroke - 0.5) * 0.35));
	vec3 color = brushed(mix(base.rgb, foot_color, foot), stroke, brush.w);
	color *= mix(mix(0.80, 1.14, COLOR.g), 1.0, COLOR.b);
	// Dabs along the bevel, not a line: a full line looks like a glossy highlight.
	float dab = smoothstep(0.48, 0.66, noise3(local * 2.6 + origin + 21.0));
	color *= 1.0 + (1.0 - COLOR.r) * dab * WEAR;
	// Damp rises out of the ground, and dirt splashes up in the rain, a hand high or two.
	float splashed = noise3((local + origin) * 3.3);
	float damp = 1.0 - smoothstep(0.02, 0.18 + 0.55 * splashed, off_ground);
	// On sides only: what lies flat on the ground, like the earth of a field, isn't splashed.
	damp *= 1.0 - smoothstep(0.55, 0.90, up);
	color *= mix(vec3(1.0), vec3(0.60, 0.58, 0.50), damp * 0.75);
	if (wet > 0.01) {
		// Rain gets to whatever faces up and has no roof over it: it's darker, it shines, and drops
		// burst on it.
		float open = wet * smoothstep(0.1, 0.8, up) * COLOR.a * (1.0 - person);
		color *= 1.0 - 0.24 * open;
		float slant = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		color = mix(color, sky_light.rgb * 1.5, open * (0.10 + 0.55 * slant * slant * slant) * smoothstep(0.35, 0.60, stroke + 0.12));
		float away = -VERTEX.z;
		if (open > 0.05 && away < 16.0) {
			vec3 spot = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 7.0;
			vec2 cell = floor(spot.xz);
			float t = TIME * 3.2 + hash31(vec3(cell, 3.0)) * 5.0;
			vec2 middle = 0.3 + 0.4 * vec2(hash31(vec3(cell, floor(t))), hash31(vec3(cell, floor(t) + 7.0)));
			float size = 0.05 + 0.16 * fract(t);
			float dot_here = 1.0 - smoothstep(size * 0.6, size, length(spot.xz - cell - middle));
			dot_here *= step(1.0 - 0.45 * open, hash31(vec3(cell, floor(t) + 31.0))) * pow(1.0 - fract(t), 2.0);
			color += vec3(0.30, 0.33, 0.36) * dot_here * (1.0 - smoothstep(8.0, 16.0, away));
		}
	}
	float drift = up + (patches(local * 2.3 + origin) - 0.5) * 0.7;
	float snow = smoothstep(base.a, base.a + 0.14, drift) * snow_cover * catches_snow * (1.0 - person);
	snow *= COLOR.a;  // 0 where a roof keeps it dry
	color = mix(color, brushed(snow_color.rgb * 0.96, stroke, 0.04), snow);
	color *= 1.0 - shaded;
	// Neither the night nor the weather gets into a portrait.
	float outside = CAMERA_VISIBLE_LAYERS == PORTRAIT ? 0.0 : 1.0;
	color = weathered(color, (1.0 - 0.6 * person) * outside);
	if (outside > 0.0) {
		color = clouded(color, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xz);
	}
	ALBEDO = color;
	float found = 1.0 + DARK_CLOTHES * pow(1.0 - dot(color, vec3(0.30, 0.59, 0.11)), 5.0);
	// Lamps glow, but a yellow scarf doesn't, nor do the legs of a hen.
	EMISSION = base.rgb * more.w * lamps * lit * (person > 0.0 ? 0.0 : 1.0) + color * found * vec3(0.72, 0.84, 1.0) * moonlit * person * outside;
#ifdef FADING
	// They turn to light first.
	EMISSION += lamp_color * 0.55 * smoothstep(0.0, 0.7, gone);
#endif
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	DIFFUSE_LIGHT += painted_light(dot(NORMAL, LIGHT), ATTENUATION, stroke) * LIGHT_COLOR / PI;
}
