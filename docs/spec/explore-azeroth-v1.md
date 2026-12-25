# Explore Azeroth v1 — build spec

Status: **ready to build**. Resolves [Write the Explore Azeroth v1 spec](https://github.com/hyetigran/explore_azeroth_addon/issues/11),
the destination of [Map: Explore Azeroth v1 spec](https://github.com/hyetigran/explore_azeroth_addon/issues/1).

Vocabulary is [GLOSSARY.md](../../GLOSSARY.md). **Area**, **Zone**, **Continent**, **Unexplored**,
**Pin**, **Target Point**, **Override**, **Explore Mode**, **Trail** and **Transport Link** are used
here exactly as defined there.

Every claim below that was established by a wayfinder ticket links to that ticket. Where this spec
*refines* a ticket's resolution rather than restating it, it says so in bold and gives the reason.

---

## 1. What v1 is

A standalone World of Warcraft: Forever addon that draws a **Pin** at the **Target Point** of every
**Area** the current character still needs for an exploration achievement, on both the world map and
the minimap, shown by default with a per-layer toggle.

That is the whole product. The player opens the map, sees where to go, goes there.

### 1.1 What v1 deliberately does not do

Each of these was ruled out by a decision on the map, not by running out of time. Do not add them.

| Not in v1 | Why |
|---|---|
| **No shading of unexplored areas.** | The game already greys them out. The missing information is *where to stand*, which is the Pin. (Decision 7) |
| **No Trail, no route planning, no ordering.** | Ordering Unexplored areas by visiting order **is** the route planner, which **is** Explore Mode (v2). An ordered interface in v1 would be v2's core with an empty body. ([the seam ticket](https://github.com/hyetigran/explore_azeroth_addon/issues/10), non-seam 4) |
| **No travel cost, no distances between areas, no Transport Links, no stubbed `cost` field.** `FlightData.lua` stays unvendored. | All computable in v2 from data already licensed, so its absence forces an addition, not a rewrite. ([the seam ticket](https://github.com/hyetigran/explore_azeroth_addon/issues/10), non-seam 5) |
| **No TomTom dependency and no arrow.** | v1 guidance is the Pin alone. (Decision 8) |
| **No `GetExploredMapTextures`, no map-art handling, no overlay/offset joins.** | v1 tracks criteria, not reveals; the texture path is abandoned outright. See §4. ([the art-join ticket](https://github.com/hyetigran/explore_azeroth_addon/issues/15)) |
| **No retail, Classic, Anniversary or multi-flavor support.** | Forever only. (Decision 1) |
| **No account-wide or cross-character view.** | Exploration state is per-character, confirmed in game. ([the account-wide ticket](https://github.com/hyetigran/explore_azeroth_addon/issues/12)) |
| **No achievements other than exploration.** | Out of scope on the map. |
| **No runtime dependency on OpenMap** (or any other addon) being installed. | Standalone was chosen explicitly. ([the build-vs-contribute ticket](https://github.com/hyetigran/explore_azeroth_addon/issues/14)) |

### 1.2 Acceptance

v1 is done when, on a live Forever client:

1. A character with partial exploration opens a zone's world map and sees one Pin per incomplete
   criterion in that zone, and none for completed ones.
2. The same Pins appear on the minimap, edge-floating when out of range.
3. Walking to a Pin reveals the Area, the criterion flips to complete, and the Pin disappears
   without a `/reload`.
4. Toggling `pins.worldmap` and `pins.minimap` independently hides and shows each layer, and the
   choice survives a relog.
5. All 43 zones resolve: no criterion anywhere is left without a Target Point. (`lua tools/verify-join.lua`
   proves this offline at build time — see §5.4.)

Item 3 is the product's premise and is **still unobserved** — see §12.

---

## 2. Platform and packaging

Established by [the packaging ticket](https://github.com/hyetigran/explore_azeroth_addon/issues/6).

- **Interface 16001** (client 1.60.1). Forever runs **Mainline UI architecture and most of the modern
  `C_*` API** — retail addon code is the reference, *not* Classic. Over a thousand retail interface
  globals were removed, so verify any global before relying on it.
- **Plain `ExploreAzeroth.toc`, no flavor suffix.** The `_Camelot`/`_Forever` suffixes exist only so a
  *multi-flavor* addon can ship divergent TOCs. If a suffix ever becomes necessary it must be
  **`_Camelot`**: both load in game, but `BigWigsMods/packager` globs only for `-Camelot`/`_Camelot`
  and would not see a `_Forever.toc`. (Caveat recorded on that ticket: `_Forever.toc` is the more
  common convention among shipped Forever addons, so re-check the packager's glob before ever adding
  a suffix. Moot while Forever-only.)
- **AddOns directory is `_forever_`** — `/Applications/World of Warcraft/_forever_/Interface/AddOns/`
  on macOS. Confirmed first-hand on the user's install. No Blizzard-authored page names it, so the
  README tells users to use Battle.net → cog → *Show in Finder* rather than hardcoding a path.
- **Forever's game type is internally `camelot`**, and the achievement window is reskinned as the
  **Legacy Challenges** panel (`ShowAchievementFrameForAchievement` routes to `ShowLegacyChallenge`).
  The achievement *data* layer is stock; `AchievementFrame` is not in its retail form. v1 never opens
  that window, so this only matters if a future version links to it.
- **Midnight-era "Secret Values"** restrictions apply on Forever and already break combat-log addons.
  Map coordinates are **not** affected: `MapDocumentation.lua` on the `forever` branch is
  byte-identical to retail's and carries no secrecy flag on any map return, and the live probe
  confirmed `type(x) == "number"` with arithmetic working.
  ([the Secret Values ticket](https://github.com/hyetigran/explore_azeroth_addon/issues/2))

### 2.1 TOC

```
## Interface: 16001
## Title: Explore Azeroth
## Notes: Marks unexplored areas so you can finish the exploration achievements.
## Author: hyetigran
## Version: @project-version@
## X-License: MIT
## SavedVariablesPerCharacter: ExploreAzerothCharDB
## SavedVariables: ExploreAzerothDB

Libs\Libs.xml
Data\Points.lua
Core.lua
Pins.lua
Options.lua
```

Two SavedVariables files, not one — see §8.

### 2.2 File layout

```
ExploreAzeroth/
  ExploreAzeroth.toc
  Core.lua           -- lifecycle, events, the Unexplored query
  Pins.lua           -- the two Pin layers
  Options.lua        -- the toggles
  Data/
    Points.lua       -- GENERATED: criteriaID -> zone, Target Point, name (§5)
    Overrides.lua    -- hand-authored Target Point corrections (§7); starts empty
  Libs/
    Libs.xml         -- load order for the externals
tools/
  check.sh           -- offline parse + dry run (exists)
  probe-harness.lua  -- stubbed WoW API (exists)
  verify-join.lua    -- proves the name join over a recorded run (exists)
  gen-points.lua     -- GENERATOR: emits Data/Points.lua (§5.3, to write)
  data/
    OpenMapExplore.lua   -- vendored OpenMap source data, generator input only
    OpenMap-LICENSE.txt
    criteria-dump.lua    -- one-off in-game dump of criterion names/IDs
docs/spec/explore-azeroth-v1.md
```

### 2.3 Dependencies

**HereBeDragons-Pins-2.0 is v1's Pin layer, embedded as a `.pkgmeta` build-time external**, not
vendored into this repo, so it is always current upstream — which also disposes of the stale-snapshot
hazard the prior-art research flagged. Declaring it a user-installed dependency was **rejected**:
dodging redistribution by making the player do the copying is a legal technicality bought with a
worse product. (Decision 12)

HBD's own `.pkgmeta` declares LibStub and CallbackHandler-1.0 as nested externals with
`enable-nolib-creation: no`, so the conventional shape is to ignore the nested copies and declare
all three ourselves:

```yaml
package-as: ExploreAzeroth
license-output: LICENSE
enable-toc-creation: no

externals:
  ExploreAzeroth/Libs/LibStub:
    url: https://repos.curseforge.com/wow/libstub
  ExploreAzeroth/Libs/CallbackHandler-1.0:
    url: https://repos.curseforge.com/wow/callbackhandler
  ExploreAzeroth/Libs/HereBeDragons:
    url: https://repos.curseforge.com/wow/herebedragons
    tag: latest

ignore:
  - ExploreAzeroth/Libs/HereBeDragons/LibStub
  - ExploreAzeroth/Libs/HereBeDragons/CallbackHandler-1.0
  - ExploreAzeroth/Libs/HereBeDragons/HereBeDragons-Migrate.lua
  - ExploreAzeroth/Libs/HereBeDragons/HereBeDragons.toc
  - tools
  - docs
  - prototype
```

HBD's root holds exactly `HereBeDragons-2.0.lua`, `HereBeDragons-Migrate.lua`,
`HereBeDragons-Pins-2.0.lua`, `HereBeDragons.toc`, `.pkgmeta`, `.luacheckrc`, `.editorconfig`
(verified against upstream `master`). `Libs.xml` loads: LibStub → CallbackHandler-1.0 →
`HereBeDragons-2.0.lua` → `HereBeDragons-Pins-2.0.lua`.

`repos.wowace.com/wow/herebedragons` is an equivalent alias in wide use. **Verify both URLs resolve
on the first packaging run** — this is the one external detail taken from third-party `.pkgmeta`
files rather than from a build we have run.

HBD declares Interface 16001, so it supports Forever.
([the prior-art ticket](https://github.com/hyetigran/explore_azeroth_addon/issues/5))

### 2.4 Release

- `BigWigsMods/packager` gained Forever support in **v2.6.0**; **v2.7.0** is current and `@v2` points
  there. It resolves `## Interface: 16001` to CurseForge flavor **Forever 1.60.1** (internal
  `gameVersionTypeID` **88568**) by itself — you never type the flavor. README support was never
  updated; the support is in `release.sh` only.
- **A new `.github/workflows/release.yml` on `push: tags: ["v*"]`.** The four existing workflows are
  label-triggered agent-factory workflows — no tag trigger, no build step, no artifact — and are
  **not reusable**. Carry over only the house conventions: the explanatory header, the
  work-job/token-job split, minimal per-job `permissions`. **`FACTORY_PAT` must not reach the
  release job.**
- Tokens are `CF_API_TOKEN` and `GH_API_TOKEN` (`CF_API_KEY`/`GITHUB_OAUTH` still work but are
  deprecated in source).
- **At least one file must be uploaded as Release type** or the project never syncs to the CurseForge
  app. Every file is moderated.

---

## 3. Licensing and attribution

Decision 9: public CurseForge release, **MIT**.

**Three places must agree**: a canonical `LICENSE` at the repo root, `## X-License: MIT` in the TOC
(ecosystem convention; the client ignores it), and the CurseForge project's License field. Plus
`license-output: LICENSE` so the zip carries it.

### 3.1 Third-party stanza (README)

Decision 11, as amended by [the HereBeDragons licence ticket](https://github.com/hyetigran/explore_azeroth_addon/issues/16):
**the bar is an affirmative grant, not a compliable one.** A published statement that we may
redistribute suffices even where the exact notice text has to be reconstructed from the named licence
family; silence is not a grant. **No copyright line is ever fabricated for an author who has not
named one.**

- **HereBeDragons / HereBeDragons-Pins-2.0** — "BSD, per upstream's `.toc`; upstream ships no clause
  text". HBD has never carried a licence blob in its history (zero across all 48 tags), and
  CurseForge's `/license` page renders the BSD 3-Clause template unfilled. What carries the decision
  is the **catalogue differential**: across 12 of Nevcairiel's projects the `.toc` field tracks a real
  per-project posture — BSD on his shared libraries, ARR on his addons, GPL v2 on Quartz — so the tag
  is deliberate, not boilerplate. **Invent no copyright holder.** Asking the author (GitHub Issues, or
  `X-eMail: h.leppkes@gmail.com` in the `.toc`) is a loose end that blocks nothing.
- **OpenMap** — MIT, "Copyright (c) 2026 OpenMap contributors", full text retained at
  `tools/data/OpenMap-LICENSE.txt` **and shipped in the addon** (see §5.2).

### 3.2 Licence-poisoned, do not read

**Leatrix Maps, Routes, Exact Zone Explorer, DrangedAddons/Explorer.** All publish All-Rights-Reserved
or nothing. Not read, not referenced, not used for inspiration, not even to check an API call.
(Routes is ARR notwithstanding an earlier reading of the HBD ticket that said otherwise.)

**No map art, ever.** OpenMap's code, data tables and tools are MIT, but the **map art is Blizzard's**
and is not covered by it. v1 vendors a data table and no textures.

### 3.3 Ruled out on licence

Veilmap (GPL-3.0 — copyleft would force this addon GPL, contradicting MIT), Leatrix (ARR, reportedly
DMCA-enforced), and any Wowhead or site scrape (their data is theirs, and it is the one route that
could plausibly get the addon pulled from CurseForge).
([the dataset ticket](https://github.com/hyetigran/explore_azeroth_addon/issues/13))

---

## 4. How Unexplored Areas are determined

This is the part the map spent the most tickets on, and the answer is much simpler than the route to
it. **Read it before writing any Lua, because the obvious implementation is the wrong one.**

### 4.1 v1 reads achievement criteria. It does not read the map.

Decision 6: the addon tracks **achievement criteria**, not every area that reveals on the map.
[The art-join ticket](https://github.com/hyetigran/explore_azeroth_addon/issues/15) then showed that
these are *not the same set*, and disagree in **both** directions — measured on a live client:

| zone | piece | revealed on map? | criterion complete? |
|---|---|---|---|
| Moonglade | Lake Elune'ara | **yes** | **no** |
| Wetlands | Grim Batol | **no** | **yes** |

So no texture-derived rule can be correct, however well it joins — and the exact-key join *was*
confirmed, 159/159 across 43/43 zones. It is right and unusable.

**Consequence: `C_MapExplorationInfo.GetExploredMapTextures` is not called anywhere in v1.** With it
go the `11xx`/`21xx` art generations, the 38-of-43 art remap, the offset-pair rule, the padding
mismatch, the client-side merging question, and `MapReveal`/`MapRevealCriteria` entirely. Every one of
those was a hazard on a path v1 does not walk. If you find yourself reasoning about map art, you have
taken the wrong path.

> The vendored `Data/README.md` currently documents the offset-pair rule and the padding mismatch as
> live correctness guidance. **It is stale and must be rewritten** as part of this build — the padding
> mismatch was an artefact of comparing against the wrong art generation, not a property of the
> client.

### 4.2 The rule

1. **Zone → achievement.** From the generated point table's zone index (§5.1), derived from OpenMap's
   `MapExplore.achievements[id] = { uiMapID, art }`. 43 per-Zone achievements.
2. **Enumerate criteria.** `GetAchievementNumCriteria(achievementID)` then
   `GetAchievementCriteriaInfo(achievementID, i)`, taking **return 3 (`completed`)** and **return 10
   (`criteriaID`)**.
3. **criteriaID → Target Point** via the generated table (§5).
4. **Draw a Pin** at every incomplete criterion's Target Point.

`GetAchievementNumCriteria` and `GetAchievementCriteriaInfo` are **untyped FrameXML globals absent
from the generated documentation** — which is precisely why they carry no Secret-Values annotation.
`criteriaType` is return 2 and `assetID` is return 8; v1 needs neither, since it no longer joins to
overlays.
([the achievements ticket](https://github.com/hyetigran/explore_azeroth_addon/issues/4))

### 4.3 Facts the query can rely on

From [the achievements ticket](https://github.com/hyetigran/explore_azeroth_addon/issues/4),
verified against Blizzard's published `forever` branch:

- **43 per-Zone explore achievements under two Continents, 549 type-43 criteria.**
- **Criteria live on the per-Zone achievements, never the Continent rollups.** The rollups (Eastern
  Kingdoms 62353, Kalimdor 62355) carry **type 8** criteria whose asset is the *child achievement id*.
  Never enumerate a rollup expecting areas.
- **No gating anywhere.** Not one criterion carries a `Modifier_tree_ID`; all 43 achievements are
  `Faction = -1`. So 100% is promisable to every character, and **the addon needs no
  unreachable-criteria concept.**
- Zones new to Forever carry their own achievements inside the existing rollups — Riverglades 62354,
  Mount Hyjal 62356, Shen'dralas 63684, plus a fourth new zone. The nine new dungeons have no explore
  achievements at all.
- **Zephras Isle has 20 overlays and zero scoring criteria.** It must produce no Pins. This falls out
  of the rule for free (no criteria → no Pins) but is worth an explicit test.
- **Progress is per-character, never account-wide**, stated by the in-game tooltip.
  ([the account-wide ticket](https://github.com/hyetigran/explore_azeroth_addon/issues/12))

### 4.4 Query shape

**Seam constraint 1 — the Unexplored query takes a zone as an argument, never reading the current
zone implicitly.** v1's natural shape is "the Pins for the map I'm looking at", because that is all it
needs; Explore Mode is inherently cross-zone, so a current-zone-implicit lookup makes v2 a rewrite.
The parameter costs nothing today.
([the seam ticket](https://github.com/hyetigran/explore_azeroth_addon/issues/10), constraint 1)

```lua
-- Returns an array of { criteriaID, name, x, y, overridden } for every incomplete
-- criterion in uiMapID. Empty array for zones with no explore achievement.
function ns.GetUnexplored(uiMapID)
```

No ordering is applied, and none is promised. The array's order is the criteria index order, which is
Blizzard's, which is arbitrary.

### 4.5 Refresh triggers

Register and re-run `GetUnexplored` for the affected zone on:

- `PLAYER_ENTERING_WORLD` — initial draw.
- `ZONE_CHANGED_NEW_AREA` — the minimap layer's zone changed.
- `CRITERIA_UPDATE` — the event that fires when a criterion completes. **This is what makes acceptance
  item 3 work without a `/reload`.**
- `ACHIEVEMENT_EARNED` — a zone finishing; clears its layer.
- The world map's own show/hide, to redraw for whatever zone the player panned to.

These are retail-shaped events and Forever runs the Mainline architecture, but **none of them is
confirmed to fire on Forever**. Confirming `CRITERIA_UPDATE` in particular is a §12 item — it is
cheap to test and acceptance item 3 depends on it. Fallback if it does not fire: re-query on
`ZONE_CHANGED_NEW_AREA` plus a low-frequency timer, which is strictly worse and should not be
written speculatively.

---

## 5. The data layer

### 5.1 What ships

**One generated file, `Data/Points.lua`**, plus the hand-authored `Data/Overrides.lua`.

```lua
ns.Points = {
  -- zone index: uiMapID -> achievementID
  zones = { [1426] = 627, [1429] = 776, ... },   -- 43 entries

  -- criteriaID -> { uiMapID, x, y, areaName }
  -- x, y are 0..1 zone-map coordinates, directly consumable by HBD-Pins.
  points = {
    [<criteriaID>] = { <uiMapID>, <x>, <y>, "<areaName>" },
    ...                                            -- 549 entries
  },
}
```

**The spec refines [the art-join ticket](https://github.com/hyetigran/explore_azeroth_addon/issues/15)
here.** That resolution said v1 vendors `Explore.lua` *plus* the generated point table. On the
established facts the generated table is self-contained — it carries the zone index, the coordinates
and the names, and nothing in v1 reads an `outline`, an `areaID`, an art id or a piece key — so
`OpenMapExplore.lua` (80 KB, mostly base64 outlines) becomes **generator input, living under
`tools/data/`, not shipped**. Reason: shipping 80 KB of outlines v1 never reads is dead weight, and
the smaller surface makes the runtime's independence from map art structural rather than merely
intended. This is reversible — if an **Override** workflow or a v2 feature wants the outlines, move
the file back into `Data/` and add it to the TOC. **OpenMap's attribution and MIT text ship either
way** (§5.2).

### 5.2 Attribution regardless

The shipped `Data/Points.lua` is *derived from* OpenMap's data, so attribution travels with it:

- A generated header in `Points.lua` naming OpenMap, the MIT licence, the upstream file, the fetch
  date, and the OpenMap build the data came from.
- `OpenMap-LICENSE.txt` **shipped inside the addon**, not only in `tools/`.
- The README's Third-party stanza (§3.1).

### 5.3 The generator

`tools/gen-points.lua`, run by a maintainer, output committed.

**Inputs:**

1. `tools/data/OpenMapExplore.lua` — vendored verbatim from
   `openmap-world/openmap`, `OpenMap/Data/Forever/Explore.lua` (MIT). Re-vendor by refetching so
   diffs stay readable; **never edit it**:

   ```sh
   curl -o tools/data/OpenMapExplore.lua \
     https://raw.githubusercontent.com/openmap-world/openmap/main/OpenMap/Data/Forever/Explore.lua
   ```

   Shape: `pieces[art]["w:h:x:y"] = { achievement, { areaID, ... }, x, y, outline, indoor = true }`,
   where `x, y` is **the Target Point** — "the middle of the ground that explores it", terrain-derived,
   in 0..1 zone-map coordinates — and `indoor` is a *named* field, not positional.
2. `tools/data/criteria-dump.lua` — **a one-off in-game dump**, committed. For each of the 43
   achievements it records every criterion's `criteriaID` (return 10) and name (return 1), and each
   vendored piece's `areaID`s resolved through `C_Map.GetAreaInfo`. Required because `criteriaID`s and
   criterion names are **static game data readable only from a client**. `tools/probe-harness.lua`
   and the committed `prototype/art-join-evidence/run-2026-12-25.lua` already demonstrate the shape;
   that run is a usable input today.

**The join — by area name, which no art generation touches:**

For each zone: build `trim(areaName):lower() → piece` over every `areaID` of every piece in the
zone's vendored art, then match each criterion by `trim(criterionName):lower()`, one piece per
criterion (first claim wins; a duplicate claim is an error, not a fallback).

Two hard requirements:

- **Trim area names.** Blizzard ships trailing whitespace — Felwood's `"Talonbranch Glade "`.
- **Ship the two-entry Azshara alias table**, criterion name → area name:

  ```lua
  local ALIAS = {
    ["legash encampment"] = "legashi encampment",
    ["timbermaw hold"]    = "blackmaw hold",
  }
  ```

With those: **549/549 criteria resolve to a Target Point across 43/43 zones.** All 391 incomplete
criteria on the probe character had coordinates.

**Geometric bridges were measured and rejected** — do not reintroduce one:

| bridge | coverage |
|---|---|
| exact offset pair | 457 / 549 (83.2%) |
| 1:1 greedy by rect-centre distance | 495 / 549 (90.2%) |
| Target Point containment in the live rect | unusable — 420 pieces hit *multiple* criteria |
| **criterion name → piece `areaID` names + 2 aliases** | **549 / 549 (100%), 1:1** |

The name join also recovers what geometry **structurally cannot**: **Stranglethorn's `Zul'Gurub`
criterion has no overlay piece in any art**, so every rect-based bridge missed it. Eastern
Plaguelands and Silithus had their art genuinely redrawn rather than re-tiled, producing "nearest"
matches 200–660 px away.

One more trap if anyone ever filters by achievement: **art 2168 spans two achievements** (Azshara ×18,
Felwood ×1), a genuine cross-zone piece. The criterion's own `achievementID` is authoritative.

### 5.4 The generator must fail loudly

`gen-points.lua` exits non-zero unless **549/549** criteria resolve across **43/43** zones. Anything
less is a data regression — a new zone, a renamed area, a re-fetched OpenMap file — and must be fixed
at build time, never papered over at runtime. `lua tools/verify-join.lua` already asserts exactly this
against a recorded run and should be kept as the generator's test.

### 5.5 Keeping it current

Forever grows laterally by design and will keep adding zones. A new zone means: refetch
`OpenMapExplore.lua`, re-run the in-game `criteria-dump` once, re-run `gen-points.lua`, commit.
**A regeneration story beyond "a maintainer chore" — CI automation, release-time generation — is
explicitly post-v1** and sits in the map's fog, not in this build.
([the build-vs-contribute ticket](https://github.com/hyetigran/explore_azeroth_addon/issues/14))

---

## 6. Pins

### 6.1 Both layers via HBD-Pins-2.0

- World map: `pins:AddWorldMapIconMap(ref, icon, uiMapID, x, y, ...)`
- Minimap: `pins:AddMinimapIconMap(ref, icon, uiMapID, x, y, ...)` with edge-floating on, so a Pin
  outside the view radius clamps to the rim rather than vanishing.
- Clear with `pins:RemoveAllWorldMapIcons(ref)` / `pins:RemoveAllMinimapIcons(ref)` on redraw.

Read the exact signatures from the embedded `HereBeDragons-Pins-2.0.lua` rather than from memory.

**The addon owns its icon frames.** HBD-Pins never pools minimap icon frames (the caller owns them)
and never rotates the icon texture, only its position. Pool them per layer and reuse across redraws.

### 6.2 Redraw, not mutate

**HBD-Pins has no move API, and mutating a pin's coordinates does not trigger a redraw.** Both of its
update paths are gated on `x ~= lastXY or y ~= lastYY or facing ~= lastFacing`. Re-adding is the
de-facto move, but it sets `queueFullUpdate`, which bypasses that gate and forces a full sweep over
**every HBD-Pins consumer's pins in the session** — the tables are library-wide.

For v1 this is a non-issue and in fact a simplification: **Pins are fixed.** They are added once per
(zone, criteria-state) and removed wholesale on refresh. Do not add a per-frame update path.
([the seam ticket](https://github.com/hyetigran/explore_azeroth_addon/issues/10), non-seam 6)

### 6.3 Tooltip

The Pin's tooltip shows the Area name from `Points.points[criteriaID][4]` and the zone's achievement
progress (`n/m`). Nothing else — no distance, no travel estimate (§1.1).

### 6.4 What is not yet known about world-map scale

**Pin presentation at scale on the world map is unresolved and is deliberately left open** — how many
Pins a continent-wide view implies, whether they cluster or filter by zone, and what that costs per
frame. It sits in the map's fog.

v1's position: **the world-map layer draws the Pins for one zone at a time, the zone currently shown.**
That is the smallest thing that satisfies §1 and it sidesteps the open question entirely. A
continent-wide view with 549 Pins is not in v1. Build it that way and measure before widening.

The *minimap* half of this question **is** answered: onscreen mark count is bounded by `view radius /
spacing`, not by how many marks exist — so the minimap layer scales regardless.
([the Trail ticket](https://github.com/hyetigran/explore_azeroth_addon/issues/9))

---

## 7. Overrides

**Override starts empty.** `Data/Overrides.lua` ships as an empty table with a comment explaining the
format. This is not a placeholder — it is the measured result.

[The Target Point ticket](https://github.com/hyetigran/explore_azeroth_addon/issues/8) audited **all
548** outlined pieces, not a sample:

| check | result |
|---|---|
| Target Point outside its own outline | **0 / 548** |
| point at the piece rect's centre (the undisclosed `indoor` fallback) | **0 / 548** |
| bare 4-point rectangular outline (no real terrain detail) | **0 / 548** |
| no outline at all | **1** — Undercity, the only `indoor` piece |
| clearance to nearest edge, median | **0.036 of zone width (~70–160 yd)** |
| clearance under ~15 yd | **1** — Far Watch Post, The Barrens |
| multi-loop pieces putting the point on the *smaller* blob | **3** |
| multi-loop pieces that are holes rather than archipelagos | **0** |

**The reframe the spec carries:** a piece reveals on entering **anywhere in its outline**, and the
median point has 70–160 yd of exploring ground around it. So the property v1 needs is that a Pin be
**reachable-into, not standable.** **An Override is for a point where no approach works at all** — not
for a point that is merely awkward.

Override is therefore populated **by players reporting a bad point**, never by pre-walking 549. The
README should say how to report one.

```lua
-- Data/Overrides.lua
-- A hand-authored Target Point for a single criterion, replacing the generated one.
-- Only for points where NO approach reveals the Area. Awkward is not broken.
ns.Overrides = {
  -- [criteriaID] = { x, y, "why" },
}
```

`GetUnexplored` applies an Override transparently and sets `overridden = true` on the returned entry
so it is visible when debugging.

If it ever is wanted, the six pieces the data flags, worst first: **Far Watch Post** (Barrens,
tightest clearance), **The Shimmering Flats** (Thousand Needles, worst centrality, 3 loops),
**Field of Giants** (Barrens, satellite blob), **Darnassus** (Teldrassil, satellite blob),
**Night Run** (Ashenvale, satellite blob, two areaIDs), **Undercity** (Tirisfal, the only `indoor`
piece). The residual failure modes — Z-axis reachability, water, the one indoor piece — have no API
and cannot be audited offline.

---

## 8. Settings and SavedVariables

**Seam constraint 2 — visibility is per-layer from the start**, not a bare boolean, and
**SavedVariables carries a schema version** so v2 extends rather than migrates. Decision 2 gives v1
one user-facing toggle; when Explore Mode draws a Trail the player may well want dots without a Pin on
every stop, and splitting a boolean later is a settings migration and a SavedVariables break.
([the seam ticket](https://github.com/hyetigran/explore_azeroth_addon/issues/10), constraint 2)

```lua
-- ExploreAzerothDB (account-wide: settings)
{
  schema = 1,
  pins = {
    worldmap = true,   -- shown by default, per decision 2
    minimap  = true,
  },
  -- v2 adds pins.trail here without touching schema 1's shape.
}

-- ExploreAzerothCharDB (per character: the reveal log, §9)
{
  schema = 1,
  log = { ... },
}
```

Two files because exploration state is per-character while a display preference is not, and because
the log must never be mixed into settings the player might reset.

**Settings UI**: the two checkboxes in an `Interface → AddOns` panel, plus `/ea` slash commands
(`/ea worldmap`, `/ea minimap`, `/ea` for status). `/ea` currently runs the development probe —
**that probe is not the addon** and `Core.lua` must be rewritten, not extended. Keep `tools/check.sh`
and `tools/probe-harness.lua`, which are the offline dev loop.

---

## 9. The reveal log

**Seam constraint 3 — an append-only reveal log: write-only, never read back in v1, no UI.**
([the seam ticket](https://github.com/hyetigran/explore_azeroth_addon/issues/10), constraint 3)

This is the one thing v1 does that v1 does not use, and it earns its place by being **unrecoverable
after the fact.** Explore Mode's premise is fitting Areas into a time budget, which needs to know how
long an Area actually *takes*. `FlightData.lua` gives path lengths in yards; yards are not minutes,
and no dataset says how long a real player takes on real ground. Ship v1, play for months, and v2
opens with a calibration set from actual play; skip it and v2 guesses at a yards-to-minutes constant
or starts collecting from zero.

```lua
-- appended on CRITERIA_UPDATE, for each criterion that just flipped to complete
{ t, uiMapID, x, y, criteriaID, level, speed }
```

- `t` — `time()`.
- `x, y` — the player's position at completion (`C_Map.GetPlayerMapPosition`), *not* the Target Point.
  The gap between them is itself signal.
- `criteriaID` — **this replaces the `key` field the seam ticket specified.** `key` was the texture
  key, and v1 no longer reads textures (§4.1). `criteriaID` is the stable identity that survived.
- `level` — `UnitLevel("player")`.
- `speed` — `GetUnitSpeed("player")`, yards/sec, at completion.

`level` and `speed` are in because **Forever has no flying, so mount speed is most of the variance**
and level 40 is the step change. Bare timestamps would mix a level-22's walking pace with a level-60's
100% mount into one undifferentiated cloud that cannot be stratified later.

**Bounded at 549 entries per character**, so no trimming, rotation or size management is needed.

---

## 10. The Explore Mode seam, in full

The governing test, settled before the constraints and reproduced here because it adjudicates every
future "should v1 leave room for…" question: **v1 leaves a seam only where its absence would force a
rewrite rather than an addition.** If Explore Mode can be built by adding code alongside v1, nothing
is owed, however convenient a seam would be. It rules out "extract an interface because v2 will want
it", which is how planning-for-v2 becomes building-v2.

**Three constraints** — §4.4 (zone argument), §8 (per-layer visibility + schema version), §9 (reveal
log). **Three explicit non-seams** — no ordering (§1.1), no travel cost or Transport Links (§1.1),
and independent Pin/Trail minimap layers with no shared rendering path (§6.2). v2 adds its own layer
with its own `OnUpdate` over a dedicated array, reading the same `C_Minimap.GetViewRadius()` /
`GetPlayerFacing()` inputs. **They coexist; v1 owes the Trail nothing.**

**Explore Mode is v2 and it is the route planner** — the same feature, not two. (Decision 3)

Out of scope on the map and **not to be revisited in this build**: copying HBD's `drawMinimapPin`
trig into v2's Trail. It reopens with Explore Mode, not before.

---

## 11. Development loop

Already stood up by [the dev-environment ticket](https://github.com/hyetigran/explore_azeroth_addon/issues/7)
and it has repeatedly paid for itself. **A game launch is the scarce step; batch everything that needs
one.**

- Repo symlinked into `_forever_/Interface/AddOns/`.
- Run snippets with `/ea`, read results back through **SavedVariables off disk** (written on logout,
  not on `/reload`).
- **`tools/check.sh` first, always**: parses every Lua file with `luac -p` and dry-runs against the
  stubbed API in `tools/probe-harness.lua`. It has caught everything so far. Note WoW runs Lua 5.1 and
  the local `luac` is 5.5, so the parse is a smoke test, not a guarantee — 5.1-only constructs still
  slip through.
- Probe character: level 60 Alliance with progress across all 43 zones (a level 39 character produced
  the committed art-join run).

---

## 12. Open items

Nothing here blocks the build. Each is a cheap check to fold into the first game launch.

1. **Does the piece actually reveal?** Walk to one Pin, confirm the Area reveals and its criterion
   flips to complete. This is the product's whole premise and is **still unobserved** — acceptance
   item 3. Any piece will do; it is the premise being tested, not the tail.
2. **Does `CRITERIA_UPDATE` fire on Forever?** Acceptance item 3 and the reveal log both depend on it
   (§4.5, §9).
3. **Do the `.pkgmeta` external URLs resolve?** (§2.3) — the one build detail not taken from a build
   we have run.
4. **`C_Map.GetMapWorldSize(uiMapID)` per zone.** Requested by the art-join ticket and not captured by
   the run that resolved it. It converts §7's normalised clearances to yards once and for all. Cheap;
   affects documentation, not behaviour.
5. **Does CurseForge's license dropdown list "MIT License" verbatim?** A Custom License option exists
   as a fallback. First-upload detail.

---

## 13. Build order

1. `tools/gen-points.lua` + `Data/Points.lua`, gated on `verify-join.lua` passing 549/549 (§5). The
   data is the product; everything else draws it.
2. `Core.lua` rewrite: lifecycle, `ns.GetUnexplored(uiMapID)`, Overrides, events (§4, §7).
3. `.pkgmeta` + `Libs/Libs.xml` + first packaged build, so HBD is actually present (§2.3).
4. `Pins.lua`: both layers, icon pooling, tooltip (§6).
5. `Options.lua` + SavedVariables schema (§8).
6. Reveal log (§9).
7. `release.yml`, `LICENSE`, README with the Third-party stanza and the `_forever_` install
   instructions (§2.4, §3).
8. One game launch covering every §12 item at once.
