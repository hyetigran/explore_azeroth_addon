-- PROTOTYPE (throwaway, issue #8): dump the vendored Explore.lua pieces as JSON for offline audit.
-- Run: lua5.5 tools/prototype-target-point-audit/dump.lua > /path/to/pieces.json
local ns = {}
local chunk = assert(loadfile("ExploreAzeroth/Data/OpenMapExplore.lua"))
chunk("ExploreAzeroth", ns)

local function esc(s) return (s:gsub('[%c"\\]', function(c)
  return ({['"']='\\"', ['\\']='\\\\', ['\n']='\\n'})[c] or string.format('\\u%04x', c:byte()) end)) end

local arts = {}
for art in pairs(ns.MapExplore.pieces) do arts[#arts+1] = art end
table.sort(arts)

-- art -> achievement/uiMapID, from the achievements table
local artMeta = {}
for ach, v in pairs(ns.MapExplore.achievements) do
  artMeta[v[2]] = { uiMapID = v[1], achievement = ach }
end

io.write("[\n")
local first = true
for _, art in ipairs(arts) do
  local keys = {}
  for k in pairs(ns.MapExplore.pieces[art]) do keys[#keys+1] = k end
  table.sort(keys)
  for _, k in ipairs(keys) do
    local p = ns.MapExplore.pieces[art][k]
    local meta = artMeta[art] or {}
    if not first then io.write(",\n") end
    first = false
    local areas = {}
    for _, a in ipairs(p[2] or {}) do areas[#areas+1] = tostring(a) end
    io.write(string.format(
      '{"art":%d,"key":"%s","achievement":%s,"uiMapID":%s,"areaIDs":[%s],"x":%s,"y":%s,"outline":%s,"indoor":%s}',
      art, esc(k), tostring(p[1] or "null"), tostring(meta.uiMapID or "null"),
      table.concat(areas, ","), tostring(p[3] or "null"), tostring(p[4] or "null"),
      p[5] and ('"'..esc(p[5])..'"') or "null", p.indoor and "true" or "false"))
  end
end
io.write("\n]\n")
