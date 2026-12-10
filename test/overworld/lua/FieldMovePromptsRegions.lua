-- The field move prompts in each region, by real input: Cut, Rock Smash, Strength, Surf and
-- Waterfall in Hoenn, Kanto and Johto, Dive and surfacing in Hoenn, Headbutt and Whirlpool in Johto.
-- Debug setup warps the player beside the obstacle, builds the party and sets or clears the badges
-- and the tool items (and the Johto Headbutt flag); every prompt is opened by A in front of the obstacle and answered with A
-- (YES) or B (NO), and every message is paged with B.
--
-- States per obstacle:
--   locked  the other two regions hold all their badges, this region none, no tool item; a party
--           that can use the move gets the refusal (no region's badges open another's obstacles)
--   tool    no badge anywhere, the move's tool item in the Bag: the question (answered NO)
--   nomon   this region's badges only; the only Pokemon, a Magikarp, gets the refusal
--   ready   this region's badges only and a Mew that can use every move leads: the question with
--           YES as the default, NO leaves the obstacle as it was, YES prints the used line and
--           the move happens
-- Each line the game prints is read from gStringVar4 and compared with the line the scripts
-- define, and the YES/NO window must open at the same place, with the cursor on YES, in every
-- region. The ready prompt is shot with the YES/NO box up.
--
-- Knobs (runner --env): PW_FMP_ONLY=<text> runs the obstacles whose tag contains it.
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FieldMovePromptsRegions.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "FieldMovePromptsRegions")

local HUB_GROUP = 100
local CONTEXT_RUNNING = 0
local PARTY_SIZE = 6
local SPECIES_MEW, SPECIES_MAGIKARP = 151, 129
local MOVE_CUT, MOVE_SURF, MOVE_STRENGTH, MOVE_HEADBUTT = 15, 57, 70, 29
local TOOLS = { 875, 876, 877, 878, 879, 880 } -- ITEM_CUT_TOOL .. ITEM_DIVE_TOOL
local AVATAR_SURFING, AVATAR_UNDERWATER = 1 << 3, 1 << 4
local SYSTEM_FLAGS = 0x948
local FLAG_JOHTO_BASE = 0x6000
local FLAG_GET_HEADBUTT = 0x6000 + 0x8A
local ONLY = os.getenv("PW_FMP_ONLY")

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
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
  return F.r8(S.gPartiesCount)
end
local function addItem(id, qty) runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }) end
local function removeItem(id, qty) runScript({ 0x45, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }) end
local function flagAddr(n)
  if n >= FLAG_JOHTO_BASE then return F.sb3() + S.SaveBlock3.johtoFlags + (n - FLAG_JOHTO_BASE) // 8 end
  return F.sb1() + S.SaveBlock1.flags + n // 8
end
local function setFlag(n, on)
  local a = flagAddr(n)
  if on then F.w8(a, F.r8(a) | (1 << (n % 8))) else F.w8(a, F.r8(a) & ~(1 << (n % 8))) end
end
local function setRegion(r) F.w32(S.gCurrentRegion, r); F.w8(F.sb2() + S.SaveBlock2.currentRegion, r) end
local BADGE1 = { [1] = 0xA40 + 0x0B, [2] = FLAG_JOHTO_BASE + 0x3F8, [3] = SYSTEM_FLAGS + 0x7 } -- Kanto, Johto, Hoenn
-- Each region's eight badges on or off: `which(r)` says, per region, whether it is badged.
local function badges(which)
  for r = 1, 3 do for i = 0, 7 do setFlag(BADGE1[r] + i, which(r)) end end
end
local function none() return false end
local function tools(on)
  for _, id in ipairs(TOOLS) do
    if on then if F.itemCount(id) == 0 then addItem(id, 1) end else while F.itemCount(id) > 0 do removeItem(id, 1) end end
  end
end

-- Party: slot 0 is the Magikarp; the Mew is kept aside and put in slot 1 for the ready state.
local karpBytes, mewBytes
local function partySlot(i) return S.gParties + i * S.Pokemon.size end
local function snap(i) local t = {}; for k = 0, S.Pokemon.size - 1, 4 do t[k] = F.r32(partySlot(i) + k) end; return t end
local function put(i, bytes) for k = 0, S.Pokemon.size - 1, 4 do F.w32(partySlot(i) + k, bytes and bytes[k] or 0) end end
-- "mew": the Mew leads and the Magikarp follows; "karp": the Magikarp alone.
local function party(which)
  if which == "mew" then put(0, mewBytes); put(1, karpBytes); F.w8(S.gPartiesCount, 2)
  else put(0, karpBytes); put(1, nil); F.w8(S.gPartiesCount, 1) end
