-- FireRed's controls guide draws its bars with the palette its own screen asked for.
--
-- HofPCTopBar_AddWindow has three callers and pass 16 (#1116) changed which palette it loads from
-- the region of the map underfoot to a flag the caller passes. HofPcTopBarPalette.lua plays two of
-- the three, Emerald's Hall of Fame PC and FireRed's. The third is the controls guide at the start
-- of a new game (src/oak_speech.c, Task_NewGameScene case 7), which asks for hof_pc_topbar.pal and
-- then recolors four of its entries to blue, because FRLG's guide bars are blue and that palette
-- is Emerald's green.
--
-- The bar tiles are 0xD00F, 0xD002 and 0xD00E of graphics/oak_speech/bg_tiles.png, which between
-- them ink palette indices 12, 13, 14 and 15. Index 15 is hof_pc_topbar's green and is one of the
-- four the recolor fixes; 12, 13 and 14 are already blue in the palette file and the recolor never
-- touches them. So the check is the whole set the bars can draw with: the four recolored entries
-- hold their intended blue, and 12, 13 and 14 still hold hof_pc_topbar's own values. A recolor that
-- missed an index the tiles use would leave a green band across the top of a new game.
--
-- No input drives the guide beyond reaching it: the suite boots and waits for CB2_NewGameScene,
-- which is the guide's own main callback, then reads BG palette slot 13 out of palette RAM and
-- takes the screenshot a person reads.
--
-- PW_TAMPER=1 writes hof_pc_topbar's green into index 14 just before the read, as the control that
-- the check can fail: with it the suite reports the green index and FAILs.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/ControlsGuideTopBarPalette.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "ControlsGuideTopBarPalette")

local PLTT_BG = 0x05000000
local BAR_SLOT = 13
local function rgb(r, g, b) return r | (g << 5) | (b << 10) end

-- graphics/interface/hof_pc_topbar.pal, the entries the bar tiles ink, as gbagfx converts them.
local HOF_BAR = {
  [12] = rgb(49 >> 3, 164 >> 3, 238 >> 3),
  [13] = rgb(0 >> 3, 90 >> 3, 131 >> 3),
  [14] = rgb(24 >> 3, 98 >> 3, 197 >> 3),
}
local HOF_GREEN = rgb(0 >> 3, 139 >> 3, 90 >> 3)   -- the palette's own index 15

-- src/oak_speech.c Task_NewGameScene case 7, the four entries it recolors to FRLG blue.
local RECOLOR = {
  [0] = rgb(14, 21, 28),
  [6] = rgb(4, 12, 25),
  [7] = rgb(18, 25, 30),
  [15] = rgb(0, 11, 20),
}

local function entry(i) return F.r16(PLTT_BG + BAR_SLOT * 32 + i * 2) end
local function dump()
  local out = {}
  for i = 0, 15 do out[#out + 1] = string.format("%d=%04X", i, entry(i)) end
  return table.concat(out, " ")
end

F.run(function()
  client.speedmode(F.speed)
  -- The copyright screen, the title and NEW GAME all want a button, so the same A/Start pulse
  -- lib's boot() uses gets there; the pulse stops on the frame the guide's own callback appears,
  -- because another A would page the guide forward.
  local seen, f = false, 0
  while f < 40000 do
    if f % 120 == 0 and F.reportCrash("boot") then break end
    if F.cb2() == S.CB2_NewGameScene then seen = true end
    -- The four recolored entries are written in the same case that creates the window, and the
    -- page then fades in; wait for the fade to put them in palette RAM.
    if seen and entry(15) == RECOLOR[15] then break end
    local p = f % 30
    if seen then joypad.set({})
    elseif p < 3 then joypad.set({ A = true })
    elseif p >= 15 and p < 17 then joypad.set({ Start = true })
    else joypad.set({}) end
    emu.frameadvance()
    f = f + 1
  end
  joypad.set({})
  F.check("the controls guide's own scene is running", seen,
    string.format("cb2=%08X want=%08X after %d frames", F.cb2(), S.CB2_NewGameScene, f))
  F.idle(60)

  if os.getenv("PW_TAMPER") == "1" then
    F.L("PW_TAMPER=1: writing hof_pc_topbar's green into index 14")
    F.w16(PLTT_BG + BAR_SLOT * 32 + 14 * 2, HOF_GREEN)
  end

  F.shot("controls_guide_page1")
  F.L("BG palette slot " .. BAR_SLOT .. ": " .. dump())

  for i, want in pairs(RECOLOR) do
    F.check(string.format("slot %d index %d is the guide's blue %04X", BAR_SLOT, i, want),
      entry(i) == want, string.format("got %04X", entry(i)))
  end
  for i, want in pairs(HOF_BAR) do
    F.check(string.format("slot %d index %d is hof_pc_topbar's own %04X", BAR_SLOT, i, want),
      entry(i) == want, string.format("got %04X", entry(i)))
  end
  for i = 12, 15 do
    F.check(string.format("index %d, which the bar tiles ink, is not left green", i),
      entry(i) ~= HOF_GREEN, string.format("got %04X", entry(i)))
  end

  F.check("no crash screen", not F.crashScreen(), F.crashScreen() or "")
  F.finish()
end)
