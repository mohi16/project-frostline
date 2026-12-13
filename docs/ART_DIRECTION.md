# Art direction (Phase 13A)

Status: **proposal, waiting for the user's visual approval.** Nothing here is in the game yet; the proof is `tools/art_showcase.tscn` (frames in `.godot/art_qa/`, see DEVELOPMENT_LOG.md). The spec and AGENTS.md win on any conflict.

**One line:** a stylised low-poly alpine winter in cold blue, slate and muted teal, broken by small pools of warm amber where people live. Hostile but beautiful. The environment follows the KayKit characters, not the other way round.

## 1. Reference board

No reference images are in `docs/art_refs/` yet (the user chose to start from the 5B mood pass and ask for images later). Until then the references are what is already in the game:

| Source | Take | Do not take |
|---|---|---|
| 5B mood pass (cold dusk, moonlight, falling snow, thaw shader) | the moonlit blue key light and fog; snow vs thawed earth as the main read; faceted pines with snow caps | the flat ground as the only terrain; primitive boxes and cylinders for buildings; one uniform blue |
| 6C weather presentation | weather changes fog, ambient and moon energy, snowfall density; the storm veil at the screen edge | nothing new to drop |
| KayKit characters (Char A-C) | chunky proportions, soft bevels, one gradient-atlas texture per pack, readable silhouettes at small size, warm ochre player against the cold | none: they are the style anchor |
| KayKit environment packs (13A) | the same artist's trees, rocks, cottages, props: same bevels, same atlas approach, so they match the figures by construction | their saturated summer palette and their blue/red/green roofs (graded down, see 4) |

Ask for images of: (a) a winter settlement at night seen from above (warm windows in snow); (b) a stylised hot spring or geothermal rig in snow; (c) a cold, unfriendly UI the user likes.

## 2. Camera reality

Orthographic, `size = 16` (16 m tall view), pitch about 35 degrees. Measured: **50 px per metre at 1280x800**, 67.5 px/m at 1920x1080. A 20 cm detail is 10 px at 1280x800: visible as a dot, not as a shape.

- Spend detail on silhouettes, clusters, colour and light, not on small props.
- Smallest prop that should read as itself: about 40 cm (20 px). Smaller things only as texture in a cluster (pebbles, tufts).
- Nothing taller than 4.5 m near the paths (trees, buildings), so nothing hides the player, plots or targets from the camera.

## 3. Asset strategy

1. **KayKit (Kay Lousberg, CC0) first**: same artist as the characters. 13A uses Forest Nature, Medieval Hexagon, Resource Bits and Halloween Bits (free tiers). See `docs/ASSET_CANDIDATES.md` for every pack evaluated and `ASSETS.md` for what is committed.
2. **One material for all of them**: `presentation/art/kaykit_winter.gdshader` reads a pack's atlas and grades it (section 4). Packs with different summer palettes come out as one winter world.
3. Kenney and Quaternius stay as fallbacks only: their shapes and shading differ visibly from KayKit (flatter, no bevels), so mixing them would show. Use only where KayKit has nothing, and grade them through the same material.
4. **No fit** (KayKit free tiers have none): geothermal machinery, insulated pipes and relays, the ice-fishing station, conifers in winter colours. Proposals in `docs/ASSET_CANDIDATES.md` (kitbash first, commission brief otherwise). Never a silent fallback to primitives.

## 4. Palette

Hex values are sRGB. Shader parameters that hold them are named.

**Wilderness**

| Use | Hex | Where |
|---|---|---|
| Snow (lit) | `#DFE8F3` | ground `snow_color`, prop `snow_color` `#E6EFFC` |
| Frost glint | `#CFE6FF` | ground `frost_color` |
| Pine needles | `#295757` (x brightness) | `foliage_teal` with `pine_recolor = 1` |
| Bark, logs | atlas brown, saturation 0.6, tint `#DBEDFF` | default grade |
| Rock / slate | atlas grey x tint `#DBEDFF` | default grade |
| Dead snags | atlas brown graded | `bark` variant |
| Night background | `#1A1F2E` | environment |
| Fog (clear) | `#333F5C`; heavy snow and blizzard from `data/weather/` | environment |

**Settlement warmth**

| Use | Hex |
|---|---|
| Firelight | `#FF9A4D` (energy 2.6, flicker 0.85 +- 0.16) |
| Lantern / window light | `#FFA85C` |
| Flame | `#FFB04A` core into `#D9300D` |
| Berries (harvestable food) | `#C2413A` |

**Ground states** (existing thaw shader, colours only)

