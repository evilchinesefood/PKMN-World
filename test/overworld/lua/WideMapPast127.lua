-- Eleven maps are wider or taller than 127 cells (Olivine Lighthouse, Routes 17, 23, 27, 111, 119 and 123,
-- Kindle Road, Tanoby Ruins, the Desert Underpass, Goldenrod Train Station). The script warp setters in
-- src/overworld.c take s8 cells (SetWarpDestination, SetEscapeWarp, SetDynamicWarpWithCoords and the
-- rest), so a warp to a cell past 127 would put the player somewhere else. This suite plays every path
-- that stands or arrives past cell 127 and checks where the player ends up.
--
--   route23_gate: walk from Route 23 (8,152) into the Route 22 north gate at (8,153). The gate's escape
--     warp is the one s8 write past 127 any player reaches: it stores y 153 as -103 (pokefirered does
--     the same). The Town Map must show the same cursor as with y 153, and the Escape Rope, Teleport
--     and Dig must refuse inside the gate.
--   underpass: in from Route 114's Fossil Maniac's house, then at (130,10) and (131,9) in the Desert
--     Underpass, the Escape Rope and Dig must land on Route 114 (29,6).
--   lighthouse: at (150,10) in Olivine Lighthouse the Escape Rope and Teleport refuse.
--   route27: at (131,10) on Route 27 the Escape Rope and Dig refuse and Teleport lands in Goldenrod.
--   savecontinue: a save from the Start menu, a soft reset and Continue on ground past cell 127 on
--     Route 27, the lighthouse, Routes 23, 17, 111 and 119, Kindle Road and the Desert Underpass must
--     come back on the same map and cell with the same escape warp, heal point, party and money.
--     (Tanoby Ruins past 127 is open sea and Goldenrod Train Station past 127 is walled-off scenery.)
--   gate_exit: a save and Continue in the gate, then the gate's north door must put the player on
--     Route 23's door at (8,153), and a step north must work.
-- A debug script warp puts the player on each spot (setup, the pending warp written as the s16 cell);
-- every escape, save, Continue and door is real input. PW_CASE=<name> runs one case.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/WideMapPast127.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "WideMapPast127")

local HUB_GROUP = 100
local USM_ICO_PARTY, USM_ICO_BAG = 1, 2
local POCKET_ITEMS = 0
local CONTEXT_RUNNING = 0
local SPECIES_ABRA = 63
local MOVE_TELEPORT, MOVE_DIG = 100, 91
local ROW_TELEPORT, ROW_DIG = 1, 2
local ITEM_ESCAPE_ROPE = 120
local ONLY = os.getenv("PW_CASE")

local ROUTE23 = { g = 37, m = 42 }
local GATE22N = { g = 61, m = 0 }
local ROUTE114 = { g = 0, m = 29 }
local FOSSIL_HOUSE = { g = 20, m = 0 }
local UNDERPASS = { g = 24, m = 98 }
local LIGHTHOUSE = { g = 88, m = 5 }
local ROUTE27 = { g = 98, m = 4 }
local GOLDENROD = { g = 83, m = 0 }
local HEAL_LOCATION_GOLDENROD_CITY = 47

local function count() return F.r8(S.gPartiesCount) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function awaitControl(budget)
  for i = 1, budget or 600 do
    if hasControl() then return true end
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function mapIs(t) return F.grp() == t.g and F.mapn() == t.m end
local function at(t, x, y)
  local px, py = F.pos()
  return mapIs(t) and px == x and py == y
end
local function warpData(off)
  local a = F.sb1() + off
  return { g = F.rs8(a), m = F.rs8(a + 1), w = F.rs8(a + 2), x = F.rs16(a + 4), y = F.rs16(a + 6) }
end
local function fmtWarp(t) return string.format("%d/%d w%d (%d,%d)", t.g, t.m, t.w, t.x, t.y) end
local function escapeWarp() return warpData(S.SaveBlock1.lastHealLocation + 8) end
local function healWarp() return warpData(S.SaveBlock1.lastHealLocation) end

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes, started)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for i = 1, 300 do
    F.idle(1)
    if i == 2 and started then started() end
    if hasControl() then break end
  end
