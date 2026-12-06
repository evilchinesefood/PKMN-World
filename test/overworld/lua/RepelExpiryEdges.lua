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
-- RepelExpiryEdgesSuper (stress pass 19, lane headbutt2) plays the same four cases with one Super
-- Repel left ("Use a Super Repel?", Yes sets 200 steps), then answers no on the hub's 2F: NO on the
-- Yes/No box with one Super Repel left, and B on the spray menu ("Use another?") with a Repel and a
-- Super Repel. The count stays 0, the Bag keeps both, and three more steps bring no prompt.
--
-- RepelForcedMoves sets the count to 1 and plays a forced move by real input: Shoal Cave's ice,
-- Rocket Hideout B2F's spin tiles, Sootopolis Gym's slide, Route 119's muddy slope down and up,
-- Route 134's current while surfing, three Jagged Pass ledges in a row (count 2) and the hub's
-- escalator. TryStartStepBasedScript skips UpdateRepelCounter on a forced move (pokefirered's
-- guard), so the prompt must never show on a forced tile or mid-move: the forced moves run their
-- course, and the first ordinary step afterwards shows the prompt on its own tile. Yes then gives
-- control back with 100 steps.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/RepelExpiryEdges.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local ROW = os.getenv("PW_CASE_NAME") or "RepelExpiryEdges"
local F = require("lib").new(S, ROW)

local HUB_GROUP = 100
local CONTEXT_RUNNING = 0
local PARTY_SIZE = 6
local SPECIES_LAPRAS = 131
local MOVE_SURF, MOVE_ICE_BEAM = 57, 58
local ITEM_REPEL, ITEM_SUPER_REPEL, ITEM_MAX_REPEL = 114, 115, 116
-- RepelExpiryEdgesSuper plays the warp, ledge and surf cases with one Super Repel left instead.
local SUPER = ROW == "RepelExpiryEdgesSuper"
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
-- Leaves exactly `repels` Repels, `maxes` Max Repels and `supers` Super Repels in the Items pocket.
-- In RepelExpiryEdgesSuper a case's one Repel or Max Repel becomes one Super Repel.
local function setSprays(repels, maxes, supers)
  supers = supers or 0
  if SUPER and repels + maxes == 1 and supers == 0 then repels, maxes, supers = 0, 0, 1 end
  local ptr = pocketPtr(POCKET_ITEMS)
  for s = 0, F.pocketCap(POCKET_ITEMS) - 1 do
    local id = F.r16(ptr + s * 4)
    if id == ITEM_REPEL or id == ITEM_SUPER_REPEL or id == ITEM_MAX_REPEL then F.w16(ptr + s * 4, 0); F.w16(ptr + s * 4 + 2, qtyKey()) end
  end
  if repels > 0 then addItem(ITEM_REPEL, repels) end
  if supers > 0 then addItem(ITEM_SUPER_REPEL, supers) end
  if maxes > 0 then addItem(ITEM_MAX_REPEL, maxes) end
end
local function sprays() return string.format("repels=%d super=%d max=%d steps=%d", countItem(ITEM_REPEL),
  countItem(ITEM_SUPER_REPEL), countItem(ITEM_MAX_REPEL), repelSteps()) end
-- What a case's "one left" offers and leaves, by row.
local function offer(name) return SUPER and "Use a Super Repel%?" or ("Use a " .. name .. "%?") end
local function stepsFor(n) return SUPER and 200 or n end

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
local function checkAfter(tag, ok, once, wantSteps, wantRepels, wantMaxes, wantSurf, wantSupers)
  wantSupers = wantSupers or 0
  F.L(string.format("  %s: after %s %s", tag, sprays(), where()))
  F.check(tag .. ": control comes back", ok, where())
  F.check(tag .. ": the prompt does not come back", once, text())
  F.check(tag .. ": the count and the Bag are right", repelSteps() == wantSteps and countItem(ITEM_REPEL) == wantRepels
    and countItem(ITEM_MAX_REPEL) == wantMaxes and countItem(ITEM_SUPER_REPEL) == wantSupers,
    string.format("%s want steps=%d repels=%d super=%d max=%d", sprays(), wantSteps, wantRepels, wantSupers, wantMaxes))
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
    F.check(tag .. ": one left offers it", seen.text:find(offer("Repel")) ~= nil, seen.text)
    local ok, once = answer()
    checkAfter(tag, ok, once, stepsFor(100), 0, 0, false)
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
    F.check(tag .. ": one Max Repel left offers it", seen.text:find(offer("Max Repel")) ~= nil, seen.text)
    local ok, once = answer()
    checkAfter(tag, ok, once, stepsFor(250), 0, 0, false)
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
    F.check(tag .. "_water: one left offers it", seen.text:find(offer("Repel")) ~= nil, seen.text)
    local ok, once = answer()
    checkAfter(tag .. "_water", ok, once, stepsFor(100), 0, 0, true)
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