| State | Hex |
|---|---|
| Frozen (deep snow) | `#DFE8F3` |
| Slush band | `#8E9CA3` |
| Thawed earth | `#6A5440` |
| Thawed grass | `#5D7046` |
| Road (old road) | `#806E57` (unchanged) |

**Danger** (unchanged, already in the game): frost line lost `#E6333F`, heat short `#F24040`, heated `#FF9E40`. Rule: red only for loss or danger; amber only for warmth and the player's own things.

**UI** (extends `assets/ui/frostline_theme.tres`): panel `#131A25`, card `#1C2533`, raised card `#293445`, text `#DBE6F0`, accent amber border `#E0A85C`, cool border `#9EBDDB` at 14-30 % alpha.

## 5. Scale

Characters are 1.7 m (player) and 1.6 m (settlers). Everything is sized to them; gameplay distances (reach, radii, plot spacing) stay in metres and do not change.

| Thing | Size | KayKit scale |
|---|---|---|
| Door | 2.0-2.2 m tall | Medieval Hexagon x 3.4-3.5 |
| Cottage (shelter) | 2.7 x 2.9 m footprint, 3.2 m to the ridge | `building_home_A` x 3.4 (fits the 1.9 m plot radius) |
| Crate / barrel | 0.7 m | Hexagon x 3.5 |
| Log, firewood | 0.5-0.6 m long at the fire, 1.35 m stacked | Resource Bits x 0.42 / x 0.62 |
| Harvestable pine | 4.4 m (x prop scale 0.8-1.3) | Halloween pine fitted to 4.4 m |
| Harvestable boulder | 1.0-1.3 m | Forest `Rock_3_E/F` x 1, `Rock_3_G` x 0.7 |
| Sapling (decoration) | under 2 m | Halloween pine x 0.3-0.45 |
| Tools in hand | as KayKit Adventurers | unchanged |

## 6. Rules

**Environment and readability**
- Clusters and clearings, never uniform scatter: decoration density follows a low-frequency noise (dense groves, open snow fields), seeded so it is the same every run.
- Decoration never sits within 0.9 m of a gameplay object and never inside a plot or the spawn clearing.
- Thawed vegetation (grass) only inside thawed ground, thickest just inside the frost line, so pushing the frost line outward visibly greens the edge.
- Terrain rule (spec, brief): collision stays flat. Unevenness comes from collision-free drift meshes and, in 13B, from visual ground displacement and hills beyond the walls.
- 13B (`presentation/environment/terrain.gd`):
  - **Snow relief:** at most 0.2 m, zero within reach of anything usable (nodes 1.8 m, plots 3.5 m, depot and fires 2.5 m, survivors 1.8 m, caches 2.2 m, landmarks 5.5 m, roads, the lake, the spawn clearing), rising over 2 m beyond that. It is snow: it melts flat across the slush band where the ground thaws (shader, `thaw.gdshaderinc`), and decoration standing on it sinks with it.
  - **Hills beyond the walls:** from 46 m, up to about 9 m, higher behind the scene (x−, z−, the pass). On the camera's side (+x, +z) nothing rises above 0.6 m per metre beyond the wall, so the play area is never hidden. Steep faces show rock.
  - **Decoration:** placed at least 1.2 m clear of anything usable. Each area has its own props: northern forest denser snags and saplings, logs at the logging outpost, debris at the research station, a pebble field at the pass, low snow mounds along the lake shore.
  - **Thawed grass:** grows only inside the frost line, thickest within about 2.6 m of it, and is rebuilt when the thawed circles change.

**Buildings**
- Built from KayKit pieces, footprint inside the plot circle, door facing the camp centre or the camera.
- Snow on every roof (the material does it). A heated building gets warm light at its door/windows; a frozen one does not (13C).
- Static props of one building are merged into one mesh per construction stage in 13C (the showcase keeps them separate: 56 draw calls for three buildings, see 9).

**Materials**
- All KayKit environment meshes use `kaykit_winter.gdshader`, one material per pack atlas and variant. Variants: default, `pine`, `bark`, `building`, `shrub`, `drift`, `thawed_grass`, `frozen_grass`, `lit`.
- Maximum **12 environment materials** in a frame (4 atlases x 3 common variants). Vertex colours only where already used (procedural pines, characters).
- Diffuse Lambert, no specular, roughness 1: matte snow and wood. Faceting comes from the models.

**Textures**
- Only the packs' gradient atlases (1024 px; can be downsampled to 128 px for mobile). No photo textures, no normal maps.

**Snow coverage**
- Snow on faces whose world normal points up (`snow_from`: 0.35 default, 0.12 roofs, 0.5 pine tiers, 0.55 bark, 0.8 shrubs), broken up by world-space noise.
- Thawed ground melts the snow off what lies on it, up to about 1.6 m: roofs and pine tops keep their snow.
- Drifts are rounded KayKit rocks flattened to 0.3 m and fully snowed; on the lee side (south-east) of trees, rocks and walls.

