-- Kirk's SHUCKIE stands at his side whenever Kirk has it (#972). Before that change the errand var
-- ended at 3 both when SHUCKIE was handed back and when Kirk let the player keep it, so a save from
-- that ROM whose player kept SHUCKIE says "handed back" and showed a second SHUCKIE beside Kirk
-- (#1040). The player still owning Kirk's own SHUCKIE (species, name and Kirk's trainer id) tells
-- the two endings apart.
--
-- Fresh run: the errand is played with real input (YES to the loan, B on the nickname, YES to the
-- return). A real hand-back must show SHUCKIE on re-entry. Then SHUCKIE is borrowed again and the
-- var is set to 3 with SHUCKIE still owned, which is the state the older ROM's keep ending saved:
-- once with SHUCKIE in the party and once with it moved to a PC box. Re-entering the house must
-- show no SHUCKIE and Kirk must answer as the giver he now is.
--
-- Then three real saves from the older ROM (8024639d41, see MANIFEST.md) are continued, each made
-- inside Kirk's house after its ending was played there with real input: fixtures/v14_kirk_kept.srm
-- (SHUCKIE kept, in the party), v14_kirk_kept_pc.srm (kept, then moved to a box) and
-- v14_kirk_returned.srm (SHUCKIE handed back).
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/KirkShuckieOldSave.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "KirkShuckieOldSave")

