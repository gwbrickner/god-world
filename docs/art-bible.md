# Art bible

What god-world looks like, for anyone who makes a model, a texture, an icon or a screen: people, Gemini, lead and builder. Graeson picked the look (decisions 0044 and 0047) and has the last word on it. Numbers marked *start* are lead's starting points, and change once the test scene shows what works.

## The look in one line

A cozy storybook island in bold seasonal colours, low-poly but rich in handmade detail, read through a hand-kept parchment chronicle.

## Colours

Every model picks from these. No other hues. One step lighter or darker is fine for shading.

### Same all year

| Use | Colour |
| --- | --- |
| Walls, lit side | `#FCEBC4` |
| Walls, shaded side | `#DDB87E` |
| Timber | `#6E4527` |
| Doors, dark wood | `#5B3820` |
| Roofs, golden straw | `#DDA94A` |
| Roof edges | `#A9742C` |
| Clay: pots, jugs, rust | `#B04F22` |
| Beaks, carrots, ore | `#E07B39` |
| Stone | `#A9A7A6` |
| Paths, sand | `#E8C98A` |
| Clothes, warm | `#BF3A2B` |
| Clothes, cool | `#2F7F93` |
| Lamplight, lit windows | `#FFD267` |
| Snow | `#FBFDFE` |
| Window glass, from the Renaissance on | `#7FAFB8` |

### People

| Use | Colours |
| --- | --- |
| Skin | `#F6D3B0` `#E8B888` `#CC9060` `#9E673F` `#7D5136` |
| Hair | `#D8A74E` `#AE5529` `#6E4527` `#3B2B24` |
| Hair, elders | `#B8B1A8` |
| Eyes | `#2E1F1A` |

### Light colours

| Use | Colour |
| --- | --- |
| Sun | `#FFF1E0` |
| Glow around the sun | `#FFF1CF` |
| Shade, from above | `#AEB6EA` |
| Shade, from below | `#E2C8A6` |

These four are the look test's (#323) and may still move a little.

### Changes with the season

| | Spring | Summer | Autumn | Winter |
| --- | --- | --- | --- | --- |
| Sky | `#DDF0EA` | `#C6E8E4` | `#D2E4EA` | `#CFE3EF` |
| Far hills | `#D3E3A6` | `#BBD88C` | `#D8C386` | `#B9D1E1` |
| Near hills | `#AFD07A` | `#93C160` | `#DDB34C` | `#D6E5EE` |
| Grass | `#93C15C` | `#6FAE4B` | `#99AB50` | `#F1F6F9` |
| Reeds | `#A3B763` | `#4F9145` | `#C9A350` | `#CDB681` |
| Leaves | `#64A54B` | `#3F7F3C` | `#DB642C` | `#3E6B55` |
| Second leaf | `#F59DA8` (blossom) | `#4F9145` | `#B9362C` | bare branches |

- Seasons blend into each other over a day or two. They never snap.
- Only trees, bushes and ferns turn orange. Grass gets paler and straw-coloured, and so do the leaves of flowers. Reeds turn golden, and stand as pale straw all winter.
- Crowns show small leaves up close, and in spring five-petalled blossoms between them (`foliage.gdshaderinc`). No clump of a crown is one flat colour when somebody stands beside it. From afar it may be: then it has the colour that leaves and blossoms make together.
- Bare ground has bays and tongues and a worn rim, with grass growing into it. Nothing lies on the meadow like a tile, also not from high up.
- Spring has blossom and small flowers, autumn has falling leaves, and winter has snow on the ground, roofs and evergreens.

### Weather and time of day

A tint over the whole scene, on top of any season. It's never a separate set of colours.

| When | What happens |
| --- | --- |
| Rain | Colours fade toward `#6F8794`, shadows soften |
| Storm | Darker and colder, so lit windows stand out |
| Dusk and dawn | Everything warms toward `#F28A3C` |
| Night | Everything turns blue; windows and lamps stay warm |

- **People stay readable at night.** Villagers get a little moonlight, so you can always find a face.

## Light

