-- Issue #15: settle the art-join rule from one recorded probe run.
--
-- Usage: lua tools/analyze-record.lua [path/to/ExploreAzeroth.lua]
--   default path: the live Forever SavedVariables file.
--
-- The probe records raw material; this scores every candidate join rule against
-- it, so the rule is chosen from evidence rather than assumed. Each rule prints a
-- per-zone pass/fail and a 43-zone total -- the sweep the ticket asks for.

local path = arg[1] or
  "/Applications/World of Warcraft/_forever_/WTF/Account/305383835#1/SavedVariables/ExploreAzeroth.lua"

local ns = {}
local function load_data(p) assert(loadfile(p))("ExploreAzeroth", ns) end
load_data("ExploreAzeroth/Data/OpenMapExplore.lua")
load_data("ExploreAzeroth/Data/OpenMapReveal.lua")
local E, R, C = ns.MapExplore, ns.MapReveal, ns.MapRevealCriteria

local chunk, err = loadfile(path)
if not chunk then
  io.stderr:write("cannot read SavedVariables: " .. tostring(err) .. "\n")
  io.stderr:write("run /ea in game, then LOG OUT (the file is written on logout).\n")
  os.exit(1)
end
chunk()
local report = ExploreAzerothDB and ExploreAzerothDB.report
if not (report and report.zones) then
  io.stderr:write("no report.zones in SavedVariables -- is this an older run?\n")
  os.exit(1)
end

local function parse(k) local w,h,x,y=k:match("^(%d+):(%d+):(%d+):(%d+)$")
  return tonumber(w),tonumber(h),tonumber(x),tonumber(y) end
local function cnt(t) local n=0 for _ in pairs(t or {}) do n=n+1 end return n end
local function pct(a,b) return b>0 and (100*a/b) or 0 end

print(("probe run %s, build %s (%s)"):format(
  tostring(report.ran), tostring(report.build and report.build[1]), tostring(report.build and report.build[2])))
print(("character: %s, level %s %s"):format(
  tostring(report.player and report.player.name), tostring(report.player and report.player.level),
  tostring(report.player and report.player.faction)))
