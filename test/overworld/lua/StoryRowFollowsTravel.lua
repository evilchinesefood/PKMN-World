-- Story opens on the campaign the player is in, and keeps each campaign's next step, across real
-- regional travel and the Hub Pass. Johto is left mid-objective: Whitney is beaten but has not yet
-- handed over her badge (stage johto.whitney-badge). The player crosses the Johto gate with the real
-- attendant, opens Story in Johto, uses the real Hub Pass back to World Transit, opens Story there,
-- crosses the Hoenn gate, opens Story in Hoenn, and uses the Hub Pass again.
-- Then a Kanto errand done after the Champion: with Kanto's League won and Celio waiting for the
-- Ruby (stage kanto.deliver_ruby plus the Champion flag), the Ruby is handed to Celio by real input.
-- Oracles: each time Story opens, its first selected row is the campaign whose gate was crossed last
-- (Johto, Johto, Hoenn, Hoenn), and Johto's row still names Whitney's badge; after the Champion the
-- Kanto row reads "Main story complete" with the Ruby errand on its optional page, and after Celio
-- takes the Ruby the optional page moves on to Icefall Cave. Control returns after every step.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/StoryRowFollowsTravel.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. here .. "../story-progress/?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "StoryRowFollowsTravel")
local STAGES = require("stages")

local HUB = { 100, 0 }
local ONE_ISLAND_CENTER = { 64, 0 }
local JOHTO_ATTENDANT, HOENN_ATTENDANT = 16, 21
local ITEM_HUB_RETURN = 893
local FLAG_KANTO_CHAMPION = 0xA48
local USM_ICO_QUESTS = 6
local OP_END, OP_SETVAR, OP_SETFLAG, OP_ADDITEM = 0x02, 0x16, 0x29, 0x44
local STATUS_COMPLETE = 2

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function mapIs(m) return F.grp() == m[1] and F.mapn() == m[2] end
local function scriptMenuActive()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    local fn = F.r32(a + S.Task.func) & 0xFFFFFFFE
    if F.r8(a + S.Task.isActive) ~= 0 and (fn == S.Task_HandleYesNoInput or fn == S.Task_HandleMultichoiceInput
      or fn == S.Task_CallYesOrNoCallback) then return true end
  end
  return false
end
local function hasControl() return F.ow() and not scriptMenuActive() and F.r8(S.sLockFieldControls) == 0 end
local function settle(tag)
  local held = 0
  for _ = 1, 400 do
    if F.reportCrash(tag) then return false end
    if hasControl() then held = held + 1 else held = 0 end
    if held >= 20 then return true end
    F.press("B", 2); F.idle(8)
  end
  return false
end
local function menu(want, tag)
  for _ = 1, 65 do
    if F.reportCrash(tag) then return false end
    if scriptMenuActive() then
      F.idle(12)
      for _ = 1, 10 do
        local c = F.mcur()
        if c == want then
          for _ = 1, 4 do
            F.press("A", 2)
            for _ = 1, 30 do
              if not scriptMenuActive() then F.idle(30); return true end
              F.idle(1)
            end
          end
          return false
        end
        F.press(c > want and "Up" or "Down", 2); F.idle(12)
      end
      return false
    end
    F.press("A", 2); F.idle(25)
  end
  return false
end
-- Wait for the field on a map the predicate accepts, paging any arrival text with A.
local function awaitField(pred, tag)
  for _ = 1, 400 do
    if F.ow() and pred() then F.idle(100); return settle(tag) end
    if F.reportCrash(tag) then return false end
    F.press("A", 2); F.idle(14)
  end
  return false
end

