-- Test BEAST.ParkFetch: reading the park's animals over several frames and sending them to the
-- park page.
--
-- Usage: lua5.3 tests/test_parkfetch.lua

local G = dofile("tests/standins.lua")
local check = G.check

local HUB, PARK = "coui://UIGameface/Frontend.html", "coui://UIGameface/HUD.html"
local COST = 0.03   -- ms to read one animal; 0.025 to 0.030 in the game

local function controller(sName)
	package.preload[sName] = function() return G.subclass(require("UI2.ViewWrapper")) end
	return require(sName)
end

local function page(sController, sAddress)
	local o = controller(sController):new()
	o:Init({ sViewName = "Test", sViewAddress = sAddress })
	o:_Ready()
	return o
end

local function count(sPlain)
	local n = 0
	for _, e in ipairs((require("BEAST.Log").ReadAll())) do
		if string.find(e.sText, sPlain, 1, true) then
			n = n + 1
		end
	end
	return n
end

-- The test park:
-- - Habitats 101 and 102 hold n wolves. 1 and 2 are a pair.
-- - Entity 900 is an animal at the trade centre.
-- - Entity 103 lists animal 950 but isn't a habitat.
-- - Koi 7001 to 7003 are in an exhibit. Any read that includes 7002 fails.
-- - Every animal's parents are known but aren't in the park.
--
-- A test can set:
-- - P.tFailParents[guid], P.tFailGenes[entity], P.bFailLongevity: that read throws. For exhibit
--   animals, both tables use the animal's ID.
-- - P.tKoiParents[ID]: an exhibit animal's two parents.
-- - P.nListingMs, P.nRecordMs, P.nHabMs: ms to list the habitats, read an animal or read a
--   habitat.
-- - P.tExhibit: the exhibit's animals.
local P = {}
local function genes(c)
	local t = {}
	for i = 1, 12 do
		t[i] = c
	end
	return { tFertility = t, tImmunity = t, tSize = t, tLongevity = t }
