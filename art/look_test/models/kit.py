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

    def add(self, part, paint: str, place: Matrix | None = None, puff=None, tone=None) -> None:
        """Adds a part. It gets a tone of its own, unless its vertices already have one.

        `puff` is the middle of a leafy crown: its leaves are lit as one soft ball.
        """
        if paint not in self.paints:
            self.paints.append(paint)
        slot = self.paints.index(paint)
        if place is not None:
            part.transform(place)
        bmesh.ops.recalc_face_normals(part, faces=part.faces)
        if part.calc_volume(signed=True) < 0:
            bmesh.ops.reverse_faces(part, faces=part.faces)
        tones = part.verts.layers.float.get("tone")
        own = self.random.random() if tone is None else tone
        copies = {}
        for vert in part.verts:
            copies[vert] = self.mesh.verts.new(vert.co)
            copies[vert][self.tone] = vert[tones] if tones else own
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
        """Exports the .glb and its .blend. `bend` moves every point first."""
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
        middles = [Vector(item.vector) for item in data.attributes["puff"].data]
        if any(middle.length_squared > 0 for middle in middles):
            normals = []
            for vert, middle in zip(data.vertices, middles, strict=True):
                normal = vert.normal.copy()
                if middle.length_squared > 0:
                    normal = normal.lerp((vert.co - middle).normalized(), 0.62).normalized()
                normals.append(normal)
            data.normals_split_custom_set_from_vertices(normals)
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
        bpy.ops.wm.save_as_mainfile(filepath=f"{folder}/{self.name}.blend", compress=True)
        data.calc_loop_triangles()
        print(f"MADE {self.name}: {len(data.loop_triangles)} triangles, {len(self.paints)} colours")


def rounded(size: tuple[float, float, float], bevel: float, taper: float) -> bmesh.types.BMesh:
    """A box on z = 0 with rounded edges, cut into short pieces so it can bend."""
    part = bmesh.new()
    bmesh.ops.create_cube(part, size=1.0)
    for vert in part.verts:
        shrink = taper if vert.co.z > 0 else 1.0
        vert.co = Vector((vert.co.x * size[0] * shrink, vert.co.y * size[1] * shrink, (vert.co.z + 0.5) * size[2]))
    bevel = min(bevel, min(size) * 0.45)
    bmesh.ops.bevel(part, geom=part.edges[:], offset=bevel, segments=3, profile=0.5, affect="EDGES", clamp_overlap=True)
    slice_up(part, 0.45)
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
    bmesh.ops.bevel(part, geom=sharp, offset=bevel, segments=3, profile=0.5, affect="EDGES", clamp_overlap=True)
    slice_up(part, 0.45)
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


def thatch(
    draw: random.Random, side: int, start: float, end: float, lift: float, ridge: float, length: float
) -> bmesh.types.BMesh:
    """One thick layer of thatch on one side of a 45 degree roof.

    `start` and `end` are distances down the slope from the ridge. The lower edge is
    ragged, in clumps the width of a bundle of straw.
    """
    clumps = []
    place = -length / 2
    while place < length / 2 + 0.4:
        clumps.append((place, draw.uniform(-0.08, 0.10), draw.uniform(-0.025, 0.035), draw.random()))
        place += draw.uniform(0.16, 0.34)

    def bundle(y: float) -> tuple[float, float, float]:
        """How far the edge hangs, how thick the straw is and its tone, at a place along the roof."""
        for (a, hang_a, fat_a, tone_a), (b, *_) in zip(clumps, clumps[1:], strict=False):
            if a <= y <= b:
                bulge = max(math.sin(math.pi * (y - a) / (b - a)), 0.0) ** 0.5
                return hang_a + 0.07 * bulge, fat_a + 0.075 * bulge - 0.03, tone_a
        return 0.0, 0.0, 0.5

    across = int(length / 0.05)
    part = bmesh.new()
    tone = part.verts.layers.float.new("tone")
    rows = []
    for i in range(across + 1):
        y = -length / 2 + length * i / across
        hang, fat, shade = bundle(y)
        # Single straws, longer and shorter than their neighbours.
        hang += draw.uniform(-0.028, 0.028)
        # The layer thins and pulls in at the gable ends, so they're round.
        edge = min(1.0, (length / 2 - abs(y)) / 0.22)
        plump = math.sqrt(max(1.0 - (1.0 - edge) ** 2, 0.0)) * 0.8 + 0.2
        low = end + hang - (1.0 - plump) * 0.12
        thick = (0.24 + fat) * plump
        profile = [
            (start, 0.02),
            (start, 0.10 * plump),
            (start + (low - start) * 0.35, thick * 0.72),
            (start + (low - start) * 0.7, thick * 0.94),
            (low - 0.10, thick),
            (low - 0.03, thick * 0.86),
            (low, thick * 0.55),
            (low - 0.02, thick * 0.2),
            (low - 0.09, 0.0),
        ]
        slope = math.sqrt(0.5)
        row = []
        for down, up in profile:
            up += lift
            out = max((down + up) * slope, 0.0)
            vert = part.verts.new((side * out, y, ridge - down * slope + up * slope))
            vert[tone] = shade
            row.append(vert)
        rows.append(row)
    for a, b in zip(rows, rows[1:], strict=False):
        for i in range(len(a)):
            j = (i + 1) % len(a)
            part.faces.new((a[i], a[j], b[j], b[i]))
    part.faces.new(rows[0])
    part.faces.new(reversed(rows[-1]))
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
