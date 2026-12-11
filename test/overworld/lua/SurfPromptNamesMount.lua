-- The water prompts name the Pokemon that carries the surfer, through real input in all three regions.
--
-- The surf mount is the follower when it can use Surf, else the first party Pokemon that can
-- (GetSurfMountGraphicsId; the v1.3.6 note "Your follower rides first"). The prompt at the water's
-- edge ("X used SURF!", with X's picture) and the Waterfall and Dive prompts while surfing must name
-- that same Pokemon, not the first capable one in party order.
--
-- Party: Charmander (no Surf, leads), Lapras, Wartortle, Psyduck and Marill (Marill and the first
-- three water Pokemon know their moves, so no learnset decides the test).
--
--   control   Johto Route 32's pier with Charmander following: nobody behind can surf, so Lapras is
--             named and carries the player
--   johto     the same pier with Wartortle chosen with Follow: Wartortle is named and carries
--   kanto     Cinnabar Island's beach with Psyduck chosen
--   hoenn     Route 104's beach with Marill chosen
--   waterfall Route 119's falls while Marill carries: "Marill used WATERFALL."
--   dive      Route 124's deep water while Marill carries: Marill dives and Marill surfaces
--   swap      on the same water, Follow on Wartortle while surfing gives Wartortle the ride (as v1.3.6
--             says), a save and Continue keeps it, and the Dive prompt names Wartortle
--
-- Each prompt is read from gStringVar4, the picture's party slot from gFieldEffectArguments[0], and
-- the mount from the surf blob sprite's images (the species' overworld picture). Setup (party, tools,
-- warps) uses script writes and the debug menu; Follow, the A press and every YES are real input.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/SurfPromptNamesMount.lua <rom>
-- `--env PW_CASE=<text>` runs the cases whose name contains the text.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "SurfPromptNamesMount")

local HUB_GROUP = 100
local CONTEXT_RUNNING = 0
local PARTY_SIZE = 6
local AVATAR_SURFING, AVATAR_UNDERWATER = 1 << 3, 1 << 4
local USM_ICO_PARTY = 1
local FOLLOWER = 0xFE
local FLAG_SYS_POKEMON_GET = 0x948
local VAR_REPEL_STEP_COUNT = 0x4021
local MOVE_EMBER, MOVE_SURF, MOVE_WATERFALL, MOVE_DIVE = 52, 57, 127, 291
local TOOLS = { 876, 879, 880 }   -- ITEM_SURF_TOOL, ITEM_WATERFALL_TOOL, ITEM_DIVE_TOOL
local NAME = { [4] = "Charmander", [131] = "Lapras", [8] = "Wartortle", [54] = "Psyduck", [183] = "Marill" }
local LAPRAS, WARTORTLE, PSYDUCK, MARILL = 1, 2, 3, 4   -- party slots

local CH = { [0x00] = " ", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xB4] = "'", [0xB8] = ",",
             [0xFE] = "|", [0xFA] = "|", [0xFB] = "|", [0xAE] = "-", [0x1B] = "e" }
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
local function decode(a)
  local t = {}
  for i = 0, 200 do
    local c = F.r8(a + i)
    if c == 0xFF or c == 0xFC then break end
    t[#t + 1] = CH[c] or string.format("<%02X>", c)
  end
  return table.concat(t)
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, 50)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end

local function avatar() return F.r8(S.gPlayerAvatar) end
local function surfing() return (avatar() & AVATAR_SURFING) ~= 0 end
local function underwater() return (avatar() & AVATAR_UNDERWATER) ~= 0 end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function waitFor(pred, budget)
  for _ = 1, budget or 400 do if pred() then return true end; F.idle(1) end
  return pred()
end
local function count() return F.r8(S.gPartiesCount) end
local function species(i)
  local a = S.gParties + i * S.Pokemon.size
  local pers = F.r32(a)
  local s0 = F.r8(S.sSubstructOffsets + pers % 24) * 3
  return (F.r32(a + 32 + s0 * 4) ~ pers ~ F.r32(a + 4)) & 0x7FF
end
local function followerSlot() return F.r8(F.sb2() + S.SaveBlock2.followerSlot) end