end
local function fakePark(n)
	P = { tHabOf = {}, nListCalls = 0, nIds = 0, nBoidCalls = 0, tFailParents = {}, tFailGenes = {},
		tKoiParents = {}, nFamilyCalls = 0 }
	for e = 1, n do
		P.tHabOf[e] = (e % 2 == 1 or e == 2) and 101 or 102
	end
	local animals = {
		Juvenile = 0,
		CurrentLocationType_Habitat = 1, CurrentLocationType_TradeCentre = 2,
		GetUIAnimalListDataForIDs = function(_, ids)
			P.nListCalls = P.nListCalls + 1
			P.nIds = P.nIds + #ids
			G.nPerf = G.nPerf + COST * #ids
			local t = {}
			for _, e in ipairs(ids) do
				t[e] = { bAlive = true, sName = "A" .. e, sSpecies = "Wolf", nGender = e % 2, nAgeGroup = (e == 3) and 0 or 1,
					nAge = 5.04, sLocation = P.tHabOf[e] and ("Habitat " .. P.tHabOf[e]) or "Trade Centre",
					nLocationType = P.tHabOf[e] and 1 or 2 }
			end
			return t
		end,
		EntityIDToAnimalGUID = function(_, e) return 10000 + e end,
		GetParents = function(_, g)
			if P.tFailParents[g] then
				error("no record for " .. tostring(g))
			end
			if g < 20000 then
				return { 20000 + g, 30000 + g }
			end
			return { 40000 + g % 100 }
		end,
		GetGenes = function(_, e)
			if P.tFailGenes[e] then
				error("no genes for " .. tostring(e))
			end
			return genes(e == 1 and "A" or "C")
		end,
		GetAnimalTransportData = function()
			G.nPerf = G.nPerf + (P.nRecordMs or 0)
			return { bHasTransportJob = false }
		end,
		GetAgeQuarterForUI = function() return 2 end,
		GetMateData = function(_, e)
			if e == 1 or e == 2 then
				return { bIsMonogamous = true, tMateData = { { nID = e == 1 and 2 or 1 } } }
			end
			return { bIsMonogamous = false, tMateData = {} }
		end,
		GetMatingMonogamyIcon = function(_, e, o) return ((e == 1 and o == 2) or (e == 2 and o == 1)) and "ring" or "IconLock" end,
		GetAssignedHabitatEntityID = function(_, e) return P.tHabOf[e] end,
		IsInDeathState = function() return false end,
		GetCurrentMournTimeForUI = function() return true, 0 end,
		GetSpeciesFertilityBounds = function() return 2, 10 end,
		GetSpeciesLongevity = function()
			if P.bFailLongevity then
				error("no longevity")
			end
			return 0, 14
		end,
		GetSocialRequirements = function() return { nMin = 2, nMax = 8 } end,
		IsSpeciesABoid = function()
			P.nBoidCalls = P.nBoidCalls + 1
			return false
		end,
		HasEnemiesInHabitat = function() return false end,
		GetAgeProps = function() return { nAdult = 0.2 } end,
		GetAnimalDeathAge = function() return 14 end,
		GetAge = function() return 1.5 end,
	}
	local habitat = {
		GetHabitats = function()
			G.nPerf = G.nPerf + (P.nListingMs or 0)
			return { 101, 102, 103 }
		end,
		IsHabitat = function(_, h) return h ~= 103 end,
		GetAnimalsInHabitat = function(_, h)
			if h == 103 then
				return { 950 }
			end
			local t = {}
			for e = 1, n do
				if P.tHabOf[e] == h then
					t[#t + 1] = e
				end
			end
			return t
		end,
		GetHabitatIDFromEntityID = function(_, h)
			G.nPerf = G.nPerf + (P.nHabMs or 0)
			return h + 5000
		end,
	}
	local helpers = {
		AnimalListType_Habitat = 1, AnimalListType_HabitatInTradeCenterWithEntities = 2,
		GetAllAnimalEntities = function(_, nList) return nList == 2 and { 900 } or {} end,
	}
	P.tAPIs = {
		animals = animals, habitat = habitat, animalsDataHelpers = helpers,
		exhibits = {
			GetAllAnimalIDs = function() return P.tExhibit or { 7001, 7002, 7003 } end,
			IsColonySpecies = function() return false end,
			GetUIAnimalListDataForIDs = function(_, ids)
				local t = {}
				for _, uid in ipairs(ids) do
					if uid == 7002 then
						error("bad exhibit animal " .. uid)
					end
					t[uid] = { bAlive = true, sName = "X" .. uid, sSpecies = "Koi", nGender = 0, nAgeGroup = 1, sLocation = "Koi Pond" }
				end
				return t
			end,
			-- Returns nil for an unknown parent, as the game's own Lua expects
			GetAnimalFamilyMemberUID = function(_, uid, i)
				P.nFamilyCalls = P.nFamilyCalls + 1
				if P.tFailParents[uid] then
					error("no record for " .. uid)
				end
				return (P.tKoiParents[uid] or {})[i + 1]
			end,
			GetMarketAnimalGenes = function(_, uid)
				if P.tFailGenes[uid] then
					error("no genes for " .. uid)
				end
				return genes("B")
			end,
		},
		facilities = { GetTradeCentres = function() return { [77] = true } end },
		franchise = { GetPlanetHubType = function() return 1 end, PlanetHubType_FranchiseOnline = 1 },
		park = { GetParkName = function() return "Test Park" end },
	}
	api.world.GetWorldAPIs = function() return P.tAPIs end
	api.ui2 = api.ui2 or {}
	api.ui2.GetEntityName = function(e) return e == 77 and "Trade Centre" or ("Habitat " .. e) end
end

local function game(n)
	G.reset()
	G.start({ "BEAST" })
	fakePark(n)
	G.sWorld = "startscreenglobe"
	G.startScreen(true)
	G.advance(2)
	G.GameScript.TransitionToNewWorld(G.GameScript, "startscreenglobe", "franchise")
	G.startScreen(false)
	G.advance(1)
	return require("BEAST.ParkFetch")
end

local function ask(o, sLine)
	for _, fn in ipairs(o.tListeners.BEAST_ParkAsk or {}) do
		fn(sLine)
	end
end

local function chunks(o)
	local t = {}
	for _, e in ipairs(o.tSent) do
		if e[1] == "BEAST_ParkChunk" then
			t[#t + 1] = e[2]
		end
	end
	return t
end

-- The last snapshot's number and text
local function lastSnapshot(o)
	local tParts, nSeq = {}, nil
	for _, c in ipairs(chunks(o)) do
		if nSeq ~= c.seq then
			tParts, nSeq = {}, c.seq
		end
		tParts[c.part] = c.text
	end
	return nSeq, table.concat(tParts)
end

local function has(s, sPlain)
	return string.find(s, sPlain, 1, true) ~= nil
end

-- A fetch is spread over several frames, so it doesn't slow the game
local ParkFetch = game(200)
local oPark = page("UI.Controllers.HUDUI", PARK)
local oHub = page("UI.Controllers.FrontEndUI", HUB)
-- The fail-safe turns mods off if beast.js doesn't report "started"
for _, o in ipairs({ oPark, oHub }) do
	o.tListeners.BEAST_Report[1]("BEAST\tstarted\tbeast.js on the page")
end
-- Counts calls to the park guard
local World = require("BEAST.World")
local fnParkSafe, nSafe = World.ParkSafe, 0
World.ParkSafe = function(...)
	nSafe = nSafe + 1
	return fnParkSafe(...)
end
check(ParkFetch.State().nAsks == 0, "nothing has been asked for yet")
G.advance(3)
check(P.nListCalls == 0, "the park isn't read until a page asks")
check(nSafe == 0, "with nothing to fetch, the park guard isn't asked (" .. nSafe .. ")")
ask(oPark, "Zbm\tgenes,parents,bonds,growth,bogus\t0")
check(ParkFetch.State().nAsks == 1, "BEAST keeps the park page's request")
G.advance(1)
check(ParkFetch.State().bJob and P.nListCalls == 0, "the first frame lists the park and reads no animals")
local nFrames = 0
while ParkFetch.State().bJob and nFrames < 200 do
	G.advance(1)
	nFrames = nFrames + 1
end
local tState = ParkFetch.State()
check(not tState.bJob and tState.nFetches == 1, "the fetch finishes (" .. nFrames .. " frames)")
check(P.nIds == 201, "every animal is read once, the trade centre's too (" .. P.nIds .. ")")
check(tState.nLastFrames ~= nil and tState.nLastFrames >= 5 and tState.nLastFrames <= nFrames, "the number of frames is kept (" .. tostring(tState.nLastFrames) .. ")")
check(nFrames >= 5, "the reads are spread over frames of about 1.2 ms each (" .. nFrames .. " frames)")
check(tState.nMaxMs <= ParkFetch.SLICE_MS + ParkFetch.BATCH * COST + 0.01, "no frame takes more than 1.2 ms and one batch (" .. string.format("%.2f", tState.nMaxMs) .. " ms)")
local nSeq, sJson = lastSnapshot(oPark)
check(nSeq == 1 and #chunks(oPark) >= 1, "the park page gets the snapshot, in " .. #chunks(oPark) .. " part(s)")
check(#chunks(oHub) == 0, "the hub page doesn't get it")
check(has(sJson, '"scope":"park"') and has(sJson, '"park":"Test Park"') and has(sJson, '"mode":"franchise"'), "the snapshot has the park's name and mode")
check(has(sJson, '"tradeCentre":{"id":"77","name":"Trade Centre"}'), "it has the trade centre")
check(has(sJson, '"name":"A1"') and has(sJson, '"guid":"10001"') and has(sJson, '"hab":"101"') and has(sJson, '"loc":"Habitat 101"'), "it has an animal's name, ID and place")
check(has(sJson, '"genes":{"F":"AAAAAAAAAAAA","I":"AAAAAAAAAAAA","L":"AAAAAAAAAAAA","S":"AAAAAAAAAAAA"}'), "each gene is written as 12 letters, as the mod PZ2QoL writes them")
check(has(sJson, '"par":["30001","40001"]'), "it has an animal's parents")
check(has(sJson, '"anc":{') and has(sJson, '"30001":["40001"]'), "it has the parents of ancestors that aren't in the park")
check(has(sJson, '"lt":"trade"') and has(sJson, '"name":"A900"'), "it has the animal at the trade centre")
check(has(sJson, '"bondsOk":true') and has(sJson, '"bond":{"here":true,"lock":[],"mate":"2","ring":true}'), "animals 1 and 2 are a pair, with a ring")
check(has(sJson, '"juv":true') and has(sJson, '"adultIn":1.3'), "it says when a juvenile grows up")
check(has(sJson, '"speciesFacts":{"Wolf":{"infertility":10,"life":14,"maturity":2,"social":{"max":8,"min":2}}}'), "it has facts about the species")
check(has(sJson, '"age":5'), "ages are rounded to 0.1 year")
check(has(sJson, '"groups":["list","genes","parents","bonds","growth"]'), "it names the groups it holds, without the unknown one")
check(has(sJson, '"hid":"5101"') and not has(sJson, '"hid":"5103"') and not has(sJson, '"name":"A950"'),
	"an entity that isn't a habitat is left out, and so is its animal")
check(BEASTState.tParkFetch.tCollective.Wolf == false and BEASTState.tParkFetch.tCollective.Koi == false,
	"BEAST remembers that a species isn't collective")
check(has(sJson, '"name":"X7001"') and has(sJson, '"name":"X7003"') and not has(sJson, '"name":"X7002"'),
	"if a batch of exhibit animals can't be read, they are read one by one, and only the bad one is missing")
check(has(sJson, '"id":"x7001"') and has(sJson, '"genes":{"F":"BBBBBBBBBBBB"'), "it has an exhibit animal, with its genes")

-- Fetches start at least 5 s apart
ask(oPark, "Zbm\t\t0")
G.advance(60)
check(ParkFetch.State().nFetches == 1 and not ParkFetch.State().bJob, "a request less than 5 s after the last fetch started has to wait")
local nTo = 0
while ParkFetch.State().nFetches < 2 and nTo < 600 do
	G.advance(1)
	nTo = nTo + 1
end
check(ParkFetch.State().nFetches == 2, "it starts once 5 s have passed")
nSeq, sJson = lastSnapshot(oPark)
check(nSeq == 2 and not has(sJson, '"genes"') and not has(sJson, '"par"') and not has(sJson, '"bond"') and not has(sJson, '"anc"'),
	"only the list was asked for, so there are no genes, parents, bonds or ancestors")
check(has(sJson, '"name":"A1"'), "the list data is still there")
check(has(sJson, '"groups":["list"]'), "the snapshot says it holds only the list")
check(P.nBoidCalls == 2, "BEAST asks once for each species whether it is collective, not again in a later fetch (" .. P.nBoidCalls .. ")")

-- While a page watches, BEAST fetches only when something changed
ask(oPark, "Zbm\tgenes\t1")
for _ = 1, 400 do
	G.advance(1)
end
local nAfterAsk = ParkFetch.State().nFetches
check(nAfterAsk == 3, "a request to watch fetches once (" .. nAfterAsk .. ")")
local nSafeBefore = nSafe
for _ = 1, 700 do
	G.advance(1)
end
check(ParkFetch.State().nFetches == nAfterAsk and ParkFetch.State().nChanges == 0, "nothing changed, so nothing is fetched")
check(nSafe - nSafeBefore <= 3, "while watching, the park guard is asked only when a check is due (" .. (nSafe - nSafeBefore) .. " times in 700 frames)")
P.tHabOf[5] = 102
for _ = 1, 700 do
	G.advance(1)
end
local tW = ParkFetch.State()
check(tW.nChanges == 1 and tW.nFetches == nAfterAsk + 1, "an animal that changes habitat starts one fetch (" .. tW.nChanges .. " changes, " .. tW.nFetches .. " fetches)")
ask(oPark, "Zbm\t-")
check(ParkFetch.State().nAsks == 0, "\"mod\\t-\" ends the mod's requests")

-- A fetch is dropped when the park is no longer safe to read
local function midRead()
	ask(oPark, "Zbm\tgenes,parents\t0")
	local n = 0
	while (not ParkFetch.State().bJob or ParkFetch.State().sPhase ~= "animals") and n < 600 do
		G.advance(1)
		n = n + 1
	end
	G.advance(1)
	return ParkFetch.State().bJob and ParkFetch.State().sPhase == "animals"
end
local bMid = midRead()
check(bMid, "a fetch is reading animals (" .. tostring(ParkFetch.State().sPhase) .. ", job " .. tostring(ParkFetch.State().bJob) .. ", fetches " .. ParkFetch.State().nFetches .. ")")
local nDropped = ParkFetch.State().nDropped
G.startScreen(true)
local nBefore = P.nListCalls
G.advance(5)
check(ParkFetch.State().nDropped == nDropped + 1 and not ParkFetch.State().bJob, "Exit to Main Menu drops the fetch, though the park stays loaded")
check(P.nListCalls == nBefore, "nothing more is read")
check(count("park fetch dropped (the park guard closed)") >= 1, "that is logged")
G.startScreen(false)
for _ = 1, 700 do
	G.advance(1)
end
check(ParkFetch.State().nFetches >= nAfterAsk + 2, "back in the park, the dropped fetch runs again")
check(midRead(), "another fetch is reading animals")
nDropped = ParkFetch.State().nDropped
G.bInWorldSwitch = true
G.advance(2)
check(ParkFetch.State().nDropped == nDropped + 1, "a world change drops the fetch")
G.bInWorldSwitch = false

-- Closing the park ends its pages' requests
ask(oPark, "Zbm\tgenes\t1")
G.GameScript.TransitionToNewWorld(G.GameScript, "franchise", "startscreenglobe")
G.advance(2)
check(ParkFetch.State().nAsks == 0 and not ParkFetch.State().bJob, "closing the park drops its requests and its fetch")
ask(oHub, "Zbm\tgenes\t1")
check(ParkFetch.State().nAsks == 0 and count("a park fetch ask from the hub page; dropped") == 1, "a request from the hub page is dropped and logged")
ask(oPark, "garbled")
check(count("a park fetch ask BEAST can't read") == 1, "a garbled request is logged")

-- The JSON sorts its keys and escapes text
check(ParkFetch.Encode({ b = 1, a = { 1, 2 }, c = ParkFetch.Array(), d = "x\"y", e = 1.5, f = false }) ==
	'{"a":[1,2],"b":1,"c":[],"d":"x\\"y","e":1.5,"f":false}', "the JSON has its keys in order")

-- A later fetch can ask for more groups, and gets them all

-- Starts a game in a park, with both pages open
local function fresh(n)
	local PF = game(n)
	local oP = page("UI.Controllers.HUDUI", PARK)
	local oH = page("UI.Controllers.FrontEndUI", HUB)
	for _, o in ipairs({ oP, oH }) do
		o.tListeners.BEAST_Report[1]("BEAST\tstarted\tbeast.js on the page")
	end
	return PF, oP
end

-- Asks, then runs frames until the fetch is sent
local function fetch(PF, oP, sLine)
	local nBefore = PF.State().nFetches
	ask(oP, sLine)
	local n = 0
	while PF.State().nFetches == nBefore and n < 1200 do
		G.advance(1)
		n = n + 1
	end
	check(PF.State().nFetches == nBefore + 1, "the request \"" .. (string.gsub(sLine, "\t", " ")) .. "\" is fetched")
	local _, s = lastSnapshot(oP)
	return s
end

local A1_PARENTS = '"par":["30001","40001"]'
local A1_GENES = '"genes":{"F":"AAAAAAAAAAAA"'
local PF, oP = fresh(20)
local s = fetch(PF, oP, "Zbm\tgenes\t0")
check(has(s, A1_GENES) and not has(s, '"par"'), "when only genes are asked for, A1 has genes but no parents")
s = fetch(PF, oP, "Zbm\tgenes,parents\t0")
check(has(s, '"groups":["list","genes","parents"]'), "the next snapshot has genes and parents")
check(has(s, A1_PARENTS) and has(s, A1_GENES), "A1 has both, so its parents were read now")
check(has(s, '"30001":["40001"]'), "the ancestors are there too")

PF, oP = fresh(20)
s = fetch(PF, oP, "Zbm\tparents\t0")
check(has(s, A1_PARENTS) and not has(s, '"genes"'), "when only parents are asked for, A1 has parents but no genes")
s = fetch(PF, oP, "Zbm\tgenes,parents\t0")
check(has(s, A1_PARENTS) and has(s, A1_GENES), "next, A1 has both, so its genes were read now")
check(has(s, '"F":"BBBBBBBBBBBB"'), "so were the koi's")

-- A failed ancestor lookup is tried again, and closing the park clears what was kept
PF, oP = fresh(20)
P.tFailParents[30001] = true
s = fetch(PF, oP, "Zbm\tparents\t0")
check(has(s, A1_PARENTS) and not has(s, '"30001":') and has(s, '"40001":'), "ancestor 30001 can't be read, so it is left out")
P.tFailParents[30001] = nil
s = fetch(PF, oP, "Zbm\tparents\t0")
check(has(s, '"30001":["40001"]'), "the next fetch reads it")
local F = BEASTState.tParkFetch
check(next(F.tAncestors) ~= nil and next(F.tStatic) ~= nil, "ancestors and animals are kept while the park is open")
G.GameScript.TransitionToNewWorld(G.GameScript, "franchise", "startscreenglobe")
G.advance(2)
check(next(F.tAncestors) == nil and next(F.tStatic) == nil, "closing the park clears both")

-- A failed read of an animal is tried again
PF, oP = fresh(20)
P.tFailParents[10001] = true
P.tFailGenes[1] = true
s = fetch(PF, oP, "Zbm\tgenes,parents\t0")
check(not has(s, A1_PARENTS) and not has(s, A1_GENES), "A1's parents and genes can't be read, so this fetch leaves them out")
check(has(s, '"par":["30002","40002"]'), "the other animals' parents are there")
P.tFailParents[10001] = nil
P.tFailGenes[1] = nil
s = fetch(PF, oP, "Zbm\tgenes,parents\t0")
check(has(s, A1_PARENTS), "the next fetch reads A1's parents")
check(has(s, A1_GENES), "the next fetch reads A1's genes")

-- The same for an exhibit animal. Koi 7001's parents are 8001 and 8002, and 8001's is 8003.
PF, oP = fresh(20)
P.tExhibit = { 7001 }
P.tKoiParents = { [7001] = { 8001, 8002 }, [8001] = { 8003 } }
P.tFailParents[7001] = true
P.tFailGenes[7001] = true
s = fetch(PF, oP, "Zbm\tgenes,parents\t0")
check(has(s, '"id":"x7001"') and not has(s, '"x8001"') and not has(s, '"F":"BBBBBBBBBBBB"'),
	"the koi's parents and genes can't be read, so this fetch leaves them out")
P.tFailParents = { [8001] = true }
P.tFailGenes = {}
s = fetch(PF, oP, "Zbm\tgenes,parents\t0")
check(has(s, '"par":["x8001","x8002"]'), "the next fetch reads the koi's parents")
check(has(s, '"F":"BBBBBBBBBBBB"'), "the next fetch reads the koi's genes")
check(not has(s, '"x8001":') and has(s, '"x8002":[]'), "ancestor 8001 can't be read, so it is left out; 8002 has no known parents")
P.tFailParents = {}
s = fetch(PF, oP, "Zbm\tgenes,parents\t0")
check(has(s, '"x8001":["x8003"]'), "the next fetch reads ancestor 8001")
local nCalls = P.nFamilyCalls
fetch(PF, oP, "Zbm\tgenes,parents\t0")
check(P.nFamilyCalls == nCalls, "what has been read isn't read again, also for koi without known parents")

-- A species' facts are read again if one was missing
PF, oP = fresh(20)
P.bFailLongevity = true
s = fetch(PF, oP, "Zbm\tlist\t0")
check(has(s, '"maturity":2') and not has(s, '"life"'), "the wolf's lifespan can't be read, so this fetch leaves it out")
P.bFailLongevity = nil
s = fetch(PF, oP, "Zbm\tlist\t0")
check(has(s, '"life":14'), "the next fetch reads it")

-- BEAST Debug names the slowest step
PF, oP = fresh(20)
check(PF.StateText() == "park fetch: idle; mods asking 0; 0 fetches, 0 by a change, 0 dropped", "the state before any request: " .. PF.StateText())
P.nListingMs = 3
fetch(PF, oP, "Zbm\tgenes\t0")
local tS = PF.State()
check(tS.sMaxAt == "listing" and tS.nMaxMs >= 3 and tS.nOver == 1 and tS.tOver.listing == 1, "the slow listing is named (" .. tostring(tS.sMaxAt) .. ", " .. tostring(tS.nMaxMs) .. " ms, " .. tostring(tS.nOver) .. " over)")
local sText = PF.StateText()
check(string.find(sText, "; last: 23 animals in " .. tS.nLastFrames .. " frames; slowest frame 3.0", 1, true) ~= nil
	and string.find(sText, " ms (listing), 1 of " .. tS.nFrames .. " frames over 2 ms (listing 1); slowest steps in ms: listing 3.0", 1, true) ~= nil,
	"the state names the slowest step: " .. sText)
-- A slow step late in the fetch
P.nListingMs = 0
P.nHabMs = 4
fetch(PF, oP, "Zbm\tgenes\t0")
tS = PF.State()
check(tS.sMaxAt == "habitat name" and tS.nMaxMs >= 4 and tS.tOver["habitat name"] == 2, "the slow habitat names are named, each in a frame of its own (" .. tostring(tS.sMaxAt) .. ", " .. tostring(tS.tOver["habitat name"]) .. " frames)")

-- A slow step that fails
PF, oP = fresh(20)
PF.Encode = function()
	G.nPerf = G.nPerf + 5
	error("no head")
end
ask(oP, "Zbm\tgenes\t0")
G.advance(60)
tS = PF.State()
check(tS.sMaxAt == "head" and tS.tSteps.head >= 5 and tS.nFetches == 0, "a step that fails is still named (" .. tostring(tS.sMaxAt) .. ")")
check(count("park fetch failed, dropped") >= 1, "the failure is logged")

-- With slow reads, a frame goes over the limit by one step at most
PF, oP = fresh(200)
P.nRecordMs = 0.4
s = fetch(PF, oP, "Zbm\tgenes,parents,bonds,growth\t0")
tS = PF.State()
check(tS.nMaxMs <= PF.SLICE_MS + math.max(P.nRecordMs, PF.BATCH * COST) + 0.01, "with 200 animals at 0.4 ms each, the slowest frame goes over the limit by one step at most: " .. string.format("%.2f", tS.nMaxMs) .. " ms (" .. tostring(tS.sMaxAt) .. ")")
check(tS.nOver == 0, "no frame takes over 2 ms")
local nA, nNames = 0, 0
for _ in string.gmatch(s, '"key":"') do
	nA = nA + 1
end
check(nA == 203 and tS.nLastAnimals == 203, "every animal is in the text once (" .. nA .. ")")
local nAnc = 0
for _ in string.gmatch(string.match(s, '"anc":(%b{})') or "", '"%d+":%[') do
	nAnc = nAnc + 1
end
local nExpect = 0
for _ in pairs(BEASTState.tParkFetch.tAncestors) do
	nExpect = nExpect + 1
end
check(nAnc == nExpect and nAnc > 3 * 20, "every ancestor is there once, though they are written 20 a step (" .. nAnc .. " of " .. nExpect .. ")")
check(not has(s, ",,") and not has(s, "{,") and not has(s, "[,") and not has(s, ",}") and not has(s, ",]")
	and not has(s, "}{") and not has(s, ']"'), "the parts join without an extra or missing comma")

-- An animal that moves starts a fetch, even if the totals stay the same
PF, oP = fresh(20)
fetch(PF, oP, "Zbm\tlist\t1")
local function changes(nSeconds)
	local n = PF.State().nChanges
	G.advance(nSeconds * 60)
	return PF.State().nChanges - n
end
check(changes(12) == 0, "nothing moved, so nothing is fetched")
P.tHabOf[4], P.tHabOf[5] = P.tHabOf[5], P.tHabOf[4]
check(changes(12) == 1, "two animals that swap habitats start one fetch")
P.tExhibit = { 7001, 7002, 7004 }
check(changes(12) == 1, "an exhibit animal that replaces another starts one fetch")

G.done("parkfetch")
