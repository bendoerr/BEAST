-- Test BEAST.FailSafe: when a start-up stage fails, mods are off, pages opened later are the
-- game's and a notice shows. The notice names the stage, (a) to (e).
--
-- Usage: lua5.3 tests/test_failsafe.lua

local G = dofile("tests/standins.lua")
local check = G.check

local HUB, PARK = "coui://UIGameface/Frontend.html", "coui://UIGameface/HUD.html"
local nOnPage = 0
local nHooked = 0

local function packs()
	nOnPage, nHooked = 0, 0
	local Pack = G.modPack(function(fnAdd)
		fnAdd({ name = "AlphaMod", version = "0.1.0", needsBEAST = "0.1", overlay = "AlphaMod/UI/AlphaModUI",
			hub = { scripts = { "js/mods/alpha/hub.js" } }, park = { scripts = { "js/mods/alpha/park.js" } },
			onPage = function() nOnPage = nOnPage + 1 end })
	end)
	local fnAddContent = Pack.AddContentToCall
	Pack.AddContentToCall = function(tContent)
		fnAddContent(tContent)
		tContent[#tContent].AddBEASTHooks = function(fnAdd)
			fnAdd({ module = "Game.Thing", func = "Advance", before = function() nHooked = nHooked + 1 end })
		end
	end
	G.addPack("AlphaMod", Pack)
end

-- Calls the game function that AlphaMod hooks. Returns how often the hook has run.
local function callHooked()
	package.preload["Game.Thing"] = function() return { Advance = function() end } end
	require("Game.Thing").Advance()
	return nHooked
end

local function controller(sName)
	package.preload[sName] = function() return G.subclass(require("UI2.ViewWrapper")) end
	return require(sName)
end

local function open(sController, sAddress, sName)
	local o = controller(sController):new()
	o:Init({ sViewName = sName, sViewAddress = sAddress })
	return o
end

local function sentLists(o)
	local n = 0
	for _, e in ipairs(o.tSent) do
		if e[1] == "BEAST_List" then
			n = n + 1
		end
	end
	return n
end

local function notice()
	local t = G.tDialogs[1]
	return t and t.tData.secondaryLabel or ""
end

-- When a stage fails before any page opens, the game's pages stay and one notice shows
local function checkEarlyStage(sStage, sWhy)
	local FailSafe = require("BEAST.FailSafe")
	check(FailSafe.ModsOff() and FailSafe.State().tStages[sStage] ~= nil, "stage (" .. sStage .. ") is recorded, and mods are off")
	check(G.logHas("stage (" .. sStage .. "): ") and G.logHas(sWhy), "stage (" .. sStage .. ") is logged")
	check(callHooked() == 0, "(" .. sStage .. ") mods' hooks don't run")
	G.advance(5)
	check(#G.tDialogs == 0, "(" .. sStage .. ") no notice shows before the hub page is ready")
	local oHub = open("UI.Controllers.FrontEndUI", HUB, "FrontEnd")
	check(oHub.sLoaded == HUB, "(" .. sStage .. ") the game's hub page stays")
	oHub:_Ready()
	check(#G.tDialogs == 0, "(" .. sStage .. ") no notice shows while the page's ready callback runs")
	G.advance(1)
	check(#G.tDialogs == 1 and G.tDialogs[1].tData.header == "[STRING_LITERAL:Value=|" .. FailSafe.NOTICE_HEADER .. "|]" and G.tDialogs[1].nPriority == 4,
		"(" .. sStage .. ") one notice shows in the next frame")
	local tData = G.tDialogs[1] and G.tDialogs[1].tData or { items = { {} } }
	check(string.find(tostring(tData.secondaryLabel), "^%[STRING_LITERAL:Value=|[^|%[%]{}]+|%]$") ~= nil
		and tData.items[1].label == "[STRING_LITERAL:Value=|OK|]",
		"(" .. sStage .. ") the notice has no characters the game would read as formatting")
	check(string.find(notice(), "(" .. sStage .. ") ", 1, true) ~= nil, "(" .. sStage .. ") the notice names the stage: " .. notice())
	local oPark = open("UI.Controllers.HUDUI", PARK, "HUD")
	oPark:_Ready()
	G.advance(50)
	check(oPark.sLoaded == PARK and #G.tDialogs == 1 and nOnPage == 0, "(" .. sStage .. ") the game's park page stays, with no second notice and no onPage")
end

-- (a) Registration throws
G.reset()
packs()
G.start({ "AlphaMod", "BEAST" }, function()
	require("BEAST.Overlays").LoadMods = function() error("broken on purpose") end
end)
checkEarlyStage("a", "registration threw: ")

-- (b) BEAST's overlay doesn't map; (c) the check page doesn't answer
G.reset()
packs()
G.tOverlayRules.BEASTUI = { bNeverLoads = true }
G.start({ "AlphaMod", "BEAST" })
checkEarlyStage("b", "BEAST's overlay didn't map (loading)")

G.reset()
packs()
G.bCheckSilent = true
G.start({ "AlphaMod", "BEAST" })
checkEarlyStage("c", "BEAST's check page didn't answer in 180 frames")

-- (d) BEAST can't hook ViewWrapper.Load
G.reset()
packs()
local Broken = G.ViewWrapper
Broken.Load = nil
G.start({ "AlphaMod", "BEAST" })
require("UI2.ViewWrapper")
G.advance(1)
local FailSafe = require("BEAST.FailSafe")
check(FailSafe.State().tStages.d ~= nil and FailSafe.ModsOff(), "(d) is recorded when ViewWrapper.Load can't be hooked")
check(#G.tDialogs == 0, "(d) no notice yet, because BEAST can't tell when the hub page is ready")
G.advance(FailSafe.FALLBACK_ADVANCES)
check(#G.tDialogs == 1 and string.find(notice(), "(d) ", 1, true), "(d) the notice shows after FALLBACK_ADVANCES frames: " .. notice())

-- (e) beast.js doesn't report "started"
G.reset()
packs()
G.start({ "AlphaMod", "BEAST" })
FailSafe = require("BEAST.FailSafe")
local oHub = open("UI.Controllers.FrontEndUI", HUB, "FrontEnd")
check(oHub.sLoaded == "coui://UIGameface/BEASTFrontend.html", "(e) the hub page is BEAST's")
oHub:_Ready()
check(sentLists(oHub) == 1 and nOnPage == 1, "(e) the page gets the list of mods")
check(callHooked() == 1, "(e) mods' hooks run before it fails")
G.advance(FailSafe.E_ADVANCES + 2)
check(not FailSafe.ModsOff() and #G.tDialogs == 0, "(e) E_ADVANCES frames alone aren't enough, because a fast computer gets there too soon")
G.advance(math.ceil((FailSafe.E_SECONDS - FailSafe.E_ADVANCES / 60) * 60) + 2)
check(FailSafe.State().tStages.e ~= nil and FailSafe.ModsOff(), "(e) is recorded once both E_ADVANCES frames and E_SECONDS seconds have passed")
check(G.logHas("stage (e): beast.js on the hub page didn't start within 600 frames and 20 s of its list"), "(e) is logged")
check(callHooked() == 1, "(e) mods' hooks don't run afterwards")
G.advance(1)
check(#G.tDialogs == 1 and string.find(notice(), "(e) ", 1, true), "(e) one notice shows")
local oPark = open("UI.Controllers.HUDUI", PARK, "HUD")
check(oPark.sLoaded == PARK, "(e) pages opened later are the game's")

-- If beast.js starts, no notice shows
G.reset()
packs()
G.start({ "AlphaMod", "BEAST" })
FailSafe = require("BEAST.FailSafe")
oHub = open("UI.Controllers.FrontEndUI", HUB, "FrontEnd")
oHub:_Ready()
G.advance(30)
oHub.tListeners.BEAST_Report[1]("BEAST\tstarted\tbeast.js 0.1.0 on the hub page: 1 mods via push")
check(G.logHas("beast.js started on the hub page 30 frames and 0.50 s after its list (stage e needs 600 frames and 20 s)"), "the log says how long beast.js took to start, in frames and seconds")
G.advance(FailSafe.E_ADVANCES + FailSafe.E_SECONDS * 60 + 10)
check(not FailSafe.ModsOff() and #G.tDialogs == 0 and next(FailSafe.State().tWatch) == nil, "once beast.js has started, BEAST stops watching and shows no notice")
oPark = open("UI.Controllers.HUDUI", PARK, "HUD")
check(oPark.sLoaded == "coui://UIGameface/BEASTHUD.html", "the park page is BEAST's")

-- The notice also lists conflicts with other mods
G.reset()
packs()
G.start({ "AlphaMod", "BEAST" })
local VW = require("UI2.ViewWrapper")
local Other = G.subclass(VW)
Other.Init = function(self, t)
	t.sViewAddress = "coui://UIGameface/OtherFrontend.html"
	return VW.Init(self, t)
end
local oOther = Other:new()
oOther:Init({ sViewName = "FrontEnd", sViewAddress = HUB })
G.advance(1)
check(#G.tDialogs == 0, "a notice about a conflict also waits for the hub page")
oOther:_Ready()
G.advance(1)
check(#G.tDialogs == 0, "no notice yet, because BEAST can't tell when the other mod's hub page is ready")
G.advance(require("BEAST.FailSafe").FALLBACK_ADVANCES)
check(#G.tDialogs == 1 and string.find(notice(), "the hub page: view FrontEnd opened coui://UIGameface/OtherFrontend.html", 1, true),
	"the notice lists the conflict: " .. notice())
check(not require("BEAST.FailSafe").ModsOff(), "a conflict doesn't switch off BEAST's other pages")
check(G.tDialogs[1].tData.header == require("BEAST.FailSafe").Plain(require("BEAST.FailSafe").CONFLICT_HEADER)
	and string.find(notice(), "Another mod swaps a page BEAST serves, so BEAST's mods are off on that page: the hub page: ", 1, true),
	"with only a conflict, the notice says mods are off on that page only: " .. notice())
oPark = open("UI.Controllers.HUDUI", PARK, "HUD")
check(oPark.sLoaded == "coui://UIGameface/BEASTHUD.html", "the park page is still BEAST's")

-- The notice waits until a world can show it
G.reset()
packs()
G.bNoDialogStack = true
G.tOverlayRules.BEASTUI = { bNeverLoads = true }
G.start({ "AlphaMod", "BEAST" })
FailSafe = require("BEAST.FailSafe")
oHub = open("UI.Controllers.FrontEndUI", HUB, "FrontEnd")
oHub:_Ready()
local bOk, sErr = pcall(G.advance, FailSafe.SHOW_TRIES + 5)
check(bOk, "a missing dialog stack never causes an error in the game: " .. tostring(sErr))
check(FailSafe.State().sNoticeState == "pending" and G.logHas("the notice waits for a world that can show a dialog"),
	"the notice waits while no world can show it, even past SHOW_TRIES")
G.bNoDialogStack = false
G.advance(1)
check(#G.tDialogs == 1 and FailSafe.State().sNoticeState == "shown", "the notice shows as soon as a world can show it")

-- If the dialog throws, BEAST stops trying and logs it
G.reset()
packs()
G.tOverlayRules.BEASTUI = { bNeverLoads = true }
G.start({ "AlphaMod", "BEAST" })
FailSafe = require("BEAST.FailSafe")
local fnShow = G.DialogStack.ShowDialog
G.DialogStack.ShowDialog = function() error("ShowDialog failed") end
oHub = open("UI.Controllers.FrontEndUI", HUB, "FrontEnd")
oHub:_Ready()
bOk, sErr = pcall(G.advance, FailSafe.SHOW_TRIES + 5)
check(bOk and FailSafe.State().sNoticeState == "failed" and G.logHas("the notice couldn't be shown (") and G.logHas("only this log has the reasons"),
	"if the dialog throws, BEAST stops after SHOW_TRIES frames and logs it")
G.DialogStack.ShowDialog = fnShow
G.advance(10)
check(#G.tDialogs == 0, "the notice doesn't show later")

-- If no world can ever show the notice, BEAST gives up and logs it
G.reset()
packs()
G.bNoDialogStack = true
G.tOverlayRules.BEASTUI = { bNeverLoads = true }
G.start({ "AlphaMod", "BEAST" })
FailSafe = require("BEAST.FailSafe")
oHub = open("UI.Controllers.FrontEndUI", HUB, "FrontEnd")
oHub:_Ready()
-- At 144 fps, WAIT_ADVANCES frames pass before WAIT_SECONDS
for _ = 1, FailSafe.WAIT_ADVANCES + 5 do
	G.advance(1)
	G.nTime = G.nTime - (1 / 60 - 1 / 144)
end
check(FailSafe.State().sNoticeState == "pending", "BEAST still waits while WAIT_SECONDS hasn't passed")
G.advance(math.ceil(FailSafe.WAIT_SECONDS * 60))
check(FailSafe.State().sNoticeState == "failed" and G.logHas("no world could show the notice in 36000 frames and 600 s"),
	"BEAST gives up once both WAIT_ADVANCES frames and WAIT_SECONDS have passed, and logs it")
G.bNoDialogStack = false

-- Without a game clock BEAST counts frames instead, so its limits still work
G.reset()
packs()
G.bNoClock = true
G.start({ "AlphaMod", "BEAST" })
FailSafe = require("BEAST.FailSafe")
check(FailSafe.E_NOCLOCK_ADVANCES == 3 * FailSafe.E_ADVANCES and FailSafe.WAIT_NOCLOCK_ADVANCES == 3 * FailSafe.WAIT_ADVANCES,
	"without a clock the limits are three times as many frames")
oHub = open("UI.Controllers.FrontEndUI", HUB, "FrontEnd")
oHub:_Ready()
G.advance(FailSafe.E_NOCLOCK_ADVANCES - 10)
check(not FailSafe.ModsOff() and #G.tDialogs == 0, "(e) without a clock, nothing is recorded before E_NOCLOCK_ADVANCES frames")
check(G.logHas("the game clock (api.time.GetTotalTimeUnscaled) gave no time: stage (e) counts 1800 frames only, and the notice's wait 108000"),
	"the missing clock is logged")
G.advance(20)
check(FailSafe.State().tStages.e ~= nil and G.logHas("didn't start within 1800 frames (the game clock gave no time) of its list"),
	"(e) without a clock, it is recorded after E_NOCLOCK_ADVANCES frames, and the log says why")
G.advance(1)
check(#G.tDialogs == 1 and string.find(notice(), "(e) ", 1, true), "(e) without a clock, one notice shows")
local sNoClockCopy = nil
api.input = { CopyToClipboard = function(s) sNoClockCopy = s end }
G.tDialogs[1].fnCallback(G.tDialogs[1].tSelf, "copy")
check(type(sNoClockCopy) == "string" and string.find(sNoClockCopy, "^BEAST log, copied from BEAST's notice at %? s: ") ~= nil,
	"the notice's Copy works without a clock: " .. tostring(sNoClockCopy and string.sub(sNoClockCopy, 1, 60)))
local nLogged = 0
for _, e in ipairs((require("BEAST.Log").ReadAll())) do
	if string.find(e.sText, "gave no time: stage (e) counts", 1, true) then
		nLogged = nLogged + 1
	end
end
check(nLogged == 1, "the missing clock is logged once, not every frame: " .. nLogged)

-- Without a clock, BEAST also gives up on a notice no world can show
G.reset()
packs()
G.bNoClock = true
G.bNoDialogStack = true
G.tOverlayRules.BEASTUI = { bNeverLoads = true }
G.start({ "AlphaMod", "BEAST" })
FailSafe = require("BEAST.FailSafe")
oHub = open("UI.Controllers.FrontEndUI", HUB, "FrontEnd")
oHub:_Ready()
G.advance(FailSafe.WAIT_ADVANCES + 5)
check(FailSafe.State().sNoticeState == "pending", "without a clock, WAIT_ADVANCES frames aren't enough to give up")
G.advance(FailSafe.WAIT_NOCLOCK_ADVANCES - FailSafe.WAIT_ADVANCES)
check(FailSafe.State().sNoticeState == "failed" and G.logHas("no world could show the notice in 108000 frames (the game clock gave no time)"),
	"without a clock, BEAST gives up after WAIT_NOCLOCK_ADVANCES frames, and logs it")
G.bNoDialogStack = false
G.bNoClock = false

-- With nothing pending, the fail-safe does no work each frame
G.reset()
packs()
G.start({ "AlphaMod", "BEAST" })
require("UI2.ViewWrapper")
G.advance(3)
local F = require("BEAST.FailSafe").State()
local nBefore = F.nAdvances
G.advance(100)
check(F.nAdvances == nBefore, "with nothing pending, the fail-safe does no work each frame")

-- The notice can copy BEAST's log, because BEAST Debug is off too
G.reset()
packs()
G.tOverlayRules.BEASTUI = { bNeverLoads = true }
G.start({ "AlphaMod", "BEAST" })
FailSafe = require("BEAST.FailSafe")
oHub = open("UI.Controllers.FrontEndUI", HUB, "FrontEnd")
oHub:_Ready()
G.advance(2)
local tDlg = G.tDialogs[1]
check(tDlg ~= nil and #tDlg.tData.items == 2 and tDlg.tData.items[2].id == "copy"
	and tDlg.tData.items[2].label == FailSafe.Plain("Copy BEAST's log") and string.find(notice(), "Copy BEAST's log for the details.", 1, true) ~= nil,
	"the notice offers to copy BEAST's log: " .. notice())
local sCopied = nil
api.input = { CopyToClipboard = function(s) sCopied = s end }
tDlg.fnCallback(tDlg.tSelf, "ok")
check(sCopied == nil, "OK copies nothing")
tDlg.fnCallback(tDlg.tSelf, "copy")
check(type(sCopied) == "string" and string.find(sCopied, "^BEAST log, copied from BEAST's notice at ") ~= nil
	and string.find(sCopied, "stage (b)", 1, true) ~= nil, "Copy puts BEAST's log on the clipboard: " .. tostring(sCopied and string.sub(sCopied, 1, 80)))

check(FailSafe.Plain("a {b} [c] |d|") == "[STRING_LITERAL:Value=|a /b/ /c/ /d/|]", "Plain replaces | [ ] { and } with /: " .. FailSafe.Plain("a {b} [c] |d|"))
check(FailSafe.Plain(12) == "[STRING_LITERAL:Value=|12|]", "Plain turns any value into text")

G.done("test_failsafe")