- One warm sun, low enough for long soft shadows. Shade is cooler than sunlight and about half as bright by day, never black (decision 0064). Light and shade have to be told apart at a glance, or everything looks flat. Most days are sunny.
- The ground has a surface: small dips and clods with a light and a dark side, and paths that lie a little lower than the grass.
- Things sit on the ground: a soft darkening where walls, feet and trunks touch it.
- Distant hills fade into the sky colour. That haze is what makes it look painted.

## Shapes

- **No outlines in the 3D world.** Shapes, light and colour do that work, so every model needs a clear silhouette from above, from the side and from far away.
- Chunky and rounded. Every edge has a small bevel that catches light. No razor-sharp corners.
- A little too big where it's charming: roofs, chimneys, doors, tree crowns.
- 3 to 5 main colours a model. In greyscale it still reads.
- Colour shifts gently across a roof, a wall or a field, as if painted by hand. No photo textures, no gloss.

## Detail

**Low-poly, but very detailed** (Graeson, decision 0052). Look closely anywhere, and there's something made with care.

- Detail is made of shapes: layers of thatch, joints and pegs, single stones, planks, hinges, folds, tufts of grass. Never noise, and never a photo.
- Big shapes first, then medium, then small. If the big shape isn't charming in plain grey, no detail will save it.
- It gathers where life happens: doors, paths, workplaces, gardens. Open land is calmer, so the eye can rest.
- Everything has a reason. Someone put the axe in that block and hung out that washing.
- Models have levels of detail. From far above only the big and medium shapes are left, and it still looks right.

## Small life and water

- It's there to make the world feel alive, never to be watched. People always stand out more. If something keeps pulling the eye away from them, it gets smaller, softer or slower, or goes.
- At most two kinds of small life at once, and about ten animals in view: bees in the morning and butterflies later, with birds by day, a fish that jumps early and late, fireflies on summer nights, nothing in the rain.
- Butterflies and bees are bigger than real ones, but always smaller than a villager's head is wide.
- The sea is one calm blue with thin light lines and a white edge of foam. The lines are as thin near the camera as a finger, and never blots. It has no mirror and no shine like glass.
- A stream is clear, quick and lighter than the sea, with white threads, stones and a few reeds. A flood is still, brown and never deeper than the smallest child's waist. It shows the sky, and it comes and goes slowly.
- At low tide the sea goes back a few steps and leaves darker sand with soft ribs, small pools, weed, shells and now and then a star. It lies loose, never in heaps, and there's nothing dead in it.
- Rain and feet leave something behind: puddles in the low spots, prints in snow and mud. Both fade slowly.

## What the god does

Warm and holy, never like a laser show.

- **One light for all of it:** soft and wide, from straight above, with no edge. Gifts, blessings and healing share it, so people learn what it means.
- It comes slowly, stays a few seconds and goes slowly. It never flashes, and leaves nothing behind but what the power did.
- What rises out of it is small: lights, a few petals, a little dust. Whoever it's about can always be seen.
- As long as a blessing lasts, a few small lights come up now and then. That's all.
- Big things happen in the sky, slowly: his clouds gather from every side, and an omen hangs over the hills in curtains of gold, rose and blue.
- A dream is small and private: a cloud, a moon and a few stars over one roof.

## Scale (*start*)

1 Godot unit is 1 metre.

| Thing | Size |
| --- | --- |
| Adult villager | 1.1 tall, the head about a third of it |
| Child | 0.7 tall |
| Door | 1.5 tall, 0.8 wide |
| Buildings | the `footprint` in `content/buildings/<id>.json`, walls about 2.2, roofs about 45 degrees |
| Tree | 3 to 5 tall |

People and doors are the same size everywhere, because that's how the eye judges the rest.

## Villagers

- A big round head, a short rounded body, simple arms with no fingers, small feet.
- Two dot eyes and a little colour in the cheeks. No nose, and a small mouth only while they smile (decision 0061). The richness is in the clothes: folds, belts, aprons, rolled sleeves, hoods and boots.
- Clothes and one prop show the trade: a basket, an axe, an apron. Families share a colour accent.
- Children are smaller with an even bigger head. Elders stoop a little and have grey hair.

## Buildings

