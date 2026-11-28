-- The move relearner's contest hearts against every prompt, mashed (5fac7e7f4d).
--
-- The Yes/No box (BG0 22..26 x 8..11 plus its frame) sits on top of the heart sprites (x 200..232,
-- y 52..76), so the hearts hide while a confirmation is up and come back when the list returns.
-- SummaryRelearnPrompts walks each prompt once from the summary pages. This suite checks the same
-- rule on every frame while seeded streams of A, B, Start, Select, L, R and the D-pad run through the
-- list, the teach prompt, the replacement and stop-learning prompts, the give-up prompt and the
-- forget-move summary screen, from the summary relearner (both pages) and from the scripted
-- relearners in Hoenn (Fallarbor), Johto (Blackthorn) and Kanto (Two Island).
--
-- Per-frame oracle while CB2_MoveRelearnerMain runs: no heart is visible on the battle-info page;
-- none while a Yes/No is up (the give-up task, or LearnMove parked on a wait state); on the list
-- all 16 show for a move on the contest page and none for Cancel; and the 16 heart animations for a
-- move are the same every time the list shows that move (no stale hearts from the previous move).
-- Also: two Bs leave the summary relearner, while B at the scripted give-up prompt answers No and
-- keeps the list; a Magikarp with nothing to relearn opens no relearner from its summary; no crash
-- screen, the frame counter keeps running, control returns and the party's Pokemon are the same.
--
-- PW_RHM_SEED=<n> reseeds the mashes, PW_RHM_ONLY=<text> runs matching sections, PW_RHM_FRAMES=<n>
-- sets each mash's length (default 6000 frames in the summary, 2500 per scripted relearner, talking
-- to the relearner again after each lesson), PW_RHM_TRACE=1 logs every summary mash key.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "RelearnerHeartsMash")

local HUB = 100
local REGION_KANTO, REGION_JOHTO, REGION_HOENN = 1, 2, 3
local ITEM_TINY_MUSHROOM, ITEM_HEART_SCALE = 137, 152
local SPECIES_CHARIZARD, SPECIES_MAGIKARP = 6, 129
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local SCRIPT_BUF = S.gStringVar4 + 960
local RELEARN_SCRIPT, RELEARN_PSS_BATTLE, RELEARN_PSS_CONTEST = 1, 2, 3
local LIST_CANCEL = 0xFFFFFFFE
local YESNO_STATES = { [3] = true, [7] = true, [10] = true } -- PROMPT_2, ASK_REPLACEMENT_3, REFUSE_REPLACE_3
local SEED = tonumber(os.getenv("PW_RHM_SEED") or "") or 1155
local ONLY = os.getenv("PW_RHM_ONLY")
local FRAMES = tonumber(os.getenv("PW_RHM_FRAMES") or "")
local TRACE = os.getenv("PW_RHM_TRACE")
local KEYS = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }

local function wanted(tag) return not ONLY or tag:find(ONLY, 1, true) ~= nil end

local rngState = SEED
local function rnd(n)
  rngState = (rngState * 1103515245 + 12345) & 0x7FFFFFFF
  return rngState % n
end

-- ---- per-frame oracle -------------------------------------------------------------------------
local stats = { frames = 0, list = 0, yesno = 0, contest = 0, patterns = 0, bad = 0 }
local patterns, firstBad = {}, {}
local monitorTag = "setup"

