# Asset candidates (Phase 13A)

Packs evaluated for the Immersion update. Committed files are listed in `ASSETS.md`; everything else here is evaluation only. Downloads were made with the user's standing permission (free CC0 packs from Kay Lousberg, Kenney, Quaternius) on 2026-12-06, outside the repository. Nothing was purchased.

Licence check: every pack below says CC0 1.0 in its `License.txt` or on its official page. CC0 allows redistribution in a public repository; no attribution is required (Kay Lousberg asks for credit as a courtesy; ASSETS.md gives it).

## Packs

| Asset / pack | Creator | Source URL | Licence | Commercial use | Public-repo redistribution | Attribution | Download size | Files we would use | Measured cost (showcase) | Style fit |
|---|---|---|---|---|---|---|---|---|---|---|
| KayKit Forest Nature Pack 1.0 (Free) | Kay Lousberg | https://kaylousberg.itch.io/kaykit-forest | CC0 1.0 (License.txt) | yes | yes | not required | 6.4 MB | `Rock_3_*` boulders and drifts, `Rock_1_A-C` fire ring, `Bush_1_B-D`, `Grass_1_B`, `Grass_2_A-C`, `forest_texture.png` | rocks 84-320 tris, bushes 168, grass 40-100; MultiMesh decoration 42 draw calls in view | Same artist as the characters. Free tier has no conifers (its tall tree is broadleaf). Rocks `Rock_1/2` read as stacks and cubes at gameplay distance; `Rock_3` are the rounded boulders |
| KayKit Halloween Bits 1.0 (Free) | Kay Lousberg | https://kaylousberg.itch.io/halloween-bits | CC0 1.0 | yes | yes | not required | 5.6 MB | `tree_pine_orange_small/medium/large` (recoloured to teal), `tree_dead_small/medium`, `lantern_standing`; later `fence_broken`, `post_lantern` | pines **318 tris**, dead trees 184-216 | The only KayKit conifers in a free tier; tiered silhouette reads well with snow on the tiers |
| KayKit Medieval Hexagon Pack 1.0 (Free) | Kay Lousberg | https://kaylousberg.itch.io/kaykit-medieval-hexagon | CC0 1.0 | yes | yes | not required | 35.3 MB | `building_home_A_blue` (shelter), `crate_A/B_big`, `barrel`, `sack`, `tent`; later `building_home_B`, `building_lumbermill`, `building_stage_A-C`, `building_scaffolding`, `building_destroyed`, `wheelbarrow`, `fence_wood_*` | cottage 1011 tris; props 92-240 | Buildings sized for hex tiles (x 3.4-3.5 to character scale). Roof colours graded away by roof snow. Has construction stages that fit 13C |
| KayKit Resource Bits 1.0 (Free) | Kay Lousberg | https://kaylousberg.itch.io/resource-bits | CC0 1.0 | yes | yes | not required | 8.5 MB | `Wood_Log_A/B`, `Wood_Log_Stack`, `Wood_Planks_Stack_Small`, `Pallet_Wood_Covered_A`, `Stone_Chunks_Small`; later storage stock stacks (13C, read from the ledger) | log stack 3576 tris (heaviest prop; merge or LOD in 13C) | Ideal for the depot and lumber camp |
| KayKit RPG Tools Bits 1.0 (Free) | Kay Lousberg | https://kaylousberg.itch.io/rpg-tools-bits | CC0 1.0 | yes | yes | not required | 3.9 MB | later: `pickaxe` (replaces the placeholder in `ToolModels`), `saw`, `lantern`, `bucket_metal`, `rope_bundle_A`, `torch` | 466-1248 tris | No fishing rod |
| KayKit Space Base Bits 1.0 (Free) | Kay Lousberg | https://kaylousberg.itch.io/space-base-bits | CC0 1.0 | yes | yes | not required | 5.5 MB | candidate for the geothermal kitbash: `drill_structure`, `structure_low`, `containers_*` | not measured | Sci-fi white and orange; only usable recoloured and in parts |
| KayKit Holiday Bits 1.0 (Free) | Kay Lousberg | https://kaylousberg.itch.io/holiday-bits | CC0 per the itch.io page (no License.txt in the zip) | yes | yes | not required | 13.4 MB | none (Christmas props); maybe `christmas_tree_withoutLights`, `snowball_pile` | not measured | Too festive. Not recommended |
| Kenney Survival Kit, Nature Kit, Holiday Kit, Fantasy Town Kit | Kenney | https://kenney.nl/assets/survival-kit (and `/nature-kit`, `/holiday-kit`, `/fantasy-town-kit`) | CC0 1.0 (page) | yes | yes | not required | not downloaded | none planned | - | Flatter shading, no bevels: visibly different from KayKit next to the figures. Kenney's site gives download links only to its own page session (scripted download refused), so these were not downloaded; the user can fetch any one if wanted |
| Quaternius Stylized Nature MegaKit, Medieval Village MegaKit | Quaternius | https://quaternius.com (also https://quaternius.itch.io/medieval-village-megakit) | CC0 (stated on the pages) | yes | yes | not required | not downloaded | none planned | - | Hand-painted-look textures, different proportions from KayKit. Fallback only, not needed for 13A |

