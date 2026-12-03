-- The gift Pokemon that stand beside their givers (PRs #952, #959), played for real.
--
-- Bill's Eevee, the Weather Institute Castform, the Silph Co. Lapras and the Dragon's Den Dratini
-- each stand next to the person who gives them away. Setup sets the story state each giver needs
-- and warps beside them; the talk, the answers, the Start-menu save and Continue are real input.
--
-- For each giver: the Pokemon stands on its tile before the gift (screenshot); where the player
-- can reach it, talking to it gives its cry line and nothing else; the giver hands it over and the
-- Pokemon on the floor is gone at once (screenshot); it stays gone after walking away and back,
-- after a save, soft reset and Continue in the room, and after leaving and coming back in.
-- A second pass refuses the gift with a full party and full boxes: the Pokemon stays beside its
-- giver.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "GiftCompanions")

local USM_ICO_SAVE, SENTINEL = 7, 0xFFFF
local FLAG_JOHTO_BASE, REGION_VARS_START = 0x6000, 0xA000
local PARTY_SIZE, BOX_SLOTS = 6, 14 * 30

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function scriptStatus() return F.r8(S.sGlobalScriptContextStatus) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function hasControl() return F.ow() and F.r8(S.sLockFieldControls) == 0 and scriptStatus() ~= 0 end
local function awaitControl(frames)
  for _ = 1, frames do
    if hasControl() then F.idle(8); if hasControl() then return true end end
    F.idle(1)
  end
  return false
end
local function warp(room, x, y)
  local b = { 0x39, room.g, room.n, 0xFF }; le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 900 do
    F.idle(1)
    local px, py = F.pos()
    if F.ow() and F.grp() == room.g and F.mapn() == room.n and px == x and py == y and scriptStatus() ~= 0 then break end
  end
  F.idle(60)
  F.w32(S.gCurrentRegion, room.region)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, room.region)
  local px, py = F.pos()
  return F.grp() == room.g and F.mapn() == room.n and px == x and py == y
end
local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end
local function softReset()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end

local function liveObjects()
  local out = {}
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 then
      out[#out + 1] = { slot = i, lid = F.r8(b + S.ObjectEvent.localId), gfx = F.r16(b + S.ObjectEvent.graphicsId),
                        x = F.rs16(b + S.ObjectEvent.x) - 7, y = F.rs16(b + S.ObjectEvent.y) - 7 }
    end
  end
  return out
