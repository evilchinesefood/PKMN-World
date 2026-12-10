-- Each region's Elite Four and Champion open their battle with the mugshot, first run and rematch,
-- played on the real ROM.
--
-- A warp puts the player at each room's entrance; the walk to the member (blocked steps up, then A)
-- and the battle are real input, and each battle is ended as a win. For every member the battle must
-- be the member's own, open with transition 12 (the mugshot) in the colour the trainer entry gives
-- (BG palette 15 against sOpponentMugshotsPals) with the member's picture on screen, and give the
-- field back. The Champion's win plays the region's Hall of Fame, which must run to the title screen
-- and leave the region's championship set. The file is then continued and the League played again:
-- every member must now field the Hard rematch team with the same mugshot.
--
-- One row per region: LeagueMugshots (Kanto), LeagueMugshotsJohto.lua and LeagueMugshotsHoenn.lua
-- (cases.tsv names each suite once).
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "LeagueMugshots"
local F = require("lib").new(S, CASE)

local B_TRANSITION_MUGSHOT = 12
local B_OUTCOME_WON = 1
local MUGSHOT_STATE_WHITE_FADE = 6
local TRAINER_FLAGS_START = 0x500
local KANTO_TRAINER_ID_OFFSET = 1096
local FLAG_JOHTO_BASE = 0x6000
local COLOR = { PURPLE = 1, GREEN = 2, PINK = 3, BLUE = 4, YELLOW = 5, RED = 6 }
local SPRITE_X, SPRITE_X2 = 0x20, 0x24
local VAR_DIFFICULTY = 0x40F8
local REGION = { KANTO = 1, JOHTO = 2, HOENN = 3 }
local CHAMPION_FLAG = { KANTO = 0xA48, JOHTO = 0xA49, HOENN = 0xA4A }

-- tag, map group, map number, entry warp, first-run ids, rematch ids, colour.
local LEAGUES = {
  KANTO = {
    { "lorelei", 35, 75, 0, { 1406 }, { 1712 }, "PURPLE" },
    { "bruno",   35, 76, 0, { 1407 }, { 1713 }, "GREEN" },
    { "agatha",  35, 77, 0, { 1408 }, { 1714 }, "PINK" },
    { "lance",   35, 78, 0, { 1409 }, { 1715 }, "BLUE" },
    { "blue",    35, 79, 0, { 1434, 1435, 1436 }, { 1716, 1717, 1718 }, "YELLOW" },
  },
  JOHTO = {
    { "will",    99, 5, 0, { 1086 }, { 1087 }, "PINK" },
    { "koga",    99, 6, 1, { 1088 }, { 1089 }, "PURPLE" },
    { "bruno",   99, 7, 0, { 1090 }, { 1091 }, "RED" },
    { "karen",   99, 8, 0, { 1092 }, { 1093 }, "YELLOW" },
    { "lance",   99, 9, 0, { 1094 }, { 1095 }, "BLUE" },
  },
  HOENN = {
    { "sidney",  16, 0, 0, { 261 }, { 261 }, "PURPLE" },
    { "phoebe",  16, 1, 0, { 262 }, { 262 }, "GREEN" },
    { "glacia",  16, 2, 0, { 263 }, { 263 }, "PINK" },
    { "drake",   16, 3, 0, { 264 }, { 264 }, "BLUE" },
    { "wallace", 16, 4, 0, { 335 }, { 335 }, "YELLOW" },
  },
}

local region = CASE:match("Johto") and "JOHTO" or CASE:match("Hoenn") and "HOENN" or "KANTO"
local rematch = false

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function flagAddr(id)
  if id >= FLAG_JOHTO_BASE and id < FLAG_JOHTO_BASE + 0x400 then
    return F.sb3() + S.SaveBlock3.johtoFlags + (id - FLAG_JOHTO_BASE) // 8, 1 << (id % 8)
  end
  return F.sb1() + S.SaveBlock1.flags + id // 8, 1 << (id % 8)