## By category

| Category | Recommendation |
|---|---|
| Winter pines | Halloween Bits pines, recoloured teal by the winter material, fitted to 4.4 m. Fallback: the game's own procedural faceted pine (already in the game) |
| Rocks and cliffs | Forest `Rock_3_*`: rounded boulders for harvestable rocks, the large ones as cliffs beyond the walls |
| Snow-covered vegetation | Forest `Bush_1` with roof-style snow (decorative), `Bush_1` with little snow plus berries (forage), `Grass_1` as frozen tufts |
| Wooden cabins | Medieval Hexagon `building_home_A/B` x 3.4 |
| Crates and barrels | Medieval Hexagon crates, barrels, sacks; Resource Bits pallets |
| Lumber camp props | Resource Bits logs, log stack, planks; Hexagon wheelbarrow and lumber mill parts; RPG Tools saw and axe |
| Fishing equipment | **No fit.** Kitbash: Hexagon `crate_open` + `bucket_water`, RPG Tools `bucket_metal` + `rope_bundle_A`, a fish rack from Resource planks, an ice hole ring from Forest pebbles; the rod from a stretched RPG Tools `torch` handle and a line. Commission brief if the kitbash does not read: "ice-fishing station, KayKit style (soft bevels, one gradient atlas), 3 x 3 m: plank platform on ice, rod holder with 2 rods, fish crate, ice auger, small windbreak; under 2k triangles; CC0 or work-for-hire with the right to publish in a public repo" |
| Campfire | **No single model.** Kitbash (done in the showcase): Forest `Rock_1_A-C` ring, three Resource logs, flame, smoke and a flickering light |
| Industrial pipes | **No fit.** Kitbash relays from Space Base `structure_low` legs + Resource `Fuel_A_Barrel` as the heat tank + a lamp; pipes as a simple bevelled tube mesh made in-project in the atlas style (a modelled asset, not a primitive). Or commission: "insulated heat pipe set: straight, bend, T, support, valve; KayKit style; under 300 tris each" |
| Geothermal machinery | **No fit.** Kitbash: Space Base `drill_structure` recoloured rust/steel over the hot spring, Hexagon well wheel, Resource barrels, steam and warm light. Commission brief as the signature building if the kitbash is not strong enough |
| Abandoned structures | Medieval Hexagon `building_destroyed` and `building_scaffolding`, Halloween `fence_broken` |
| Small decorations | Forest pebbles (`Rock_3_A-D` scaled down), grass tufts, Halloween dead trees and lanterns |

## Decisions for the user

- Approve KayKit as the single source (recommended) and the four packs used in the showcase.
- No purchases proposed. The paid KayKit tiers (for example Forest Nature EXTRA, 9.99 USD: more trees and rocks, 8 colour variants, modular terrain) would add variety but are not needed; listed only for your decision.
- Commissions: none yet. Fishing station, pipes and geothermal start as kitbashes in 13C; the briefs above are ready if they do not read well.
