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

-- THE end-to-end test, swept over every Zone rather than just the current one.
-- For each Zone: does `full - explored` (joined on the offset pair) agree with
-- what the achievement says is still missing? If those two numbers match
-- everywhere, v1's data layer is proven.
local function probeSweep(report)
	local explore, reveal = ns.MapExplore, ns.MapReveal
	if not (explore and reveal) then return end

	local rows, agree, disagree, noFull = {}, 0, 0, 0
	local totalCollisions = 0
	for achID, info in pairs(explore.achievements) do
		local uiMapID, art = info[1], info[2]
		local _, achName = GetAchievementInfo(achID)
		local pieces = explore.pieces[art]
		local full = reveal[art]
		local nCrit = GetAchievementNumCriteria(achID) or 0
		local doneCrit = 0
		for i = 1, nCrit do
			local _, _, completed = GetAchievementCriteriaInfo(achID, i)
			if completed then doneCrit = doneCrit + 1 end
		end

		local row = {
			ach = achID, name = achName, uiMapID = uiMapID, art = art,
			nCrit = nCrit, doneCrit = doneCrit,
			nPieces = count(pieces), nFull = count(full),
		}

		if not full then
			noFull = noFull + 1
			row.note = "no MapReveal entry"
		else
			local byOffset, collisions = indexByOffset(full)
			totalCollisions = totalCollisions + collisions
			row.collisions = collisions

			local textures = C_MapExplorationInfo.GetExploredMapTextures(uiMapID) or {}
			local matched, unmatched = {}, 0
			for _, tex in ipairs(textures) do
				local off = ("%d:%d"):format(tex.offsetX, tex.offsetY)
				local key = byOffset[off]
				if key then matched[key] = true else unmatched = unmatched + 1 end
			end
			row.nExplored = #textures
			row.matched = count(matched)
			row.unmatched = unmatched
			row.unexplored = row.nFull - row.matched
			-- The claim under test: pieces still unexplored == criteria still incomplete.
			row.critRemaining = nCrit - doneCrit
			row.agrees = (row.unexplored == row.critRemaining)
			if row.agrees then agree = agree + 1 else disagree = disagree + 1 end
		end
		rows[#rows + 1] = row
	end

	table.sort(rows, function(a, b) return (a.name or "") < (b.name or "") end)
	say("sweep: %d zone(s) agree (unexplored == criteria remaining), %d disagree, %d without MapReveal data",
		agree, disagree, noFull)
	say("sweep: %d offset collision(s) across all arts%s", totalCollisions,
		totalCollisions == 0 and " |cff00ff00(offset join is safe)|r" or " |cffff0000(JOIN KEY UNSAFE)|r")
	for _, r in ipairs(rows) do
		if not r.agrees then
			say("  |cffffff00%s|r (ach %d, art %d): full=%d explored=%d matched=%d unmatched=%d -> unexplored=%s, criteria %d/%d%s",
				tostring(r.name), r.ach, r.art, r.nFull or 0, r.nExplored or 0, r.matched or 0,
				r.unmatched or 0, tostring(r.unexplored), r.doneCrit, r.nCrit,
				r.note and (" -- " .. r.note) or "")
		end
	end
	report.sweep = rows
	report.sweepSummary = { agree = agree, disagree = disagree, noFull = noFull, collisions = totalCollisions }
end

-- MapRevealCriteria exists only for the arts where a piece is not its own place.
-- Check it joins to live criteria ids for the current zone.
local function probeCriteriaJoin(report)
	local crit = ns.MapRevealCriteria
	local explore = ns.MapExplore
	if not (crit and explore) then return end
	local uiMapID = C_Map.GetBestMapForUnit("player")
	if not uiMapID then return end

	for achID, info in pairs(explore.achievements) do
		if info[1] == uiMapID then
			local art = info[2]
			local joins = crit[art]
			if not joins then
				say("criteria join: art %d has no MapRevealCriteria entry (piece is its own place)", art)
				report.criteriaJoin = { art = art, present = false }
				return
			end
			-- Every value is { achievementID, criteriaID }; confirm the achievement
			-- ids are real and resolve criteriaID back through the live API.
			local n, sameAch, otherAch = 0, 0, {}
			for _, v in pairs(joins) do
				n = n + 1
				if v[1] == achID then sameAch = sameAch + 1
				elseif #otherAch < 3 then otherAch[#otherAch + 1] = v[1] end
			end
			say("criteria join: art %d has %d piece->criterion entries, %d on ach %d", art, n, sameAch, achID)
			for _, o in ipairs(otherAch) do say("  cross-achievement entry: ach %d", o) end
			report.criteriaJoin = { art = art, present = true, n = n, sameAch = sameAch, otherAch = otherAch }
			return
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
	probeJoin()
	probeCriteriaJoin(report)
	probeSweep(report)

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
