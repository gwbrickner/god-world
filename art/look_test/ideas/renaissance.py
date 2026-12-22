"""A first idea of the next era's clothes: one person. Only for a picture.

blender --background --factory-startup --python ideas/renaissance.py -- <folder>

Not in the game. Its houses grew up into models/house_tiled.py and models/grand.py.
"""

import math
import sys
from pathlib import Path

from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent.parent / "models"))
import kit
import people


def adult(folder: str) -> None:
    """Somebody from that time, on today's body, so every movement fits."""
    who = kit.Building("adult", seed=9)
    who.bones = {name: (Vector(at), parent) for name, (at, parent) in people.BONES.items()}
    people.body(who)
    people.lids(who)
    # No rolled sleeves, boots with cuffs or scarf: those are today's.
    who.part("doublet")
    who.bone = people.cloth_bone

    def cut(z: float) -> float:
        return people.tunic_radius(max(z, 0.40)) + 0.012 + 0.030 * kit.smoothstep(0.44, 0.36, z)

    people.cloth(who, "own_top", cut, [0.352, 0.345, 0.36, 0.39, *people.UPPER[1:]], lambda angle, z: 0.0)
    for k in range(-1, 2):
        # Seams, and a row of buttons.
        line = [
            Vector((k * 0.062, -0.158 + abs(k) * 0.012, 0.44)),
            Vector((k * 0.066, -0.166 + abs(k) * 0.012, 0.54)),
            Vector((k * 0.045, -0.128, 0.64)),
        ]
        who.add(kit.tube(line, [0.007] * 3, 5), "own_accent" if k else "own_top-dark", lods=(0,))
    for i in range(5):
        z = 0.455 + i * 0.042
        y = -(people.tunic_radius(z) + 0.018) * people.FLAT
        who.add(kit.blob(0.012, 1.0, 0.0, 1), "lamplight", Matrix.Translation((0, y, z)), lods=(0,))
    who.bone = "spine"
    who.add(people.hoop(0.186, 0.428, 0.018, 1.0), "dark_wood")
    who.block("lamplight", (0.05, 0.02, 0.045), (0, -0.176, 0.405), bevel=0.008)
    who.part("breeches")
    for side, name in people.SIDES.items():
        who.bone = f"leg_{name}"
        # Wide ones to the knee, with bright strips.
        for k in range(12):
            a = math.tau * k / 12
            line = [
                Vector((math.cos(a) * r, math.sin(a) * r, z))
                for r, z in ((0.070, 0.355), (0.104, 0.30), (0.106, 0.245), (0.066, 0.195))
            ]
            who.add(
                kit.tube(line, [0.016, 0.031, 0.031, 0.016], 6),
                "own_top" if k % 2 else "own_accent",
                people.put(side * 0.082, 0, 0),
                lods=(0, 1),
            )
        who.add(
            kit.turned([(0.066, 0.19), (0.092, 0.25), (0.090, 0.31), (0.066, 0.36)], 12),
            "own_top-dark",
            people.put(side * 0.082, 0, 0),
        )
        who.add(
            kit.turned([(0.064, 0.178), (0.078, 0.186), (0.064, 0.20)], 12),
            "own_accent-dark",
            people.put(side * 0.082, 0, 0),
        )
    who.part("puffs")
    for name in people.SIDES.values():
        shoulder, elbow, hand = (Vector(people.BONES[f"{joint}_{name}"][0]) for joint in ("arm", "fore", "wrist"))
        way = (elbow - shoulder).normalized()
        turn = Matrix.Translation(shoulder - way * 0.012) @ way.to_track_quat("Z", "Y").to_matrix().to_4x4()
        who.bone = f"arm_{name}"
        for k in range(12):
            a = math.tau * k / 12
            line = [
                Vector((math.cos(a) * r, math.sin(a) * r, z))
                for r, z in ((0.040, -0.040), (0.074, 0.00), (0.080, 0.052), (0.052, 0.104))
            ]
            who.add(
                kit.tube(line, [0.014, 0.023, 0.024, 0.014], 6), "own_top" if k % 2 else "own_accent", turn, lods=(0, 1)
            )
        who.bone = f"fore_{name}"
        end = elbow.lerp(hand, 0.78)
        who.add(kit.blob(0.054, 1.0, 0.0, 1), "own_top", Matrix.Translation(elbow), tone=0.55)
        who.add(kit.tube([elbow, elbow.lerp(end, 0.5), end], [0.052, 0.046, 0.044], 8), "own_top", tone=0.55)
        frill = [end + (hand - elbow).normalized() * d for d in (-0.008, 0.012, 0.022)]
        who.add(kit.tube(frill, [0.045, 0.062, 0.050], 10), "snow")
    who.part("collar")
    who.bone = "spine"
    ruff = people.hoop(0.118, 0.676, 0.026, 0.7, 0.0, 40, 6)
    for vert in ruff.verts:
        a = math.atan2(vert.co.y, vert.co.x)
        vert.co.z += 0.012 * math.sin(a * 13)
    who.add(ruff, "snow", tone=0.8)
    who.part("half_cape")
    who.bone = people.hanging

    def hem(angle: float) -> float:
        return 0.64 - 0.27 * kit.smoothstep(-0.10, 0.45, math.sin(angle + 0.5))

    people.mantle(who, "own_accent-dark", 0.120, hem)
    who.part("beret")
    who.bone = "neck"
    lean = Matrix.Translation(people.HEAD + Vector((0.0, 0.02, 0.095))) @ Matrix.Rotation(0.16, 4, "Y")
    who.add(people.hoop(0.206, 0.0, 0.024, 1.0), "own_top-dark", lean)
    top = kit.blob(1.0, 1.0, 0.05, 3, 2.0)
    for vert in top.verts:
        vert.co = Vector((vert.co.x * 0.272 + 0.030, vert.co.y * 0.258 + 0.01, max(vert.co.z, -0.3) * 0.082 + 0.052))
    who.add(top, "own_top", lean)
    plume = [
        Vector((-0.175, -0.06, 0.03)),
        Vector((-0.225, 0.01, 0.13)),
        Vector((-0.17, 0.12, 0.20)),
        Vector((-0.05, 0.23, 0.18)),
    ]
    fine = [
        plume[0].lerp(plume[1], t) if s == 0 else plume[1].lerp(plume[2], t) if s == 1 else plume[2].lerp(plume[3], t)
        for s in range(3)
        for t in (0, 0.5)
    ]
    who.add(kit.tube([*fine, plume[3]], [0.010, 0.024, 0.034, 0.038, 0.034, 0.024, 0.006], 7), "snow", lean, tone=0.9)
    who.add(kit.blob(0.026, 1.0, 0.0, 1), "lamplight", lean @ Matrix.Translation((-0.185, -0.08, 0.02)))
    people.haircuts(who, ("hair_long",))
    # Shoes instead of boots.
    who.part("body")
    gone = ("timber-light",)
    who.pieces = [
        p for p in who.pieces if not (p["part"] == "body" and p["paint"] in (*gone, "own_accent", "own_top-light"))
    ]
    who.finish(folder, budget=(60000, 9000, 2500), drop=(0.0, 0.0), levels=1)


if __name__ == "__main__":
    into = kit.start()
    adult(into)
