-- The eight Hoenn gym leaders open their first battle with a mugshot, played on the real ROM
-- (stress pass 21, lane battlehud3, #1226).
--
-- GetTrainerBattleTransition (src/battle_setup.c) returns B_TRANSITION_MUGSHOT for a trainer with
-- a mugshot colour. The Kanto and Johto leaders have one, chosen by the leader's type; Emerald's
-- leaders had none. The owner chose to give the Hoenn leaders one by the same rule (the colour of
-- the Kanto or Johto leader of the same type): Roxanne green (Brock), Brawly yellow (Chuck),
-- Wattson yellow (Lt. Surge), Flannery yellow (Blaine), Norman pink (Whitney), Winona blue
-- (Falkner), Tate & Liza pink (Sabrina), Juan blue (Misty).
--
-- For each leader the suite warps in front of the leader and talks to them with A. It checks that
-- the leader's own first battle starts, that the transition task runs the mugshot (id 12), that
-- the band's palette is the colour above (BG palette 15 against the mugshot palette table in ROM),
-- that the leader's picture slides in and stays on screen, and that the battle is won and the
-- field comes back. One shot per leader when both pictures are in place (`<leader>_mugshot`), or
-- 20 frames into any other transition after its intro (`<leader>_transition`), and one of the battle.
--
-- Setup gives a Snorlax and a Weezing by script and every badge, clears the hide flags of Wattson
-- and Norman, sets Norman's gym to his battle just before his warp, and warps. The talk, the intro
-- text and the transition are real input; once the battle has begun the foes' HP is set to 0 and
-- the outcome to a win.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "HoennLeaderMugshots")

local B_TRANSITION_MUGSHOT = 12 -- include/battle_transition.h
local B_OUTCOME_WON = 1
local MUGSHOT_STATE_WHITE_FADE = 6 -- sMugshot_Funcs: both pictures are in place
local TRAINER_FLAGS_START = 0x500
local FLAG_HIDE_PETALBURG_GYM_NORMAN, FLAG_HIDE_MAUVILLE_GYM_WATTSON = 0x304, 0x391
local VAR_PETALBURG_GYM_STATE, NORMAN_BATTLE_STATE = 0x4085, 6
local COLOR = { PURPLE = 1, GREEN = 2, PINK = 3, BLUE = 4, YELLOW = 5, RED = 6 } -- enum MugshotColor
local SPRITE_X, SPRITE_X2 = 0x20, 0x24 -- include/sprite.h struct Sprite

-- name, trainer id, colour, map group, map number, the tile below the leader.
local LEADERS = {
  { "roxanne",       265, "GREEN",  11, 3,  5,  3 },
  { "brawly",        266, "YELLOW",  3, 3,  4,  4 },
  { "wattson",       267, "YELLOW", 10, 0,  5,  3 },
  { "flannery",      268, "YELLOW",  4, 1, 13, 10 },
  { "norman",        269, "PINK",    8, 1,  4,  3 },
  { "winona",        270, "BLUE",   12, 1, 15,  3 },
  { "tate_and_liza", 271, "PINK",   14, 0, 23,  8 },
  { "juan",          272, "BLUE",   15, 0,  8,  3 },
}

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function flagAddr(id) return F.sb1() + S.SaveBlock1.flags + id // 8, 1 << (id % 8) end
local function flagSet(id) local a, m = flagAddr(id); return (F.r8(a) & m) ~= 0 end
local function flagClear(id) local a, m = flagAddr(id); F.w8(a, F.r8(a) & ~m & 0xFF) end
local function setVar(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2, v) end
local function opponentA() return F.r16(S.gTrainerBattleParameter + 2) end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= 0
end

-- The first active task running `func`, or nil.
local function task(func)
  for i = 0, S.Task.count - 1 do
    local t = S.gTasks + i * S.Task.stride
    if F.r8(t + S.Task.isActive) ~= 0 and (F.r32(t + S.Task.func) & ~1) == (func & ~1) then return t end
  end
end
local function taskData(t, i) local v = F.r16(t + S.Task.data + 2 * i); return v >= 0x8000 and v - 0x10000 or v end

local function runFieldScript(bytes)
  local addr = S.gStringVar4 + 960
  for i, b in ipairs(bytes) do F.w8(addr + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, addr)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function le16(v) return v & 255, (v >> 8) & 255 end
