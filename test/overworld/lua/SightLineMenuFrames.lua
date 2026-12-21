-- A button pressed on the very frames a scene takes the player. The player steps into a trainer's
-- sight line (Hoenn, Kanto, Johto) or onto a story trigger (Route 22's rival, Route 32's guide) while
-- START, SELECT with the HUB PASS registered, R or A goes down on every third frame of the step.
-- Whichever wins the frame, the menu must close, the scene must still run once the player is free, the
-- player must stay on the map, and no crash screen may show. Every try starts from one savestate.
-- Setup: a debug team, a script warp next to the line and the trigger's story var. The step, the
-- button and everything after it are real input. PW_SLF_ONLY=<name> runs one place.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "SightLineMenuFrames")
local W = require("livewalk").new(S, F, 24)
local ONLY = os.getenv("PW_SLF_ONLY") or ""
local HUB, HUB_PASS = { g = 100, m = 0 }, 893
local BATTLE_TYPE_TRAINER = 1 << 3
local CONTEXT_RUNNING = 0
local STATE = F.out .. "SightLineMenuFrames_base.ss"

local PLACES = {
  { name = "calvin", map = { g = 0, m = 17 }, x = 32, y = 17, dir = "Right", fight = true },
  { name = "ben", map = { g = 37, m = 21 }, x = 16, y = 6, dir = "Right", fight = true },
  { name = "mikey", map = { g = 75, m = 3 }, x = 22, y = 24, dir = "Right", fight = true },
  { name = "route22", map = { g = 37, m = 41 }, x = 34, y = 5, dir = "Left", fight = true, var = 0xA02D, value = 1 },
  { name = "route32", map = { g = 75, m = 5 }, x = 28, y = 9, dir = "Down", var = 0xA085, value = 1 },
}
local KEYS = { "Start", "Select", "R", "A" }

local function varAddr(id)
  if id >= 0xA000 then return F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2 end
  return F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2
end
local function inTrainerBattle()
  return F.cb2() == (S.BattleMainCB2 & ~1) and F.r32(S.gBattleTypeFlags) & BATTLE_TYPE_TRAINER ~= 0
end

-- Step toward the line with `key` down from frame `at`, then let go and see what the game does.
-- Returns whether the scene ran, whether a menu or prompt opened first, and where it ended.
local function try(p, key, at)
  client.loadstate(STATE); F.idle(2)
  F.w32(S.gBattleTypeFlags, 0)
  for f = 0, 24 do
    local pad = {}
    if f < 17 then pad[p.dir] = true end
    if key and (f == at or f == at + 1) then pad[key] = true end
    joypad.set(pad); emu.frameadvance()
  end
  joypad.set({})
  local ran, left = false, false
  for i = 1, 900 do
    if F.reportCrash(p.name .. "_" .. tostring(key) .. at) then return false, false, "crash" end
    if not W.mapIs(p.map) and F.ow() then left = true; break end
    if inTrainerBattle() then ran = true; break end
    if not p.fight and F.ow() and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_RUNNING then ran = true end
    if ran and W.hasControl() then break end
    -- A menu that won before the step left the player short of the line: take the step now.
    local x, y = F.pos()
    if not ran and x == p.x and y == p.y and W.hasControl() then W.stepOne(p.dir) end
    -- B closes any menu or the HUB PASS prompt and pages the scene's text.
    if i % 5 == 0 then F.press("B", 2) else F.idle(4) end
  end
  if not p.fight and ran then ran = W.awaitControl(1500) and W.mapIs(p.map) end
  return ran, left, W.where()
end

F.run(function()
  if F.check("boot", F.boot(HUB.g), W.where()) then
    W.createMon(130, 40, { 57, 33, 0, 0 })
    W.addItem(HUB_PASS, 1)
    for _, p in ipairs(PLACES) do
      if ONLY == "" or ONLY == p.name then
        if p.var then F.w16(varAddr(p.var), p.value) end
        local ready = W.warpScript(p.map, p.x, p.y)
        if p.var then F.w16(varAddr(p.var), p.value) end
        F.w16(F.sb1() + S.SaveBlock1.registeredItem, HUB_PASS)
        F.check(p.name .. ": next to the line, free", ready and W.hasControl(), W.where())
        F.idle(30)
        client.savestate(STATE)
        local ran = try(p, nil, 0)
        F.shot(p.name .. "_plain")
        F.check(p.name .. ": the scene runs with no button pressed", ran, W.where())
        for _, key in ipairs(KEYS) do
          local bad, n = {}, 0
          for at = 0, 21, 3 do
            local ok, left, pos = try(p, key, at)
            n = n + 1
            if not ok or left then bad[#bad + 1] = at .. "@" .. pos; F.shot(p.name .. "_" .. key .. at) end
          end
          F.check(string.format("%s: %s on any of %d frames still leaves the scene to run", p.name, key, n), #bad == 0, table.concat(bad, " "))
        end
        client.loadstate(STATE); F.idle(4)
      end
    end
  end
  os.remove(STATE)
  F.finish()
end)