end

local function decode(addr, max)
  local out = {}
  for i = 0, (max or 400) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAC then out[#out + 1] = "?"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xAE then out[#out + 1] = "-"
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xB0 then out[#out + 1] = "..."
    elseif c == 0x1B then out[#out + 1] = "e"
    elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    else out[#out + 1] = string.format("<%02X>", c) end
  end
  return table.concat(out)
end

local function avatar() return F.r8(S.gPlayerAvatar) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function awaitControl(budget)
  local calm = 0
  for i = 1, budget or 900 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 10 then return true end
    if calm == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end
local DIRCODE = { Down = 1, Up = 2, Left = 3, Right = 4 }
local function facing() return F.r8(S.gObjectEvents + S.ObjectEvent.stride * F.r8(S.gPlayerAvatar + 5) + 0x18) & 0x0F end
-- Turn toward the obstacle and confirm the turn took: a surfer just off a warp or a party change
-- can miss the first press.
local function faceDir(dir)
  for _ = 1, 6 do
    F.face(dir)
    if facing() == DIRCODE[dir] then return true end
    F.idle(20)
  end
  return facing() == DIRCODE[dir]
end
local function yesNoLive() return F.taskLive(S.Task_HandleYesNoInput) end
local function yesNoWindow()
  local id = F.r8(S.sYesNoWindowId)
  if id == 0xFF then return nil end
  local w = S.gWindows + id * S.Window.stride
  return string.format("%d,%d %dx%d", F.r8(w + S.Window.tilemapLeft), F.r8(w + S.Window.tilemapTop),
    F.r8(w + S.Window.width), F.r8(w + S.Window.height))
end

-- Press `first` (A) in front of the obstacle, then page every message with B. At a YES/NO box,
-- `answer` ("A" for YES, "B" for NO) is pressed once. Returns the lines printed (in order, no
-- repeats), whether a YES/NO box opened, its window and its cursor when it opened.
local function interact(tag, answer, budget, first)
  local lines, last = {}, nil
  local yn, ynWin, ynCursor, answered = false, nil, nil, false
  F.w8(S.gStringVar4, 0xFF)
  -- A bump into the obstacle (F.face) must finish before A is read.
  local still = 0
  for _ = 1, 120 do
    still = (hasControl() and F.r8(S.gPlayerAvatar + S.PlayerAvatar.tileTransitionState) == 0) and still + 1 or 0
    if still >= 8 then break end
    F.idle(1)
  end
  local px, py = F.pos()
  F.L(string.format("  %s start: (%d,%d) facing=%d avatar=%02X", tag, px, py, facing(), avatar()))
  F.press(first or "A", 2)
  local calm = 0
  for i = 1, budget or 1500 do
    local s = decode(S.gStringVar4)
    if s ~= "" and s ~= last then lines[#lines + 1] = s; last = s end
    if yesNoLive() and not answered then
      if not yn then
        F.idle(20)
        yn, ynWin, ynCursor = true, yesNoWindow(), F.mcur()
        F.shot(tag .. "_yesno")
      end
      F.press(answer or "B", 2); answered = true
    end
    calm = (hasControl() and i > 20) and calm + 1 or 0
    if calm >= 20 then break end
    if i % 60 == 0 and F.reportCrash(tag) then break end
    -- Page messages only while a script runs. Before the YES/NO is answered, page with the key
    -- that answers it, so a press that lands on the box's first frame gives the intended answer.
    if not hasControl() and not yesNoLive() and i % 30 == 15 then
      F.press(answered and "B" or (answer or "B"), 2)
    else
      F.idle(1)
    end
  end
  F.L(string.format("  %s lines: %s", tag, table.concat(lines, " | ")))
  return lines, yn, ynWin, ynCursor
end

local function has(lines, want)
  for _, l in ipairs(lines) do if l:find(want, 1, true) then return true end end
  return false
end

local function warpToCoords(g, m, x, y, tag)
  local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
  for _ = 1, 4 do
    awaitControl(600)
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
        F.idle(60)
        while F.taskLive(S.Task_MapNamePopUpWindow) do F.idle(1) end
        awaitControl(900)
        F.L(string.format("  WARP %s ok (%d,%d) avatar=%02X", tag, px, py, avatar()))
        return true
      end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end

local function objAt(x, y)
  for i = 1, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.rs16(o + S.ObjectEvent.x) - 7 == x and F.rs16(o + S.ObjectEvent.y) - 7 == y then return true end
  end
  return false
end

local CANT = {
  cut = "This tree looks like it can be CUT down!",
  smash = "It's a rugged rock, but a POKeMON may be able to smash it.",
  strength = "It's a big boulder, but a POKeMON may be able to push it aside.",
  waterfall = "A wall of water is crashing down with a mighty roar.",
  dive = "The sea is deep here. A POKeMON may be able to go underwater.",
  surface = "Light is filtering down from above. A POKeMON may be able to surface.",
  headbutt = "It's a small tree, but a wild POKeMON may be living within.",
  whirlpool = "The water is swirling and spinning around with a mighty roar.",
}
local ASK = {
  cut = "Would you like to CUT it?",
  smash = "This rock appears to be breakable. Would you like to use ROCK SMASH?",
  strength = "Would you like to use STRENGTH?",
  surf = "The water is dyed a deep blue... Would you like to SURF?",
  waterfall = "It's a large waterfall. Would you like to use WATERFALL?",
  dive = "The sea is deep here. Would you like to use DIVE?",
  surface = "Light is filtering down from above. Would you like to use DIVE?",
}
local USED = {
  cut = "Mew used Cut!", smash = "Mew used Rock Smash!", strength = "Mew used STRENGTH!",
  surf = "Mew used SURF!", waterfall = "Mew used WATERFALL.", dive = "Mew used DIVE.", surface = "Mew used DIVE.",
  headbutt = "Mew used Headbutt!",
}

local TOOL = { cut = true, smash = true, strength = true, surf = true, waterfall = true, dive = true, surface = true }
local yesNoSeen = {}

-- One obstacle through the three states.
local function obstacle(o)
  local tag = o.tag
  local function place()
    if o.g and not warpToCoords(o.g, o.m, o.x, o.y, tag) then return false end
    setRegion(o.region)
    if o.prep then o.prep() end
    if o.face then F.check(tag .. ": facing the obstacle", faceDir(o.face)) end
    return true
  end
  -- A locked Surf, Dive or surfacing is silent: the game never starts their scripts without the
  -- badge or the tool (as in pokeemerald), while a Pokemon short is told so, except for Surf.
  local function refused(state, lines, yn, silent)
    if CANT[o.kind] and not silent then
      -- The question of CUT and STRENGTH opens with the refusal's own words, so the refusal is
      -- the line without the question and without a YES/NO box.
      F.check(tag .. " " .. state .. ": the cannot-use line and no question",
        has(lines, CANT[o.kind]) and not (ASK[o.kind] and has(lines, ASK[o.kind])) and not yn, table.concat(lines, " | "))
    else
      F.check(tag .. " " .. state .. ": nothing happens", #lines == 0 and not yn, table.concat(lines, " | "))
    end
  end
  local mine = function(r) return r == o.region end
  -- locked: the other two regions fully badged, this one bare, no tool, a party that can use it
  badges(function(r) return r ~= o.region end); tools(false); setFlag(FLAG_GET_HEADBUTT, false)
  party("mew")
  if not F.check(tag .. ": placed", place()) then return end
  local lines, yn = interact(tag .. "_locked", "B", nil, o.key)
  refused("locked by the other regions' badges", lines, yn, o.kind == "surf" or o.kind == "dive" or o.kind == "surface")
  F.check(tag .. " locked: control returns", awaitControl(300))
  -- tool: no badge anywhere, the move's tool item in the Bag: the question, answered NO
  if TOOL[o.kind] then
    badges(none); tools(true)
    if o.face then F.check(tag .. ": facing the obstacle", faceDir(o.face)) end
    local cur
    lines, yn, _, cur = interact(tag .. "_tool", "B", nil, o.key)
    F.check(tag .. " tool item, no badge: the question with YES selected", has(lines, ASK[o.kind]) and yn and cur == 0,
      table.concat(lines, " | "))
    F.check(tag .. " tool item: NO leaves it as it was", awaitControl(300) and (not o.intact or o.intact()))
    tools(false)
  end
  -- nomon: this region's badges only, only the Magikarp
  party("karp"); badges(mine); setFlag(FLAG_GET_HEADBUTT, true)
  if o.face then F.check(tag .. ": facing the obstacle", faceDir(o.face)) end
  lines, yn = interact(tag .. "_nomon", "B", nil, o.key)
  if o.kind == "whirlpool" then
    -- pokemonHnS data/scripts/field_move_scripts.inc:479-481 gates the whirlpool on the badge
    -- alone (its party check is commented out); this game keeps that.
    F.check(tag .. " no Pokemon: the whirlpool still carries the player, as in pokemonHnS", #lines == 0 and o.done(),
      table.concat(lines, " | "))
    if not place() then return end
  else
    refused("no Pokemon", lines, yn, o.kind == "surf")
  end
  F.check(tag .. " no Pokemon: control returns", awaitControl(300))
  -- ready: this region's badges only, the Mew leads
  party("mew")
  if o.face then F.check(tag .. ": facing the obstacle", faceDir(o.face)) end
  if ASK[o.kind] then
    local yn, win, cur
    lines, yn, win, cur = interact(tag .. "_no", "B", nil, o.key)
    F.check(tag .. " ready: the question", has(lines, ASK[o.kind]), table.concat(lines, " | "))
    F.check(tag .. " ready: a YES/NO box opens with YES selected", yn and cur == 0, string.format("box=%s cursor=%s", tostring(win), tostring(cur)))
    if win then yesNoSeen[#yesNoSeen + 1] = { tag = tag, win = win } end
    F.check(tag .. " ready: NO leaves it as it was", awaitControl(300) and (not o.intact or o.intact()))
    if o.face then F.check(tag .. ": facing the obstacle", faceDir(o.face)) end
    lines = interact(tag .. "_yes", "A", 2400, o.key)
    F.check(tag .. " ready: YES prints the used line", has(lines, USED[o.kind]), table.concat(lines, " | "))
  else
    lines = interact(tag .. "_ready", "A", 2400)
    if USED[o.kind] then
      F.check(tag .. " ready: the used line", has(lines, USED[o.kind]), table.concat(lines, " | "))
    end
  end
  if o.done then F.check(tag .. " ready: the move happened", o.done()) end
  F.shot(tag .. "_after")
  F.check(tag .. " ready: control returns", awaitControl(900))
  if F.reportCrash(tag) then F.check(tag .. ": no crash screen", false) end
end

local function surfing() return (avatar() & AVATAR_SURFING) ~= 0 end
local function underwater() return (avatar() & AVATAR_UNDERWATER) ~= 0 end
local function ys() return select(2, F.pos()) end

local OBSTACLES = {
  -- Hoenn
  { tag = "hoenn_cut", kind = "cut", region = 3, g = 0, m = 31, x = 32, y = 11, face = "Up",
    intact = function() return objAt(32, 10) end, done = function() return not objAt(32, 10) end },
  { tag = "hoenn_smash", kind = "smash", region = 3, g = 0, m = 26, x = 18, y = 102, face = "Up",
    intact = function() return objAt(18, 101) end, done = function() return not objAt(18, 101) end },
  { tag = "hoenn_strength", kind = "strength", region = 3, g = 24, m = 14, x = 10, y = 16, face = "Up",
    intact = function() return objAt(10, 15) end },
  { tag = "hoenn_surf", kind = "surf", region = 3, g = 0, m = 0, x = 20, y = 2, face = "Down",
    intact = function() return not surfing() end, done = surfing },
  { tag = "hoenn_waterfall", kind = "waterfall", region = 3, g = 0, m = 34, x = 17, y = 29, face = "Up",
    prep = function() for _ = 1, 8 do if not F.step("Up") then break end end end,
    intact = function() return surfing() end, done = function() return surfing() and ys() < 25 end },
  { tag = "hoenn_dive", kind = "dive", region = 3, g = 0, m = 39, x = 10, y = 5,
    intact = function() return surfing() and F.mapn() == 39 end, done = function() return underwater() end },
  -- Chained: the dive above leaves the player underwater, where B asks to surface.
  { tag = "hoenn_surface", kind = "surface", region = 3, key = "B",
    intact = function() return underwater() end, done = function() return surfing() and F.mapn() == 39 end },
  -- Kanto
  { tag = "kanto_cut", kind = "cut", region = 1, g = 37, m = 20, x = 16, y = 63, face = "Up",
    intact = function() return objAt(16, 62) end, done = function() return not objAt(16, 62) end },
  { tag = "kanto_smash", kind = "smash", region = 1, g = 35, m = 72, x = 7, y = 20, face = "Down",
    intact = function() return objAt(7, 21) end, done = function() return not objAt(7, 21) end },
  { tag = "kanto_strength", kind = "strength", region = 1, g = 45, m = 7, x = 11, y = 7, face = "Up",
    intact = function() return objAt(11, 6) end },
  { tag = "kanto_surf", kind = "surf", region = 1, g = 37, m = 0, x = 11, y = 18, face = "Left",
    intact = function() return not surfing() end, done = surfing },
  { tag = "kanto_waterfall", kind = "waterfall", region = 1, g = 37, m = 47, x = 11, y = 26, face = "Up",
    prep = function() for _ = 1, 8 do if not F.step("Up") then break end end end,
    intact = function() return surfing() end },
  -- Johto
  { tag = "johto_cut", kind = "cut", region = 2, g = 80, m = 3, x = 32, y = 41, face = "Up",
    intact = function() return objAt(32, 40) end, done = function() return not objAt(32, 40) end },
  { tag = "johto_smash", kind = "smash", region = 2, g = 87, m = 1, x = 16, y = 14, face = "Up",
    intact = function() return objAt(16, 13) end, done = function() return not objAt(16, 13) end },
  { tag = "johto_strength", kind = "strength", region = 2, g = 82, m = 3, x = 12, y = 11, face = "Left",
    intact = function() return objAt(11, 11) end },
  { tag = "johto_surf", kind = "surf", region = 2, g = 75, m = 0, x = 24, y = 12, face = "Right",
    intact = function() return not surfing() end, done = surfing },
  { tag = "johto_waterfall", kind = "waterfall", region = 2, g = 89, m = 1, x = 50, y = 35, face = "Up",
    prep = function() for _ = 1, 8 do if not F.step("Up") then break end end end,
    intact = function() return surfing() end },
  { tag = "johto_headbutt", kind = "headbutt", region = 2, g = 75, m = 2, x = 28, y = 13, face = "Up" },
  { tag = "johto_whirlpool", kind = "whirlpool", region = 2, g = 87, m = 2, x = 16, y = 41, face = "Right",
    done = function() return select(1, F.pos()) == 19 end },
}

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.w8(F.sb2() + S.SaveBlock2.optionsU16, (F.r8(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3) -- instant text
  F.check("a Magikarp first", createMon(SPECIES_MAGIKARP, 20, { 150 }) == 1)
  F.check("a Mew second", createMon(SPECIES_MEW, 60, { MOVE_CUT, MOVE_SURF, MOVE_STRENGTH, MOVE_HEADBUTT }) == 2)
  karpBytes, mewBytes = snap(0), snap(1)
  setFlag(SYSTEM_FLAGS, true)
  F.w16(F.sb1() + S.SaveBlock1.vars + (0x4021 - 0x4000) * 2, 9999) -- VAR_REPEL_STEP_COUNT
  for _, o in ipairs(OBSTACLES) do
    if not ONLY or o.tag:find(ONLY, 1, true) then
      F.L("== " .. o.tag .. " ==")
      local ok, err = pcall(obstacle, o)
      if not ok then F.check(o.tag .. ": ran without a Lua error", false, tostring(err)) end
      awaitControl(600)
    end
  end
  -- Every ready prompt's YES/NO box opened at the same place.
  local first = yesNoSeen[1]
  for _, s in ipairs(yesNoSeen) do
    F.check(s.tag .. ": YES/NO box where the first region's was", s.win == first.win, s.win .. " vs " .. first.win .. " (" .. first.tag .. ")")
  end
  F.finish()
end)
