-- Nothing walks out of a Battle Frontier challenge by the back door.
--
-- Every Frontier map sets `allow_escaping` false and is MAP_TYPE_INDOOR, so the Escape Rope, Fly
-- and Teleport are all meant to refuse there, and the HUB PASS, this hack's own one-way warp to the
-- World Transit hub, refuses whenever `frontier.challengeStatus` is set or the player is inside the
-- Pyramid (`CannotUseHubReturnHere`, src/item_use.c). A raw `SetWarpDestination` + `DoWarp` out of a
-- live challenge would leave the streak, the stored party and the challenge status behind it, which
-- is what those guards exist to stop. None of it had runtime coverage inside a facility:
-- `TravelSaveContinue` and `ArtisanCaveDeparture` play the escape items on the Frontier's OUTDOOR
-- maps, where Fly, Teleport and the Hub Pass are all supposed to work.
--
-- `lobby`: the Battle Dome lobby with no challenge open. The Escape Rope must refuse and stay in
-- the bag, Teleport must refuse, and the HUB PASS must still work, since nothing is running.
-- `pyramid`: a real Lv. 50 Battle Pyramid challenge, taken at the lobby attendant with real input.
-- On the first floor the Escape Rope, Teleport and the HUB PASS must every one refuse and leave the
-- player on the floor with the challenge, the party and the status untouched.
--
-- `lost` is the other way out, and the only involuntary one: a Dome challenge whose first round is
-- lost outright. A fainted party inside a facility must not white out; the facility takes the
-- player back to its own lobby with the real team back and healed and the challenge closed.
--
-- The Dome has no case for the escape items: its rounds run from the lobby into each battle under
-- one script, and the player never gets the field back in the corridor or the pre-battle room (the
-- pre-battle room holds them at `sLockFieldControls = 1` until the next battle), so there is no
-- moment there to try any of this.
--
-- Every attempt is real input: the Bag opened from the Start menu and the item used, the party menu
-- opened and the field-move row chosen, SELECT pressed with the HUB PASS registered. Setup only
-- puts the player and the items in place.
--
-- `--env PW_CASE=<text>` runs the matching cases.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/FrontierEscapeAttempts.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "FrontierEscapeAttempts")

local HUB, FRONTIER = 100, 26
local DOME_LOBBY, PYRAMID_LOBBY, PYRAMID_FLOOR = 18, 25, 26
local POKECENTER = 53
local PARTY_SIZE = 6
local USM_ICO_PARTY, USM_ICO_BAG = 1, 2
local POCKET_ITEMS = 0
local ITEM_ESCAPE_ROPE, ITEM_HUB_PASS = 120, 893
local MOVE_TELEPORT, ROW_TELEPORT = 100, 1
local MOVE_SPLASH = 150
local FLAG_SYS_POKEMON_GET = 0x948
-- Six distinct species: a Frontier challenge turns away a party with two of the same. The Abra
-- leads, so its Teleport is the party menu's field move.
local SPECIES = { 63, 1, 4, 7, 25, 152 }
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local ONLY = os.getenv("PW_CASE")

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function mapIs(g, m) return F.grp() == g and F.mapn() == m end
local function status() return F.r8(F.sb2() + S.SaveBlock2.frontierChallengeStatus) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function awaitControl(budget)
  local calm = 0
  for i = 1, budget or 1200 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 20 then return true end
    if calm == 0 and i % 24 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end

