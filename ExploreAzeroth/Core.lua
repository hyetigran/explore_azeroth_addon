-- Explore Azeroth -- development probe.
--
-- This is not the addon. It is the smoke test for issue #7: it confirms the addon loads on
-- Forever and answers the API questions the research tickets left flagged as
-- "needs in-game verification". Run /ea in game, then read the chat output.

local ADDON, ns = ...

-- The two continent rollups. Per #4 these carry criteria; per OpenMap's data they are not
-- per-zone achievements. The probe reports both so the truth is visible rather than assumed.
local EXPLORE_EASTERN_KINGDOMS = 62353
local EXPLORE_KALIMDOR = 62355

-- Per-zone achievements, which is where criteria certainly live. Legacy zones kept their original
-- ids; zones new to Forever carry high ones. Taken from the vendored OpenMap table.
local ZONE_ACHIEVEMENTS = {
	[627] = "Dun Morogh",
	[776] = "Elwynn Forest",
	[62354] = "Riverglades",     -- new in Forever
	[62356] = "Mount Hyjal",     -- new in Forever
	[63684] = "Shen'dralas",     -- new in Forever
}

local function say(fmt, ...)
	print("|cff66ccff[EA]|r " .. (select("#", ...) > 0 and fmt:format(...) or fmt))
end

-- #7: confirm the client build and interface version the addon is actually running against.
local function probeBuild()
	local version, build, date, tocversion = GetBuildInfo()
	say("build: version=%s build=%s toc=%s", tostring(version), tostring(build), tostring(tocversion))
	say("expected toc 16001; %s", tocversion == 16001 and "|cff00ff00match|r" or "|cffff0000MISMATCH|r")
end

-- #2: coordinates were found to be plain numbers, not Secret Values. Confirm on a live client.
local function probePosition()
	local uiMapID = C_Map.GetBestMapForUnit("player")
	if not uiMapID then
		say("no uiMapID for player (instance or loading screen?)")
		return
	end
	local pos = C_Map.GetPlayerMapPosition(uiMapID, "player")
	if not pos then
		say("map %d: GetPlayerMapPosition returned nil", uiMapID)
		return
	end
	local x, y = pos:GetXY()
	-- If coordinates were secret, arithmetic on them would error rather than print.
	say("map %d: x=%.4f y=%.4f (arithmetic ok: %.4f)", uiMapID, x, y, x * 2)
	say("type(x)=%s -- 'number' means not a Secret Value", type(x))
end