end
local function describe(objs)
  local parts = {}
  for _, o in ipairs(objs) do parts[#parts + 1] = string.format("lid%d gfx%d@(%d,%d)", o.lid, o.gfx, o.x, o.y) end
  return table.concat(parts, " ")
end

local function flagAddr(id)
  if id >= FLAG_JOHTO_BASE then return F.sb3() + S.SaveBlock3.johtoFlags + ((id - FLAG_JOHTO_BASE) // 8) end
  return F.sb1() + S.SaveBlock1.flags + (id // 8)
end
local function flag(id) return (F.r8(flagAddr(id)) & (1 << (id % 8))) ~= 0 end
-- Story state goes through the game's own setflag, clearflag and setvar.
local function setup(ops)
  local b = {}
  for _, op in ipairs(ops) do
    b[#b + 1] = op[1] == "set" and 0x29 or op[1] == "clear" and 0x2A or 0x16
    le16(b, op[2]); if op[1] == "var" then le16(b, op[3]) end
  end
  b[#b + 1] = 0x02
  runScript(b); F.idle(12)
end
local function createmon(species, level)
  local b = { 0x23 }; le16(b, (S.ScrCmd_createmon | 1) & 0xFFFF); le16(b, (S.ScrCmd_createmon | 1) >> 16)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE; le16(b, species); le16(b, level); le16(b, 0); le16(b, 0); b[#b + 1] = 0x02
  runScript(b); F.idle(20)
end
local function partyCount() return F.r8(S.gPartiesCount) end
local function clearParty()
  for off = 0, PARTY_SIZE * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function boxAddr(s) return F.r32(S.gPokemonStoragePtr) + 4 + s * S.BoxPokemon.size end
local function boxCount()
  local n = 0
  for s = 0, BOX_SLOTS - 1 do if (F.r8(boxAddr(s) + 19) & 2) ~= 0 then n = n + 1 end end
  return n
end
local function fillBoxes(full)
  for s = 0, BOX_SLOTS - 1 do
    for off = 0, S.BoxPokemon.size - 4, 4 do F.w32(boxAddr(s) + off, full and F.r32(S.gParties + off) or 0) end
  end
end
local function text()
  local t = {}
  for i = 0, 299 do
    local b = F.r8(S.gStringVar4 + i)
    if b == 0xFF then break end
    if b >= 0xBB and b <= 0xD4 then t[#t + 1] = string.char(65 + b - 0xBB)
    elseif b >= 0xD5 and b <= 0xEE then t[#t + 1] = string.char(97 + b - 0xD5)
    elseif b == 0xAB then t[#t + 1] = "!"
    else t[#t + 1] = " " end
  end
  return (table.concat(t):gsub("%s+", " "))
end
local function objectAt(lid)
  for _, o in ipairs(liveObjects()) do if o.lid == lid then return o end end
  return nil
end

-- A on what the player faces, then A through every line (B on the nickname question).
local function talk(dir, tag)
  F.face(dir); F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2); F.idle(8)
  local said, last, started = {}, nil, scriptStatus() == 0 or F.r8(S.sLockFieldControls) ~= 0
  for i = 1, 600 do
    if not started or (i > 3 and hasControl()) then break end
    local t = text()
    if t ~= last then last = t; if #t > 1 then said[#said + 1] = t end end
    if not F.ow() then
      F.idle(60); F.press("Start", 2); F.idle(30); F.press("A", 2); F.idle(30)   -- a naming screen: keep the default
    else
      F.press((t:find("ickname", 1, true) or t:find("NICKNAME", 1, true)) and "B" or "A", 2); F.idle(12)
    end
  end
  awaitControl(600)
  local line = table.concat(said, " | ")
  F.L("  " .. tag .. ": " .. line)
  return started, line
end

local HUB = { g = 100, n = 0, region = 3 }
-- giver: where the player stands and which way the giver is; pal: the Pokemon's local id and tile.
local SITES = {
  { name = "Bill's Eevee", g = 84, n = 1, region = 2, at = { 4, 4 }, face = "Right", species = 133, got = 0x625E,
    pal = { 4, 5, 5 }, prep = { { "clear", 0x60D8 }, { "clear", 0x625E } } },
  { name = "Institute Castform", g = 32, n = 1, region = 3, at = { 5, 6 }, face = "Left", species = 351, got = 0x97,
    pal = { 9, 5, 7 }, palDir = "Down", prep = { { "var", 0x40B3, 1 }, { "set", 0x37A }, { "clear", 0x97 } } },
  { name = "Silph Lapras", g = 35, n = 53, region = 1, at = { 1, 7 }, face = "Left", species = 131, got = 0xC86,
    pal = { 12, 0, 8 }, prep = { { "clear", 0xC86 } } },
  { name = "Dragon's Den Dratini", g = 94, n = 14, region = 2, at = { 6, 10 }, face = "Up", species = 147, got = 0x6162,
    pal = { 5, 7, 9 }, prep = { { "var", 0xA0AB, 4 }, { "var", 0xA0AD, 1 }, { "clear", 0x6162 } } },
}

local function enter(site)
  warp(HUB, 16, 4)
  return warp(site, site.at[1], site.at[2])
end
local function palShown(site)
  local o = objectAt(site.pal[1])
  return o ~= nil and o.x == site.pal[2] and o.y == site.pal[3], o and string.format("(%d,%d)", o.x, o.y) or "absent"
end
local function tagOf(site) return (site.name:gsub("[^%w]", "")) end

F.run(function()
  if not F.check("fresh game boots in the hub", F.boot(100)) then F.finish(); return end
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)                                -- instant text
  setup({ { "set", 0x948 } })                                 -- FLAG_SYS_POKEMON_GET

  -- Pass 1: no room anywhere. The gift is refused and the Pokemon stays beside its giver.
  clearParty()
  for _, sp in ipairs({ 16, 19, 21, 10, 13, 41 }) do createmon(sp, 10) end
  fillBoxes(true)
  F.check("setup: six in the party and every box slot taken", partyCount() == 6 and boxCount() == BOX_SLOTS,
    string.format("party=%d boxed=%d", partyCount(), boxCount()))
  for _, site in ipairs(SITES) do
    setup(site.prep)
    if F.check(site.name .. " (full): warped beside the giver", enter(site)) then
      local shown, where = palShown(site)
      F.check(site.name .. " (full): the Pokemon stands beside its giver", shown, where)
      local started, line = talk(site.face, site.name .. " full")
      F.check(site.name .. " (full): the giver answered and nothing was given", started and not flag(site.got)
        and partyCount() == 6 and boxCount() == BOX_SLOTS, line)
      shown, where = palShown(site)
      F.check(site.name .. " (full): the Pokemon is still beside its giver", shown, where)
      F.check(site.name .. " (full): no crash, control returns", not F.reportCrash(site.name) and awaitControl(300))
    end
  end

  -- Pass 2: room in the party.
  clearParty(); createmon(16, 10); fillBoxes(false)
  for _, site in ipairs(SITES) do
    F.L("== " .. site.name)
    setup(site.prep)
    if F.check(site.name .. ": warped beside the giver", enter(site)) then
      local shown, where = palShown(site)
      F.check(site.name .. ": the Pokemon stands beside its giver", shown, where)
      F.idle(20); F.shot(tagOf(site) .. "_before")
      if site.palDir then
        local started, line = talk(site.palDir, site.name .. " itself")
        F.check(site.name .. ": the Pokemon answers and gives nothing", started and #line > 0 and not flag(site.got)
          and partyCount() == 1 and palShown(site), line)
      end
      local before = partyCount()
      local started, line = talk(site.face, site.name .. " gift")
      F.check(site.name .. ": the gift was handed over", started and flag(site.got) and partyCount() == before + 1, 
        string.format("flag=%s party=%d ", tostring(flag(site.got)), partyCount()) .. line)
      F.check(site.name .. ": the Pokemon left the floor at once", objectAt(site.pal[1]) == nil, select(2, palShown(site)))
      F.idle(20); F.shot(tagOf(site) .. "_after")
      -- Save in the room, soft reset, Continue.
      F.check(site.name .. ": saved", driveSave() == "done")
      softReset()
      if F.check(site.name .. ": Continue lands in the room", F.boot(site.g, true) and F.mapn() == site.n) then
        awaitControl(600); F.idle(60)
        a = F.sb2() + S.SaveBlock2.optionsU16
        F.w16(a, (F.r16(a) & ~7) | 3)
        F.check(site.name .. ": still gone after Continue", objectAt(site.pal[1]) == nil, select(2, palShown(site)))
        F.shot(tagOf(site) .. "_continue")
        local _, again = talk(site.face, site.name .. " again")
        F.check(site.name .. ": the giver gives nothing twice", partyCount() == before + 1, again)
        F.check(site.name .. ": still gone after the second talk", objectAt(site.pal[1]) == nil, select(2, palShown(site)))
        if F.check(site.name .. ": came back in", enter(site)) then
          F.check(site.name .. ": gone on the next visit", objectAt(site.pal[1]) == nil, select(2, palShown(site)))
        end
      end
      F.check(site.name .. ": no crash, control returns", not F.reportCrash(site.name) and awaitControl(300))
      clearParty(); createmon(16, 10)
    end
  end
  F.finish()
end)
