# Prior art: what already solves exploration tracking on Forever?

Research for [#5](https://github.com/hyetigran/explore_azeroth_addon/issues/5). Investigated
2026-12-16 against primary sources (CurseForge project pages, GitHub repositories, raw `.toc` and
Lua/Python source). Secondary roundups are labelled where used.

## Question

Which addons already track exploration or draw map overlays on Forever, and what do they get right
or wrong? Specifically: does anything already do unexplored-area pins or shading; how do existing
overlay addons handle the **minimap**; which map/pin libraries have working Forever builds; and has
anyone solved the **Target Point** problem ("where exactly do I stand to reveal this area")?

## Answer in one paragraph

The Forever exploration-addon space is **crowded and mature**, not empty. At least nine shipping
addons already draw unexplored areas, and several already compute a per-area "where to go" point.
The single most important finding is that
[openmap](https://github.com/openmap-world/openmap)'s `OpenMap/Data/Forever/Explore.lua` is an
**MIT-licensed, Forever-built dataset that already contains exactly what #13 scoped as a new
component**: per-overlay areaIDs, a polygon outline of the revealing ground, and an x/y "where to go
to explore it" point derived from terrain — plus the generator (`tools/map-data/explore.py`) that
produced it. Minimap *pin* drawing is a solved library problem (HereBeDragons-Pins-2.0, BSD,
`## Interface: …16001…`). Minimap *line* drawing has no native support but is long-solved in
practice by Routes (All Rights Reserved — study only, do not copy) and is shipping on Forever in
Shortest Path Forever (GPL-3.0). The remaining genuine gap is narrow: **persistent pins for *all*
unexplored areas on the minimap, plus a budgeted multi-stop minimap Trail**, under a permissive
licence. That gap is real but thin, and the honest recommendation is **contribute first, build
second** — see [Recommendation](#recommendation).

**Confidence: medium-high.** Every licence, `.toc` interface number, and dataset claim below was
read from a primary source (repo file or project page). Runtime behaviour claims come from project
descriptions and READMEs, not from in-game testing; none of this was verified on a live client.

## Inventory

Licence is load-bearing: this project is MIT and cannot absorb GPL-3.0 or All-Rights-Reserved code.
"Forever build" means a `.toc` declaring interface `16001` or a CurseForge file tagged Forever /
1.60.1, read first-hand.

| Addon | Source | Licence | Forever build | What it actually does |
|---|---|---|---|---|
| **openmap** | [openmap-world/openmap](https://github.com/openmap-world/openmap) | **MIT** (`LICENSE`: "Copyright (c) 2026 OpenMap contributors"); shipped map art explicitly carved out as Blizzard's | Yes — ships `OpenMap/Data/Forever/` | Seamless Vanilla-art world map. Optional "Show places to explore": gold outline of each unexplored piece **plus a pin where to go**, per-zone counts when zoomed out. World map only. |
| **Uncharted** | [cody-dot-js/wow-forever-uncharted-addon](https://github.com/cody-dot-js/wow-forever-uncharted-addon) | **MIT** ("Copyright (c) 2026 Cody A Price") | Yes — `## Interface: 16001` | Dotted coloured outline per undiscovered area on the world map, hover fill, `9 / 14 (64%)` counter, discovery chat notice. Shift+right-click sets a **TomTom** waypoint at the area centroid. Bundled `Data.lua` + `tools/build_data.py` generator. No libraries, no minimap. |
| **Legacy Forever** | [cjber/legacy-forever](https://github.com/cjber/legacy-forever), [CurseForge](https://www.curseforge.com/wow/addons/legacy-forever) | **GPL-3.0-or-later** | Yes — v2.5.37-forever, game version 1.60.1 | Shades each undiscovered area **in its real shape** on the zone map; optional "Show where to discover areas" puts a **shield at the area's nearest edge**, click to travel there via Shortest Path Forever. 193K downloads, updated 2026-12-16. World map only. |
| **Shortest Path Forever** | [cjber/shortest-path-forever](https://github.com/cjber/shortest-path-forever), [CurseForge](https://www.curseforge.com/wow/addons/shortest-path-forever) | **GPL-3.0-or-later** | Yes — v1.53.0-forever | Journey planner across walking, flight paths, boats, zeppelins, lifts, the tram and portals. Draws **a line on the world map *and the minimap*** plus objective-tracker steps and an on-screen arrow; off-minimap destinations park on the rim. ~4.9M downloads. Requires QuestieDB. |
| **Explorer** (DrangedAddons) | [DrangedAddons/Explorer](https://github.com/DrangedAddons/Explorer) | **None stated** (no `LICENSE` file ⇒ all rights reserved by default). Bundles FarstriderLib (GPL-3.0) and AzerothGPS nav data (all rights reserved, by permission) | Yes — `## Interface: 16001`, v0.10.1 | World-map pin per uncredited Legacy Explore area (549 areas, 43 zones), read from the challenge's own ticks. **Route planner** — pins numbered and joined by a line, ordered by ground/road distance with faction-aware flight/boat/zeppelin/tram legs. `Data.lua` from wago.tools DB2 exports via `tools/build_data.py`. Pin = centroid of revealed region; README admits irregular shapes can be "a short walk from the pin". No minimap. |
| **Explorer Forever** | [CurseForge](https://www.curseforge.com/wow/addons/explorer-forever) (no public repo listed) | **MIT** (per project page) | Yes — flavor Forever, game version 1.60.1 | Spyglass button on world map opens a per-zone list of undiscovered areas with coordinates; hover pulses a glow + pin on the spot. Clicking sets **one** waypoint — "a pin on the world map and the minimap, and the arrow and distance on screen". Target point chosen as **the deepest point inside the drawn area, not the bounding-box centre**. 44 zones. 1.1K downloads, v0.1, 2026-11-17. |
| **ExplorersMap** | [LeuanNs/ExplorersMap-WoWForever](https://github.com/LeuanNs/ExplorersMap-WoWForever) | **Not stated for the addon itself**; `LICENSES/` holds third-party terms (openmap reveal data MIT, LibBabble-SubZone-3.0 MIT) | Yes (installs to `_forever_`; interface number not exposed on repo page) | Pin on every undiscovered area, 569 areas / 44 zones, tooltip with name/zone/coords/progress, `/emap` window with level-suitability guide and an on-screen arrow. Pin = **centre of the revealed map piece**; README tells the player to allow a 10–15 m margin and "walk around the spot". Generated `Data.lua` from **openmap's reveal data**. World map + OpenMap stitched map; minimap only as a launcher button. |
| **Exact Zone Explorer** | [CurseForge](https://www.curseforge.com/wow/addons/exact-zone-explorer) (closed source) | **All Rights Reserved** | Yes — 1.60.1, Interface 16001 | Claims "the exact discovery borders for all 43 Legacy Explorer zones (549 subzones)", drawing **subzone borders and numbered stops on the World Map *and Minimap*** as you travel, plus a compass arrow to the nearest undiscovered border with speed/ETA, terrain-aware routing, and ferry/lift/portal/flight legs. 319 downloads, v1.5.6, updated 2026-12-16. |
| **Veilmap** | [xElementzx/Veilmap](https://github.com/xElementzx/Veilmap), [CurseForge](https://www.curseforge.com/wow/addons/veilmap) | **GPL-3.0-or-later** | Yes — 1.60.1, v1.2.0 | Renders fog-of-war areas under a configurable tint so the map stays readable; draggable/resizable world map, coordinates. Ships "fog data for 84 maps / 1,073 overlays" + fog tooling. World map and Battlefield Map. No minimap behaviour described. 1.6K downloads. |
| **Leatrix Maps** | [CurseForge](https://www.curseforge.com/wow/addons/leatrix-maps) | **All Rights Reserved** | Yes — 1.60.43-forever | Reveals and optionally tints unexplored areas on world and battlefield maps. A "Show discovery button" (mountains icon) **outlines and numbers undiscovered areas**; stepping into one clears it from the list. 50.3M downloads, updated 2026-12-15. Minimap: only a minimap launcher button. |
| **OpenMapExploration** | [brandonhenness/OpenMapExploration](https://github.com/brandonhenness/OpenMapExploration) | **GPL-3.0** | Yes — interface `16001`, requires OpenMap v0.8.18+ | Companion that hides openmap's exploration dots and makes the outlined regions hoverable instead. Ships no data of its own. No minimap. README flags that in-game rendering is still untested. |
| **OpenMapPlus** | [merthanmerter/OpenMapPlus](https://github.com/merthanmerter/OpenMapPlus) | **Not stated** (no `LICENSE`) | Targets Forever; interface number not exposed | OpenMap extras including "places to explore" faint outlines with per-zone counts, boats/zeppelins live **on world map and minimap**, cave marks on the minimap. Bundled `ExploreData.lua` of unstated provenance. |
| **Wayfinder** | [saad780/Wayfinder](https://github.com/saad780/Wayfinder) | Not checked | Yes (Forever map addon) | Continuous map blending minimap terrain art, bright where explored and darkened where not, with rounded fades. **Fog-of-war presentation, not area tracking** — no per-area criteria, no target points. Minimap tiles sourced from client WDT files via wago.tools. |

### Libraries with working Forever builds

- **HereBeDragons** — [Nevcairiel/HereBeDragons](https://github.com/Nevcairiel/HereBeDragons).
  `HereBeDragons.toc` reads `## Interface: 11509,16001,20506,50504,120100,120105` and
  `## X-License: BSD`. **Forever is supported upstream, and BSD is MIT-compatible.**
  `HereBeDragons-Pins-2.0.lua` is a full minimap-pin engine: it handles rotating minimaps
  (`GetCVar("rotateMinimap")`), indoor/outdoor zoom, minimap shape tables, scale changes, and reads
  `C_Minimap.GetViewRadius()` where available. No successor library was found; HBD is still the
  current answer.
  - Caveat, from a [Wayfinder PR](https://github.com/wyomarus/Wayfinder/pull/8) (secondary, via
    search summary — **unverified first-hand**): a *vendored* HBD-2.0 snapshot that only indexed map
    IDs up to 2500 silently failed to resolve coordinates in newer zones. Pull current upstream, not
    an old copy.
- **TomTom** — used as an optional waypoint backend by Uncharted. Forever build not verified here.
- **Routes** — [Nevcairiel/Routes](https://github.com/Nevcairiel/Routes).
  `## Interface: 120105, 120107, 11509, 50504, 20506, 16001` — **has a Forever build** (CurseForge
  lists a "WoW Forever" file for v1.9.1, 2026-11-18). **Licence on CurseForge: All Rights
  Reserved**, and the repo has no `LICENSE` file. Technique reference only — its code must not be
  copied into an MIT addon.

## The minimap question

This is where the project's claim to exist is strongest, and it needs stating precisely.

**Minimap pins are a solved problem.** `HereBeDragons-Pins-2.0` (BSD) does exactly what v1 needs,
on Forever, today. Separately, the game's own single user waypoint renders on the minimap natively —
which is all that Explorer Forever's "a pin on the world map and the minimap" amounts to: one
waypoint at a time, not a persistent set.

**No open-licence addon draws persistent pins for every unexplored area on the minimap.** Every
MIT/GPL exploration addon surveyed above — openmap, Uncharted, Explorer, ExplorersMap, Legacy
Forever, OpenMapExploration, OpenMapPlus — draws on the **world map only**, and several say so
explicitly (Uncharted: "does no work while the map is closed"; OpenMapExploration: "No separate
window, minimap button, slash command"). The one addon that claims minimap borders *and* numbered
stops is **Exact Zone Explorer**, which is **All Rights Reserved and closed source** — so the
behaviour exists in the ecosystem but its implementation is unavailable and unverifiable.

**Minimap lines have no native support, and the workarounds are well documented.** Confirmed
first-hand in `Routes.lua`: `Routes:DrawMinimapLines(forceUpdate)`, a `SecureHook` on
`Minimap:SetZoom`, HereBeDragons zone-change callbacks, and a redraw loop commented
"only need 25 redraws/sec to perceive smooth motion anyway". Routes' own changelog history (via
CurseForge, secondary) records the two hard parts: shortening minimap lines by ~5 px so they do not
draw over the tracking blip, and scaling line width/gaps by the inverse of minimap scale.
A further constraint reported for FarmerRoutes (**secondary, search summary, unverified
first-hand**): `CreateLine` textures do not support `AddMaskTexture`, so clipping a line to the
minimap's circular edge requires a hand-rolled 2D circle-intersection test. On Forever,
**Shortest Path Forever already ships a working minimap route line** — GPL-3.0, so it is a
behavioural existence proof and a design reference, not a code source.

Net: v1's minimap pins are cheap (HBD-Pins). v2's dotted minimap Trail is the genuinely
differentiated piece, and its prior art is all either ARR (Routes, Exact Zone Explorer) or GPL
(Shortest Path Forever).

## The Target Point question

Partly solved, by at least four different heuristics, and the field has already discovered the same
failure mode this project anticipated with **Override**.

| Approach | Who | Note |
|---|---|---|
| Centroid of the revealed map piece | Explorer (DrangedAddons), ExplorersMap | Both READMEs admit it misses on irregular shapes — "a short walk from the pin", "allow a margin of about 10 to 15 m", "walk around the spot". |
| Pole of inaccessibility — "the deepest point inside the drawn area rather than a bounding box center" | Explorer Forever | Closest in spirit to a computed **Target Point**. |
| Middle of the *ground* that reveals the area, from terrain | **openmap** | Strongest: computed from terrain, not from map art. See below. |
| Nearest **edge** of the area to the player | Legacy Forever (shield marker); Exact Zone Explorer (compass to "the nearest undiscovered border") | Optimises travel rather than certainty of trigger. |

Nobody ships hand-authored per-area **Override**s. That, and budget-aware multi-stop ordering, are
unclaimed.

### openmap's `Explore.lua` — the find that matters

Read first-hand from
[`OpenMap/Data/Forever/Explore.lua`](https://raw.githubusercontent.com/openmap-world/openmap/main/OpenMap/Data/Forever/Explore.lua)
(80 KB, generated for build 1.60.1.70245). Its own header:

```
--   achievements[id] = { uiMapID, art }
--   pieces[art]["w:h:x:y"] = { achievement, { areaID, ... }, x, y, outline, indoor = true }
--     x, y: where to go to explore it, on its zone's map (0..1): the middle of the ground that explores it
--     outline: that ground's edges, loops split by spaces; ... base 64 ...
--     indoor: none of its ground is outdoors (a cave, a building): x, y is its piece's middle, and
--     there's no outline
-- Generated by tools/map-data/explore.py from the game's tables and terrain (build 1.60.1.70245)
```

So the MIT dataset already carries, per revealable piece: the achievement, **the areaIDs**, a
**Target Point**, a **polygon outline**, and an indoor flag marking exactly the cases where no
honest target point exists. The generator
[`tools/map-data/explore.py`](https://raw.githubusercontent.com/openmap-world/openmap/main/tools/map-data/explore.py)
confirms the #3 join key in its own comments, read first-hand:

```
#   1. the achievements: every Achievement titled "Explore ..." whose criteria (CriteriaTree, walked down
#      from Achievement.Criteria_tree) are of type 43, "reveal a world map overlay": each one's Asset is a
#      WorldMapOverlay, ...
```

and in code: `overlays = {r["ID"]: r for r in table("WorldMapOverlay")}` with
`[overlays[c["Asset"]] for c in leaves(a["Criteria_tree"]) if c["Type"] == "43" ...]`. It also
encodes the correctness traps #13 flagged — overlay→old-art remapping where a zone was redrawn
("old art is the zone's whose own art has overlays for most of the same areas"), an explicit
`AreaID_0..3` semantics note ("an overlay counts as explored once any of its areas is"), and the
rule that child areas (`AreaTable.ParentAreaID`) do not count.

This directly affects #13's "generate our own" decision: **the method reference is better than
assumed — it is a finished, licence-clean, Forever-built artefact**, and ExplorersMap already
consumes it as a downstream dependency rather than regenerating. Regenerating from wago.tools
remains the right call for freshness and for carrying the project's own **Override** layer, but
openmap's output is a ready baseline and a correctness oracle to diff against.

## Confirming or refuting the pre-existing unverified leads on #5

| Lead as posted | Verdict | Evidence |
|---|---|---|
| `DrangedAddons/Explorer` is the closest match: criteria type 43, overlay-ID-keyed data | **Partly confirmed, partly refuted.** The addon is real and substantial (Forever `16001`, v0.10.1, 549 areas, full route planner). But its README **never mentions criteria type 43 or `WorldMapOverlay.ID`** — it reads the Legacy challenge's own ticks and describes its inputs only as "the challenges' criteria and the map overlay each one stands for". It is **not** the closest match either: openmap's `Explore.lua` is. **New and material: it has no `LICENSE` file** (⇒ all rights reserved) and bundles GPL-3.0 FarstriderLib plus all-rights-reserved AzerothGPS nav data. Unusable as a code source. | [repo](https://github.com/DrangedAddons/Explorer), `Explorer.toc` read raw |
| `openmap` is MIT and ships dataset generator scripts and per-area "where to go" points | **Confirmed, and it understates the case.** MIT confirmed from `LICENSE`. Generator confirmed (`tools/map-data/explore.py`). "Where to go" confirmed verbatim from `Explore.lua`'s header — plus areaIDs, outlines, and an indoor flag. Type-43 → `WorldMapOverlay.Asset` confirmed in the generator source. | links above |
| `Veilmap` is GPL-3.0, the only dataset bundling areaIDs *and* hitRects with geometry | **Licence confirmed; the dataset claim is refuted.** GPL-3.0-or-later confirmed on CurseForge. But Veilmap ships *fog* data — "84 maps / 1,073 overlays" for tinting — and nothing on the project page describes areaIDs or hitRects. The addon bundling areaIDs **and** geometry **and** a target point is **openmap (MIT)**, not Veilmap. Veilmap is a fog-tint addon; it does not track achievement areas at all. | [CurseForge](https://www.curseforge.com/wow/addons/veilmap) |
| Leatrix dataset is All Rights Reserved; ruled out | **Confirmed.** CurseForge lists Leatrix Maps as All Rights Reserved. (The "actively DMCA-enforced" part was **not** independently verified here — treat as unconfirmed.) New: Leatrix Maps *does* have a Forever build (1.60.43-forever) and *does* outline and number undiscovered areas, so it is live prior art, not just a licence footnote. | [CurseForge](https://www.curseforge.com/wow/addons/leatrix-maps) |
| `lorekeepers-codex`, Azeroth Codex, WORLDSOUL CODEX, Yonder — lore/database addons, no unexplored-area computation | **Not confirmed — no evidence found.** Searches surfaced none of these four as WoW: Forever addons. Reporting nothing rather than inventing a result. Given the delegate's self-reported fabrication, treat these names as probably spurious. | — |
| "Explorer's Codex" is not a WoW addon (FFXIV/Dalamud cross-wiring) | **Confirmed by absence** — never surfaced in any search run here. Not chased. | — |

## What is unverified

- **No in-game verification.** Nothing here was run on a Forever client. Behaviour claims come from
  READMEs and project pages.
- **Exact Zone Explorer's claims** (exact discovery borders, minimap borders + numbered stops,
  terrain-aware routing) are from its CurseForge page only; it is closed source, 319 downloads, and
  11 days old. Unverifiable, and listing copy is marketing.
- **Routes' licence** is All Rights Reserved per CurseForge; the GitHub repo has no `LICENSE` file at
  all. If any Routes technique were ever wanted, that needs resolving with the author first.
- **Explorer Forever has no public repository**; its MIT claim rests on the CurseForge project page's
  licence field. Its "deepest point inside the drawn area" method cannot be inspected.
- **ExplorersMap / OpenMapPlus licences** are unstated in-repo. Unstated ≠ permissive.
- The **549/551 type-43 criteria resolving on Forever** figure quoted in #3/#13 was not re-verified
  here; openmap's generator was read, but not executed.
- The **FarmerRoutes `AddMaskTexture` limitation** and the **HereBeDragons map-ID-2500 vendoring
  bug** come from search summaries of PRs/changelogs, not from source read first-hand.
- [wowforeveraddons.com](https://wowforeveraddons.com/articles/best-map-addons-wow-forever) and
  mobalytics/mmonster roundups surfaced in search are **SEO listicles — weak evidence**, used only
  to seed candidate names, never as a source for any claim above.

## Technique worth borrowing

1. **Take openmap's `Explore.lua` shape as the dataset schema** — `pieces[art]["w:h:x:y"] →
   { achievement, areaIDs, x, y, outline, indoor }`. It is MIT, Forever-built, and already solves the
   areaID↔overlay↔achievement join. Diff any self-generated dataset against it as a correctness
   oracle.
2. **Compute the target point from terrain, not map art.** openmap uses "the middle of the ground
   that explores it"; Uncharted openly admits its art-derived outlines are "approximate" because
   "the game doesn't expose the actual discovery trigger boundary". Art-derived geometry is the
   weaker method.
3. **Ship an explicit `indoor` flag.** openmap marks pieces with no outdoor ground and degrades to
   the hit-box middle. That is the honest form of the problem this project calls **Override**.
4. **Uncharted's architecture**: `Core.lua` pure logic with zero game API calls, `Uncharted.lua` as
   the only boundary layer, tests runnable under plain LuaJIT against a fake API, dataset-validity
   tests, and a version-mismatch warning when the client reports areas absent from `Data.lua`. MIT,
   small, and directly reusable as a pattern.
5. **HereBeDragons-Pins-2.0 (BSD) for minimap pins** — rotating minimap, minimap shape, zoom and
   scale handling are already written. Do not hand-roll this.
6. **Minimap line mechanics** (study, do not copy from ARR/GPL sources): hook `Minimap:SetZoom`,
   redraw ~25×/sec, shorten lines ~5 px short of the tracking blip, scale width and dash gaps by the
   inverse of minimap scale, and clip to the circle manually because `CreateLine` has no mask
   support.
7. **Explorer's faction-aware transport legs** as a design spec for **Transport Link** — flight
   paths, boats, zeppelins, the tram, with an explicit rule against routes starting or ending in an
   enemy capital, and the client-side gotcha that known flight nodes are only readable while a
   flight master's map is open ("open one on each continent once").

## The gap, stated honestly

What no permissively-licensed addon currently does:

- Persistent pins for **all** unexplored areas **on the minimap** (not one waypoint at a time).
- A **budgeted** multi-stop **Trail** on the minimap — "30 minutes, show me a loop".
- Hand-authored **Override** target points as a correction layer.

What is already done well enough that rebuilding it is waste:

- World-map display of unexplored areas — shaded (Legacy Forever, Veilmap, Leatrix), outlined
  (Uncharted, openmap, OpenMapExploration), or pinned (openmap, Explorer, ExplorersMap, Explorer
  Forever). Four or more addons, several with large user bases.
- The dataset itself — openmap's MIT `Explore.lua` plus generator.
- Per-area "where to go" points — four independent implementations.
- Multi-stop routing with transport legs — Explorer, Shortest Path Forever (~4.9M downloads), Exact
  Zone Explorer.
- Minimap pin and minimap line *mechanics* — HBD-Pins (BSD), Shortest Path Forever (shipping on
  Forever).

## Recommendation

**Contribute first; build only the minimap layer, and only if contributing is refused.**

Explore Azeroth as specced is, feature for feature, ~70% a re-implementation of things that already
ship on Forever under workable licences. The differentiator is narrow and real — minimap pins and a
budgeted minimap Trail — but it is a *layer on top of* an exploration dataset, not a reason to
rebuild the dataset, the world-map display, or the routing.

Concretely, in order of preference:

1. **Propose minimap pins as a feature of openmap.** It is MIT, it already ships `Explore.lua` with
   target points, outlines and areaIDs, its "Show places to explore" is already a toggleable module
   (`OpenMap/Map/Explore.lua`), and it already blends minimap art into its map. Adding an HBD-Pins
   minimap layer there reaches 12.8M downloads' worth of users instead of starting at zero, and
   requires no new dataset, no new join logic, and no licence gymnastics. This is the highest-value
   path and should be tested before any code is written here.
2. **Failing that, build a small companion addon, not a map addon.** Depend on openmap's MIT
   `Explore.lua` (as ExplorersMap already does), add only: HBD-Pins minimap pins for unexplored
   areas, the **Override** layer, **Explore Mode**'s time budget, and the dotted minimap **Trail**.
   That is a few hundred lines on top of other people's correctness, it stays MIT-clean, and it is
   honestly differentiated. OpenMapExploration is the precedent for a companion addon that ships no
   data of its own.
3. **Do not** regenerate the dataset from scratch as a v1 deliverable before step 1 is answered.
   #13's generator work is sound as a long-term freshness plan, but it is currently scoped as if no
   licence-clean dataset existed, and one does.

Licence shortlist for anything absorbed: **openmap (MIT)**, **Uncharted (MIT)**,
**HereBeDragons (BSD)**. Everything else is GPL-3.0 (Legacy Forever, Shortest Path Forever, Veilmap,
OpenMapExploration), All Rights Reserved (Leatrix, Routes, Exact Zone Explorer), or unstated
(Explorer, ExplorersMap, OpenMapPlus) — readable for technique, not copyable.
