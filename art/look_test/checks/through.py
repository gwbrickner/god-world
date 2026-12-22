"""What goes through what while villagers move: hands and tools in bodies and clothes, and
anything in the ground.

    godot --headless --path art/look_test -s res://checks/through.gd -- bones.json
    blender --background --factory-startup --python checks/through.py -- bones.json [bodies]

It bends the real models with the bones that through.gd wrote down, and lists every movement
where something is more than 2 centimetres deep. That takes a few seconds for each body. It's a
help for making movements, not a test: a seed bag on a hip is always a little in the coat.
"""

import json
import struct
import sys
from pathlib import Path

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

FOLDER = Path(__file__).parent.parent
KINDS = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
SIZES = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
# What a hand or a tool may not go through. The arms themselves don't count.
SOLID = ("body", "tunic", "dress", "robe", "apron", "vest", "leather", "beard", "hair_long", "hood", "straw_hat")
SOLID += ("brim_hat", "fur_hat", "cape", "fur", "scarf")
ARMS = ("arm_", "fore_", "wrist_")
DEEP = 0.02
WAYS = (Vector((0.31, 0.17, 0.93)), Vector((-0.7, 0.4, 0.59)))


class Body:
    """A villager's model, up close: for each part its points, bones, weights and faces."""

    def __init__(self, path: Path, bones: list[str]):
        data = path.read_bytes()
        length = struct.unpack("<I", data[12:16])[0]
        self.gltf = json.loads(data[20 : 20 + length])
        self.blob = data[28 + length :]
        joints = [self.gltf["nodes"][joint]["name"] for joint in self.gltf["skins"][0]["joints"]]
        self.order = [bones.index(name) for name in joints]
        self.parts = {}
        for node in self.gltf["nodes"]:
            if "mesh" in node and node["name"].endswith("_lod0"):
                self.parts[node["name"][:-5]] = self._part(node["mesh"])
        self.leads = {
            name: np.array([joints[j] for j in which[np.arange(len(which)), much.argmax(1)]])
            for name, (_, which, much, _) in self.parts.items()
        }

    def _part(self, mesh: int) -> tuple:
        found = ([], [], [], [])
        start = 0
        for piece in self.gltf["meshes"][mesh]["primitives"]:
            has = piece["attributes"]
            found[0].append(self._numbers(has["POSITION"]))
            found[1].append(self._numbers(has["JOINTS_0"]).astype(int))
            found[2].append(self._numbers(has["WEIGHTS_0"]).astype(float))
            found[3].append(self._numbers(piece["indices"]).astype(int).reshape(-1, 3) + start)
            start += len(found[0][-1])
        return tuple(np.concatenate(numbers) for numbers in found)

    def _numbers(self, index: int) -> np.ndarray:
        accessor = self.gltf["accessors"][index]
        view = self.gltf["bufferViews"][accessor["bufferView"]]
        kind = np.dtype(KINDS[accessor["componentType"]])
        wide = SIZES[accessor["type"]]
        start = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
        assert view.get("byteStride", kind.itemsize * wide) == kind.itemsize * wide
        numbers = np.frombuffer(self.blob, kind, accessor["count"] * wide, start).reshape(-1, wide)
        return numbers / np.iinfo(kind).max if accessor.get("normalized") else numbers

    def bent(self, part: str, bones: np.ndarray) -> np.ndarray:
        points, which, much, _ = self.parts[part]
        turns = bones[self.order][which]
        return np.einsum("ij,ijkl,il->ik", much, turns, np.c_[points, np.ones(len(points))])[:, :3]


def matrices(numbers: list[float]) -> np.ndarray:
    rows = np.array(numbers).reshape(-1, 4, 3)
    made = np.zeros((len(rows), 4, 4))
    made[:, 3, 3] = 1.0
    made[:, :3, :] = rows.transpose(0, 2, 1)
    return made


def depth(tree: BVHTree, at: Vector) -> float:
    """How deep a point is inside a closed shape, or 0. Rays in two ways have to agree."""
    near, normal, _, far = tree.find_nearest(at)
    if near is None or (at - near).dot(normal) >= 0:
        return 0.0
    for way in WAYS:
        start, layers = at, 0
        for _ in range(40):
            hit, facing, _, _ = tree.ray_cast(start, way)
            if hit is None:
                break
            layers += 1 if facing.dot(way) > 0 else -1
            start = hit + way * 1e-4
        if layers <= 0:
            return 0.0
    return far


def deepest(points: np.ndarray, solid: np.ndarray, faces: np.ndarray) -> float:
    used = solid[np.unique(faces)]
    near = points[((points > used.min(0)) & (points < used.max(0))).all(1)]
    if not len(near):
        return 0.0
    tree = BVHTree.FromPolygons(solid.tolist(), faces.tolist())
    return max(depth(tree, Vector(at)) for at in near)


def check(name: str, known: dict, moves: dict) -> None:
    body = Body(FOLDER / "models" / f"{name}.glb", known["bones"])
    back = np.linalg.inv(matrices(known["rest"]))
    worst = {}

    def note(key: tuple, deep: float, when: float) -> None:
        if deep > worst.get(key, (DEEP, 0))[0]:
            worst[key] = (deep, when)

    for doing, moments in known["moves"].items():
        tool = moves.get(doing.split("@")[0], {}).get("with", "none")
        # Gestures are checked with the longest tool. Children only have toys.
        long = "toy" if "child" in name else "pick"
        tool = long if doing.endswith("@right") else tool
        for i, numbers in enumerate(moments):
            bones = matrices(numbers) @ back
            when = i / len(moments)
            if known.get("animal"):
                note((doing, "the body", "ground"), -body.bent("body", bones)[:, 1].min(), when)
                continue
            hands = [body.bent(part, bones)[np.char.startswith(body.leads[part], "wrist_")] for part in ("body",)]
            probes = {"a hand": np.concatenate(hands)}
            # Baskets hang on an arm, so they touch.
            if tool in body.parts and tool != "basket":
                probes[tool] = body.bent(tool, bones)
            for part in (part for part in SOLID if part in body.parts):
                own = ~np.array([lead.startswith(ARMS) for lead in body.leads[part]])
                faces = body.parts[part][3]
                faces = faces[own[faces].all(1)]
                for what, points in probes.items():
                    note((doing, what, part), deepest(points, body.bent(part, bones), faces), when)
            # Whoever sits on something has their feet below the seat.
            if doing not in ("sit", "eat"):
                note((doing, "the body", "ground"), -body.bent("body", bones)[:, 1].min(), when)
    for (doing, what, where), (deep, when) in sorted(worst.items(), key=lambda found: -found[1][0]):
        print(f"THROUGH {name}, {doing}: {what} is {deep * 100:.1f} cm in the {where} at {when:.2f}")
    print(f"THROUGH {name}: {len(worst)} places")


if __name__ == "__main__":
    given = sys.argv[sys.argv.index("--") + 1 :]
    # Animals are only checked against the ground.
    everyone = json.loads(Path(given[0]).read_text(encoding="utf-8"))
    movements = json.loads((FOLDER / "moves.json").read_text(encoding="utf-8"))
    for one in given[1:] or everyone:
        check(one, everyone[one], movements)
