"""Makes the game's music files from the pieces that Graeson picked (#531).

    python3 art/sound/music.py <folder with the pieces> <ffmpeg>   # into sim/music

All of them get the same loudness, soft ends, and become Ogg Vorbis at about 110 kbit/s. Where each
piece is from is in README.md. ffmpeg isn't part of the project: any newer one with libvorbis does.
"""

import json
import re
import subprocess
import sys
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "sim" / "music"
# In LUFS and decibels: quiet enough to stay behind birds and voices.
LOUDNESS = "I=-23:TP=-2:LRA=11"
COMES_IN, GOES_OUT = 1.5, 5.0

# The name in the game, and the file as it was downloaded.
PIECES = {
    "a_new_town": "a-new-town-rpg-theme.mp3",
    "another_august": "another-august.mp3",
    "november_snow": "november-snow.mp3",
    "the_old_tower_inn": "medieval-the-old-tower-inn.mp3",
    "the_bards_tale": "medieval-the-bards-tale.mp3",
    "just_you_and_me": "just-you-and-me-guitar.mp3",
    "serenade": "serenade-guitar.wav",
    "calm_track": "calm-track.ogg",
    "calm_piano_1": "calm-piano-1-vaporware.mp3",
    "calm_relax_1": "calm-relax-1-synthwave-421k.mp3",
    "calm_ambient_1": "calm-ambient-1-synthwave-4k.mp3",
    "calm_ambient_3": "calm-ambient-3-lifewave-2k.mp3",
    "happy_lullaby": "happy-lullaby-song17.mp3",
}


def run(ffmpeg: str, *words: str) -> str:
    done = subprocess.run([ffmpeg, "-hide_banner", "-nostdin", *words], capture_output=True, text=True)
    if done.returncode != 0:
        sys.exit(done.stderr[-2000:])
    return done.stderr


def make(ffmpeg: str, source: Path, target: Path) -> None:
    heard = run(ffmpeg, "-i", str(source), "-af", f"loudnorm={LOUDNESS}:print_format=json", "-f", "null", "-")
    was = json.loads(heard[heard.rindex("{") : heard.rindex("}") + 1])
    hours, minutes, seconds = re.search(r"Duration: (\d+):(\d+):([\d.]+)", heard).groups()
    length = int(hours) * 3600 + int(minutes) * 60 + float(seconds)
    same = f"loudnorm={LOUDNESS}:linear=true:measured_I={was['input_i']}:measured_TP={was['input_tp']}"
    same += f":measured_LRA={was['input_lra']}:measured_thresh={was['input_thresh']}:offset={was['target_offset']}"
    ends = f"afade=t=in:d={COMES_IN},afade=t=out:st={length - GOES_OUT:.2f}:d={GOES_OUT}"
    sound = ["-af", f"{same},{ends}", "-ar", "44100", "-c:a", "libvorbis", "-q:a", "3"]
    # No cover picture and no notes, and the same bytes every time.
    plain = ["-map", "0:a:0", "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact"]
    run(ffmpeg, "-y", "-i", str(source), *plain, *sound, str(target))


def main() -> None:
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    OUT.mkdir(exist_ok=True)
    for name, file in PIECES.items():
        make(sys.argv[2], Path(sys.argv[1]) / file, OUT / f"{name}.ogg")
        print(f"{name}: {(OUT / f'{name}.ogg').stat().st_size / 1e6:.1f} MB", flush=True)


if __name__ == "__main__":
    main()
