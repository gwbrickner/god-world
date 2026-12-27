"""Cuts the game's sounds out of real recordings (#529).

    python3 art/sound/recordings.py <folder with the recordings> <ffmpeg>          # into sim/sounds
    python3 art/sound/recordings.py <folder> <ffmpeg> --hear <file.mp3>            # one after the other

README.md says who made each recording, where it's from and its licence. ffmpeg isn't part of the
project: any newer one with libvorbis and libmp3lame does.
"""

import subprocess
import sys
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "sim" / "sounds"
RATE = 32000
# Nobody hears a click where a cut begins or ends.
SOFT_START, SOFT_END = 0.002, 0.08

FORGE = "sow_{}_4bar.wav"
NAILS = "TOOLHand_Samsung_Galaxy_Smartphone_Hammer_Hammering_A_Nail_Pounding_Nicholas_Judy_TDC.flac"
SPRUCE = "c_Fringilla_coelebs.ogg"
NORFOLK = "c_Fringilla_coelebs_singing_in_Norfolk_England.ogg"
MOABIT = "aporee_13424_15672_moabitnightingaleplygrnd.mp3"
OWL = "aporee_43984_50047_MIXPRE090.flac"

# For each sound: how loud its highest peak is, below which pitch nothing is wanted, and then the
# cuts: the recording, where it starts and how long it is, in seconds.
CUTS: dict[str, tuple[float, int, list[tuple[str, float, float]]]] = {
    "axe": (
        0.8,
        60,
        [(FORGE.format("213_chopping-wood_1-hit4"), at, 0.55) for at in (3.009, 5.993, 8.937, 12.037, 15.003)]
        + [(FORGE.format("40_steel-on-wood_1-hit4"), at, 0.40) for at in (0.001, 2.990, 5.971, 8.956)],
    ),
    "hammer": (
        0.7,
        60,
        [(NAILS, at, 0.34) for at in (1.077, 1.848, 2.688, 7.925, 8.742, 9.487, 10.306, 11.436, 12.537, 15.574)],
    ),
    "anvil": (
        0.45,
        150,
        [(FORGE.format("16_lokomo-a-100kg_1-red-glow4"), at, 0.7) for at in (0.0, 3.001, 6.001, 9.0)]
        + [(FORGE.format("17_lokomo-a-100kg_1-yellow-glow4"), at, 0.9) for at in (0.0, 3.004, 6.0, 9.0)]
        + [(FORGE.format("05_lokomo-a-100kg-cold_1-on-back4"), at, 1.2) for at in (3.0, 6.001)],
    ),
    "bird_chaffinch": (
        0.45,
        1500,
        [(SPRUCE, 1.42, 2.7), (SPRUCE, 10.28, 2.9), (SPRUCE, 21.16, 2.75)]
        + [(NORFOLK, at, long) for at, long in ((4.12, 1.8), (6.96, 2.5), (24.06, 3.0), (37.54, 2.8), (47.16, 2.3))],
    ),
    "bird_great_tit": (0.4, 1500, [("c_Parus_major.ogg", 0.5, 1.7)]),
    "bird_wren": (0.4, 1500, [("c_Troglodytes_troglodytes.ogg", 1.0, 5.2)]),
    "bird_nightingale_spring_night": (
        0.4,
        900,
        [
            (MOABIT, at, long)
            for at, long in (
                (1.52, 3.4),
                (7.74, 2.3),
                (12.52, 5.8),
                (31.62, 3.7),
                (47.80, 2.5),
                (65.20, 1.75),
                (74.14, 3.1),
                (96.60, 1.5),
            )
        ],
    ),
    "bird_owl_night": (
        0.4,
        250,
        [(OWL, at, long) for at, long in ((8.95, 1.35), (15.20, 1.5), (39.47, 1.4), (45.55, 1.75), (80.87, 2.35))],
    ),
}
# These are short, and begin just when one sees the blow. The others may be packed.
BLOWS = ("axe", "hammer", "anvil")
# What Graeson hears before any of it goes into the game: from where to where, in seconds.
TO_HEAR = [
    ("crickets", "aporee_51783_62256_834ABKRAKOWDekertacricketsonlyMixPre342b.flac", 10, 12),
    ("crickets", "aporee_46225_52518_R2600291tucskokbetonoszlop.flac", 40, 12),
    ("crickets", "aporee_43806_49863_GrilloTEP130102T05RxNoise.ogg", 20, 12),
    ("wind", "aporee_21474_24981_treeWindLeaves.flac", 60, 15),
    ("wind", "aporee_37709_43165_HPChouposdacharcadavinha21ago17.mp3", 40, 15),
    (
        "wind",
        "WINDVege_Samsung_Galaxy_Smartphone_CU_Thru_Trees_Rustling_Faint_Crickets_Nicholas_Judy_TDC.flac",
        5,
        15,
    ),
    ("thunder", "THUN_Samsung_Galaxy_Smartphone_CU_Cracks_Rumbles_Nicholas_Judy_TDC.flac", 0, 14),
    (
        "thunder",
        "THUN_Samsung_Galaxy_Smartphone_CU_Lightning_Big_Strike_Thunder_Boom_Rumble_Nicholas_Judy_TDC.flac",
        0,
        14,
    ),
    ("thunder", "THUN_Samsung_Galaxy_Smartphone_CU_Thunder_Crash_Loud_Distant_Rain_Nicholas_Judy_TDC.flac", 0, 14),
    ("thunder", "THUN_Samsung_Galaxy_Smartphone_CU_Thunder_Sharp_Crackle_Nicholas_Judy_TDC.flac", 0, 14),
]


