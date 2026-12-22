-- Explore Azeroth -- THROWAWAY PROTOTYPE for wayfinder ticket #9.
--
-- "Can a dotted Trail be drawn on the minimap?" The browser sim
-- (prototypes/minimap-trail-PROTOTYPE.html) already settled the geometry and the read:
-- variant A (even dots along the path ahead) plus rim ticks for stops beyond the view.
-- Only two questions need a live client:
--
--   1. Do textures parented to Minimap clip to the CIRCLE or to the bounding square?
--      (We hand-cull by radius regardless, so this only decides whether the cull is
--      load-bearing or belt-and-braces.)
--   2. What does ~30 moving textures actually cost per frame on 16001?
--
-- It also probes the API this needs and records what it finds, because a game launch
-- is the scarce resource and one run should answer everything.
--
--   /eatrail        toggle a synthetic 4-stop Trail anchored where you stand
--   /eatrail report flush findings to SavedVariables (then log out to write the file)
--
-- Not the addon. Not shipped. Lives only on branch prototype/minimap-trail.

local ADDON, ns = ...

local SPACING      = 20   -- yards between dots
local MAX_DOTS     = 96   -- texture pool ceiling; the sim says 27 is the real worst case
local BLIP_GUARD   = 7    -- px kept clear around the tracking blip
local EDGE_MARGIN  = 4    -- px inside the rim before a dot is culled
local RIM_INSET    = 10   -- px inside the rim where out-of-range stop ticks sit

-- HereBeDragons' minimap view table (BSD, MIT-compatible). DIAMETERS in yards,
-- indexed by Minimap:GetZoom() + 1. Used only when C_Minimap.GetViewRadius is absent.
local MINIMAP_DIAMETER = {
	indoor  = { 300, 240, 180, 120, 80, 50 },
	outdoor = { 466 + 2/3, 400, 333 + 1/3, 266 + 2/3, 200, 133 + 1/3 },
}

local function say(fmt, ...)
	print("|cff66ccff[EA trail]|r " .. (select("#", ...) > 0 and fmt:format(...) or fmt))
end

-- ---------------------------------------------------------------------------
-- Coordinates. Normalized map position x map world size = yards, which is how
-- HBD does it. Whether GetMapWorldSize survives on 16001 is itself a finding.
-- ---------------------------------------------------------------------------
local findings = { api = {}, texture = {}, cost = {} }

local function playerYards()
	local uiMapID = C_Map.GetBestMapForUnit("player")
	if not uiMapID then return nil end
	local pos = C_Map.GetPlayerMapPosition(uiMapID, "player")
	if not pos then return nil end
	local nx, ny = pos:GetXY()
	if not C_Map.GetMapWorldSize then return nil, uiMapID end
	local w, h = C_Map.GetMapWorldSize(uiMapID)
	if not w or w == 0 then return nil, uiMapID end
	-- Map y grows downward (south); flip so y is north, as the sim assumes.
	return nx * w, (1 - ny) * h, uiMapID
end

local function viewRadius()
	if C_Minimap and C_Minimap.GetViewRadius then
		local r = C_Minimap.GetViewRadius()
		if r and r > 0 then return r, "C_Minimap.GetViewRadius" end
	end
	local zoom = Minimap:GetZoom() or 0
	-- minimapZoom is the outdoor setting, minimapInsideZoom the indoor one.
	local where = "outdoor"
	if tonumber(GetCVar("minimapInsideZoom")) == zoom then where = "indoor" end
	local t = MINIMAP_DIAMETER[where]
	return (t[zoom + 1] or t[1]) / 2, "HBD table (" .. where .. ", zoom " .. zoom .. ")"
end

-- ---------------------------------------------------------------------------
-- The synthetic route: 4 stops with bends between them, anchored where /eatrail
-- was run. No dataset needed -- this measures drawing, not data.
-- ---------------------------------------------------------------------------
local OFFSETS = {
	{   0,    0 }, {  90,   70 }, { 180,  120 },  -- stop 1 at index 3
	{ 300,  190 }, { 420,  250 }, { 520,  430 },  -- stop 2 at index 6
	{ 470,  560 }, { 380,  650 }, { 300,  820 },  -- stop 3 at index 9
	{ 400,  900 }, { 700,  990 }, { 860, 1080 },  -- stop 4 at index 12
}
local STOP_AT = { [3] = 1, [6] = 2, [9] = 3, [12] = 4 }

local path, stops = {}, {}

local function buildRoute(ox, oy)
	path, stops = {}, {}
	for i, o in ipairs(OFFSETS) do
		path[i] = { ox + o[1], oy + o[2] }
		if STOP_AT[i] then
			stops[STOP_AT[i]] = { x = ox + o[1], y = oy + o[2], index = i, done = false }
		end
	end
end