**Lighting**
- Keep 5B: moonlight `#B3C7FF` energy 0.7 with shadows, ambient 0.4, filmic tonemap, fog per weather. Not uniformly dark: the snow stays the brightest surface in the frame.
- Warmth is local and amber: every lit fire, lantern and heated door has an omni light (range 3.5-7.5 m). Frozen areas get none, so they read as dangerous by contrast alone.
- Heavy snow darkens and fogs the frame (weather data) but the camp's lights must still read at 1280x800.

## 7. Harvestable vs decorative

At a glance, without a label:

| Harvestable (has collision and an id) | Decorative (never) |
|---|---|
| Full-size pine, 3.5-5.7 m, dark teal with snowy tiers, trunk visible | Saplings under 2 m; grey dead snags with no needles |
| Boulder 1-1.3 m, slate with a snow cap | Pebbles under 0.45 m; flattened all-white drifts; cliffs only beyond the walls |
| Berry bush: green showing (little snow) and red berries | Snowy shrub clusters, mostly white |
| Plots and buildings: footprint ring, warm when lit | Fences, crates and logs inside the camp only as part of a building |

The focus ring and prompt (QOL-B) stay the final confirmation.

## 8. UI and icons

Extend, do not replace: `frostline_theme.tres` type variations, the SVG icons in `assets/icons/` read through `Icons`, Godot's default font at the theme sizes until a font is chosen. Icons: flat two-tone shapes on the palette above, 2 px outline in `#131A25`, legible at 24 px. Warnings never by colour alone (icon + word). Full UI work is 13E.

## 9. Animation principles

Build on Character B: gait from measured speed, tools locked to the strike cycle, one-shots for events. Environment motion is slow and sparse: flame flicker, smoke rising and drifting with the wind, snowfall. No idle wobble on buildings or trees. Particle colours: tint through the material (`albedo_color`); per-particle colours arrive dark in this setup (DEVELOPMENT_LOG.md, 13A), so fades are done by size.

## 10. Performance budgets

Spec 5.1: 60 fps at 1080p on Iris Xe class graphics, under 300 draw calls, under 150k triangles. Counts below are per frame at 1920x1080 including the shadow pass (that is what `RENDERING_INFO_TOTAL_*` reports and what the perf probe measures).

**Baseline before 13A** (perf probe, GTX 1660 Super, not yet measured on Iris Xe): Region 1 fully built during a Cold Surge 336 draw calls, 74k primitives, 414 fps; 50 workers 461 draw calls, 636k primitives, 153 fps. **Both are already over the draw-call budget, and 50 workers are 4x over the triangle budget** (characters are 7-9k triangles each, plus their shadow).

**Showcase measured** (campsite view, clear weather): 159 draw calls, 76k primitives. Per category: buildings 56 / 26.0k, gather nodes 50 / 15.9k, decoration (MultiMesh) 42 / 14.1k, characters (2) 4 / 19.5k, terrain 4 / 0.6k, VFX 3 / 0.2k. The current game at the same view: 155 draw calls, 49.5k primitives.

**Measured 13B** (`tools/terrain_preview.tscn`, 1280x800, clear, 11 views of the real level):
- Terrain and decoration together: 31-40 draw calls and 14-29k primitives per view, inside the combined 50 / 30k of the two budgets below.
- Whole frames: 72-190 draw calls and 36-90k primitives.
- Everything beyond the walls casts no shadow. The moon's shadow pass covers about 60 m whatever the view, so splitting those pines per side only added draw calls.

**Proposed budgets** (any single view of Region 1, 1080p, shadows included):

| Category | Draw calls | Primitives | How |
|---|---|---|---|
| Terrain (ground, lake, drifts merged per area, hills) | 10 | 10k | one ground mesh; drifts as MultiMesh |
| Vegetation and rocks (gather nodes) | 70 | 30k | 318-triangle pines; per-node meshes (gameplay needs them individual) |
| Decoration | 40 | 20k | one MultiMesh per model, shared materials |
| Buildings | 50 | 35k | one merged mesh per building and stage |
| Characters | 30 | 40k | LOD/impostors far from the camera; 13G must solve the 50-worker case |
| VFX (fire, smoke, steam, weather, overlays) | 20 | 5k | CPU particles, few emitters |
| UI and world labels | 30 | 5k | |
| **Total** | **250** | **145k** | leaves 50 draw calls of margin |

Measure at the end of every subphase with `tools/perf_probe.tscn` (both scenarios) and the showcase's category measurement; stop and report when over.
