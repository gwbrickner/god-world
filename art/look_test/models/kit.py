"""Shared parts for god-world's buildings, made in Blender by script.

A building is a list of parts, each painted with one palette colour. Pieces are made
straight, and then one function bends the whole building. So the same kit makes the
crooked early homes and the neat later ones.
"""

import json
import math
import random
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector, noise


def smoothstep(low: float, high: float, value: float) -> float:
    t = min(max((value - low) / (high - low), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


PALETTE = json.loads((Path(__file__).parent.parent / "palette.json").read_text(encoding="utf-8"))
SUFFIXES = ("", "dark", "light", "deep", "warm", "straw")
PAINT_COUNT = len(PALETTE["order"]) * len(SUFFIXES)
# A column is this share of a UV, for good: with more paints the UV just goes past 1. So a new
# paint never moves the old ones in models that are already built.
COLUMNS = 180
# Paints that each villager has a colour of their own for, and what they look like without
# one. Which of them a face has is written in its UV too, so the game picks the colour for
# each person and all of them still share one mesh.
OWN = {
    "own_skin": "skin_2",
    "own_hair": "hair_2",
    "own_top": "clothes_cool",
    "own_legs": "timber",
    "own_accent": "clothes_warm",
}
LODS = 3
# Up close, a rounded piece with fewer triangles than this is never thinned out.
SOFT = (80, 20)


def paint_index(paint: str) -> int:
    """Where a paint sits in the palette texture. The order in palette.json only ever grows."""
    name, _, suffix = paint.partition("-")
    slot = list(OWN).index(name) + 1 if name in OWN else 0
    place = PALETTE["order"].index(OWN.get(name, name)) * len(SUFFIXES) + SUFFIXES.index(suffix)
    return slot * PAINT_COUNT + place


class Building:
    """Collects pieces in named parts, then bends and exports them, with levels of detail.

    The file holds one empty root with the model's name. Under it is a mesh for each part
    and level, like `walls_lod0`, and an empty node for each marked spot, like `door`.
    """

    def __init__(self, name: str, seed: int = 1, part: str = "body"):
        self.name = name
        self.random = random.Random(seed)
        # One building to a file.
        for old in list(bpy.data.objects):
            bpy.data.objects.remove(old)
        self.now = part
        self.pieces = []
        self.spots = []
        # For things that move: each bone's joint and the bone it hangs on. What's added
        # follows the bone in `bone`, or bends between two: (lower, upper, from z, to z),
        # or a function says for each point: (lower, upper, how much the upper one).
        self.bones = {}
        self.bone = None
        # While this is on, what\'s made is never thinned out: thin legs would vanish from afar.
        self.keep = False
        self.spot_bones = {}
        # Nothing lower than this gets snow on it, because the roof keeps it dry.
        self.dry = -9.0
        # The parts that are still water: each has a tone that says how far it is from its edge.
        self.ponds = set()
        self.own = ""  # a material that all of it has, with a shader of its own

    def part(self, name: str) -> None:
        """What's added from here on belongs to this stage or state."""
        self.now = name

    def spot(self, name: str, at, turn: float = 0.0) -> None:
        """Marks a place: a door, smoke, a light, a seat. Its front is -y, turned by `turn` degrees.

        A second spot of the same kind gets a number: `light`, `light_2`.
        """
        same = sum(1 for spot in self.spots if spot[0].split("_")[0] == name.split("_")[0] and name in spot[0])
        self.spots.append((f"{name}_{same + 1}" if same else name, Vector(at), turn))
        self.spot_bones[self.spots[-1][0]] = self.bone

    def add(
        self,
        part,
        paint: str,
        place: Matrix | None = None,
        puff=None,
        tone=None,
        closed=True,
        lods=None,
        within=(0, 1, 2),
        leafy=False,
    ) -> None:
        """Adds a piece. It gets a tone of its own, unless its vertices already have one. A face's
        `blush` and `smile` are written on the vertices too: mark_bevels() says what they do.

        `puff` is the middle of a leafy crown: its leaves are lit as one soft ball. A piece
        that isn't `closed` must already face the right way. `lods` are the levels it's in.
        Without them, small pieces are left out of the far levels, and
        `within` says which levels it may be in at all. `leafy` is for the crown of a tree or a
        bush: the shader paints small leaves on it, of both leaf colours.
        """
        paint_index(paint)
        if place is not None:
            part.transform(place)
        if closed:
            bmesh.ops.recalc_face_normals(part, faces=part.faces)
            if part.calc_volume(signed=True) < 0:
                bmesh.ops.reverse_faces(part, faces=part.faces)
        tones = part.verts.layers.float.get("tone")
        own = self.random.random() if tone is None else tone
        blush, smile = (part.verts.layers.float.get(name) for name in ("blush", "smile"))
        part.verts.index_update()
        self.pieces.append(
            {
                "part": self.now,
                "paint": paint,
                "verts": [(vert.co.copy(), vert[tones] if tones else own) for vert in part.verts],
                "blush": [vert[blush] for vert in part.verts] if blush else None,
                "smile": [vert[smile] for vert in part.verts] if smile else None,
                "faces": [[vert.index for vert in face.verts] for face in part.faces],
                "boxy": 1.0 if part.verts.layers.float.get("boxy") else 0.0,
                "puff": puff or Vector(),
                "leafy": 1.0 if leafy else 0.0,
                "lods": lods,
                "kept": self.keep,
                "within": within,
                "bones": self.follow([vert.co for vert in part.verts]),
            }
        )
        part.free()

    def follow(self, points: list) -> list | None:
        """For each point the bones it follows, by number, and how much it follows each."""
        if self.bone is None:
            return None
        order = list(self.bones)
        if callable(self.bone):
            return [{order.index(name): share for name, share in self.bone(at).items()} for at in points]
        if isinstance(self.bone, str):
            return [{order.index(self.bone): 1.0}] * len(points)
        lower, upper, start_, end = self.bone
        shares = [smoothstep(start_, end, at.z) for at in points]
        return [{order.index(lower): 1.0 - share, order.index(upper): share} for share in shares]

    def block(
        self,
        paint: str,
        size: tuple[float, float, float],
        at: tuple[float, float, float],
        turn: tuple[float, float, float] = (0.0, 0.0, 0.0),
        bevel: float = 0.05,
        taper: float = 1.0,
        lods=None,
    ) -> None:
        """A rounded block. `at` is the middle of its foot, `turn` is in degrees."""
        x, y, z = (math.radians(angle) for angle in turn)
        spin = Matrix.Rotation(z, 4, "Z") @ Matrix.Rotation(y, 4, "Y") @ Matrix.Rotation(x, 4, "X")
        self.box(paint, size, Matrix.Translation(at) @ spin, bevel, taper, lods)

    def beam(
        self,
        paint: str,
        start: tuple[float, float, float],
        end: tuple[float, float, float],
        thick: float,
        bevel: float = 0.045,
        lods=None,
    ) -> None:
        """A square timber from one point to another."""
        a, b = Vector(start), Vector(end)
        turn = (b - a).to_track_quat("Z", "Y").to_matrix().to_4x4()
        self.box(paint, (thick, thick, (b - a).length), Matrix.Translation(a) @ turn, bevel, 1.0, lods)

    def box(self, paint: str, size, place: Matrix, bevel: float = 0.05, taper: float = 1.0, lods=None) -> None:
        """A rounded block up close, and a plain one of the same size from afar."""
        tone = self.random.random()
        far = tuple(level for level in (lods or (0, 1, 2)) if level > 0)
        if lods is None or 0 in lods:
            self.add(
                rounded(size, bevel, taper), paint, place.copy(), tone=tone, lods=(0,) if lods else None, within=(0,)
            )
        if far:
            plain = rounded(size, 0.0, taper)
            self.add(plain, paint, place.copy(), tone=tone, lods=far if lods else None, within=far)

    def near_only(self) -> None:
        """Keeps what's made so far out of the far level, for a model with a simple shape there."""
        for piece in self.pieces:
            piece["within"] = tuple(level for level in piece["within"] if level < 2)
            if piece["lods"]:
                piece["lods"] = tuple(level for level in piece["lods"] if level < 2) or (0,)

    def finish(
        self, folder: str, bend=None, budget=(3000, 900, 250), drop=(0.03, 0.10), levels=LODS, soft_from=SOFT
    ) -> None:
        """Exports the .glb. `bend` moves every point first. `budget` is the most triangles at
        each level, for the whole model or, in a dict, for each part. `drop` is how small a piece
        may be there, as a share of the whole model. Rounded pieces with fewer triangles than
        `soft_from` are never thinned out up close."""
        bend = bend or (lambda at: at)
        for piece in self.pieces:
            piece["verts"] = [(bend(at), tone) for at, tone in piece["verts"]]
            piece["size"] = spread(at for at, _ in piece["verts"])
        whole = spread(at for piece in self.pieces for at, _ in piece["verts"])
        root = self.skeleton() if self.bones else bpy.data.objects.new(self.name, None)
        if not self.bones:
            bpy.context.scene.collection.objects.link(root)
        parts = list(dict.fromkeys(piece["part"] for piece in self.pieces))
        groups = [([part], budget[part]) for part in parts] if isinstance(budget, dict) else [(parts, budget)]
        counts = [
            sum(self.level_of(root, level, own, most[level], drop, whole, soft_from) for own, most in groups)
            for level in range(levels)
        ]
        for name, at, turn in self.spots:
            mark = bpy.data.objects.new(name, None)
            bpy.context.scene.collection.objects.link(mark)
            mark.parent = root
            place = Matrix.Translation(bend(at)) @ Matrix.Rotation(math.radians(turn), 4, "Z")
            if self.spot_bones.get(name):
                mark.parent_type, mark.parent_bone = "BONE", self.spot_bones[name]
                bpy.context.view_layer.update()
            mark.matrix_world = place
        bpy.ops.export_scene.gltf(
            filepath=f"{folder}/{self.name}.glb",
            export_format="GLB",
            export_yup=True,
            export_vertex_color="ACTIVE",
            export_animations=False,
        )
        print(f"MADE {self.name}: {counts} triangles, {[spot[0] for spot in self.spots]}")

    def skeleton(self):
        """The bones, all pointing up, so a turn means the same thing on every one."""
        data = bpy.data.armatures.new(self.name)
        root = bpy.data.objects.new(self.name, data)
        bpy.context.scene.collection.objects.link(root)
        bpy.context.view_layer.objects.active = root
        bpy.ops.object.mode_set(mode="EDIT")
        for name, (joint, parent) in self.bones.items():
            bone = data.edit_bones.new(name)
            bone.head, bone.tail = joint, Vector(joint) + Vector((0, 0, 0.1))
            bone.parent = data.edit_bones[parent] if parent else None
        bpy.ops.object.mode_set(mode="OBJECT")
        return root

    def level_of(self, root, level: int, parts: list, most: int, drop, whole: float, soft_from) -> int:
        """These parts at one level of detail, together under `most` triangles."""
        least = 0.0 if level == 0 else drop[level - 1] * whole
        chosen = [
            piece
            for piece in self.pieces
            if piece["part"] in parts
            and (level in piece["lods"] if piece["lods"] else level in piece["within"] and piece["size"] >= least)
        ]
        # Only soft shapes can be thinned out. A block or a plank would lose its corners,
        # and that shows until it's far away.
        weights = [sum(len(face) - 2 for face in piece["faces"]) for piece in chosen]
        smallest = 0 if level == 2 else soft_from[min(level, len(soft_from) - 1)]
        while True:
            for piece, weight in zip(chosen, weights, strict=True):
                piece["soft"] = (level == 2 and not piece["kept"]) or (
                    weight >= smallest and not piece["boxy"] and not piece["kept"]
                )
            soft = sum(w for piece, w in zip(chosen, weights, strict=True) if piece["soft"])
            hard = sum(weights) - soft
            # A very full model has to thin out smaller pieces too.
            if hard + 0.25 * soft <= most * 0.98 or smallest < 20:
                break
            smallest *= 0.8
        if hard + soft > most:
            print(f"NOTE {self.name} level {level}: {hard} in blocks and {soft} soft, for {most}")
        share = min(1.0, max((most * 0.98 - hard) / max(soft, 1), 0.08))
        count = 0
        for part in parts:
            own = [piece for piece in chosen if piece["part"] == part]
            if own:
                count += self.level(root, f"{part}_lod{level}", own, share)
        return count

    def level(self, root, name: str, pieces: list, share: float) -> int:
        """One part at one level of detail, its soft pieces thinned to a share of their triangles."""
        soft = [piece for piece in pieces if piece["soft"] and share < 1.0]
        data = self.mesh(name, [piece for piece in pieces if piece not in soft])
        if soft:
            round_ones = bpy.data.objects.new("soft", self.mesh("soft", soft))
            bpy.context.scene.collection.objects.link(round_ones)
            thin = round_ones.modifiers.new("thin", "DECIMATE")
            thin.ratio = share
            bpy.context.view_layer.objects.active = round_ones
            bpy.ops.object.modifier_apply(modifier=thin.name)
            both = bmesh.new()
            both.from_mesh(data)
            both.from_mesh(round_ones.data)
            both.to_mesh(data)
            both.free()
            bpy.data.objects.remove(round_ones)
        paint_faces(data, own="pond" if name.rsplit("_lod", 1)[0] in self.ponds else self.own)
        mark_bevels(data, self.dry)
        data.normals_split_custom_set(soft_normals(data))
        thing = bpy.data.objects.new(name, data)
        bpy.context.scene.collection.objects.link(thing)
        thing.parent = root
        if self.bones:
            self.bind(thing, root)
        data.calc_loop_triangles()
        return len(data.loop_triangles)

    def bind(self, thing, root) -> None:
        """Ties every point to its bones."""
        for name in self.bones:
            group = thing.vertex_groups.new(name=name)
            for i, share in enumerate(thing.data.attributes[f"bone_{name}"].data):
                if share.value > 0.004:
                    group.add([i], min(share.value, 1.0), "REPLACE")
        thing.modifiers.new("bones", "ARMATURE").object = root

    def mesh(self, name: str, pieces: list) -> bpy.types.Mesh:
        """The pieces as one mesh, each face numbered with its paint."""
        mesh = bmesh.new()
        layers = mesh.verts.layers
        tone, boxy = layers.float.new("tone"), layers.float.new("boxy")
        leafy = layers.float.new("leafy")
        blush, smile = layers.float.new("blush"), layers.float.new("smile")
        puff = layers.float_vector.new("puff")
        # One for each bone, so that thinning out blends how much, and never which.
        bones = [layers.float.new(f"bone_{name}") for name in self.bones]
        for piece in pieces:
            verts = []
            for i, (at, shade) in enumerate(piece["verts"]):
                vert = mesh.verts.new(at)
                vert[tone], vert[boxy], vert[puff] = shade, piece["boxy"], piece["puff"]
                vert[leafy] = piece["leafy"]
                vert[blush] = piece["blush"][i] if piece["blush"] else 0.0
                vert[smile] = piece["smile"][i] if piece["smile"] else 0.0
                for bone, share in (piece["bones"][i] if piece["bones"] else {}).items():
                    vert[bones[bone]] = share
                verts.append(vert)
            for face in piece["faces"]:
                copy = mesh.faces.new([verts[i] for i in face])
                copy.material_index = paint_index(piece["paint"])
                copy.smooth = True
        data = bpy.data.meshes.new(name)
        mesh.to_mesh(data)
        mesh.free()
        # So that no face loses the paint it's numbered with.
        for _ in range(PAINT_COUNT * (len(OWN) + 1)):
            data.materials.append(None)
        return data


def spread(points) -> float:
    """The longest way across a cloud of points, corner to corner."""
    points = list(points)
    low = Vector([min(point[axis] for point in points) for axis in range(3)])
    high = Vector([max(point[axis] for point in points) for axis in range(3)])
    return (high - low).length


def paint_faces(data: bpy.types.Mesh, own: str = "") -> None:
    """Writes each face's paint into its UV, as a place in the palette texture. Everything
    then shares one material, but for the crowns, whose second leaf can drop, and for a part with
    a material of its `own`."""
    uv = data.uv_layers.new(name="paint")
    falls = {paint_index(f"{leaf}-{end}".strip("-")) for leaf in ("second_leaf", "near_hills") for end in SUFFIXES}
    crown = [item.value > 0.5 for item in data.attributes["leafy"].data]
    leafy = False
    for face in data.polygons:
        index = face.material_index
        on_top = index in falls or crown[face.vertices[0]]
        for loop in face.loop_indices:
            slot, place = divmod(index, PAINT_COUNT)
            uv.data[loop].uv = ((place + 0.5) / COLUMNS, 0.5 - slot / 16)
        leafy = leafy or on_top
        face.material_index = 1 if on_top else 0
    kinds = [face.material_index for face in data.polygons]
    data.materials.clear()
    for name in (own,) if own else ("paint", "leaf") if leafy else ("paint",):
        data.materials.append(bpy.data.materials.get(name) or bpy.data.materials.new(name))
    data.polygons.foreach_set("material_index", kinds)


def soft_normals(data: bpy.types.Mesh) -> list[Vector]:
    """One for each corner of each face. Leaves face away from the middle of their crown. On
    blocks the big faces win, so they stay flat and a bevel of one or two steps still looks
    round, but a square corner stays sharp."""
    middles = [Vector(item.vector) for item in data.attributes["puff"].data]
    boxy = [item.value > 0.5 for item in data.attributes["boxy"].data]
    areas = flat_areas(data)
    around = [[] for _ in data.vertices]
    for face in data.polygons:
        for index in face.vertices:
            around[index].append(face.index)
    normals = []
    for face in data.polygons:
        for index in face.vertices:
            vert = data.vertices[index]
            normal = vert.normal.copy()
            if boxy[index]:
                normal = Vector()
                for other in around[index]:
                    if data.polygons[other].normal.dot(face.normal) > 0.5:
                        normal += data.polygons[other].normal * areas[other]
                normal.normalize()
            if middles[index].length_squared > 0:
                normal = normal.lerp((vert.co - middles[index]).normalized(), 0.62).normalized()
            normals.append(normal)
    return normals


def flat_areas(data: bpy.types.Mesh) -> list[float]:
    """For each face, the area of the whole flat surface it's part of. A wall is cut into
    pieces so it can bend, and a sliver of it must count as much as the wall does."""
    beside = {}
    for face in data.polygons:
        for edge in face.edge_keys:
            beside.setdefault(edge, []).append(face.index)
    areas = [0.0] * len(data.polygons)
    for start_face in data.polygons:
        if areas[start_face.index]:
            continue
        surface, todo = {start_face.index}, [start_face]
        while todo:
            face = todo.pop()
            for edge in face.edge_keys:
                for index in beside[edge]:
                    other = data.polygons[index]
                    if index not in surface and other.normal.dot(face.normal) > 0.985:
                        surface.add(index)
                        todo.append(other)
        whole = sum(data.polygons[index].area for index in surface)
        for index in surface:
            areas[index] = max(whole, 1e-9)
    return areas


def rounded(size: tuple[float, float, float], bevel: float, taper: float) -> bmesh.types.BMesh:
    """A box on z = 0 with rounded edges, cut into short pieces so it can bend."""
    part = bmesh.new()
    bmesh.ops.create_cube(part, size=1.0)
    for vert in part.verts:
        shrink = taper if vert.co.z > 0 else 1.0
        vert.co = Vector((vert.co.x * size[0] * shrink, vert.co.y * size[1] * shrink, (vert.co.z + 0.5) * size[2]))
    bevel = min(bevel, min(size) * 0.45)
    if bevel > 0:
        steps = 2 if min(size) >= 0.2 and max(size) > 0.9 and bevel >= 0.04 else 1
        bmesh.ops.bevel(
            part, geom=part.edges[:], offset=bevel, segments=steps, profile=0.5, affect="EDGES", clamp_overlap=True
        )
    slice_up(part, 0.75 if bevel > 0 else 1.3)
    part.verts.layers.float.new("boxy")
    return part


def slice_up(part: bmesh.types.BMesh, step: float) -> None:
    for axis in range(3):
        places = [vert.co[axis] for vert in part.verts]
        low, high = min(places), max(places)
        cuts = int((high - low) / step)
        for i in range(1, cuts + 1):
            normal = Vector((0.0, 0.0, 0.0))
            normal[axis] = 1.0
            point = normal * (low + (high - low) * i / (cuts + 1))
            geometry = part.verts[:] + part.edges[:] + part.faces[:]
            bmesh.ops.bisect_plane(part, geom=geometry, plane_co=point, plane_no=normal)


def extruded(outline: list[tuple[float, float]], depth: float, bevel: float, step=0.5) -> bmesh.types.BMesh:
    """An outline in x and z, pulled along y and rounded. Its middle is at y = 0. `step` is
    how long its pieces are, for bending."""
    part = bmesh.new()
    front = [part.verts.new((x, -depth / 2, z)) for x, z in outline]
    back = [part.verts.new((x, depth / 2, z)) for x, z in outline]
    part.faces.new(front)
    part.faces.new(reversed(back))
    for i in range(len(outline)):
        j = (i + 1) % len(outline)
        part.faces.new((front[j], front[i], back[i], back[j]))
    part.normal_update()
    sharp = [edge for edge in part.edges if edge.calc_face_angle(0.0) > 0.5]
    if bevel > 0:
        steps = 2 if bevel >= 0.08 else 1
        bmesh.ops.bevel(part, geom=sharp, offset=bevel, segments=steps, profile=0.5, affect="EDGES", clamp_overlap=True)
    slice_up(part, step)
    part.verts.layers.float.new("boxy")
    return part


def turned(profile: list[tuple[float, float]], sides: int = 16) -> bmesh.types.BMesh:
    """A round shape, from its radius at each height. Both ends are closed."""
    part = bmesh.new()
    rings = []
    for radius, z in profile:
        angles = [math.tau * i / sides for i in range(sides)]
        rings.append([part.verts.new((radius * math.cos(a), radius * math.sin(a), z)) for a in angles])
    for a, b in zip(rings, rings[1:], strict=False):
        for i in range(sides):
            j = (i + 1) % sides
            part.faces.new((a[i], a[j], b[j], b[i]))
    part.faces.new(reversed(rings[0]))
    part.faces.new(rings[-1])
    return part


def tube(points: list[Vector], radii: list[float], sides: int = 8) -> bmesh.types.BMesh:
    """A round limb along a line of points, for branches, arms and rope."""
    part = bmesh.new()
    rings = []
    side = None
    for i, point in enumerate(points):
        ahead = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
        if side is None:
            side = ahead.orthogonal().normalized()
        side = (side - ahead * side.dot(ahead)).normalized()
        up = ahead.cross(side)
        ring = []
        for k in range(sides):
            angle = math.tau * k / sides
            ring.append(part.verts.new(point + (side * math.cos(angle) + up * math.sin(angle)) * radii[i]))
        rings.append(ring)
    for a, b in zip(rings, rings[1:], strict=False):
        for k in range(sides):
            j = (k + 1) % sides
            part.faces.new((a[k], a[j], b[j], b[k]))
    part.faces.new(reversed(rings[0]))
    part.faces.new(rings[-1])
    return part


def blob(radius: float, squash: float = 1.0, lumps: float = 0.12, detail: int = 2, seed: float = 0.0):
    """A lumpy ball: leaf clumps, moss, bread, smoke."""
    part = bmesh.new()
    bmesh.ops.create_icosphere(part, subdivisions=detail, radius=1.0)
    for vert in part.verts:
        shift = noise.noise(vert.co * 1.7 + Vector((seed, seed * 0.7, -seed)))
        vert.co *= radius * (1.0 + shift * lumps * 2.0)
        vert.co.z *= squash
    return part


def arch(width: float, height: float, rise: float, steps: int = 10) -> list[tuple[float, float]]:
    """A door's outline: straight sides and a low round top."""
    half = width / 2
    points = [(-half, 0.0), (half, 0.0)]
    for i in range(steps + 1):
        angle = math.pi * i / steps
        points.append((half * math.cos(angle), height - rise + rise * math.sin(angle)))
    return points


class Straw:
    """Bundles of straw in a few tones, gathered into one part for each paint."""

    PAINTS = ("roof", "roof", "roof-straw", "roof-dark")

    def __init__(self, draw: random.Random, paints=PAINTS, blunt: float = 0.86):
        """`blunt` is how wide a bundle still is at its cut end. Wide ones look like tiles
        from afar, so the simple level has pointed ones."""
        self.draw = draw
        self.paints = paints
        self.blunt = blunt
        self.parts = {}

    def bundle(self, root: Vector, tip: Vector, out: Vector, width: float, thick: float, paint="", under=False) -> None:
        """One bundle, lying from root to tip with a ragged cut end. `out` is away from the roof."""
        draw = self.draw
        paint = paint or draw.choice(self.paints)
        if paint not in self.parts:
            self.parts[paint] = bmesh.new()
            self.parts[paint].verts.layers.float.new("tone")
        part = self.parts[paint]
        tone = part.verts.layers.float["tone"]
        shade = draw.uniform(0.1, 0.95)
        along = (tip - root).normalized()
        across = along.cross(out).normalized()
        out = across.cross(along)
        rows = []
        for t, wide, high in ((0.0, 0.85, 0.7), (0.80, 1.08, 1.0), (1.0, self.blunt, 0.62)):
            row = []
            for u, up in ((-1.0, 0.05), (-0.42, 0.9), (0.38, 1.0), (1.0, 0.05)):
                at = root.lerp(tip, t) + across * (u * wide * width / 2) + out * (up * high * thick)
                if t == 1.0:
                    at += along * draw.uniform(-0.055, 0.055)
                vert = part.verts.new(at)
                vert[tone] = min(max(shade + (0.12 if abs(u) < 1 else -0.35), 0.0), 1.0)
                row.append(vert)
            rows.append(row)
        under = []
        for k, u in enumerate((-0.8, -0.35, 0.35, 0.8)):
            vert = part.verts.new(rows[2][k].co - along * 0.05 - out * thick * (0.55 if 0 < k < 3 else 0.05))
            vert.co += across * u * -0.01
            vert[tone] = 0.0
            under.append(vert)
        rows.append(under)
        for a, b in zip(rows, rows[1:], strict=False):
            for k in range(3):
                part.faces.new((a[k], a[k + 1], b[k + 1], b[k]))
        if under:
            # Only at the gables can you see one from below.
            part.faces.new((rows[0][0], rows[1][0], rows[1][3], rows[0][3]))
            part.faces.new((rows[1][0], rows[3][0], rows[3][3], rows[1][3]))

    def add_to(self, building: Building, lods=None) -> None:
        for paint, part in self.parts.items():
            building.add(part, paint, closed=False, lods=lods)


def ragged(draw: random.Random, wide: float, tall: float, count: int, rough: float) -> list[tuple[float, float]]:
    """An uneven round outline, for patches and holes."""
    points = []
    for i in range(count):
        angle = math.tau * i / count
        far = 1.0 + draw.uniform(-rough, rough)
        points.append((wide * far * math.cos(angle), tall * far * math.sin(angle)))
    return points


def layered(outline: list[tuple[float, float]], steps: list[tuple[float, float]], fill: bool) -> bmesh.types.BMesh:
    """An outline in x and z facing -y, repeated at each (scale, height) step, and filled or left as a rim."""
    part = bmesh.new()
    rings = [[part.verts.new((x * size, -high, z * size)) for x, z in outline] for size, high in steps]
    count = len(outline)
    for a, b in zip(rings, rings[1:], strict=False):
        for i in range(count):
            j = (i + 1) % count
            part.faces.new((a[i], a[j], b[j], b[i]))
    if fill:
        middle = part.verts.new((0.0, -steps[-1][1], 0.0))
        for i in range(count):
            part.faces.new((rings[-1][i], rings[-1][(i + 1) % count], middle))
    return part


# As in painted.gdshaderinc.
SMILE = 0.008


def mark_bevels(data: bpy.types.Mesh, dry: float = -9.0) -> None:
    """Vertex colours: red is 1 on flat parts and 0 on rounded edges, green is the tone, and
    alpha is 0 where a roof keeps the snow off. On a person alpha is 0 where the cheeks blush, and
    blue says how thick the mouth is, in SMILE metres."""
    bulge = [0.0] * len(data.vertices)
    count = [0] * len(data.vertices)
    for edge in data.edges:
        a, b = (data.vertices[i] for i in edge.vertices)
        along = (a.co - b.co).normalized()
        bulge[a.index] += max(along.dot(a.normal), 0.0)
        bulge[b.index] += max(-along.dot(b.normal), 0.0)
        count[a.index] += 1
        count[b.index] += 1
    tones, blush, smile = (data.attributes[name].data for name in ("tone", "blush", "smile"))
    colours = data.color_attributes.new("wear", "FLOAT_COLOR", "POINT")
    for i, item in enumerate(colours.data):
        flat = 1.0 - smoothstep(0.06, 0.22, bulge[i] / max(count[i], 1))
        lit = 1.0 - blush[i].value if data.vertices[i].co.z >= dry else 0.0
        item.color = (flat, tones[i].value, smile[i].value / SMILE, lit)
    data.color_attributes.active_color = colours


def start() -> str:
    """An empty Blender file, and the folder to write to: the first argument after `--`."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    return sys.argv[sys.argv.index("--") + 1]
