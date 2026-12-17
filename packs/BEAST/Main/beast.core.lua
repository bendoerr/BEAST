-- BEAST.Core: start BEAST and register the mods.
--
-- A mod's LuaDatabase adds a table with AddBEASTMod to the game's content list, in its
-- AddContentToCall. BEAST calls every AddBEASTMod in Setup, which the game runs after all
-- packs have joined the list, so the order of the packs doesn't matter. Each call has its
-- own pcall, so a mod that throws doesn't stop the others.
--
-- AddBEASTMod(add) calls add() with a table, once for each of its mods:
--   name         letters, digits and _, starting with a letter, at most 40 characters
--   version      the mod's version
--   needsBEAST   the BEAST version it needs
-- The rest is optional:
--   overlay      "<Pack>/UI/<Pack>UI", the pack's UI overlay
--   hub, park    { css = { "css/....css" }, scripts = { "js/....js" } } for that page
--   onPage       function(view, where) end, called when a page is ready (BEAST.Swap)
--   pages, tick, onWorld, store, settings
--                see BEAST.ModPages, BEAST.Tick, BEAST.World, BEAST.Store and BEAST.Settings
-- add() returns the mod's handle, or nil if the mod was skipped. The log says why.
--
-- Versions are strings such as "0.1.0": one to three whole numbers joined by dots. Missing ones
-- count as 0. A mod loads if BEAST's version has the same first number as its needsBEAST, and
-- isn't older.

local global   = _G
local api      = global.api
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local pairs    = global.pairs
local ipairs   = global.ipairs
local string   = global.string
local table    = global.table

local Core = module(...)

local VERSION  = "0.1.0"
local NAME_MAX = 40
-- The fields add() accepts. Others are logged and ignored.
local FIELDS   = { name = true, version = true, needsBEAST = true, overlay = true, hub = true, park = true, onPage = true, tick = true, onWorld = true, store = true, settings = true, pages = true }
local PAGE_FIELDS = { css = true, scripts = true }

Core.VERSION = VERSION

local S = global.BEASTState
if type(S) ~= "table" then
	S = {}
	global.BEASTState = S
end
S.sVersion = VERSION
S.tMods = S.tMods or {}          -- registered mods, in the content list's order
S.tModsByName = S.tModsByName or {}
S.tSkipped = S.tSkipped or {}    -- { sName, sWhy }
S.tEntryMods = S.tEntryMods or {} -- content list entry -> the mods it registered, which own its hooks

local log = global.require("BEAST.Log").Append
local need = global.require("BEAST.Modules").Loader()