-- createmon through ScrCmd_createmon: side 0, slot 6 (next free), level, abilityNum, four moves.
local function createMon(species, level, moves)
  local fn = S.ScrCmd_createmon | 1
  local b = { 0x23, fn & 255, (fn >> 8) & 255, (fn >> 16) & 255, fn >> 24, 0, 6 }
  local s1, s2 = le16(species); b[#b + 1] = s1; b[#b + 1] = s2
  b[#b + 1] = level; b[#b + 1] = 0
  local flags = 0x001E0000 | 8 -- four moves and the ability slot
  for i = 0, 3 do b[#b + 1] = (flags >> (8 * i)) & 255 end
  b[#b + 1] = 0; b[#b + 1] = 0
  for i = 1, 4 do local m1, m2 = le16(moves[i]); b[#b + 1] = m1; b[#b + 1] = m2 end
  b[#b + 1] = 0x02
  runFieldScript(b); F.idle(45)
end
local function clearParty()
  for off = 0, 6 * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function setFlag(id) local a, m = flagAddr(id); F.w8(a, F.r8(a) | m) end

local function warpTo(g, m, x, y, tag)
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
        return true
      end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end

local function koFoes()
  for i = 0, 5 do F.w16(S.gParties + 6 * S.Pokemon.size + i * S.Pokemon.size + S.Pokemon.hp, 0) end
  for _, b in ipairs({ 1, 3 }) do F.w16(S.gBattleMons + b * S.BattlePokemon.size + S.BattlePokemon.hp, 0) end
end

-- The band palette the mugshot loaded (BG palette 15, its first ten colours) against the colour's
-- palette in ROM.
local function bandIs(colour)
  local pal = F.r32(S.sOpponentMugshotsPals + 4 * COLOR[colour])
  local bad = 0
  for i = 0, 9 do
    if F.r16(S.gPlttBufferUnfaded + (15 * 16 + i) * 2) ~= F.r16(pal + 2 * i) then bad = bad + 1 end
  end
  return bad == 0, bad
end

local function fight(l)
  local tag, trainer, colour = l[1], l[2], l[3]
  F.face("Up"); F.press("A", 2)
  local r = { trans = nil, opp = nil, band = nil, bandBad = nil, picX = nil, shot = false, battled = false }
  local mainFrames, calm = 0, 0
  for f = 1, 20000 do
    if F.reportCrash(tag) then break end
    local tr = task(S.Task_BattleTransition)
    if tr then
      -- Task_BattleTransition's state 3 waits for the transition's own task, after the intro.
      if taskData(tr, 0) == 3 then mainFrames = mainFrames + 1 end
      if not r.trans then r.trans = taskData(tr, 1); r.opp = opponentA() end
      local mug = task(S.Task_Mugshot)
      if mug then
        local state = taskData(mug, 0)
        if state >= 3 and r.band == nil then r.band, r.bandBad = bandIs(colour) end
        if state == MUGSHOT_STATE_WHITE_FADE and not r.shot then
          r.shot = true
          local s = S.gSprites + taskData(mug, 11) * S.Sprite.stride
          local inUse = (F.r16(s + S.Sprite.inUse) & 5) == 1
          local x = F.r16(s + SPRITE_X) + F.r16(s + SPRITE_X2)
          if x >= 0x8000 then x = x - 0x10000 end
          r.picX = inUse and x or nil
          F.shot(tag .. "_mugshot")
        end
      elseif mainFrames == 20 and r.trans ~= B_TRANSITION_MUGSHOT then
        F.shot(tag .. "_transition")
      end
    end
    if inBattle() then
      if not r.battled then F.idle(90); F.shot(tag .. "_battle") end
      r.battled = true
      koFoes()
      F.w8(S.gBattleOutcome, B_OUTCOME_WON)
    end
    calm = hasControl() and calm + 1 or 0
    if r.battled and calm >= 30 then break end
    if not r.battled and f > 3000 and calm >= 30 then break end
    if not tr and calm == 0 and f % 18 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.L(string.format("  %s: opponent %s transition %s band %s picture x %s; in battle %s, field %s, control %s, at %s",
    tag, tostring(r.opp), tostring(r.trans), tostring(r.band), tostring(r.picX), tostring(inBattle()), tostring(F.ow()),
    tostring(hasControl()), where()))
  F.check(tag .. ": talking starts the leader's first battle", r.opp == trainer,
    string.format("opponent %s, want %d", tostring(r.opp), trainer))
  F.check(tag .. ": the battle opens with the mugshot", r.trans == B_TRANSITION_MUGSHOT, "transition " .. tostring(r.trans))
  F.check(tag .. ": the band is " .. colour:lower(), r.band == true,
    r.band == nil and "no mugshot band" or (tostring(r.bandBad) .. " of 10 colours differ"))
  F.check(tag .. ": the leader's picture slides in and stays on screen", r.picX ~= nil and r.picX > 0 and r.picX < 240,
    "x " .. tostring(r.picX))
  F.check(tag .. ": the battle was won and the field is back",
    r.battled and flagSet(TRAINER_FLAGS_START + trainer) and hasControl(), where())
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  local o = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(o, (F.r16(o) & ~7) | 2)
  F.idle(40)
  -- Two Pokemon for Tate & Liza's double battle, and every region's badges so they obey.
  clearParty()
  for _, species in ipairs({ 143, 110 }) do createMon(species, 50, { 33, 45, 39, 43 }) end
  F.check("party built", F.r8(S.gPartiesCount) == 2, "count " .. F.r8(S.gPartiesCount))
  for id = 0x94F, 0x956 do setFlag(id) end
  for id = 0xA4B, 0xA52 do setFlag(id) end
  flagClear(FLAG_HIDE_PETALBURG_GYM_NORMAN)
  flagClear(FLAG_HIDE_MAUVILLE_GYM_WATTSON)
  for _, l in ipairs(LEADERS) do
    F.L("== " .. l[1])
    -- The first four leaders' defeat scripts each add one to Norman's gym state.
    if l[1] == "norman" then setVar(VAR_PETALBURG_GYM_STATE, NORMAN_BATTLE_STATE) end
    if F.check(l[1] .. ": reached the leader", warpTo(l[4], l[5], l[6], l[7], l[1]), where()) then fight(l) end
  end
  F.finish()
end)