print(("zones recorded: %d\n"):format(#report.zones))

-- ---------------------------------------------------------------------------
-- RULE 1. Does the client's texture key match MapReveal[liveArt] byte-for-byte?
-- ---------------------------------------------------------------------------
print("== RULE 1: client key == MapReveal[liveArt] key, exactly ==")
local r1 = { hit = 0, miss = 0, zonesClean = 0, zonesDirty = {} }
for _, z in ipairs(report.zones) do
  local full = z.liveArt and R[z.liveArt]
  local hit, miss = 0, 0
  for _, t in ipairs(z.explored or {}) do
    if full and full[t.key] then hit = hit + 1 else miss = miss + 1 end
  end
  r1.hit, r1.miss = r1.hit + hit, r1.miss + miss
  if miss == 0 then r1.zonesClean = r1.zonesClean + 1
  else r1.zonesDirty[#r1.zonesDirty+1] = ("  %-22s liveArt %s: %d/%d miss"):format(z.name, tostring(z.liveArt), miss, hit+miss) end
end
print(("  textures: %d hit, %d miss (%.1f%% exact)"):format(r1.hit, r1.miss, pct(r1.hit, r1.hit+r1.miss)))
print(("  zones clean: %d/%d"):format(r1.zonesClean, #report.zones))
for _, l in ipairs(r1.zonesDirty) do print(l) end

-- For contrast: the OLD rule (offset join against the VENDORED art).
local old = { hit = 0, miss = 0 }
for _, z in ipairs(report.zones) do
  local byOff = {}
  for k in pairs(R[z.vArt] or {}) do local w,h,x,y=parse(k); byOff[x..":"..y]=k end
  for _, t in ipairs(z.explored or {}) do
    if byOff[t.x..":"..t.y] then old.hit = old.hit + 1 else old.miss = old.miss + 1 end
  end
end
print(("  [for contrast, the old offset-vs-vendored rule: %d hit, %d miss (%.1f%%)]")
  :format(old.hit, old.miss, pct(old.hit, old.hit+old.miss)))

-- ---------------------------------------------------------------------------
-- RULE 2. MapRevealCriteria[liveArt] -> criteriaID, cross-checked against the
-- live achievement state: explored pieces complete, unexplored pieces not.
-- ---------------------------------------------------------------------------
print("\n== RULE 2: MapRevealCriteria[liveArt] criteriaID agrees with live criteria ==")
local r2 = { agree = 0, disagree = 0, zonesOk = 0, bad = {} }
for _, z in ipairs(report.zones) do
  local joins = z.liveArt and C[z.liveArt]
  local byCritID = {}
  for _, c in ipairs(z.criteria or {}) do if c.criteriaID then byCritID[c.criteriaID] = c end end
  local exploredKey = {}
  for _, t in ipairs(z.explored or {}) do exploredKey[t.key] = true end
  local agree, disagree, examples = 0, 0, {}
  if joins then
    for key, v in pairs(joins) do
      local c = byCritID[v[2]]
      if c then
        local isExplored = exploredKey[key] and true or false
        if c.completed == isExplored then agree = agree + 1
        else
          disagree = disagree + 1
          if #examples < 3 then examples[#examples+1] =
            ("%s crit=%d explored=%s completed=%s"):format(key, v[2], tostring(isExplored), tostring(c.completed)) end
        end
      end
    end
  end
  r2.agree, r2.disagree = r2.agree + agree, r2.disagree + disagree
  if joins and disagree == 0 then r2.zonesOk = r2.zonesOk + 1 end
  if disagree > 0 then
    r2.bad[#r2.bad+1] = ("  %-22s %d disagree of %d: %s"):format(z.name, disagree, agree+disagree, table.concat(examples, "; "))
  end
end
print(("  piece/criterion pairs: %d agree, %d disagree"):format(r2.agree, r2.disagree))
print(("  zones fully agreeing: %d (of the %d with a criteria art)"):format(r2.zonesOk, cnt(C)))
for _, l in ipairs(r2.bad) do print(l) end

-- ---------------------------------------------------------------------------
-- RULE 3. The bridge: live-art piece -> vendored Target Point.
-- Three candidates, scored side by side.
-- ---------------------------------------------------------------------------
print("\n== RULE 3: bridge from a live-art criterion to a vendored Target Point ==")

-- 3a. exact offset
-- 3b. 1:1 greedy by rect-centre distance
-- 3c. area-name join (criterion name vs the piece's resolved area names)
local b = { offset = 0, centre = 0, name = 0, total = 0, nameZones = 0, nameDirty = {} }
for _, z in ipairs(report.zones) do
  local pieces = z.pieces or {}
  local joins = z.liveArt and C[z.liveArt]
  local nPieces = cnt(pieces)
  b.total = b.total + nPieces
  if joins then
    -- 3a
    local byOff = {}
    for key, v in pairs(joins) do local w,h,x,y=parse(key); byOff[x..":"..y]=v end
    for key in pairs(pieces) do
      local w,h,x,y = parse(key)
      if byOff[x..":"..y] then b.offset = b.offset + 1 end
    end
    -- 3b
    local cands, vs = {}, {}
    for key, v in pairs(joins) do local w,h,x,y=parse(key)
      cands[#cands+1] = {key=key, cx=x+w/2, cy=y+h/2, crit=v[2], taken=false} end
    for key in pairs(pieces) do local w,h,x,y=parse(key)
      vs[#vs+1] = {key=key, x=x, y=y, cx=x+w/2, cy=y+h/2, done=false} end
    for _, v in ipairs(vs) do for _, c in ipairs(cands) do
      local cw,ch,cxx,cyy = parse(c.key)
      if not c.taken and not v.done and cxx==v.x and cyy==v.y then v.done=true; c.taken=true end
    end end
    local pl = {}
    for _, v in ipairs(vs) do if not v.done then for _, c in ipairs(cands) do if not c.taken then
      pl[#pl+1] = {v=v,c=c,d=math.sqrt((c.cx-v.cx)^2+(c.cy-v.cy)^2)} end end end end
    table.sort(pl, function(x,y) return x.d<y.d end)
    for _, pr in ipairs(pl) do if not pr.v.done and not pr.c.taken then
      pr.v.done=true; pr.c.taken=true end end
    for _, v in ipairs(vs) do if v.done then b.centre = b.centre + 1 end end
  end
  -- 3c: name join, which needs no art at all
  local critByName = {}
  for _, c in ipairs(z.criteria or {}) do
    if c.name then critByName[c.name:lower()] = c end
  end
  local nameHit, nameMiss = 0, {}
  for key, p in pairs(pieces) do
    local got = nil
    for _, nm in ipairs(p.areaNames or {}) do
      if type(nm) == "string" and critByName[nm:lower()] then got = critByName[nm:lower()] break end
    end
    if got then nameHit = nameHit + 1
    elseif #nameMiss < 3 then
      nameMiss[#nameMiss+1] = ("%s [%s]"):format(key, table.concat(p.areaNames or {}, "/"))
    end
  end
  b.name = b.name + nameHit
  if nameHit == nPieces then b.nameZones = b.nameZones + 1
  else b.nameDirty[#b.nameDirty+1] = ("  %-22s name join %d/%d; missed e.g. %s"):format(
    z.name, nameHit, nPieces, table.concat(nameMiss, "; ")) end
end
print(("  vendored pieces: %d"):format(b.total))
print(("  3a exact offset      : %d (%.1f%%)"):format(b.offset, pct(b.offset, b.total)))
print(("  3b 1:1 centre-nearest: %d (%.1f%%)"):format(b.centre, pct(b.centre, b.total)))
print(("  3c area-name join    : %d (%.1f%%)  -- art-independent"):format(b.name, pct(b.name, b.total)))
print(("  zones where the name join is total: %d/%d"):format(b.nameZones, #report.zones))
for i = 1, math.min(12, #b.nameDirty) do print(b.nameDirty[i]) end
if #b.nameDirty > 12 then print(("  ...and %d more"):format(#b.nameDirty - 12)) end

-- ---------------------------------------------------------------------------
-- RULE 4. The merging zones, and the headline the spec needs:
-- unexplored pieces vs criteria still incomplete, per zone.
-- ---------------------------------------------------------------------------
print("\n== RULE 4: per-zone agreement, unexplored pieces vs incomplete criteria ==")
local agree, disagree = 0, {}
for _, z in ipairs(report.zones) do
  local full = z.liveArt and R[z.liveArt]
  local exploredKey = {}
  for _, t in ipairs(z.explored or {}) do exploredKey[t.key] = true end
  local unexplored = 0
  for k in pairs(full or {}) do if not exploredKey[k] then unexplored = unexplored + 1 end end
  local remaining = 0
  for _, c in ipairs(z.criteria or {}) do if not c.completed then remaining = remaining + 1 end end
  if unexplored == remaining then agree = agree + 1
  else disagree[#disagree+1] = ("  %-22s unexplored=%d criteria-remaining=%d (pieces %d, criteria %d, liveArt %s)")
    :format(z.name, unexplored, remaining, cnt(z.pieces), #(z.criteria or {}), tostring(z.liveArt)) end
end
print(("  zones agreeing: %d/%d"):format(agree, #report.zones))
for _, l in ipairs(disagree) do print(l) end
print(("\n%s"):format(agree == #report.zones and
  "ALL 43 ZONES AGREE -- the join rule is proven." or
  "Not yet all 43; the disagreements above are what the spec must account for."))
