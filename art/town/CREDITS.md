# Town textures

All four textures are CC0 1.0 (public domain) from ambientCG
(https://ambientcg.com). ambientCG releases every asset under CC0, so no
attribution is required. This file records the source, so the licence is easy to
check.

| File | Source page | Direct download | Licence | Downloaded |
|---|---|---|---|---|
| `wall.jpg` | https://ambientcg.com/view?id=Plaster001 | https://ambientcg.com/get?file=Plaster001_1K-JPG.zip | CC0 1.0 | 2026-12-09 |
| `door.jpg` | https://ambientcg.com/view?id=Door001 | https://ambientcg.com/get?file=Door001_1K-JPG.zip | CC0 1.0 | 2026-12-09 |
| `street.jpg` | https://ambientcg.com/view?id=PavingStones151 | https://ambientcg.com/get?file=PavingStones151_1K-JPG.zip | CC0 1.0 | 2026-12-09 |
| `roof.jpg` | https://ambientcg.com/view?id=RoofingTiles013A | https://ambientcg.com/get?file=RoofingTiles013A_1K-JPG.zip | CC0 1.0 | 2026-12-09 |

ambientCG licence page: https://ambientcg.com/license

The four files are the colour (albedo) map of each download, re-encoded as JPEG
quality 88 and kept under 1 MB. The door map is 512 x 1024, the others are 1024 x
1024.

## Shaders

- `scenes/exploration/shaders/town_wall.gdshader` uses `wall.jpg`.
- `scenes/exploration/shaders/town_door.gdshader` uses `door.jpg`.
- `scenes/exploration/shaders/town_street.gdshader` uses `street.jpg`.
- `roof.jpg` has no shader of its own: pass it to `town_wall.gdshader` as `tex`
  for roof faces.

The materials in this folder (`town_*_material.tres`) bind each shader to its
texture, so a scene can load a material instead of wiring uniforms.
