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

-- ---------------------------------------------------------------------------
-- Reveal.lua probes. Everything below exercises the *second* vendored table,
-- which carries the full overlay set (ns.MapReveal) and the criterion join
-- (ns.MapRevealCriteria). The client only ever reports the explored subset, so
-- the full set is the other half of `full - explored`.
-- ---------------------------------------------------------------------------

local function count(t)
	local n = 0
	for _ in pairs(t or {}) do n = n + 1 end
	return n
end

local function offsetOf(key)
	local x, y = key:match("^%d+:%d+:(%d+):(%d+)$")
	if x then return x .. ":" .. y end
end

-- Index a "w:h:x:y"-keyed table by offset pair, reporting collisions. Offset
-- uniqueness is the assumption the whole join rests on.
local function indexByOffset(t)
	local byOffset, collisions = {}, 0
	for key in pairs(t or {}) do
		local off = offsetOf(key)
		if off then
			if byOffset[off] then collisions = collisions + 1 end
			byOffset[off] = key
		end
	end
	return byOffset, collisions
end

-- The art-remapping trap (#3): criteria reference overlays in the 11xx art
-- range, but a Zone's *current* UiMapArtID is usually a newer 21xx one. Resolving
-- through the live art id was predicted to miss for 38 of 43 Zones. Measure it.
local function probeArtRemap(report)
	local data = ns.MapExplore
	if not data then return end
	local same, differ, missing = 0, 0, 0
	local examples = {}
	for achID, info in pairs(data.achievements) do
		local uiMapID, art = info[1], info[2]
		local liveArt = C_Map.GetMapArtID and C_Map.GetMapArtID(uiMapID)
		if not liveArt then
			missing = missing + 1
		elseif liveArt == art then
			same = same + 1
		else
			differ = differ + 1
			if #examples < 3 then
				examples[#examples + 1] = ("ach %d: uiMap %d vendored art %d, live art %d")
					:format(achID, uiMapID, art, liveArt)
			end
		end
	end
	say("art remap: %d zone(s) live art == vendored art, %d differ, %d no live art",
		same, differ, missing)
	say("  predicted 38 of 43 differ; %s", differ == 38 and "|cff00ff00confirmed|r" or "|cffffff00see report|r")
	for _, e in ipairs(examples) do say("  %s", e) end
	report.artRemap = { same = same, differ = differ, missing = missing, examples = examples }
end

-- Shape of the three vendored tables, and whether MapExplore's keys really are
-- MapReveal's keys (the README claims they are; MapRevealCriteria's are padded).
local function probeTables(report)
	local explore, reveal, crit = ns.MapExplore, ns.MapReveal, ns.MapRevealCriteria
	say("tables: MapExplore=%s MapReveal=%s MapRevealCriteria=%s",
		explore and "loaded" or "|cffff0000nil|r",
		reveal and "loaded" or "|cffff0000nil|r",
		crit and "loaded" or "|cffff0000nil|r")
	if not (explore and reveal) then return end

	say("  arts: %d in MapExplore.pieces, %d in MapReveal, %d in MapRevealCriteria",
		count(explore.pieces), count(reveal), count(crit))

	-- Do the two tables agree key-for-key on the arts they share?
	local shared, keyExact, keyOffsetOnly, keyMissing = 0, 0, 0, 0
	for art, pieces in pairs(explore.pieces) do
		local full = reveal[art]
		if full then
			shared = shared + 1
			local byOffset = indexByOffset(full)
			for key in pairs(pieces) do
				local off = offsetOf(key)
				if full[key] then keyExact = keyExact + 1
				elseif off and byOffset[off] then keyOffsetOnly = keyOffsetOnly + 1
				else keyMissing = keyMissing + 1 end
			end
		end
	end
	say("  %d shared art(s): %d keys exact, %d offset-only, %d absent from MapReveal",
		shared, keyExact, keyOffsetOnly, keyMissing)
	report.tables = {
		artsExplore = count(explore.pieces), artsReveal = count(reveal),
		artsCriteria = count(crit), shared = shared,
		keyExact = keyExact, keyOffsetOnly = keyOffsetOnly, keyMissing = keyMissing,
	}
end

-- THE recorder (issue #15). Offline analysis of the two vendored tables showed the
-- earlier offset-vs-vendored-art join was joining against the WRONG art generation:
-- the one live sample the last run captured, 128x128 at (241,92) in Stranglethorn,
-- is byte-identical to MapReveal[2160]'s "128:128:241:92" -- the *live* art -- while
-- the vendored 1238 art stores "90:80:241:92". So the padding mismatch was an
-- artefact, not a fact, and the exact key should match once the art is right.
--
-- Rather than test that one hypothesis and burn a launch if it is wrong, this
-- records the RAW material for every candidate join rule and lets the rules be
-- settled offline. Per zone it captures the client's texture keys verbatim, every
-- criterion (including criteriaID, return 10, which MapRevealCriteria is keyed on),
-- and each vendored piece's areaIDs resolved to names -- the name join being the
-- one bridge that does not depend on map art at all.
local function probeRecord(report)
	local explore, reveal, crit = ns.MapExplore, ns.MapReveal, ns.MapRevealCriteria
	if not (explore and reveal) then return end

	local zones = {}
	local exactAll, exactHit, keyMiss = 0, 0, 0
	local liveMissing, critIdMiss = 0, 0

	for achID, info in pairs(explore.achievements) do
		local uiMapID, vArt = info[1], info[2]
		local _, achName = GetAchievementInfo(achID)
		local liveArt = C_Map.GetMapArtID and C_Map.GetMapArtID(uiMapID) or nil
		if not liveArt then liveMissing = liveMissing + 1 end

		local z = {
			ach = achID, name = achName, uiMapID = uiMapID,
			vArt = vArt, liveArt = liveArt,
			nVendored = count(explore.pieces[vArt]),
			nRevealVendored = count(reveal[vArt]),
			nRevealLive = liveArt and count(reveal[liveArt]) or nil,
			nCritTable = liveArt and crit and count(crit[liveArt]) or nil,
			explored = {}, criteria = {}, pieces = {},
		}

		-- 1. The client's explored textures, keys recorded VERBATIM (and the raw
		--    fields alongside, so nothing is lost to the key format).
		for _, tex in ipairs(C_MapExplorationInfo.GetExploredMapTextures(uiMapID) or {}) do
			local key = ("%d:%d:%d:%d"):format(tex.textureWidth, tex.textureHeight, tex.offsetX, tex.offsetY)
			z.explored[#z.explored + 1] = {
				key = key, w = tex.textureWidth, h = tex.textureHeight,
				x = tex.offsetX, y = tex.offsetY,
			}
			-- Headline check: does the verbatim key hit the LIVE art's full set?
			exactAll = exactAll + 1
			if liveArt and reveal[liveArt] and reveal[liveArt][key] then
				exactHit = exactHit + 1
			else
				keyMiss = keyMiss + 1
				if #(z.exploredMisses or {}) < 6 then
					z.exploredMisses = z.exploredMisses or {}
					z.exploredMisses[#z.exploredMisses + 1] = key
				end
			end
		end

		-- 2. Every criterion, with criteriaID (return 10) -- the key MapRevealCriteria uses.
		local n = GetAchievementNumCriteria(achID) or 0
		for i = 1, n do
			local str, cType, completed, _, _, _, _, assetID, _, criteriaID =
				GetAchievementCriteriaInfo(achID, i)
			if criteriaID == nil then critIdMiss = critIdMiss + 1 end
			z.criteria[#z.criteria + 1] = {
				i = i, name = str, cType = cType, completed = completed and true or false,
				assetID = assetID, criteriaID = criteriaID,
			}
		end

		-- 3. Each vendored piece with its areaIDs resolved to names, for the name join.
		for key, p in pairs(explore.pieces[vArt] or {}) do
			local areaIDs, areaNames = p[2], {}
			for _, aid in ipairs(areaIDs or {}) do
				local nm = C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(aid)
				areaNames[#areaNames + 1] = nm or ("?" .. tostring(aid))
			end
			z.pieces[key] = { areaIDs = areaIDs, areaNames = areaNames, x = p[3], y = p[4],
			                  indoor = p.indoor and true or nil }
		end

		zones[#zones + 1] = z
	end

	table.sort(zones, function(a, b) return (a.name or "") < (b.name or "") end)
	report.zones = zones
	report.recordSummary = {
		exploredTextures = exactAll, exactKeyHits = exactHit, exactKeyMisses = keyMiss,
		zonesWithoutLiveArt = liveMissing, criteriaWithoutCriteriaID = critIdMiss,
	}

	say("record: %d zone(s) captured", #zones)
	say("record: %d explored texture(s); |cff00ff00%d|r match MapReveal[liveArt] exactly, |cffff0000%d|r miss",
		exactAll, exactHit, keyMiss)
	say("  (the whole art-join question turns on that line: %s)",
		keyMiss == 0 and "|cff00ff00EXACT KEY JOIN CONFIRMED|r" or "|cffffff00partial -- see SavedVariables|r")
	say("record: %d zone(s) with no live art, %d criterion(a) with no criteriaID", liveMissing, critIdMiss)

	-- Per-zone one-liners only where something disagrees, to keep the chat readable.
	for _, z in ipairs(zones) do
		if z.exploredMisses then
			say("  |cffffff00%s|r (vArt %d, liveArt %s): %d/%d explored keys miss; e.g. %s",
				tostring(z.name), z.vArt, tostring(z.liveArt), #z.exploredMisses, #z.explored,
				z.exploredMisses[1])
		end
	end
end

-- ---------------------------------------------------------------------------
-- Output. Pasting 40+ lines out of WoW's chat frame is miserable, so the probe
-- also stashes a structured report in SavedVariables. Run /ea, then log out (the
-- file is written on logout, not on /reload), and the report can be read straight
-- off disk from WTF/Account/<ACCOUNT>/SavedVariables/ExploreAzeroth.lua.
-- ---------------------------------------------------------------------------

SLASH_EXPLOREAZEROTH1 = "/ea"
SlashCmdList.EXPLOREAZEROTH = function(msg)
	local report = {
		ran = date and date("%Y-%m-%d %H:%M:%S") or nil,
		build = { GetBuildInfo() },
		player = {
			name = UnitName("player"),
			level = UnitLevel("player"),
			faction = UnitFactionGroup("player"),
			race = select(2, UnitRace("player")),
			class = select(2, UnitClass("player")),
			uiMapID = C_Map.GetBestMapForUnit("player"),
		},
	}

	say("---- probe start ----")
	probeBuild()
	say("character: %s, level %s %s", tostring(report.player.name),
		tostring(report.player.level), tostring(report.player.faction))
	probePosition()
	probeExploration()
	probeTables(report)
	probeArtRemap(report)
	probeVendoredData()
	probeRecord(report)

	-- The two continent rollups: expected to carry type-8 criteria pointing at
	-- child achievements, not type-43 overlay criteria.
	probeCriteria(EXPLORE_EASTERN_KINGDOMS)
	probeCriteria(EXPLORE_KALIMDOR)

	ExploreAzerothDB = ExploreAzerothDB or {}
	ExploreAzerothDB.report = report
	say("report stored in SavedVariables; |cffffff00log out|r to flush it to disk.")
	say("---- probe end ----")
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function()
	say("%s loaded. Type /ea to run the API probe.", ADDON)
end)
