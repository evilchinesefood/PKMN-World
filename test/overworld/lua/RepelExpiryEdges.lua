-- A Repel running out on the steps that are not plain walking: onto a warp, off a ledge, into and
-- out of Surf, and into a trainer's sight. The expiry prompt is answered with one Repel or Max
-- Repel left (Yes uses it) and with none left (the message only).
--
-- ProcessPlayerFieldInput (src/field_control_avatar.c) checks trainers before any step script, and
-- TryStartStepBasedScript runs UpdateRepelCounter after the coord, warp and step-count scripts, as
-- pokeemerald does (src/field_control_avatar.c:483-496). So a step that warps, or that a trainer
-- sees, leaves the count alone, and the next ordinary step runs it out. Each case sets
-- VAR_REPEL_STEP_COUNT to 1 and plays the step by real input:
--   warp     Route 116 (47,9), Up onto Rusturf Tunnel's entrance: no prompt, and the count is
--            still 1 inside. The first step in the tunnel offers the last Repel; Yes leaves none and
--            100 steps.
--   ledge    Route 102 (21,5), Down over the ledge with one Max Repel left: the prompt comes after
--            the player lands on (21,7), and Yes sets 250 steps.
--   surf     New Bark (24,12), A on the sea and Yes: the mount leaves the count alone, and the first
--            step on the water asks while surfing. With the count at 1 again and nothing left, the
--            jump back onto the shore leaves it alone too: CreateStopSurfingTask moves the player
--            with controls locked, as in pokeemerald (src/field_player_avatar.c:1647-1694). The
--            first step on land shows only the message.
--   trainer  Route 102 (32,17), Right into Calvin's line: his battle starts with the count still 1.
--            After it, the next step shows only the message.
-- Every case ends with control back, normal player graphics and a step that lands.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/RepelExpiryEdges.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "RepelExpiryEdges")

local HUB_GROUP = 100
local CONTEXT_RUNNING = 0
local PARTY_SIZE = 6
local SPECIES_LAPRAS = 131
local MOVE_SURF, MOVE_ICE_BEAM = 57, 58
local ITEM_REPEL, ITEM_MAX_REPEL = 114, 116
local ITEM_SURF_TOOL = 876
local POCKET_ITEMS = 0
local AVATAR_SURFING = 1 << 3
local VAR_REPEL_STEP_COUNT = 0x4021
local ROUTE116, RUSTURF, ROUTE102, NEWBARK = { 0, 31 }, { 24, 4 }, { 0, 17 }, { 75, 0 }

-- ---- helpers ---------------------------------------------------------------------------------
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
local function clearParty()
  for off = 0, PARTY_SIZE * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function surfing() return (F.r8(S.gPlayerAvatar) & AVATAR_SURFING) ~= 0 end
local function scriptRunning() return F.r8(S.sGlobalScriptContextStatus) == CONTEXT_RUNNING end
local function hasControl() return F.ow() and F.r8(S.sLockFieldControls) == 0 and not scriptRunning() end
local function inBattle() return (F.cb2() & ~1) == (S.BattleMainCB2 & ~1) end
local function where()
  local x, y = F.pos()
  return string.format("grp=%d map=%d (%d,%d) surfing=%s", F.grp(), F.mapn(), x, y, tostring(surfing()))
end
local function at(map, x, y)
  local px, py = F.pos()
  return F.grp() == map[1] and F.mapn() == map[2] and px == x and py == y
end

local function repelSteps() return F.r16(F.sb1() + S.SaveBlock1.vars + (VAR_REPEL_STEP_COUNT - 0x4000) * 2) end
local function setRepelSteps(v) F.w16(F.sb1() + S.SaveBlock1.vars + (VAR_REPEL_STEP_COUNT - 0x4000) * 2, v) end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function qtyKey() return F.r16(F.sb2() + S.SaveBlock2.encryptionKey) end
local function countItem(id)
  local n, ptr = 0, pocketPtr(POCKET_ITEMS)
  for s = 0, F.pocketCap(POCKET_ITEMS) - 1 do
    if F.r16(ptr + s * 4) == id then n = n + (F.r16(ptr + s * 4 + 2) ~ qtyKey()) end
  end
  return n