-- Run a byte script on the global context and wait for its end (StoryTrackerScreens.lua).
local function runScript(bytes)
  local buf = S.gStringVar4
  for i, v in ipairs(bytes) do F.w8(buf + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 120 do
    F.idle(1)
    if F.r8(S.sGlobalScriptContextStatus) == 2 then return true end
  end
  return false
end
local function u16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = v >> 8 end
local function cmd(t, op, ...) t[#t + 1] = op; for _, v in ipairs({ ... }) do u16(t, v) end end
-- Add a stage's flags, vars and items through the game's own commands (nothing is cleared).
local function addStage(id, extraFlags)
  for _, st in ipairs(STAGES) do
    if st.id == id then
      local t = {}
      for _, f in ipairs(st.flags) do cmd(t, OP_SETFLAG, f) end
      for _, f in ipairs(extraFlags or {}) do cmd(t, OP_SETFLAG, f) end
      for _, kv in ipairs(st.vars) do cmd(t, OP_SETVAR, kv[1], kv[2]) end
      for _, i in ipairs(st.items) do if F.itemCount(i) == 0 then cmd(t, OP_ADDITEM, i, 1) end end
      t[#t + 1] = OP_END
      return runScript(t)
    end
  end
  return false
end

local function ascii(p)
  local t = {}
  for i = 0, 63 do local c = F.r8(p + i); if c == 0 then break end; t[#t + 1] = string.char(c) end
  return table.concat(t)
end
local function shownId(row, optional)
  local objective = F.r32(S.sStoryProgress + row * 16 + (optional and 4 or 0))
  return objective == 0 and "none" or ascii(F.r32(objective))
end
local function inStory() return (F.cb2() & ~1) == (S.CB2_Story & ~1) end
-- Open Story by real input and read what it shows, then close it back to the field.
local function readStory(tag)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_QUESTS) then F.press("B", 2); F.idle(60); return nil end
  F.press("A", 2)
  for _ = 1, 200 do if inStory() then break end; F.idle(1) end
  F.idle(80)
  if not inStory() then return nil end
  local seen = {
    row = F.r8(S.sStoryRegion),
    kanto = shownId(0), johto = shownId(1), hoenn = shownId(2),
    kantoOptional = shownId(0, true), kantoStatus = F.r32(S.sStoryProgress + 8),
  }
  F.shot(tag .. "_story")
  if seen.kantoOptional ~= "none" then
    -- A debug warp does not cross a gate, so the row may start elsewhere: go to Kanto.
    for _ = 1, (0 - seen.row) % 3 do F.press("Down", 2); F.idle(30) end
    F.press("A", 2); F.idle(40)
    for _ = 1, 3 do F.press("Right", 2); F.idle(30) end
    F.shot(tag .. "_optional")
  end
  for _ = 1, 3 do F.press("B", 2); F.idle(50) end
  for _ = 1, 60 do if F.ow() and not inStory() then break end; F.idle(5) end
  F.L(string.format("  STORY %s row=%d kanto=%s(%s, status %d) johto=%s hoenn=%s", tag, seen.row, seen.kanto,
    seen.kantoOptional, seen.kantoStatus, seen.johto, seen.hoenn))
  seen.back = settle(tag .. "_close")
  return seen
end
local function checkRow(tag, row, name)
  local seen = readStory(tag)
  if not F.check(tag .. ": Story opens", seen ~= nil) then return end
  F.check(string.format("%s: Story starts on %s", tag, name), seen.row == row, "row=" .. seen.row)
  F.check(tag .. ": Johto still waits on Whitney's badge", seen.johto == "johto.whitney-badge", seen.johto)
  F.check(tag .. ": back on the field", seen.back, where())
end

local function gate(x, tag)
  local ok = F.route({ { 16, 4 }, { x, 4 }, { x, 3 } }, tag .. "_walk")
  if ok then
    F.face("Up"); F.press("A", 3); F.idle(60)
    ok = menu(1, tag .. "_team") and menu(1, tag .. "_arrival") and menu(0, tag .. "_confirm")
  end
  return ok and awaitField(function() return F.grp() ~= HUB[1] end, tag)
end
local function hubPass(tag)
  for _ = 1, 3 do
    settle(tag)
    F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_HUB_RETURN)
    F.press("Select", 2); F.idle(90)
    if menu(0, tag .. "_confirm") then return awaitField(function() return mapIs(HUB) end, tag) end
  end
  return false
end

F.run(function()
  if not F.check("boots to the hub", F.boot(HUB[1])) then F.finish(); return end
  -- As AzaleaGsBallExit.lua: the hub is open and a debug party is given for the gates.
  if not addStage("johto.whitney-badge", { 0xDCF, 0x51, 0xA4B, 0x94F, 0x95F }) then
    F.check("setup: state script ran", false); F.finish(); return
  end
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  F.dbg(); F.idle(40); F.sel(2); F.idle(40)
  for _ = 1, 9 do F.press("Down", 3); F.idle(16) end
  F.press("A", 3); F.idle(180)
  settle("party")

  F.check("the Johto gate takes the player into Johto", gate(JOHTO_ATTENDANT, "johto_gate"), where())
  F.check("the first trip gave a Hub Pass", F.keyItemSlot(ITEM_HUB_RETURN) >= 0)
  checkRow("in_johto", 1, "Johto")
  F.check("the Hub Pass returns to World Transit", hubPass("pass_johto"), where())
  checkRow("hub_after_johto", 1, "Johto")
  F.check("the Hoenn gate takes the player into Hoenn", gate(HOENN_ATTENDANT, "hoenn_gate"), where())
  checkRow("in_hoenn", 2, "Hoenn")
  F.check("the Hub Pass returns to World Transit again", hubPass("pass_hoenn"), where())
  checkRow("hub_after_hoenn", 2, "Hoenn")

  -- Celio's Ruby after Kanto's Champion.
  if not addStage("kanto.deliver_ruby", { FLAG_KANTO_CHAMPION }) then
    F.check("setup: Kanto state script ran", false); F.finish(); return
  end
  local before = readStory("champion_before")
  F.check("after the Champion Story says the main story is complete and offers the Ruby errand",
    before ~= nil and before.kanto == "kanto.champion" and before.kantoStatus == STATUS_COMPLETE
    and before.kantoOptional == "kanto.deliver_ruby", before and (before.kanto .. " " .. before.kantoOptional) or "no Story")
  local d = { 0, 6, 4, 0, 0, 0 }
  local ok = F.warpTo(d[1], d[2], d[3], d[4], d[5], d[6], 0, 0, 0, ONE_ISLAND_CENTER[1], ONE_ISLAND_CENTER[2], "celio")
    and settle("celio_arrive") and F.route({ { 15, 8 }, { 15, 7 } }, "celio_walk")
  if ok then
    F.face("Up"); F.press("A", 3)
    for _ = 1, 200 do
      if F.itemCount(756) == 0 and hasControl() then break end
      if scriptMenuActive() then F.press("A", 2); F.idle(30) else F.press("B", 2); F.idle(20) end
    end
    ok = settle("celio_done")
  end
  F.shot("celio_after")
  F.check("Celio takes the Ruby by real input", ok and F.itemCount(756) == 0, where())
  local after = readStory("champion_after")
  F.check("the optional page moves on to Icefall Cave and the main story stays complete",
    after ~= nil and after.kanto == "kanto.champion" and after.kantoStatus == STATUS_COMPLETE
    and after.kantoOptional == "kanto.icefall", after and (after.kanto .. " " .. after.kantoOptional) or "no Story")
  F.finish()
end)
