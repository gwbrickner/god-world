# Sound

`make.py` makes sounds by code, into `sim/sounds`: `python3 art/sound/make.py`. The same script always gives the same files, so a change is made there and never in a file.

| Sound | What it is | Where it's from |
| --- | --- | --- |
| `bird`, `thunder_far` | Graeson: "all the sounds sound good" (#529), and far thunder is good | `make.py` |
| `wind_low`, `wind_gust`, `sea_surf`, `sea_wave` | the first wind and waves, taken apart into layers and single waves | `make.py`, not heard yet |
| `rain_grass` | Graeson: rain is good (#529) | `make.py` |
| `rain_roof`, `rain_water` | the same rain with duller and with rounder drops | `make.py`, not heard yet |

## New files

**Put them into `sim/sounds` with the right name, open the project once so that Godot imports them, and the game plays them.** No code has to change.

- The name is `<sound>_<number>`, and the ending `.wav`, `.ogg` or `.mp3`: `axe_10.ogg`. Numbers don't have to follow each other.
- **At least five of each** that happens often. A file comes again only after four others, or after all the others if there are fewer.
- Mono for everything that comes from a place. Cut close, so that it begins within a hundredth of a second: a blow plays just when one sees it.
- About as loud as the ones that are there. The game itself makes each blow a little stronger or weaker and higher or lower.
- What goes on and on (the layers below) needs no loop: the game lays the end over the next beginning. 20 seconds or longer, and each layer another length.
- To replace a made-up sound, delete its files, and take it out of `SOUNDS` in `make.py`.
- All birds that sing at a time count as one sound, so a kind with a single file is fine.

| Name | When one hears it |
| --- | --- |
| `axe`, `hammer`, `pick`, `spade`, `sickle`, `anvil`, `plop` | the blow of whoever chops, builds, mines, digs clay, harvests, works in the workshop, and the float of whoever fishes |
| `axe_ring`, `hammer_ring` and so on | what rings after the blow. One plays with every blow of that name, so 8 blows and 8 rings are 64 |
| `bird_<kind>` | a bird in a tree, by day. With `_spring`, `_summer`, `_autumn`, `_winter` or `_dawn`, `_day`, `_evening`, `_night` in the name only then: `bird_robin_spring_dawn_1`, `bird_owl_night_1` |
| `hail`, `tool_breaks`, `gust` | his anger: hail on a field, a tool that breaks, a roof that's torn open. Each once, for about as long as one sees it |
| `animal_sheep`, `animal_chicken`, `animal_goose`, `animal_dog`, `animal_cat` | one of them close by, now and then. At night only the dog |
| `sea_wave` | one wave on the beach |
| `thunder_far`, `thunder_near` | in a storm. His own lightning is `thunder_far` |
| `wind_low`, `wind_gust`, `wind_leaves` | layers: always, when it blows, and beside a tree |
| `sea_surf` | layer: the sea along the whole shore |
| `rain_grass`, `rain_roof`, `rain_water` | layers: by what's around the camera |
| `night_crickets` | layer: dry summer nights |

**What has no file is quiet.** For now that's `spade`, `sickle`, `animal_cat`, `thunder_near`, `wind_leaves`, `night_crickets`, `hail`, `tool_breaks`, `gust` and all the rings.

## Recordings

`recordings.py` cuts these out of the recordings and makes them equally loud. All of them are CC0 or in the public domain, by the recording's own page, looked up on 2026-12-24.

| Sound | Recording | By | Licence |
| --- | --- | --- | --- |
| `axe`, `anvil` | [Sound of Work: Blacksmith edition 1](https://archive.org/details/sow-blacksmith-ed1) | Eero Yli-Vakkuri and Jesse Sipola, Ore.e Refineries | public domain |
| `hammer` | [The Designer's Choice UCS Collection, Tools](https://archive.org/details/Designers-Choice-Collection-Tools) | Nicholas A. Judy | CC0 |
| `bird_chaffinch` 1 to 3 | [Fringilla coelebs](https://commons.wikimedia.org/wiki/File:Fringilla_coelebs.ogg) | Oona Räisänen (Mysid) | public domain |
| `bird_chaffinch` 4 to 8 | [Chaffinch singing in Norfolk](https://commons.wikimedia.org/wiki/File:Fringilla_coelebs_singing_in_Norfolk,_England.ogg) | Adam Clark | CC0 |
| `bird_great_tit` | [Parus major](https://commons.wikimedia.org/wiki/File:Parus_major.ogg) | Oona Räisänen (Mysid) | public domain |
| `bird_wren` | [Troglodytes troglodytes](https://commons.wikimedia.org/wiki/File:Troglodytes_troglodytes.ogg) | Sogning Norway | public domain |
| `bird_willow_warbler` | [Willow warbler and distant cranes, Vogelsang](https://archive.org/details/aporee_27850_32096) | Peter Cusack | public domain |
| `bird_song_thrush` | [Song thrush and woodpecker drumming, Vogelsang](https://archive.org/details/aporee_27852_32098) | Peter Cusack | public domain |
| `pick` | [Richard digging, Kilsheelan](https://archive.org/details/aporee_23154_26915), a spade on stony ground | Claire Halpin and Maree Hensey, Sounding Lines | public domain |
| `plop` | [Throwing some stones in the river, Sollefteå](https://archive.org/details/aporee_14136_16465) | Björn Eriksson | public domain |
| `animal_sheep` | [Soay sheep, Eifelzoo](https://archive.org/details/aporee_28756_33123) | Matthes | public domain |
| `animal_chicken` | [Hens, Lavacquerie](https://archive.org/details/aporee_30055_34566) | poulet.valery (archive.org shortens the name) | public domain |
| `animal_goose` | [Gänse, Langel](https://archive.org/details/aporee_21938_25488) | Matthes | public domain |
| `animal_dog` | [The Designer's Choice UCS Collection, Animals](https://archive.org/details/Designers-Choice-Collection-Animals) | Nicholas A. Judy | CC0 |
| `bird_nightingale_spring_night` | [Midnight nightingale, Berlin](https://archive.org/details/aporee_13424_15672) | Peter Cusack | public domain |
| `bird_owl_night` | [Tawny owl singing, Colombier](https://archive.org/details/aporee_43984_50047) | jeff42 | public domain |

**Before you download anything, read the site's `robots.txt` and its terms.** Take nothing from a site that doesn't want agents like us there, whatever the licence of its files says, and don't hide who's asking. OpenGameArt, BigSoundBank and Kenney are such sites. A person may still download there. archive.org and Wikimedia Commons allow it: go slowly, and stop when they say it's too much.

**A recording is only used when it's CC0 or in the public domain,** by its own page. It gets a line here with its author, that page and its licence.

## Music

Graeson picked all of these on 2026-12-24 ("i like all the songs", #531). Each one's own page on OpenGameArt says CC0. `music.py` makes the files in `sim/music` from the downloaded ones: the same loudness for all, soft ends, Ogg Vorbis. When each one plays is in `sim/client/music.gd`.

| File | Title | By | Page | Licence |
| --- | --- | --- | --- | --- |
| `a_new_town` | A New Town | cynicmusic | <https://opengameart.org/content/a-new-town-rpg-theme> | CC0 |
| `another_august` | Another August | cynicmusic | <https://opengameart.org/content/another-august> | CC0 |
| `november_snow` | November Snow | cynicmusic | <https://opengameart.org/content/november-snow> | CC0 |
| `the_old_tower_inn` | The Old Tower Inn | RandomMind | <https://opengameart.org/content/medieval-the-old-tower-inn> | CC0 |
| `the_bards_tale` | The Bard's Tale | RandomMind | <https://opengameart.org/content/medieval-the-bards-tale> | CC0 |
| `just_you_and_me` | Just you and me | Pro Sensory | <https://opengameart.org/content/just-you-and-me-guitar> | CC0 |
| `serenade` | Serenade | Pro Sensory | <https://opengameart.org/content/serenade-guitar> | CC0 |
| `calm_track` | Calm track | pmiller | <https://opengameart.org/content/calm-track> | CC0 |
| `calm_piano_1` | Calm Piano 1 (Vaporware) | cynicmusic | <https://opengameart.org/content/calm-piano-1-vaporware> | CC0 |
| `calm_relax_1` | Calm Relax 1 (Synthwave 421k) | cynicmusic | <https://opengameart.org/content/calm-relax-1-synthwave-421k> | CC0 |
| `calm_ambient_1` | Calm Ambient 1 (Synthwave 4k) | cynicmusic | <https://opengameart.org/content/calm-ambient-1-synthwave-4k> | CC0 |
| `calm_ambient_3` | Calm Ambient 3 (Lifewave 2k) | cynicmusic | <https://opengameart.org/content/calm-ambient-3-lifewave-2k> | CC0 |
| `happy_lullaby` | Happy Lullaby (song17) | cynicmusic | <https://opengameart.org/content/happy-lullaby-song17> | CC0 |