local CONTEXT_SHUTDOWN = 2
local MAP_GROUP, MAP_NUM = 90, 3 -- MAP_CIANWOOD_HOUSE3
local FLAG_JOHTO_BADGE_1, VAR_SHUCKIE = 25592, 41130
local SPECIES_SHUCKLE, SHUCKIE_OT_ID = 213, 4336
local LOCALID_SHUCKIE = 2
local BUF = S.gStringVar4 + 900
local OUT = os.getenv("PW_OUT") or "./"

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
local function setflag(id) runScript({ 0x29, id & 0xFF, id >> 8, 0x02 }); settle() end
local function setvar(id, v) runScript({ 0x16, id & 0xFF, id >> 8, v & 0xFF, v >> 8, 0x02 }); settle() end
local function getvar(id) runScript({ 0x19, 0x04, 0x80, id & 0xFF, id >> 8, 0x02 }); settle(); return F.r16(S.gSpecialVar_0x8004) end
local function warp(g, n, x, y)
  runScript({ 0x39, g, n, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(40); return true end
  end
  return false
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

-- A through Kirk's lines, B on the nickname question. Returns the texts shown.
local function talk()
  local seen, last = {}, nil
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  for i = 1, 4000 do
    if i > 40 and hasControl() then break end
    local t = decode(S.gStringVar4)
    if t ~= "" and t ~= last then seen[#seen + 1] = t; last = t end
    local btn = nil
    if i % 30 == 0 then btn = t:find("nickname") and "B" or "A" end
    joypad.set(btn and { [btn] = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  F.idle(10)
  return table.concat(seen, " // ")
end

-- Map coordinates of the live, drawn SHUCKIE object, or nil.
local function shuckie()
  for i = 0, 15 do
    local a = S.gObjectEvents + i * 0x24
    if F.r8(a) & 1 == 1 and F.r8(a + 8) == LOCALID_SHUCKIE and F.r8(a + 9) == MAP_NUM and F.r8(a + 10) == MAP_GROUP then
      return F.r16(a + 0x10) - 7, F.r16(a + 0x12) - 7
    end
  end
  return nil
end

-- Kirk's own SHUCKIE by species and trainer id: "party", "pc" or nil.
local function boxMonIs(a)
  if (F.r8(a + 19) & 2) == 0 then return false end
  local pid, ot = F.r32(a), F.r32(a + 4)
  local key = pid ~ ot
  local o = F.r8(S.sSubstructOffsets + pid % 24) * 3
  local species = (F.r32(a + 32 + o * 4) ~ key) & 0x7FF
  return species == SPECIES_SHUCKLE and ot == SHUCKIE_OT_ID
end
local function owned()
  for s = 0, F.r8(S.gPartiesCount) - 1 do
    if boxMonIs(S.gParties + s * S.Pokemon.size) then return "party", s end
  end
  local base = F.r32(S.gPokemonStoragePtr) + 4
  for s = 0, 30 * 14 - 1 do
    if boxMonIs(base + s * S.BoxPokemon.size) then return "pc", s end
  end
  return nil
end
-- Setup: move party slot `s` (the last one) into the first PC slot, as a deposit leaves it.
local function toPc(s)
  local from, to = S.gParties + s * S.Pokemon.size, F.r32(S.gPokemonStoragePtr) + 4
  for k = 0, S.BoxPokemon.size - 1 do F.w8(to + k, F.r8(from + k)) end
  for k = 0, S.Pokemon.size - 1 do F.w8(from + k, 0) end
  F.w8(S.gPartiesCount, F.r8(S.gPartiesCount) - 1)
end

local function giveStarter()
  F.dbg(); F.idle(60)
  for _ = 1, 3 do F.press("Down", 3); F.idle(16) end
  F.press("A", 3); F.idle(60)
  F.press("Down", 3); F.idle(16)
  F.press("A", 3); F.idle(60)
  F.spin(1, 3, 0)
  F.spin(0, 9, 9)
  F.idle(90)
  F.bOut(4); F.idle(60)
end

-- What the room shows and what Kirk says. `kept`: the player owns SHUCKIE, so none stands here.
local function room(tag, kept)
  local sx, sy = shuckie()
  local where = owned()
  F.L(string.format("  %s: var %d, SHUCKIE object %s,%s, owned in %s", tag, getvar(VAR_SHUCKIE), tostring(sx), tostring(sy), tostring(where)))
  F.shot(tag)
  if kept then
    F.check(tag .. ": no SHUCKIE stands beside Kirk", sx == nil, tostring(sx) .. "," .. tostring(sy))
    F.check(tag .. ": the errand reads as kept", getvar(VAR_SHUCKIE) == 4, "var " .. getvar(VAR_SHUCKIE))
    F.check(tag .. ": the player still owns SHUCKIE", where ~= nil)
  else
    F.check(tag .. ": SHUCKIE stands beside Kirk", sx == 3 and sy == 4, tostring(sx) .. "," .. tostring(sy))
    F.check(tag .. ": the errand reads as handed back", getvar(VAR_SHUCKIE) == 3, "var " .. getvar(VAR_SHUCKIE))
    F.check(tag .. ": the player does not own SHUCKIE", where == nil, tostring(where))
  end
  F.check(tag .. ": stand below Kirk", warp(MAP_GROUP, MAP_NUM, 4, 5))
  F.face("Up")
  local text = talk()
  F.L("  " .. tag .. ": Kirk [" .. text .. "]")
  F.check(tag .. ": Kirk gives his closing line and control returns", text:find("happiness") ~= nil and hasControl(), text)
  F.check(tag .. ": no crash", F.crashScreen() == nil)
end

-- Put a real save from the older ROM in the cart and Continue it.
local function continueFixture(name)
  local f = io.open(here .. "fixtures/" .. name .. ".srm", "rb")
  if not f then return false end
  local img = f:read("a"); f:close()
  local p = OUT .. name .. ".sav"
  f = assert(io.open(p, "wb")); f:write(img:sub(1, 0x20000)); f:close()
  client.loadsave(p)
  client.reboot_core()
  F.idle(60)
  if not F.boot(nil, true) then return false end
  for _ = 1, 900 do if hasControl() then break end; F.idle(1) end
  F.idle(60)
  return hasControl() and F.grp() == MAP_GROUP and F.mapn() == MAP_NUM
end

local function reenter(hg, hn, hx, hy)
  return warp(hg, hn, hx, hy) and warp(MAP_GROUP, MAP_NUM, 4, 6)
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  local hx, hy = F.pos()
  local hg, hn = F.grp(), F.mapn()
  giveStarter()
  F.check("one POKeMON to keep", F.r8(S.gPartiesCount) == 1)
  setflag(FLAG_JOHTO_BADGE_1)

  -- A real hand-back on this ROM.
  F.check("stand below Kirk", warp(MAP_GROUP, MAP_NUM, 4, 5))
  F.face("Up")
  talk()
  F.check("borrowed: SHUCKIE is on loan", getvar(VAR_SHUCKIE) == 1 and owned() == "party", "var " .. getvar(VAR_SHUCKIE))
  talk()
  F.check("returned: SHUCKIE handed back", getvar(VAR_SHUCKIE) == 3 and owned() == nil, "var " .. getvar(VAR_SHUCKIE))
  F.check("returned: leave and re-enter", reenter(hg, hn, hx, hy))
  room("returned", false)

  -- The older ROM's keep ending: var 3 with SHUCKIE still in the party.
  setvar(VAR_SHUCKIE, 0)
  F.check("stand below Kirk again", warp(MAP_GROUP, MAP_NUM, 4, 5))
  F.face("Up")
  talk()
  F.check("kept: SHUCKIE is on loan again", getvar(VAR_SHUCKIE) == 1 and owned() == "party", "var " .. getvar(VAR_SHUCKIE))
  setvar(VAR_SHUCKIE, 3)
  F.check("kept: leave and re-enter", reenter(hg, hn, hx, hy))
  room("kept_party", true)

  -- The same save with SHUCKIE in a PC box.
  local _, slot = owned()
  toPc(slot)
  setvar(VAR_SHUCKIE, 3)
  F.check("kept in the PC: SHUCKIE is in a box", owned() == "pc" and F.r8(S.gPartiesCount) == 1)
  F.check("kept in the PC: leave and re-enter", reenter(hg, hn, hx, hy))
  room("kept_pc", true)

  -- Real saves from the older ROM, made in the house.
  for _, c in ipairs({ { "v14_kirk_kept", true }, { "v14_kirk_kept_pc", true }, { "v14_kirk_returned", false } }) do
    local name, kept = c[1], c[2]
    if F.check(name .. ": the older ROM's save continues in Kirk's house", continueFixture(name), F.grp() .. "/" .. F.mapn()) then
      room(name .. "_continued", kept)
      F.check(name .. ": leave and re-enter", reenter(hg, hn, hx, hy))
      room(name .. "_reentered", kept)
    end
  end
  F.finish()
end)
