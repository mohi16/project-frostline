# Asset licensing register

| Asset | Path | Source | License |
|---|---|---|---|
| Placeholder geometry (trees, rocks, player, ground, buildings, stove, dropped pack) frost vignette and thaw ground shaders, faceted pine mesh (generated in code), snowfall particles | `game/`, `presentation/` | Godot primitive meshes, made in-project | Original |
| Placeholder sounds (chop, stone hit, forage, pickup, deposit, delivery, completion, cancel, death, heartbeat, cold warning, surge warning/arrival/recovery) | generated at runtime by `presentation/audio/placeholder_sfx.gd` and `weather_audio.gd` | Procedural, made in-project | Original |
| Resource and heat icons (wood, stone, food, heat) | `assets/icons/*.svg` | Hand-written SVG, made in-project | Original |
| Wind ambience loop | generated once at runtime by `presentation/audio/weather_sfx.gd` | Filtered noise, made in-project | Original |
| KayKit Character Pack: Adventurers 2.0 (Free tier): Rogue_Hooded, Rogue, Ranger characters (embedded atlas) and the one-handed axe (held and stowed tool) | `assets/characters/kaykit/characters/`, `assets/characters/kaykit/tools/` | Kay Lousberg, https://kaylousberg.itch.io/kaykit-adventurers, downloaded 2026-12-06 | CC0 1.0 (License.txt in the download). Changed at runtime only: parts merged into one mesh, the rogue's face mask left out, cloth recoloured per look (`presentation/character/character_visual.gd`) |
| KayKit Character Animations 1.1 (Free tier): Rig_Medium General, MovementBasic, Tools, Simulation | `assets/characters/kaykit/animations/` | Kay Lousberg, https://kaylousberg.itch.io/kaykit-character-animations, downloaded 2026-12-06 | CC0 1.0 (License.txt in the download). Unchanged; idle clips set to loop at runtime |
| GUT addon incl. its fonts and icons | `addons/gut/` | https://github.com/bitwes/Gut release v9.7.1 | MIT (fonts: see `addons/gut/fonts/`, SIL OFL) |

Third-party game assets: the KayKit packs above (CC0). Binary assets (`.glb`, `.bin`, `.png`) go through Git LFS.