-- Distance from a point to a segment: the segment-level cull. The sim showed the
-- naive version tests ~1100 candidate dots to draw 27, so segments are culled first
-- and dots are only generated for the few segments actually near the player.
local function distToSegment(px, py, ax, ay, bx, by)
	local dx, dy = bx - ax, by - ay
	local len2 = dx * dx + dy * dy
	if len2 == 0 then return math.sqrt((px - ax) ^ 2 + (py - ay) ^ 2) end
	local t = ((px - ax) * dx + (py - ay) * dy) / len2
	if t < 0 then t = 0 elseif t > 1 then t = 1 end
	local qx, qy = ax + dx * t, ay + dy * t
	return math.sqrt((px - qx) ^ 2 + (py - qy) ^ 2)
end

-- ---------------------------------------------------------------------------
-- Texture pool. Round-dot candidates are tried once and the winner reported:
-- a square dot would read badly and we would rather know now than in the spec.
-- ---------------------------------------------------------------------------
local pool, frame = {}, nil

local ATLAS_CANDIDATES   = { "Waypoint-MapPin-Minimap-Tracked", "minimap-positionarrows", "UI-HUD-MinimapWaypoint" }
local TEXTURE_CANDIDATES = { "Interface\\COMMON\\Indicator-Yellow", "Interface\\Minimap\\UI-Minimap-Ping-Center" }

local dotStyle

local function pickDotStyle()
	local probe = Minimap:CreateTexture(nil, "OVERLAY")
	for _, a in ipairs(ATLAS_CANDIDATES) do
		probe:SetAtlas(a)
		if probe:GetAtlas() == a then
			findings.texture.chosen = "atlas:" .. a
			probe:Hide()
			return { kind = "atlas", value = a }
		end
	end
	for _, t in ipairs(TEXTURE_CANDIDATES) do
		probe:SetTexture(t)
		if probe:GetTexture() then
			findings.texture.chosen = "texture:" .. t
			probe:Hide()
			return { kind = "texture", value = t }
		end
	end
	findings.texture.chosen = "color (square fallback -- no round art resolved)"
	probe:Hide()
	return { kind = "color" }
end

local function acquire(i)
	if pool[i] then return pool[i] end
	local t = Minimap:CreateTexture(nil, "OVERLAY")
	t:SetDrawLayer("OVERLAY", 6)
	if dotStyle.kind == "atlas" then
		t:SetAtlas(dotStyle.value)
	elseif dotStyle.kind == "texture" then
		t:SetTexture(dotStyle.value)
	else
		t:SetColorTexture(1, 0.78, 0.45)
	end
	pool[i] = t
	return t
end

local function hideFrom(n)
	for i = n, #pool do if pool[i] then pool[i]:Hide() end end
end

-- ---------------------------------------------------------------------------
-- The draw. This is the thing being tested.
-- ---------------------------------------------------------------------------
local active, stats = false, nil

local function update()
	local t0 = debugprofilestop()
	local px, py = playerYards()
	if not px then hideFrom(1) return end

	local radius, radiusSource = viewRadius()
	stats.radiusSource = radiusSource
	local halfPx = Minimap:GetWidth() / 2
	local pxPerYard = halfPx / radius
	local rotate = GetCVar("rotateMinimap") == "1"
	local facing = rotate and GetPlayerFacing() or 0
	local cosF, sinF = math.cos(facing), math.sin(facing)

	local n, segmentsTested, segmentsKept, candidates = 0, 0, 0, 0

	-- Only the path ahead: find the nearest vertex and start there.
	local startIdx, bestD = 1, math.huge
	for i, p in ipairs(path) do
		local d = (p[1] - px) ^ 2 + (p[2] - py) ^ 2
		if d < bestD then bestD, startIdx = d, i end
	end

	for i = startIdx, #path - 1 do
		segmentsTested = segmentsTested + 1
		local a, b = path[i], path[i + 1]
		if distToSegment(px, py, a[1], a[2], b[1], b[2]) <= radius + SPACING then
			segmentsKept = segmentsKept + 1
			local dx, dy = b[1] - a[1], b[2] - a[2]
			local segLen = math.sqrt(dx * dx + dy * dy)
			local steps = math.floor(segLen / SPACING)
			for s = 0, steps do
				candidates = candidates + 1
				local f = (segLen > 0) and (s * SPACING / segLen) or 0
				local wx, wy = a[1] + dx * f, a[2] + dy * f
				local ox, oy = wx - px, wy - py
				if rotate then
					ox, oy = ox * cosF - oy * sinF, ox * sinF + oy * cosF
				end
				local sx, sy = ox * pxPerYard, oy * pxPerYard
				local r = math.sqrt(sx * sx + sy * sy)
				if r <= halfPx - EDGE_MARGIN and r >= BLIP_GUARD and n < MAX_DOTS then
					n = n + 1
					local tex = acquire(n)
					tex:SetSize(4, 4)
					tex:SetAlpha(1 - math.min(1, r / halfPx) * 0.55)
					tex:ClearAllPoints()
					tex:SetPoint("CENTER", Minimap, "CENTER", sx, sy)
					tex:Show()
				end
			end
		end
	end

	-- Rim ticks for stops beyond the view, borrowed from variant B.
	for _, stop in ipairs(stops) do
		if not stop.done then
			local ox, oy = stop.x - px, stop.y - py
			if math.sqrt(ox * ox + oy * oy) < 25 then stop.done = true end
			if rotate then
				ox, oy = ox * cosF - oy * sinF, ox * sinF + oy * cosF
			end
			local sx, sy = ox * pxPerYard, oy * pxPerYard
			local r = math.sqrt(sx * sx + sy * sy)
			if n < MAX_DOTS then
				n = n + 1
				local tex = acquire(n)
				tex:SetSize(10, 10)
				tex:SetAlpha(1)
				tex:ClearAllPoints()
				if r > halfPx - RIM_INSET then
					local k = (halfPx - RIM_INSET) / r
					tex:SetPoint("CENTER", Minimap, "CENTER", sx * k, sy * k)
				else
					tex:SetPoint("CENTER", Minimap, "CENTER", sx, sy)
				end
				tex:Show()
			end
		end
	end

	hideFrom(n + 1)

	local ms = debugprofilestop() - t0
	stats.frames = stats.frames + 1
	stats.totalMs = stats.totalMs + ms
	if ms > stats.maxMs then stats.maxMs = ms end
	if n > stats.maxDots then stats.maxDots = n end
	if candidates > stats.maxCandidates then stats.maxCandidates = candidates end
	stats.segmentsTested, stats.segmentsKept = segmentsTested, segmentsKept
