-- Surf, Waterfall and Dive driven through a seeded mash of every button.
--
-- WaterFieldMoves plays these three cleanly. This one plays them badly: it starts each field move
-- with a real A press at the real prompt and then hammers A, B, Start, Select, L, R and the D-pad
-- across the whole transition -- the Yes/No, the message, the mount or climb animation and the
-- frames the avatar flags change on. A field move that leaves control locked, strands the player
-- half on land and half on water, or drops a crash screen shows up here and nowhere else.
--
--   surf mount     Route 32's pier: mount from the shore under the mash
--   surf dismount  the same spot: step back onto land under the mash
--   fainted lead   a fainted Lapras leading: the mount still has to work or refuse cleanly, and
--                  the fainted Pokemon must still be fainted afterwards
--   waterfall      Hoenn Route 119: climb under the mash, ending above or below but never inside
--   dive           Hoenn Route 124: dive and surface under the mash
--
-- Each case asserts no crash screen, control back, the avatar in exactly one of on-foot, surfing
-- or underwater, a walkable field, and the party count and the lead's HP unchanged.
--
-- PW_SURF_SEED=<n> reseeds the mash, PW_SURF_ONLY=<text> runs matching cases.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/SurfWaterfallDiveMash.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "SurfWaterfallDiveMash")

local HUB_GROUP = 100
local CONTEXT_RUNNING = 0
local PARTY_SIZE = 6
local MON = S.Pokemon.size
local SPECIES_LAPRAS = 131
local MOVE_SURF, MOVE_WATERFALL, MOVE_DIVE = 57, 127, 291
local TOOLS = { 876, 879, 880 } -- ITEM_SURF_TOOL, ITEM_WATERFALL_TOOL, ITEM_DIVE_TOOL
local AVATAR_ON_FOOT, AVATAR_SURFING, AVATAR_UNDERWATER = 1 << 0, 1 << 3, 1 << 4
local VAR_REPEL_STEP_COUNT = 0x4021
local VARS_START = 0x4000
local SEED = tonumber(os.getenv("PW_SURF_SEED") or "") or 20518
local ONLY = os.getenv("PW_SURF_ONLY")
local KEYS = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
  return F.r8(S.gPartiesCount)
end
local function addItem(id, qty)
  runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }); F.idle(10)
end

local rngState = SEED
local function rnd(n)
  rngState = (rngState * 1103515245 + 12345) & 0x7FFFFFFF
  return (rngState >> 16) % n + 1
end

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function avatar() return F.r8(S.gPlayerAvatar) end
local function surfing() return (avatar() & AVATAR_SURFING) ~= 0 end
local function underwater() return (avatar() & AVATAR_UNDERWATER) ~= 0 end
local function onFoot() return (avatar() & AVATAR_ON_FOOT) ~= 0 end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function awaitControl(budget)
  for _ = 1, budget or 1800 do
    if hasControl() then return true end
    F.idle(1)
  end
  return hasControl()
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function setVar(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - VARS_START) * 2, v) end
local function leadHp() return F.r16(S.gParties + S.Pokemon.hp) end
local function partyCount() return F.r8(S.gPartiesCount) end

local function warpToCoords(g, m, x, y, tag)
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(g)); F.spin(d(m))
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

-- One tile at the current speed; F.step's tail would carry a surfer a second tile.
local function move(dir)
  local x0, y0 = F.pos()
  local g0, m0 = F.grp(), F.mapn()
  for _ = 1, 40 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 or F.grp() ~= g0 or F.mapn() ~= m0 then F.idle(24); return true end
  end
  F.idle(10)
  return false
end

