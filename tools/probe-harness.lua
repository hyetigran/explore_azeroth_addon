-- Minimal WoW API stub, enough to run the probe outside the game.
local ns = {}
SlashCmdList = {}
function CreateFrame() return { RegisterEvent = function() end, SetScript = function() end } end
function GetBuildInfo() return "1.60.1", "71427", "Dec 16 2026", 16001 end
function UnitName() return "Probey" end
function UnitLevel() return 23 end
function UnitFactionGroup() return "Alliance" end
function UnitRace() return "Human", "Human" end
function UnitClass() return "Mage", "MAGE" end

local CURRENT_UIMAP = 1426 -- Dun Morogh
C_Map = {
  GetBestMapForUnit = function() return CURRENT_UIMAP end,
  GetPlayerMapPosition = function() return { GetXY = function() return 0.42, 0.71 end } end,
  -- Pretend the live art is the newer 21xx one for most zones, as predicted.
  GetMapArtID = function(uiMapID)
    local map = { [1426] = 2160 }
    return map[uiMapID] or (2100 + (uiMapID % 90))
  end,
}

-- Fake "explored": claim the first half of each art's pieces are revealed, using
-- the vendored full set so the offsets are real.
C_MapExplorationInfo = {
  GetExploredMapTextures = function(uiMapID)
    local info
    for _, v in pairs(ns.MapExplore.achievements) do if v[1] == uiMapID then info = v break end end
    if not info then return nil end
    local full = ns.MapReveal[info[2]]
    if not full then return nil end
    local keys = {}
    for k in pairs(full) do keys[#keys+1] = k end
    table.sort(keys)
    local out = {}
    for i = 1, math.floor(#keys / 2) do
      local w, h, x, y = keys[i]:match("^(%d+):(%d+):(%d+):(%d+)$")
      -- Client reports PADDED dimensions at the true offset: that is the whole point.
      out[#out+1] = { textureWidth = 256, textureHeight = 256,
                      offsetX = tonumber(x), offsetY = tonumber(y), fileDataIDs = { 1, 2 } }
    end
    return out
  end,
}

local ACH_NAMES = setmetatable({}, { __index = function(_, k) return "Explore Zone " .. k end })
function GetAchievementInfo(id) return id, ACH_NAMES[id] end
-- Criteria count mirrors the vendored piece count; half complete.
function GetAchievementNumCriteria(id)
  local info = ns.MapExplore and ns.MapExplore.achievements[id]
  if not info then return 0 end
  local n = 0
  for _ in pairs(ns.MapExplore.pieces[info[2]] or {}) do n = n + 1 end
  return n
end
function GetAchievementCriteriaInfo(id, i)
  local n = GetAchievementNumCriteria(id)
  return "Criterion " .. i, 43, i <= math.floor(n / 2), 0, 0, nil, nil, 1000 + i
end

local lines = 0
local realprint = print
print = function(...) lines = lines + 1; realprint(...) end

local function run(path) assert(loadfile(path))("ExploreAzeroth", ns) end
run("ExploreAzeroth/Data/OpenMapExplore.lua")
run("ExploreAzeroth/Data/OpenMapReveal.lua")
run("ExploreAzeroth/Core.lua")

SlashCmdList.EXPLOREAZEROTH("")
realprint("\n[harness] chat lines: " .. lines)
realprint("[harness] report.sweep rows: " .. #(ExploreAzerothDB.report.sweep or {}))