-- #3: GetExploredMapTextures returns only the explored subset, merged, with no areaID.
-- Confirm the merge: compare the piece count against the zone's criteria count.
local function probeExploration()
	local uiMapID = C_Map.GetBestMapForUnit("player")
	if not uiMapID then return end
	local textures = C_MapExplorationInfo.GetExploredMapTextures(uiMapID)
	if not textures then
		say("map %d: GetExploredMapTextures returned nil (nothing explored, or unsupported)", uiMapID)
		return
	end
	say("map %d: %d explored piece(s) returned", uiMapID, #textures)
	local t = textures[1]
	if t then
		say("  first piece: %dx%d at (%d,%d), %d fileDataID(s)",
			t.textureWidth, t.textureHeight, t.offsetX, t.offsetY,
			t.fileDataIDs and #t.fileDataIDs or 0)
		say("  hitRect present: %s", t.hitRect and "yes" or "no")
	end
end

-- THE join test. A Stranglethorn sample showed the client returning 128x128 at (241,92) where the
-- vendored table has 90:80 at the same offset: the client reports padded *texture* dimensions, the
-- table stores the overlay's true size. So "w:h:x:y" never matches byte-for-byte, but the offset
-- pair does -- and offsets were unique within that zone. Verify that holds generally: if it does,
-- unexplored = the zone's pieces minus the explored offsets, with no criteria join needed at all.
local function probeJoin()
	local data = ns and ns.MapExplore
	local uiMapID = C_Map.GetBestMapForUnit("player")
	if not data or not uiMapID then return end

	local art
	for _, info in pairs(data.achievements) do
		if info[1] == uiMapID then art = info[2] break end
	end
	local pieces = art and data.pieces[art]
	if not pieces then
		say("join: no vendored pieces for uiMap %d", uiMapID)
		return
	end

	-- Index the table's pieces by offset, and check offsets really are unique.
	local byOffset, total, collisions = {}, 0, 0
	for key in pairs(pieces) do
		local w, h, x, y = key:match("^(%d+):(%d+):(%d+):(%d+)$")
		if x then
			local off = x .. ":" .. y
			if byOffset[off] then collisions = collisions + 1 end
			byOffset[off] = key
			total = total + 1
		end
	end
	say("join: %d vendored pieces, %d offset collision(s)%s", total, collisions,
		collisions > 0 and " |cffff0000(offset is NOT a unique key)|r" or " |cff00ff00(offset unique)|r")

	local textures = C_MapExplorationInfo.GetExploredMapTextures(uiMapID) or {}
	local exact, offsetOnly, unmatched = 0, 0, {}
	for _, tex in ipairs(textures) do
		local full = ("%d:%d:%d:%d"):format(tex.textureWidth, tex.textureHeight, tex.offsetX, tex.offsetY)
		local off = ("%d:%d"):format(tex.offsetX, tex.offsetY)
		if pieces[full] then
			exact = exact + 1
		elseif byOffset[off] then
			offsetOnly = offsetOnly + 1
		elseif #unmatched < 4 then
			unmatched[#unmatched + 1] = full
		end
	end
	say("join: %d explored -> %d exact, %d offset-only, %d unmatched",
		#textures, exact, offsetOnly, #textures - exact - offsetOnly)
	for _, u in ipairs(unmatched) do
		say("  |cffff0000unmatched|r: %s", u)
	end
	say("join: %d piece(s) unexplored by this method", total - exact - offsetOnly)
end

-- #4 and #12: criteria should be enumerable, per-character, with assetID as a WorldMapOverlay.ID.
local function probeCriteria(achievementID)
	local _, name = GetAchievementInfo(achievementID)
	local n = GetAchievementNumCriteria(achievementID)
	say("achievement %d (%s): %d criteria", achievementID, tostring(name), n or 0)
	if not n or n == 0 then
		say("  0 criteria -- this is a rollup; enumerate its child achievements instead")
		return
	end
	local done, remaining = 0, {}
	for i = 1, n do
		local str, cType, completed, _, _, _, _, assetID = GetAchievementCriteriaInfo(achievementID, i)
		if completed then
			done = done + 1
		elseif #remaining < 3 then
			remaining[#remaining + 1] = ("%s [type=%s asset=%s]")
				:format(tostring(str), tostring(cType), tostring(assetID))
		end
	end
	say("  %d/%d complete", done, n)
	for _, r in ipairs(remaining) do
		say("  todo: %s", r)
	end
end

-- Decision 10: OpenMap's table is vendored, not depended on. Confirm it loaded into our own
-- namespace, and that the current zone's art id resolves to pieces with Target Points.
local function probeVendoredData()
	local data = ns and ns.MapExplore
	if not data then
		say("|cffff0000vendored OpenMap data did not load|r (ns.MapExplore is nil)")
		return
	end
	local nAch = 0
	for _ in pairs(data.achievements or {}) do nAch = nAch + 1 end
	say("vendored data: %d zone achievements, pieces for %d map arts",
		nAch, (function() local n = 0 for _ in pairs(data.pieces or {}) do n = n + 1 end return n end)())

	local uiMapID = C_Map.GetBestMapForUnit("player")
	if not uiMapID then return end
	for achID, info in pairs(data.achievements) do
		if info[1] == uiMapID then
			local pieces = data.pieces[info[2]]
			local n, indoor = 0, 0
			for _, p in pairs(pieces or {}) do
				n = n + 1
				if p.indoor then indoor = indoor + 1 end
			end
			say("this zone (uiMap %d, art %d, ach %d): %d pieces, %d indoor",
				uiMapID, info[2], achID, n, indoor)
			return
		end
	end
	say("no vendored entry for uiMapID %d -- expected in a city or instance", uiMapID)
end

SLASH_EXPLOREAZEROTH1 = "/ea"
SlashCmdList.EXPLOREAZEROTH = function(msg)
	say("---- probe start ----")
	probeBuild()
	probePosition()
	probeExploration()
	probeCriteria(EXPLORE_EASTERN_KINGDOMS)
	probeCriteria(EXPLORE_KALIMDOR)
	for id, zone in pairs(ZONE_ACHIEVEMENTS) do
		say("-- zone: %s", zone)
		probeCriteria(id)
	end
	probeVendoredData()
	probeJoin()
	say("---- probe end ----")
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function()
	say("%s loaded. Type /ea to run the API probe.", ADDON)
end)