local function taskBase(i) return S.gTasks + i * S.Task.stride end
local function heartState(p)
  local vis, anims = 0, {}
  for i = 0, 15 do
    local sp = S.gSprites + F.r8(p + i) * S.Sprite.stride
    if (F.r8(sp + S.Sprite.inUse) & 5) == 1 then vis = vis + 1 end
    anims[#anims + 1] = F.r8(sp + S.Sprite.animNum)
  end
  return vis, table.concat(anims, "")
end
local function bad(kind, detail)
  stats.bad = stats.bad + 1
  if not firstBad[kind] then
    firstBad[kind] = true
    F.check(monitorTag .. ": " .. kind, false, detail)
    F.shot(monitorTag .. "_" .. kind:gsub("%W+", "_"))
  end
end
local function monitor()
  if F.cb2() ~= S.CB2_MoveRelearnerMain then return end
  local p = F.r32(S.sMoveRelearnerStruct)
  if p < 0x02000000 or p >= 0x02040000 then return end
  local t = taskBase(F.r8(p + S.MoveRelearner.numMenuChoices - 1))
  if F.r8(t + S.Task.isActive) == 0 then return end
  local fn = F.r32(t + S.Task.func) & ~1
  local state, cat = F.r16(t + S.Task.data), F.r16(t + S.Task.data + 8)
  local vis, anims = heartState(p)
  stats.frames = stats.frames + 1
  if cat == 0 and vis ~= 0 then bad("hearts on the battle page", "vis=" .. vis .. " state=" .. state) end
  if fn == S.Task_MoveRelearner_Giveup_Answer or (fn == S.Task_MoveRelearner_LearnMove and YESNO_STATES[state]) then
    stats.yesno = stats.yesno + 1
    if vis ~= 0 then bad("hearts under a Yes/No", string.format("vis=%d state=%d cat=%d give-up=%s", vis, state, cat,
      tostring(fn == S.Task_MoveRelearner_Giveup_Answer))) end
  elseif fn == S.Task_MoveRelearner_HandleInput then
    stats.list = stats.list + 1
    local idx = F.r16(S.sMoveRelearnerScrollState) + F.r16(S.sMoveRelearnerScrollState + 2)
    local id = F.r32(p + S.MoveRelearner.menuItems + idx * S.MoveRelearner.menuItemStride + 4)
    local want = (cat == 1 and id ~= LIST_CANCEL) and 16 or 0
    if vis ~= want then bad("list hearts", string.format("vis=%d want=%d move=%d cat=%d", vis, want, id, cat)) end
    if cat == 1 and id ~= LIST_CANCEL then
      stats.contest = stats.contest + 1
      if not patterns[id] then patterns[id] = anims; stats.patterns = stats.patterns + 1
      elseif patterns[id] ~= anims then bad("stale hearts", string.format("move=%d had %s now %s", id, patterns[id], anims)) end
    end
  end
end

local function frame(keys) joypad.set(keys or {}); emu.frameadvance(); monitor() end
local function idle(n) for _ = 1, n do frame() end end
local function press(k, n) for _ = 1, n or 2 do frame({ [k] = true }) end end
local function tap(k, n) press(k, 2); idle(n or 40) end

-- ---- helpers ----------------------------------------------------------------------------------
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(b)
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(30)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function addItem(id, n) runScript({ 0x44, id & 0xFF, id >> 8, n, 0, 0x02 }) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function setParty()
  local fa = F.sb1() + S.SaveBlock1.flags + (0x948 // 8)
  F.w8(fa, F.r8(fa) | (1 << (0x948 % 8))) -- FLAG_SYS_POKEMON_GET: the Start menu's party icon
  for off = 0, 6 * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
  createMon(SPECIES_CHARIZARD, 50, { 10, 45, 52, 108 })
  createMon(SPECIES_MAGIKARP, 5, { 150 })
end
local function identity()
  local t = { F.r8(S.gPartiesCount) }
  for i = 0, 5 do t[#t + 1] = string.format("%08X", F.r32(S.gParties + i * S.Pokemon.size)) end
  return table.concat(t, ",")
end
local function warpToCoords(grp, map, x, y, tag)
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(grp)); F.spin(d(map))
    F.press("A", 2)
    for _ = 1, 400 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      local px, py = F.pos()
      if F.ow() and F.grp() == grp and F.mapn() == map and px == x and py == y then F.idle(120); return true end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end
local function textSpeed(v)
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | v)
end
local function mainTask()
  local p = F.r32(S.sMoveRelearnerStruct)
  if p == 0 then return nil end
  return taskBase(F.r8(p + S.MoveRelearner.numMenuChoices - 1)), p
end
local function taskIs(fn)
  local t = mainTask()
  return t ~= nil and F.cb2() == S.CB2_MoveRelearnerMain and (F.r32(t + S.Task.func) & ~1) == fn
end
local function waitFor(pred, n)
  for _ = 1, n do if pred() then return true end; frame() end
  return pred()
end
local function visibleHearts()
  local _, p = mainTask()
  if not p then return -1 end
  return (heartState(p))
end
local vblank0
local function alive(tag)
  local v = F.r32(S.gMain + 0x20)
  F.idle(4)
  local ok = F.r32(S.gMain + 0x20) ~= v and not F.crashScreen()
  F.check(tag .. ": no crash screen and the frame counter runs", ok, tostring(F.crashScreen()))
  return ok
end

-- ---- summary relearner ------------------------------------------------------------------------
local summaryCB2
local function openSummaryRelearner()
  F.press("Start", 2); F.idle(360)
  if not F.selectStartIcon(1) then F.shot("no_party_icon") end
  F.idle(30)
  F.press("A", 2); F.idle(360); F.press("A", 2); F.idle(360); F.press("A", 2); F.idle(360)
  F.press("Right", 2); F.idle(360); F.press("Right", 2); F.idle(360)
  F.press("Start", 2); F.idle(360)
  local ok = taskIs(S.Task_MoveRelearner_HandleInput)
  if not ok then F.shot("summary_open_failed") end
  return ok
end
local function backToField()
  for _ = 1, 150 do
    if hasControl() then return true end
    local t = mainTask()
    local st = t and F.r16(t + S.Task.data)
    if taskIs(S.Task_MoveRelearner_Giveup_Answer) then F.press("A", 2)
    elseif taskIs(S.Task_MoveRelearner_LearnMove) and st == 10 then F.press("A", 2) -- stop learning: Yes
    elseif taskIs(S.Task_MoveRelearner_LearnMove) and not YESNO_STATES[st] then F.press("A", 2) -- page a message
    else F.press("B", 2) end
    F.idle(40)
  end
  return hasControl()
end

local function summarySection()
  monitorTag = "summary"
  textSpeed(0)
  local before = identity()
  if not F.check("summary: battle page opens the relearner", openSummaryRelearner() and F.r8(S.gRelearnMode) == RELEARN_PSS_BATTLE) then return end
  F.shot("summary_battle_list")
  -- Two Bs leave; the summary must still be the one we came from.
  tap("B", 30); waitFor(function() return taskIs(S.Task_MoveRelearner_Giveup_Answer) end, 1200)
  F.check("summary: first B asks", taskIs(S.Task_MoveRelearner_Giveup_Answer) and visibleHearts() == 0)
  tap("B", 300)
  summaryCB2 = F.cb2()
  F.check("summary: second B leaves the relearner for the summary", F.r32(S.sMoveRelearnerStruct) == 0
    and summaryCB2 ~= S.CB2_MoveRelearnerMain and summaryCB2 ~= S.CB2_UpdatePartyMenu and not F.ow(), string.format("cb2=%08X", summaryCB2))
  -- The Magikarp below has nothing to relearn: its moves page opens nothing.
  tap("Down", 300); tap("Start", 300)
  F.check("summary: no relearner for a Pokemon with nothing to relearn", F.r32(S.sMoveRelearnerStruct) == 0 and F.cb2() == summaryCB2)
  F.shot("summary_magikarp_start")
  tap("Up", 300); tap("Start", 300)
  F.check("summary: back on the Charizard the relearner opens", taskIs(S.Task_MoveRelearner_HandleInput))
  tap("Right", 120)
  F.check("summary: contest page shows hearts", visibleHearts() == 16, "vis=" .. visibleHearts())
  F.shot("summary_contest_list")

  local budget = FRAMES or 6000
  local f, reentries, inRelearner = 0, 0, 0
  while f < budget do
    local c = F.cb2()
    if c == S.CB2_MoveRelearnerMain or c == summaryCB2 then
      if c == S.CB2_MoveRelearnerMain then inRelearner = inRelearner + 1 end
      local k = KEYS[rnd(#KEYS) + 1]
      -- B in the plain summary page leaves for the party menu; keep it rarer there.
      if c == summaryCB2 and k == "B" and rnd(4) ~= 0 then k = "Start" end
      if TRACE then F.L(string.format("  k f=%d cb2=%08X %s", f, c, k)) end
      press(k, 2); idle(rnd(24))
      f = f + 2
    elseif c ~= S.CB2_Overworld and c ~= S.CB2_UpdatePartyMenu and waitFor(function()
        local n = F.cb2(); return n == S.CB2_MoveRelearnerMain or n == summaryCB2 end, 600) then
      f = f + 1 -- a screen in transition (the summary's init, a fade)
    else
      monitorTag = "summary"
      if F.reportCrash("summary_mash") then return end
      if TRACE then
        for i = 1, 40 do
          F.L(string.format("  recover %d cb2=%08X state=%d vbl=%d", i, F.cb2(), F.r8(S.gMain + 0x438), F.r32(S.gMain + 0x20)))
          F.idle(10)
        end
        client.savestate(F.out .. "stuck.ss")
      end
      if not backToField() then F.check("summary: recovered to the field during the mash", false, string.format("cb2=%08X", c)); return end
      reentries = reentries + 1
      if reentries > 25 then break end
      openSummaryRelearner()
      f = f + 400
    end
    if F.reportCrash("summary_mash") then return end
  end
  F.L(string.format("  summary mash: %d frames, %d relearner samples, %d re-entries", f, inRelearner, reentries))
  F.shot("summary_mash_end")
  alive("summary")
  F.check("summary: control returns after the mash", backToField())
  F.check("summary: the party's Pokemon are the same", identity() == before)
  F.check("summary: the mash spent time in the relearner", inRelearner > 200, "samples=" .. inRelearner)
end

-- ---- scripted relearners ----------------------------------------------------------------------
local HOUSES = {
  { name = "fallarbor", region = REGION_HOENN, group = 5, map = 5, x = 4, y = 5, item = ITEM_HEART_SCALE, give = 6, storage = true },
  { name = "blackthorn", region = REGION_JOHTO, group = 94, map = 3, x = 7, y = 5, item = ITEM_HEART_SCALE, give = 6 },
  { name = "two_island", region = REGION_KANTO, group = 65, map = 1, x = 7, y = 6, item = ITEM_TINY_MUSHROOM, give = 12 },
}

local function enterScriptRelearner(h)
  F.face("Up"); F.press("A", 2)
  local chooser = false
  for _ = 1, 400 do
    if not F.ow() then chooser = true; break end
    F.press("A", 2); F.idle(14)
  end
  F.idle(120)
  if not chooser then return false end
  if h.storage then
    for _, k in ipairs({ "Left", "Up", "A", "A" }) do F.press(k, 2); F.idle(45) end
  else
    F.press("A", 2)
  end
  for _ = 1, 600 do
    if F.cb2() == S.CB2_MoveRelearnerMain and taskIs(S.Task_MoveRelearner_HandleInput) then F.idle(30); return true end
    if F.ow() then F.press("A", 2); F.idle(20) else F.idle(5) end
  end
  return false
end
local function leaveScript()
  for _ = 1, 400 do
    if hasControl() then F.idle(20); if hasControl() then return true end end
    if F.cb2() == S.CB2_MoveRelearnerMain then
      local t = mainTask()
      local fn = t and (F.r32(t + S.Task.func) & ~1)
      if fn == S.Task_MoveRelearner_Giveup_Answer then press("A", 2)
      elseif fn == S.Task_MoveRelearner_LearnMove and F.r16(t + S.Task.data) == 10 then press("A", 2)
      elseif fn == S.Task_MoveRelearner_LearnMove and YESNO_STATES[F.r16(t + S.Task.data)] then press("B", 2)
      elseif fn == S.Task_MoveRelearner_HandleInput then press("B", 2)
      else press("A", 2) end
      idle(30)
    else
      F.press("B", 2); F.idle(30)
    end
  end
  return hasControl()
end

local function houseSection(h)
  monitorTag = h.name
  setParty()
  addItem(h.item, h.give)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, h.region)
  F.w32(S.gCurrentRegion, h.region)
  if not F.check(h.name .. ": in front of the relearner", warpToCoords(h.group, h.map, h.x, h.y, h.name)) then return end
  textSpeed(3)
  local before = identity()
  if not F.check(h.name .. ": the move list opens", enterScriptRelearner(h) and F.r8(S.gRelearnMode) == RELEARN_SCRIPT) then
    F.shot(h.name .. "_no_list"); leaveScript(); return
  end
  tap("Right", 60)
  F.check(h.name .. ": contest page shows hearts", visibleHearts() == 16, "vis=" .. visibleHearts())
  F.shot(h.name .. "_contest_list")
  tap("B", 200)
  F.check(h.name .. ": B asks to give up, hearts hidden", taskIs(S.Task_MoveRelearner_Giveup_Answer) and visibleHearts() == 0)
  F.shot(h.name .. "_give_up_prompt")
  tap("B", 200)
  F.check(h.name .. ": B at the give-up prompt answers No and keeps the list",
    taskIs(S.Task_MoveRelearner_HandleInput) and F.r32(S.sMoveRelearnerStruct) ~= 0 and visibleHearts() == 16)
  -- Into the forget-move screen and back out with B: the stop-learning prompt must hide the hearts.
  tap("A", 120)
  waitFor(function() return taskIs(S.Task_MoveRelearner_LearnMove) and F.r16(mainTask() + S.Task.data) == 3 end, 300)
  F.check(h.name .. ": teach prompt hides the hearts", visibleHearts() == 0)
  tap("A", 60)
  for _ = 1, 12 do
    if taskIs(S.Task_MoveRelearner_LearnMove) and F.r16(mainTask() + S.Task.data) == 7 then break end
    tap("A", 60)
  end
  F.check(h.name .. ": replacement prompt hides the hearts", taskIs(S.Task_MoveRelearner_LearnMove) and visibleHearts() == 0)
  tap("A", 60)
  -- "Which move should be forgotten?" waits for a press before the summary opens.
  for _ = 1, 20 do
    if F.cb2() ~= S.CB2_MoveRelearnerMain then break end
    tap("A", 60)
  end
  idle(200)
  F.shot(h.name .. "_forget_screen")
  -- The summary takes B only once its input task runs: press until the relearner is back.
  for _ = 1, 20 do
    if F.cb2() == S.CB2_MoveRelearnerMain then break end
    press("B", 2); idle(60)
  end
  waitFor(function() return taskIs(S.Task_MoveRelearner_LearnMove) and F.r16(mainTask() + S.Task.data) == 10 end, 600)
  F.check(h.name .. ": back from the forget screen the stop prompt hides the hearts",
    taskIs(S.Task_MoveRelearner_LearnMove) and F.r16(mainTask() + S.Task.data) == 10 and visibleHearts() == 0)
  F.shot(h.name .. "_stop_prompt")
  tap("A", 60)
  for _ = 1, 10 do if taskIs(S.Task_MoveRelearner_HandleInput) then break end; tap("A", 60) end
  F.check(h.name .. ": declining returns to the contest list with hearts", taskIs(S.Task_MoveRelearner_HandleInput) and visibleHearts() == 16)

  -- A lesson or a give-up ends the script; talk again while the budget and the payment last.
  local budget = FRAMES or 2500
  local f, visits = 0, 1
  while f < budget do
    if F.cb2() == S.CB2_MoveRelearnerMain then
      press(KEYS[rnd(#KEYS) + 1], 2)
      idle(rnd(20)); f = f + 2
    elseif F.cb2() == S.CB2_MoveRelearnerMain or waitFor(function() return F.cb2() == S.CB2_MoveRelearnerMain end, 300) then
      f = f + 1
    else
      if not leaveScript() then break end
      if visits >= 6 or not enterScriptRelearner(h) then break end
      visits = visits + 1
    end
    if F.reportCrash(h.name .. "_mash") then return end
  end
  F.L(string.format("  %s mash: %d frames over %d visits", h.name, f, visits))
  alive(h.name)
  F.check(h.name .. ": control returns", leaveScript())
  F.shot(h.name .. "_end")
  F.check(h.name .. ": the party's Pokemon are the same", identity() == before)
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  F.L("  seed " .. SEED)
  setParty()
  F.check("setup: Charizard and Magikarp", F.r8(S.gPartiesCount) == 2)
  if wanted("summary") then summarySection() end
  for _, h in ipairs(HOUSES) do
    if wanted(h.name) then houseSection(h) end
  end
  F.L(string.format("  oracle: %d relearner frames, %d on the list, %d contest samples over %d moves, %d under a Yes/No, %d violations",
    stats.frames, stats.list, stats.contest, stats.patterns, stats.yesno, stats.bad))
  F.check("oracle sampled the list, the contest page and the prompts", stats.list > 100 and stats.contest > 50 and stats.yesno > 20)
  F.check("no crash", not F.crashScreen())
  F.finish()
end)
