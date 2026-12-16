# What exploration achievements does Forever ship, and are their criteria enumerable at runtime?

Research for [issue #4](https://github.com/hyetigran/explore_azeroth_addon/issues/4). Resolves
Decision 5, "track achievement criteria rather than every revealed area" — the criteria set is
closed, enumerable, and joins cleanly to map overlays, so Decision 5 holds.

Target: WoW Forever, Interface 16001, client 1.60.1 (build `1.60.1.71427`).

---

## Answer

**Forever ships 43 per-Zone explore achievements under exactly two Continents, totalling 549
type-43 criteria, rolled up by `Explore Eastern Kingdoms` (62353) and `Explore Kalimdor` (62355)
into the meta `Explore Azeroth` (62053). Criteria are fully enumerable at runtime, and a type-43
criterion returns a numeric `WorldMapOverlay.ID` in return slot 8. Zephras Isle has no exploration
achievement at all, so no criterion is unreachable by any character.**

| Question | Answer | Confidence |
| --- | --- | --- |
| Which per-Continent explore achievements exist? | Two only: Eastern Kingdoms (62353), Kalimdor (62355). No Outland/Northrend. | **High** |
| Per-Zone children? | 43 total — 23 Eastern Kingdoms, 20 Kalimdor | **High** |
| Meta above them? | `Explore Azeroth` (62053), 2 criteria; account-wide wrapper `Explorer` (62382 / 64015) | **High** |
| How is new content wired in? | Riverglades, Mount Hyjal, Shen'dralas are **new Zone achievements** added to the existing Continent rollups | **High** |
| Do the new dungeons have explore achievements? | **No.** Dungeons score only completion/boss-kill achievements | **High** |
| Criteria enumerable at runtime? | Yes — `GetAchievementNumCriteria` / `GetAchievementCriteriaInfo` | **High** |
| Does type 43 yield a numeric overlay ID? | Yes, `assetID` (return 8) is a `WorldMapOverlay.ID` | **High** |
| Is Zephras Isle Skyborne-only, and does it block completion? | Skyborne-only is **credible but unverified**; it is moot — Zephras Isle has **zero** explore criteria | **High** (on the "moot" half) |

A note on terminology before the detail: Forever's game type is internally **`camelot`**, and the
Achievement UI is reskinned as the **Legacy Challenges** panel. The underlying achievement *data*
system is unchanged — the panel is built on `GetAchievementInfo`, `GetCategoryList` and
`GetAchievementNumCriteria` exactly as on retail. Everything below therefore applies to the normal
achievement API, not to some parallel system.

---

## §1 — Forever's game type is `camelot`, and achievements are surfaced as Legacy Challenges

`Blizzard_AchievementUI/Camelot/Blizzard_AchievementUI.lua` on the `forever` branch redirects the
achievement window wholesale
([source](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_AchievementUI/Camelot/Blizzard_AchievementUI.lua)):

```lua
-- Camelot surfaces achievements as Legacy Challenges; the remaining overrides are in
-- Blizzard_LegacySystem/Blizzard_LegacyAchievementOverrides.lua.
function AchievementFrame_ToggleAchievementFrame(_toggleStatFrame, _toggleGuildView)
	if CanShowLegacyChallenges() then
		ToggleLegacyChallenges();
	end
end
```

`Blizzard_LegacySystem.toc` carries `## AllowLoadGameType: camelot`
([source](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_LegacySystem/Blizzard_LegacySystem.toc)),
and that addon exists on no other branch. `version.txt` on the branch reads `1.60.1.71427`
([source](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/version.txt)), which matches
the `wowf` product's current build exactly in wago.tools' build index — so the branch and the DB2
data used below describe the same client.

Critically, Legacy Challenges **are** achievements. `Blizzard_LegacyChallenges.lua` enumerates them
with the stock API — `GetCategoryList()`, `GetCategoryInfo()`, `GetCategoryNumAchievements()`,
`GetAchievementInfo(categoryID, index)`, `GetAchievementCategory()` — and registers for
`ACHIEVEMENT_EARNED` and `CRITERIA_UPDATE`
([source](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_LegacySystem/Blizzard_LegacyChallenges.lua)).
Only the *presentation* and the *points currency* are new: `AchievementFrame_GetOverridePoints`
swaps achievement points for `C_Traits.GetTraitCurrencyForAchievement(...)`
([source](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_LegacySystem/Blizzard_LegacyAchievementOverrides.lua)).
That is why every explore achievement below has `Points = 0` in DB2.

## §2 — The achievement tree

Category hierarchy, from `Achievement_Category` at build `1.60.1.71427`:

```
Adventure (15596)
├── Explorer         (15607)  ← the three rollups
├── Eastern Kingdoms (14777)  ← 23 Zone achievements
└── Kalimdor         (14778)  ← 20 Zone achievements
```

**Meta, top down:**

| ID | Title | Category | Criteria |
| --- | --- | --- | --- |
| 62382 / 64015 | `Explorer` | 15596 Adventure | 1 × type 8 → achievement 62053. "Have a character with the Explore Azeroth achievement." Account-wide flags. |
| 62053 | `Explore Azeroth` | 15607 Explorer | 2 × type 8 → 62353, 62355. "Complete the zone map for all existing zones in Eastern Kingdoms and Kalimdor on a single character." |
| 62353 | `Explore Eastern Kingdoms` | 15607 Explorer | 23 × type 8, one per Zone achievement |
| 62355 | `Explore Kalimdor` | 15607 Explorer | 20 × type 8, one per Zone achievement |

There are **two** `Explorer` rows (62382 and 64015) with identical descriptions and differing
`Flags` (134349824 / 268567552) — almost certainly a seasonal/ruleset pair. An addon should resolve
the account-wide wrapper by ID at runtime rather than hardcoding one.

This matches Blizzard's own published Legacy System article, which lists the **Adventure** category
as worth 2 Legacy Points and describes one of them as "Explore the entire world map on the same
character"
([Blizzard news](http://worldofwarcraft.blizzard.com/en-us/news/24307383)) — the other Adventure
challenge is `Lord Valthalak Laid to Rest`.

**Per-Zone children** (achievement ID, title, number of type-43 criteria):

*Eastern Kingdoms — category 14777, rolled up by 62353 — 23 achievements, 310 criteria*

| ID | Zone | # | ID | Zone | # |
| --- | --- | --- | --- | --- | --- |
| 760 | Alterac Mountains | 15 | 780 | Redridge Mountains | 11 |
| 761 | Arathi Highlands | 16 | **62354** | **Riverglades** | **12** |
| 765 | Badlands | 14 | 774 | Searing Gorge | 7 |
| 766 | Blasted Lands | 9 | 769 | Silverpine Forest | 15 |
| 775 | Burning Steppes | 10 | 781 | Stranglethorn Vale | 27 |
| 777 | Deadwind Pass | 3 | 782 | Swamp of Sorrows | 11 |
| 627 | Dun Morogh | 18 | 768 | Tirisfal Glades | 16 |
| 778 | Duskwood | 13 | 770 | Western Plaguelands | 13 |
| 771 | Eastern Plaguelands | 22 | 802 | Westfall | 14 |
| 776 | Elwynn Forest | 12 | 841 | Wetlands | 15 |
| 772 | Hillsbrad Foothills | 12 | | | |
| 773 | The Hinterlands | 14 | | | |
| 779 | Loch Modan | 11 | | | |

*Kalimdor — category 14778, rolled up by 62355 — 20 achievements, 239 criteria*

| ID | Zone | # | ID | Zone | # |
| --- | --- | --- | --- | --- | --- |
| 845 | Ashenvale | 18 | **62356** | **Mount Hyjal** | **9** |
| 852 | Azshara | 19 | 736 | Mulgore | 14 |
| 750 | The Barrens | 25 | **63684** | **Shen'dralas** | **6** |
| 844 | Darkshore | 9 | 856 | Silithus | 6 |
| 848 | Desolace | 15 | 847 | Stonetalon Mountains | 11 |
| 728 | Durotar | 11 | 851 | Tanaris | 20 |
| 850 | Dustwallow Marsh | 7 | 842 | Teldrassil | 11 |
| 853 | Felwood | 12 | 846 | Thousand Needles | 9 |
| 849 | Feralas | 16 | 854 | Un'Goro Crater | 7 |
| 855 | Moonglade | 1 | 857 | Winterspring | 13 |

310 + 239 = **549** type-43 criteria, which is exactly the number of type-43 criteria in the
`Criteria` table that any achievement references. Forever's `Criteria` table holds 551 type-43 rows;
the 2 extras (criteria assets 1417 and 1557) are orphans belonging to no achievement and matching no
`WorldMapOverlay` row. Derived from `Achievement`, `Criteria`, `CriteriaTree` and `WorldMapOverlay`
CSVs fetched this session from
[wago.tools at build 1.60.1.71427](https://wago.tools/db2/Achievement/csv?build=1.60.1.71427).

**Moonglade has exactly 1 criterion.** Worth noting as an edge case for any per-Zone progress UI.

**No Outland, Northrend, or any other Continent appears.** This is consistent with GLOSSARY.md's
"two continents, plus a small number of separately-mapped islands" — no contradiction found.

## §3 — How new Forever content is wired in

New content is added as **new Zone achievements inside the existing Continent rollups**, not as a new
Continent and not as extra criteria bolted onto old Zone achievements.

- **Riverglades** → new achievement **62354**, category 14777 (Eastern Kingdoms), and criterion
  `117287`-adjacent type-8 entry inside 62353. Its 12 criteria name `Bolder'ok`, `Bristle Hills`,
  `Farholde Keep`, `Meadowsbrook`, `Powderfuse Port`, `Rog'mar`, `Sunnyglade`, `Terral's Watch`,
  `Turner's Logging Camp`, `Twilight's Shroud`, `Wheeler's Grange`, `Windstead` — overlay IDs
  5074–5086.
- **Mount Hyjal** → new achievement **62356**, category 14778 (Kalimdor), inside 62355. 9 criteria,
  overlay IDs 4988–4996.
- **Shen'dralas** → new achievement **63684**, category 14778, inside 62355. 6 criteria, overlay IDs
  5029–5035. *This zone was not named in the issue but is a fourth new Forever zone and it does carry
  an explore achievement — it must not be missed.*
- **Zephras Isle** → **no explore achievement, no explore criteria.** See §5.

**The nine new dungeons have no exploration achievements.** All 43 achievements containing type-43
criteria are the Zone achievements listed in §2; none references a dungeon map. Dungeons are scored
by *completion* and *boss kill* achievements instead, in categories 15593 `Dungeons` and 14821
`Boss Kills` — e.g. `Novice Spelunker` (62031), `Experienced Spelunker` (62032), `Master Spelunker`
(62033), whose criteria are type 0 (kill creature) against final bosses, plus one type-78 either/or
node (`Ragefire Chasm or Hall of Thanes`).

Rather than repeat a weak-source dungeon list, here are the new dungeon maps as they appear in
Forever's own `Map` DB2 (`InstanceType = 1`, IDs outside the Classic range), cross-checked against
the Spelunker criteria: `Ruins of Lordaeron` (2999), `Excavation Site: Wetlands` (2998),
`City of Dalaran` (2959), `The Drowned City` (2970), `Krol'dok Stronghold` (3039), `Alcaz Prison`
(2994), `Blackmaw Hold` (2974), `The Shaper's Terrace` (3001), `The Hall of Thanes` (3065). That is
nine, and all nine appear as Spelunker criteria — consistent with the "nine new dungeons" framing,
though Blizzard never labels them as such in the data. `Map` also contains further new instance maps
(`Karazhan Crypts` 2875, `Manor Mistmantle` 3109, `Archimonde's Fall` 3049, and others) that do not
appear in the Spelunker achievements, so treat "nine" as the dungeon-achievement count, not the
total count of new instance maps.

## §4 — Criteria are enumerable at runtime; `assetID` is return 8

Blizzard's own code on the `forever` branch pins the signature. From
`Blizzard_AchievementUI/Mainline/Blizzard_AchievementUI.lua`, which Forever loads because
`AllowLoadGameType mainline` names the code *family* that `camelot` belongs to
([source](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_AchievementUI/Mainline/Blizzard_AchievementUI.lua),
lines 1584–1586 and 2078):

```lua
local numCriteria = GetAchievementNumCriteria(id);
for i = 1, numCriteria do
	local criteriaString, criteriaType, criteriaCompleted, quantity, reqQuantity,
	      charName, criteriaFlags, assetID, quantityString = GetAchievementCriteriaInfo(id, i);

	if criteriaType == CRITERIA_TYPE_ACHIEVEMENT and assetID then
```

So on Interface 16001:

| # | Return | Note |
| --- | --- | --- |
| 1 | `criteriaString` | localized Area name — **display only** |
| **2** | **`criteriaType`** | **43 = exploration** |
| 3 | `completed` | boolean, per-character |
| 4 | `quantity` | |
| 5 | `reqQuantity` | |
| 6 | `charName` | |
| 7 | `flags` | `EVALUATION_TREE_FLAG_PROGRESS_BAR` is tested against this |
| **8** | **`assetID`** | **numeric `WorldMapOverlay.ID` for type 43** |
| 9 | `quantityString` | |
| 10–13 | `criteriaID`, `eligible`, `duration`, `elapsed` | documented on the wiki, not used by the Forever UI code |

warcraft.wiki.gg confirms the same ordering and explicitly lists `forever` availability as "added in
1.60.1"
([API GetAchievementCriteriaInfo](https://warcraft.wiki.gg/wiki/API_GetAchievementCriteriaInfo)).
`GetAchievementCriteriaInfoByID(achievementID, criteriaID)` is also listed and returns the same
tuple.

Note that **`C_AchievementInfo` does not expose criteria functions.** Forever's
`AchievementInfoDocumentation.lua` declares only `AreGuildAchievementsEnabled`, `GetRewardItemID`,
`GetSupercedingAchievements`, `IsGuildAchievement`, `IsValidAchievement` and `SetPortraitTexture`
([source](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/AchievementInfoDocumentation.lua)).
The criteria accessors remain **untyped FrameXML globals** — they are absent from
`Blizzard_APIDocumentationGenerated` entirely, which is why they carry no Secret-Values annotation
and return plain numbers. The useful events are there though: `CRITERIA_UPDATE`, `CRITERIA_COMPLETE`
(payload `criteriaID`) and `CRITERIA_EARNED`.

**`assetID` → overlay join verified offline.** Of the 549 type-43 criteria reachable from an
achievement, **549 join to a `WorldMapOverlay.ID`** — zero misses. And every single achievement's
criteria resolve to exactly **one** `UiMapArtID`, so the achievement itself identifies the Zone
unambiguously. Confirms the sibling finding that type 43's asset is a `WorldMapOverlay.ID`, not an
areaID; the areaIDs hang off the overlay row as `AreaID_0..AreaID_3`.

**One trap worth flagging.** Forever ships two map-art generations. The explore criteria point at
overlays in the `1194`–`1266` art range for the 40 original Zones, but `UiMapXMapArt` currently
links most of those `UiMapID`s to a *newer* `21xx` art set whose 532 overlays are referenced by no
criterion at all. Five Zones are exceptions whose criteria already point at the live art
(Mulgore `1200`, Redridge `2121`, Mount Hyjal `1997`, Riverglades `2054`, Shen'dralas `2132`).
**Do not resolve a criterion's overlay by looking up the Zone's current `UiMapArtID`** — it will miss
for 38 of 43 Zones. Go the other direction: criterion `assetID` → overlay row → `AreaID_0..3`.

## §5 — Zephras Isle and the Skyborne

**Skyborne is real, and it is a new playable race — in fact two.** Forever's `ChrRaces` DB2 contains
`High Order Skyborne` (ID 95, `FactionID` 3629) and `Windshaper Skyborne` (ID 96, `FactionID` 3628,
`Alliance = 1`), both with `ClientFileString = Skyborne`, `StartingLevel = 1`, and the lore name
`Shen'dorei`. The High Order lore text explicitly reads: *"When the wind spirits disappeared from
**Zephras Isle**, the High Order realized that the Skyborne's utter dependence upon their elemental
patrons had left them dangerously vulnerable."* So: one Skyborne race per faction, a level-1 start,
and a lore tie to Zephras Isle.

**Zephras Isle is a separately-mapped island, not part of either Continent.** `UiMap` 2521
`Zephras Isle` has `ParentUiMapID = 947` (Azeroth) — not 1414 (Kalimdor) or 1415 (Eastern Kingdoms).
`Map` 2991 is its own world map. This fits GLOSSARY.md's "two continents, plus a small number of
separately-mapped islands" precisely.

**And it has no exploration achievement.** There is no `Explore Zephras Isle` achievement, no
Zephras category, and not one type-43 criterion anywhere in Forever's `Criteria` table resolves to a
Zephras overlay. Zephras Isle *does* have 20 `WorldMapOverlay` rows under `UiMapArtID` 2031 — the
map fog reveals normally as you explore it — but **none of those 20 overlays is scored by any
achievement.**

This answers the issue's question better than the question assumed:

- The Zephras Isle criteria are not "unreachable for non-Skyborne characters" — **they do not
  exist.**
- There is **no** parallel starting-zone achievement for other races, because there is no
  starting-zone achievement at all. Elwynn Forest, Durotar, Dun Morogh, Mulgore, Teldrassil and
  Tirisfal Glades are scored as ordinary Zones.
- `Explore Azeroth`'s own description scopes it deliberately: *"Complete the zone map for all
  existing zones in **Eastern Kingdoms and Kalimdor** on a single character."* Zephras Isle is
  excluded by design.

**There are therefore zero permanently-unreachable exploration criteria on Forever.** Every one of
the 549 criteria is reachable by every character: `Faction = -1` on all 43 Zone achievements (both
factions), and — decisively — **not one of the 551 type-43 criteria carries a `Modifier_tree_ID`**,
so there is no race, class, faction or level gating on any explore criterion in the game. The addon
needs no "unreachable criteria" concept.

Whether Zephras Isle is *reachable* only by Skyborne characters is a separate, gameplay question
that the DB2 and interface code do not settle, and it does not affect achievement completion either
way. Weak sources assert it is Skyborne-only and reached by no other means
([theclick.gg](https://www.theclick.gg/wow-forever-new-zones/), **weak — SEO guide site**).

---

## Unverified / needs in-game verification

Everything above is from Blizzard interface code and Forever DB2 at the shipped build. Three things
remain genuinely open.

**1. That the runtime API returns what DB2 implies.** The join was verified offline; confirm the
client agrees. Run on any character:

```lua
-- Expect: 12 criteria, each type 43, each assetID in 5074..5086.
local id = 62354 -- Explore Riverglades
print("numCriteria", GetAchievementNumCriteria(id))
for i = 1, GetAchievementNumCriteria(id) do
    local s, cType, done, qty, req, who, flags, assetID, qStr, critID = GetAchievementCriteriaInfo(id, i)
    print(i, s, "type=", cType, "assetID=", assetID, type(assetID), "done=", done, "critID=", critID)
end
```

Check that `assetID` prints as a `number`, not a string and not a Secret Value.

**2. The full rollup walk, including the two `Explorer` rows.** Confirm which of 62382 / 64015 is
live for the current ruleset:

```lua
for _, id in ipairs({62053, 62353, 62355, 62382, 64015}) do
    local _, name, _, completed = GetAchievementInfo(id)
    print(id, name, "valid=", C_AchievementInfo.IsValidAchievement(id), "completed=", completed,
          "numCriteria=", GetAchievementNumCriteria(id))
end
```

**3. That no Zone achievement is hidden from a given character.** Enumerate the two categories
directly and confirm 23 and 20:

```lua
for _, cat in ipairs({14777, 14778}) do
    local n = GetCategoryNumAchievements(cat)
    print("category", cat, GetCategoryInfo(cat), "n=", n)
    for i = 1, n do
        local aid, name = GetAchievementInfo(cat, i)
        print("  ", aid, name, GetAchievementNumCriteria(aid))
    end
end
```

Also still unverified: whether Zephras Isle is literally unreachable for non-Skyborne characters
(only weak sources say so), and whether the orphan type-43 criteria 1417 / 1557 ever surface.

## Implications for the addon

1. **Decision 5 is sound and the work is bounded.** 549 criteria across 43 achievements, all
   enumerable at runtime, all per-character. No Secret Values in the path.
2. **Enumerate from the two categories, not a hardcoded ID list.** `GetCategoryNumAchievements` +
   `GetAchievementInfo(cat, i)` over 14777 and 14778 picks up Riverglades, Mount Hyjal and
   Shen'dralas for free, and will pick up whatever Blizzard adds next without an addon patch.
   Hardcode only the two category IDs.
3. **The achievement API alone is enough to know *which* Areas remain** — `completed` on each
   criterion, plus `criteriaString` for the name. It is **not** enough to know *where to go*:
   `assetID` gives an overlay ID, but
   `C_MapExplorationInfo.GetExploredMapTextures` returns only the explored subset with no areaID, so
   the **Unexplored** geometry must still be bundled offline, keyed by `WorldMapOverlay.ID`. The
   bundle is the geometry, not the checklist.
4. **Key the bundle on `WorldMapOverlay.ID`, and resolve overlay → area, never zone-art → overlay.**
   See the art-generation trap in §4: 38 of 43 Zones' criteria point at an older art set than
   `UiMapXMapArt` currently links. Ship `overlayID → {AreaID_0..3, offsets, size}` and join from the
   criterion.
5. **Drop any notion of unreachable criteria.** No `Modifier_tree_ID` on any explore criterion, every
   achievement `Faction = -1`. A completionist addon on Forever can promise 100% to every character.
6. **Zephras Isle needs explicit handling as "revealable but unscored."** 20 overlays, 0 criteria.
   Decide deliberately whether to draw **Pin**s there — per GLOSSARY.md, "areas that reveal on the
   map without scoring are deliberately not tracked," which argues for *no* Pins on Zephras Isle.
   Worth surfacing to the player, since the map visibly has fog the addon ignores.
7. **No dungeon work.** Dungeons have no exploration criteria at all; they are out of scope.
8. **Moonglade (1 criterion) and Deadwind Pass (3) are the degenerate cases** for any per-Zone
   progress bar or "x of y" display.
9. **The UI entry point is Legacy Challenges, not the achievement frame.** If the addon links to an
   achievement, call `ShowAchievementFrameForAchievement(id)` — on Forever that routes to
   `ShowLegacyChallenge(achievementID, closeOtherWindows)`. Do not assume `AchievementFrame` exists
   in its retail form, and note `ACHIEVEMENTUI_MAX_SUMMARY_ACHIEVEMENTS = 0` on this game type.
10. **Watch `CRITERIA_UPDATE` and `CRITERIA_EARNED`** to refresh **Pin**s as Areas are revealed;
    `CRITERIA_COMPLETE` carries a `criteriaID` payload.

## Sources

| Source | What it established | Strength |
| --- | --- | --- |
| [`forever` branch `version.txt`](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/version.txt) | Branch is build `1.60.1.71427`, matching the DB2 build used | **Strong** — Blizzard code |
| [`Camelot/Blizzard_AchievementUI.lua`](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_AchievementUI/Camelot/Blizzard_AchievementUI.lua) | Forever's game type is `camelot`; achievements reskinned as Legacy Challenges | **Strong** — Blizzard code |
| [`Mainline/Blizzard_AchievementUI.lua`](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_AchievementUI/Mainline/Blizzard_AchievementUI.lua) | Exact `GetAchievementCriteriaInfo` signature: `criteriaType` = 2, `assetID` = 8 | **Strong** — Blizzard code |
| [`AchievementInfoDocumentation.lua`](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/AchievementInfoDocumentation.lua) | `C_AchievementInfo` exposes no criteria functions; criteria events listed | **Strong** — Blizzard code |
| [`Blizzard_LegacyChallenges.lua`](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_LegacySystem/Blizzard_LegacyChallenges.lua) | Legacy Challenges are achievements, enumerated with the stock category API | **Strong** — Blizzard code |
| [`Blizzard_LegacyAchievementOverrides.lua`](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_LegacySystem/Blizzard_LegacyAchievementOverrides.lua) | Points come from `C_Traits`, hence `Points = 0` in DB2 | **Strong** — Blizzard code |
| [`Blizzard_LegacySystem.toc`](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_LegacySystem/Blizzard_LegacySystem.toc) | `AllowLoadGameType: camelot` | **Strong** — Blizzard code |
| wago.tools DB2 at build `1.60.1.71427` — [`Achievement`](https://wago.tools/db2/Achievement/csv?build=1.60.1.71427), [`Criteria`](https://wago.tools/db2/Criteria/csv?build=1.60.1.71427), [`CriteriaTree`](https://wago.tools/db2/CriteriaTree/csv?build=1.60.1.71427), [`WorldMapOverlay`](https://wago.tools/db2/WorldMapOverlay/csv?build=1.60.1.71427), [`Achievement_Category`](https://wago.tools/db2/Achievement_Category/csv?build=1.60.1.71427), [`UiMap`](https://wago.tools/db2/UiMap/csv?build=1.60.1.71427), [`UiMapXMapArt`](https://wago.tools/db2/UiMapXMapArt/csv?build=1.60.1.71427), [`ChrRaces`](https://wago.tools/db2/ChrRaces/csv?build=1.60.1.71427), [`Map`](https://wago.tools/db2/Map/csv?build=1.60.1.71427) | All achievement IDs, criteria counts, overlay joins, category tree, Skyborne races, Zephras Isle mapping, dungeon maps | **Strong** — extracted client data at the exact shipped build |
| [wago.tools build index](https://wago.tools/api/builds) | `wowf` current build = `1.60.1.71427` | **Strong** |
| [API GetAchievementCriteriaInfo — warcraft.wiki.gg](https://warcraft.wiki.gg/wiki/API_GetAchievementCriteriaInfo) | Full 13-return signature; `forever` added 1.60.1; `GetAchievementCriteriaInfoByID` | **Medium-strong** — community wiki, agrees with Blizzard code |
| [Get to Know the Forever Legacy System — Blizzard](http://worldofwarcraft.blizzard.com/en-us/news/24307383) | Adventure category = 2 points; "Explore the entire world map on the same character"; points account-wide, spending per-character | **Strong** — official Blizzard |
| [theclick.gg — WoW Forever New Zones](https://www.theclick.gg/wow-forever-new-zones/) | Claim that Zephras Isle is Skyborne-only and otherwise unreachable | **Weak — SEO guide site, uncorroborated** |
| [space4games.com](https://space4games.com/en/games-en/wow-forever-map/), [wowforeversite.wiki](https://wowforeversite.wiki/zones/), [overgear.com](https://overgear.com/guides/wow-forever/new-zones-overview/) | Zone level ranges, "44 zones", "nine dungeons" framing | **Weak — SEO guide sites**; used only for orientation, every substantive claim re-derived from DB2 |
