# Remaining Arena Audit and Improvements

This pass covers Neon City, Volcanic Cavern, and Pirate Island. Ironfall and Skyfall have separate redesign audits. Geometry references use the active `MapData.MAPS` entries in `maps/map_data.gd`.

## Change summary

| Map | Assessment | Implemented change |
|---|---|---|
| Neon City | Best-defined three-route climb of this group; no unmarked damaging gap. The split base floor drops onto a lower center catch platform, while the added mid-step gives the center route an intermediate landing. | Keep current 17-platform layout, center bridge, lower catch, and procedural sky. No new geometry change needed. |
| Volcanic Cavern | Hazard telegraphs and safe walk-around space are already authored, but the old west/east spawn halves overlapped near the center ledge. | Reassigned all 12 spawns to well-separated west/east lanes at equivalent stage heights; kept all 6 pickups and hazard coordinates unchanged. |
| Pirate Island | One red spawn began on the west summit, the top weapon spot favored that summit, and the 1500 px center deck had no breaks in its firing line. | Moved that spawn to the west approach step, paired summit weapon spots, and added two symmetric solid crates on the long deck plus matching summit cover. |

The annotated [three-map schematic](assets/remaining_maps_layout.svg) shows the current platforms, the changes, team starts, pickup positions, and Volcanic hazards.

## Neon City

**Flow and movement.** The active arena is 3400 × 1800. The lower basin has a 500 px split in the floor, but the short center bridge beneath the split catches falls; this is a recoverable rotation lane, not an unmarked pit to out-of-bounds. The 600 px center step at `(1400,1120)` provides a third ascent route between the center bowl and the upper ledges. The left and right high steps are separated, so a player holding one side cannot cover the entire map.

**Combat and spawns.** The two six-player spawn groups are on opposing halves. The central pickup at `(1700,1370)` remains the contested high-value rotation point. Floor cover and side shelves create close-range fights; the central ledges support rifle fights, with limited upper perches for sniper play. Grenades and rockets can punish groups in the narrow center bowl.

**Assets and hazards.** The branded background illustration contains drawn platform-like shapes; it remains excluded from live play behind the clean procedural gradient. The neon tile and small prop sprites are readable at their current scale. No damage hazard is configured; the center fall is recoverable on the catch bridge. Retain this behavior and do not imply a lethal electric pit with scenery alone.

**Keep decision.** Do not add clutter or extra platforms to the center bowl: the existing catch bridge and added step already resolve the route gap while preserving the city's open visual character.

## Volcanic Cavern

**Flow and movement.** The 3000 × 1500 arena has three elevation routes, a continuous upper traverse, and two clearly marked lava breaks across the base floor. Fire jets, ring, tornado, and summit trap remain on their authored platforms. The lava gaps are 250 px wide and are flanked by safe floor, retaining a clear jump/jetpack counter-route.

**Spawn fix.** Previously team A had starts around x=1300–1400 while team B had a start at x=1600, putting opposing players on the same central level only 200 px apart. The new west group uses x=300/600 at the base, x=450/850 at y=1246, x=600 at y=906, and x=950 at y=736. The east group uses mirrored safe platforms at x=2400/2700, x=2150/2550, x=2200 at y=906, and x=2050 at y=736. No spawn lies in either lava pool or fire-trap rectangle.

**Combat and balance.** The central upper shelf remains the main medium-range contest; the side ledges give shotgun/SMG routes, while short exposed summits support sniper taps without creating a long-range nest. The paired fire jets and lava gaps are the map’s signature risk/reward. Trap timings and damage are unchanged.

**Assets.** Basalt platforms (128 × 48 per the asset manifest) use a repeating authored texture, not a large image per ledge. Keep this scale. Lava/fire frames, embers, and the dark procedural gradient read as distinct layers; avoid adding orange backdrop shapes that could be mistaken for lava or walkable ledges.

## Pirate Island

**Spawn and pickup balance.** Red player 5 previously spawned at `(1150,566)`, directly on the west summit, while the corresponding east-side player started below it. That start is now `(950,736)` on the west approach step; blue’s matching-height start at `(2650,736)` stays. The summit weapon anchors now occupy both perches: `(1150,570)` west and `(2600,570)` east. The other weapon and power-up spots remain available across the base and mid routes.

**Combat flow.** The long center deck at y=940 spans x=900–2400, allowing excessive uninterrupted rifle/sniper sightlines. New crates at `(1300,940)` and `(2000,940)` are real solid cover and interrupt the firing line while preserving walk-around and jump-over routes. Matched summit crates at `(1240,600)` and `(2530,600)` keep the perch silhouettes and cover parity consistent. The deck remains a key rotation lane; it is no longer an empty runway.

**Hazards and assets.** Pirate Island has no configured damage hazards. Palms are pass-through dressing; crates, barrels, and columns have matching collision. The wooden platform tile and bright sky maintain strong platform contrast. Do not add decorative spikes or water unless their collision/damage behavior is also implemented.

## Cross-map review

| Criterion | Neon City | Volcanic Cavern | Pirate Island |
|---|---|---|---|
| Primary hotspot | Center bowl / mid-step | Upper center shelf and fire traps | Center deck and summit approaches |
| Alternate route | Left, center, right climbs | West/east stairs plus central traverse | West/east stair routes into central deck |
| Main power position | Short, separate top ledges | Exposed summit pairs | Paired summit perches |
| Main long-range risk | Center bowl line interrupted by tiers | Long upper spans around a hazard ledge | Center deck line interrupted by two crates |
| Spawn safety | Opposing halves far apart | Corrected west/east halves | No spawn begins at summit after change |
| Hazard clarity | No active hazard | Lava and timed flames telegraphed | No active hazard; props remain non-damaging |

## Asset and performance recommendations

- Keep authored platform strips and small transparent props at their current scale. The 128 × 48 themed tiles repeat efficiently; converting every asset to 1024² would increase memory without improving these on-screen surfaces.
- Keep `bg_neon` and `bg_volcanic` out of the playfield because their illustrated platforms can conflict with real collision. Keep them available for menu presentation where false gameplay cues do not matter.
- Added Pirate cover reuses the existing crate texture and collision path; no new texture loads, shaders, or particle systems were introduced.
- Keep hazard animation updates bounded to the existing trap nodes. Do not add per-platform animated scenery to these compact maps.

## Competitive assessment

The Volcanic spawn change removes an immediate cross-team contact point without reducing access to contested center lanes. Pirate’s mirrored starts and summit pickup access remove a free early high-ground advantage, and the two bridge crates give close-range weapons a way to approach the center without eliminating rifle lanes. Neon’s existing fall recovery and center step already support multiple routes; extra geometry there would add clutter without solving a remaining structural issue.

## QA status

Source review confirms the new spawn coordinates rest on existing platform tops, stay inside map bounds, and avoid the configured Volcanic lava/fire rectangles. Pirate summit pickups and added crates sit on existing platforms; the added cover is within world bounds. `git diff --check` was run. Godot was not available, so no runtime collision, screenshot, or multiplayer match testing is claimed. Check the drop-under routes, spawn safety at full room size, bridge crate clearance, and pickup overlap in an engine build before release.
