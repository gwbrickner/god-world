"""Shared parts for god-world's buildings, made in Blender by script.

A building is a list of parts, each painted with one palette colour. Parts are made
straight, and then one function bends the whole building. So the same kit makes the
crooked early homes and the neat later ones.
"""

import math
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector, noise


def smoothstep(low: float, high: float, value: float) -> float:
    t = min(max((value - low) / (high - low), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


class Building:
    """Collects parts, then joins, bends and exports them as one mesh."""

    def __init__(self, name: str, seed: int = 1):
        self.name = name
        self.random = random.Random(seed)
        # One building to a file.
        for old in list(bpy.data.objects):
            bpy.data.objects.remove(old)
        self.mesh = bmesh.new()
        self.paints: list[str] = []
        self.tone = self.mesh.verts.layers.float.new("tone")
        self.puff = self.mesh.verts.layers.float_vector.new("puff")
        self.boxy = self.mesh.verts.layers.float.new("boxy")

    def add(self, part, paint: str, place: Matrix | None = None, puff=None, tone=None, closed=True) -> None:
        """Adds a part. It gets a tone of its own, unless its vertices already have one.

        `puff` is the middle of a leafy crown: its leaves are lit as one soft ball. A part
        that isn't `closed` must already face the right way.
        """
        if paint not in self.paints:
            self.paints.append(paint)
        slot = self.paints.index(paint)
        if place is not None:
            part.transform(place)
        if closed:
            bmesh.ops.recalc_face_normals(part, faces=part.faces)
            if part.calc_volume(signed=True) < 0:
                bmesh.ops.reverse_faces(part, faces=part.faces)
        tones = part.verts.layers.float.get("tone")
        boxy = part.verts.layers.float.get("boxy")
        own = self.random.random() if tone is None else tone
        copies = {}
        for vert in part.verts:
            copies[vert] = self.mesh.verts.new(vert.co)
            copies[vert][self.tone] = vert[tones] if tones else own
            copies[vert][self.boxy] = 1.0 if boxy else 0.0
            if puff:
                copies[vert][self.puff] = puff
        for face in part.faces:
            copy = self.mesh.faces.new([copies[vert] for vert in face.verts])
            copy.material_index = slot
            copy.smooth = True
        part.free()

    def block(
        self,
        paint: str,
        size: tuple[float, float, float],
        at: tuple[float, float, float],
        turn: tuple[float, float, float] = (0.0, 0.0, 0.0),
        bevel: float = 0.05,
        taper: float = 1.0,
    ) -> None:
        """A rounded block. `at` is the middle of its foot, `turn` is in degrees."""
        part = rounded(size, bevel, taper)
        x, y, z = (math.radians(angle) for angle in turn)
        spin = Matrix.Rotation(z, 4, "Z") @ Matrix.Rotation(y, 4, "Y") @ Matrix.Rotation(x, 4, "X")
        self.add(part, paint, Matrix.Translation(at) @ spin)

    def beam(
        self,
        paint: str,
        start: tuple[float, float, float],
        end: tuple[float, float, float],
        thick: float,
        bevel: float = 0.045,
    ) -> None:
        """A square timber from one point to another."""
        a, b = Vector(start), Vector(end)
        part = rounded((thick, thick, (b - a).length), bevel, 1.0)
        self.add(part, paint, Matrix.Translation(a) @ (b - a).to_track_quat("Z", "Y").to_matrix().to_4x4())

    def finish(self, folder: str, bend=None) -> None:
        """Exports the .glb. `bend` moves every point first."""
        if bend:
            for vert in self.mesh.verts:
                vert.co = bend(vert.co.copy())
        self.mesh.normal_update()
        data = bpy.data.meshes.new(self.name)
        self.mesh.to_mesh(data)
        self.mesh.free()
        for paint in self.paints:
            data.materials.append(bpy.data.materials.get(paint) or bpy.data.materials.new(paint))
        mark_bevels(data)
        data.normals_split_custom_set_from_vertices(soft_normals(data))
        thing = bpy.data.objects.new(self.name, data)
        bpy.context.scene.collection.objects.link(thing)
        bpy.context.view_layer.objects.active = thing
        bpy.ops.export_scene.gltf(
            filepath=f"{folder}/{self.name}.glb",
            export_format="GLB",
            export_yup=True,
            export_vertex_color="ACTIVE",
            export_animations=False,
        )
        data.calc_loop_triangles()
        print(f"MADE {self.name}: {len(data.loop_triangles)} triangles, {len(self.paints)} colours")


def soft_normals(data: bpy.types.Mesh) -> list[Vector]:
    """Leaves face away from the middle of their crown. On blocks the big faces win, so
    they stay flat and a bevel of one or two steps still looks round."""
    middles = [Vector(item.vector) for item in data.attributes["puff"].data]
    boxy = [item.value > 0.5 for item in data.attributes["boxy"].data]
    heavy = [Vector() for _ in data.vertices]
    for face in data.polygons:
        for index in face.vertices:
            heavy[index] += face.normal * face.area
    normals = []
    for vert, middle, box in zip(data.vertices, middles, boxy, strict=True):
        normal = heavy[vert.index].normalized() if box else vert.normal.copy()
        if middle.length_squared > 0:
            normal = normal.lerp((vert.co - middle).normalized(), 0.62).normalized()
        normals.append(normal)
    return normals


def rounded(size: tuple[float, float, float], bevel: float, taper: float) -> bmesh.types.BMesh:
    """A box on z = 0 with rounded edges, cut into short pieces so it can bend."""
    part = bmesh.new()
    bmesh.ops.create_cube(part, size=1.0)
    for vert in part.verts:
        shrink = taper if vert.co.z > 0 else 1.0
        vert.co = Vector((vert.co.x * size[0] * shrink, vert.co.y * size[1] * shrink, (vert.co.z + 0.5) * size[2]))
    bevel = min(bevel, min(size) * 0.45)
    steps = 2 if min(size) >= 0.2 and bevel >= 0.04 else 1
    bmesh.ops.bevel(
        part, geom=part.edges[:], offset=bevel, segments=steps, profile=0.5, affect="EDGES", clamp_overlap=True
    )
    slice_up(part, 0.6)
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


def extruded(outline: list[tuple[float, float]], depth: float, bevel: float) -> bmesh.types.BMesh:
    """An outline in x and z, pulled along y and rounded. Its middle is at y = 0."""
    part = bmesh.new()
    front = [part.verts.new((x, -depth / 2, z)) for x, z in outline]
    back = [part.verts.new((x, depth / 2, z)) for x, z in outline]
    part.faces.new(front)
    part.faces.new(reversed(back))
    for i in range(len(outline)):
        j = (i + 1) % len(outline)
        part.faces.new((front[j], front[i], back[i], back[j]))
    sharp = [edge for edge in part.edges if edge.calc_face_angle(0.0) > 0.5]
    steps = 2 if bevel >= 0.04 else 1
    bmesh.ops.bevel(part, geom=sharp, offset=bevel, segments=steps, profile=0.5, affect="EDGES", clamp_overlap=True)
    slice_up(part, 0.5)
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

    def __init__(self, draw: random.Random):
        self.draw = draw
        self.parts = {}

    def bundle(self, root: Vector, tip: Vector, out: Vector, width: float, thick: float, paint="", under=False) -> None:
        """One bundle, lying from root to tip with a ragged cut end. `out` is away from the roof."""
        draw = self.draw
        paint = paint or draw.choice(self.PAINTS)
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
        for t, wide, high in ((0.0, 0.85, 0.7), (0.80, 1.08, 1.0), (1.0, 0.86, 0.62)):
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

    def add_to(self, building: Building) -> None:
        for paint, part in self.parts.items():
            building.add(part, paint, closed=False)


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


def mark_bevels(data: bpy.types.Mesh) -> None:
    """Vertex colours: red is 1 on flat parts and 0 on rounded edges, green is the tone."""
    bulge = [0.0] * len(data.vertices)
    count = [0] * len(data.vertices)
    for edge in data.edges:
        a, b = (data.vertices[i] for i in edge.vertices)
        along = (a.co - b.co).normalized()
        bulge[a.index] += max(along.dot(a.normal), 0.0)
        bulge[b.index] += max(-along.dot(b.normal), 0.0)
        count[a.index] += 1
        count[b.index] += 1
    tones = data.attributes["tone"].data
    colours = data.color_attributes.new("wear", "FLOAT_COLOR", "POINT")
    for i, item in enumerate(colours.data):
        flat = 1.0 - smoothstep(0.06, 0.22, bulge[i] / max(count[i], 1))
        item.color = (flat, tones[i].value, 0.0, 1.0)
    data.color_attributes.active_color = colours


def start() -> str:
    """An empty Blender file, and the folder to write to: the first argument after `--`."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    return sys.argv[sys.argv.index("--") + 1]