-- ---- setup ---------------------------------------------------------------------------------

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end
local function setFlag(id)
  local b = { 0x29 }; le16(b, id); b[#b + 1] = 0x02
  runScript(b)
end
local function giveItem(item, qty)
  local b = { 0x44 }; le16(b, item); le16(b, qty); b[#b + 1] = 0x02
  runScript(b)
end
local function createMon(species, level, move)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, move); le16(b, 0); le16(b, 0); le16(b, 0)
  b[#b + 1] = 0x02
  runScript(b)
end

-- A party built from scratch: the cases want different teams, and a leftover mon in a later
-- slot would still count.
local function clearParty()
  for slot = 0, PARTY_SIZE - 1 do
    local a = S.gParties + slot * S.Pokemon.size
    for off = 0, S.Pokemon.size - 4, 4 do F.w32(a + off, 0) end
  end
  F.w8(S.gPartiesCount, 0)
end

local function qtyKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function ropeCount()
  local n, ptr = 0, F.r32(S.gBagPockets + POCKET_ITEMS * S.BagPocket.stride)
  for s = 0, F.pocketCap(POCKET_ITEMS) - 1 do
    if F.r16(ptr + s * 4) == ITEM_ESCAPE_ROPE then n = n + (F.r16(ptr + s * 4 + 2) ~ qtyKey()) end
  end
  return n
end

-- ---- the three ways out ---------------------------------------------------------------------

-- Inside a Pyramid challenge the BAG icon opens the pyramid bag instead.
local function inBag()
  local c = F.cb2()
  return c == (S.CB2_BagMenuRun & ~1) or c == (S.CB2_PyramidBag & ~1)
end
local function inPartyMenu()
  local c = F.cb2()
  return c == (S.CB2_UpdatePartyMenu & ~1) or c == (S.CB2_InitPartyMenu & ~1)
    or c == (S.CB2_PartyMenuFromStartMenu & ~1)
end

-- Open the Bag on the ITEMS pocket with the cursor on its first slot, and use what is there.
local function useFirstItem(tag)
  F.w8(S.gBagPosition + 5, POCKET_ITEMS)
  F.w16(S.gBagPosition + 8 + POCKET_ITEMS * 2, 0)
  F.w16(S.gBagPosition + 18 + POCKET_ITEMS * 2, 0)
  F.press("Start", 2); F.idle(60)
  if not F.check(tag .. ": the BAG is on the Start menu", F.selectStartIcon(USM_ICO_BAG)) then return false end
  F.press("A", 2)
  local opened = nil
  for _ = 1, 200 do
    if inBag() then opened = F.cb2(); break end
    F.idle(2)
  end
  if not F.check(tag .. ": the Bag opened", opened ~= nil, string.format("cb2=%08X", F.cb2())) then return nil end
  F.idle(40)
  F.press("A", 2); F.idle(40)   -- the item's action list
  F.shot(tag .. "_item_actions")
  F.press("A", 2); F.idle(60)   -- USE
  for _ = 1, 200 do
    if F.ow() then break end
    F.press("A", 2); F.idle(20)
  end
  F.shot(tag .. "_after_use")
  return opened
end

-- A on the lead, down to the field-move row, A. A refused field move leaves the party menu up.
local function fieldMove(row, tag)
  local opened = false
  for _ = 1, 3 do
    awaitControl(300)
    F.press("Start", 2); F.idle(60)
    if F.selectStartIcon(USM_ICO_PARTY) then
      F.press("A", 3)
      for _ = 1, 240 do
        F.idle(4)
        if inPartyMenu() then opened = true; break end
      end
    end
    if opened then break end
    for _ = 1, 8 do F.press("B", 3); F.idle(20) end
  end
  if not F.check(tag .. ": the party menu opened", opened, string.format("cb2=%08X", F.cb2())) then
    F.shot(tag .. "_noparty"); return false
  end
  F.idle(40)
  F.press("A", 3); F.idle(50)
  for _ = 1, row do F.press("Down", 2); F.idle(12) end
  F.shot(tag .. "_party_actions")
  F.press("A", 3); F.idle(60)
  F.shot(tag .. "_after_move")
  for _ = 1, 60 do
    if F.ow() then break end
    F.press("B", 2); F.idle(20)
  end
  return true
end

-- SELECT with the HUB PASS registered: the confirm names it, so YES is a second press.
local function hubPass(tag, expectConfirm)
  -- SELECT only reaches the field's registered key item from a clear field: with a menu still up
  -- it is that menu's own button.
  F.check(tag .. ": the field is clear before SELECT", awaitControl(1200), where())
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_HUB_PASS)
  F.press("Select", 2); F.idle(90)
  F.shot(tag .. "_after_select")   -- the confirm, or the refusal, as the player sees it
  local confirmed = false
  for i = 1, 200 do
    if F.taskLive(S.Task_HandleYesNoInput) or F.taskLive(S.Task_CallYesOrNoCallback) then
      confirmed = true
      F.shot(tag .. "_hubpass_confirm")
      if expectConfirm then
        F.press("Up", 2); F.idle(16)   -- the cursor rests on NO
        F.press("A", 2); F.idle(60)
      end
      break
    end
    if i % 20 == 0 then F.press("A", 2) else F.idle(2) end
  end
  for _ = 1, 200 do
    if mapIs(HUB, 0) then break end
    if hasControl() then break end
    F.press("A", 2); F.idle(20)
  end
  return confirmed
end

-- ---- cases ---------------------------------------------------------------------------------

local function warp(g, m, x, y, tag)
  local b = { 0x39, g, m, 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 500 do
    F.idle(4)
    if F.reportCrash("warp_" .. tag) then return false end
    if mapIs(g, m) and F.ow() then return true end
  end
  return false
end

local function lobbyCase()
  local tag = "lobby"
  F.L("== " .. tag)
  if not F.check(tag .. ": in the Battle Dome lobby", warp(FRONTIER, DOME_LOBBY, 11, 16, tag), where()) then return end
  awaitControl()
  giveItem(ITEM_ESCAPE_ROPE, 1)
  giveItem(ITEM_HUB_PASS, 1)
  awaitControl()
  local ropes = ropeCount()
  F.check(tag .. ": an Escape Rope in the bag", ropes == 1, "ropes=" .. ropes)

  useFirstItem(tag .. "_rope")
  F.check(tag .. ": the Escape Rope leaves nobody out of the lobby", mapIs(FRONTIER, DOME_LOBBY), where())
  F.check(tag .. ": the refused Escape Rope is still in the bag", ropeCount() == ropes,
    string.format("%d -> %d", ropes, ropeCount()))
  F.check(tag .. ": control returns after the Escape Rope", awaitControl(), where())

  fieldMove(ROW_TELEPORT, tag .. "_teleport")
  F.check(tag .. ": Teleport leaves nobody out of the lobby", mapIs(FRONTIER, DOME_LOBBY), where())
  F.check(tag .. ": control returns after Teleport", awaitControl(), where())

  -- Nothing is running here, so the one item that is allowed to leave may leave.
  local confirmed = hubPass(tag, true)
  F.check(tag .. ": the HUB PASS offers the trip when no challenge is open", confirmed)
  F.check(tag .. ": the HUB PASS lands on the hub", mapIs(HUB, 0), where())
  F.check(tag .. ": control returns on the hub", awaitControl(2000), where())
  F.check(tag .. ": no crash screen in the lobby case", not F.crashScreen())
end

local function menu(want, tag)
  for _ = 1, 80 do
    if F.taskLive(S.Task_HandleYesNoInput) or F.taskLive(S.Task_HandleMultichoiceInput)
      or F.taskLive(S.Task_CallYesOrNoCallback) then
      F.idle(12)
      for _ = 1, 10 do
        local c = F.mcur()
        if c == want then F.press("A", 2); F.idle(40); return true end
        F.press(c > want and "Up" or "Down", 2); F.idle(12)
      end
      return false
    end
    F.press("A", 2); F.idle(25)
  end
  F.L("  menu " .. tag .. ": never opened")
  return false
end

-- A choose-half party screen: A opens the mon's window, A again is ENTER, and START is the
-- confirm once enough are in. The Frontier asks for three at the counter and the Dome asks
-- for two again before each round, so the count is the caller's.
local function pickFrom(n)
  F.idle(60)
  for i = 1, n do
    F.press("A", 2); F.idle(30)
    F.press("A", 2); F.idle(40)
    if i < n then F.press("Down", 2); F.idle(20) end
  end
  F.press("Start", 2); F.idle(40)
  for _ = 1, 8 do
    if not inPartyMenu() then break end
    F.press("A", 2); F.idle(60)
  end
  return not inPartyMenu()
end

local function pickThree()
  for _ = 1, 300 do
    if inPartyMenu() then break end
    F.press("A", 2); F.idle(20)
  end
  if not inPartyMenu() then return false end
  return pickFrom(3)
end

local function pyramidCase()
  local tag = "pyramid"
  F.L("== " .. tag)
  -- Warp 0 of the lobby, the door a player walks in through.
  if not F.check(tag .. ": in the Pyramid lobby",
      F.warpTo(0, 2, 6, 0, 2, 5, 0, 0, 0, FRONTIER, PYRAMID_LOBBY, tag), where()) then return end
  awaitControl()
  -- Carried in from outside, the way a player arrives with one.
  giveItem(ITEM_ESCAPE_ROPE, 1)
  giveItem(ITEM_HUB_PASS, 1)
  awaitControl()
  local carried = ropeCount()
  F.check(tag .. ": an Escape Rope carried into the lobby", carried >= 1, "ropes=" .. carried)
  if not F.check(tag .. ": walked to the Pyramid attendant",
      F.route({ { 7, 14 }, { 7, 13 } }, tag .. "_walk")) then return end
  F.face("Up")
  F.press("A", 2); F.idle(40)
  local took = menu(0, "take_challenge") and menu(0, "level_50")
  if not F.check(tag .. ": took the Lv. 50 Pyramid challenge", took) then return end
  if not F.check(tag .. ": chose three Pokemon", pickThree()) then return end
  F.check(tag .. ": agreed to save before the challenge", menu(0, "save_before"))

  local arrived = false
  for i = 1, 8000 do
    if mapIs(FRONTIER, PYRAMID_FLOOR) and i % 60 == 0 and F.ow() and F.r8(S.sLockFieldControls) == 0 then
      F.idle(60); arrived = true; break
    end
    if i % 40 == 1 then F.press("A", 2) else F.idle(1) end
  end
  if not F.check(tag .. ": reached the first Pyramid floor in control", arrived, where()) then return end
  local party0 = F.r8(S.gPartiesCount)
  -- A Pyramid run clears challengeStatus once the floor is loaded (battle_pyramid.c), so what
  -- refuses the HUB PASS here is CurrentBattlePyramidLocation, not the status. Standing on the
  -- floor at all is the proof a challenge is running.
  local status0 = status()
  F.L(string.format("  %s: on the floor with challengeStatus=%d", tag, status0))
  F.check(tag .. ": the challenge carries three Pokemon", party0 == 3, "n=" .. party0)

  -- The challenge hands the player the pyramid bag, so BAG on the Start menu opens that one and
  -- the Escape Rope they walked in with is not on any shelf they can reach.
  local bagCb = useFirstItem(tag .. "_bag")
  F.check(tag .. ": BAG opens the pyramid bag, not the player's",
    bagCb == (S.CB2_PyramidBag & ~1), string.format("cb2=%08X", bagCb or 0))
  F.check(tag .. ": the pyramid bag leaves nobody out of the Pyramid", mapIs(FRONTIER, PYRAMID_FLOOR), where())
  F.check(tag .. ": the carried Escape Rope is untouched", ropeCount() == carried,
    string.format("%d -> %d", carried, ropeCount()))

  fieldMove(ROW_TELEPORT, tag .. "_teleport")
  F.check(tag .. ": Teleport leaves nobody out of the Pyramid", mapIs(FRONTIER, PYRAMID_FLOOR), where())

  local confirmed = hubPass(tag, false)
  F.check(tag .. ": the HUB PASS refuses inside a challenge", not confirmed)
  F.check(tag .. ": the HUB PASS leaves nobody out of the Pyramid", mapIs(FRONTIER, PYRAMID_FLOOR), where())

  F.check(tag .. ": the challenge is still open", status() == status0,
    string.format("%d -> %d", status0, status()))
  F.check(tag .. ": the challenge still carries three Pokemon", F.r8(S.gPartiesCount) == party0,
    "n=" .. F.r8(S.gPartiesCount))
  F.check(tag .. ": control returns on the floor", awaitControl(), where())
  F.check(tag .. ": no crash screen in the Pyramid case", not F.crashScreen())
  F.shot(tag .. "_still_inside")
end


-- Losing is the other way out, and the only involuntary one. A fainted party inside a facility
-- must NOT white out: the facility takes the player back to its own lobby, hands the real team
-- back healed and clears the challenge. A whiteout here would move them to the Pokemon Center
-- with the borrowed three still in the party. No suite had ever lost a Frontier challenge.
local function lostCase()
  local tag = "lost"
  F.L("== " .. tag)
  -- Three Lv. 5 Splash-only Pokemon against the Dome's Lv. 50 field: the loss is the game's
  -- own, with no outcome written and no HP touched. Teleport is no good here, because its
  -- modern behaviour switches the user out instead of letting it be knocked out.
  clearParty()
  for i = 1, 3 do createMon(SPECIES[i], 5, MOVE_SPLASH) end
  F.check(tag .. ": three Lv. 5 Pokemon for the run", F.r8(S.gPartiesCount) == 3,
    "n=" .. F.r8(S.gPartiesCount))
  if not F.check(tag .. ": in the Battle Dome lobby",
      F.warpTo(0, 2, 6, 0, 1, 8, 0, 0, 0, FRONTIER, DOME_LOBBY, tag), where()) then return end
  awaitControl()
  if not F.check(tag .. ": walked to the Dome attendant",
      F.route({ { 11, 12 }, { 5, 12 }, { 5, 11 } }, tag .. "_walk")) then return end
  F.face("Up")
  F.press("A", 2); F.idle(40)
  local took = menu(0, "lost_challenge") and menu(0, "lost_level")
  if not F.check(tag .. ": took the Lv. 50 Dome challenge", took) then return end
  if not F.check(tag .. ": chose three Pokemon", pickThree()) then return end
  F.check(tag .. ": agreed to save before the challenge", menu(0, "lost_save"))

  -- Into the first round, then lose it. The Dome's own menu between rounds is
  -- Opponent, Tourney tree, Ready, so READY is the row that starts the battle.
  local DOME_ROW_READY = 2
  local fought, back = false, false
  for i = 1, 4000 do
    if F.reportCrash(tag) then return end
    if not F.ow() then
      if F.cb2() == (S.BattleMainCB2 & ~1) then
        if not fought then
          -- One hit each is all the three can take, so the Dome's own Pokemon knock the team
          -- out in a turn or two. The loss itself is the game's: nothing writes the outcome.
          fought = true
          for slot = 0, PARTY_SIZE - 1 do
            local a = S.gParties + slot * S.Pokemon.size
            if F.r16(a + S.Pokemon.maxHP) ~= 0 then F.w16(a + S.Pokemon.hp, 1) end
          end
        end
        -- A press needs the button released again, or the battle never sees a new one.
        F.press("A", 2); F.idle(8)
      elseif inPartyMenu() then
        if fought then
          -- The party screen after a faint asks who comes in next. Only the one still in
          -- reserve can come, and the rows that cannot offer SUMMARY instead, so walk the
          -- cursor a different distance each time until a row sends a Pokemon out.
          for _ = 0, i % 3 do F.press("Down", 2); F.idle(12) end
          F.press("A", 2); F.idle(25); F.press("A", 2); F.idle(25)
        else
          -- The Dome asks again which two of the three fight this round.
          pickFrom(2)
        end
      else
        -- Anything else in the way, a summary screen included, backs out with B.
        if i % 4 == 0 then F.press("B", 2) else F.press("A", 2) end
        F.idle(8)
      end
    elseif fought and mapIs(FRONTIER, DOME_LOBBY) and hasControl() then
      back = true; break
    elseif not fought and F.taskLive(S.Task_HandleMultichoiceInput) then
      F.idle(20)
      for _ = 1, 10 do
        local c = F.mcur()
        if c == DOME_ROW_READY then F.press("A", 2); F.idle(40); break end
        F.press(c > DOME_ROW_READY and "Up" or "Down", 2); F.idle(12)
      end
    elseif i % 3 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.check(tag .. ": a challenge battle was fought", fought)
  -- The attendant still has the closing lines to say, and the real team comes back with them.
  for _ = 1, 400 do
    if status() == 0 and hasControl() and F.r8(S.gPartiesCount) == 3 then break end
    F.press("A", 2); F.idle(12)
  end
  F.shot(tag .. "_after_loss")
  F.check(tag .. ": the loss ends in the Dome lobby, not a whiteout",
    back and mapIs(FRONTIER, DOME_LOBBY), where())
  F.check(tag .. ": it is not the Pokemon Center", not mapIs(FRONTIER, POKECENTER), where())
  if not back then return end

  F.check(tag .. ": the whole team is back", F.r8(S.gPartiesCount) == 3,
    "n=" .. F.r8(S.gPartiesCount))
  local hurt = 0
  for slot = 0, F.r8(S.gPartiesCount) - 1 do
    local a = S.gParties + slot * S.Pokemon.size
    if F.r16(a + S.Pokemon.maxHP) ~= 0 and F.r16(a + S.Pokemon.hp) ~= F.r16(a + S.Pokemon.maxHP) then
      hurt = hurt + 1
    end
  end
  F.check(tag .. ": the team is healed after the loss", hurt == 0, "hurt=" .. hurt)
  F.check(tag .. ": the challenge is closed", status() == 0, "challengeStatus=" .. status())
  F.check(tag .. ": the field is walkable in the lobby", F.ensureFree())
  F.check(tag .. ": no crash screen in the lost case", not F.crashScreen())
end

F.run(function()
  if not F.check("boots to the hub", F.boot(HUB)) then F.finish(); return end
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
  setFlag(FLAG_SYS_POKEMON_GET)   -- the Start menu hides PARTY without it
  for _, sp in ipairs(SPECIES) do createMon(sp, 50, MOVE_TELEPORT) end
  awaitControl()
  F.check("six Pokemon in the party", F.r8(S.gPartiesCount) == 6, "n=" .. F.r8(S.gPartiesCount))

  if not ONLY or ("lobby"):find(ONLY, 1, true) then lobbyCase() end
  if not ONLY or ("lost"):find(ONLY, 1, true) then
    lostCase()
    -- The lost case fights with its own small team, so put the walking party back.
    clearParty()
    for _, sp in ipairs(SPECIES) do createMon(sp, 50, MOVE_TELEPORT) end
  end
  -- Last: it is the one case that leaves a challenge open behind it.
  if not ONLY or ("pyramid"):find(ONLY, 1, true) then pyramidCase() end

  F.check("no crash screen", not F.crashScreen())
  F.L("frames " .. emu.framecount())
  F.finish()
end)
