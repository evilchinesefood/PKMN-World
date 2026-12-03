-- Stress pass 12: the state-dependent signs and markers of PRs #937 to #968, read in play.
-- Hoenn, Kanto and Johto Safari trail boards against the live step counter in sessions entered
-- through the real gates, all 11 Hoenn Pokeblock feeders loaded from the case, the harvest marks of
-- Berry Forest and Mt. Moon B1F across regrowth and pickup, the Goldenrod salon notice across dusk,
-- midnight and morning, and the Shoal Cave expert's tide advice at each tide change.
-- Setup (party, items, money, clock, warps to the spot) is written directly; every read, pickup,
-- haircut, Pokeblock and Safari step is real input. PW_SIGNS_ONLY=<section> runs one section
-- (hoenn, kanto, johto, harvest, salon, shoal). PW_SIGNS_ROUNDS sets the regrowth rounds (default 4).
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "LiveSignsStress")
local C = (function()
  local C = {}
  function C.scriptLive()
    local p = F.r32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr)
    return F.r8(S.sGlobalScriptContextStatus) ~= 2 and p >= 0x08000000 and p < 0x0A000000
  end
  function C.free() return F.ow() and not C.scriptLive() and F.r8(S.sLockFieldControls) == 0 end
  function C.settle(btn, n)
    local calm = 0
    for _ = 1, n or 200 do
      if C.free() then calm = calm + 1; if calm >= 4 then return true end; F.idle(20)
      else calm = 0; F.press(btn, 2); F.idle(18) end
    end
    return false
  end
  local SCRIPT_BUF = S.gStringVar4 + 960
  local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
  local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
  C.le16, C.le32 = le16, le32
  function C.runScript(bytes)
    for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
    F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1); F.w32(S.sGlobalScriptContext + 4, 0)
    F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
    F.w8(S.sGlobalScriptContextStatus, 0)
    F.idle(20)
  end
  function C.giveMon(species, level, moves)
    local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
    b[#b + 1] = 0; b[#b + 1] = 6
    le16(b, species); le16(b, level)
    le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
    for k = 1, 4 do le16(b, moves[k] or 0) end
    b[#b + 1] = 0x02
    C.runScript(b)
  end
  function C.addItem(id, qty) C.runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }) end
  function C.setFlag(id) C.runScript({ 0x29, id & 0xFF, id >> 8, 0x02 }) end
  function C.clearFlag(id) C.runScript({ 0x2A, id & 0xFF, id >> 8, 0x02 }) end
  function C.setVar(id, v) C.runScript({ 0x16, id & 0xFF, id >> 8, v & 0xFF, v >> 8, 0x02 }) end
  function C.swarp(g, m, x, y)
    C.runScript({ 0x39, g, m, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
    for _ = 1, 900 do
      F.idle(2)
      local px, py = F.pos()
      if F.grp() == g and F.mapn() == m and px == x and py == y and C.free() then break end
    end
    F.idle(40)
    local px, py = F.pos()
    local ok = F.grp() == g and F.mapn() == m and px == x and py == y
    if not ok then F.L(string.format("  SWARP FAIL want %d/%d (%d,%d) at %d/%d (%d,%d)", g, m, x, y, F.grp(), F.mapn(), px, py)) end
    return ok
  end
  function C.tile(x, y)
    local w = F.r32(S.gBackupMapLayout)
    local map = F.r32(S.gBackupMapLayout + 8)
    return F.r16(map + 2 * ((x + 7) + w * (y + 7))) & 0x3FF
  end
  function C.decode(addr, max)
    local out = {}
    for i = 0, (max or 500) - 1 do
      local c = F.r8(addr + i)
      if c == 0xFF then break end
      if c == 0x00 then out[#out + 1] = " "
      elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
      elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
      elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
      elseif c == 0xF0 then out[#out + 1] = ":"
      elseif c == 0xAB then out[#out + 1] = "!"
      elseif c == 0xAC then out[#out + 1] = "?"
      elseif c == 0xAD then out[#out + 1] = "."
      elseif c == 0xB8 then out[#out + 1] = ","
      elseif c == 0xB4 then out[#out + 1] = "'"
      elseif c == 0xB7 then out[#out + 1] = "$"
      elseif c == 0x1B then out[#out + 1] = "e"
      elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = "|"
      else out[#out + 1] = string.format("<%02X>", c) end
    end
    return table.concat(out)
  end
  -- Press A on what the player faces and page with A until control returns; returns the texts shown.
  function C.readAll(tag, shotEach, btn)
    local seen, last = {}, nil
    F.w8(S.gStringVar4, 0xFF)
    F.press("A", 2)
    local calm = 0
    for f = 1, 2500 do
      F.idle(1)
      local t = C.decode(S.gStringVar4)
      if t ~= "" and t ~= last then
        seen[#seen + 1] = t; last = t
        if shotEach then F.idle(70); F.shot(tag .. "_p" .. #seen) end
      end
      if C.free() then calm = calm + 1; if calm > 30 then break end else calm = 0; if f % 24 == 0 then F.press(btn or "A", 2) end end
      if F.reportCrash(tag) then break end
    end
    F.L("  " .. tag .. ": " .. table.concat(seen, " // "))
    return seen
  end
  function C.clock()
    return F.rs16(S.gLocalTime + S.Time.days), F.rs8(S.gLocalTime + S.Time.hours), F.rs8(S.gLocalTime + S.Time.minutes)
  end
  function C.tick() F.w16(S.gTimeUpdateCounter, 0); F.idle(8) end
  function C.advance(n)
    local off = F.sb2() + S.SaveBlock2.localTimeOffset
    local total = F.rs16(off + S.Time.days) * 1440 + F.rs8(off + S.Time.hours) * 60 + F.rs8(off + S.Time.minutes) - n
    local d = total // 1440
    local r = total - d * 1440
    F.w16(off + S.Time.days, d & 0xFFFF); F.w8(off + S.Time.hours, r // 60); F.w8(off + S.Time.minutes, r % 60)
    C.tick()
  end
  function C.setTime(h, m)
    C.tick()
    local _, ch, cm = C.clock()
    C.advance(((h * 60 + m) - (ch * 60 + cm)) % 1440)
  end
  function C.clockSet()
    C.setFlag(2429)
    C.setVar(0x4040, (C.clock()) & 0xFFFF)
  end
  function C.where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
  return C
end)()

local FLAG_SYS_SAFARI_MODE = 0x974
local ITEM_POKEBLOCK_CASE = 722
local VAR_RENEWABLE_ITEM_STEP_COUNTER = 0xA064
local function steps() return F.r16(S.gSafariZoneStepCounter) end
local function flag(id)
  local a = F.sb1() + S.SaveBlock1.flags + (id // 8)
  return (F.r8(a) & (1 << (id % 8))) ~= 0
end
local function addMoney(n) local b = { 0x90 }; C.le32(b, n); b[#b + 1] = 0; b[#b + 1] = 0x02; C.runScript(b) end
local function coll(x, y)
  local w = F.r32(S.gBackupMapLayout)
  local map = F.r32(S.gBackupMapLayout + 8)
  return (F.r16(map + 2 * ((x + 7) + w * (y + 7))) >> 10) & 3
end
local function last(t) return t[#t] or "none" end
local function alive(tag)
  F.check(tag .. ": no crash and the field is free", not F.crashScreen() and C.settle("B", 60), C.where())
end
-- Walk the gate script with A until the Safari map loads.
local function enter(g, m, tag, want)
  for _ = 1, 500 do F.press("A", 2); F.idle(18); if F.grp() == g and F.mapn() == m and F.ow() then break end end
  C.settle("B", 60)
  F.check(tag .. ": the gate opens a session with " .. want .. " steps", F.grp() == g and F.mapn() == m and steps() == want and flag(FLAG_SYS_SAFARI_MODE),
    C.where() .. " steps=" .. steps())
end
local function board(tag, counts)
  local s0 = steps()
  local t = C.readAll(tag .. "_live", true)
  F.check(tag .. ": the board shows the live count " .. s0, last(t):find("Steps left: " .. s0 .. "$") ~= nil, last(t))
  for _, n in ipairs(counts) do
    F.w16(S.gSafariZoneStepCounter, n)
    t = C.readAll(tag .. "_" .. n, n == 1)
    F.check(tag .. ": the board at " .. n, last(t):find("Steps left: " .. n .. "$") ~= nil, last(t))
  end
end
-- With one step left beside the board: the step ends the game, the offer refills or the decline exits.
local function lastStep(tag, dir, pay, refill, eg, em)
  F.w16(S.gSafariZoneStepCounter, 1)
  F.press(dir, 20); F.idle(60); F.shot(tag .. "_timesup")
  F.check(tag .. ": the last step raises time's up", steps() == 0 and not C.free(), "steps=" .. steps())
  if pay then
    for _ = 1, 12 do F.press("A", 2); F.idle(30) end
    C.settle("A", 40)
    F.check(tag .. ": paying refills " .. refill .. " steps in place", steps() == refill and flag(FLAG_SYS_SAFARI_MODE), "steps=" .. steps())
  else
    F.press("A", 2); F.idle(60)
    for _ = 1, 40 do F.press("B", 2); F.idle(30); if F.grp() == eg and F.mapn() == em then break end end
    C.settle("B", 80)
    F.check(tag .. ": declining returns to the gate with the session closed",
      F.grp() == eg and F.mapn() == em and not flag(FLAG_SYS_SAFARI_MODE) and steps() == 0, C.where() .. " steps=" .. steps())
  end
end

local SECTIONS = {}

-- Hoenn: Route 121 gate, the South board, then every feeder.
local HG = 26
local FEEDERS = {
  { map = 3, x = 24, y = 30 }, { map = 0, x = 4, y = 7 }, { map = 0, x = 33, y = 15 }, { map = 0, x = 31, y = 29 },
  { map = 1, x = 32, y = 26 }, { map = 1, x = 5, y = 34 }, { map = 2, x = 18, y = 16 },
  { map = 12, x = 5, y = 22 }, { map = 13, x = 29, y = 11 }, { map = 13, x = 25, y = 21 }, { map = 13, x = 19, y = 33 },
}
local METATILE_FEEDER, METATILE_LOADED = 0x310, 0x35F
local function setBlock(i, color)
  local a = F.sb1() + S.SaveBlock1.pokeblocks + i * 8
  local b = { color, 10, 10, 0, 0, 0, 20 }
  for k = 0, 6 do F.w8(a + k, b[k + 1]) end
end
local function blockCount()
  local n = 0
  for i = 0, 39 do if F.r8(F.sb1() + S.SaveBlock1.pokeblocks + i * 8) ~= 0 then n = n + 1 end end
  return n
end
function SECTIONS.hoenn()
  for c = 1, 14 do setBlock(c - 1, c) end
  if not F.warpTo(0, 2, 3, 0, 0, 0, 0, 0, 2, 23, 0, "gate") then return end
  C.settle("B", 30)
  F.leg(14, 4); F.leg(9, 4); F.step("Left")
  enter(HG, 3, "hoenn", 500)
  F.leg(31, 34); F.face("Left")
  board("hoenn", { 100, 10, 1 })
  F.w16(S.gSafariZoneStepCounter, 400)
  for i, fd in ipairs(FEEDERS) do
    local tag = "feeder" .. i
    if C.swarp(HG, fd.map, fd.x, fd.y + 1) then
      F.face("Up")
      local before, inCase = C.tile(fd.x, fd.y), false
      for _ = 1, 40 do
        F.press("A", 2)
        for _ = 1, 10 do F.idle(2); if not F.ow() then inCase = true; break end end
        if inCase then break end
      end
      F.idle(120)
      F.press("A", 2); F.idle(40)   -- the first block in the case
      F.press("A", 2)               -- place it
      for _ = 1, 400 do F.idle(2); if F.ow() then break end end
      F.idle(90)
      local after = C.tile(fd.x, fd.y)
      if i == 1 or i == 8 then F.shot(tag .. "_placed") end
      C.settle("A", 40)
      F.check(tag .. ": the block is drawn in its colour", inCase and before == METATILE_FEEDER and after == METATILE_LOADED + i - 1,
        string.format("%03X -> %03X", before, after))
    else
      F.check(tag .. ": reached", false, C.where())
    end
  end
  F.check("hoenn: 11 blocks left the case", blockCount() == 3, "left=" .. blockCount())
  for i, fd in ipairs(FEEDERS) do
    C.swarp(HG, fd.map, fd.x, fd.y + 1); F.face("Up")
    local tl = C.tile(fd.x, fd.y)
    F.check("feeder" .. i .. ": still drawn loaded after a reload", tl == METATILE_LOADED + i - 1, string.format("%03X", tl))
    local t = C.readAll("feeder" .. i .. "_read")
    F.check("feeder" .. i .. ": reports its block and steps", last(t):find("Steps remaining: 100") ~= nil, last(t))
  end
  alive("hoenn")
end

function SECTIONS.kanto()
  C.swarp(45, 0, 4, 5); F.step("Up"); F.step("Up")
  enter(35, 63, "kanto", 600)
  C.swarp(35, 63, 33, 21); F.face("Up"); C.settle("B", 20)
  board("kanto", { 100, 10, 1 })
  F.w16(S.gSafariZoneStepCounter, 2); F.step("Down")
  lastStep("kanto_pay", "Up", true, 600)
  C.settle("B", 20)   -- holding Up into a Kanto signpost reads it, so only A is pressed here
  local t = C.readAll("kanto_refilled", false)
  F.check("kanto: the board follows the refill", last(t):find("Steps left: 600$") ~= nil, last(t))
  lastStep("kanto_decline", "Down", false, 0, 45, 0)
  alive("kanto")
end

function SECTIONS.johto()
  C.swarp(96, 2, 9, 4); F.step("Up"); F.step("Up")
  enter(96, 4, "johto", 500)
  for _ = 1, 30 do F.step("Up"); if F.mapn() ~= 4 then break end end
  F.check("johto: the entrance trail leads to the central area", F.grp() == 96 and F.mapn() == 6, C.where())
  C.swarp(96, 6, 20, 28); F.step("Right"); F.face("Up")
  local t = C.readAll("johto_pages", true)
  F.check("johto: three pages, both side trails open in a session", #t == 3 and t[2]:find("WEST: WEST AREA") and t[3]:find("EAST: EAST AREA"), table.concat(t, " // "))
  board("johto", { 100, 10, 1 })
  lastStep("johto_decline", "Left", false, 0, 96, 2)
  alive("johto")
end

-- Harvest marks. item rows: x, y, ripe metatile.
local HARVEST = {
  { g = 35, m = 109, name = "forest", door = { 43, 40 }, plain = 0x0C2, items = {
    { 31, 25, 0x2B3 }, { 15, 15, 0x2B4 }, { 25, 24, 0x2B5 }, { 11, 24, 0x2B6 }, { 37, 18, 0x2B0 }, { 14, 23, 0x2AB },
    { 47, 5, 0x2AC }, { 7, 30, 0x2AD }, { 16, 5, 0x2AE }, { 25, 6, 0x2AF }, { 46, 32, 0x2B1 }, { 43, 16, 0x2B7 }, { 8, 5, 0x2B2 } } },
  { g = 35, m = 2, name = "moon", door = { 4, 4 }, plain = 0x282, items = {
    { 46, 2, 0x32A }, { 26, 2, 0x32A }, { 39, 34, 0x32A }, { 24, 35, 0x32B }, { 6, 12, 0x32B }, { 25, 34, 0x32B } } },
}
local DIRS = { { 0, 1, "Up" }, { 0, -1, "Down" }, { -1, 0, "Right" }, { 1, 0, "Left" } }
local function scan(site, round)
  local marked = {}
  for i, it in ipairs(site.items) do
    local t = C.tile(it[1], it[2])
    if t == it[3] then marked[#marked + 1] = i
    elseif t ~= site.plain then F.check(string.format("%s r%d site %d shows plain or its own mark", site.name, round, i), false, string.format("%03X", t)) end
  end
  return marked
end
local shown = {}
local function pick(site, i, round)
  local it, key = site.items[i], site.name .. i
  for _, d in ipairs(DIRS) do
    local sx, sy = it[1] + d[1], it[2] + d[2]
    if coll(sx, sy) == 0 and C.swarp(site.g, site.m, sx, sy) then
      F.face(d[3]); F.idle(10)
      if not shown[key] then F.shot(key .. "_ripe") end
      local t = C.readAll(key .. "_r" .. round, false)
      local after = C.tile(it[1], it[2])
      if not shown[key] then F.shot(key .. "_picked"); shown[key] = true end
      F.check(string.format("%s r%d site %d: picking clears the mark", site.name, round, i), #t > 0 and t[1]:find("found one") ~= nil and after == site.plain,
        string.format("%03X %s", after, t[1] or ""))
      local again = C.readAll(key .. "_again", false)
      F.check(string.format("%s r%d site %d: nothing left to pick", site.name, round, i), #again == 0, again[1] or "")
      return
    end
  end
  F.check(key .. ": found a place to stand", false)
end
function SECTIONS.harvest()
  for _, site in ipairs(HARVEST) do
    C.swarp(site.g, site.m, site.door[1], site.door[2])
    local m = scan(site, 0)
    F.check(site.name .. ": nothing ripe before the first regrowth", #m == 0, "marked=" .. #m)
  end
  local total = 0
  for r = 1, tonumber(os.getenv("PW_SIGNS_ROUNDS") or "4") do
    C.setVar(VAR_RENEWABLE_ITEM_STEP_COUNTER, 1500)
    F.idle(r * 7)
    for _, site in ipairs(HARVEST) do
      C.swarp(site.g, site.m, site.door[1], site.door[2])
      local m = scan(site, r)
      F.L(string.format("  round %d %s: %d ripe (%s)", r, site.name, #m, table.concat(m, ",")))
      total = total + #m
      for _, i in ipairs(m) do pick(site, i, r) end
      C.swarp(site.g, site.m, site.door[1], site.door[2])
      F.check(string.format("%s r%d: no marks left after picking", site.name, r), #scan(site, r) == 0)
    end
  end
  F.check("harvest: regrowth ripened something to pick", total > 0, "ripe=" .. total)
  alive("harvest")
end

local function haircut(y, tag)
  C.swarp(84, 27, 4, y); F.face("Right")
  F.press("A", 2); F.idle(40)
  for i = 1, 60 do F.press("A", 2); F.idle(25); if C.free() and i > 8 then break end end
  C.settle("B", 60)
end
local function notice(tag, older, younger, shot)
  C.swarp(84, 27, 5, 18); F.face("Right")
  local t = C.readAll(tag, shot)
  F.check(tag .. ": older " .. older .. ", younger " .. younger, #t == 3 and t[2]:find(older, 1, true) and t[3]:find(younger, 1, true), table.concat(t, " // "))
end
function SECTIONS.salon()
  C.setTime(12, 0)
  notice("salon_day", "Open for a cut now", "Back this evening", true)
  haircut(20)
  notice("salon_day_cut", "Today's cut is done", "Back this evening", false)
  C.setTime(22, 0); F.idle(600); F.shot("salon_night")
  notice("salon_night", "Back in the morning", "Open for a cut now", true)
  haircut(16)
  notice("salon_night_cut", "Back in the morning", "Tonight's cut is done", false)
  C.advance(150); F.idle(9000)   -- past midnight and one full time-events period
  notice("salon_after_midnight", "Back in the morning", "Open for a cut now", false)
  C.setTime(10, 0); F.idle(600)
  notice("salon_morning", "Open for a cut now", "Back this evening", false)
  alive("salon")
end

function SECTIONS.shoal()
  for _, tc in ipairs({ { 9, "in" }, { 15, "out" }, { 21, "in" }, { 3, "out" }, { 8, "out" }, { 2, "in" } }) do
    C.setTime(tc[1], 5)
    C.swarp(0, 40, 22, 20); F.step("Up")
    for _ = 1, 200 do F.idle(4); if F.grp() == 24 and F.ow() then break end end
    C.settle("B", 20)
    C.swarp(24, 46, 18, 16); F.face("Up")
    local t = C.readAll("shoal" .. tc[1], tc[1] == 9 or tc[1] == 15)
    F.check("shoal at " .. tc[1] .. ":05: the tide is " .. tc[2], #t >= 2 and last(t):find("The tide's " .. tc[2] .. " right now", 1, true) ~= nil, last(t))
  end
  alive("shoal")
end

F.run(function()
  if not F.boot(nil) then return F.finish() end
  C.giveMon(263, 20, { 33 })
  C.addItem(ITEM_POKEBLOCK_CASE, 1)
  addMoney(9000)
  C.setTime(12, 0); C.clockSet()
  F.dbg(); F.idle(30); F.bOut(3)
  local only = os.getenv("PW_SIGNS_ONLY")
  for _, name in ipairs({ "hoenn", "kanto", "johto", "harvest", "salon", "shoal" }) do
    if not only or only == name then
      F.L("== " .. name)
      SECTIONS[name]()
      if F.reportCrash(name) then break end
    end
  end
  F.finish()
end)