-- The parts of a version stay text, and are compared by length and then as text, so that large
-- numbers compare exactly.
local function parseVersion(v)
	if type(v) ~= "string" then
		return nil, "is a " .. type(v) .. ", not a string such as \"0.1\""
	end
	if #v > 40 or not (string.find(v, "^%d+$") or string.find(v, "^%d+%.%d+$") or string.find(v, "^%d+%.%d+%.%d+$")) then
		return nil, "\"" .. string.sub(v, 1, 40) .. "\" is not one to three whole numbers joined by dots"
	end
	local t = {}
	for sPart in string.gmatch(v, "%d+") do
		t[#t + 1] = (string.gsub(sPart, "^0+(%d)", "%1"))
	end
	while #t < 3 do
		t[#t + 1] = "0"
	end
	return t
end

local function comparePart(a, b)
	if #a ~= #b then
		return #a < #b and -1 or 1
	end
	if a == b then
		return 0
	end
	return a < b and -1 or 1
end

local function compareVersions(tA, tB)
	for i = 1, 3 do
		local n = comparePart(tA[i], tB[i])
		if n ~= 0 then
			return n
		end
	end
	return 0
end

local function versionText(t)
	return table.concat(t, ".")
end

-- The full form of a version ("0.1" gives "0.1.0"), or nil and the reason
Core.ParseVersion = function(v)
	local t, sWhy = parseVersion(v)
	if t == nil then
		return nil, sWhy
	end
	return versionText(t)
end

-- -1, 0 or 1, or nil and the reason if either isn't a version
Core.CompareVersions = function(vA, vB)
	local tA, sWhyA = parseVersion(vA)
	if tA == nil then
		return nil, sWhyA
	end
	local tB, sWhyB = parseVersion(vB)
	if tB == nil then
		return nil, sWhyB
	end
	return compareVersions(tA, tB)
end

-- Why a mod that needs vNeeds can't load on BEAST sHave (default: this BEAST), or nil if it can
Core.VersionProblem = function(vNeeds, sHave)
	local tNeeds, sWhy = parseVersion(vNeeds)
	if tNeeds == nil then
		return "needsBEAST " .. sWhy
	end
	local tHave = parseVersion(sHave or VERSION)
	if tHave == nil then
		return "BEAST's own version " .. tostring(sHave) .. " isn't a version"
	end
	if comparePart(tNeeds[1], tHave[1]) < 0 then
		return "written for BEAST " .. tNeeds[1] .. ".x; this is BEAST " .. versionText(tHave)
	end
	if compareVersions(tHave, tNeeds) < 0 then
		return "needs BEAST " .. versionText(tNeeds) .. " or a newer " .. tNeeds[1] .. ".x; this is BEAST " .. versionText(tHave)
	end
	return nil
end

-- Registering mods

local function stringList(v, sWhat)
	if v == nil then
		return {}
	end
	if type(v) ~= "table" then
		return nil, sWhat .. " is a " .. type(v) .. ", not a list"
	end
	local n = 0
	for _, s in pairs(v) do
		n = n + 1
		if type(s) ~= "string" then
			return nil, sWhat .. " holds a " .. type(s) .. ": only strings"
		end
	end
	local t = {}
	for i, s in ipairs(v) do
		t[i] = s
	end
	if #t ~= n then
		return nil, sWhat .. " is not a list (keys 1, 2, 3 ...)"
	end
	return t
end

local function pageSpec(v, sWhere)
	if v == nil then
		return nil
	end
	if type(v) ~= "table" then
		return nil, sWhere .. " is a " .. type(v) .. ", not a table"
	end
	local tCss, sWhyCss = stringList(v.css, sWhere .. ".css")
	if tCss == nil then
		return nil, sWhyCss
	end
	local tScripts, sWhyScripts = stringList(v.scripts, sWhere .. ".scripts")
	if tScripts == nil then
		return nil, sWhyScripts
	end
	-- Paths are relative to UIGameface, and can't contain ".." or "//"
	for _, s in ipairs(tCss) do
		if not string.find(s, "^css/[%w_%-/%.]+%.css$") or string.find(s, "%.%.") or string.find(s, "//") then
			return nil, sWhere .. ".css \"" .. string.sub(s, 1, 80) .. "\" is not a css/....css path"
		end
	end
	for _, s in ipairs(tScripts) do
		if not string.find(s, "^js/[%w_%-/%.]+%.js$") or string.find(s, "%.%.") or string.find(s, "//") then
			return nil, sWhere .. ".scripts \"" .. string.sub(s, 1, 80) .. "\" is not a js/....js path"
		end
	end
	for k in pairs(v) do
		if not PAGE_FIELDS[k] then
			return nil, sWhere .. " has an unknown field " .. tostring(k)
		end
	end
	return { tCss = tCss, tScripts = tScripts }
end

-- Check the table a mod gave add(). Returns the mod's record, nil and its unknown fields, or nil
-- and the reason.
local function checkMod(tMod)
	if type(tMod) ~= "table" then
		return nil, "AddBEASTMod gave a " .. type(tMod) .. ", not a table"
	end
	local sName = tMod.name
	if type(sName) ~= "string" or #sName > NAME_MAX or not string.find(sName, "^%a[%w_]*$") then
		return nil, "name must be a string of letters, digits and _, starting with a letter, at most " .. NAME_MAX .. " long"
	end
	if string.upper(sName) == "BEAST" then
		return nil, "BEAST is BEAST's own name (its own hooks and log lines use it)"
	end
	if S.tModsByName[sName] ~= nil then
		return nil, "a mod named " .. sName .. " is already registered"
	end
	local sVersion, sWhy = Core.ParseVersion(tMod.version)
	if sVersion == nil then
		return nil, "version " .. sWhy
	end
	local sProblem = Core.VersionProblem(tMod.needsBEAST)
	if sProblem ~= nil then
		return nil, sProblem
	end
	if tMod.overlay ~= nil and type(tMod.overlay) ~= "string" then
		return nil, "overlay is a " .. type(tMod.overlay) .. ", not a string"
	end
	if tMod.onPage ~= nil and type(tMod.onPage) ~= "function" then
		return nil, "onPage is a " .. type(tMod.onPage) .. ", not a function"
	end
	local tHub, sWhyHub = pageSpec(tMod.hub, "hub")
	if sWhyHub ~= nil then
		return nil, sWhyHub
	end
	local tPark, sWhyPark = pageSpec(tMod.park, "park")
	if sWhyPark ~= nil then
		return nil, sWhyPark
	end
	local tModPages = nil
	if tMod.pages ~= nil then
		local ModPages = need("BEAST.ModPages")
		if ModPages == nil then
			return nil, "it has pages, and BEAST's pages module didn't load"
		end
		local sWhyPages
		tModPages, sWhyPages = ModPages.Check(tMod.pages, { hub = tHub ~= nil and #tHub.tScripts > 0, park = tPark ~= nil and #tPark.tScripts > 0 })
		if tModPages == nil then
			return nil, sWhyPages
		end
	end
	local tTick = nil
	if tMod.tick ~= nil then
		local Tick = need("BEAST.Tick")
		if Tick == nil then
			return nil, "it has a tick, and BEAST's tick module didn't load"
		end
		local sWhyTick
		tTick, sWhyTick = Tick.Check(tMod.tick)
		if tTick == nil then
			return nil, sWhyTick
		end
	end
	local tOnWorld = nil
	if tMod.onWorld ~= nil then
		local World = need("BEAST.World")
		if World == nil then
			return nil, "it has onWorld, and BEAST's world module didn't load"
		end
		local sWhyWorld
		tOnWorld, sWhyWorld = World.Check(tMod.onWorld)
		if tOnWorld == nil then
			return nil, sWhyWorld
		end
	end
	local tStore = nil
	if tMod.store ~= nil then
		local Store = need("BEAST.Store")
		if Store == nil then
			return nil, "it has a store, and BEAST's store module didn't load"
		end
		local sWhyStore
		tStore, sWhyStore = Store.Check(tMod.store)
		if tStore == nil then
			return nil, sWhyStore
		end
	end
	local tSettings = nil
	if tMod.settings ~= nil then
		local Settings = need("BEAST.Settings")
		if Settings == nil then
			return nil, "it has settings, and BEAST's settings module didn't load"
		end
		local sWhySettings
		tSettings, sWhySettings = Settings.Check(tMod.settings)
		if tSettings == nil then
			return nil, sWhySettings
		end
	end
	local tUnknown = {}
	for k in pairs(tMod) do
		if not FIELDS[k] then
			tUnknown[#tUnknown + 1] = tostring(k)
		end
	end
	table.sort(tUnknown)
	return {
		sName = sName,
		sVersion = sVersion,
		sNeeds = Core.ParseVersion(tMod.needsBEAST),
		sOverlay = tMod.overlay,
		tHub = tHub,
		tPark = tPark,
		fnOnPage = tMod.onPage,
		tTick = tTick,
		tOnWorld = tOnWorld,
		tStore = tStore,
		tSettings = tSettings,
		tModPages = tModPages,
		sStatus = "registered",
	}, nil, tUnknown
end

local function addModRaw(tMod)
	local bOk, tRec, sWhy, tUnknown = pcall(checkMod, tMod)
	if not bOk then
		tRec, sWhy = nil, "its table couldn't be read: " .. tostring(tRec)
	end
	local bNamed, sName = pcall(function() return tMod.name end)
	sName = (bNamed and type(sName) == "string") and string.sub(sName, 1, NAME_MAX) or "?"
	if tRec == nil then
		S.tSkipped[#S.tSkipped + 1] = { sName = sName, sWhy = sWhy }
		log("warn", "BEAST", "skipped mod " .. sName .. ": " .. tostring(sWhy))
		return
	end
	S.tMods[#S.tMods + 1] = tRec
	S.tModsByName[tRec.sName] = tRec
	log("info", "BEAST", "registered " .. tRec.sName .. " " .. tRec.sVersion .. " (needs BEAST " .. tRec.sNeeds .. ")")
	if #tUnknown > 0 then
		log("info", tRec.sName, "unknown AddBEASTMod fields ignored: " .. table.concat(tUnknown, ", "))
	end
	-- The handle add() returns
	local tHandle = {}
	if tRec.tStore ~= nil then
		local Store = need("BEAST.Store")
		tHandle.store = Store.Handle(tRec)
		Store.Added(tRec)
	end
	-- BEAST.Errors describes this. It can be called with a dot or a colon.
	tHandle.AddServerErrorListener = function(a, b)
		local fn = a
		if a == tHandle then
			fn = b
		end
		local Errors = need("BEAST.Errors")
		if Errors == nil then
			return false
		end
		return Errors.AddListener(tRec, fn)
	end
	-- Every mod gets handle.beastSettings. One that declared settings also gets handle.settings.
	local Settings = need("BEAST.Settings")
	if Settings ~= nil then
		Settings.Added(tRec)
		Settings.Handle(tRec, tHandle)
	end
	-- handle.page(name), for a mod that declared pages
	if tRec.tModPages ~= nil then
		local ModPages = need("BEAST.ModPages")
		if ModPages ~= nil then
			ModPages.Handle(tRec, tHandle)
		end
	end
	tRec.tHandle = tHandle
	return tHandle
end

-- The add() that AddBEASTMod gets. Returns the mod's handle, or nil if the mod was skipped.
-- Never throws into the mod's code.
local function addMod(tMod)
	local bOk, vHandle = pcall(addModRaw, tMod)
	if not bOk then
		log("error", "BEAST", "registering a mod failed: " .. tostring(vHandle))
		return nil
	end
	return vHandle
end

local function register()
	local tContent = S.tContent
	if type(tContent) ~= "table" then
		log("error", "BEAST", "Setup ran without the game's content list")
		return
	end
	local nEntries = 0
	-- The order of this list is also the order of the mods on the page, and for onPage
	for _, entry in ipairs(tContent) do
		local bOk, fnAddMod = pcall(function() return entry.AddBEASTMod end)
		if bOk and type(fnAddMod) == "function" then
			nEntries = nEntries + 1
			local nBefore = #S.tMods
			local bCalled, sErr = pcall(fnAddMod, addMod)
			if bCalled then
				-- This entry's mods own the hooks that its AddBEASTHooks adds
				local tNames = {}
				for i = nBefore + 1, #S.tMods do
					tNames[#tNames + 1] = S.tMods[i].sName
				end
				S.tEntryMods[entry] = tNames
			else
				-- Skip every mod this pack registered, also those from before the error
				local tDropped = {}
				for i = #S.tMods, nBefore + 1, -1 do
					local tRec = table.remove(S.tMods, i)
					S.tModsByName[tRec.sName] = nil
					-- The pack may still hold the handle, so make it stop working
					tRec.bDropped = true
					S.tSkipped[#S.tSkipped + 1] = { sName = tRec.sName, sWhy = "its pack's AddBEASTMod threw after registering it: " .. tostring(sErr) }
					table.insert(tDropped, 1, tRec.sName)
				end
				S.tSkipped[#S.tSkipped + 1] = { sName = "?", sWhy = "AddBEASTMod threw: " .. tostring(sErr) }
				log("error", "BEAST", "an AddBEASTMod threw; that pack's mods are skipped"
					.. (#tDropped > 0 and (", " .. table.concat(tDropped, ", ") .. " registered before the error included") or "")
					.. ": " .. tostring(sErr))
			end
		end
	end
	local tNames = {}
	for _, tRec in ipairs(S.tMods) do
		tNames[#tNames + 1] = tRec.sName .. " " .. tRec.sVersion
	end
	log("info", "BEAST", #S.tMods .. " mods registered from " .. nEntries .. " AddBEASTMod entries"
		.. (#tNames > 0 and (": " .. table.concat(tNames, ", ")) or "")
		.. (#S.tSkipped > 0 and ("; " .. #S.tSkipped .. " skipped") or ""))
end

-- Hooks that mods add

local HOOK_FIELDS = { mod = true, module = true, func = true, before = true, after = true, around = true, order = true }

-- Check a hook from AddBEASTHooks. Returns its owner and a clean copy, or nil and the reason.
-- tOwn: the mods this pack registered. If there are several, the hook must name its own.
local function checkHook(tOwn, tSpec)
	if type(tSpec) ~= "table" then
		return nil, "a hook is a table, not a " .. type(tSpec)
	end
	for k in pairs(tSpec) do
		if not HOOK_FIELDS[k] then
			return nil, "unknown hook field " .. tostring(k)
		end
	end
	if type(tSpec.module) ~= "string" or type(tSpec.func) ~= "string" then
		return nil, "a hook needs module and func, as strings"
	end
	if string.find(string.lower(tSpec.module), "^beast%.") then
		return nil, "BEAST's own modules can't be hooked"
	end
	-- A hook here would escape the ticks' time limit, and could run before the fail-safe
	if string.lower(tSpec.module) == "game.gamescript" and tSpec.func == "OnAdvance" then
		return nil, "Game.GameScript.OnAdvance can't be hooked by a mod: use a tick instead, which has a time limit"
	end
	local bFns = true
	for _, s in ipairs({ "before", "after", "around" }) do
		bFns = bFns and (tSpec[s] == nil or type(tSpec[s]) == "function")
	end
	if not bFns or (tSpec.before == nil and tSpec.after == nil and tSpec.around == nil) then
		return nil, "a hook needs a before, after or around function"
	end
	if tSpec.order ~= nil and type(tSpec.order) ~= "number" then
		return nil, "order is a " .. type(tSpec.order) .. ", not a number"
	end
	local sOwner = tSpec.mod
	if #tOwn == 0 then
		return nil, "this pack has no mod BEAST kept (its AddBEASTMod registered none, or they were skipped)"
	end
	if sOwner == nil then
		if #tOwn ~= 1 then
			return nil, "this pack registered " .. #tOwn .. " mods; name the hook's owner with mod = \"<name>\""
		end
		sOwner = tOwn[1]
	else
		local bMine = false
		for _, s in ipairs(tOwn) do
			bMine = bMine or s == sOwner
		end
		if not bMine then
			return nil, "mod " .. tostring(sOwner) .. " isn't one this pack registered"
		end
	end
	local tRec = S.tModsByName[sOwner]
	if tRec == nil or tRec.sStatus == "skipped" then
		return nil, "mod " .. tostring(sOwner) .. " was skipped" .. (tRec and tRec.sWhy and (": " .. tRec.sWhy) or "")
	end
	return sOwner, { module = tSpec.module, func = tSpec.func, before = tSpec.before, after = tSpec.after, around = tSpec.around,
		order = tSpec.order }
end

local function forms(t)
	local tForms = {}
	for _, s in ipairs({ "before", "around", "after" }) do
		if t[s] ~= nil then
			tForms[#tForms + 1] = s
		end
	end
	return table.concat(tForms, "+")
end

-- Runs after the mods and their overlays have loaded, so that every hook belongs to a mod that
-- wasn't skipped. If a pack's AddBEASTHooks throws, none of its hooks are added.
local function registerHooks()
	local tContent = S.tContent
	if type(tContent) ~= "table" then
		return
	end
	-- The fail-safe switched off only the hooks that existed then, so don't add any now
	local FailSafe = need("BEAST.FailSafe")
	if FailSafe ~= nil and FailSafe.ModsOff() then
		log("warn", "BEAST", "mods are off, so their hooks aren't added")
		return
	end
	local Dispatcher = need("BEAST.Dispatcher")
	local nEntries, nHooks = 0, 0
	for _, entry in ipairs(tContent) do
		local bOk, fnAddHooks = pcall(function() return entry.AddBEASTHooks end)
		if bOk and type(fnAddHooks) == "function" then
			nEntries = nEntries + 1
			local tOwn = S.tEntryMods[entry] or {}
			local tPending = {}
			local fnAdd = function(tSpec)
				local bChecked, sOwner, tHook = pcall(checkHook, tOwn, tSpec)
				if bChecked and sOwner ~= nil then
					tPending[#tPending + 1] = { sOwner = sOwner, tHook = tHook }
				else
					local sWhy = bChecked and tHook or sOwner
					log("warn", "BEAST", "hook refused (" .. table.concat(tOwn, ", ") .. "): " .. tostring(sWhy))
				end
			end
			local bCalled, sErr = pcall(fnAddHooks, fnAdd)
			if not bCalled then
				log("error", "BEAST", "an AddBEASTHooks threw (" .. table.concat(tOwn, ", ") .. "); none of its "
					.. #tPending .. " hooks were added: " .. tostring(sErr))
			elseif Dispatcher == nil then
				log("error", "BEAST", "the dispatcher isn't loaded; " .. #tPending .. " hooks not added")
			else
				for _, p in ipairs(tPending) do
					local bHooked, sWhy = Dispatcher.Hook(p.sOwner, p.tHook)
					local sTarget = p.tHook.module .. "." .. p.tHook.func
					if bHooked then
						nHooks = nHooks + 1
						local tRec = S.tModsByName[p.sOwner]
						tRec.tHooks = tRec.tHooks or {}
						tRec.tHooks[#tRec.tHooks + 1] = sTarget
						log("info", p.sOwner, "hooks " .. sTarget .. " (" .. forms(p.tHook) .. ", order " .. tostring(p.tHook.order or 0) .. ")")
					else
						log("warn", p.sOwner, "hook on " .. sTarget .. " refused: " .. tostring(sWhy))
					end
				end
			end
		end
	end
	if nEntries > 0 then
		log("info", "BEAST", nHooks .. " mod hooks added from " .. nEntries .. " AddBEASTHooks entries")
	end
end

-- Call a BEAST.Store function, and log it if it throws
local function storeHook(sName, ...)
	local Store = need("BEAST.Store")
	if Store ~= nil then
		local bOk, sErr = pcall(Store[sName], ...)
		if not bOk then
			log("error", "BEAST", "store " .. sName .. " failed: " .. tostring(sErr))
		end
	end
end

-- BEAST's entry in the game's content list. The player functions are for BEAST.Store. The game
-- calls all of these without self, and they must return nothing.
local function entry()
	if type(S.tEntry) ~= "table" then
		S.tEntry = {
			Setup = function()
				local bOk, sErr = pcall(Core.Setup)
				if not bOk then
					log("error", "BEAST", "Setup failed: " .. tostring(sErr))
					local FailSafe = need("BEAST.FailSafe")
					if FailSafe ~= nil then
						pcall(FailSafe.Stage, "a", "registration threw: " .. tostring(sErr))
					end
				end
			end,
			LoadPlayer = function(tPlayer, loader)
				storeHook("LoadPlayer", tPlayer, loader)
			end,
			SavePlayer = function(tPlayer, saver)
				storeHook("SavePlayer", tPlayer, saver)
			end,
			RemovePlayer = function(tPlayer)
				storeHook("RemovePlayer", tPlayer)
			end,
		}
	end
	return S.tEntry
end

-- Runs once, however often the game runs the database file
Core.Boot = function()
	if S.bBooted then
		log("info", "BEAST", "database file ran " .. tostring(S.nRuns) .. " times; boot kept from the first run")
		return
	end
	S.bBooted = true
	local bOk, sErr = pcall(function()
		api.beast = { version = VERSION }
	end)
	if not bOk then
		log("error", "BEAST", "api.beast not set: " .. tostring(sErr))
	end
	-- Hook require first: the page controllers load through it later, and copy the functions that
	-- BEAST hooks
	local Dispatcher = need("BEAST.Dispatcher")
	if Dispatcher ~= nil then
		pcall(Dispatcher.InstallRequireHook)
		-- Also check the hooks when a manager loads, and around SetModes
		pcall(Dispatcher.InstallRoutes)
	end
	-- Start loading BEAST's overlay. AddContentToCall waits for it.
	-- An overlay that is still loaded when the game shuts down crashes it.
	local Overlays = need("BEAST.Overlays")
	if Overlays ~= nil then
		pcall(Overlays.LoadOwn)
		if Dispatcher ~= nil then
			Dispatcher.Hook("BEAST", { module = "Game.GameScript", func = "OnPrepareToShutdown",
				before = function() Overlays.UnloadAll() end })
		end
	end
	-- Every frame, by order: the fail-safe, the world check, the mods' ticks, the store
	local FailSafe = need("BEAST.FailSafe")
	if Dispatcher ~= nil and FailSafe ~= nil then
		Dispatcher.Hook("BEAST", { module = "Game.GameScript", func = "OnAdvance", before = function() FailSafe.Tick() end })
	end
	-- BEAST.World looks every frame for worlds that opened or closed. It also sends the close events
	-- just before the game loads another world or shuts down.
	local World = need("BEAST.World")
	if Dispatcher ~= nil and World ~= nil then
		Dispatcher.Hook("BEAST", { module = "Game.GameScript", func = "OnAdvance", order = 1,
			before = function() World.Frame() end })
		Dispatcher.Hook("BEAST", { module = "Game.GameScript", func = "TransitionToNewWorld",
			before = function(oGame, sOld, sNew) World.BeforeTransition(oGame, sOld, sNew) end })
		Dispatcher.Hook("BEAST", { module = "Game.GameScript", func = "OnPrepareToShutdown", order = -1,
			before = function() World.BeforeShutdown() end })
		World.InstallGuard(Dispatcher)
	end
	-- Its own hook, so that an error in another one can't switch the ticks off
	local Tick = need("BEAST.Tick")
	if Dispatcher ~= nil and Tick ~= nil then
		Dispatcher.Hook("BEAST", { module = "Game.GameScript", func = "OnAdvance", order = 2,
			before = function(_, nDelta) Tick.Run(nDelta) end })
	end
	-- The store checks every frame whether to ask for a save, and asks when a world closes
	local Store = need("BEAST.Store")
	if Dispatcher ~= nil and Store ~= nil then
		Dispatcher.Hook("BEAST", { module = "Game.GameScript", func = "OnAdvance", order = 3,
			before = function() Store.Frame() end })
	end
	if World ~= nil and Store ~= nil then
		World.Listen("store", function(sEvent, tInfo) Store.OnWorld(sEvent, tInfo) end)
	end
	-- The pages need to know when the hub opens and closes, and when the park closes
	local SwapW = need("BEAST.Swap")
	if World ~= nil and SwapW ~= nil then
		World.Listen("pages", function(sEvent, tInfo) SwapW.OnWorld(sEvent, tInfo) end)
	end
	-- Swap the game's pages for BEAST's when a view loads. A controller created before this hook
	-- has its own copy of ViewWrapper.Load, so each controller's Load is hooked too, but only
	-- while it is the game's: not if BEAST's hook or another mod's is already there.
	local Swap, Pages = need("BEAST.Swap"), need("BEAST.Pages")
	if Dispatcher ~= nil and Swap ~= nil and Pages ~= nil then
		local fnBefore = function(oView) Swap.OnLoad(oView) end
		Dispatcher.Hook("BEAST", { module = "UI2.ViewWrapper", func = "Load", before = fnBefore })
		for _, tPage in ipairs(Pages.tPages) do
			-- Loaded before BEAST, and its Load isn't the game's: another mod wrapped it first
			local bLoaded, tLoaded = pcall(function() return global.package.loaded[string.lower(tPage.sController)] end)
			if bLoaded and type(tLoaded) == "table" then
				log("info", "BEAST", tPage.sController .. " was loaded before BEAST booted")
				if type(tLoaded.Load) == "function" and not Dispatcher.IsOriginal("UI2.ViewWrapper", "Load", tLoaded.Load) then
					pcall(Swap.Conflict, tPage.sWhere, tPage.sController .. ".Load was wrapped by another mod before BEAST booted")
				end
			end
			Dispatcher.Hook("BEAST", { module = tPage.sController, func = "Load", before = fnBefore,
				wrapOnly = function(fn) return Dispatcher.IsOriginal("UI2.ViewWrapper", "Load", fn) end,
				wrapOnlyWhy = "its Load isn't the ViewWrapper.Load BEAST first found (it was created after BEAST's hook, or another mod wrapped it)" })
		end
	end
	local Errors = need("BEAST.Errors")
	if Errors ~= nil then
		pcall(Errors.Install)
	end
	log("info", "BEAST", "BEAST " .. VERSION .. " booted")
end

-- The game gives every pack the same content list. Keep it for Setup.
Core.AddContentToCall = function(tContentToCall)
	if type(tContentToCall) ~= "table" then
		log("error", "BEAST", "AddContentToCall got a " .. type(tContentToCall) .. ", not the content list")
		return
	end
	S.tContent = tContentToCall
	local bIn = false
	for _, v in pairs(tContentToCall) do
		bIn = bIn or v == entry()
	end
	if not bIn then
		table.insert(tContentToCall, entry())
	end
	-- This runs on the game's start-up coroutine, so it can wait for BEAST's overlay before any
	-- page opens
	if S.bBooted then
		local Overlays = need("BEAST.Overlays")
		if Overlays ~= nil then
			Overlays.WaitOwn()
		end
	end
end

Core.Setup = function()
	if S.bRegistered then
		log("warn", "BEAST", "Setup ran again; registration kept from the first")
		return
	end
	S.bRegistered = true
	register()
	local Overlays = need("BEAST.Overlays")
	if Overlays ~= nil then
		Overlays.LoadMods(S.tMods)
	end
	registerHooks()
end

-- The registered mods, in the content list's order: alphabetical by pack
Core.Mods = function()
	return S.tMods
end

Core.Skipped = function()
	return S.tSkipped
end

Core.Mod = function(sName)
	return S.tModsByName[sName]
end
