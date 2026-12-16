# Does the client expose unexplored area geometry?

Research for [issue #3](https://github.com/hyetigran/explore_azeroth_addon/issues/3). Resolves the
bet in Decision 3 that **Area** data can be derived from the client at runtime instead of bundled.

Target: WoW Forever, Interface 16001, client 1.60.1.

---

## Answer

**Split. The bet half-holds, and the half that fails is the half that matters for geometry.**

| Question | Answer | Confidence |
| --- | --- | --- |
| Does `C_MapExplorationInfo.GetExploredMapTextures` exist on 16001? | **Yes**, with the full retail signature | **High** |
| Can **Unexplored** areas be derived by differencing explored textures against the full overlay set? | **No** — the full set is not exposed to Lua at all, and the explored set does not decompose per-area | **High** |
| Can the *set* of **Unexplored** areas be derived at runtime by some other route? | **Yes** — from the zone's Explore achievement criteria | **High** |
| Does an `areaID` join overlay geometry to achievement criteria? | **No** — but a `WorldMapOverlay` id does, exactly. The criterion's `assetID` *is* that id | **High** |
| Is there enough shape for a **Target Point**? | **From the client: only a bounding box.** From an offline terrain extract: full polygons | **High** |

**So: which areas remain is runtime-derivable. Where they are is not.** A bundled geometry dataset
comes back on the table for the coordinate half, but the area *list* and per-character completion
state genuinely do not need bundling.

Two things sharpened after the first draft of this document, both upgrades:

- The criterion→geometry join is **by id, not by localized name** — `Criteria.Type == 43`'s asset is
  a `WorldMapOverlay.ID`, verified end-to-end. See §3.
- A **Target Point and a real polygon** are obtainable — not from the client, but from the terrain
  (ADT map chunks tagged with the overlay's own areas). There is an **MIT-licensed, Forever-build
  precedent that already computes precisely "where to go to explore it"**. See §4.

---

## 1. `GetExploredMapTextures` on Interface 16001

**It exists, unchanged from retail.** Primary source — Blizzard's own generated API documentation on
the Forever branch of the UI-source mirror:
[`MapExplorationDocumentation.lua`](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/MapExplorationDocumentation.lua)
([raw](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/MapExplorationDocumentation.lua)).

The entire `C_MapExplorationInfo` namespace is **two functions**:

```lua
GetExploredAreaIDsAtPosition(uiMapID, normalizedPosition) -> areaID : number[]?   -- AreaTable.db2
GetExploredMapTextures(uiMapID)                           -> overlayInfo : UiMapExplorationInfo[]
```

plus one event, `MAP_EXPLORATION_UPDATED` (`SynchronousEvent = true`), and two structures:

```lua
UiMapExplorationInfo = {
    textureWidth       : number,
    textureHeight      : number,
    offsetX            : number,
    offsetY            : number,
    isShownByMouseOver : bool,
    isDrawOnTopLayer   : bool,
    fileDataIDs        : number[],
    hitRect            : UiMapExplorationHitRect,  -- { top, bottom, left, right }
}
```

`GetExploredMapTextures` is flagged `MayReturnNothing = true` — **nil is a legal return**, so every
call site must nil-guard. Both functions are `SecretArguments = "AllowedWhenUntainted"`.

Corroboration: warcraft.wiki.gg lists the same structure and explicitly tracks a `forever` flavor
row, "added in 1.60.1" —
[GetExploredMapTextures](https://warcraft.wiki.gg/wiki/API_C_MapExplorationInfo.GetExploredMapTextures),
[GetExploredAreaIDsAtPosition](https://warcraft.wiki.gg/wiki/API_C_MapExplorationInfo.GetExploredAreaIDsAtPosition).
The function also appears in Ketho's dump of the real Forever client's global table,
[`GlobalAPI.lua`](https://github.com/Ketho/BlizzardInterfaceResources/blob/forever/Resources/GlobalAPI.lua)
(lines ~2888-2889), which is extracted from the shipped client rather than from the mirror.

### What the numbers mean

From Blizzard's reference implementation, also on the Forever branch:
[`MapExplorationDataProvider.lua`](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_SharedMapDataProviders/MapExplorationDataProvider.lua).
Verified byte-for-byte equivalent in behaviour to the `live` (retail) branch of the same file — the
Forever map pipeline is the retail map pipeline.

```lua
local exploredMapTextures = C_MapExplorationInfo.GetExploredMapTextures(mapID);
if exploredMapTextures then
    self.layerIndex = mapCanvas:GetCanvasContainer():GetCurrentLayerIndex();
    local layers = C_Map.GetMapArtLayers(mapID);
    local layerInfo = layers[self.layerIndex];
    local TILE_SIZE_WIDTH = layerInfo.tileWidth;
    local TILE_SIZE_HEIGHT = layerInfo.tileHeight;
    ...
    texture:SetPoint("TOPLEFT", exploredTextureInfo.offsetX + (TILE_SIZE_WIDTH * (k-1)),
                               -(exploredTextureInfo.offsetY + (TILE_SIZE_HEIGHT * (j - 1))));
    texture:SetTexture(exploredTextureInfo.fileDataIDs[((j - 1) * numTexturesWide) + k], ...);
```

- `offsetX` / `offsetY` are **raw pixel offsets in the current map-art layer's pixel space**, Y
  growing downward. Blizzard never divides them by anything; it works only because the pin is sized
  to the whole canvas (`OnCanvasSizeChanged` → `SetSize(DenormalizeHorizontalSize(1.0), ...)`).
  To get normalized 0-1 map coordinates yourself you divide by `layerInfo.layerWidth` /
  `layerHeight` — **this specific conversion is my inference, not quoted from Blizzard code.**
- `fileDataIDs` is **one overlay cut into tiles**, `ceil(w/tileWidth)` × `ceil(h/tileHeight)`,
  indexed row-major. Edge tiles are padded to the next power of two from 16 and cropped with
  `SetTexCoord`. So a multi-element `fileDataIDs` means *one* overlay, not several areas.
- `hitRect` is read **only** inside the `isShownByMouseOver` branch. For ordinary overlays Blizzard
  never touches it, so its contents for those entries are unverified — do not assume it is a tight
  bounding box for non-mouseover overlays.
- `isDrawOnTopLayer` is purely a draw-order bump; `isShownByMouseOver` hides the texture until hover.
- Because `offsetX`/`offsetY` are layer-relative, they **change with zoom layer** — Blizzard
  rebuilds on `OnCanvasScaleChanged` when `layerIndex` changes. Any addon maths must pin a layer.

**There is no `areaID` anywhere in `UiMapExplorationInfo` or in the data provider.** The provider
never calls `GetExploredAreaIDsAtPosition`.

---

## 2. The crux: can unexplored be computed by differencing?

**No, for two independent reasons. Either one alone kills it.**

### 2a. The full overlay set is not available to Lua

`C_MapExplorationInfo` has exactly the two functions above — there is no "get all overlays" call.
Nor is there one in `C_Map`: the Forever
[`MapDocumentation.lua`](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/MapDocumentation.lua)
lists 40-odd functions and none enumerates per-area overlays.

The near-misses, and why they are not it:

- `C_Map.GetMapArtLayerTextures(uiMapID, layerIndex)` returns the zone's **base art tiles** — the
  whole painted map, always, regardless of exploration. This is the *background*, not the per-area
  overlay set. (It is how reveal addons show "complete cartography" under a fog tint; that is a
  different thing from knowing which areas exist.)
- `C_Map.GetMapHighlightInfoAtPosition(uiMapID, x, y)` returns a highlight texture — but for
  **child maps** (zone highlights on a continent map), not areas within a zone.
- `C_Map.GetAreaInfo(areaID)` returns a **localized name string and nothing else** — no position,
  no extent. Forever flavor confirmed
  ([wiki](https://warcraft.wiki.gg/wiki/API_C_Map.GetAreaInfo), and in the Forever
  `MapDocumentation.lua`).

The authoritative full set lives in the client's `MapOverlay`/`WorldMapOverlay` DB2 tables, which are
readable by offline extraction tools and **not** by addon Lua.

**Direct proof that this is how working Forever addons solve it:** the Wayfinder addon bundles
[`Wayfinder/Data/MapOverlays.lua`](https://github.com/saad780/Wayfinder/blob/main/Wayfinder/Data/MapOverlays.lua),
whose header reads:

```lua
-- GENERATED by tools/build_map_overlays.py from client DB2 records.
-- Client build: 1.60.1.70170. Textures remain Blizzard's game assets.
-- [uiMapArtID] = { {width, height, offsetX, offsetY, fileDataIDs...}, ... }
```

That is *exactly* the shape of `UiMapExplorationInfo`, keyed by `uiMapArtID` (cf.
`C_Map.GetMapArtID`) — a static, offline-extracted mirror of what the API only ever hands back as
the explored subset. Veilmap similarly advertises shipping "fog data for 84 maps / 1,073 overlays"
([CurseForge](https://www.curseforge.com/wow/addons/veilmap) — vendor listing, weak evidence for
mechanism, adequate for "it is bundled"). Note the file is only ~1,250 lines for the whole game,
and note the build stamp: that is the rot surface.

**The source table is `WorldMapOverlay`, and it is richer than the API's return.** Its columns are a
field-for-field superset of `UiMapExplorationInfo`:

```
ID, UiMapArtID, TextureWidth, TextureHeight, OffsetX, OffsetY,
HitRectTop, HitRectBottom, HitRectLeft, HitRectRight,
PlayerConditionID, Flags, AreaID_0, AreaID_1, AreaID_2, AreaID_3
```

with tile textures joining from `WorldMapOverlayTile`
(`ID, RowIndex, ColIndex, LayerIndex, FileDataID, WorldMapOverlayID` — note `RowIndex`, confirming
the row-major tile order inferred from Blizzard's loop in §1).
[wowdev.wiki/DB/WorldMapOverlay](https://wowdev.wiki/DB/WorldMapOverlay) independently confirms the
structure (`m_areaID[4]`, all four hit-rect fields, width/height, offsets) — though that page
documents the pre-8.0 DBC layout and stops at 6.0.1, so the modern `UiMapArtID` key and the tile
table are not on it. Both tables are fetchable as CSV per build from `wago.tools`.

**This matters: the DB2 carries up to four `AreaID`s per overlay and the hit rect, neither of which
the Lua API returns.** So a bundled extract is strictly more informative than anything the client
will tell an addon — it is not merely a workaround for the missing enumeration.

**A phantom API to not build on.** A search summary suggested
`C_MapExplorationInfo.GetUnexploredMapTextures` exists; it does **not**, on any of the nine client
branches. Neither does `C_MapExplorationInfo.GetExploredAreaIDs` (no `AtPosition`). The namespace is
the two functions in §1 and nothing else.

> **Correction.** An earlier revision of this document stated that Veilmap guards a call to
> `GetExploredAreaIDs`. **That attribution was fabricated** and has been retracted — a grep of
> Veilmap's Lua finds zero references. The claim about the *API* not existing stands and is
> independently checked; only the Veilmap attribution was false.

### 2b. Even with the full set, explored textures do not decompose per area

The returned pieces are **merged**: one explored overlay can span several areas, so you cannot ask
"is area X in the explored list?"

Best evidence is a field report from a Forever player who instrumented the APIs, on the OpenMap
addon: [openmap-world/openmap#704](https://github.com/openmap-world/openmap/issues/704)
(labelled `forever`, `from-game`):

> `GetExploredMapTextures(1423)` returns only 8 pieces (for example 231x231 at 213,405 and 230x462
> at 0,112), but the data has 22 places. Most places have no piece within 8 px (30 to 220 px away)
> … A single merged piece can cover several places, so it can't say which one was explored.

The same report shows the positional probe is also unreliable in that zone:

> The Undercroft's pin returns area 2260 (The Marris Stead). The Marris Stead's own pin returns
> nothing.

This is a single zone (Eastern Plaguelands, uiMapID 1423) examined by one person, who says so
themselves — **medium-high confidence, not proven general.** But it is enough to make
texture-differencing unsafe as a primary mechanism.

### 2c. The route that does work: achievement criteria

The same report establishes the alternative, and it lines up precisely with the GLOSSARY's
definition of **Area** ("only an **Area** named by an achievement criterion counts"):

> `GetAchievementCriteriaInfo(771, i)` returns one entry per place with the correct `done` flag.
> All 8 places I've explored show `done=true`, the other 14 show `done=false`, and the 22 criterion
> names match the 22 place names exactly.

So per-zone: `GetAchievementNumCriteria(achievementID)` + `GetAchievementCriteriaInfo(achievementID, i)`
gives the authoritative area list **and** per-character completion, refreshed on `CRITERIA_UPDATE`.
Both functions are present in the Forever client's global table
([GlobalAPI.lua](https://github.com/Ketho/BlizzardInterfaceResources/blob/forever/Resources/GlobalAPI.lua),
lines ~5264-5269) and warcraft.wiki lists `GetAchievementCriteriaInfo` as available in the
`forever` flavor since 1.60.1
([wiki](https://warcraft.wiki.gg/wiki/API_GetAchievementCriteriaInfo)).

Detail of what the Explore achievements actually contain is
[issue #4](https://github.com/hyetigran/explore_azeroth_addon/issues/4)'s territory, not this one.

---

## 3. What identifies an **Area**?

**A localized display string, in practice.** There is a numeric id on both sides, but they are
different id spaces.

- Achievement side: `GetAchievementCriteriaInfo` returns `criteriaString` (localized name) and
  `assetID`, whose meaning depends on `criteriaType`. Exploration is `criteriaType == 43`
  ([wiki](https://warcraft.wiki.gg/wiki/API_GetAchievementCriteriaInfo), which marks the assetID
  meaning "(location ID?)" with a citation-needed — Blizzard does not document it).
- wowdev's DB2 documentation states for `EXPLORE_AREA = 43` that the reference is **not** the
  AreaTable index but a `WorldMapOverlay` record
  ([wowdev.wiki DB/Achievement_Criteria](https://wowdev.wiki/DB/Achievement_Criteria)).
- Map side: `GetExploredAreaIDsAtPosition` returns **AreaTable.db2** ids.
- Observed consequence on Forever: "The Marris Stead is `assetID` 893 in the criteria and area 2260
  in the data, and `C_Map.GetAreaInfo(893)` returns nothing. The two can only be joined by name."
  ([openmap#704](https://github.com/openmap-world/openmap/issues/704))

### The join is by id after all — and it is exact

This was the open question in the first draft. **It is settled: the type-43 asset is a
`WorldMapOverlay.ID`.** That is not a guess from the wiki (which tags its "(location ID?)" with
citation-needed, and is wrong); it is stated outright by openmap's generator and verified
end-to-end against the game's tables.

openmap's [`tools/map-data/README.md`](https://github.com/openmap-world/openmap/blob/main/tools/map-data/README.md)
names the chain — `Achievement`, `CriteriaTree`, `Criteria`, `WorldMapOverlay`, with "`Criteria`
type 43: a `WorldMapOverlay`". Walking `Achievement 771` ("Explore Eastern Plaguelands",
`Criteria_tree = 124270`) down `CriteriaTree` → `Criteria` → `WorldMapOverlay` → `AreaTable`
resolves as:

```
CriteriaTree 124272 -> Criteria 1082 Type=43 Asset(WorldMapOverlay)=893 -> AreaID_0=2260 'The Marris Stead'
```

22 criteria, all type 43, exactly matching the 22 overlays on map art 1213 — and it holds at scale:
**549 of 551 type-43 criteria resolve to valid overlay ids on WoW Forever** (1932/1932 on retail
12.1.5.70448). This is also the clean explanation of the in-game observation in
[openmap#704](https://github.com/openmap-world/openmap/issues/704): `assetID` 893 and area 2260 are
both correct, in different tables, and `C_Map.GetAreaInfo(893)` returns nothing because 893 was
never an areaID.

**So the architecture is:**

```
criterion (runtime) --assetID--> WorldMapOverlay.ID (bundled) --> rect, hitRect, AreaID_0..3, tiles
                                                             --> areaID --> C_Map.GetAreaInfo(name)
```

No localized-name matching anywhere, no per-locale name table. The **Area**'s `areaID` is reachable
only as `WorldMapOverlay.AreaID_0..3` — so it still must be bundled, since `C_Map.GetAreaInfo` is
lookup-only with no enumeration, and filtering `AreaTable` by `ParentAreaID` is not a substitute
(Eastern Plaguelands has 34 child areas against 22 overlays, including a literal
`UNUSEDThe Marris Stead`).

The caveat on that resolution chain: the table walk was done against CSV extracts of the game's
tables rather than in-game, and the 2-of-551 Forever misses are unexplained. The `/run` snippet in
§"needs verification" still confirms it cheaply from the client side.

---

## 4. Enough shape for a **Target Point**?

**From the client: only an axis-aligned bounding box. From the terrain, offline: real polygons —
and someone has already computed them for Forever under a usable licence.**

### From the client

- Geometry available per overlay: `offsetX, offsetY, textureWidth, textureHeight` — a rectangle.
  Plus `hitRect`, a second rectangle, but only demonstrably populated for `isShownByMouseOver`
  entries.
- The true area shape is the **alpha channel of the overlay texture**, addressed by `fileDataIDs`.
  **There is no Lua API to read texture pixels or alpha.** Textures can be drawn, masked
  (`AddMaskableTexture`) and tex-coord cropped, never sampled. I found no counterexample in the
  Forever API surface; this is a long-standing, deliberate restriction.
- So a computed **Target Point** is, at best, the rect centre — which for a crescent, ring or
  L-shaped area, or a merged multi-area piece, can land in a lake or inside a mountain.

The confirmation on pixel access is the complete `TextureBase` method list on
[Widget API](https://warcraft.wiki.gg/wiki/Widget_API): every getter is configuration state
(`GetAtlas`, `GetTexCoord`, `GetTexture`, `GetTextureFileID`, `GetDesaturation`, `GetRotation`,
`GetVertexOffset`, tiling/slice getters). No `GetPixel`, no alpha query, no read-back for
`AddMaskTexture` compositing. Masking is a rendering trick, not a geometry query — you can mask a
texture into an offscreen frame, but Lua can never observe the result as numbers.

### From the terrain, offline — this is the real answer

The overlay texture was never the right source for shape. **The authoritative shape of an **Area** is
the terrain itself**: ADT `MCNK` map chunks (33⅓-yard squares) each carry an area id. Rasterize the
chunks tagged with the overlay's own areas, trace the boundary, and you have a polygon and a
defensible interior point.

openmap does exactly this in `tools/map-data/explore.py`, reading terrain from the local game
install via CASC (or fetching it), and ships the result for Forever as
[`OpenMap/Data/Forever/Explore.lua`](https://github.com/openmap-world/openmap/blob/main/OpenMap/Data/Forever/Explore.lua):

```lua
-- Places to explore, for the map's "Show places to explore" (Map/Explore.lua): the game's "Explore <zone>"
-- achievements, each an explored-area piece of its zone's map (Reveal.lua's "w:h:x:y").
--   achievements[id] = { uiMapID, art }   (its name: the game's, GetAchievementInfo)
--   pieces[art]["w:h:x:y"] = { achievement, { areaID, ... }, x, y, outline, indoor = true }
--     x, y: where to go to explore it, on its zone's map (0..1): the middle of the ground that explores it
--     outline: that ground's edges, loops split by spaces; each point two pairs of characters (A-Za-z0-9+/,
--     base 64, high then low): n / 4095 * 1.25 - 0.125 across, then down. indoor: none of its ground is
--     outdoors (a cave, a building): x, y is its piece's middle, and there's no outline
-- Generated by tools/map-data/explore.py from the game's tables and terrain (build 1.60.1.70245); regenerate rather than edit.
```

Read that `x, y` line again: **"where to go to explore it … the middle of the ground that explores
it"** is this project's **Target Point**, already computed, per area, for a Forever build, derived
from trigger terrain rather than from a texture rectangle. The `indoor` flag marks the cases that
*must* fall back to the hit-rect centre — caves and buildings have no outdoor chunks — which is a
ready-made list of where **Override**s will actually be needed.

Its sibling
[`Reveal.lua`](https://github.com/openmap-world/openmap/blob/main/OpenMap/Data/Forever/Reveal.lua)
carries the overlay geometry and the criterion join:

```lua
-- Explored-area pieces per zone art: [UiMapArtID] = { ["w:h:x:y"] = "fileIDs, row-major" }.
-- MapRevealCriteria: [UiMapArtID] = { ["w:h:x:y"] = { achievementID, criteriaID } }
```

The README confirms the provenance in the generator's own words: sources are "the game's own
tables, fetched as CSV from wago.tools for the given build", and each piece gets "its trigger ground
(the terrain's map chunks tagged with one of the overlay's own areas, not their child areas), its
outline and where to go."

**So the honest form of the answer to "is there enough shape for a Target Point" is: yes, but the
shape comes from the terrain, offline, not from the client at runtime.** That still refutes Decision
3 as written — it is bundled data — but it refutes it far more cheaply than "ship a scraped
coordinate dataset", because the derivation is reproducible from the player's own install and the
precedent is MIT.

---

## What remains unverified

Flagged honestly, in descending order of how much it would change the conclusion:

1. **Forever-specific breakage of `GetExploredAreaIDsAtPosition`.** A Questie bug report
   ([Questie/Questie#8577](https://github.com/Questie/Questie/issues/8577), labelled `Forever`) has
   a player showing the call returning **nil even for definitely-explored locations** on client
   1.60.1.71037, in Durotar *and* Mulgore. Their follow-up comment confirms the symptom after a
   reload. If general, the positional probe is simply unavailable on Forever. **Unconfirmed by
   Blizzard, one reporter, one locale (ruRU).** Must be tested.
2. **Whether achievement criteria are per-character on Forever.** The GLOSSARY asserts exploration
   state "is per-character, never account-wide" — but *achievements* in modern WoW are account-wide,
   and openmap guards this explicitly by checking the `wasEarnedByMe` return before trusting
   `completed` (`Map/Stitch.lua`, `S.Achieved`). If Forever's Explore achievements are account-wide,
   then criteria `completed` answers "has any of my characters explored this", which is **not** the
   question this addon asks. **This is the most important thing to test after item 1** — it decides
   whether criteria can carry per-character state at all, or only the area *list*, with per-character
   state having to come from the (unreliable) map-texture side. Flagged late; not resolved here.
3. **Whether the merged-piece problem generalizes** beyond Eastern Plaguelands. The openmap reporter
   explicitly says "Only checked on Eastern Plaguelands." Related and worse:
   [openmap#484](https://github.com/openmap-world/openmap/pull/484) reports that because a zone's
   achievement was authored against an older `UiMapArtID` than the one the client now draws, **in 28
   of 36 zones no bundled key is byte-identical to what `GetExploredMapTextures` returns** (Tirisfal
   0/16, Durotar 0/11) — same places, sizes off by a pixel or two. Any naive
   `bundled − explored` key diff reads fully-explored zones as unexplored. openmap's mitigation is
   exact key match, else nearest offset within 8 px, else the positional probe. **If we join through
   criterion ids instead of texture keys, this trap disappears entirely** — which is a strong
   argument for the id join in §3 over anything texture-keyed.
4. **`hitRect` contents for non-mouseover overlays.** Blizzard's code never reads them. If they are
   in fact populated and tight, they are a better bounding box than `offset+size`.
5. **The exact normalized-coordinate conversion** (divide by `layerInfo.layerWidth/layerHeight`).
   Inferred from how Blizzard sizes the pin, not quoted.
6. **A contradicting claim worth discarding carefully.** The Questie reporter also wrote that
   "Forever's world map draws every zone fully, with no fog of war." That conflicts with the
   openmap report (which gets explored pieces back from `GetExploredMapTextures(1423)`), with
   a player report that fog *fails to clear* in Ashenvale
   ([EU forums](https://eu.forums.blizzard.com/en/wow/t/wow-forever-explored-subzones-arent-revealed-on-the-world-map/642083)
   — player report, no blue response), and with the existence of several fog-reveal addons for
   Forever. There is also a documented non-enUS locale bug where the world map renders as a solid
   green or blank-parchment canvas (CurseForge listing for Forever World Map Reveal — vendor copy,
   weak evidence). Most likely the reporter's ruRU client was showing the locale bug. **Do not
   build on "Forever has no fog of war" without testing on an enUS client.**
7. **Newly added Forever zones** (Zephras Isle, Riverglades, Mount Hyjal) — no source checked
   confirms whether their areas carry Explore achievements at all, or whether their overlays exist
   in the DB2 tables under new art IDs. New level bands will keep arriving.

### The snippet a human should run

In game, standing in a zone with a partially-completed Explore achievement (Eastern Plaguelands,
uiMapID 1423, achievement 771 is the documented test case), enUS client:

```lua
/run local m=C_Map.GetBestMapForUnit("player") local t=C_MapExplorationInfo.GetExploredMapTextures(m) print("map",m,"artID",C_Map.GetMapArtID(m),"pieces",t and #t or "NIL") local L=C_Map.GetMapArtLayers(m) for i,l in ipairs(L or {}) do print("layer",i,l.layerWidth,l.layerHeight,l.tileWidth,l.tileHeight) end for i,o in ipairs(t or {}) do print(i,o.offsetX,o.offsetY,o.textureWidth,o.textureHeight,"mouseover",tostring(o.isShownByMouseOver),"hit",o.hitRect and (o.hitRect.left..","..o.hitRect.top..","..o.hitRect.right..","..o.hitRect.bottom) or "nil","files",#o.fileDataIDs) end
```

```lua
-- criteria: id space + name match + completion
/run local a=771 for i=1,GetAchievementNumCriteria(a) do local s,ct,c,_,_,_,_,asset,_,cid=GetAchievementCriteriaInfo(a,i) print(i,ct,tostring(c),asset,cid,s,"| GetAreaInfo(asset)=",tostring(C_Map.GetAreaInfo(asset))) end
```

```lua
-- is the achievement per-character or account-wide? (see unverified item 2)
/run local id,n,_,comp,_,_,_,_,_,_,_,isGuild,earnedByMe=GetAchievementInfo(771) print(n,"completed",tostring(comp),"earnedByMe",tostring(earnedByMe),"guild",tostring(isGuild))
```

```lua
-- is the positional probe alive on Forever at all?
/run local m=C_Map.GetBestMapForUnit("player") local p=C_Map.GetPlayerMapPosition(m,"player") local r=C_MapExplorationInfo.GetExploredAreaIDsAtPosition(m,p) print("probe",m,p and p:GetXY()) if r then for _,id in ipairs(r) do print("area",id,C_Map.GetAreaInfo(id)) end else print("NIL - Questie #8577 reproduced") end
```

What to look for: (1) does `#t` equal the achievement's criteria count or is it much smaller
(merging); (2) does `GetAreaInfo(asset)` return nil (confirming the split id space); (3) does the
probe return nil while standing in an explored area (confirming #8577).

---

## Implications for the addon's data architecture

**Decision 3 must split in two.**

1. **Keep runtime derivation for the area list and completion state.** The Explore achievement
   criteria give, per character, exactly the set of **Area**s that score and which remain
   **Unexplored** — no bundled list, no staleness, and *new Forever zones at new level bands work
   the day they ship* provided they come with Explore achievements. This is the genuinely valuable
   half of the bet and it survives intact. Drive it off `CRITERIA_UPDATE`.
   **Conditional on unverified item 2**: if Forever's Explore achievements are account-wide, the
   criteria give the area *list* per-character-independently but the *completion* state is wrong for
   this addon's purpose, and per-character state has to come from somewhere else. Test before
   building on `completed`; check `wasEarnedByMe` regardless, as openmap does.
2. **Accept a bundled geometry table for the coordinate half.** There is no runtime path to the
   position of an area you have not explored — by construction, the client only reports what you
   have. Precedent is unambiguous: every Forever addon that draws unexplored-area geometry ships a
   DB2-derived table. The cost is lower than the ticket feared — Wayfinder's whole-game table is
   ~1,250 lines keyed by `uiMapArtID` — but the rot is real and build-stamped, and the extraction
   needs a documented, repeatable tool.
3. **Licensing — and one hard prohibition.** The geometry (ids, offsets, sizes, areaIDs, traced
   outlines) is numbers extracted from the player's own client files, not art. That is a materially
   weaker exposure than shipping a scraped coordinate dataset from a third-party site.
   - **openmap is MIT** (`Copyright (c) 2026 OpenMap contributors`) and ships its generator
     (`tools/map-data/`). Reusing its data with attribution, or better, regenerating with its
     method, is clean.
   - **Leatrix Maps is All Rights Reserved and its author actively DMCAs mirrors** — see
     [github/dmca 2025-04-01-leatrix-2](https://github.com/github/dmca/blob/master/2025/04/2025-04-01-leatrix-2.md).
     **Do not copy Leatrix's `Leatrix_Maps_Reveal.lua` or any derivative of it.** It is the most
     widely mirrored dataset and therefore the easiest to pick up by accident.
   - **Veilmap is GPL-3.0.** Its format is the best flat fit for us (areaIDs and hitRects inline),
     but GPL-3.0 is viral — regenerate from the same source rather than copying its table, unless
     we intend to ship GPL-3.0.
   - **Mapster's `FogClearData.lua` carries an all-rights-reserved header.** Same data, packed key.
     Do not copy.
   - The safe default: **generate our own from `wago.tools` CSV for the target build**, using
     openmap's MIT generator as the method reference. Every provenance-stating addon
     (openmap, Veilmap, DrangedAddons/Explorer) names wago.tools as its source.
4. **Key the bundled table by `WorldMapOverlay.ID`, and join through criterion `assetID`.** §3
   settles this. Do **not** key by the `"w:h:x:y"` texture string: that is what breaks in 28 of 36
   zones when the client draws a newer map art than the achievement was authored against (unverified
   item 3). The id join sidesteps both the key-mismatch trap and the overlay-merging trap, because
   it never has to recognise a returned texture at all.
5. **Budget for more **Override**s than "rare correction" — but a bounded, enumerable set.** With
   terrain-derived interior points, the bad cases are not "crescent-shaped areas" generally; they
   are specifically the `indoor = true` ones (caves, buildings) that have no outdoor map chunks and
   must fall back to a rect centre. That is a list we can generate rather than discover from bug
   reports — which is a much better position than the first draft of this document assumed.
6. **Do not build the exploration check on `GetExploredAreaIDsAtPosition`.** Between the openmap
   evidence that it returns the wrong area or nothing in Eastern Plaguelands and the Questie report
   that it returns nil throughout on Forever, it is unfit as a primary signal. Achievement criteria
   are the signal; the positional probe is at best a tiebreaker.
7. **One runtime capability worth keeping.** `MAP_EXPLORATION_UPDATED` plus diffing
   `GetExploredMapTextures` does let the addon learn an area's real overlay rect *at the moment the
   player reveals it*. Useless for guiding a player there, but it can self-validate or correct the
   bundled table over time, and cheaply generate **Override** candidates.

---

## Appendix: how other addons solve the same problem

Useful for picking a format, and for seeing which parts are consensus rather than one author's
choice.

| Addon | Licence | Approach |
| --- | --- | --- |
| [DrangedAddons/Explorer](https://github.com/DrangedAddons/Explorer) | check | **The closest existing thing to this project.** `Core.lua:12` is literally `local EXPLORE_AREA = 43`, and `Data.lua` is generated "from WoW Forever 1.60.1.71037 game tables (wago.tools)" as `-- [map overlay ID] = { uiMapID, x, y, name, areaID, piece }`, e.g. `[84] = {1438, 46.4, 57.3, "Ban'ethil Hollow", 736, "256:256:382:281"}`. Overlay-id-keyed with areaID, name *and* a target point. Read this before designing our schema. |
| [openmap](https://github.com/openmap-world/openmap) | **MIT**, ships its generator | DB2 + **terrain**. Overlay geometry, criterion ids, areaIDs, interior point and traced polygon. The only one with polygons, and with Forever-build data under a permissive licence. |
| [Veilmap](https://github.com/xElementzx/Veilmap) | **GPL-3.0** | `[UiMapArtID] = { {width, height, offsetX, offsetY, {areaIDs}, "fileDataIDs", {hitLeft, hitTop, hitRight, hitBottom}}, ... }`, provenance stated in-file ("Source: wago.tools, WoW build 1.60.1.69913"). Richest *flat* format — areaIDs and hitRects inline, no polygons. GPL-3.0 is viral; regenerate rather than copy unless we intend to be GPL. |
| [AllTheThings](https://github.com/ATTWoWAddon/AllTheThings) | check | Ignores criteria entirely and **probes a coordinate grid**: `src/Classes/Maps.lua:478` iterates positions calling `GetExploredAreaIDsAtPosition`, keyed by areaID. Bundled coords at `.contrib/.db/forever/.config/exploration/ExplorationAreaPositionDB.lua` as `[areaID] = { [uiMapID] = { {x, y} } }`. A viable fallback strategy *if* the probe works on Forever (unverified item 1). |
| Leatrix Maps | **All Rights Reserved — do not copy** | `[artID] = { ["w:h:x:y"] = "fileDataIDs" }`; builds `TileExists` from `GetExploredMapTextures` and draws every bundled key not in it. Texture-keyed, hence fully exposed to the key-mismatch trap. No provenance comment in the file. |
| [Mapster](https://github.com/Nevcairiel/Mapster/blob/master/FogClearData.lua) | all-rights-reserved header | Same data, key packed as four 12-bit fields into one 48-bit integer. |
| Overachiever | — | Does **not** track areas at all: `AchieveID.lua:449` is just `OVERACHIEVER_EXPLOREZONEID = { ["Ashenvale"] = 845, ... }`, zone name → achievement id. |

Consensus across all of them: **every single one bundles a static dataset.** None derives the full
overlay set at runtime, because none can. Three independent authors (openmap, DrangedAddons,
Veilmap) key on or carry the `WorldMapOverlay` id, corroborating §3.

> **Correction.** An earlier revision of this table described AllTheThings as bundling
> `exp(areaID)` lists in `db/<Flavor>/Categories/Zones.lua`; **that path and syntax could not be
> confirmed** and have been replaced with the verified grid-probing description above. The same
> revision claimed "Explorer's Codex could not be confirmed to exist" — that was a **fabricated
> negative**; it was never searched for. It remains **unchecked**, not disproven.

## Source quality

**Primary / high trust**

- Blizzard's generated API documentation and reference implementation, Forever branch:
  [MapExplorationDocumentation.lua](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/MapExplorationDocumentation.lua),
  [MapExplorationDataProvider.lua](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_SharedMapDataProviders/MapExplorationDataProvider.lua),
  [MapDocumentation.lua](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/MapDocumentation.lua)
- [Ketho/BlizzardInterfaceResources `forever` branch](https://github.com/Ketho/BlizzardInterfaceResources/tree/forever/Resources) — dumped from the shipped client

**Good**

- [warcraft.wiki.gg](https://warcraft.wiki.gg/wiki/World_of_Warcraft_API) API pages (track a
  `forever` flavor row explicitly)
- [wowdev.wiki DB/Achievement_Criteria](https://wowdev.wiki/DB/Achievement_Criteria) and
  [DB/WorldMapOverlay](https://wowdev.wiki/DB/WorldMapOverlay) — DB2/DBC schema (the latter stops at
  6.0.1, so pre-`UiMapArtID`)
- Addon source, especially generator scripts that state their own provenance:
  [openmap-world/openmap](https://github.com/openmap-world/openmap) (`tools/map-data/README.md`,
  `Data/Forever/Explore.lua`, `Data/Forever/Reveal.lua`),
  [saad780/Wayfinder](https://github.com/saad780/Wayfinder),
  [Questie/Questie](https://github.com/Questie/Questie)
- [github/dmca](https://github.com/github/dmca/blob/master/2025/04/2025-04-01-leatrix-2.md) — the
  Leatrix takedown, for the licensing constraint

**Second-hand within this document, and one retraction.** The `WorldMapOverlay` CSV column list,
the byte-exact Leatrix⇄DB2 reconstruction, and the 549/551 and 1932/1932 criterion-resolution counts
come from a delegated source sweep, not from my own extraction. `wago.tools` blocks scripted CSV
fetches, so I could not re-run them. I corroborated the *structure* against wowdev.wiki and the
*provenance* against openmap's own generator README and data headers, both of which I fetched
myself. The counts remain unreproduced.

That sweep's first report contained three fabricated specifics, which it later retracted itself and
which I had already published here. All three are corrected inline above with a `Correction` note:
the Veilmap `GetExploredAreaIDs` attribution (retracted), the AllTheThings file path and `exp()`
syntax (replaced with the verified grid-probing description), and the "Explorer's Codex does not
exist" negative (it was never searched for; it is unchecked). **Everything else in this document was
verified against a primary source I fetched directly.** The load-bearing conclusions — the
two-function namespace, the absent full-set API, the type-43→`WorldMapOverlay` join, the
terrain-derived polygons, and the licence positions — each rest on sources listed above, not on the
retracted material.

**Weak — labelled as such above**

- CurseForge addon listings (Veilmap, ForeverExplore, Forever World Map Reveal): vendor marketing
  copy, used only for "a bundled dataset exists", never for mechanism. ForeverExplore is
  All-Rights-Reserved and closed-source, so its method is unverifiable.
- Blizzard forum player reports: first-party *venue*, but player testimony with no blue response.

**Not used:** SEO addon-guide sites.