-- The mash itself. Returns the key sequence so a failure can be replayed.
local function mash(frames, tag)
  local log = {}
  for i = 1, frames do
    local k = KEYS[rnd(#KEYS)]
    log[#log + 1] = k
    joypad.set({ [k] = true }); emu.frameadvance()
    joypad.set({}); emu.frameadvance()
    if i % 32 == 0 and F.crashScreen() then break end
  end
  F.L(string.format("  mash %s seed=%d keys=%s", tag, SEED, table.concat(log, "", 1, math.min(#log, 40))))
  return log
end

-- Back out of whatever the mash opened, without answering anything with A.
local function settle()
  for i = 1, 40 do
    if hasControl() then return true end
    F.press("B", 2); F.idle(20)
  end
  return hasControl()
end

-- Walk back to the shore if the mash carried the player off it, then mount Surf the clean way.
local function cleanMount(dir)
  if surfing() then return true end
  for _ = 1, 6 do
    if not move(dir) then break end
  end
  F.face(dir); F.idle(20)
  for i = 1, 900 do
    if surfing() and hasControl() then return true end
    if i % 20 == 0 then F.press("A", 2) else F.idle(1) end
  end
  return surfing()
end

local function case(tag, body)
  if ONLY and not tag:find(ONLY, 1, true) then return end
  F.L("== " .. tag .. " ==")
  local ok, err = pcall(body)
  if not ok then F.check(tag .. ": ran without a Lua error", false, tostring(err)) end
  if F.reportCrash(tag) then F.check(tag .. ": no crash screen", false) end
end

-- Everything a field move must leave behind, whatever the mash did in the middle.
local function assertSane(tag, count0, hp0)
  F.check(tag .. ": control comes back", awaitControl(1800))
  local a = avatar()
  local n = (onFoot() and 1 or 0) + (surfing() and 1 or 0) + (underwater() and 1 or 0)
  F.check(tag .. ": the avatar is on foot, surfing or underwater, and only one of them", n == 1,
    string.format("avatar %02X", a))
  F.check(tag .. ": the field moves again", move("Up") or move("Down") or move("Left") or move("Right"),
    string.format("at %d/%d", F.grp(), F.mapn()))
  F.check(tag .. ": the party is intact", partyCount() == count0 and leadHp() == hp0,
    string.format("count %d/%d hp %d/%d", partyCount(), count0, leadHp(), hp0))
  F.shot((tag:gsub("%W", "_")))
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  F.check("a Lapras leads", createMon(SPECIES_LAPRAS, 100, { MOVE_SURF, MOVE_WATERFALL, MOVE_DIVE }) == 1)
  for _, id in ipairs(TOOLS) do addItem(id, 1) end
  setVar(VAR_REPEL_STEP_COUNT, 9999)
  F.dbg(); F.idle(30); F.bOut(4); F.idle(30)

  case("surf mount", function()
    if not warpToCoords(75, 5, 25, 44, "surf_mount") then F.check("surf mount: warp", false); return end
    local c0, h0 = partyCount(), leadHp()
    F.face("Right"); F.idle(20)
    F.press("A", 2)
    mash(240, "surf mount")
    settle()
    -- the mash owns B, so it is allowed to answer the prompt NO; what it may not do is leave the
    -- shore in a state where the move no longer works
    F.L(string.format("  surf mount: avatar %02X surfing=%s", avatar(), tostring(surfing())))
    assertSane("surf mount", c0, h0)
    F.check("surf mount: Surf still works from the shore afterwards", cleanMount("Right"),
      string.format("avatar %02X at %d/%d", avatar(), F.grp(), F.mapn()))
  end)

  case("surf dismount", function()
    if not warpToCoords(75, 5, 25, 44, "surf_dismount") then F.check("surf dismount: warp", false); return end
    local c0, h0 = partyCount(), leadHp()
    F.face("Right"); F.idle(20)
    local mounted = false
    for i = 1, 600 do
      if surfing() and hasControl() then mounted = true; break end
      if i % 20 == 0 then F.press("A", 2) else F.idle(1) end
    end
    F.check("surf dismount: mounted first", mounted, string.format("avatar %02X", avatar()))
    if not mounted then return end
    joypad.set({ Left = true }); emu.frameadvance()
    mash(180, "surf dismount")
    settle()
    assertSane("surf dismount", c0, h0)
  end)

  case("fainted lead", function()
    if not warpToCoords(75, 5, 25, 44, "fainted_lead") then F.check("fainted lead: warp", false); return end
    F.w16(S.gParties + S.Pokemon.hp, 0)
    local c0, h0 = partyCount(), leadHp()
    F.check("fainted lead: the lead is fainted", h0 == 0)
    F.face("Right"); F.idle(20)
    F.check("fainted lead: a fainted Surf user still carries the player", cleanMount("Right"),
      string.format("avatar %02X", avatar()))
    assertSane("fainted lead", c0, 0)
    F.check("fainted lead: it is still fainted afterwards", leadHp() == 0)
    -- leave the party healthy for the cases below
    F.w16(S.gParties + S.Pokemon.hp, F.r16(S.gParties + S.Pokemon.maxHP))
  end)

  case("waterfall climb", function()
    if not warpToCoords(0, 34, 17, 29, "waterfall") then F.check("waterfall: warp", false); return end
    local c0, h0 = partyCount(), leadHp()
    F.check("waterfall: arrives surfing", surfing())
    for _ = 1, 8 do if not move("Up") then break end end
    local yb = select(2, F.pos())
    F.face("Up")
    F.press("A", 2)
    mash(300, "waterfall climb")
    settle()
    local x, y = F.pos()
    F.check("waterfall: ends above or below the falls, not inside them",
      (y < yb - 1 or y >= yb) and surfing(), string.format("(%d,%d) from y=%d avatar %02X", x, y, yb, avatar()))
    assertSane("waterfall climb", c0, h0)
  end)

  case("dive and surface", function()
    if not warpToCoords(0, 39, 10, 5, "dive") then F.check("dive: warp", false); return end
    local c0, h0 = partyCount(), leadHp()
    F.check("dive: arrives surfing", surfing())
    F.press("A", 2)
    mash(240, "dive down")
    settle()
    F.L(string.format("  dive: avatar %02X at %d/%d", avatar(), F.grp(), F.mapn()))
    assertSane("dive down", c0, h0)
    if underwater() then
      F.press("B", 2)
      mash(240, "dive up")
      settle()
      assertSane("dive up", c0, h0)
    end
  end)

  F.finish()
end)
