-- Copycat keeps the POKé DOLL she is given for the MIMIC lesson on the shelf beside her JIGGLYPUFF
-- doll (#921). The shelf object is hidden on entry until the gift flag is set, so the doll has to be
-- put out by the lesson itself or the shelf stays empty until the player leaves and comes back.
--
-- Real input drives every talk: B on the offer (declined), A then B in the party screen (cancelled),
-- then A all the way through (taught). After each the Bag, the gift flag and the shelf are compared.
-- The shelf is then read with A, the room is left and re-entered, and the doll is counted again.
-- Setup only: the party Pokemon, the POKé DOLL and the warps into the room.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/CopycatDollShelf.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "CopycatDollShelf")

local CONTEXT_SHUTDOWN = 2
local MAP_GROUP, MAP_NUM = 48, 1 -- MAP_SAFFRON_CITY_COPYCATS_HOUSE_2F
local ITEM_POKE_DOLL, MOVE_MIMIC = 129, 102
local FLAG_COPYCAT_KEPT_CLEFAIRY_DOLL = 0x28
local LOCALID_DOLL, DOLL_X, DOLL_Y = 5, 6, 2
local BUF = S.gStringVar4 + 900

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(bytes)
  for i, v in ipairs(bytes) do F.w8(BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function settle() for _ = 1, 300 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then return end end end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function warp(g, n, x, y)
  runScript({ 0x39, g, n, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(40); return true end
  end
  return false
end
local function giveMon(species, level, move)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, move); le16(b, 0); le16(b, 0); le16(b, 0)
  b[#b + 1] = 0x02
  runScript(b); settle()
end
local function addItem(id, qty) runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }); settle() end
local function dolls()
  runScript({ 0x47, ITEM_POKE_DOLL & 0xFF, ITEM_POKE_DOLL >> 8, 1, 0, 0x02 }); settle()
  return F.r16(S.gSpecialVar_Result)
end
local function flag(id) return (F.r8(F.sb1() + S.SaveBlock1.flags + id // 8) & (1 << (id % 8))) ~= 0 end

-- Live shelf dolls: how many, and whether the first is drawn.
local function shelf()
  local n, shown, x, y = 0, false, nil, nil
  for i = 0, 15 do
    local a = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(a) & 1) == 1 and F.r8(a + S.ObjectEvent.localId) == LOCALID_DOLL and F.r8(a + 9) == MAP_NUM and F.r8(a + 10) == MAP_GROUP then
      n = n + 1
      shown = (F.r8(a + S.ObjectEvent.flags1) & 0x20) == 0
      x, y = F.rs16(a + S.ObjectEvent.x) - 7, F.rs16(a + S.ObjectEvent.y) - 7
    end
  end
  return n, shown, x, y
end

local function decode(addr)
  local out = {}
  for i = 0, 300 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c == 0x1B then out[#out + 1] = "e"
    elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = "|"
    else out[#out + 1] = "." end
  end
  return table.concat(out)
end

-- Talk to Copycat. `offer` answers her YES/NO, `party` is pressed while the party screen is open.
local function lesson(offer, party)
  local sawParty, answered = false, false
  F.w8(S.sMenu + 2, 0); F.w8(S.sMenu + S.Menu.maxCursorPos, 0) -- sMenu keeps the last menu's fields
  F.press("A", 2)
  for i = 1, 6000 do
    if i > 60 and hasControl() then break end
    local btn = nil
    if not F.ow() then
      sawParty = true
      if i % 40 == 0 then btn = party end
    elseif i % 30 == 0 then
      -- the offer is the first YES/NO; everything after it is paged with A
      if not answered and F.r8(S.sMenu + S.Menu.maxCursorPos) == 1 and decode(S.gStringVar4):find("DOLL") then
        btn = offer; answered = true
      else
        btn = "A"
      end
    end
    joypad.set(btn and { [btn] = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  F.idle(20)
  return hasControl(), sawParty
end

local function knowsMimic()
  local a = S.gParties
  local key = F.r32(a) ~ F.r32(a + 4)
  local o = F.r8(S.sSubstructOffsets + 24 + F.r32(a) % 24) * 3
  local w0, w1 = F.r32(a + 32 + o * 4) ~ key, F.r32(a + 36 + o * 4) ~ key
  for _, m in ipairs({ w0 & 0xFFFF, w0 >> 16, w1 & 0xFFFF, w1 >> 16 }) do if m == MOVE_MIMIC then return true end end
  return false
end

local function state(tag, wantDolls, wantFlag, wantShelf)
  local n, shown, x, y = shelf()
  local d = dolls()
  F.L(string.format("  %s: dolls in Bag %d, gift flag %s, shelf objects %d shown %s at %s,%s", tag, d, tostring(flag(FLAG_COPYCAT_KEPT_CLEFAIRY_DOLL)),
    n, tostring(shown), tostring(x), tostring(y)))
  F.check(tag .. ": POKé DOLL in the Bag is " .. tostring(wantDolls), (d == 1) == wantDolls)
  F.check(tag .. ": gift flag is " .. tostring(wantFlag), flag(FLAG_COPYCAT_KEPT_CLEFAIRY_DOLL) == wantFlag)
  if wantShelf then
    F.check(tag .. ": one doll stands on the shelf", n == 1 and shown and x == DOLL_X and y == DOLL_Y,
      string.format("objects %d shown %s at %s,%s", n, tostring(shown), tostring(x), tostring(y)))
  else
    F.check(tag .. ": the shelf is empty", n == 0, "objects " .. n)
  end
  F.check(tag .. ": no crash", F.crashScreen() == nil)
end

-- Walk from Copycat's side to the tile below the shelf (a warp would reload the room) and read it.
local function readShelf(tag)
  F.step("Left"); F.step("Left"); F.step("Up"); F.step("Up"); F.step("Up")
  local x, y = F.pos()
  F.check(tag .. ": walked to the tile below the shelf", x == DOLL_X and y == DOLL_Y + 1, x .. "," .. y)
  F.face("Up"); F.idle(10)
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2); F.idle(120)
  local text = decode(S.gStringVar4)
  F.shot(tag)
  for _ = 1, 20 do if hasControl() then break end; F.press("A", 2); F.idle(30) end
  F.L("  " .. tag .. ": " .. text)
  return text
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  local hx, hy = F.pos()
  local hg, hn = F.grp(), F.mapn()
  giveMon(25, 20, 84) -- PIKACHU with one move, so MIMIC needs no move forgotten
  addItem(ITEM_POKE_DOLL, 1)
  F.check("setup: one POKeMON and one POKé DOLL", F.r8(S.gPartiesCount) == 1 and dolls() == 1)

  F.check("stand beside Copycat", warp(MAP_GROUP, MAP_NUM, 8, 6))
  F.face("Right"); F.idle(10)
  F.shot("before")
  state("on entry", true, false, false)

  local ok = lesson("B", "B")
  F.check("declined: control returns", ok)
  state("declined", true, false, false)

  local sawParty
  ok, sawParty = lesson("A", "B")
  F.check("cancelled: the party screen opened and control returns", ok and sawParty)
  state("cancelled", true, false, false)
  F.check("cancelled: MIMIC not learned", not knowsMimic())

  ok, sawParty = lesson("A", "A")
  F.check("taught: the party screen opened and control returns", ok and sawParty)
  F.check("taught: MIMIC learned", knowsMimic())
  F.shot("taught")
  state("taught", false, true, true)

  local text = readShelf("shelf_same_visit")
  F.check("taught: the shelf doll reads as the gifted doll", text:find("DOLL") ~= nil, text)

  F.check("leave the room", warp(hg, hn, hx, hy))
  F.check("re-enter the room", warp(MAP_GROUP, MAP_NUM, 8, 6))
  state("re-entered", false, true, true)
  F.shot("reentered")
  F.finish()
end)