end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
  return count()
end
local function flag(id)
  local b = { 0x29 }; le16(b, id); b[#b + 1] = 0x02
  runScript(b); F.idle(10)
end

-- Setup only: a script warp; a cell past 127 is written to the pending warp as the s16 it is.
local function warp(t, x, y, tag)
  local b = { 0x39, t.g, t.m, 0xFF }; le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b, (x > 127 or y > 127) and function()
    if F.rs8(S.sWarpDestination) == t.g and F.rs8(S.sWarpDestination + 1) == t.m then
      F.w16(S.sWarpDestination + 4, x); F.w16(S.sWarpDestination + 6, y)
    end
  end or nil)
  for _ = 1, 600 do
    F.idle(4)
    if at(t, x, y) and hasControl() then F.idle(40); return true end
  end
  F.L("  warp " .. tag .. " missed: " .. where())
  F.shot(tag .. "_warp_missed")
  return false
end
local function through(dir, dest, tag)
  for _ = 1, 6 do
    F.press(dir, 16)
    for i = 1, 120 do
      if mapIs(dest) and hasControl() then F.idle(20); return true end
      if i % 20 == 0 and not mapIs(dest) and not hasControl() and F.ow() then F.press("B", 2) else F.idle(2) end
    end
  end
  F.shot(tag .. "_nowarp")
  return false
end

local function inBag() return F.cb2() == (S.CB2_BagMenuRun & ~1) end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function qtyKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function ropeFirst(qty)
  local ptr = pocketPtr(POCKET_ITEMS)
  for s = 0, F.pocketCap(POCKET_ITEMS) - 1 do F.w16(ptr + s * 4, 0); F.w16(ptr + s * 4 + 2, qtyKey()) end
  F.w16(ptr, ITEM_ESCAPE_ROPE); F.w16(ptr + 2, qty ~ qtyKey())
end
local function inPartyMenu()
  local c = F.cb2()
  return c == (S.CB2_UpdatePartyMenu & ~1) or c == (S.CB2_InitPartyMenu & ~1)
    or c == (S.CB2_PartyMenuFromStartMenu & ~1)
end
local function settle(from, tag)
  for _ = 1, 600 do
    if not mapIs(from) and hasControl() then break end
    F.idle(2)
  end
  local ok = awaitControl(600)
  F.idle(40)
  F.shot(tag .. "_landed")
  return ok
end

-- The Escape Rope from the Bag. A refusal is paged with A and the Bag closed with B.
local function escapeRope(tag)
  local from = { g = F.grp(), m = F.mapn() }
  F.w8(S.gBagPosition + 5, POCKET_ITEMS)
  F.w16(S.gBagPosition + 8 + POCKET_ITEMS * 2, 0)
  F.w16(S.gBagPosition + 18 + POCKET_ITEMS * 2, 0)
  awaitControl(300)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then return false end
  F.press("A", 2)
  for _ = 1, 150 do if inBag() then break end; F.idle(2) end
  F.idle(40)
  F.press("A", 2); F.idle(40)
  F.press("A", 2); F.idle(90)
  F.shot(tag .. "_after_use")
  for _ = 1, 60 do
    if F.ow() then break end
    if not inBag() then F.idle(10) else F.press(_ % 3 == 0 and "B" or "A", 2); F.idle(20) end
  end
  return settle(from, tag)
end

-- A field move from the lead's party actions; YES to the exit prompt, B through a refusal.
local function fieldMove(row, tag, confirm)
  local from = { g = F.grp(), m = F.mapn() }
  awaitControl(300)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then return false end
  F.press("A", 3)
  for _ = 1, 240 do F.idle(4); if inPartyMenu() then break end end
  F.idle(40)
  F.press("A", 3); F.idle(50)
  for _ = 1, row do F.press("Down", 2); F.idle(12) end
  F.shot(tag .. "_actions")
  F.press("A", 3); F.idle(60)
  F.shot(tag .. "_after_move")
  for _ = 1, 30 do
    if not inPartyMenu() then break end
    if confirm then F.press("Up", 2); F.idle(6); F.press("A", 2); F.idle(30)
    else F.press("B", 2); F.idle(20) end
  end
  return settle(from, tag)