end
-- Leaves exactly `repels` Repels and `maxes` Max Repels in the Items pocket.
local function setSprays(repels, maxes)
  local ptr = pocketPtr(POCKET_ITEMS)
  for s = 0, F.pocketCap(POCKET_ITEMS) - 1 do
    local id = F.r16(ptr + s * 4)
    if id == ITEM_REPEL or id == ITEM_MAX_REPEL then F.w16(ptr + s * 4, 0); F.w16(ptr + s * 4 + 2, qtyKey()) end
  end
  if repels > 0 then addItem(ITEM_REPEL, repels) end
  if maxes > 0 then addItem(ITEM_MAX_REPEL, maxes) end
end
local function sprays() return string.format("repels=%d max=%d steps=%d", countItem(ITEM_REPEL), countItem(ITEM_MAX_REPEL),
  repelSteps()) end

-- gStringVar4 decoded far enough to read the expiry lines.
local function text()
  local out = {}
  for i = 0, 80 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    if c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c == 0x00 then out[#out + 1] = " "
    elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = "/"
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xAC then out[#out + 1] = "?"
    elseif c == 0xB0 then out[#out + 1] = "~"
    else out[#out + 1] = "." end
  end
  return table.concat(out)
end
local function clearText() for k = 0, 7 do F.w8(S.gStringVar4 + k, 0xFF) end end
local function woreOff() return text():find("^Repel's effect wore off") ~= nil end

-- Plays frames until the expiry line shows or `frames` pass. Returns where it first showed.
local function watchForExpiry(frames)
  for _ = 1, frames do
    if woreOff() then
      local x, y = F.pos()
      return { x = x, y = y, grp = F.grp(), map = F.mapn(), surfing = surfing(), text = text() }
    end
    if F.reportCrash("watch") then return nil end
    F.idle(1)
  end
end
-- Answers the expiry with A (Yes to "Use a ...?", or closing the message) until control returns,
-- then watches 90 more frames for the prompt coming back.
local function answer()
  for i = 1, 600 do
    if hasControl() then break end
    if i % 20 == 0 then F.press("A", 2) else F.idle(1) end
  end
  local ok = hasControl()
  clearText()
  local again = watchForExpiry(90)
  return ok, again == nil
end
local function settle(frames)
  for i = 1, frames or 600 do
    if hasControl() then return true end
    if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end

local function warpToCoords(map, x, y, tag)
  settle(200)
  local g, m = map[1], map[2]
  if F.grp() == g and F.mapn() == m then
    F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, HUB_GROUP, 0, tag .. "_hop")
  end
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(g)); F.spin(d(m))
    F.press("A", 2)
    for _ = 1, 400 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      if F.ow() and at(map, x, y) then
        F.idle(120)
        settle(900)
        F.L(string.format("  WARP %s ok %s", tag, where()))
        return true
      end
    end
    F.bOut(5)
  end
  F.L(string.format("  WARP %s FAILED %s", tag, where()))
  return false
end

-- One tile, released as soon as it starts: F.step holds the key long enough for a surfing player to
-- take a second tile.
local function stepOne(dir)
  local x0, y0 = F.pos()
  for _ = 1, 30 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 then F.idle(4); return true end
  end
  F.idle(4)
  return false
end

-- A follower placed by a warp stays hidden until the first step; one step off and back brings it
-- out, so each expiry happens with the follower walking.
local function stepOffAndBack(dir, back)
  return F.step(dir) and F.step(back)
end

local function checkExpiry(tag, seen, wantMap, wantX, wantY, wantSurf)
  if not F.check(tag .. ": the expiry prompt shows", seen ~= nil, where()) then return false end
  F.L(string.format("  %s: expiry at grp=%d map=%d (%d,%d) surfing=%s text=%q", tag, seen.grp, seen.map, seen.x, seen.y,
    tostring(seen.surfing), seen.text))
  F.check(tag .. ": it shows on the landing tile", seen.grp == wantMap[1] and seen.map == wantMap[2] and seen.x == wantX
    and seen.y == wantY and seen.surfing == wantSurf, string.format("(%d,%d) surfing=%s want (%d,%d) surfing=%s", seen.x,
    seen.y, tostring(seen.surfing), wantX, wantY, tostring(wantSurf)))
  return true
end
local function checkAfter(tag, ok, once, wantSteps, wantRepels, wantMaxes, wantSurf)
  F.L(string.format("  %s: after %s %s", tag, sprays(), where()))
  F.check(tag .. ": control comes back", ok, where())
  F.check(tag .. ": the prompt does not come back", once, text())
  F.check(tag .. ": the count and the Bag are right", repelSteps() == wantSteps and countItem(ITEM_REPEL) == wantRepels
    and countItem(ITEM_MAX_REPEL) == wantMaxes, string.format("%s want steps=%d repels=%d max=%d", sprays(), wantSteps,
    wantRepels, wantMaxes))
  F.check(tag .. ": the surfing state is right", surfing() == wantSurf, where())
end

local function case(name, body)
  F.L("== case " .. name .. " ==")
  local ok, err = pcall(body)
  if not ok then F.check(name .. ": ran without a Lua error", false, tostring(err)) end
  F.L(string.format("frames after %s: %d", name, emu.framecount()))
end

-- ---- cases -----------------------------------------------------------------------------------
local function caseWarp()
  local tag = "warp"
  if not F.check(tag .. ": reaches Route 116 below Rusturf Tunnel", warpToCoords(ROUTE116, 47, 9, tag), where()) then return end
  stepOffAndBack("Left", "Right")
  setSprays(1, 0); setRepelSteps(1); clearText()
  F.step("Up")
  local seen = watchForExpiry(240)
  settle(600)
  F.L(string.format("  %s: after the warp %s %s text=%q", tag, sprays(), where(), text()))
  F.check(tag .. ": the step onto the entrance warps into Rusturf Tunnel", at(RUSTURF, 4, 10), where())
  F.check(tag .. ": no expiry prompt on the warp step", seen == nil, seen and seen.text or "")
  F.check(tag .. ": the warp step leaves the count at 1", repelSteps() == 1, sprays())
  clearText()
  F.step("Up")
  seen = watchForExpiry(120)
  if checkExpiry(tag, seen, RUSTURF, 4, 9, false) then
    F.check(tag .. ": one left offers it", seen.text:find("Use a Repel%?") ~= nil, seen.text)
    local ok, once = answer()
    checkAfter(tag, ok, once, 100, 0, 0, false)
  end
  F.check(tag .. ": a step lands afterwards", F.step("Down") and at(RUSTURF, 4, 10), where())
end

local function caseLedge()
  local tag = "ledge"
  if not F.check(tag .. ": reaches Route 102 above the ledge", warpToCoords(ROUTE102, 21, 5, tag), where()) then return end
  stepOffAndBack("Up", "Down")
  setSprays(0, 1); setRepelSteps(1); clearText()
  F.step("Down")
  local seen = watchForExpiry(120)
  if checkExpiry(tag, seen, ROUTE102, 21, 7, false) then
    F.check(tag .. ": one Max Repel left offers it", seen.text:find("Use a Max Repel%?") ~= nil, seen.text)
    local ok, once = answer()
    checkAfter(tag, ok, once, 250, 0, 0, false)
  end
  F.check(tag .. ": a step lands afterwards", F.step("Left") and at(ROUTE102, 20, 7), where())
end

local function caseSurf()
  local tag = "surf"
  if not F.check(tag .. ": reaches New Bark's shore", warpToCoords(NEWBARK, 24, 12, tag), where()) then return end
  stepOffAndBack("Left", "Right")
  setSprays(1, 0); setRepelSteps(1); clearText()
  F.face("Right")
  for _ = 1, 8 do
    F.press("A", 2); F.idle(40)
    if surfing() then break end
  end
  for _ = 1, 300 do if hasControl() then break end; F.idle(1) end
  F.idle(30)
  F.L(string.format("  %s: after the mount %s %s text=%q", tag, sprays(), where(), text()))
  F.check(tag .. ": Surf mounts onto (25,12)", surfing() and at(NEWBARK, 25, 12) and hasControl(), where())
  F.check(tag .. ": the mount leaves the count at 1", repelSteps() == 1 and not woreOff(), sprays() .. " " .. text())
  clearText()
  stepOne("Right")
  local seen = watchForExpiry(120)
  if checkExpiry(tag .. "_water", seen, NEWBARK, 26, 12, true) then
    F.check(tag .. "_water: one left offers it", seen.text:find("Use a Repel%?") ~= nil, seen.text)
    local ok, once = answer()
    checkAfter(tag .. "_water", ok, once, 100, 0, 0, true)
  end

  local tag2 = "surf_dismount"
  stepOne("Left"); F.idle(20)
  F.check(tag2 .. ": back beside the shore", at(NEWBARK, 25, 12) and surfing() and hasControl(), where())
  setRepelSteps(1); clearText()
  stepOne("Left")
  seen = watchForExpiry(120)
  settle(300)
  F.check(tag2 .. ": the dismount lands on the shore", at(NEWBARK, 24, 12) and not surfing() and hasControl(), where())
  F.check(tag2 .. ": the dismount jump leaves the count at 1", seen == nil and repelSteps() == 1,
    sprays() .. " " .. (seen and seen.text or ""))
  clearText()
  stepOne("Left")
  seen = watchForExpiry(120)
  if checkExpiry(tag2, seen, NEWBARK, 23, 12, false) then
    F.check(tag2 .. ": none left shows only the message", seen.text:find("Use") == nil, seen.text)
    local ok, once = answer()
    checkAfter(tag2, ok, once, 0, 0, 0, false)
  end
  F.check(tag2 .. ": a step lands afterwards", stepOne("Right") and at(NEWBARK, 24, 12), where())
end

local function fightThrough(tag)
  for i = 1, 30000 do
    if F.ow() and hasControl() and not inBattle() then return true end
    if inBattle() then F.w8(S.gActionSelectionCursor, 0); F.w8(S.gMoveSelectionCursor, 0) end
    if i % 300 == 0 and F.reportCrash(tag .. "_battle") then return false end
    if i % 12 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.shot(tag .. "_stuck")
  F.L(string.format("  %s stuck: cb2=%08X ow=%s lock=%d script=%s battle=%s text=%q", tag, F.cb2(), tostring(F.ow()),
    F.r8(S.sLockFieldControls), tostring(scriptRunning()), tostring(inBattle()), text()))
  return false
end

local function caseTrainer()
  local tag = "trainer"
  if not F.check(tag .. ": reaches Route 102 beside Calvin's line", warpToCoords(ROUTE102, 32, 17, tag), where()) then return end
  stepOffAndBack("Left", "Right")
  setSprays(0, 0); setRepelSteps(1); clearText()
  F.step("Right")
  local battled = false
  for i = 1, 1500 do
    if inBattle() then battled = true; break end
    if woreOff() then break end
    if i % 20 == 0 and not hasControl() then F.press("A", 2) else F.idle(1) end
  end
  F.check(tag .. ": Calvin's battle starts", battled, where() .. " " .. text())
  F.check(tag .. ": the sighted step leaves the count at 1", repelSteps() == 1, sprays())
  if battled then F.check(tag .. ": the battle is won", fightThrough(tag), where()) end
  settle(900)
  F.L(string.format("  %s: after the battle %s %s", tag, sprays(), where()))
  F.check(tag .. ": still at 1 after the battle", repelSteps() == 1, sprays())
  local x, y = F.pos()
  clearText()
  F.step("Left")
  local seen = watchForExpiry(120)
  if checkExpiry(tag, seen, ROUTE102, x - 1, y, false) then
    F.check(tag .. ": none left shows only the message", seen.text:find("Use") == nil, seen.text)
    local ok, once = answer()
    checkAfter(tag, ok, once, 0, 0, 0, false)
  end
  F.check(tag .. ": a step lands afterwards", F.step("Right"), where())
end

local CASES = { warp = caseWarp, ledge = caseLedge, surf = caseSurf, trainer = caseTrainer }
local ORDER = { "warp", "ledge", "surf", "trainer" }

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  clearParty()
  F.check("a Lapras leads", createMon(SPECIES_LAPRAS, 100, { MOVE_SURF, MOVE_ICE_BEAM }) == 1)
  addItem(ITEM_SURF_TOOL, 1)
  local run = ORDER
  local pick = os.getenv("PW_REPEL_CASE")
  if pick then run = {} for n in pick:gmatch("[^,]+") do run[#run + 1] = n end end
  for _, name in ipairs(run) do
    F.check("case " .. name .. " exists", CASES[name] ~= nil)
    if CASES[name] then case(name, CASES[name]) end
    if F.reportCrash(name .. "_end") then break end
  end
  F.finish()
end)