end
local function flagSet(id) local a, m = flagAddr(id); return (F.r8(a) & m) ~= 0 end
local function setFlag(id) local a, m = flagAddr(id); F.w8(a, F.r8(a) | m) end
local function var(id) return F.r16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2) end
local function trainerBeaten(id)
  if id >= KANTO_TRAINER_ID_OFFSET then
    local bit = id - KANTO_TRAINER_ID_OFFSET
    return (F.r8(F.sb3() + S.SaveBlock3.kantoTrainerFlags + bit // 8) & (1 << (bit % 8))) ~= 0
  end
  return flagSet(TRAINER_FLAGS_START + id)
end
local function opponentA() return F.r16(S.gTrainerBattleParameter + 2) end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= 0
end
local function task(func)
  for i = 0, S.Task.count - 1 do
    local t = S.gTasks + i * S.Task.stride
    if F.r8(t + S.Task.isActive) ~= 0 and (F.r32(t + S.Task.func) & ~1) == (func & ~1) then return t end
  end
end
local function taskData(t, i) local v = F.r16(t + S.Task.data + 2 * i); return v >= 0x8000 and v - 0x10000 or v end
local function contains(list, v) for _, x in ipairs(list) do if x == v then return true end end return false end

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
local function createMon(species, level, moves)
  local fn = S.ScrCmd_createmon | 1
  local b = { 0x23, fn & 255, (fn >> 8) & 255, (fn >> 16) & 255, fn >> 24, 0, 6 }
  local s1, s2 = le16(species); b[#b + 1] = s1; b[#b + 1] = s2
  b[#b + 1] = level; b[#b + 1] = 0
  local flags = 0x001E0000 | 8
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
local function koFoes()
  for i = 0, 5 do F.w16(S.gParties + 6 * S.Pokemon.size + i * S.Pokemon.size + S.Pokemon.hp, 0) end
  for _, b in ipairs({ 1, 3 }) do F.w16(S.gBattleMons + b * S.BattlePokemon.size + S.BattlePokemon.hp, 0) end
end
local function bandIs(colour)
  local pal = F.r32(S.sOpponentMugshotsPals + 4 * COLOR[colour])
  local bad = 0
  for i = 0, 9 do
    if F.r16(S.gPlttBufferUnfaded + (15 * 16 + i) * 2) ~= F.r16(pal + 2 * i) then bad = bad + 1 end
  end
  return bad == 0, bad
end

local function room(r, last)
  local tag, ids, colour = r[1] .. (rematch and "_rematch" or ""), rematch and r[6] or r[5], r[7]
  local res = { trans = nil, opp = nil, band = nil, bandBad = nil, picX = nil, shot = false, battled = false, diff = nil }
  local mainFrames, calm, blocked = 0, 0, false
  for f = 1, 40000 do
    if F.reportCrash(tag) then break end
    local tr = task(S.Task_BattleTransition)
    if tr then
      if taskData(tr, 0) == 3 then mainFrames = mainFrames + 1 end
      if not res.trans then res.trans = taskData(tr, 1); res.opp = opponentA(); res.diff = var(VAR_DIFFICULTY) end
      local mug = task(S.Task_Mugshot)
      if mug then
        local state = taskData(mug, 0)
        if state >= 3 and res.band == nil then res.band, res.bandBad = bandIs(colour) end
        if state == MUGSHOT_STATE_WHITE_FADE and not res.shot then
          res.shot = true
          local s = S.gSprites + taskData(mug, 11) * S.Sprite.stride
          local inUse = (F.r16(s + S.Sprite.inUse) & 5) == 1
          local x = F.r16(s + SPRITE_X) + F.r16(s + SPRITE_X2)
          if x >= 0x8000 then x = x - 0x10000 end
          res.picX = inUse and x or nil
          F.shot(tag .. "_mugshot")
        end
      elseif mainFrames == 20 and res.trans ~= B_TRANSITION_MUGSHOT then
        F.shot(tag .. "_transition")
      end
    end
    if inBattle() then
      if not res.battled then F.idle(90); F.shot(tag .. "_battle") end
      res.battled = true
      koFoes()
      F.w8(S.gBattleOutcome, B_OUTCOME_WON)
    end
    calm = hasControl() and calm + 1 or 0
    if res.battled and not last and calm >= 30 then break end
    if last and res.battled then
      local cb = F.cb2()
      if cb == (S.CB2_DoHallOfFameScreen & ~1) or cb == (S.CB2_DoHallOfFameScreenFrlg & ~1) or cb == (S.CB2_HallOfFame & ~1) then
        break
      end
    end
    if not res.battled and not tr and calm >= 10 then
      if not blocked and F.step("Up") then
        calm = 0
      else
        blocked = true
        F.face("Up"); F.press("A", 2); calm = 0
      end
    elseif not tr and calm == 0 and f % 18 == 0 then
      F.press("A", 2)
    else
      F.idle(1)
    end
  end
  F.L(string.format("  %s: opponent %s transition %s band %s (%s) picture x %s difficulty %s; field %s, control %s, at %s",
    tag, tostring(res.opp), tostring(res.trans), tostring(res.band), tostring(res.bandBad), tostring(res.picX),
    tostring(res.diff), tostring(F.ow()), tostring(hasControl()), where()))
  F.check(tag .. ": the member's " .. (rematch and "Hard rematch" or "first") .. " battle starts",
    res.opp ~= nil and contains(ids, res.opp) and res.diff == (rematch and 2 or 1),
    string.format("opponent %s difficulty %s", tostring(res.opp), tostring(res.diff)))
  F.check(tag .. ": the battle opens with the mugshot", res.trans == B_TRANSITION_MUGSHOT, "transition " .. tostring(res.trans))
  F.check(tag .. ": the band is " .. colour:lower(), res.band == true,
    res.band == nil and "no mugshot band" or (tostring(res.bandBad) .. " of 10 colours differ"))
  F.check(tag .. ": the picture slides in and stays on screen", res.picX ~= nil and res.picX > 0 and res.picX < 240,
    "x " .. tostring(res.picX))
  if not last then
    F.check(tag .. ": the battle was won and the field is back",
      res.battled and res.opp ~= nil and trainerBeaten(res.opp) and hasControl(), where())
  end
  return res
end

-- The Hall of Fame: page it with A, shoot it every 90 frames, and stop at the title screen.
local function hallOfFame()
  local n = 0
  for f = 1, 12000 do
    local cb = F.cb2()
    if cb == (S.CB2_InitTitleScreen & ~1) or cb == (S.CB2_InitMainMenu & ~1) or cb == (S.CB2_MainMenu & ~1) then
      F.L(string.format("  hall of fame ended in %d frames (cb2 %08X)", f, cb)); return true
    end
    if f % 90 == 0 then n = n + 1; F.shot(string.format("hof_%02d", n)) end
    if f % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  return false
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  local o = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(o, (F.r16(o) & ~7) | 2)
  F.idle(40)
  clearParty()
  -- Level 100: a forced win gives no experience, so no move is learned in the middle of the run.
  for _, species in ipairs({ 143, 110 }) do createMon(species, 100, { 33, 45, 39, 43 }) end
  F.check("party built", F.r8(S.gPartiesCount) == 2, "count " .. F.r8(S.gPartiesCount))
  for id = 0x94F, 0x956 do setFlag(id) end
  for id = 0xA4B, 0xA52 do setFlag(id) end
  for id = FLAG_JOHTO_BASE + 0x3F8, FLAG_JOHTO_BASE + 0x3FF do setFlag(id) end
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION[region])
  local function league()
    F.L(string.format("== %s league, %s", region, rematch and "rematch" or "first run"))
    local rooms = LEAGUES[region]
    for i, r in ipairs(rooms) do
      local tag = r[1] .. (rematch and "_rematch" or "")
      F.L("== " .. tag)
      local mh, mt, mo = d(r[3])
      local gh, gt, go = d(r[2])
      if not F.check(tag .. ": reached the room", F.warpTo(gh, gt, go, mh, mt, mo, 0, 0, r[4], r[2], r[3], tag), where()) then
        return false
      end
      room(r, i == #rooms)
    end
    return F.check("the Hall of Fame plays to the end" .. (rematch and " (rematch)" or ""), hallOfFame(), where())
  end
  if league() then
    F.check("the Hall of Fame made the player " .. region:lower() .. " champion", flagSet(CHAMPION_FLAG[region]))
    F.idle(30)
    if F.check("Continue after the Hall of Fame", F.boot(nil, true), where()) then
      for _ = 1, 400 do if hasControl() then break end F.press("B", 2); F.idle(10) end
      rematch = true
      league()
    end
  end
  F.finish()
end)
