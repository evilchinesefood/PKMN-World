-- Every gym leader's battle in all three regions, first win and champion rematch, played on the
-- real ROM: the mugshot that opens it and everything the leader says and gives after the win.
--
-- A warp puts the player below each leader; talking, the battle and every box are real input. The
-- foe's leads are held at 1 HP and the rest of its party is spent, so one Bite wins; the player's
-- level 100 Snorlax and Weezing stay at full HP and obey (each region's eighth badge is set). Every
-- battle line (gDisplayedStringBattle) and field line (gStringVar4) is logged in order, and each box
-- after the win that waits for a button is shot. Each leader must:
--   * open the battle with the mugshot (transition 12) in the colour its trainer entry gives, its
--     picture on screen, at Normal difficulty first and Hard in the rematch;
--   * after "You defeated ...", pay the money the prize line names;
--   * on the first win, name the badge with its two words spaced, state the obedience level the
--     battle code gives for that badge (GetAttackerObedienceForAction: 10 more per badge, all with
--     the eighth) and name the TM's move in the gift line (#1205);
--   * in a rematch, break the pages of its lines only at the end of a sentence, and in Kanto concede
--     the loss (#1274: the eight Kanto rematch defeat lines claimed the leader had won);
--   * in Kanto, play the badge fanfare on the first win and let the victory music play on after it,
--     and, Brock to Blaine, hand the badge over with Brock's page "PLAYER received the X BADGE /
--     from LEADER!" (#1279, the owner's choice B), drawn whole in the battle box with the player's
--     seven-letter name. A rematch hands over no badge.
-- Whitney cries until her gym's lass speaks to her, and Clair sends the player to the Dragon's Den
-- for her badge: the suite sets the state those scenes leave and talks again. Clair's badge is given
-- in the Den's shrine, so her first win checks no badge line. After the Hoenn championship Norman
-- waits by his gym's entrance (PetalburgCity_Gym_OnTransition), so his rematch is played there.
--
-- One row per region: GymLeaderBattles (Kanto), GymLeaderBattlesJohto.lua and GymLeaderBattlesHoenn.lua
-- (cases.tsv names each suite once). Each leader's first win is played, then the region's
-- championship is set for the rematch and cleared again before the next leader.
--
-- SaveAfterBadgesKanto/Johto/Hoenn.lua set PW_GLB_SAVE: each first win is saved from the Start menu as
-- soon as the leader lets go, the console soft resets, and CONTINUE must bring back every field of the
-- save blocks (save_fields.lua) with the leader still beaten; the rematches are left out.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "GymLeaderBattles"
local F = require("lib").new(S, CASE)
local G = require("glyphtext").new(F, S)

local REGION = CASE:find("Johto") and "johto" or CASE:find("Hoenn") and "hoenn" or "kanto"

local B_TRANSITION_MUGSHOT = 12
local MUGSHOT_STATE_WHITE_FADE = 6
local COLOR = { PURPLE = 1, GREEN = 2, PINK = 3, BLUE = 4, YELLOW = 5, RED = 6 }
local SPRITE_X, SPRITE_X2 = 0x20, 0x24
local TRAINER_FLAGS_START = 0x500
local KANTO_TRAINER_ID_OFFSET = 1096
local FLAG_JOHTO_BASE = 0x6000
local CHAR_PROMPT_SCROLL, CHAR_PROMPT_CLEAR = 0xFA, 0xFB
local MOVE_BITE, MOVE_CRUNCH, MOVE_TACKLE, MOVE_HEADBUTT = 44, 242, 33, 29
local SPECIES_SNORLAX, SPECIES_WEEZING = 143, 110

local VAR_DIFFICULTY, DIFFICULTY_NORMAL, DIFFICULTY_HARD = 0x40F8, 1, 2
local FLAG_KANTO_CHAMPION, FLAG_JOHTO_CHAMPION, FLAG_HOENN_CHAMPION = 0xA48, 0xA49, 0xA4A
local CHAMPION = { kanto = FLAG_KANTO_CHAMPION, johto = FLAG_JOHTO_CHAMPION, hoenn = FLAG_HOENN_CHAMPION }
local VAR_GOLDENROD_CITY_STATE, VAR_BLACKTHORN_CITY_STATE = 0xA080 + 0x03, 0xA080 + 0x2B
local FLAG_HIDE_VIRIDIAN_GIOVANNI = 0xA40 + 0x55
local FLAG_HIDE_JOHTO_GYM_LEADERS = FLAG_JOHTO_BASE + 0x11
local FLAG_RELEASED_BEASTS = FLAG_JOHTO_BASE + 0x103
local FLAG_HIDE_OLIVINE_CITY_GYM_JASMINE = FLAG_JOHTO_BASE + 0x137
local FLAG_HIDE_PETALBURG_GYM_NORMAN, FLAG_HIDE_MAUVILLE_GYM_WATTSON = 0x304, 0x391
local VAR_PETALBURG_GYM_STATE, NORMAN_BATTLE_STATE = 0x4085, 6
local EIGHTH_BADGE = { 0xA52, FLAG_JOHTO_BASE + 0x3FF, 0x956 }

-- name, trainer ids (Johto's later leaders pick a team by gym order), mugshot colour, map group,
-- map number, x, y of the tile below the leader, badge (nil: given elsewhere), double battle.
-- A leader's place in the list is its badge's index, which sets the obedience level.
local LEADERS = {
  kanto = {
    { "brock",    { 1410 }, "GREEN",  40, 2,  6,  6, "BOULDER" },
    { "misty",    { 1411 }, "BLUE",   41, 5,  8,  7, "CASCADE" },
    { "lt_surge", { 1412 }, "YELLOW", 43, 6,  5,  3, "THUNDER" },
    { "erika",    { 1413 }, "GREEN",  44, 16, 6,  5, "RAINBOW" },
    { "koga",     { 1414 }, "PURPLE", 45, 3,  7,  14, "SOUL" },
    { "sabrina",  { 1416 }, "PINK",   48, 3,  14, 12, "MARSH" },
    { "blaine",   { 1415 }, "YELLOW", 46, 0,  5,  5, "VOLCANO" },
    { "giovanni", { 1346 }, "RED",    39, 1,  2,  3, "EARTH" },
  },
  johto = {
    { "falkner",  { 855 },  "BLUE",   78, 0,  9,  5, "ZEPHYR" },
    { "bugsy",    { 872 },  "GREEN",  81, 0,  11, 7, "HIVE" },
    { "whitney",  { 929 },  "PINK",   84, 13, 15, 9, "PLAIN" },
    { "morty",    { 937 },  "PURPLE", 86, 0,  4,  5, "FOG" },
    { "chuck",    { 961, 962, 963 }, "YELLOW", 90, 0, 10, 3, "STORM" },
    { "jasmine",  { 955, 956, 957 }, "BLUE",   88, 1, 8,  5, "MINERAL" },
    { "pryce",    { 993, 994, 995 }, "GREEN",  92, 0, 12, 5, "GLACIER" },
    { "clair",    { 1006 }, "PURPLE", 94, 0,  20, 6, nil },
  },
  hoenn = {
    { "roxanne",       { 265 }, "GREEN",  11, 3,  5,  3, "STONE" },
    { "brawly",        { 266 }, "YELLOW",  3, 3,  4,  4, "KNUCKLE" },
    { "wattson",       { 267 }, "YELLOW", 10, 0,  5,  3, "DYNAMO" },
    { "flannery",      { 268 }, "YELLOW",  4, 1, 13, 10, "HEAT" },
    { "norman",        { 269 }, "PINK",    8, 1,  4,  3, "BALANCE" },
    { "winona",        { 270 }, "BLUE",   12, 1, 15,  3, "FEATHER" },
    { "tate_and_liza", { 271 }, "PINK",   14, 0, 23,  8, "MIND", true },
    { "juan",          { 272 }, "BLUE",   15, 0,  8,  3, "RAIN" },
  },
}

-- What each Kanto leader says on losing the rematch (data/maps/*_Gym_Frlg/scripts.inc), as the
-- battle box shows it (" / " a line break).
local KANTO_REMATCH_LOSS = {
  brock = "My rock-hard defense / crumbled again!",
  misty = "Hah! You washed me right / out to sea!",
  lt_surge = "Bzzzt! I got fried! / You're the real deal!",
  erika = "Oh my... My garden's / fragrance faded away.",
  koga = "Fwahaha! My poison / falls short once more!",
  sabrina = "This I did not foresee... / My mind yields to yours.",
  blaine = "Booyah! I'm the one / burnt to a crisp!",
  giovanni = "Fwahaha! Even GIOVANNI / is no match for you!",
}

-- The Kanto leaders whose defeat text hands the badge over with Brock's received page, and the name
-- that page gives them. Giovanni plays the fanfare after "here is the EARTH BADGE!" instead.
local KANTO_GIVER = { brock = "BROCK", misty = "MISTY", lt_surge = "LT. SURGE", erika = "ERIKA", koga = "KOGA",
  sabrina = "SABRINA", blaine = "BLAINE" }
-- Seven letters as wide as any on the naming keyboard in the battle box's font (6 px each).
local PLAYER_NAME = "MMMMMMM"
-- The battle box (B_WIN_MSG): its screen pixel, size, and the text's x and two line tops.
local BOX_X, BOX_Y, BOX_W, BOX_H, TEXT_X, LINE1_Y, LINE2_Y = 16, 120, 208, 32, 0, 1, 17
local MUS_OBTAIN_BADGE = 369
local MUSICPLAYER_STATUS_PAUSE = 0x80000000

local CH = {}
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
CH[0x00] = " "; CH[0x39] = " "; CH[0xAB] = "!"; CH[0xAC] = "?"; CH[0xAD] = "."; CH[0xB4] = "'"; CH[0xB8] = ","
CH[0x1B] = "é"; CH[0x2D] = "&"; CH[0xB0] = "..."; CH[0xF0] = ":"; CH[0xAE] = "-"; CH[0xBA] = "/"
CH[0xB1] = "\""; CH[0xB2] = "\""; CH[0xB3] = "'"; CH[0xB7] = "$"; CH[0x5C] = "("; CH[0x5D] = ")"
CH[0xFE] = " / "; CH[0xFA] = " | "; CH[0xFB] = " || "
-- src/string_util.c GetExtCtrlCodeLength: bytes after EXT_CTRL_CODE_BEGIN, the code included.
local CTRL_LEN = { [0] = 1, 2, 2, 2, 4, 2, 2, 1, 2, 1, 1, 3, 2, 2, 2, 1, 3, 2, 2, 2, 2, 1, 1, 1, 1, 1, 2, 2, 4 }
local function decode(addr, n)
  local s, i = {}, 0
  while i < n do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0xFC then
      local code = F.r8(addr + i + 1)
      s[#s + 1] = string.format("{FC%02X}", code)
      i = i + 1 + (CTRL_LEN[code] or 1)
    else
      s[#s + 1] = CH[c] or string.format("{%02X}", c); i = i + 1
    end
  end
  return table.concat(s)
end

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function flagAddr(id)
  if id >= FLAG_JOHTO_BASE and id < FLAG_JOHTO_BASE + 0x400 then
    return F.sb3() + S.SaveBlock3.johtoFlags + (id - FLAG_JOHTO_BASE) // 8, 1 << (id % 8)
  end
  return F.sb1() + S.SaveBlock1.flags + id // 8, 1 << (id % 8)
end
local function flagSet(id) local a, m = flagAddr(id); return (F.r8(a) & m) ~= 0 end
local function flagClear(id) local a, m = flagAddr(id); F.w8(a, F.r8(a) & ~m & 0xFF) end
local function setFlag(id) local a, m = flagAddr(id); F.w8(a, F.r8(a) | m) end
local function trainerBeaten(id)
  if id >= KANTO_TRAINER_ID_OFFSET then
    local bit = id - KANTO_TRAINER_ID_OFFSET
    return (F.r8(F.sb3() + S.SaveBlock3.kantoTrainerFlags + bit // 8) & (1 << (bit % 8))) ~= 0
  end
  return flagSet(TRAINER_FLAGS_START + id)
end
local function var(id)
  if id >= 0xA000 then return F.r16(F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2) end
  return F.r16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2)
end
local function setVar(id, v)
  if id >= 0xA000 then F.w16(F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2, v); return end
  F.w16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2, v)
end
local function contains(list, v) for _, x in ipairs(list) do if x == v then return true end end return false end
local function opponentA() return F.r16(S.gTrainerBattleParameter + 2) end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= 0
end
local function money()
  return F.r32(F.sb1() + S.SaveBlock1.money) ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey)
end
local function printer()
  local p = F.r32(S.sFirstTextPrinter)
  if p < 0x02000000 or p >= 0x02040000 then return nil end
  return p
end
-- The badge fanfare is playing on whichever player gSongTable gives it (a finished song keeps its
-- header, so the player must also have a live track).
local function badgeFanfare()
  local header = F.r32(S.gSongTable + MUS_OBTAIN_BADGE * 8)
  for _, p in ipairs({ S.gMPlayInfo_BGM, S.gMPlayInfo_SE1, S.gMPlayInfo_SE2, S.gMPlayInfo_SE3 }) do
    local st = F.r32(p + 4)
    if F.r32(p) == header and (st & 0xFFFF) ~= 0 and (st & MUSICPLAYER_STATUS_PAUSE) == 0 then return true end
  end
  return false
end
local function bgmPaused() return (F.r32(S.gMPlayInfo_BGM + 4) & MUSICPLAYER_STATUS_PAUSE) ~= 0 end
local function setPlayerName(s)
  local a = F.sb2() + S.SaveBlock2.playerName
  for i = 1, 7 do F.w8(a + i - 1, 0xBB + s:byte(i) - 65) end
  F.w8(a + 7, 0xFF)
end
local function task(func)
  for i = 0, S.Task.count - 1 do
    local t = S.gTasks + i * S.Task.stride
    if F.r8(t + S.Task.isActive) ~= 0 and (F.r32(t + S.Task.func) & ~1) == (func & ~1) then return t end
  end
end
local function taskData(t, i) local v = F.r16(t + S.Task.data + 2 * i); return v >= 0x8000 and v - 0x10000 or v end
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

-- The foe's leads stay at 1 HP (once fainted they stay down) and its bench is spent; the player's
-- two stay at full HP with no status.
local function holdBattle(double)
  local enemy = S.gParties + 6 * S.Pokemon.size
  for i = double and 2 or 1, 5 do F.w16(enemy + i * S.Pokemon.size + S.Pokemon.hp, 0) end
  for _, b in ipairs({ 1, 3 }) do
    local a = S.gBattleMons + b * S.BattlePokemon.size
    if F.r16(a + S.BattlePokemon.hp) > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
  end
  for _, b in ipairs({ 0, 2 }) do
    local a = S.gBattleMons + b * S.BattlePokemon.size
    local max = F.r16(a + S.BattlePokemon.maxHP)
    if max > 0 then F.w16(a + S.BattlePokemon.hp, max) end
    F.w32(a + S.BattlePokemon.status1, 0)
  end
end

-- An overworld wild Pokemon can walk into the player on arrival (Cerulean Gym's pool): end it.
local function clearWild(tag)
  local met = false
  for _ = 1, 3000 do
    if hasControl() and not inBattle() then break end
    if inBattle() then
      met = true
      for _, b in ipairs({ 1, 3 }) do F.w16(S.gBattleMons + b * S.BattlePokemon.size + S.BattlePokemon.hp, 0) end
      F.w8(S.gBattleOutcome, 1)
    end
    F.idle(1)
  end
  if met then F.L("  " .. tag .. ": a wild Pokemon met on arrival was cleared") end
end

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
          if hasControl() or inBattle() then break end
          if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
        end
        clearWild(tag)
        return true
      end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end

-- Talk to the leader (facing up) and play everything that follows until the field is free again.
-- Appends each new line to `lines` as { kind, text } and fills `r` with the battle's opponent,
-- difficulty, transition, band and picture. Boxes after the win are shot when they wait.
local function talk(tag, l, lines, r)
  local lastB, lastF = "", ""
  local still, lastPtr, calm, shotAt = 0, 0, 0, nil
  F.w8(S.gStringVar4, 0xFF); F.w8(S.gDisplayedStringBattle, 0xFF)
  F.face("Up"); F.press("A", 2)
  for f = 1, 30000 do
    if F.reportCrash(tag) then break end
    local tr = task(S.Task_BattleTransition)
    if tr and not r.trans then r.trans = taskData(tr, 1); r.opp = opponentA(); r.diff = var(VAR_DIFFICULTY) end
    local mug = tr and task(S.Task_Mugshot)
    if mug then
      local state = taskData(mug, 0)
      if state >= 3 and r.band == nil then r.band, r.bandBad = bandIs(l[3]) end
      if state == MUGSHOT_STATE_WHITE_FADE and r.picX == nil then
        local s = S.gSprites + taskData(mug, 11) * S.Sprite.stride
        local x = F.r16(s + SPRITE_X) + F.r16(s + SPRITE_X2)
        if x >= 0x8000 then x = x - 0x10000 end
        r.picX = (F.r16(s + S.Sprite.inUse) & 5) == 1 and x or false
        F.shot(tag .. "_mugshot")
      end
    end
    local battle = inBattle()
    if battle then
      r.battled = true
      holdBattle(l[9])
      local t = decode(S.gDisplayedStringBattle, 300)
      if t ~= lastB and #t > 0 then
        lastB = t; lines[#lines + 1] = { "battle", t }; F.L("  " .. tag .. " battle: " .. t)
        if t:find("^You defeated ") then r.won = true end
        if t:find("^You got %$") then r.prizeBgmPaused = bgmPaused() end
        if r.won then shotAt = f + 40 end
      end
      -- The page that starts the fanfare has printed by then and stays up while it plays.
      if r.won and not r.fanfareAt and badgeFanfare() then r.fanfareAt = f end
      if r.fanfareAt == f - 30 then r.fanfareImg = client.screenshotImage(); F.shot(tag .. "_fanfare") end
      -- The battle expands the trainer's lines into gStringVar4 too: that is not a field box.
      lastF = decode(S.gStringVar4, 400)
    else
      local t = decode(S.gStringVar4, 400)
      if t ~= lastF and #t > 0 then
        lastF = t; lines[#lines + 1] = { "field", t }; F.L("  " .. tag .. " field: " .. t)
        if r.won then shotAt = f + 40 end
      end
    end
    -- Each new line after the win is shot once it has printed (a line waiting on a fanfare has no
    -- prompt to wait on), and each page that waits for a button is shot too.
    if shotAt == f then r.shots = (r.shots or 0) + 1; F.shot(string.format("%s_%02d", tag, r.shots)) end
    calm = hasControl() and calm + 1 or 0
    if calm >= 45 then break end
    local p = printer()
    local ptr = p and F.r32(p) or 0
    if ptr == lastPtr then still = still + 1 else still = 0 end
    lastPtr = ptr
    local last = p and F.r8(ptr - 1) or 0
    if p and (last == CHAR_PROMPT_CLEAR or last == CHAR_PROMPT_SCROLL or last == 0xFF) and still == 24 then
      if r.won then r.shots = (r.shots or 0) + 1; F.shot(string.format("%s_%02d", tag, r.shots)) end
      F.press("A", 2); still = 0
    elseif calm == 0 and f % 20 == 0 and (battle or still > 90) then
      F.press("A", 2)
    else
      F.idle(1)
    end
  end
end

local function find(lines, pat, from)
  for i = from or 1, #lines do if lines[i][2]:find(pat) then return i, lines[i][2] end end
end
local function strip(t) return (t:gsub("{FC%x%x}", "")) end

local function check(l, index, lines, r, gained, rematch)
  local tag = l[1] .. (rematch and "_rematch" or "")
  local want = rematch and DIFFICULTY_HARD or DIFFICULTY_NORMAL
  F.check(tag .. ": talking starts the leader's " .. (rematch and "rematch" or "first battle"),
    r.opp ~= nil and contains(l[2], r.opp) and r.diff == want,
    string.format("opponent %s difficulty %s", tostring(r.opp), tostring(r.diff)))
  F.check(tag .. ": the battle opens with the mugshot", r.trans == B_TRANSITION_MUGSHOT, "transition " .. tostring(r.trans))
  F.check(tag .. ": the band is " .. l[3]:lower(), r.band == true,
    r.band == nil and "no mugshot band" or (tostring(r.bandBad) .. " of 10 colours differ"))
  F.check(tag .. ": the leader's picture slides in and stays on screen", r.picX and r.picX > 0 and r.picX < 240,
    "x " .. tostring(r.picX))
  F.check(tag .. ": won and the field is back", r.battled and r.opp ~= nil and trainerBeaten(r.opp) and hasControl(), where())
  local won = find(lines, "^You defeated ")
  local _, prize = find(lines, "^You got %$%d+ for winning!")
  local paid = prize and tonumber(prize:match("%$(%d+)"))
  F.check(tag .. ": the prize line names the money paid", won ~= nil and paid == gained,
    string.format("line %s, gained %d", tostring(prize), gained))
  if rematch then
    local bad
    for _, x in ipairs(lines) do
      local pages = {}
      for page in (strip(x[2]) .. " || "):gmatch("(.-) || ") do pages[#pages + 1] = page end
      for i = 1, #pages - 1 do
        local p = pages[i]:gsub("%s+$", "")
        if #p > 0 and not p:find("[%.!%?\"'%)]$") then bad = bad or p end
      end
    end
    F.check(tag .. ": the rematch's pages break only at a sentence's end", bad == nil, tostring(bad))
    local loss = won and lines[won + 1] and lines[won + 1][1] == "battle" and strip(lines[won + 1][2]) or nil
    if REGION == "kanto" then
      F.check(tag .. ": the leader concedes the rematch", loss == KANTO_REMATCH_LOSS[l[1]], tostring(loss))
      local _, again = find(lines, "received the %u+ BADGE")
      F.check(tag .. ": the rematch hands over no badge", again == nil and r.fanfareAt == nil, tostring(again))
    end
    return
  end
  if REGION == "kanto" then
    F.check(tag .. ": the badge fanfare plays", r.fanfareAt ~= nil, "no fanfare after the win")
    F.check(tag .. ": the victory music plays on after the fanfare", r.prizeBgmPaused == false,
      "BGM paused at the prize line: " .. tostring(r.prizeBgmPaused))
    local giver = KANTO_GIVER[l[1]]
    if giver then
      local line1, line2 = PLAYER_NAME .. " received the " .. l[8] .. " BADGE", "from " .. giver .. "!"
      local page
      local defeat = won and lines[won + 1] and strip(lines[won + 1][2]) or ""
      for p in (defeat .. " || "):gmatch("(.-) || ") do
        if p == line1 .. " / " .. line2 then page = p end
      end
      F.check(tag .. ": the defeat text hands the badge over with a received page", page ~= nil,
        "no page reads " .. line1 .. " / " .. line2)
      local w = G.width("normal", line1)
      local ok, why = false, "no fanfare to shoot"
      if r.fanfareImg then
        ok, why = G.matches(r.fanfareImg, BOX_X, BOX_Y, BOX_W, BOX_H, {
          { font = "normal", x = TEXT_X, y = LINE1_Y, text = line1 },
          { font = "normal", x = TEXT_X, y = LINE2_Y, text = line2 },
        })
      end
      F.check(tag .. ": the received page fits the battle box whole", w <= BOX_W - TEXT_X and ok,
        string.format("line 1 is %d of %d px; %s", w, BOX_W - TEXT_X, why or "the box shows both lines"))
    end
  end
  if l[8] then
    local name = l[8] .. " BADGE"
    F.check(tag .. ": the badge is named " .. name, find(lines, name, 1) ~= nil and not find(lines, l[8] .. "BADGE"),
      "no line names " .. name)
  end
  -- GetAttackerObedienceForAction (src/battle_util.c): 20 with the first badge, 10 more for each
  -- after it, every level with the eighth.
  local _, obey = find(lines, "obe[yd]")
  local level = index < 8 and tostring(10 * (index + 1)) or nil
  local stated = obey and (obey:match("Lv%. (%d+)") or obey:match("Level (%d+)") or obey:match("LV (%d+)")
    or obey:match("L(%d+)"))
  if l[8] then
    F.check(tag .. ": the obedience line gives the level the battle uses (" .. (level or "any") .. ")",
      obey ~= nil and stated == level, tostring(obey))
  end
  local _, tm = find(lines, "TM%d%d %u%l")
  F.check(tag .. ": the TM gift line names the move", tm ~= nil, "no TM line names a move")
end

-- The save mode: Start menu save, the soft reset chord, CONTINUE, and every field compared.
local SF = PW_GLB_SAVE and require("save_fields").new(S, F)
local function saveAndContinue(tag, opp)
  local SENTINEL, saved, st = 0xFFFF, nil, "timeout"
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.check(tag .. ": SAVE is on the Start menu", F.selectStartIcon(7)) then return end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then st = F.r16(S.gSaveAttemptStatus); saved = SF.ram(); break end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  F.idle(30)
  for _ = 1, 6 do F.press("B", 2); F.idle(20) end
  if not F.check(tag .. ": saves", st == 1, st) then return end
  local at = where()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({}); F.idle(60)
  local ok = F.boot(nil, true)
  for i = 1, 1200 do
    if hasControl() then break end
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  if not F.check(tag .. ": CONTINUE reaches the gym with control", ok and hasControl() and where() == at, where() .. " want " .. at) then return end
  local again, bad = SF.ram(), {}
  for _, f in ipairs(SF.ORDER) do
    local d = SF.LIVE[f] and "" or SF.diff(saved, again, f, SF.ON_CONTINUE[f])
    if d ~= "" then bad[#bad + 1] = f .. " " .. d end
  end
  F.check(tag .. ": every field comes back", #bad == 0, table.concat(bad, "; "))
  F.check(tag .. ": the leader is still beaten", opp ~= nil and trainerBeaten(opp), "opponent " .. tostring(opp))
end

local function play(l, index, rematch)
  local tag = l[1] .. (rematch and "_rematch" or "")
  local lines, r = {}, {}
  local before = money()
  talk(tag, l, lines, r)
  if not rematch and l[1] == "whitney" then setVar(VAR_GOLDENROD_CITY_STATE, 4); talk(tag .. "_badge", l, lines, r) end
  if not rematch and l[1] == "clair" then setVar(VAR_BLACKTHORN_CITY_STATE, 4); talk(tag .. "_tm", l, lines, r) end
  local after = money()
  F.L(string.format("  %s: opponent %s difficulty %s transition %s band %s (%s) picture x %s; money %d -> %d, at %s",
    tag, tostring(r.opp), tostring(r.diff), tostring(r.trans), tostring(r.band), tostring(r.bandBad), tostring(r.picX),
    before, after, where()))
  if SF then
    if F.check(tag .. ": the leader is beaten", r.opp ~= nil and trainerBeaten(r.opp) and hasControl(), where()) then
      saveAndContinue(tag, r.opp)
    end
    return
  end
  check(l, index, lines, r, after - before, rematch)
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  local o = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(o, (F.r16(o) & ~7) | 2)
  setPlayerName(PLAYER_NAME)
  F.idle(40)
  clearParty()
  for _, species in ipairs({ SPECIES_SNORLAX, SPECIES_WEEZING }) do
    createMon(species, 100, { MOVE_BITE, MOVE_CRUNCH, MOVE_TACKLE, MOVE_HEADBUTT })
  end
  F.check("party built", F.r8(S.gPartiesCount) == 2, "count " .. F.r8(S.gPartiesCount))
  for _, id in ipairs(EIGHTH_BADGE) do setFlag(id) end
  -- Every Kanto gym trainer beaten, so none of them stops the walk to the leader.
  for i = 0, 79 do F.w8(F.sb3() + S.SaveBlock3.kantoTrainerFlags + i, 0xFF) end
  for _, l in ipairs(LEADERS.kanto) do
    local bit = l[2][1] - KANTO_TRAINER_ID_OFFSET
    local a = F.sb3() + S.SaveBlock3.kantoTrainerFlags + bit // 8
    F.w8(a, F.r8(a) & ~(1 << (bit % 8)) & 0xFF)
  end
  flagClear(FLAG_HIDE_VIRIDIAN_GIOVANNI)
  setFlag(FLAG_RELEASED_BEASTS)
  flagClear(FLAG_HIDE_JOHTO_GYM_LEADERS)
  flagClear(FLAG_HIDE_OLIVINE_CITY_GYM_JASMINE)
  flagClear(FLAG_HIDE_PETALBURG_GYM_NORMAN)
  flagClear(FLAG_HIDE_MAUVILLE_GYM_WATTSON)
  for index, l in ipairs(LEADERS[REGION]) do
    if l[1] == "norman" then setVar(VAR_PETALBURG_GYM_STATE, NORMAN_BATTLE_STATE) end
    F.L("== " .. l[1])
    if F.check(l[1] .. ": reached the leader", warpTo(l[4], l[5], l[6], l[7], l[1]), where()) then play(l, index, false) end
    if not SF then
      F.L("== " .. l[1] .. " rematch")
      setFlag(CHAMPION[REGION])
      local y = l[1] == "norman" and 108 or l[7]
      if F.check(l[1] .. "_rematch: reached the leader", warpTo(l[4], l[5], l[6], y, l[1] .. "_rematch"), where()) then
        play(l, index, true)
      end
      flagClear(CHAMPION[REGION])
    end
  end
  F.finish()
end)