end

local function walkable(tag)
  local x0, y0 = F.pos()
  for _, pair in ipairs({ { "Left", "Right" }, { "Right", "Left" }, { "Up", "Down" }, { "Down", "Up" } }) do
    local g, m = F.grp(), F.mapn()
    if F.step(pair[1]) then
      local moved = F.grp() == g and F.mapn() == m
      F.step(pair[2])
      local x, y = F.pos()
      if moved and x == x0 and y == y0 then return true end
    end
  end
  F.shot(tag .. "_stuck")
  return false
end
local function landing(tag, t, x, y)
  F.L(string.format("  %s: landed %s escape=%s", tag, where(), fmtWarp(escapeWarp())))
  F.check(tag .. ": lands at " .. string.format("%d/%d (%d,%d)", t.g, t.m, x, y), at(t, x, y), where())
  F.check(tag .. ": no crash screen", not F.crashScreen())
  F.check(tag .. ": the landing is walkable ground", walkable(tag))
end
local function stays(tag, t, x, y)
  F.L(string.format("  %s: after the try %s", tag, where()))
  F.check(tag .. ": refused, the player stays at " .. string.format("(%d,%d)", x, y), at(t, x, y), where())
  F.check(tag .. ": control returns", awaitControl(300))
  F.check(tag .. ": no crash screen", not F.crashScreen())
end


-- ---- save, soft reset, Continue ------------------------------------------------------------------
local USM_ICO_SAVE, SENTINEL = 7, 0xFFFF
local KANTO, JOHTO, HOENN = 1, 2, 3
local function region() return F.r8(F.sb2() + S.SaveBlock2.currentRegion) end
local function snapshot()
  local x, y = F.pos()
  return { g = F.grp(), m = F.mapn(), x = x, y = y, region = region(), escape = fmtWarp(escapeWarp()),
    heal = fmtWarp(healWarp()), count = count(), money = F.r32(F.sb1() + S.SaveBlock1.money) ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey) }
end
local function fmtSnap(s)
  return string.format("%d/%d (%d,%d) region=%d escape=%s heal=%s party=%d money=%d", s.g, s.m, s.x, s.y, s.region, s.escape, s.heal, s.count, s.money)
end
local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  awaitControl(300)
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
local function saveContinue(tag)
  awaitControl(300)
  local before = snapshot()
  local status = driveSave()
  F.check(tag .. ": saved from the Start menu", status == "done", status)
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
  F.idle(60)
  local booted = F.boot(nil, true)
  F.idle(30)
  F.check(tag .. ": continued to the field", booted and not F.crashScreen())
  if not booted then return false end
  awaitControl(600)
  local after = snapshot()
  F.L("  " .. tag .. " saved     " .. fmtSnap(before))
  F.L("  " .. tag .. " continued " .. fmtSnap(after))
  F.shot(tag .. "_continued")
  F.check(tag .. ": same map and tile after Continue", after.g == before.g and after.m == before.m
    and after.x == before.x and after.y == before.y, fmtSnap(after))
  F.check(tag .. ": same region, escape warp, heal point, party and money", after.region == before.region
    and after.escape == before.escape and after.heal == before.heal and after.count == before.count
    and after.money == before.money, fmtSnap(after))
  F.check(tag .. ": control returns", awaitControl(600))
  F.check(tag .. ": the tile is walkable ground", walkable(tag))
  return true
end

local SPOTS = {
  { "route27", { g = 98, m = 4 }, 131, 10, JOHTO },
  { "lighthouse", { g = 88, m = 5 }, 150, 10, JOHTO },
  { "route23", { g = 37, m = 42 }, 11, 133, KANTO },
  { "route17", { g = 37, m = 35 }, 6, 131, KANTO },
  { "kindle_road", { g = 37, m = 45 }, 1, 131, KANTO },
  { "route111", { g = 0, m = 26 }, 24, 130, HOENN },
  { "route119", { g = 0, m = 34 }, 18, 136, HOENN },
  { "underpass", { g = 24, m = 98 }, 131, 8, HOENN },
}

