# Are map coordinates readable, or are they Secret Values?

Research for [issue #2](https://github.com/hyetigran/explore_azeroth_addon/issues/2).
Target: **World of Warcraft: Forever**, Interface **16001**, client **1.60.1**.
Researched 2026-12-16 against the `forever` branch of Blizzard's published interface code at
build **1.60.1 (71427)**.

## The question

Forever inherits Midnight-era **Secret Values**, which already break combat-log addons. Can an
addon still read the player's map position and compare/compute with coordinates? Specifically:
do `C_Map.GetPlayerMapPosition`, `C_Map.GetBestMapForUnit`, `C_Map.GetMapInfo` and the
map-canvas data-provider APIs return usable numbers, or opaque secrets? If opaque, can the
values at least be *passed through* to drawing APIs?

## The answer

**Map coordinates are plain, readable Lua numbers in Forever. They are not Secret Values.**
Addon code can inspect them, compare them, and do arithmetic on them — distances, bounding
boxes, nearest-neighbour ordering, interpolation along a route, all of it.

Confidence: **high** for the API-contract question (primary source: Blizzard's own generated API
documentation for the `forever` branch). **Medium-high** for "and therefore the Trail and Explore
Mode are buildable", because drawing mechanics and in-instance edge cases still want one
in-game smoke test (snippet at the end).

The "if opaque, can they be passed through?" fallback question is **moot** — nothing is opaque.

### Why: the API contract, from Blizzard's generated docs

Blizzard publishes a machine-generated API description per function, and it is the authority on
secrecy. The relevant fields are `SecretReturns = true` (always returns secrets),
`ConditionalSecret` / `Secret*` predicate flags (returns secrets under some condition), and
`SecretArguments` (whether the function will *accept* a secret).

In the `forever` branch's `MapDocumentation.lua`, all three functions in the ticket carry
**only** `SecretArguments = "AllowedWhenUntainted"` and no secrecy flag on their returns:

| Function | Secrecy flags | Returns |
| --- | --- | --- |
| `C_Map.GetPlayerMapPosition(uiMapID, unitToken)` | `SecretArguments = "AllowedWhenUntainted"` | `position` — `vector2` / `Vector2DMixin`, nilable |
| `C_Map.GetBestMapForUnit(unitToken)` | `SecretArguments = "AllowedWhenUntainted"` | `uiMapID` — `number`, nilable |
| `C_Map.GetMapInfo(uiMapID)` | `MayReturnNothing`, `SecretArguments = "AllowedWhenUntainted"` | `info` — `UiMapDetails` |

Source: [`MapDocumentation.lua` on the `forever` branch](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/MapDocumentation.lua)
(`GetBestMapForUnit` L49, `GetMapInfo` L312, `GetPlayerMapPosition` L437), mirrored at
[Townlong-Yak](https://www.townlong-yak.com/framexml/forever/Blizzard_APIDocumentationGenerated/MapDocumentation.lua).

Across the **entire** `MapDocumentation.lua` for `forever`, `SecretArguments` appears 34 times and
`SecretReturns`, `ConditionalSecret`, `SecretPayloads` and every `Secret*Restricted` predicate
appear **zero** times. The same is true of `MapExplorationDocumentation.lua`,
`MapConstantsDocumentation.lua`, `TaxiMapDocumentation.lua` and `AdventureMapDocumentation.lua`.

Stronger still: **`MapDocumentation.lua` is byte-identical between the `forever` branch (1.60.1,
build 71427) and the `live` mainline branch (12.1.7, build 71423).** Forever's map API is not a
cut-down or differently-restricted variant — it is literally the same declaration file as retail.

That absence is meaningful rather than an artefact of Forever's doc generator not emitting the
field: in the same branch, `UnitDocumentation.lua` uses `SecretReturns` 15 times and
`ConditionalSecret` 4 times — e.g. `UnitHealth` is declared with `SecretReturns = true`
([L1526-1540](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua)).
The generator does emit secrecy flags on this branch; the map namespace simply has none.

### Read `SecretArguments` the right way — it is a restriction, not a grant

`SecretArguments = "AllowedWhenUntainted"` describes what you may pass **in**, not what comes
**out**. It means only untainted (Blizzard) code may pass a Secret Value as an argument;
**addon code may not feed a secret `uiMapID` or `unitToken` into these functions.** In practice
this never bites a map addon, because nothing in Forever hands out secret map IDs. It is worth
knowing only so the flag is not misread as "these return secrets".

Primary definition of the field semantics:
[Secret Values — Secret arguments, warcraft.wiki.gg](https://warcraft.wiki.gg/wiki/Secret_Values).

### Blizzard's own Forever UI does arithmetic on these coordinates

`Blizzard_Minimap/Mainline/Minimap.lua` in the `forever` branch reads the player position and
multiplies it:

```lua
local mapID = C_Map.GetBestMapForUnit("player");
if mapID then
    local position = C_Map.GetPlayerMapPosition(mapID, "player");
    if position then
        local x, y = position:GetXY();
        ... math.floor(x * 100 + 0.5) ...
```

Source: [`Minimap.lua` L1442-1452, `forever` branch](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_Minimap/Mainline/Minimap.lua).

Strictly this is *Blizzard* code, which is untainted and may operate on secrets freely, so on its
own it does not prove addons can. Combined with the absence of any `SecretReturns` flag, though,
it is corroborating: the values are ordinary numbers, and Forever even ships a built-in minimap
coordinate readout behind the `minimapShowPlayerCoords` CVar.

### Why coordinates were never in scope for Secret Values

Blizzard's own statement of intent, from the WoWUIDev announcement that introduced the system:

> The overall goal of these API changes is to limit addons' ability to perform complex logic based
> off combat information, and thus optimally solve problems that would otherwise require player
> thought and coordination.

Source: *Midnight Public Alpha Addon API Changes*, WoW Team, 2025-10-01
([mirror](https://upload3.inven.co.kr/upload/2025/10/04/bbs/MidnightPublicAlphaAddonAPIChanges.pdf)).
The document is four pages on combat data, combat log, chat and addon comms. It never mentions
map position, coordinates, pins or the world map. The one position-adjacent passage is about
**Secret Anchors** — a frame that has had a secret passed into it loses access to its *own* anchor
and position APIs — which is about widget geometry, not world coordinates.

Note the announcement is Midnight-scoped. warcraft.wiki.gg's Forever change log confirms the
system carries over: the Midnight addon changes "will also be active in Forever"
([Patch 1.60.1/API changes](https://warcraft.wiki.gg/wiki/Patch_1.60.1/API_changes)). That is why
Forever's generated docs ship the full apparatus — `SecretPredicatesDocumentation.lua`,
`RestrictedActionsDocumentation.lua`, `SecretAspectConstantsDocumentation.lua` — while applying
none of it to the map namespace.

### The one position-related precondition, and why it does not apply

Forever does define a precondition called `RequiresPlayerPositionAccess`:

> Guarded APIs return no values if access to the player's position on the current map is
> restricted.

(`FailureMode = "ReturnNothing"` —
[`UnitPredicatesDocumentation.lua`](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitPredicatesDocumentation.lua).)

Blizzard described its effect in a blue post (Midnight 12.2.0 PTR Changes 1, build 71269,
2026-12-03, quoted on
[Patch 12.2.0/API changes](https://warcraft.wiki.gg/wiki/Patch_12.2.0/API_changes)):

> C_Navigation.GetDistance now returns no values when player position access is restricted, such
> as in instanced maps.

So the engine *does* have a notion of position access being restricted. But at build 71427 it
guards exactly **one** function in the whole API: `C_Navigation.GetDistance`
([`InGameNavigationDocumentation.lua` L13](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/InGameNavigationDocumentation.lua)) —
the distance-to-supertracked-waypoint readout. **No `C_Map` function is guarded by it.**

Likewise `SecretOnRestrictedMaps` ("Guarded APIs and events produce secret values when the player
is on an addon-restricted map such as a dungeon or raid") is **defined but guards zero APIs** in
the `forever` branch — a grep for it across all 644 generated doc files matches only its own
definition in `SecretPredicatesDocumentation.lua`.

**This is the main fragility in the answer.** The machinery to make map position secret on
restricted maps exists and is wired up; Blizzard has simply not pointed it at `C_Map`. They have
said explicitly that they "will be evaluating every single API throughout Alpha & Beta and making
adjustments". Treat non-secret coordinates as a *current* fact, re-checkable each patch, not a
guarantee.

**Pin expectations to the build number, not the interface version.** `RequiresPlayerPositionAccess`
did **not** ship with Forever at launch — git history of `InGameNavigationDocumentation.lua` shows it
absent at build 70790 (2026-11-04, launch day) and **added in 1.60.1 build 71309 on 2026-12-05**.
Since 1.60.1 spans builds 70707 through 71427+, "Interface 16001 / client 1.60.1" does not tell you
whether a given client has it. Restriction machinery is arriving mid-patch, so version-gating on
the interface number is not sufficient.

### One position API in Forever genuinely *is* secret

Worth knowing so it is not reached for by mistake: **`C_Unit.ClosestUnitPosition` is declared
`SecretReturns = true`** — unconditionally secret — in both the `forever` and `live` branches.
`UnitPosition` carries only `SecretArguments`, like the `C_Map` functions.

The pattern is consistent with everything else above: *your own* map position is readable; APIs
that would let an addon locate *other units* in space are locked down. Nothing the addon needs
falls on the wrong side of that line — exploration is about where the player is standing.

Also note there is **no way to pre-test position access**. `C_Secrets` exists in Forever (namespace
`C_Secrets`, system `SecretUtil`, 27 functions) and Forever's own UI calls into it, but it contains
no `CanAccessPlayerPosition`-style query. If a future patch does gate `C_Map`, the only detection
is to call and check the result.

Related, for completeness: an addon can ask whether map restrictions are active at all, via
`C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Map)` — the enum has
`Combat`, `Encounter`, `ChallengeMode`, `PvPMatch`, `Map`, `Chat`
([`RestrictedActionsConstantsDocumentation.lua`](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/RestrictedActionsConstantsDocumentation.lua)).
That is the clean way to degrade gracefully if the situation ever changes.

### Weak corroboration from the addon ecosystem

Treat this paragraph as **weak evidence** — it is forum and changelog material, not a contract.
Coordinate addons are reported to be alive post-Midnight: TomTom's recent releases (v4.2.3,
v4.2.11) are still actively hardening *nil*-coordinate handling and fallback coords
([CurseForge changelog](https://www.curseforge.com/wow/addons/tomtom/files/7482943)) — work that
would be pointless if the values had become opaque. By contrast, addons that died to Secret Values
died over **unit identity and health**, e.g. RareTrackerCore's author discontinuing it for that
reason ([CurseForge](https://www.curseforge.com/wow/addons/raretrackercore-rt)). The failure
pattern in the wild matches the API contract above: combat/unit telemetry restricted, map position
not.

### Not a secrecy problem, but still a real constraint

`C_Map.GetPlayerMapPosition` returns **nil in instanced content** — dungeons, raids,
battlegrounds, arenas. This is long-standing behaviour from Patch 7.1.0, entirely unrelated to
Secret Values ([warcraft.wiki.gg](https://warcraft.wiki.gg/wiki/API_C_Map.GetPlayerMapPosition)).
Consequence for us: always nil-check before calling `:GetXY()`, or the chained call errors. Since
exploration achievements are outdoor-world content, this costs the addon nothing beyond the guard.

Also noted while auditing: `MINIMAP_PING` carries `SecretPayloads = true` in Forever
([`MinimapDocumentation.lua` L255-270](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/MinimapDocumentation.lua)),
so other players' ping coordinates *are* secret. Irrelevant to this addon, but it shows the
distinction Blizzard is drawing: **your own position is yours; other people's live positional
telemetry is not.**

## Implications for the addon

- **Pins are safe.** `C_Map.GetBestMapForUnit` → `C_Map.GetPlayerMapPosition` → `:GetXY()` gives
  normalized 0-1 numbers, and `MapCanvasPinMixin:SetPosition(normalizedX, normalizedY)` is plain
  Lua that stores them and forwards to `MapCanvasMixin:SetPinPosition`
  ([`MapCanvas_DataProviderBase.lua` L414-419](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_MapCanvas/MapCanvas_DataProviderBase.lua)).
  Because that path does arithmetic in Lua, it would have *errored* on secrets — another sign the
  intended inputs are real numbers.
- **The Trail is viable.** Distance, ordering and interpolation between **Target Point**s are
  ordinary arithmetic on ordinary numbers. No `C_CurveUtil`/`C_DurationUtil`-style opaque-value
  workaround is needed.
- **Explore Mode is viable.** A time-budgeted route needs to compare candidate orderings by
  distance; that is exactly the arithmetic that is permitted.
- **Exploration state is also readable**, which is a bonus beyond the ticket's question:
  `C_MapExplorationInfo.GetExploredMapTextures(uiMapID)` and
  `C_MapExplorationInfo.GetExploredAreaIDsAtPosition(uiMapID, normalizedPosition)` both exist in
  Forever with **no** secrecy flags
  ([`MapExplorationDocumentation.lua`](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/MapExplorationDocumentation.lua)),
  and `MAP_EXPLORATION_UPDATED` fires on change.
- **Defensive coding worth adopting anyway:**
  - Nil-check `GetBestMapForUnit` and `GetPlayerMapPosition` on every read.
  - Keep the coordinate read behind one accessor, so if a future patch flags it, exactly one
    function changes.
  - Consider a startup assertion using `issecretvalue` (see snippet) that disables Trail/Explore
    Mode and logs rather than erroring, if coordinates ever turn secret.

## What remains unverified

1. **No in-game confirmation.** Everything above is read off Blizzard's published API description
   and interface source, not observed in a running 1.60.1 client. The docs are generated from the
   engine, so the risk is low, but it is not zero — flag this as doc-derived.
2. **Build drift, and it is demonstrably live.** Findings are pinned to `1.60.1 (71427)`
   (2026-12-14). Restriction tags are landing *within* 1.60.1 — `RequiresPlayerPositionAccess`
   appeared at build 71309, five weeks after launch. `Minimap:UpdateMouseoverAtPoint` becomes a
   no-op and is removed in 1.60.2. Re-run the grep each patch; do not treat this as settled.
3. **Whether `addonMapRestrictionsForced 1` also flips position access off** is unverified. The
   predicate is named for *position access* while the CVar is described in terms of *map type*, and
   no source explicitly links the two. Test empirically (see snippet).
4. **Which specific maps are "addon-restricted"** is not exposed in the interface source — Blizzard
   gives "dungeon or raid" as examples only. Whether Forever battlegrounds and arenas count could
   not be confirmed; `C_RestrictedActions.IsAddOnRestrictionActive` is the only reliable test.
5. **Secret Anchors interaction is untested.** If the addon ever passes a secret into one of its
   own pin frames (it should not need to), that frame's position APIs become inaccessible and the
   state propagates down the anchor chain. Not expected to arise, but not proven not to.
6. **Minimap Trail drawing itself is a separate open question.** This research establishes that
   the *numbers* are available; whether Forever still offers a usable mechanism for drawing a
   dotted line on the minimap (texture children, rotation handling, and the note that minimap
   rotation values are blocked during encounters) was not settled here and should be its own
   ticket.

## In-game verification snippet

Run this in a Forever client, standing outdoors, from a real addon file (not `/run`, so the
execution path is genuinely tainted — untainted code can read secrets freely and would give a
false pass):

```lua
local mapID = C_Map.GetBestMapForUnit("player")
local pos = mapID and C_Map.GetPlayerMapPosition(mapID, "player")
if not pos then
    print("EA: no position (instanced or phased?)")
    return
end
local x, y = pos:GetXY()
print("EA: mapID secret?", issecretvalue(mapID))
print("EA: x secret?", issecretvalue(x), "y secret?", issecretvalue(y))
print("EA: type", type(x), type(y))
-- the real test: arithmetic and comparison. Errors immediately if secret.
local ok, err = pcall(function() return (x * 100) + (y * 100), x > 0.5 end)
print("EA: arithmetic ok?", ok, err)
print("EA: coords", string.format("%.2f, %.2f", x * 100, y * 100))
print("EA: map restrictions active?",
    C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Map))
```

Expected on a passing result: both `issecretvalue` calls print `false`, `type` prints `number`,
`arithmetic ok?` prints `true`, and the coordinates match the built-in readout
(`/console minimapShowPlayerCoords 1`).

**Then force the restricted-map state and run it again.** Forever ships the simulation CVar, so
this can be tested without zoning anywhere:

```
/console addonMapRestrictionsForced 1
```

Confirmed present in Forever's CVar table with the description *"If set, APIs guarded by current
map type will be restricted, or may return secrets"* (default `0`, not persisted across restarts) —
[Ketho/BlizzardInterfaceResources, `forever` branch](https://github.com/Ketho/BlizzardInterfaceResources/blob/forever/Resources/CVars.lua).
Siblings `addonCombatRestrictionsForced`, `addonEncounterRestrictionsForced`,
`addonChallengeModeRestrictionsForced`, `addonChatRestrictionsForced` and
`addonPvPMatchRestrictionsForced` are all present too.

If coordinates stay readable with that CVar set, the answer holds even under map restrictions,
which would close out the single largest residual risk in this document.

## Source trust notes

- **Primary / highest trust:** Blizzard's generated API documentation and interface source on the
  `forever` branch (via [Gethe/wow-ui-source](https://github.com/Gethe/wow-ui-source/tree/forever),
  mirrored by [Townlong-Yak](https://www.townlong-yak.com/framexml/forever/)). These are dumps of
  Blizzard's own files; they are the contract.
- **Primary, but Midnight-scoped:** Blizzard's WoWUIDev *Midnight Public Alpha Addon API Changes*
  post. Authoritative on intent and on the Secret Value rules; not Forever-specific.
- **High trust, community-maintained:** [warcraft.wiki.gg](https://warcraft.wiki.gg) API and patch
  pages. Accurate and well sourced, but a transcription of the above rather than the thing itself.
- **Weak evidence, used for nothing load-bearing:** SEO addon-guide sites and aggregator blogs
  that surfaced in searches. None of the conclusions above rest on them.
