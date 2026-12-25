-- Issue #15: the proof. Verifies the chosen join rule -- criterion -> Target Point
-- by area name, plus a two-entry alias table -- against a recorded probe run.
--   usage: lua tools/verify-join.lua [path/to/ExploreAzeroth.lua]
-- Default is the committed run from 2026-12-25 (level 39 Alliance, build 1.60.1.71619).

local ns = {}
local function ld(p) assert(loadfile(p))("EA", ns) end
ld("ExploreAzeroth/Data/OpenMapExplore.lua"); ld("ExploreAzeroth/Data/OpenMapReveal.lua")
dofile(arg[1] or "prototype/art-join-evidence/run-2026-12-25.lua")
local rep = ExploreAzerothDB.report
local function trim(s) return (s:gsub("^%s+",""):gsub("%s+$","")) end

-- The two Blizzard string divergences, as an alias table (criterion name -> area name).
local ALIAS = { ["legash encampment"] = "legashi encampment", ["timbermaw hold"] = "blackmaw hold" }

local zonesOk, zonesBad, totC, resolved = 0, {}, 0, 0
local pinnable, pinned = 0, 0
for _, z in ipairs(rep.zones) do
  local byName = {}
  for key, p in pairs(z.pieces or {}) do
    for _, nm in ipairs(p.areaNames or {}) do
      if type(nm)=="string" then byName[trim(nm):lower()] = {key=key, p=p} end
    end
  end
  local bad, claimed = {}, {}
  for _, c in ipairs(z.criteria or {}) do
    totC = totC + 1
    local nm = c.name and trim(c.name):lower()
    nm = ALIAS[nm] or nm
    local m = nm and byName[nm]
    if m and not claimed[m.key] then
      resolved = resolved + 1; claimed[m.key] = true
      if not c.completed then
        pinnable = pinnable + 1
        if m.p.x and m.p.y then pinned = pinned + 1 end
      end
    else
      bad[#bad+1] = ("crit %s %q%s"):format(tostring(c.criteriaID), tostring(c.name), m and " (duplicate claim)" or "")
    end
  end
  if #bad == 0 then zonesOk = zonesOk + 1
  else zonesBad[#zonesBad+1] = ("  %-26s %s"):format(z.name, table.concat(bad, "; ")) end
end
print("== FINAL RULE: criterion -> Target Point, by area name + 2 aliases ==")
print(("  criteria resolved to a Target Point: %d/%d (%.2f%%)"):format(resolved, totC, 100*resolved/totC))
print(("  ZONES AGREEING: %d/43"):format(zonesOk))
for _, l in ipairs(zonesBad) do print(l) end
print(("  incomplete criteria on this character: %d, all with coordinates: %s")
  :format(pinnable, tostring(pinnable == pinned)))

-- The merging question: did the client merge pieces in Ashenvale / Feralas / Wetlands?
print("\n== merging check (moot under the criteria rule, but recorded) ==")
for _, z in ipairs(rep.zones) do
  if z.name:match("Ashenvale") or z.name:match("Feralas") or z.name:match("Wetlands") then
    print(("  %-22s explored textures=%d, criteria=%d, all keys distinct=%s")
      :format(z.name, #z.explored, #z.criteria, tostring((function()
        local s, n = {}, 0
        for _, t in ipairs(z.explored) do if not s[t.key] then s[t.key]=true; n=n+1 end end
        return n == #z.explored end)())))
  end
end