-- The Town Map, registered and opened with SELECT; returns the region map's section and cursor.
local ITEM_TOWN_MAP = 713
local function townMap(tag)
  awaitControl(300)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_TOWN_MAP)
  F.press("Select", 2)
  local seen = nil
  for i = 1, 600 do
    local rm = F.r32(S.sRegionMap)
    if not F.ow() and rm >= 0x02000000 and rm < 0x02040000 and i > 120 then
      F.idle(60)
      rm = F.r32(S.sRegionMap)
      seen = { sec = F.r16(rm), x = F.r16(rm + 0x54), y = F.r16(rm + 0x56) }
      F.shot(tag .. "_townmap")
      break
    end
    if F.ow() and i % 20 == 0 then F.press("A", 2) else F.idle(2) end
  end
  for _ = 1, 40 do
    if hasControl() then break end
    F.press("B", 2); F.idle(20)
  end
  awaitControl(600)
  return seen
end

local function want(name) return not ONLY or ONLY == name end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  for _, id in ipairs({ 0xDCF, 0x51, 0xA4B, 0x63F8, 0x94F, 0x95F, 0x63FC, 0x63FD, 0x948, 0x61E5 }) do flag(id) end
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  createMon(SPECIES_ABRA, 30, { MOVE_TELEPORT, MOVE_DIG })
  ropeFirst(20)
  do local b = { 0x44 }; le16(b, ITEM_TOWN_MAP); le16(b, 1); b[#b + 1] = 0x02; runScript(b); F.idle(10) end
  awaitControl(300)
  F.check("setup: an Abra with Teleport and Dig", count() == 1, "party=" .. count())
  F.L("  setup: heal=" .. fmtWarp(healWarp()) .. " escape=" .. fmtWarp(escapeWarp()))

  if want("route23_gate") then
    F.w8(F.sb2() + S.SaveBlock2.currentRegion, KANTO)
    local ok = warp(ROUTE23, 8, 152, "route23") and through("Down", GATE22N, "gate")
    F.check("route23_gate: walked from Route 23 (8,152) into the gate", ok, where())
    if ok then
      local e = escapeWarp()
      F.L("  route23_gate: escape=" .. fmtWarp(e))
      F.check("route23_gate: the escape warp names Route 23's gate door column",
        e.g == ROUTE23.g and e.m == ROUTE23.m and e.x == 8 and (e.y == 153 or e.y == 153 - 256), fmtWarp(e))
      local px, py = F.pos()
      local a = townMap("gate_stored")
      local base = F.sb1() + S.SaveBlock1.lastHealLocation + 8
      local storedY = F.rs16(base + 6)
      F.w16(base + 6, 153)   -- control only: the value an s16 setter would have stored
      local b = townMap("gate_control")
      F.w16(base + 6, storedY & 0xFFFF)
      local fa = a and string.format("sec=%d cursor=(%d,%d)", a.sec, a.x, a.y) or "no map"
      local fb = b and string.format("sec=%d cursor=(%d,%d)", b.sec, b.x, b.y) or "no map"
      F.L("  route23_gate town map: stored y=" .. storedY .. " " .. fa .. "; with y=153 " .. fb)
      F.check("route23_gate: the Town Map opens in the gate", a ~= nil and b ~= nil, fa .. " / " .. fb)
      F.check("route23_gate: the Town Map cursor is the same as with the correct escape y",
        a and b and a.sec == b.sec and a.x == b.x and a.y == b.y, fa .. " / " .. fb)
      F.check("route23_gate: control returns after the Town Map", awaitControl(300) and at(GATE22N, px, py), where())
      escapeRope("gate_rope"); stays("route23_gate rope", GATE22N, px, py)
      fieldMove(ROW_TELEPORT, "gate_teleport"); stays("route23_gate teleport", GATE22N, px, py)
      fieldMove(ROW_DIG, "gate_dig"); stays("route23_gate dig", GATE22N, px, py)
    end
  end

  if want("underpass") then
    F.w8(F.sb2() + S.SaveBlock2.currentRegion, HOENN)
    local ok = warp(ROUTE114, 29, 6, "route114") and through("Up", FOSSIL_HOUSE, "fossil_house")
    F.check("underpass: walked from Route 114 into the Fossil Maniac's house", ok, where())
    F.L("  underpass: escape=" .. fmtWarp(escapeWarp()))
    if ok and warp(UNDERPASS, 130, 10, "underpass") then
      F.check("underpass rope: the Bag returned to the field", escapeRope("underpass_rope"), where())
      landing("underpass rope", ROUTE114, 29, 6)
    end
    ok = warp(ROUTE114, 29, 7, "route114b") and F.step("Up") and through("Up", FOSSIL_HOUSE, "fossil_house2")
    if ok and warp(UNDERPASS, 131, 9, "underpass2") then
      F.check("underpass dig: the party menu returned to the field", fieldMove(ROW_DIG, "underpass_dig", true), where())
      landing("underpass dig", ROUTE114, 29, 6)
    end
  end

  if want("lighthouse") then
    F.w8(F.sb2() + S.SaveBlock2.currentRegion, JOHTO)
    if warp(LIGHTHOUSE, 150, 10, "lighthouse") then
      escapeRope("lighthouse_rope"); stays("lighthouse rope", LIGHTHOUSE, 150, 10)
      fieldMove(ROW_TELEPORT, "lighthouse_teleport"); stays("lighthouse teleport", LIGHTHOUSE, 150, 10)
    else
      F.check("lighthouse: reached (150,10)", false, where())
    end
  end

  if want("route27") then
    F.w8(F.sb2() + S.SaveBlock2.currentRegion, JOHTO)
    do local b = { 0x9F }; le16(b, HEAL_LOCATION_GOLDENROD_CITY); b[#b + 1] = 0x02; runScript(b); F.idle(10) end
    if warp(ROUTE27, 131, 10, "route27") then
      escapeRope("route27_rope"); stays("route27 rope", ROUTE27, 131, 10)
      fieldMove(ROW_DIG, "route27_dig"); stays("route27 dig", ROUTE27, 131, 10)
      local h = healWarp()
      F.L("  route27: heal=" .. fmtWarp(h))
      F.check("route27 teleport: the party menu returned to the field", fieldMove(ROW_TELEPORT, "route27_teleport", true), where())
      F.L("  route27 teleport: landed " .. where())
      F.check("route27 teleport: lands in Goldenrod City", mapIs(GOLDENROD) and mapIs(h), where())
      F.check("route27 teleport: no crash screen", not F.crashScreen())
      F.check("route27 teleport: the landing is walkable ground", walkable("route27_teleport"))
    else
      F.check("route27: reached (131,10)", false, where())
    end
  end
  if want("savecontinue") then
    for _, spot in ipairs(SPOTS) do
      local tag, t, x, y, r = spot[1], spot[2], spot[3], spot[4], spot[5]
      F.w8(F.sb2() + S.SaveBlock2.currentRegion, r)
      if warp(t, x, y, "sc_" .. tag) and F.check(tag .. ": standing on ground past 127", walkable("sc_" .. tag), where()) then
        saveContinue("sc_" .. tag)
      else
        F.check(tag .. ": reached " .. string.format("(%d,%d)", x, y), false, where())
      end
    end
  end

  if want("gate_exit") then
    F.w8(F.sb2() + S.SaveBlock2.currentRegion, KANTO)
    local ok = warp(ROUTE23, 8, 152, "gx_route23") and through("Down", GATE22N, "gx_gate")
    F.check("gate_exit: walked from Route 23 into the gate", ok, where())
    if ok then
      saveContinue("gate_exit_save")
      ok = F.route({ { 7, 2 } }, "gx_walk") and through("Up", ROUTE23, "gx_out")
      F.check("gate_exit: walked out of the gate's north door", ok, where())
      F.check("gate_exit: arrives on Route 23's door at (8,153)", at(ROUTE23, 8, 153), where())
      F.check("gate_exit: a step north from the door works", F.step("Up") and at(ROUTE23, 8, 152), where())
      F.check("gate_exit: no crash screen", not F.crashScreen())
    end
  end
  F.finish()
end)