-- The party slot whose overworld picture the surf mount draws, or nil (no mount, or the plain blob).
local function owImages(sp, data)
  return F.r32(S.gSpeciesInfo + sp * S.SpeciesInfo.stride + data + S.ObjectEventGraphicsInfo.images)
end
local function mountSlot()
  for i = 0, S.Sprite.count - 1 do
    local a = S.gSprites + i * S.Sprite.stride
    if (F.r16(a + S.Sprite.inUse) & 1) == 1
      and (F.r32(a + S.Sprite.callback) & ~1) == (S.UpdateSurfBlobFieldEffect & ~1) then
      local img = F.r32(a + S.Sprite.images)
      for s = 0, count() - 1 do
        local sp = species(s)
        if img == owImages(sp, S.SpeciesInfo.overworldData) or img == owImages(sp, S.SpeciesInfo.overworldDataFemale) then
          return s
        end
      end
      return nil
    end
  end
  return nil
end
local function slotName(s) return s and NAME[species(s)] or "nobody" end

local function warpToCoords(g, m, x, y, tag)
  local function dg(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(dg(g)); F.spin(dg(m))
    F.press("A", 2)
    for _ = 1, 400 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      local px, py = F.pos()
      if F.ow() and F.grp() == g and F.mapn() == m and px == x and py == y then
        F.idle(120)
        for i = 1, 900 do
          if hasControl() then break end
          if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
        end
        F.L(string.format("  WARP %s ok (%d,%d) surfing=%s", tag, px, py, tostring(surfing())))
        return true
      end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end
-- One tile at the current speed (F.step's tail carries a surfer a second tile).
local function move(dir)
  local x0, y0 = F.pos()
  for _ = 1, 40 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 then F.idle(24); return true end
  end
  F.idle(10)
  return false
end

local function inPartyMenu()
  local c = F.cb2()
  return c == (S.CB2_UpdatePartyMenu & ~1) or c == (S.CB2_InitPartyMenu & ~1)
end
local function openParty()
  for _ = 1, 3 do
    F.press("Start", 2); F.idle(60)
    if F.selectStartIcon(USM_ICO_PARTY) then break end
    F.press("B", 2); F.idle(40)
  end
  F.press("A", 2)
  return waitFor(function() return inPartyMenu() and F.taskLive(S.Task_HandleChooseMonInput) end, 600)
end
local function closeParty()
  for _ = 1, 6 do if not inPartyMenu() then break end; F.press("B", 2); F.idle(60) end
  for _ = 1, 20 do if hasControl() then break end; F.press("B", 2); F.idle(30) end
  return hasControl()
end
-- Follow on party slot `slot` with real input; the action list ends Follow, Nickname, Cancel.
local function follow(slot, tag)
  if not openParty() then F.L("  " .. tag .. ": the party menu did not open"); return false end
  F.idle(30)
  for _ = 1, 8 do
    local cur = F.rs8(S.gPartyMenu + 9)
    if cur == slot then break end
    F.press(cur > slot and "Up" or "Down", 2); F.idle(16)
  end
  F.press("A", 2); F.idle(50)
  for _ = 1, F.rs8(S.sMenu + S.Menu.maxCursorPos) - 2 do F.press("Down", 2); F.idle(12) end
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  waitFor(function() return F.r32(S.sFirstTextPrinter) ~= 0 end, 200)
  waitFor(function() return F.r32(S.sFirstTextPrinter) == 0 end, 400)
  F.idle(20)
  local line = decode(S.gStringVar4)
  F.L("  " .. tag .. ": \"" .. line .. "\"")
  F.press("A", 2); F.idle(40)
  closeParty()
  return line == NAME[species(slot)] .. " will walk with you!" and followerSlot() == slot + 1
end

-- A (or B underwater) in front of the player, then A through the prompt until `done` holds.
-- Returns the "X used MOVE" line and the party slot the field move's picture showed.
local function fieldMove(tag, done, key)
  F.w8(S.gStringVar4, 0xFF)
  F.w8(S.gFieldEffectArguments, 0xFF)
  F.press(key or "A", 2)
  local used, pic
  for i = 1, 1500 do
    local t = decode(S.gStringVar4)
    if not used and t:find(" used ", 1, true) then
      used, pic = t, F.r8(S.gFieldEffectArguments)   -- set just before the line; later effects reuse it
      F.idle(10); waitFor(function() return F.r32(S.sFirstTextPrinter) == 0 end, 240); F.idle(10)
      F.shot(tag .. "_used")
      F.L("  " .. tag .. ": \"" .. t .. "\" picture slot " .. pic)
    end
    if done() then break end
    if i % 20 == 0 then F.press("A", 2) else F.idle(1) end
  end
  return used or "", pic
end

-- The prompt names the mount and shows its picture, and the mount is who it should be.
local function checkNamed(tag, used, pic, verb, want)
  local mount = mountSlot()
  F.check(tag .. ": " .. NAME[species(want)] .. " carries the player", mount == want,
    "mount=" .. slotName(mount) .. " follower slot=" .. followerSlot())
  F.check(tag .. ": the prompt names the Pokemon that carries the player",
    used == slotName(mount) .. " used " .. verb, "\"" .. used .. "\" mount=" .. slotName(mount))
  F.check(tag .. ": the field move shows that Pokemon", pic == mount,
    "picture slot=" .. tostring(pic) .. " (" .. slotName(pic) .. ") mount=" .. slotName(mount))
end

local function surfFromShore(tag, want)
  local used, pic = fieldMove(tag, function() return surfing() and hasControl() end)
  F.idle(30)
  F.shot(tag .. "_mounted")
  F.check(tag .. ": surfing with control", surfing() and hasControl())
  checkNamed(tag, used, pic, "SURF!", want)
end

local CASES = {}
CASES.control = function()
  if not warpToCoords(75, 5, 25, 44, "control") then F.check("control: warp", false); return end
  F.face("Right"); F.idle(30)
  surfFromShore("control", LAPRAS)
end
CASES.johto = function()
  if not warpToCoords(75, 5, 25, 44, "johto") then F.check("johto: warp", false); return end
  F.check("johto: Follow on Wartortle", follow(WARTORTLE, "johto_follow"))
  F.step("Left"); F.step("Right"); F.face("Right"); F.idle(30)
  surfFromShore("johto", WARTORTLE)
end
CASES.kanto = function()
  if not warpToCoords(37, 8, 8, 14, "kanto") then F.check("kanto: warp", false); return end
  F.check("kanto: Follow on Psyduck", follow(PSYDUCK, "kanto_follow"))
  F.step("Right"); F.step("Left"); F.face("Down"); F.idle(30)
  surfFromShore("kanto", PSYDUCK)
end
CASES.hoenn = function()
  if not warpToCoords(0, 19, 14, 55, "hoenn") then F.check("hoenn: warp", false); return end
  F.check("hoenn: Follow on Marill", follow(MARILL, "hoenn_follow"))
  F.step("Right"); F.step("Left"); F.face("Left"); F.idle(30)
  surfFromShore("hoenn", MARILL)
end
CASES.waterfall = function()
  if not warpToCoords(0, 34, 17, 29, "waterfall") then F.check("waterfall: warp", false); return end
  if followerSlot() ~= MARILL + 1 then F.check("waterfall: Follow on Marill", follow(MARILL, "waterfall_follow")) end
  for _ = 1, 8 do if not move("Up") then break end end
  local yb = select(2, F.pos())
  F.face("Up")
  local used, pic = fieldMove("waterfall", function() return select(2, F.pos()) < yb - 1 and hasControl() end)
  F.shot("waterfall_top")
  F.check("waterfall: rode to the top, surfing", select(2, F.pos()) < yb - 1 and surfing() and hasControl())
  checkNamed("waterfall", used, pic, "WATERFALL.", MARILL)
end
CASES.dive = function()
  if not warpToCoords(0, 39, 10, 5, "dive") then F.check("dive: warp", false); return end
  if followerSlot() ~= MARILL + 1 then F.check("dive: Follow on Marill", follow(MARILL, "dive_follow")) end
  F.check("dive: Marill carries the player before the dive", mountSlot() == MARILL, "mount=" .. slotName(mountSlot()))
  local used, pic = fieldMove("dive", function() return underwater() and hasControl() end)
  F.check("dive: underwater with control", underwater() and hasControl())
  F.check("dive: the prompt names Marill", used == "Marill used DIVE.", "\"" .. used .. "\"")
  F.check("dive: the field move shows Marill", pic == MARILL, "picture slot=" .. tostring(pic))
  used, pic = fieldMove("surface", function() return surfing() and not underwater() and hasControl() end, "B")
  F.idle(30)
  F.shot("dive_surfaced")
  F.check("dive: surfaced with control", surfing() and hasControl())
  checkNamed("surface", used, pic, "DIVE.", MARILL)
end

-- Follow while surfing hands the ride to the new choice (v1.3.6: "including the party-menu FOLLOW pick"),
-- a save and Continue keeps it, and the next Dive prompt names it.
local USM_ICO_SAVE = 7
CASES.swap = function()
  if not warpToCoords(0, 39, 10, 5, "swap") then F.check("swap: warp", false); return end
  if followerSlot() ~= MARILL + 1 then F.check("swap: Follow on Marill", follow(MARILL, "swap_follow_marill")) end
  F.check("swap: Marill carries the player", mountSlot() == MARILL, "mount=" .. slotName(mountSlot()))
  F.check("swap: Follow on Wartortle while surfing", follow(WARTORTLE, "swap_follow_wartortle"))
  F.idle(30)
  F.shot("swap_after_follow")
  F.check("swap: Wartortle carries the player now", surfing() and mountSlot() == WARTORTLE,
    "mount=" .. slotName(mountSlot()))
  F.w16(S.gSaveAttemptStatus, 0xFFFF)
  F.press("Start", 2); F.idle(60)
  local saved = false
  if F.selectStartIcon(USM_ICO_SAVE) then
    for i = 1, 3000 do
      if F.r16(S.gSaveAttemptStatus) ~= 0xFFFF then
        F.idle(30); for _ = 1, 6 do F.press("B", 2); F.idle(20) end
        saved = F.r16(S.gSaveAttemptStatus) == 1
        break
      end
      if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
      emu.frameadvance()
    end
  end
  if not F.check("swap: saved while surfing", saved) then return end
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({}); F.idle(60)
  if not F.check("swap: Continue returns to the field", F.boot(nil, true)) then return end
  F.idle(60)
  F.shot("swap_continued")
  F.check("swap: after Continue Wartortle still carries the player", surfing() and mountSlot() == WARTORTLE,
    "mount=" .. slotName(mountSlot()) .. " follower slot=" .. followerSlot())
  local used, pic = fieldMove("swap_dive", function() return underwater() and hasControl() end)
  F.check("swap: the Dive prompt names Wartortle", used == "Wartortle used DIVE.", "\"" .. used .. "\"")
  F.check("swap: the field move shows Wartortle", pic == WARTORTLE, "picture slot=" .. tostring(pic))
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  createMon(4, { MOVE_EMBER })
  createMon(131, { MOVE_SURF, MOVE_WATERFALL, MOVE_DIVE })
  createMon(8, { MOVE_SURF, MOVE_WATERFALL, MOVE_DIVE })
  createMon(54, { MOVE_SURF })
  createMon(183, { MOVE_SURF, MOVE_WATERFALL, MOVE_DIVE })
  if not F.check("a party of five", count() == 5, "count=" .. count()) then F.finish(); return end
  for _, id in ipairs(TOOLS) do runScript({ 0x44, id & 0xFF, id >> 8, 1, 0, 0x02 }) end
  do local b = { 0x29 }; le16(b, FLAG_SYS_POKEMON_GET); b[#b + 1] = 0x02; runScript(b) end
  F.w16(F.sb1() + S.SaveBlock1.vars + (VAR_REPEL_STEP_COUNT - 0x4000) * 2, 9999)
  local only = os.getenv("PW_CASE")
  for _, name in ipairs({ "control", "johto", "kanto", "hoenn", "waterfall", "dive", "swap" }) do
    if not only or name:find(only, 1, true) then
      F.L("== " .. name .. " ==")
      local ok, err = pcall(CASES[name])
      if not ok then F.check(name .. ": ran without a Lua error", false, tostring(err)) end
      F.check(name .. ": no crash screen", not F.crashScreen())
    end
  end
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)
