-- Every tracked save of a supported older format, continued, walked, saved and continued again.
--
-- Each fixture in SAVES is a real cart from an earlier build (format 14, 15 or 16). It is swapped in,
-- the main menu must offer CONTINUE with a clean status, and every field of the four save blocks is
-- compared by name between the cart's bytes and the game after CONTINUE: a field that moves must be
-- one the game migrates or refreshes (MOVES). The player then takes a step with the D-pad where a
-- side is open and saves from the Start menu, and the next CONTINUE must bring every field back.
-- An image each of formats 13 and 3 must be refused, with no CONTINUE row.
--
-- PW_OSS_ONLY=<text> runs matching fixtures; PW_OSS_REFUSE=<path>,<path> adds saves that must be
-- refused. Run via
-- test/overworld/mgba-run.sh test/overworld/lua/OldSaveSweep.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "OldSaveSweep")
local SF = require("save_fields").new(S, F)

local ONLY = os.getenv("PW_OSS_ONLY")
local OUT = os.getenv("PW_OUT") or "./"
local USM_ICO_SAVE, SENTINEL, CONTEXT_SHUTDOWN = 7, 0xFFFF, 2
local OK, TOO_OLD, HAS_NO_SAVED_GAME, HAS_SAVED_GAME = 1, 1, 0, 1
local SAVES = {
  "v14", "v14_cozmos_house", "v14_game_corner", "v14_kirk_kept", "v14_kirk_kept_pc", "v14_kirk_returned",
  "v14_mirage_tower_fossils", "v14_vermilion_door", "v14_vermilion_office", "v14_vermilion_surf",
  "v14_wall_gamecorner_18_10", "v14_wall_gamecorner_18_11", "v14_wall_gamecorner_19_10",
  "v14_wall_gamecorner_19_11", "v14_wall_hoenn_safari_south", "v14_wall_johto_route23",
  "v14_wall_johto_safari_mid", "v14_wall_two_island", "pichu_pre986_forest",
  "pichu_4354136b20_stage0", "pichu_4354136b20_stage1", "pichu_4354136b20_stage2",
  "pichu_window_HHC", "pichu_window_HH_forest", "pichu_window_HH_moon", "v15_metloc_special_area",
  "v15_p14_hoenn_feebas", "v15_p14_johto_fly", "v15_p14_kanto_dex", "v15_p19_route5_pocket",
  "v15_p21_ecruteak_pocket", "nicknames_off_master", "nicknames_on_master", "v16_bag_sorted_master",
}
local REFUSED = { "v13", "palace_legacy_record", "v3" }
for p in (os.getenv("PW_OSS_REFUSE") or ""):gmatch("[^,]+") do REFUSED[#REFUSED + 1] = p end
-- What CONTINUE changes in an older save. Every one: the format stamp, and the object templates, whose
-- script pointers are this ROM's. Then by fixture: the ribbon titles MigrateV14RibbonTitles clears
-- (v14), a player stood on a tile that has since become a wall or water (positions), Kirk's Shuckie
-- and the Pichu event's state moved to today's scripts, and temporary flags and vars.
local MOVES = { ["object templates"] = true, ["save version"] = true }
local GAMECORNER, KIRK, PICHU = { position = true }, { flags = true, vars = true, ["region vars"] = true }, { vars = true, ["region vars"] = true }
local ALSO = {
  v14 = { party = true, ["box 7"] = true }, v14_cozmos_house = { flags = true }, v14_vermilion_surf = { position = true },
  v14_kirk_kept = KIRK, v14_kirk_kept_pc = KIRK, v14_kirk_returned = { vars = true },
  v14_wall_gamecorner_18_10 = GAMECORNER, v14_wall_gamecorner_18_11 = GAMECORNER,
  v14_wall_gamecorner_19_10 = GAMECORNER, v14_wall_gamecorner_19_11 = GAMECORNER,
  pichu_window_HH_forest = PICHU, pichu_window_HH_moon = PICHU,
}

local function readFile(p) local f = assert(io.open(p, "rb")); local s = f:read("a"); f:close(); return s end
local function load(name)
  local img = readFile(name:find("/") and name or here .. "fixtures/" .. name .. ".srm")
  local p = OUT .. name:gsub(".*/", "") .. ".sav"
  local f = assert(io.open(p, "wb")); f:write(img); f:close()
  return client.loadsave(p), img
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function awaitControl(budget)
  for i = 1, budget or 1200 do
    if hasControl() then return true end
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end
local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  if not awaitControl(300) then return "nocontrol" end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      local snap = SF.ram()
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == OK and "done" or "failed", snap
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end
local function menuTask()
  for i = 0, S.Task.count - 1 do
    local t = S.gTasks + i * S.Task.stride
    if F.r8(t + S.Task.isActive) ~= 0 and (F.r32(t + S.Task.func) & ~1) == (S.Task_HandleMainMenuInput & ~1) then return t end
  end
end
local function toMenu()
  client.reboot_core()
  for frame = 1, 9000 do
    local t = menuTask()
    if t then joypad.set({}); F.idle(20); return F.r16(t + S.Task.data) end
    joypad.set(frame % 18 < 2 and { A = true } or {})
    emu.frameadvance()
  end
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

F.run(function()
  for _, name in ipairs(SAVES) do
    if not ONLY or name:find(ONLY, 1, true) then
      local swapped, img = load(name)
      F.check(name .. ": the cart swaps in", swapped ~= false)
      local file = SF.image(img)
      local menu = toMenu()
      F.check(name .. ": a clean CONTINUE", menu ~= nil and menu >= HAS_SAVED_GAME and F.r16(S.gSaveFileStatus) == OK
        and F.r8(S.gSaveVersionRefusal) == 0 and F.r8(S.gRegionSaveCorrupt) == 0,
        string.format("format=%d menu=%s status=%d region=%d", file["save version"]:byte(), tostring(menu), F.r16(S.gSaveFileStatus), F.r8(S.gRegionSaveCorrupt)))
      if not F.check(name .. ": CONTINUE reaches a field with control", F.boot(nil, true) and awaitControl() and not F.crashScreen()) then
        F.shot(name .. "_stuck"); break
      end
      local now, moved = SF.ram(), {}
      for _, f in ipairs(SF.ORDER) do
        if not SF.LIVE[f] then
          local d = SF.diff(file, now, f, SF.ON_CONTINUE[f])
          if d ~= "" then
            F.L("    " .. name .. " " .. f .. ": " .. d)
            if not MOVES[f] and not (ALSO[name] and ALSO[name][f]) then moved[#moved + 1] = f end
          end
        end
      end
      F.check(name .. ": only migrated fields move on CONTINUE", #moved == 0, table.concat(moved, ", "))
      local from = where()
      local stepped = F.step("Down") or F.step("Up") or F.step("Left") or F.step("Right")
      F.check(name .. ": the player can take a step", stepped, from)
      if not awaitControl() then F.L("  no control after the step"); F.shot(name .. "_after_step") end
      local st, saved = driveSave()
      if F.check(name .. ": saves", st == "done", st) then
        local at = where()
        client.reboot_core()
        if F.check(name .. ": the new save CONTINUEs", F.boot(nil, true) and awaitControl() and not F.crashScreen()) then
          local again, bad = SF.ram(), {}
          for _, f in ipairs(SF.ORDER) do
            local d = SF.LIVE[f] and "" or SF.diff(saved, again, f, SF.ON_CONTINUE[f])
            if d ~= "" then bad[#bad + 1] = f .. " " .. d end
          end
          F.check(name .. ": every field comes back", #bad == 0, table.concat(bad, "; "))
          F.check(name .. ": on the saved tile, in the current format", where() == at
            and again["save version"]:byte() == S.SAVE_FORMAT_VERSION, where() .. " want " .. at)
        end
      end
    end
  end
  for _, name in ipairs(REFUSED) do
    if not ONLY or name:find(ONLY, 1, true) then
      load(name)
      local menu = toMenu()
      F.check(name .. ": refused as too old, with no CONTINUE", menu == HAS_NO_SAVED_GAME and F.r8(S.gSaveVersionRefusal) == TOO_OLD,
        string.format("menu=%s refusal=%d", tostring(menu), F.r8(S.gSaveVersionRefusal)))
    end
  end
  F.finish()
end)