-- ---- No to the prompt -------------------------------------------------------------------------
local function taskLive(fn)
  for i = 0, S.Task.count - 1 do
    local t = S.gTasks + i * S.Task.stride
    if F.r8(t + S.Task.isActive) ~= 0 and (F.r32(t + S.Task.func) & ~1) == (fn & ~1) then return true end
  end
  return false
end
-- Declines whatever the expiry put up: NO on the Yes/No box (Down, A), B on the spray menu.
local function decline(tag)
  local how
  for i = 1, 600 do
    if taskLive(S.Task_HandleYesNoInput) then
      F.idle(10); F.shot(tag .. "_yesno"); F.press("Down", 2); F.idle(10); F.press("A", 2); how = "yesno"; break
    end
    if taskLive(S.Task_HandleMultichoiceInput) then
      F.idle(10); F.shot(tag .. "_menu"); F.press("B", 2); how = "menu"; break
    end
    if hasControl() then break end
    if i % 30 == 0 and not taskLive(S.Task_HandleYesNoInput) then F.press("A", 2) else F.idle(1) end
  end
  local ok = settle(600)
  clearText()
  return how, ok, watchForExpiry(90) == nil
end
-- The hub's 2F (no wild Pokemon, nothing behind the player): one spray left (or a Repel and a Super
-- Repel) and the answer is no. The count stays 0, the Bag keeps them, and three more steps bring
-- nothing back.
local HUB_2F_ROW = { 100, 1 }
local function caseNo(tag, repels, supers, wantHow)
  if not F.check(tag .. ": reaches the hub's 2F", warpToCoords(HUB_2F_ROW, 4, 4, tag), where()) then return end
  stepOffAndBack("Left", "Right")
  setSprays(repels, 0, supers); setRepelSteps(1); clearText()
  F.step("Right")
  local seen = watchForExpiry(120)
  if not checkExpiry(tag, seen, HUB_2F_ROW, 5, 4, false) then return end
  local how, ok, once = decline(tag)
  F.L(string.format("  %s: declined by %s, %s %s", tag, tostring(how), sprays(), where()))
  F.check(tag .. ": the expiry asks (" .. wantHow .. ")", how == wantHow, tostring(how) .. " " .. seen.text)
  checkAfter(tag, ok, once, 0, repels, 0, false, supers)
  local quiet, steps = true, {}
  for _, dir in ipairs({ "Right", "Right", "Right" }) do
    clearText()
    local moved = stepOne(dir)
    local back = watchForExpiry(60)
    steps[#steps + 1] = string.format("%s:%s%s", dir, moved and "moved" or "stuck", back and "+prompt" or "")
    if not moved or back then quiet = false end
  end
  F.check(tag .. ": three more steps bring no prompt and keep the sprays", quiet and repelSteps() == 0
    and countItem(ITEM_REPEL) == repels and countItem(ITEM_SUPER_REPEL) == supers,
    table.concat(steps, " ") .. " " .. sprays() .. " " .. where())
end
local function caseNoOne() caseNo(SUPER and "no_super" or "no_one", SUPER and 0 or 1, SUPER and 1 or 0, "yesno") end
local function caseNoMenu() caseNo("no_menu", 1, 1, "menu") end

-- ---- forced movement -------------------------------------------------------------------------
local function gridAt(x, y)
  local w = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  return F.r16(F.r32(S.gBackupMapLayout + S.BackupMapLayout.map) + ((x + 7) + (y + 7) * w) * 2)
end
local function behaviorAt(x, y)
  local id = gridAt(x, y) & S.Metatiles.idMask
  local layout = F.r32(S.gMapHeader + S.MapHeader.mapLayout)
  local split = (F.r8(layout + S.MapLayout.isFrlg) ~= 0 or F.r8(layout + S.MapLayout.isJohto) ~= 0)
    and S.Metatiles.inPrimaryFrlg or S.Metatiles.inPrimary
  local ts, idx = F.r32(layout + S.MapLayout.primaryTileset), id
  if id >= split then ts, idx = F.r32(layout + S.MapLayout.secondaryTileset), id - split end
  local attrs = F.r32(ts + S.Tileset.metatileAttributes)
  if (F.r8(ts + S.Tileset.flags1) & S.Tileset.hasFrlgAttributesBit) ~= 0 then
    return F.r32(attrs + idx * 4) & S.Metatiles.behaviorMaskFrlg
  end
  return F.r16(attrs + idx * 2) & S.Metatiles.behaviorMask
end
-- MetatileBehavior_IsForcedMovementTile's set (src/metatile_behavior.c): waterfall, ice, walk/slide,
-- currents, spin tiles, the secret base mats, muddy slope and cracked floor.
local FORCED = { [19] = true, [32] = true, [187] = true, [188] = true, [208] = true, [210] = true }
for b = 64, 72 do FORCED[b] = true end
for b = 80, 87 do FORCED[b] = true end
local function forcedTile(b) return FORCED[b] == true end
local AVATAR_FORCED_MOVE = 1 << 6
-- Holds dir until the player leaves the tile, then plays frames until the player has stood still
-- with control for 20 frames, recording every tile entered and where the expiry first showed.
local function play(dir, log, seenRef, frames)
  local x0, y0 = F.pos()
  for _ = 1, 30 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 or woreOff() then break end
  end
  local still, lx, ly = 0, x0, y0
  for _ = 1, frames or 600 do
    local x, y = F.pos()
    if (x ~= lx or y ~= ly) and (x ~= 0 or y ~= 0) then
      log[#log + 1] = string.format("(%d,%d)%s", x, y, forcedTile(behaviorAt(x, y)) and "f" or "")
      lx, ly, still = x, y, 0
    end
    if woreOff() and not seenRef.seen then
      seenRef.seen = { x = x, y = y, b = behaviorAt(x, y), forced = (F.r8(S.gPlayerAvatar) & AVATAR_FORCED_MOVE) ~= 0,
        text = text(), surfing = surfing() }
      return
    end
    if hasControl() then still = still + 1 else still = 0 end
    if still >= 20 then return end
    F.idle(1)
  end
end


-- One forced-movement case: the count at 1, then each input in turn. The prompt must show once, on
-- a tile that is not a forced-movement tile and with no forced move running; the forced moves must
-- run their course (the tiles entered match `path`), and Yes afterwards must give control back.
local SHOAL_ICE, ROCKET_B2F, SOOTO_GYM, ROUTE119, ROUTE134, JAGGED, HUB, HUB_2F =
  { 24, 83 }, { 35, 43 }, { 15, 0 }, { 0, 34 }, { 0, 49 }, { 24, 13 }, { 100, 0 }, { 100, 1 }
local function caseForced(c)
  local tag = c.tag
  if not F.check(tag .. ": reaches the start", warpToCoords(c.map, c.x, c.y, tag), where()) then return end
  if c.setup and not F.check(tag .. ": set up", c.setup(), where()) then return end
  setSprays(1, 0); setRepelSteps(c.count or 1); clearText()
  local log, ref = {}, {}
  for i, dir in ipairs(c.inputs) do
    play(dir, log, ref)
    if ref.seen then
      F.L(string.format("  %s: prompt after input %d (%s)", tag, i, dir))
      break
    end
  end
  F.L(string.format("  %s: path %s, %s %s", tag, table.concat(log, " "), sprays(), where()))
  local seen = ref.seen
  if not F.check(tag .. ": the expiry prompt shows", seen ~= nil, where()) then F.shot(tag .. "_noprompt"); return end
  F.L(string.format("  %s: expiry at (%d,%d) mb=%d forcedMove=%s surfing=%s text=%q", tag, seen.x, seen.y, seen.b,
    tostring(seen.forced), tostring(seen.surfing), seen.text))
  F.shot(tag .. "_prompt")
  F.check(tag .. ": the forced moves ran their course", table.concat(log, " ") == c.path, table.concat(log, " "))
  F.check(tag .. ": it shows on " .. string.format("(%d,%d)", c.at[1], c.at[2]) .. ", off the forced tiles",
    seen.x == c.at[1] and seen.y == c.at[2] and not forcedTile(seen.b) and not seen.forced,
    string.format("(%d,%d) mb=%d forcedMove=%s", seen.x, seen.y, seen.b, tostring(seen.forced)))
  local ok, once = answer()
  checkAfter(tag, ok, once, 100, 0, 0, c.surf == true)
  local x, y = F.pos()
  F.check(tag .. ": the player stays on the prompt's tile", x == seen.x and y == seen.y, where())
  if c.last then F.check(tag .. ": a step lands afterwards", stepOne(c.last), where()) end
end

local function surfFromHere(dir)
  F.face(dir)
  for _ = 1, 8 do
    F.press("A", 2); F.idle(40)
    if surfing() then break end
  end
  for _ = 1, 600 do if hasControl() then break end; F.idle(1) end
  F.idle(60)
  return surfing() and hasControl()
end
local FORCED_CASES = {
  -- Shoal Cave's ice room: up the ice from (4,7) to the wall, back down onto (4,7), then a step.
  { tag = "ice", map = SHOAL_ICE, x = 4, y = 7, inputs = { "Up", "Down", "Right" },
    path = "(4,6)f (4,5)f (4,4)f (4,3)f (4,2)f (4,3)f (4,4)f (4,5)f (4,6)f (4,7) (5,7)", at = { 5, 7 }, last = "Left" },
  -- Rocket Hideout B2F: onto a spin-right tile, carried along row 6, then a step.
  { tag = "spin", map = ROCKET_B2F, x = 2, y = 6, inputs = { "Right", "Right" },
    path = "(3,6)f (4,6) (5,6) (6,6) (7,6) (8,6)", at = { 8, 6 }, last = "Left" },
  -- Sootopolis Gym 1F: down the slide from (8,3) to (8,6), then a step.
  { tag = "slide", map = SOOTO_GYM, x = 8, y = 3, inputs = { "Down", "Down" }, path = "(8,4)f (8,5)f (8,6) (8,7)",
    at = { 8, 7 }, last = "Up" },
  -- Route 119's muddy slope on foot: down it from (6,53), then up it from (6,56) and back.
  { tag = "muddy_down", map = ROUTE119, x = 6, y = 53, inputs = { "Down", "Right" }, path = "(6,54)f (6,55)f (6,56) (7,56)",
    at = { 7, 56 }, last = "Left" },
  { tag = "muddy_up", map = ROUTE119, x = 6, y = 56, inputs = { "Up", "Right" }, path = "(6,55)f (6,56) (7,56)",
    at = { 7, 56 }, last = "Left" },
  -- Route 134: surf onto the westward current at (27,4), ride it to (24,4), then step onto it again
  -- and ride back, then a step up.
  { tag = "current", map = ROUTE134, x = 28, y = 4, setup = function() return surfFromHere("Left") end,
    inputs = { "Right", "Up" }, path = "(25,4)f (24,4) (24,3)", at = { 24, 3 }, surf = true, last = "Down" },
  -- Jagged Pass: Down over three ledges in a row from (14,8), out of the hiker's sight.
  { tag = "ledge_chain", map = JAGGED, x = 14, y = 8, count = 2, inputs = { "Down", "Down", "Down" },
    path = "(14,9) (14,10) (14,11) (14,12)", at = { 14, 12 }, last = "Down" },
  -- The hub's up escalator to 2F, then a step.
  { tag = "escalator", map = HUB, x = 2, y = 14, inputs = { "Left", "Right" }, path = "(1,14) (1,6) (2,6) (3,6)",
    at = { 3, 6 }, last = "Left" },
}
local FORCED_BY_TAG = {}
for _, c in ipairs(FORCED_CASES) do FORCED_BY_TAG[c.tag] = c end

local CASES = { warp = caseWarp, ledge = caseLedge, surf = caseSurf, trainer = caseTrainer, no = caseNoOne, no_menu = caseNoMenu }
for tag, c in pairs(FORCED_BY_TAG) do CASES[tag] = function() caseForced(c) end end
local ORDERS = {
  RepelExpiryEdges = { "warp", "ledge", "surf", "trainer" },
  RepelExpiryEdgesSuper = { "warp", "ledge", "surf", "trainer", "no", "no_menu" },
  RepelForcedMoves = { "ice", "spin", "slide", "muddy_down", "muddy_up", "current", "ledge_chain", "escalator" },
}
local ORDER = ORDERS[ROW] or ORDERS.RepelExpiryEdges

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
