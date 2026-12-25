-- Minimal WoW API stub, enough to run the probe outside the game.
--
-- The stub is deliberately built from the *vendored* tables so the dry run
-- exercises the real code path: the live art is derived from MapRevealCriteria
-- (the art its criteria are keyed on), explored textures are emitted with the
-- LIVE art's exact keys, and criteriaIDs come from MapRevealCriteria. So a clean
-- dry run means "the probe runs and the join holds against our own data", not
-- "the join holds in game" -- only a launch can say that.
local ns = {}
SlashCmdList = {}
function CreateFrame() return { RegisterEvent = function() end, SetScript = function() end } end
function GetBuildInfo() return "1.60.1", "71427", "Dec 16 2026", 16001 end
function UnitName() return "Probey" end
function UnitLevel() return 60 end
function UnitFactionGroup() return "Alliance" end
function UnitRace() return "Human", "Human" end
function UnitClass() return "Mage", "MAGE" end
function date(fmt) return "1970-01-01 00:00:00" end

-- ---------------------------------------------------------------------------
-- Derived fixtures: achievement -> live art, and achievement -> criteria list.
-- Built after the data files load, at the bottom of this file.
-- ---------------------------------------------------------------------------
local liveArtOf, criteriaOf = {}, {}

local CURRENT_UIMAP = 1434 -- Stranglethorn Vale: the zone the live sample came from
C_Map = {
  GetBestMapForUnit = function() return CURRENT_UIMAP end,
  GetPlayerMapPosition = function() return { GetXY = function() return 0.42, 0.71 end } end,
  GetMapArtID = function(uiMapID)
    for ach, info in pairs(ns.MapExplore.achievements) do
      if info[1] == uiMapID then return liveArtOf[ach] or info[2] end
    end
  end,
  GetAreaInfo = function(areaID) return "Area " .. tostring(areaID) end,
}

-- Explored textures: emit the live art's own keys verbatim for the first half of
-- its pieces. If the probe reports a miss on these, the probe is wrong, not the game.
C_MapExplorationInfo = {
  GetExploredMapTextures = function(uiMapID)
    local ach
    for a, info in pairs(ns.MapExplore.achievements) do if info[1] == uiMapID then ach = a break end end
    if not ach then return nil end
    local art = liveArtOf[ach] or ns.MapExplore.achievements[ach][2]
    local full = ns.MapReveal[art]
    if not full then return nil end
    local keys = {}
    for k in pairs(full) do keys[#keys + 1] = k end
    table.sort(keys)
    local out = {}
    for i = 1, math.floor(#keys / 2) do
      local w, h, x, y = keys[i]:match("^(%d+):(%d+):(%d+):(%d+)$")
      out[#out + 1] = { textureWidth = tonumber(w), textureHeight = tonumber(h),
                        offsetX = tonumber(x), offsetY = tonumber(y), fileDataIDs = { 1, 2 } }
    end
    return out
  end,
}

local ACH_NAMES = setmetatable({}, { __index = function(_, k) return "Explore Zone " .. k end })
function GetAchievementInfo(id) return id, ACH_NAMES[id] end
function GetAchievementNumCriteria(id) return #(criteriaOf[id] or {}) end
function GetAchievementCriteriaInfo(id, i)
  local c = (criteriaOf[id] or {})[i]
  if not c then return nil end
  -- Return 10 is criteriaID: the key MapRevealCriteria is keyed on. Half complete.
  return c.name, 43, (i % 2 == 0), 0, 0, nil, nil, c.assetID, nil, c.criteriaID
end

local lines = 0
local realprint = print
print = function(...) lines = lines + 1; realprint(...) end

local function run(path) assert(loadfile(path))("ExploreAzeroth", ns) end
run("ExploreAzeroth/Data/OpenMapExplore.lua")
run("ExploreAzeroth/Data/OpenMapReveal.lua")

-- Build the fixtures now that the tables exist.
do
  local tally = {}
  for art, joins in pairs(ns.MapRevealCriteria) do
    for _, v in pairs(joins) do
      tally[v[1]] = tally[v[1]] or {}
      tally[v[1]][art] = (tally[v[1]][art] or 0) + 1
    end
  end
  for ach, t in pairs(tally) do
    local best, bv = nil, -1
    for art, n in pairs(t) do if n > bv then best, bv = art, n end end
    liveArtOf[ach] = best
  end
  -- Criteria per achievement, taken straight from MapRevealCriteria where it exists,
  -- else one per vendored piece (the five "piece is its own place" zones).
  for ach, info in pairs(ns.MapExplore.achievements) do
    local list = {}
    local art = liveArtOf[ach]
    if art then
      for _, joins in pairs(ns.MapRevealCriteria) do
        for key, v in pairs(joins) do
          if v[1] == ach then list[#list + 1] = { name = "Criterion " .. v[2], criteriaID = v[2], assetID = 0 } end
        end
      end
    else
      local i = 0
      for _ in pairs(ns.MapExplore.pieces[info[2]] or {}) do
        i = i + 1
        list[#list + 1] = { name = "Criterion " .. i, criteriaID = 90000 + i, assetID = 0 }
      end
    end
    table.sort(list, function(a, b) return a.criteriaID < b.criteriaID end)
    criteriaOf[ach] = list
  end
end

run("ExploreAzeroth/Core.lua")

SlashCmdList.EXPLOREAZEROTH("")
realprint("\n[harness] chat lines: " .. lines)
local r = ExploreAzerothDB.report
realprint("[harness] report.zones: " .. #(r.zones or {}))
local s = r.recordSummary or {}
realprint(("[harness] explored=%s exactHits=%s misses=%s noLiveArt=%s noCritID=%s"):format(
  tostring(s.exploredTextures), tostring(s.exactKeyHits), tostring(s.exactKeyMisses),
  tostring(s.zonesWithoutLiveArt), tostring(s.criteriaWithoutCriteriaID)))