def run(*words: str, given: bytes = b"") -> bytes:
    done = subprocess.run(words, input=given, capture_output=True)
    if done.returncode != 0:
        sys.exit(done.stderr.decode()[-1500:])
    return done.stdout


def peak_of(ffmpeg: str, source: Path, at: float, long: float, sound: str) -> float:
    """How far below the loudest there is, in decibels."""
    words = ["-ss", str(at), "-t", str(long), "-i", str(source), "-af", f"{sound},volumedetect", "-f", "null", "-"]
    done = subprocess.run([ffmpeg, "-hide_banner", "-nostdin", *words], capture_output=True, text=True)
    return float(done.stderr.split("max_volume:")[1].split("dB")[0])


def cut(ffmpeg: str, folder: Path, name: str, i: int) -> Path:
    peak, lowest, cuts = CUTS[name]
    file, at, long = cuts[i]
    sound = f"aformat=sample_fmts=fltp:channel_layouts=mono,highpass=f={lowest}"
    # A whole decibel off is nothing, but nothing may be over the top.
    wanted = f"volume=volume={peak}*pow(10\\,{-peak_of(ffmpeg, folder / file, at, long, sound)}/20):precision=float"
    start = SOFT_START if name in BLOWS else SOFT_END
    ends = f"afade=t=in:d={start},afade=t=out:st={long - SOFT_END:.3f}:d={SOFT_END}"
    target = OUT / f"{name}_{i + 1}.{'wav' if name in BLOWS else 'ogg'}"
    packed = ["-c:a", "pcm_s16le"] if name in BLOWS else ["-c:a", "libvorbis", "-q:a", "3"]
    plain = ["-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", "-ar", str(RATE)]
    where = ["-ss", str(at), "-t", str(long), "-i", str(folder / file)]
    run(
        ffmpeg, "-y", "-v", "error", "-nostdin", *where, "-af", f"{sound},{wanted},{ends}", *plain, *packed, str(target)
    )
    return target


def hear(ffmpeg: str, folder: Path, target: str) -> None:
    """All of them behind each other, each equally loud, with two seconds in between."""
    whole, at = b"", 0.0
    for kind, file, start, long in TO_HEAR:
        sound = f"loudnorm=I=-20:TP=-2,afade=t=in:d=0.5,afade=t=out:st={long - 1}:d=1,apad=pad_dur=2"
        words = ["-ss", str(start), "-t", str(long), "-i", str(folder / file), "-af", sound]
        raw = run(ffmpeg, "-v", "error", "-nostdin", *words, "-ac", "2", "-ar", "44100", "-f", "s16le", "-")
        print(f"{int(at) // 60}:{int(at) % 60:02d} {kind}: {file}")
        whole += raw
        at += len(raw) / 4 / 44100
    raw_sound = ["-f", "s16le", "-ar", "44100", "-ac", "2", "-i", "-"]
    run(ffmpeg, "-y", "-v", "error", *raw_sound, "-c:a", "libmp3lame", "-b:a", "192k", target, given=whole)


def main() -> None:
    if len(sys.argv) == 5 and sys.argv[3] == "--hear":
        hear(sys.argv[2], Path(sys.argv[1]), sys.argv[4])
        return
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    for name, (_, _, cuts) in CUTS.items():
        sizes = [cut(sys.argv[2], Path(sys.argv[1]), name, i).stat().st_size for i in range(len(cuts))]
        print(f"{name}: {len(sizes)} files, {sum(sizes) / 1000:.0f} kB")


if __name__ == "__main__":
    main()
