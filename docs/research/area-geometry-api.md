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
| Does an `areaID` join overlay geometry to achievement criteria? | **No** — two different ID spaces, joinable only by localized name | **Medium-high**, needs in-game check |
| Is there enough shape for a **Target Point**? | **Only an axis-aligned bounding box**; no polygon, no readable mask | **High** |

**So: which areas remain is runtime-derivable. Where they are is not.** A bundled geometry dataset
comes back on the table for the coordinate half, but the area *list* and per-character completion
state genuinely do not need bundling.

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

**Implication, and it cuts both ways.** Name-joining is fragile (duplicate names across zones,
locale drift). But if the type-43 `assetID` really is a `WorldMapOverlay` id, then it joins
*directly* to a DB2-extracted overlay geometry table — criterion → overlay → rect, no name matching
at all. **That is the single most valuable thing to verify in game**, because it would make a bundled
geometry table join cleanly to runtime-derived criteria.

**Unverified / needs in-game check:** whether Forever's type-43 `assetID` is a `WorldMapOverlay` id,
and whether it matches the keys in a DB2 overlay extract. The wowdev claim is about the DB schema
generally and dates to well before Forever.

---

## 4. Enough shape for a **Target Point**?

**Only an axis-aligned bounding box.**

- Geometry available per overlay: `offsetX, offsetY, textureWidth, textureHeight` — a rectangle.
  Plus `hitRect`, a second rectangle, but only demonstrably populated for `isShownByMouseOver`
  entries.
- The true area shape is the **alpha channel of the overlay texture**, addressed by `fileDataIDs`.
  **There is no Lua API to read texture pixels or alpha.** Textures can be drawn, masked
  (`AddMaskableTexture`) and tex-coord cropped, never sampled. I found no counterexample in the
  Forever API surface; this is a long-standing, deliberate restriction.
- So a computed **Target Point** is, at best, the rect centre — which for a crescent, ring or
  L-shaped area, or a merged multi-area piece, can land in a lake or inside a mountain.

This is precisely what **Override** exists for, and it raises the expected override rate above
"rare correction". Worth pricing in.

A partial mitigation that stays inside the client: Blizzard *can* mask textures against each other.
You could draw an overlay texture into an offscreen frame and mask it, but you still cannot read the
result back as numbers, so it cannot produce a coordinate. Masking is a rendering trick, not a
geometry query.

---

## What remains unverified

Flagged honestly, in descending order of how much it would change the conclusion:

1. **Forever-specific breakage of `GetExploredAreaIDsAtPosition`.** A Questie bug report
   ([Questie/Questie#8577](https://github.com/Questie/Questie/issues/8577), labelled `Forever`) has
   a player showing the call returning **nil even for definitely-explored locations** on client
   1.60.1.71037, in Durotar *and* Mulgore. Their follow-up comment confirms the symptom after a
   reload. If general, the positional probe is simply unavailable on Forever. **Unconfirmed by
   Blizzard, one reporter, one locale (ruRU).** Must be tested.
2. **Whether type-43 `assetID` is a `WorldMapOverlay` id on Forever** (see §3). Changes whether the
   criterion→geometry join is by id or by string.
3. **Whether the merged-piece problem generalizes** beyond Eastern Plaguelands. The openmap reporter
   explicitly says "Only checked on Eastern Plaguelands."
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
2. **Accept a bundled geometry table for the coordinate half.** There is no runtime path to the
   position of an area you have not explored — by construction, the client only reports what you
   have. Precedent is unambiguous: every Forever addon that draws unexplored-area geometry ships a
   DB2-derived table. The cost is lower than the ticket feared — Wayfinder's whole-game table is
   ~1,250 lines keyed by `uiMapArtID` — but the rot is real and build-stamped, and the extraction
   needs a documented, repeatable tool.
3. **Licensing note.** The geometry (ids, offsets, sizes) is extracted from the player's own client
   files, and the precedent repos ship it under MIT while explicitly reserving the *textures* as
   Blizzard's assets. We would bundle numbers, not art — a materially weaker exposure than shipping
   a scraped coordinate dataset from a third-party site, and it should be sourced from our own
   extraction, not copied from another addon's table.
4. **Design the join around ids if §3 verifies.** If type-43 `assetID` is a `WorldMapOverlay` id,
   key the bundled table by that id and the criterion→geometry join is exact. If it is not, the
   join is by localized `criteriaString`, which forces a per-locale name table and makes new zones
   riskier. **Verify before building either.**
5. **Budget for more **Override**s than "rare correction".** Bounding-box centres on merged,
   crescent and ring-shaped overlays will land somewhere unstandable often enough that Overrides
   become a maintained list, not an exception list.
6. **Do not build the exploration check on `GetExploredAreaIDsAtPosition`.** Between the openmap
   evidence that it returns the wrong area or nothing in Eastern Plaguelands and the Questie report
   that it returns nil throughout on Forever, it is unfit as a primary signal. Achievement criteria
   are the signal; the positional probe is at best a tiebreaker.
7. **One runtime capability worth keeping.** `MAP_EXPLORATION_UPDATED` plus diffing
   `GetExploredMapTextures` does let the addon learn an area's real overlay rect *at the moment the
   player reveals it*. Useless for guiding a player there, but it can self-validate or correct the
   bundled table over time, and cheaply generate **Override** candidates.

---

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
- [wowdev.wiki DB/Achievement_Criteria](https://wowdev.wiki/DB/Achievement_Criteria) — DB2 schema
- Addon source: [saad780/Wayfinder](https://github.com/saad780/Wayfinder),
  [openmap-world/openmap](https://github.com/openmap-world/openmap),
  [Questie/Questie](https://github.com/Questie/Questie)

**Weak — labelled as such above**

- CurseForge addon listings (Veilmap, ForeverExplore, Forever World Map Reveal): vendor marketing
  copy, used only for "a bundled dataset exists", never for mechanism. ForeverExplore is
  All-Rights-Reserved and closed-source, so its method is unverifiable.
- Blizzard forum player reports: first-party *venue*, but player testimony with no blue response.

**Not used:** SEO addon-guide sites.