end

local function start()
	local px, py, uiMapID = playerYards()
	if not px then
		say("|cffff0000cannot start|r: no yard coordinates here (C_Map.GetMapWorldSize missing, or map %s unsized)",
			tostring(uiMapID))
		findings.api.GetMapWorldSize = (C_Map.GetMapWorldSize ~= nil)
		return
	end
	dotStyle = dotStyle or pickDotStyle()
	buildRoute(px, py)
	stats = { frames = 0, totalMs = 0, maxMs = 0, maxDots = 0, maxCandidates = 0 }
	if not frame then
		frame = CreateFrame("Frame")
		frame:SetScript("OnUpdate", function() if active then update() end end)
	end
	active = true
	local r, src = viewRadius()
	say("trail on. anchored at %.0f, %.0f yards; view radius %.0f (%s); dot art: %s",
		px, py, r, src, tostring(findings.texture.chosen))
	say("walk the route, change zoom, toggle |cffffff00rotate minimap|r, then /eatrail report.")
	say("|cffffff00watch the rim|r: do dots stop at the circle, or draw into the square corners?")
end

local function stop()
	active = false
	hideFrom(1)
	say("trail off.")
end

SLASH_EATRAIL1 = "/eatrail"
SlashCmdList.EATRAIL = function(msg)
	msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
	if msg == "report" then
		findings.api.GetMapWorldSize   = (C_Map.GetMapWorldSize ~= nil)
		findings.api.GetViewRadius     = (C_Minimap ~= nil and C_Minimap.GetViewRadius ~= nil)
		findings.api.GetPlayerFacing   = (GetPlayerFacing ~= nil)
		findings.api.MinimapGetZoom    = (Minimap.GetZoom ~= nil)
		findings.api.rotateMinimapCVar = GetCVar("rotateMinimap")
		findings.api.minimapWidth      = Minimap:GetWidth()
		if Minimap.DoesClipChildren then
			findings.api.clipsChildren = Minimap:DoesClipChildren()
		else
			findings.api.clipsChildren = "unknown (no DoesClipChildren)"
		end
		if stats and stats.frames > 0 then
			findings.cost = {
				frames         = stats.frames,
				avgMs          = stats.totalMs / stats.frames,
				maxMs          = stats.maxMs,
				maxDots        = stats.maxDots,
				maxCandidates  = stats.maxCandidates,
				segmentsTested = stats.segmentsTested,
				segmentsKept   = stats.segmentsKept,
				radiusSource   = stats.radiusSource,
			}
			say("cost: avg %.3f ms/frame over %d frames, max %.3f ms, up to %d dots (%d candidates)",
				findings.cost.avgMs, stats.frames, stats.maxMs, stats.maxDots, stats.maxCandidates)
		else
			say("no frames measured yet -- run /eatrail and walk a bit first.")
		end
		ExploreAzerothDB = ExploreAzerothDB or {}
		ExploreAzerothDB.trail = findings
		say("findings stored; |cffffff00log out|r to flush SavedVariables to disk.")
		return
	end
	if active then stop() else start() end
end