- **Early homes are crooked:** leaning chimneys, sagging ridges, uneven beams, thick thatch. Nothing is perfectly straight.
- **Later homes are neater,** once the village knows timber framing and masonry: straighter walls, stone bases, tiled roofs. Still rounded, still a little uneven.
- Old crooked houses stay standing next to new ones, so you can read the village's history in its streets.
- Both sets are built from shared kits: wall, window wall, door wall, corner, roof, chimney, fence, step. Nobody invents a new wall for one building.

## The panel and the map

- The parchment palette of decision 0044: paper `#F3E6C8`, ink `#3B2F25`, sage `#A3B18A`, amber `#E8C07A`, clay `#9A4A2E`.
- IM Fell English for titles, Nunito for reading. Touch targets are at least 44 px.
- Ink lines belong here: borders, icons and the map are drawn in one line weight.
- Paper texture never sits under text.

## Do and don't

| Do | Don't |
| --- | --- |
| Reuse the kit | Invent a new part for each building |
| Judge a model in the game, from the real camera | Judge it alone in Blender |
| Recolour a free pack to this palette | Drop a pack in as it comes |
| A few deliberate marks of wear | Dirt and noise on everything |
| Rich detail with a reason, and calm land around it | Clutter, rivets and random detail |
| Icons drawn in our style | Emoji, stock icons, gradient washes, glossy plastic |

## Made to fit the game

Graeson: "make sure that the models are easily reusable and stuff, obviously we have to think abt how this will all fit together in the actual game world later". So a model isn't a picture, it's a part.

- **Size comes from the game.** A building fills its `footprint` (`w` along x, `d` along z, in metres): house 6 by 5, storehouse 5 by 4, workshop 5 by 5, bakery 6 by 6, drying rack and clay jars 3 by 2, hand mill and cart shelter 3 by 3, field 8 by 6. Walls stay inside it. Roofs and flower boxes may stick out up to 0.6, above head height or against the wall. A place without a footprint fits its `radius`.
- **What holds things fills piece by piece** (decision 0067). They're parts `goods_1` to `goods_n`, four to eight, in the order in which they come. Without any it's empty, and still looks finished: jars leave their rope rings on the floor, a rack its bare poles.
- **Origin on the ground, in the middle** of the footprint. Y is up, the front (the door) looks along +z. No scale or rotation left on the root, so it drops in at the game's position.
- **The name is the content id:** `house.glb`, `well.glb`, `farmer.glb`. Variants add a number, `house_03.glb`.
- **Building stages are the game's.** A building is split into parts named like its `stages` (`foundation`, `walls`, `roof`), so it can grow while people work on it.
- **States are parts too,** named by the game's words: a field `empty`, `planted`, `growing`, `ripe`; a berry bush `full`, `half`, `low` (and none of them when nothing is left); a fence `whole`, `broken`; a stock `low`, `half`, `full`; what lies over a house `old`, `empty`.
- **Marked spots,** as empty nodes with the same names everywhere: `door`, `smoke`, `light` (each window and lamp), `seat`, `work` (where someone stands to use it), and on people `hand_left`, `hand_right`, `back`, `head`.
- **Things made to be combined.** Yard props are models of their own (`barrel`, `woodpile`, `bench`, `fence`), never baked into a house, so the game can place them. A tool goes in any hand, a load on any back.
- **One kit, one palette, few materials.** Every model uses the shared materials and `palette.json`, so a season, night or snow changes everything at once without touching a model.
- **People are one skeleton** for each size, so an animation made once works for all of them.
- **Levels of detail** in every file: `_lod0`, `_lod1`, `_lod2`.
- **A test checks it** in CI: the name exists in `content/`, the size fits the footprint, the origin and the marked spots are there, and the triangles are within budget.

## How something gets in

1. It's made as glTF, with its `.blend` source.
2. It's shown in the game next to a villager and a door: close up, from far away, and low to the ground; at noon, dusk and night; in summer and in winter.
3. Lead checks it against this page. Graeson has the last word.
4. Anything off the palette or off scale goes back.

**The first thing we make** is one small scene in Godot: a house, a tree and a villager, in all of those views. No other models start until it looks right.
