-- The in-battle UI added in #983 to #1006, played with real input and mashed.
--
--   * Battle Status (src/battle_info.c): L on the command menu, A opens a card, Down walks the
--     effect rows, L and R step through the battlers, B backs out. Every close must hand back the
--     sprite sheet tags, OBJ tiles, OBJ palette tags, heap and music it found, and land on the
--     command menu with the same cursor.
--   * What each effect row prints: the Perish Song count, one "Identified" row for Foresight plus
--     Miracle Eye, and a long list of about 25 effects walked row by row for screenshots.
--   * The opposing HP percentage in doubles: the Start toggle, a Battle Status round trip in either
--     state, and a hit.
--   * The Protect shield cue: spread moves, a multi-hit move, Feint, Wide Guard, Quick Guard,
--     Detect, Spiky Shield and the player's own Protect.
--   * A ghost battle without the Silph Scope: blank foe card, and the same sprites after Battle
--     Status or the Bag (no shadow under the ghost).
--
-- Knobs: PW_BUI_SEED=<n> mash seed, PW_BUI_ONLY=<text> scenario filter, PW_BUI_CYCLES=<n>,
-- PW_BUI_SHIFT=<n> frames idled before the held item icon scene (moves every roll in it).
--
-- The scenarios from items1 on (item icons, the boss line, more of the HP percentage and Battle Status)
-- run as BattleItemBossStress.lua, which sets PW_BUI_PART = 2 and runs this file.
-- The scenarios from brick on (what the Battle Status rows say against what the battle does) run as
-- BattleStatusFacts.lua, which sets PW_BUI_PART = 3. The held item icons after #1054 (Knock Off, Thief and
-- Covet by both sides in a single, a double and a tag battle) run as HeldItemIconStress.lua, PW_BUI_PART = 5.
-- The HP display after moves that change HP without a damage step (hpsync) runs as BattleHpSyncStress.lua,
-- which sets PW_BUI_PART = 6.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local PART = rawget(_G, "PW_BUI_PART") or 1
local F = require("lib").new(S, PART == 8 and "BattleKoEdgeStress" or PART == 7 and "BattleSelfKoStress"
  or PART == 6 and "BattleHpSyncStress" or PART == 5 and "HeldItemIconStress"
  or PART == 4 and "BattleComboStress" or PART == 3 and "BattleStatusFacts" or PART == 2 and "BattleItemBossStress"
  or "BattleUiStress")

local seed = tonumber(os.getenv("PW_BUI_SEED") or "1")
local only = os.getenv("PW_BUI_ONLY")
local CYCLES = tonumber(os.getenv("PW_BUI_CYCLES") or "24")
local rng = seed
local function rand(n) rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF; return (rng >> 16) % n end

local BP = S.BattlePokemon
local ITEM_OFF, LEVEL_OFF, SPECIES_OFF, STAGES_OFF, ABILITY_OFF = 48, 44, 0, 24, 32

-- Ids from include/constants (moves.h, items.h, species.h, abilities.h).
local MV = { SPLASH = 150, SWORDS_DANCE = 14, PERISH_SONG = 195, GRAVITY = 356, TRICK_ROOM = 433, MAGIC_ROOM = 478,
  WONDER_ROOM = 472, MUD_SPORT = 300, WATER_SPORT = 346, RAIN_DANCE = 240, ELECTRIC_TERRAIN = 604, REFLECT = 115,
  LIGHT_SCREEN = 113, SAFEGUARD = 219, MIST = 54, LUCKY_CHANT = 381, TAILWIND = 366, INGRAIN = 275, AQUA_RING = 392,
  FOCUS_ENERGY = 116, STOCKPILE = 254, MAGNET_RISE = 393, CHARGE = 268, IMPRISON = 286, POWER_TRICK = 379, MINIMIZE =
  107, AUTOTOMIZE = 475, LASER_FOCUS = 636, WISH = 273, SUBSTITUTE = 164, LEECH_SEED = 73, FORESIGHT = 193,
  MIRACLE_EYE = 357, TAUNT = 269, TORMENT = 259, ENCORE = 227, DISABLE = 50, EMBARGO = 373, HEAL_BLOCK = 377, YAWN =
  281, TELEKINESIS = 477, MEAN_LOOK = 212, CONFUSE_RAY = 109, GASTRO_ACID = 380, SPIKES = 191, TOXIC_SPIKES = 390,
  STEALTH_ROCK = 446, STICKY_WEB = 564, TAR_SHOT = 695, SALT_CURE = 792, OCTOLOCK = 699, THROAT_CHOP = 638, SMACK_DOWN
  = 479, FUTURE_SIGHT = 248, CURSE = 174, NIGHTMARE = 171, ATTRACT = 213, LOCK_ON = 199, WRAP = 35, SYRUP_BOMB = 831,
  DESTINY_BOND = 194, GRUDGE = 288, HAIL = 258, SNOWSCAPE = 809, SANDSTORM = 201, SUNNY_DAY = 241, AURORA_VEIL = 657,
  GRASSY_TERRAIN = 580, MISTY_TERRAIN = 581, PSYCHIC_TERRAIN = 641, FAIRY_LOCK = 587, TRICK_OR_TREAT = 567,
  FORESTS_CURSE = 571, BIDE = 117, UPROAR = 253, OUTRAGE = 200, FLY = 19, DIG = 91, DIVE = 291, SOLAR_BEAM = 76,
  HYPER_BEAM = 63, PSYCHIC_NOISE = 845, DRAGON_CHEER = 841, GLAIVE_RUSH = 790, PHANTOM_FORCE = 566, SKY_DROP = 507,
  BOUNCE = 340, PROTECT = 182, DETECT = 197, SWIFT = 129, DOUBLE_SLAP = 3, FEINT = 364, WIDE_GUARD = 469, QUICK_GUARD
  = 501, QUICK_ATTACK = 98, TACKLE = 33, SPIKY_SHIELD = 596, KINGS_SHIELD = 588, BANEFUL_BUNKER = 624, OBSTRUCT = 720,
  SILK_TRAP = 780, BURNING_BULWARK = 836, CRAFTY_SHIELD = 578, MAT_BLOCK = 561, ENDURE = 203, EARTHQUAKE = 89, SURF =
  57, FALSE_SWIPE = 206, TRANSFORM = 144, EXPLOSION = 153, U_TURN = 369, ROAR = 46, MEMENTO = 262, BATON_PASS = 226,
  ROCK_SLIDE = 157, GIGA_IMPACT = 416, FLING = 374, SHADOW_FORCE = 467, KNOCK_OFF = 282, THIEF = 168, COVET = 343,
  TRICK = 271, BUG_BITE = 450, RECOVER = 105, PSYCHIC = 94, HELPING_HAND = 270, FOLLOW_ME = 266 }
local IT = { LEFTOVERS = 472, SITRUS_BERRY = 523, ORANGE_MAIL = 199, CHOICE_BAND = 442, STICKY_BARB = 489, LIGHT_CLAY
  = 478, EJECT_BUTTON = 501, ORAN_BERRY = 520, MASTER_BALL = 4, TM01 = 582, SILPH_SCOPE = 752, DAMP_ROCK = 447,
  RED_CARD = 498, FOCUS_SASH = 481, AIR_BALLOON = 497, KINGS_ROCK = 465, BLACK_SLUDGE = 487, VENUSAURITE = 292,
  NORMALIUM_Z = 357, POKE_BALL = 1 }
local SPC = { MEW = 151, CHANSEY = 113, SNORLAX = 143, MAGIKARP = 129, PIDGEY = 16, DITTO = 132, GASTLY = 92, GENGAR =
  94, MAROWAK = 105, BLISSEY = 242, SHUCKLE = 213, WOBBUFFET = 202, GEODUDE = 74, SMEARGLE = 235, FLETCHINDER = 662,
  MUK = 89, REGIGIGAS = 486, KLEFKI = 707, UNOWN = 201, GYARADOS = 130 }
local AB = { BATTLE_ARMOR = 4, STICKY_HOLD = 60, MAGICIAN = 170, PICKPOCKET = 124, SLOW_START = 112, FLASH_FIRE = 18 }

-- ---------------------------------------------------------------- reading
local function decode(addr, max)
  local t = {}
  for i = 0, (max or 300) - 1 do
    local b = F.r8(addr + i)
    if b == 255 then break end
    if b >= 161 and b <= 170 then t[#t + 1] = string.char(48 + b - 161)
    elseif b >= 187 and b <= 212 then t[#t + 1] = string.char(65 + b - 187)
    elseif b >= 213 and b <= 238 then t[#t + 1] = string.char(97 + b - 213)
    elseif b == 0xAB then t[#t + 1] = "!" elseif b == 0xAC then t[#t + 1] = "?"
    elseif b == 0xAD then t[#t + 1] = "." elseif b == 0xB4 then t[#t + 1] = "'"
    elseif b == 0x5B then t[#t + 1] = "%"
    elseif b == 0 or b == 254 or b == 250 or b == 251 then t[#t + 1] = " " end
  end
  return table.concat(t)
end
local function battleText() return decode(S.gDisplayedStringBattle, 400) end
local function mon(b) return S.gBattleMons + b * BP.size end
local function hp(b) return F.r16(mon(b) + BP.hp) end
local function maxHp(b) return F.r16(mon(b) + BP.maxHP) end
local function item(b) return F.r16(mon(b) + ITEM_OFF) end

local function actionReady(b)
  local fn = F.r32(S.gBattlerControllerFuncs + 4 * (b or 0)) & ~1
  for _, p in ipairs(S.ActionInputFunctions) do if fn == p then return true end end
  return false
end
local function anyActionReady()
  for b = 0, 3 do if actionReady(b) then return b end end
  return nil
end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function inInfo() return F.cb2() == (S.BattleInfoMainCB & ~1) end
local function infoInput() return inInfo() and F.taskLive(S.Task_BattleMenuStatus_HandleInput) end
local function fading() return (F.r32(S.gPaletteFade + S.PaletteFade.activeWord) & 0x80000000) ~= 0 end

local function popcount8(v) local n = 0; while v > 0 do n = n + (v & 1); v = v >> 1 end return n end
local function heapUsed()
  local p, total = S.gHeap, 0
  for _ = 1, 1024 do
    if not (p >= S.gHeap and p < S.gHeap + 0x1c500) or F.r16(p + 2) ~= 0xa3a3 then return -1 end
    if F.r16(p) & 1 ~= 0 then total = total + (F.r32(p + 4) & 0x3ffff) end
    p = F.r32(p + 12); if p == S.gHeap then return total end
  end
  return -2
end
local function resources()
  local r = { tags = 0, tiles = 0, pals = 0, sprites = 0 }
  for i = 0, 63 do if F.r16(S.sSpriteTileRangeTags + 2 * i) ~= 0xFFFF then r.tags = r.tags + 1 end end
  for i = 0, 127 do r.tiles = r.tiles + popcount8(F.r8(S.sSpriteTileAllocBitmap + i)) end
  for i = 0, 15 do if F.r16(S.sSpritePaletteTags + 2 * i) ~= 0xFFFF then r.pals = r.pals + 1 end end
  for i = 0, S.Sprite.count - 1 do
    if F.r8(S.gSprites + i * S.Sprite.stride + S.Sprite.inUse) & 1 ~= 0 then r.sprites = r.sprites + 1 end
  end
  r.heap = heapUsed()
  r.song = F.r32(S.gMPlayInfo_BGM)
  r.bgm = F.r32(S.gMPlayInfo_BGM + 4) >> 31
  return r
end
local function resStr(r)
  return string.format("tags=%d tiles=%d pals=%d sprites=%d heap=%d song=%08X paused=%d",
    r.tags, r.tiles, r.pals, r.sprites, r.heap, r.song, r.bgm)
end
local function resSame(a, b)
  return a.tags == b.tags and a.tiles == b.tiles and a.pals == b.pals and a.sprites == b.sprites
    and a.heap == b.heap and a.song == b.song and a.bgm == b.bgm
end

-- ---------------------------------------------------------------- scene setup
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
-- createmon reads a flag word, then one halfword per flagged field: bit 0 the held item, bits 17 to
-- 20 the four moves, which must all differ.
local function createMon(species, level, moves, heldItem)
  local fn = S.ScrCmd_createmon | 1
  local b = { 0x23, fn & 255, (fn >> 8) & 255, (fn >> 16) & 255, fn >> 24, 0, 6 }
  local s1, s2 = le16(species); b[#b + 1] = s1; b[#b + 1] = s2
  b[#b + 1] = level; b[#b + 1] = 0
  local flags = 0x001E0000
  if heldItem and heldItem ~= 0 then flags = flags | 1 end
  for i = 0, 3 do b[#b + 1] = (flags >> (8 * i)) & 255 end
  if heldItem and heldItem ~= 0 then local i1, i2 = le16(heldItem); b[#b + 1] = i1; b[#b + 1] = i2 end
  for i = 1, 4 do local m1, m2 = le16(moves[i]); b[#b + 1] = m1; b[#b + 1] = m2 end
  b[#b + 1] = 0x02
  runFieldScript(b); F.idle(45)
end
local function clearParty()
  for off = 0, 6 * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function flag(n, on)
  local a = F.sb1() + S.SaveBlock1.flags + n // 8
  if on then F.w8(a, F.r8(a) | (1 << (n % 8))) else F.w8(a, F.r8(a) & ~(1 << (n % 8))) end
end
local function setOptions(textSpeed, style)
  local o = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(o, (F.r16(o) & ~(0x207)) | ((style or 1) << 9) | (textSpeed or 3))
end

local function waitAction(maxFrames, pressKey)
  for i = 1, maxFrames or 3000 do
    if inBattle() and anyActionReady() and not fading() then F.idle(12); return true end
    if F.reportCrash("waitAction") then return false end
    if not inBattle() and F.ow() then return false end
    if pressKey and i % 14 == 0 then F.press(pressKey, 2) end
    F.idle(1)
  end
  return false
end
local function startWild(species, level, species2, level2)
  local s1, s2 = le16(species)
  if species2 then
    local t1, t2 = le16(species2)
    runFieldScript({ 0xB6, s1, s2, level, 0, 0, t1, t2, level2 or level, 0, 0, 0xB7, 0x02 })
  else
    runFieldScript({ 0xB6, s1, s2, level, 0, 0, 0, 0, 0, 0, 0, 0xB7, 0x02 })
  end
  for i = 1, 2000 do
    if inBattle() and F.r8(S.gBattlersCount) >= (species2 and 4 or 2) and anyActionReady() then F.idle(30); return true end
    if F.reportCrash("start") then return false end
    if i % 20 == 0 then F.press("A", 2) end
    F.idle(1)
  end
  F.shot("start_failed")
  return false
end

-- The foes only ever Splash, and everyone keeps full PP.
local MOVE_SPLASH = 150
local function pacifyFoes(moveId)
  for b = 1, F.r8(S.gBattlersCount) - 1, 2 do
    for s = 0, 3 do F.w16(mon(b) + BP.moves + 2 * s, moveId or MOVE_SPLASH); F.w8(mon(b) + BP.pp + s, 30) end
  end
end
local function setMove(b, moveId)
  F.w16(mon(b) + BP.moves, moveId); F.w8(mon(b) + BP.pp, 30)
end
-- Fight, first move, and A again for a target prompt. Returns once the move menu has closed.
local function pickFirstMove(b)
  F.press("Up", 2); F.idle(8); F.press("Left", 2); F.idle(8); F.press("A", 2)
  for _ = 1, 200 do
    if (F.r32(S.gBattlerControllerFuncs + 4 * b) & ~1) == (S.HandleInputChooseMove & ~1) then break end
    F.idle(1)
  end
  F.idle(10); F.press("Up", 2); F.idle(8); F.press("Left", 2); F.idle(8); F.press("A", 2); F.idle(20)
  local fn = F.r32(S.gBattlerControllerFuncs + 4 * b) & ~1
  if fn == (S.HandleInputChooseTarget & ~1) or fn == ((S.HandleInputShowTargets or 0) & ~1)
    or fn == ((S.HandleInputShowEntireFieldTargets or 0) & ~1) then
    F.press("A", 2); F.idle(20)
  end
end
local textLog, partyKey, turnKey, turnMash, turnInput
local MASHKEYS = { "B", "L", "R", "Start", "Up", "Down", "Left", "Right", "A" }
local function turnText() return table.concat(textLog or {}, " | ") end
-- Plays one turn: every player battler uses its first move. watch(frame) runs each frame.
local function playTurn(watch, maxFrames)
  textLog = {}
  local last = ""
  for _ = 1, 2 do
    local b = anyActionReady()
    if not b then break end
    pickFirstMove(b)
    for _ = 1, 60 do if anyActionReady() or not actionReady(b) then break end F.idle(1) end
    if not anyActionReady() then break end
  end
  for i = 1, maxFrames or 4000 do
    local t = battleText()
    if t ~= last then last = t; textLog[#textLog + 1] = t end
    if watch then watch(i) end
    if F.reportCrash("turn") then return false end
    local cb = F.cb2()
    if cb == (S.CB2_Overworld & ~1) then return false end
    if cb == (S.CB2_UpdatePartyMenu & ~1) then
      -- A forced switch: send out the next live Pokemon.
      if not partyKey then partyKey = F.forcedSwitchKeys(); F.idle(40) end
      if not fading() then F.press(partyKey(), 2) end
      F.idle(24)
    else
      partyKey = nil
      if inBattle() and anyActionReady() and i > 30 and not fading() then F.idle(10); return true end
      if turnInput and turnInput(i) then
        -- the scene pressed or idled this frame itself
      elseif turnMash and not battleText():find("What will", 1, true) then
        if rand(2) == 0 then F.press(MASHKEYS[1 + rand(#MASHKEYS)], 1 + rand(2)) else F.idle(1) end
      elseif i % 16 == 0 then F.press(turnKey or "B", 2) else F.idle(1) end
    end
  end
  return false
end
local function useMove(moveId, watch)
  setMove(0, moveId)
  if F.r8(S.gBattlersCount) == 4 and hp(2) > 0 then setMove(2, MOVE_SPLASH) end
  return playTurn(watch)
end
local function runAway()
  -- Wild battles end by handing the foes 1 HP and a Swift.
  for b = 1, F.r8(S.gBattlersCount) - 1, 2 do if hp(b) > 1 then F.w16(mon(b) + BP.hp, 1) end end
  for b = 0, F.r8(S.gBattlersCount) - 1, 2 do setMove(b, 129) end
  for _ = 1, 6 do
    if not inBattle() then break end
    if anyActionReady() then
      for b = 1, F.r8(S.gBattlersCount) - 1, 2 do if hp(b) > 1 then F.w16(mon(b) + BP.hp, 1) end end
      playTurn()
    else F.press("B", 2); F.idle(10) end
  end
  for _ = 1, 1500 do
    if F.ow() then break end
    F.press("B", 2); F.idle(8)
  end
  F.idle(60)
  if not F.ow() then
    F.shot("run_away_stuck")
    F.L(string.format("  stuck: cb2=%08X text=%s hp=%d/%d", F.cb2(), battleText():sub(1, 80), hp(1), hp(3)))
  end
  return F.ow()
end

-- ---------------------------------------------------------------- Battle Status
local function openInfo(tag)
  if not anyActionReady() then return false end
  F.press("L", 2)
  for _ = 1, 300 do
    if infoInput() and not fading() then F.idle(4); return true end
    if F.reportCrash("open " .. tag) then return false end
    F.idle(1)
  end
  return false
end
local function closeInfo(tag)
  for _ = 1, 6 do
    if not inInfo() then break end
    if infoInput() and not fading() then F.press("B", 2) end
    F.idle(20)
  end
  for _ = 1, 400 do
    if inBattle() and anyActionReady() and not fading() then F.idle(20); return true end
    if F.reportCrash("close " .. tag) then return false end
    F.idle(1)
  end
  return false
end
local function infoKey(k, settle) F.press(k, 2); F.idle(settle or 14) end
local function waitInput(n)
  for _ = 1, n or 120 do if infoInput() and not fading() then F.idle(3); return true end F.idle(1) end
  return false
end

-- Opens the screen, takes a look at every card and row, closes it, and checks what came back.
local function tour(tag, opts)
  opts = opts or {}
  local before = resources()
  local cursor = F.r8(S.gActionSelectionCursor)
  if not F.check(tag .. ": Battle Status opens", openInfo(tag)) then return false end
  F.shot(tag .. "_overview")
  local cards = F.r8(S.gBattlersCount)
  local walk = opts.cards or cards
  -- A fainted battler with no replacement leaves a blank card that A does not open; the B that
  -- would close its details would close the screen instead. Only the overview is looked at then.
  for b = 0, cards - 1 do
    if hp(b) == 0 and walk > 0 then walk = 0; F.L("  " .. tag .. ": battler " .. b .. " has fainted, overview only") end
  end
  for c = 1, walk do
    infoKey("A"); waitInput()
    F.shot(tag .. "_card" .. c)
    for d = 1, opts.rows or 0 do
      infoKey("Down", 10)
      if opts.shootRows then F.shot(tag .. "_card" .. c .. "_row" .. d) end
    end
    infoKey("B"); waitInput()
    if cards == 4 then infoKey(c % 2 == 1 and "Right" or "Down") if c == 2 then infoKey("Left") end
    else infoKey("Down") end
  end
  local okClose = closeInfo(tag)
  F.check(tag .. ": B returns to the command menu", okClose)
  local after = resources()
  F.check(tag .. ": sprites, sheets, palettes, heap and music come back", resSame(before, after),
    "before " .. resStr(before) .. " after " .. resStr(after))
  F.check(tag .. ": command cursor kept", F.r8(S.gActionSelectionCursor) == cursor,
    cursor .. " -> " .. F.r8(S.gActionSelectionCursor))
  F.shot(tag .. "_back")
  return okClose
end

-- Seeded mash across the whole screen, including the fades in and out.
local KEYS = { "A", "B", "L", "R", "Start", "Select", "Up", "Down", "Left", "Right" }
local function mashCycle(tag, n)
  local before = resources()
  F.press("L", 2)
  local frames = 40 + rand(200)
  for _ = 1, frames do
    if F.reportCrash("mash " .. tag .. n) then return false end
    if rand(3) == 0 then
      local k = KEYS[1 + rand(#KEYS)]
      -- In the battle itself only L may be mashed: anything else picks an action.
      if inInfo() then F.press(k, 1 + rand(2)) elseif rand(2) == 0 then F.press("L", 1) else F.idle(1) end
    else F.idle(1) end
  end
  local ok = true
  if inInfo() then ok = closeInfo(tag .. n) else
    ok = false
    for _ = 1, 400 do
      if inInfo() then ok = closeInfo(tag .. n); break end
      if inBattle() and anyActionReady() and not fading() then ok = true; break end
      F.idle(1)
    end
  end
  if not ok then
    F.shot(tag .. "_stuck" .. n)
    return F.check(tag .. ": mash cycle " .. n .. " returns to the command menu", false,
      string.format("cb2=%08X seed=%d", F.cb2(), seed))
  end
  F.idle(30)
  local after = resources()
  if not resSame(before, after) then
    F.shot(tag .. "_leak" .. n)
    return F.check(tag .. ": mash cycle " .. n .. " leaks nothing", false,
      "seed=" .. seed .. " before " .. resStr(before) .. " after " .. resStr(after))
  end
  return true
end
local function mash(tag, cycles)
  local done = 0
  for n = 1, cycles do
    if not mashCycle(tag, n) then break end
    done = done + 1
  end
  F.check(tag .. ": " .. cycles .. " mashed open and close cycles", done == cycles, "done=" .. done .. " seed=" .. seed)
  F.shot(tag .. "_after_mash")
end

-- ---------------------------------------------------------------- scenarios
local SP = { BULBASAUR = 1, CHARIZARD = 6, PIDGEY = 16, CHANSEY = 113, SNORLAX = 143, MEW = 151, MAGIKARP = 129,
  BLISSEY = 242, SHUCKLE = 213 }

local function sceneSingles()
  clearParty(); createMon(SP.MEW, 100, { 33, 45, 14, 150 }, 0)
  if not F.check("singles: wild battle starts", startWild(SP.CHANSEY, 30)) then return end
  pacifyFoes()
  tour("singles", { rows = 2 })
  mash("singles", CYCLES)
  tour("singles_after", {})
  F.check("singles: the battle still plays a turn", useMove(14)) -- Swords Dance
  tour("singles_sd", { rows = 1 })
  F.check("singles: field returns", runAway())
end

local function sceneDoubles()
  clearParty(); createMon(SP.MEW, 100, { 33, 45, 14, 150 }, 0); createMon(SP.SNORLAX, 100, { 150, 33, 45, 39 }, 0)
  if not F.check("doubles: wild double starts", startWild(SP.CHANSEY, 30, SP.PIDGEY, 30)) then return end
  pacifyFoes()
  tour("doubles", { rows = 1 })
  mash("doubles", CYCLES)
  tour("doubles_after", {})
  F.check("doubles: field returns", runAway())
end

-- Every row the screen can show for a wild single, built up with real moves from both sides, then
-- read row by row. The foe page comes first, then the player's.
local function sceneEffects()
  clearParty(); createMon(SPC.MEW, 100, { 33, 45, 14, 150 }, IT.LEFTOVERS)
  if not F.check("effects: wild battle starts", startWild(SPC.SNORLAX, 100)) then return end
  local function heal()
    for b = 0, 1 do F.w16(mon(b) + BP.hp, maxHp(b)); F.w32(mon(b) + BP.status1, 0) end
  end
  -- { player move, foe move }
  local plan = {
    { MV.SPIKES, MV.STOCKPILE }, { MV.SPIKES, MV.STOCKPILE }, { MV.SPIKES, MV.FOCUS_ENERGY },
    { MV.TOXIC_SPIKES, MV.INGRAIN }, { MV.TOXIC_SPIKES, MV.AQUA_RING }, { MV.STEALTH_ROCK, MV.IMPRISON },
    { MV.STICKY_WEB, MV.POWER_TRICK }, { MV.LEECH_SEED, MV.CHARGE }, { MV.FORESIGHT, MV.AUTOTOMIZE },
    { MV.MIRACLE_EYE, MV.SPLASH }, { MV.TAR_SHOT, MV.SPLASH }, { MV.SALT_CURE, MV.SPLASH },
    { MV.GASTRO_ACID, MV.SPLASH }, { MV.SMACK_DOWN, MV.SPLASH },
    { MV.GRAVITY, MV.LIGHT_SCREEN }, { MV.TRICK_ROOM, MV.REFLECT }, { MV.MAGIC_ROOM, MV.SAFEGUARD },
    { MV.WONDER_ROOM, MV.MIST }, { MV.HAIL, MV.LUCKY_CHANT }, { MV.ELECTRIC_TERRAIN, MV.TAILWIND },
    { MV.EMBARGO, MV.MUD_SPORT }, { MV.HEAL_BLOCK, MV.WATER_SPORT }, { MV.FUTURE_SIGHT, MV.LASER_FOCUS },
    { MV.OCTOLOCK, MV.MINIMIZE }, { MV.TELEKINESIS, MV.WISH }, { MV.THROAT_CHOP, MV.SPLASH },
    { MV.DISABLE, MV.SPLASH }, { MV.PERISH_SONG, MV.SPLASH }, { MV.CONFUSE_RAY, MV.SPLASH },
  }
  -- A foe's move for a turn is fixed when that turn's command menu opens, so each one is written a
  -- turn ahead, behind a lead-in turn.
  local played = 0
  pacifyFoes(plan[1][2]); useMove(MV.SPLASH)
  for n, t in ipairs(plan) do
    heal(); pacifyFoes(plan[n + 1] and plan[n + 1][2] or MV.SPLASH)
    if not useMove(t[1]) then break end
    played = n
    F.L(string.format("  turn %d: %s", n, turnText():sub(1, 400)))
  end
  F.check("effects: every setup turn played", played == #plan, "played=" .. played)
  heal()
  local before = resources()
  if F.check("effects: Battle Status opens", openInfo("effects")) then
    F.shot("effects_overview")
    infoKey("A"); waitInput(); F.shot("effects_foe_row0")
    for d = 1, 40 do infoKey("Down", 12); F.shot("effects_foe_row" .. d) end
    infoKey("R"); waitInput(); F.shot("effects_own_row0")
    for d = 1, 40 do infoKey("Down", 12); F.shot("effects_own_row" .. d) end
    for d = 1, 45 do infoKey("Up", 6) end
    F.shot("effects_own_top")
    infoKey("B"); waitInput()
    F.check("effects: B returns to the command menu", closeInfo("effects"))
    local after = resources()
    F.check("effects: nothing leaked with a full list", resSame(before, after),
      "before " .. resStr(before) .. " after " .. resStr(after))
  end
  mash("effects", 6)
  F.check("effects: field returns", runAway())
end

-- Perish Song counted down on the screen, turn by turn.
-- ---------------------------------------------------------------- reading what the effects list drew
-- The detail page's effects list is the window at tile (17, 0). Its pixel buffer is 4bpp tiles.
local function effectsWindow()
  for w = 0, 31 do
    local a = S.gWindows + w * S.Window.stride
    local data = F.r32(a + S.Window.tileData)
    if data ~= 0 and F.r8(a + S.Window.tilemapLeft) == 17 and F.r8(a + S.Window.tilemapTop) == 0 and F.r8(a + S.Window.bg) == 0 then
      return data, F.r8(a + S.Window.width), F.r8(a + S.Window.height)
    end
  end
end
local function winPixel(data, wTiles, x, y)
  local tile = (y // 8) * wTiles + (x // 8)
  local byte = F.r8(data + tile * 32 + (y % 8) * 4 + ((x % 8) // 2))
  if x % 2 == 0 then return byte & 15 end
  return byte >> 4
end
-- The title takes the top of the window. Row n of the list is 12 pixels tall from y = 24.
local ROW0_Y0, ROW0_Y1, ROW1_Y0, ROW1_Y1 = 24, 35, 37, 47
-- Leftmost and rightmost inked column inside a box of the effects list, or nil when the box is empty.
local function effectsInk(x0, x1, y0, y1)
  local data, wTiles, hTiles = effectsWindow()
  if not data then return nil, nil, "no effects window" end
  local bg = 0 -- the list is printed on a transparent fill
  local lo, hi
  for x = x0, math.min(x1, wTiles * 8 - 1) do
    for y = y0, math.min(y1, hTiles * 8 - 1) do
      if winPixel(data, wTiles, x, y) ~= bg then lo = lo or x; hi = x; break end
    end
  end
  return lo, hi
end
local function visibleSprites()
  local n = 0
  for i = 0, 63 do
    local f = F.r8(S.gSprites + i * S.Sprite.stride + S.Sprite.inUse)
    if f & 1 ~= 0 and f & 4 == 0 then n = n + 1 end
  end
  return n
end

local function scenePerish()
  clearParty(); createMon(SPC.MEW, 100, { 33, 45, 14, 150 }, 0)
  if not F.check("perish: wild battle starts", startWild(SPC.SNORLAX, 50)) then return end
  pacifyFoes()
  F.check("perish: Perish Song plays", useMove(MV.PERISH_SONG))
  F.L("  " .. turnText():sub(1, 300))
  -- The row reads "3 turns", "2 turns", then the count of one. The text is right aligned and the digits share
  -- a width, so a singular "1 turn" starts further right than "2 turns".
  local edge = {}
  for n = 1, 3 do
    if not anyActionReady() then break end
    if openInfo("perish" .. n) then
      infoKey("A"); waitInput(); F.shot("perish_count_" .. (4 - n))
      edge[4 - n] = effectsInk(50, 103, ROW0_Y0, ROW0_Y1)
      infoKey("B"); waitInput(); closeInfo("perish" .. n)
    end
    useMove(MV.SPLASH)
    F.L("  " .. turnText():sub(1, 300))
  end
  F.L(string.format("  perish row left edge: count 3 at x=%s, count 2 at x=%s, count 1 at x=%s", tostring(edge[3]), tostring(edge[2]), tostring(edge[1])))
  F.check("perish: counts 3 and 2 draw the same width", edge[3] ~= nil and edge[3] == edge[2], "3:" .. tostring(edge[3]) .. " 2:" .. tostring(edge[2]))
  F.check("perish: a count of one reads \"1 turn\", not \"1 turns\"", edge[1] ~= nil and edge[2] ~= nil and edge[1] >= edge[2] + 3,
    "count 1 starts at x=" .. tostring(edge[1]) .. ", count 2 at x=" .. tostring(edge[2]))
  for _ = 1, 1500 do if F.ow() then break end F.press("B", 2); F.idle(8) end
  F.idle(120); F.dismiss(20)
  F.check("perish: field returns", F.ow())
end

-- ---------------------------------------------------------------- sprites on the battle screen
local SPR = { template = 0x14, callback = 0x1C, x = 0x20, y = 0x22, x2 = 0x24, y2 = 0x26, oam = 0 }
local function spritesWhere(pred)
  local out = {}
  for i = 0, S.Sprite.count - 1 do
    local a = S.gSprites + i * S.Sprite.stride
    if F.r8(a + S.Sprite.inUse) & 1 ~= 0 and pred(a) then
      out[#out + 1] = { id = i, x = F.rs16(a + SPR.x) + F.rs16(a + SPR.x2), y = F.rs16(a + SPR.y) + F.rs16(a + SPR.y2),
        tile = F.r16(a + 4) & 0x3FF, pal = F.r8(a + 5) >> 4 }
    end
  end
  return out
end
local function cbIs(a, list)
  local cb = F.r32(a + SPR.callback) & ~1
  for _, f in ipairs(list) do if cb == (f & ~1) then return true end end
  return false
end
local function shields()
  return spritesWhere(function(a) return F.r32(a + SPR.template) == S.gProtectSpriteTemplate
    or cbIs(a, { S.AnimProtect, S.AnimProtect_Step }) end)
end
local function itemIcons()
  return spritesWhere(function(a) return cbIs(a, { S.AnimKnockOffItem, S.AnimItemSteal, S.AnimItemSteal_Step1,
    S.AnimItemSteal_Step2, S.AnimItemSteal_Step3 }) end)
end
-- Watches a turn for a kind of sprite: the most seen at once, where, under which message, and a
-- screenshot the first few frames one is alive.
local function watcher(find, tag)
  local w = { max = 0, frames = 0, impact = 0, at = {}, shots = 0, text = {} }
  w.fn = function()
    local list = find()
    if #list > 0 then
      w.frames = w.frames + 1
      if #list > w.max then w.max = #list end
      for _, sp in ipairs(list) do w.at[#w.at + 1] = sp end
      local t = battleText():sub(1, 40)
      if w.text[#w.text] ~= t then w.text[#w.text + 1] = t end
      -- The guarding move's own animation uses the same shield. Frames outside it are the impact cue.
      if not (t:find("used Protect", 1, true) or t:find("used Detect", 1, true) or t:find("used SpikyShield", 1, true)) then
        w.impact = w.impact + 1
      end
      if tag and (w.frames == 6 or w.frames == 14) and w.shots < 6 then w.shots = w.shots + 1; F.shot(tag .. "_f" .. w.frames) end
    end
  end
  w.where = function()
    local seen, parts = {}, {}
    for _, sp in ipairs(w.at) do
      local k = (sp.x // 8) .. "," .. (sp.y // 8)
      if not seen[k] then seen[k] = true; parts[#parts + 1] = sp.x .. "," .. sp.y end
      if #parts >= 6 then break end
    end
    return table.concat(parts, " ")
  end
  return w
end

-- ---------------------------------------------------------------- HP percentage
local FLAG_QOL_FOE_HP_PERCENT = 0x2F
local function hpFlags()
  local bd = F.r32(F.r32(S.gBattleSpritesDataPtr))
  local t = {}
  for b = 0, 3 do t[#t + 1] = (F.r16(bd + b * 4) >> 4) & 1 end
  return table.concat(t, "")
end

local function pctPixels(b)
  local hb = F.r8(S.gHealthboxSpriteIds + b)
  local s2 = F.r16(S.gSprites + hb * 68 + 6)
  local tn = F.r16(S.gSprites + s2 * 68 + 4) & 0x3FF
  local n = 0
  for _, t in ipairs({ 5, 6, 7, 13, 14, 15 }) do
    for w = 0, 7 do if F.r32(0x06010000 + (tn + t) * 32 + w * 4) ~= 0 then n = n + 1 end end
  end
  return n
end

-- Doubles: Start toggles the HP numbers, and the opposing percentage follows it. A Battle Status round trip
-- keeps whichever state was showing. pctPixels counts inked words where the percentage is printed.
local function sceneHud()
  flag(FLAG_QOL_FOE_HP_PERCENT, true)
  clearParty(); createMon(SPC.MEW, 100, { 33, 45, 129, 150 }, 0); createMon(SPC.SNORLAX, 100, { 150, 33, 45, 39 }, 0)
  if not F.check("hud: wild double starts", startWild(SPC.CHANSEY, 100, SPC.PIDGEY, 100)) then return end
  pacifyFoes()
  local off = pctPixels(1)
  F.check("hud: doubles start with the percentage hidden", hpFlags() == "0000", hpFlags())
  local function expect(tag, on)
    local a, b = pctPixels(1), pctPixels(3)
    F.shot("hud_" .. tag)
    if on then
      F.check("hud " .. tag .. ": both foes show a percentage", a > off + 5 and b > off + 5 and hpFlags() == "1111", a .. "/" .. b .. " flags " .. hpFlags())
    else
      F.check("hud " .. tag .. ": no percentage is left behind", a == off and b == off and hpFlags() == "0000", a .. "/" .. b .. " flags " .. hpFlags())
    end
  end
  F.press("Start", 2); F.idle(30); expect("on1", true)
  F.press("Start", 2); F.idle(30); expect("off1", false)
  F.press("Start", 2); F.idle(30); expect("on2", true)
  tour("hud_status_on", { cards = 0 }); F.idle(30); expect("after_status_on", true)
  F.press("Start", 2); F.idle(30); expect("off2", false)
  tour("hud_status_off", { cards = 0 }); F.idle(30); expect("after_status_off", false)
  F.press("Start", 2); F.idle(30); expect("on3", true)
  F.check("hud: Swift plays with the percentage up", useMove(MV.SWIFT))
  F.shot("hud_after_swift")
  F.check("hud: the percentage is still drawn after a hit", pctPixels(1) > off + 5 and pctPixels(3) > off + 5)
  F.check("hud: field returns", runAway())
  flag(FLAG_QOL_FOE_HP_PERCENT, false)
end

-- ---------------------------------------------------------------- Protect shield
local function sceneProtect()
  clearParty(); createMon(SPC.MEW, 100, { 33, 45, 14, 150 }, 0); createMon(SPC.SNORLAX, 100, { 150, 33, 45, 39 }, 0)
  if not F.check("protect: wild double starts", startWild(SPC.CHANSEY, 100, SPC.SNORLAX, 100)) then return end
  local function topUp() for b = 0, 3 do F.w16(mon(b) + BP.hp, maxHp(b)) end end
  local function turn(t)
    local tag, mine, want = t[1], t[2], t[4]
    topUp()
    local before = resources()
    local w = watcher(shields, "protect_" .. tag)
    local ok = useMove(mine, w.fn)
    local after = resources()
    F.L(string.format("  %s: shields max=%d frames=%d at %s under [%s] text %s", tag, w.max, w.frames, w.where(),
      table.concat(w.text, " / "), turnText():sub(1, 260)))
    F.shot("protect_" .. tag .. "_after")
    F.check("protect " .. tag .. ": turn completes", ok)
    if want then F.check("protect " .. tag .. ": shield cue count", want(w), "max=" .. w.max .. " frames=" .. w.frames .. " impact=" .. w.impact) end
    F.check("protect " .. tag .. ": nothing left behind", resSame(before, after), "before " .. resStr(before) .. " after " .. resStr(after))
  end
  local none = function(w) return w.impact == 0 end
  local one = function(w) return w.impact == 16 end -- one blocked target
  local two = function(w) return w.impact == 32 end -- a spread move blocked by both foes
  -- { tag, player move, foe move, expectation }.
  local list = {
    { "swift_both", MV.SWIFT, MV.PROTECT, two }, { "rest1", MV.SPLASH, MV.SPLASH, none },
    { "double_slap", MV.DOUBLE_SLAP, MV.PROTECT, one }, { "rest2", MV.SPLASH, MV.SPLASH, none },
    { "feint", MV.FEINT, MV.PROTECT, none }, { "rest3", MV.SPLASH, MV.SPLASH, none },
    { "wide_guard", MV.SWIFT, MV.WIDE_GUARD, two }, { "rest4", MV.SPLASH, MV.SPLASH, none },
    { "quick_guard", MV.QUICK_ATTACK, MV.QUICK_GUARD, one }, { "rest5", MV.SPLASH, MV.SPLASH, none },
    { "detect", MV.SWIFT, MV.DETECT, two }, { "rest6", MV.SPLASH, MV.SPLASH, none },
    { "spiky_shield", MV.TACKLE, MV.SPIKY_SHIELD, one }, { "rest7", MV.SPLASH, MV.SPLASH, none },
    { "earthquake", MV.EARTHQUAKE, MV.PROTECT, two }, { "rest8", MV.SPLASH, MV.SPLASH, none },
    { "own_protect", MV.PROTECT, MV.TACKLE }, -- the foes pick their own targets, so the cue is only logged
  }
  pacifyFoes(MV.SPLASH); useMove(MV.SPLASH)
  for _, t in ipairs(list) do
    pacifyFoes(t[3])
    turn(t)
  end
  F.check("protect: field returns", runAway())
end

-- ---------------------------------------------------------------- the unidentified ghost
-- Foresight and Miracle Eye both mark the target as identified. The list shows that state once.
local function sceneIdentified()
  clearParty(); createMon(SPC.MEW, 100, { 33, 45, 14, 150 }, 0)
  if not F.check("identified: wild battle starts", startWild(SPC.SNORLAX, 100)) then return end
  pacifyFoes()
  F.check("identified: Foresight plays", useMove(MV.FORESIGHT))
  if openInfo("ident1") then
    infoKey("A"); waitInput(); F.shot("identified_foresight")
    F.check("identified: Foresight alone lists one row", effectsInk(10, 60, ROW0_Y0, ROW0_Y1) ~= nil and effectsInk(10, 60, ROW1_Y0, ROW1_Y1) == nil)
    infoKey("B"); waitInput(); closeInfo("ident1")
  end
  F.check("identified: Miracle Eye plays", useMove(MV.MIRACLE_EYE))
  if openInfo("ident2") then
    infoKey("A"); waitInput(); F.shot("identified_both")
    local first, second = effectsInk(10, 60, ROW0_Y0, ROW0_Y1), effectsInk(10, 60, ROW1_Y0, ROW1_Y1)
    F.check("identified: the first row is drawn", first ~= nil)
    F.check("identified: Foresight plus Miracle Eye still lists \"Identified\" once", second == nil, "second row ink at x=" .. tostring(second))
    infoKey("B"); waitInput(); closeInfo("ident2")
  end
  F.check("identified: field returns", runAway())
end

-- A ghost without the Silph Scope: the foe card is blank, A opens nothing, and coming back from Battle Status
-- or the Bag redraws the ghost as the intro drew it (no shadow of the hidden species).
local function sceneGhost()
  clearParty(); createMon(SPC.MEW, 100, { 33, 45, 14, 150 }, 0)
  local fn = S.StartMarowakBattle | 1
  local g1, g2 = le16(92) -- Gastly, a species that casts a shadow
  runFieldScript({ 0xB6, g1, g2, 30, 0, 0, 0, 0, 0, 0, 0, 0x23, fn & 255, (fn >> 8) & 255, (fn >> 16) & 255, fn >> 24, 0x27, 0x02 })
  local started = false
  for i = 1, 2000 do
    if inBattle() and F.r8(S.gBattlersCount) >= 2 and anyActionReady() then F.idle(30); started = true; break end
    if i % 20 == 0 then F.press("A", 2) end
    F.idle(1)
  end
  if not F.check("ghost: battle starts", started, string.format("flags=%08X", F.battleFlags())) then return end
  F.idle(40)
  local r0, v0 = resources(), visibleSprites()
  F.shot("ghost_start")
  if F.check("ghost: Battle Status opens", openInfo("ghost")) then
    F.shot("ghost_overview")
    infoKey("A", 30); F.shot("ghost_a_on_foe")
    F.check("ghost: A on the ghost opens nothing", infoInput())
    F.check("ghost: B returns to the command menu", closeInfo("ghost"))
    F.idle(40); F.shot("ghost_after_status")
    local r1, v1 = resources(), visibleSprites()
    F.L(string.format("  ghost visible sprites: %d before Battle Status, %d after", v0, v1))
    F.check("ghost: nothing leaked", resSame(r0, r1), "before " .. resStr(r0) .. " after " .. resStr(r1))
    F.check("ghost: Battle Status brings back the same sprites (no shadow under the ghost)", v1 == v0, v0 .. " visible before, " .. v1 .. " after")
  end
  F.press("Right", 2); F.idle(10); F.press("A", 2); F.idle(120)
  for _ = 1, 600 do if inBattle() and anyActionReady() then break end F.press("B", 2); F.idle(10) end
  F.idle(40); F.shot("ghost_after_bag")
  F.check("ghost: the Bag brings back the same sprites", visibleSprites() == v0, v0 .. " visible before, " .. visibleSprites() .. " after")
  F.press("Left", 2); F.idle(10)
  mash("ghost", 4)
  F.press("Down", 2); F.idle(10); F.press("Right", 2); F.idle(10); F.press("A", 2)
  for _ = 1, 1500 do if F.ow() then break end F.press("B", 2); F.idle(8) end
  F.idle(90); F.dismiss(20)
  F.check("ghost: field returns", F.ow())
end

-- ---------------------------------------------------------------- held item icon (#983)
local IT2 = { VENUSAURITE = 292, NORMALIUM_Z = 357, REVIVE = 33, POTION = 28 }
local MV2 = { DIG = 91, STEALTH_ROCK = 446, WHIRLWIND = 18, DRAGON_TAIL = 525 }
local function startWildHolding(species, level, heldItem, species2, level2, heldItem2)
  local s1, s2 = le16(species)
  local i1, i2 = le16(heldItem or 0)
  local t1, t2 = le16(species2 or 0)
  local j1, j2 = le16(heldItem2 or 0)
  runFieldScript({ 0xB6, s1, s2, level, i1, i2, t1, t2, species2 and (level2 or level) or 0, j1, j2, 0xB7, 0x02 })
  for i = 1, 2000 do
    if inBattle() and F.r8(S.gBattlersCount) >= (species2 and 4 or 2) and anyActionReady() then F.idle(30); return true end
    if F.reportCrash("start") then return false end
    if i % 20 == 0 then F.press("A", 2) end
    F.idle(1)
  end
  F.shot("start_failed")
  return false
end
local function setItem(b, id) F.w16(mon(b) + ITEM_OFF, id) end
local function setAbility(b, id) F.w16(mon(b) + ABILITY_OFF, id) end
local function allIcons()
  return spritesWhere(function(a) return cbIs(a, { S.AnimKnockOffItem, S.AnimKnockOffOpponentsItem, S.AnimItemSteal,
    S.AnimItemSteal_Step1, S.AnimItemSteal_Step2, S.AnimItemSteal_Step3 }) end)
end
local function matrices()
  local n = 0
  for i = 0, 3 do n = n + popcount8(F.r8(S.gOamMatrixAllocBitmap + i)) end
  return n
end
-- What the icon is drawing: its 16 tiles and its 16 colours, as two sums, and how much of each is not blank.
local function iconPixels(sp)
  local tiles, inked = 0, 0
  for w = 0, 127 do
    local v = F.r32(0x06010000 + sp.tile * 32 + w * 4)
    tiles = (tiles * 31 + v) & 0x7FFFFFFF
    if v ~= 0 then inked = inked + 1 end
  end
  local pal, colours = 0, 0
  for c = 1, 15 do
    local v = F.r16(0x05000200 + sp.pal * 32 + c * 2)
    pal = (pal * 31 + v) & 0x7FFFFFFF
    if v ~= 0 then colours = colours + 1 end
  end
  return { tiles = tiles, inked = inked, pal = pal, colours = colours }
end
-- Follows the item icon through one turn: how long it lived, where it went, what it drew, how many
-- sheets, palettes and matrices were out while it was up, and the message it flew under.
local function iconWatcher(tag)
  local w = { frames = 0, max = 0, runs = 0, text = {}, peakPals = 0, peakTiles = 0 }
  local was = false
  w.fn = function()
    local list = allIcons()
    if #list == 0 then was = false; return end
    if not was then w.runs = w.runs + 1; w.runFrames = 0 end
    was = true
    w.frames = w.frames + 1; w.runFrames = w.runFrames + 1
    if #list > w.max then w.max = #list end
    local sp = list[1]
    if not w.first then w.first = sp end
    w.last = sp
    local t = battleText():sub(1, 50)
    if w.text[#w.text] ~= t then w.text[#w.text + 1] = t end
    if w.runFrames == 10 then
      local px = iconPixels(sp)
      w.px = w.px or px
      w.pxAll = w.pxAll or {}; w.pxAll[#w.pxAll + 1] = px
      local r = resources()
      if r.pals > w.peakPals then w.peakPals = r.pals end
      if r.tiles > w.peakTiles then w.peakTiles = r.tiles end
      if tag then F.shot(tag .. "_icon" .. w.runs) end
    end
  end
  return w
end
local function iconStr(w)
  if not w.first then return "no icon" end
  local px = w.px or { tiles = 0, inked = 0, pal = 0, colours = 0 }
  return string.format("icon runs=%d frames=%d max=%d from %d,%d to %d,%d tile=%d pal=%d inked=%d colours=%d sum=%08X/%08X under [%s]",
    w.runs, w.frames, w.max, w.first.x, w.first.y, w.last.x, w.last.y, w.first.tile, w.first.pal, px.inked, px.colours,
    px.tiles, px.pal, table.concat(w.text, " / "))
end
local SCENE_OFF_BIT = 0x400
local function battleScene(on)
  local o = F.sb2() + S.SaveBlock2.optionsU16
  if on then F.w16(o, F.r16(o) & ~SCENE_OFF_BIT) else F.w16(o, F.r16(o) | SCENE_OFF_BIT) end
end

local function sceneItems()
  clearParty(); createMon(SPC.MEW, 100, { MV.KNOCK_OFF, MV.THIEF, MV.COVET, MV.SPLASH }, 0)
  if not F.check("items: wild battle starts", startWildHolding(SPC.SNORLAX, 100, IT.LEFTOVERS)) then return end
  pacifyFoes()
  local sums = {}
  local function heal() for b = 0, 1 do F.w16(mon(b) + BP.hp, maxHp(b)); F.w32(mon(b) + BP.status1, 0) end end
  -- o: move, foeItem, ownItem, foeAbility, ownAbility, icon (expected), says (text expected), not (text not expected),
  -- foeAfter, ownAfter, toPlayer (the icon ends on the player's half), key (item whose picture is expected)
  local function turn(tag, o)
    heal()
    if o.foeItem ~= nil then setItem(1, o.foeItem) end
    if o.ownItem ~= nil then setItem(0, o.ownItem) end
    setAbility(1, o.foeAbility or 47); setAbility(0, o.ownAbility or 28) -- Thick Fat, Synchronize
    local before, m0 = resources(), matrices()
    local w = iconWatcher("items_" .. tag)
    turnMash = o.mash
    local ok = useMove(o.move, w.fn)
    turnMash = nil
    if inInfo() then closeInfo("items " .. tag) end
    F.idle(20)
    local after, m1 = resources(), matrices()
    local text = turnText()
    F.L(string.format("  %s: %s | foe item %d own item %d | %s", tag, iconStr(w), item(1), item(0), text:sub(1, 300)))
    F.check("items " .. tag .. ": turn completes", ok)
    if o.icon then
      F.check("items " .. tag .. ": the icon is shown once", w.runs == 1 and w.max == 1 and w.frames >= 20, iconStr(w))
      if w.px then
        F.check("items " .. tag .. ": the icon has a picture and a palette", w.px.inked >= 20 and w.px.colours >= 4,
          "inked=" .. w.px.inked .. " colours=" .. w.px.colours)
        local key = o.key or o.foeItem
        if key then
          if sums[key] then
            F.check("items " .. tag .. ": the picture is this item's", sums[key].tiles == w.px.tiles and sums[key].pal == w.px.pal,
              string.format("item %d drew %08X/%08X before and %08X/%08X now", key, sums[key].tiles, sums[key].pal, w.px.tiles, w.px.pal))
          else
            for other, s in pairs(sums) do
              F.check("items " .. tag .. ": item " .. key .. " does not draw item " .. other .. "'s picture", s.tiles ~= w.px.tiles)
            end
            sums[key] = w.px
          end
        end
      end
      if o.toPlayer ~= nil and w.first then
        if o.toPlayer then F.check("items " .. tag .. ": the icon travels to the player's side", w.last.x < w.first.x - 40, iconStr(w))
        else F.check("items " .. tag .. ": the icon starts on the foe", w.first.x > 120, iconStr(w)) end
      end
    else
      F.check("items " .. tag .. ": no icon", w.frames == 0, iconStr(w))
    end
    if o.says then F.check("items " .. tag .. ": says \"" .. o.says .. "\"", text:find(o.says, 1, true) ~= nil, text:sub(1, 200)) end
    if o.no then F.check("items " .. tag .. ": does not say \"" .. o.no .. "\"", text:find(o.no, 1, true) == nil, text:sub(1, 200)) end
    if o.foeAfter then F.check("items " .. tag .. ": foe's held item", item(1) == o.foeAfter, item(1) .. " want " .. o.foeAfter) end
    if o.ownAfter then F.check("items " .. tag .. ": own held item", item(0) == o.ownAfter, item(0) .. " want " .. o.ownAfter) end
    F.check("items " .. tag .. ": sheets, palettes, sprites, matrices and heap come back", resSame(before, after) and m0 == m1,
      "before " .. resStr(before) .. " m=" .. m0 .. " after " .. resStr(after) .. " m=" .. m1)
    return w
  end
  useMove(MV.SPLASH)
  turn("knock_leftovers", { move = MV.KNOCK_OFF, foeItem = IT.LEFTOVERS, ownItem = 0, icon = true, says = "knocked off", foeAfter = 0, toPlayer = false })
  turn("knock_nothing", { move = MV.KNOCK_OFF, foeItem = 0, ownItem = 0, icon = false, no = "knocked off" })
  turn("knock_again", { move = MV.KNOCK_OFF, foeItem = IT.LEFTOVERS, ownItem = 0, icon = true, says = "knocked off", foeAfter = 0 })
  turn("knock_berry", { move = MV.KNOCK_OFF, foeItem = IT.SITRUS_BERRY, ownItem = 0, icon = true, says = "knocked off", foeAfter = 0 })
  -- Mail and Z-Crystals cannot be removed.
  turn("knock_mail", { move = MV.KNOCK_OFF, foeItem = IT.ORANGE_MAIL, ownItem = 0, icon = false, no = "knocked off", foeAfter = IT.ORANGE_MAIL })
  turn("thief_mail", { move = MV.THIEF, foeItem = IT.ORANGE_MAIL, ownItem = 0, icon = false, no = "stole", foeAfter = IT.ORANGE_MAIL })
  turn("knock_tm", { move = MV.KNOCK_OFF, foeItem = IT.TM01, ownItem = 0, icon = true, foeAfter = 0 })
  turn("knock_mega_stone", { move = MV.KNOCK_OFF, foeItem = IT2.VENUSAURITE, ownItem = 0, icon = true, foeAfter = 0 })
  turn("knock_z_crystal", { move = MV.KNOCK_OFF, foeItem = IT2.NORMALIUM_Z, ownItem = 0, icon = false, no = "knocked off", foeAfter = IT2.NORMALIUM_Z })
  turn("knock_sticky_hold", { move = MV.KNOCK_OFF, foeItem = IT.LEFTOVERS, ownItem = 0, foeAbility = AB.STICKY_HOLD, icon = false,
    no = "knocked off", foeAfter = IT.LEFTOVERS })
  turn("knock_while_holding", { move = MV.KNOCK_OFF, foeItem = IT.CHOICE_BAND, ownItem = IT.ORAN_BERRY, icon = true, foeAfter = 0, ownAfter = IT.ORAN_BERRY })
  -- Thief and Covet in a wild battle send the item to the Bag.
  local bag0 = F.itemCount(IT.CHOICE_BAND)
  turn("thief_band", { move = MV.THIEF, foeItem = IT.CHOICE_BAND, ownItem = 0, icon = true, says = "stole", foeAfter = 0, ownAfter = 0, toPlayer = true })
  F.check("items thief_band: the stolen item is in the Bag", F.itemCount(IT.CHOICE_BAND) == bag0 + 1, bag0 .. " -> " .. F.itemCount(IT.CHOICE_BAND))
  turn("thief_while_holding", { move = MV.THIEF, foeItem = IT.LEFTOVERS, ownItem = IT.ORAN_BERRY, icon = false, no = "stole", foeAfter = IT.LEFTOVERS,
    ownAfter = IT.ORAN_BERRY })
  turn("covet_berry", { move = MV.COVET, foeItem = IT.SITRUS_BERRY, ownItem = 0, icon = true, says = "stole", foeAfter = 0, toPlayer = true })
  turn("thief_sticky_hold", { move = MV.THIEF, foeItem = IT.LEFTOVERS, ownItem = 0, foeAbility = AB.STICKY_HOLD, icon = false, no = "stole",
    foeAfter = IT.LEFTOVERS })
  -- Magician takes the item with any hit, and a Sticky Barb moves to whoever touches its holder.
  turn("magician", { move = MV.TACKLE, foeItem = IT.LEFTOVERS, ownItem = 0, ownAbility = AB.MAGICIAN, icon = true, says = "stole", foeAfter = 0,
    ownAfter = IT.LEFTOVERS, toPlayer = true })
  turn("sticky_barb", { move = MV.TACKLE, foeItem = IT.STICKY_BARB, ownItem = 0, icon = true, foeAfter = 0, ownAfter = IT.STICKY_BARB, toPlayer = true })
  -- Mashed through the animation.
  for n = 1, 4 do
    turn("mash_knock" .. n, { move = MV.KNOCK_OFF, foeItem = IT.LEFTOVERS, ownItem = 0, icon = true, foeAfter = 0, mash = true })
    turn("mash_thief" .. n, { move = MV.THIEF, foeItem = IT.SITRUS_BERRY, ownItem = 0, icon = true, foeAfter = 0, mash = true })
  end
  -- Thirty more uses in the same battle.
  local r0, mat0, done = resources(), matrices(), 0
  for n = 1, 30 do
    heal(); setItem(1, (n % 2 == 0) and IT.LEFTOVERS or IT.SITRUS_BERRY); setItem(0, 0)
    local w = iconWatcher(nil)
    if not useMove((n % 3 == 0) and MV.THIEF or MV.KNOCK_OFF, w.fn) then break end
    if w.runs ~= 1 or not w.px or w.px.inked < 20 or w.px.colours < 4 then
      F.check("items: use " .. n .. " of thirty draws its icon", false, iconStr(w)); break
    end
    done = n
  end
  F.idle(20)
  local r1, mat1 = resources(), matrices()
  F.check("items: thirty uses in one battle each draw the icon", done == 30, "done=" .. done)
  F.check("items: thirty uses leak no sheet, palette, sprite, matrix or heap", resSame(r0, r1) and mat0 == mat1,
    "before " .. resStr(r0) .. " m=" .. mat0 .. " after " .. resStr(r1) .. " m=" .. mat1)
  -- Behind a substitute nothing is removed.
  pacifyFoes(MV.SUBSTITUTE); heal(); useMove(MV.SPLASH); heal(); useMove(MV.SPLASH)
  pacifyFoes(MV.SPLASH)
  F.w8(mon(0) + STAGES_OFF + 1, 0) -- Attack at its lowest, so the substitute outlasts both hits
  turn("knock_substitute", { move = MV.KNOCK_OFF, foeItem = IT.LEFTOVERS, ownItem = 0, icon = false, no = "knocked off", foeAfter = IT.LEFTOVERS })
  turn("thief_substitute", { move = MV.THIEF, foeItem = IT.LEFTOVERS, ownItem = 0, icon = false, no = "stole", foeAfter = IT.LEFTOVERS })
  F.check("items: the substitute outlasted both hits", turnText():find("substitute took damage", 1, true) ~= nil and not turnText():find("faded", 1, true), turnText():sub(1, 160))
  F.w8(mon(0) + STAGES_OFF + 1, 6)
  for _ = 1, 6 do
    heal(); setItem(1, 0); useMove(MV.TACKLE)
    if turnText():find("faded", 1, true) then break end
  end
  -- A miss: the foe is underground when Knock Off comes.
  pacifyFoes(MV2.DIG)
  local under = false
  for _ = 1, 4 do
    heal(); useMove(MV.SPLASH)
    if turnText():find("burrowed", 1, true) then under = true; break end
  end
  if F.check("items: the foe went underground", under, turnText():sub(1, 200)) then
    pacifyFoes(MV.SPLASH)
    turn("knock_miss", { move = MV.KNOCK_OFF, foeItem = IT.LEFTOVERS, ownItem = 0, icon = false, no = "knocked off", foeAfter = IT.LEFTOVERS })
  end
  -- Let the foe finish digging before the last turn.
  for _ = 1, 4 do
    heal(); useMove(MV.SPLASH)
    if turnText():find("Snorlax used Splash", 1, true) and not turnText():find("Dig", 1, true) then break end
  end
  -- The last foe faints to the hit: the battle is over, so nothing is knocked off and nothing is drawn.
  heal(); setItem(1, IT.LEFTOVERS); setItem(0, 0); F.w16(mon(1) + BP.hp, 1)
  local w = iconWatcher("items_knock_faint")
  setMove(0, MV.KNOCK_OFF); playTurn(w.fn, 1500)
  F.L("  knock_faint: " .. iconStr(w) .. " | " .. turnText():sub(1, 300))
  F.check("items knock_faint: the foe fainted with no icon", turnText():find("fainted", 1, true) ~= nil and w.frames == 0, iconStr(w))
  for _ = 1, 400 do if F.ow() or (inBattle() and anyActionReady()) then break end F.press("B", 2); F.idle(8) end
  if not F.ow() then runAway() end
  F.idle(90); F.dismiss(20)
  F.check("items: field returns", F.ow() and not F.reportCrash("items end"))
  -- Battle animations off (read when the battle starts): the text and the removal still happen, with no sprite.
  battleScene(false)
  clearParty(); createMon(SPC.MEW, 100, { MV.KNOCK_OFF, MV.THIEF, MV.COVET, MV.SPLASH }, 0)
  if F.check("items: wild battle starts with animations off", startWildHolding(SPC.SNORLAX, 100, IT.LEFTOVERS)) then
    pacifyFoes(); useMove(MV.SPLASH)
    turn("scene_off_knock", { move = MV.KNOCK_OFF, foeItem = IT.LEFTOVERS, ownItem = 0, icon = false, says = "knocked off", foeAfter = 0 })
    turn("scene_off_thief", { move = MV.THIEF, foeItem = IT.LEFTOVERS, ownItem = 0, icon = false, says = "stole", foeAfter = 0 })
    turn("scene_off_barb", { move = MV.TACKLE, foeItem = IT.STICKY_BARB, ownItem = 0, icon = false, foeAfter = 0, ownAfter = IT.STICKY_BARB })
    F.check("items: field returns with animations off", runAway())
  end
  battleScene(true)
end

-- Doubles: one icon per target, each from its own foe, with every battler's palettes loaded.
local function sceneItemsDoubles()
  clearParty(); createMon(SPC.MEW, 100, { MV.KNOCK_OFF, MV.THIEF, MV.COVET, MV.SPLASH }, 0)
  createMon(SPC.SNORLAX, 100, { MV.KNOCK_OFF, MV.THIEF, MV.COVET, MV.SPLASH }, 0)
  if not F.check("items2: wild double starts", startWildHolding(SPC.CHANSEY, 100, IT.LEFTOVERS, SPC.BLISSEY, 100, IT.SITRUS_BERRY)) then return end
  pacifyFoes()
  local function heal() for b = 0, 3 do F.w16(mon(b) + BP.hp, maxHp(b)) end end
  -- Each player battler uses its first move, the left one on the left foe and the right one on the right foe.
  local function bothAct(moveLeft, moveRight, w)
    textLog = {}
    setMove(0, moveLeft); setMove(2, moveRight)
    for n = 1, 2 do
      local b = anyActionReady()
      if not b then break end
      F.press("Up", 2); F.idle(8); F.press("Left", 2); F.idle(8); F.press("A", 2)
      for _ = 1, 200 do
        if (F.r32(S.gBattlerControllerFuncs + 4 * b) & ~1) == (S.HandleInputChooseMove & ~1) then break end
        F.idle(1)
      end
      F.idle(10); F.press("Up", 2); F.idle(8); F.press("Left", 2); F.idle(8); F.press("A", 2); F.idle(24)
      if (F.r32(S.gBattlerControllerFuncs + 4 * b) & ~1) == (S.HandleInputChooseTarget & ~1) then
        local want = (b == 0) and 1 or 3
        for _ = 1, 4 do
          if F.r8(S.gMultiUsePlayerCursor) == want then break end
          F.press("Right", 2); F.idle(10)
        end
        F.press("A", 2); F.idle(24)
      end
      for _ = 1, 60 do if anyActionReady() or not actionReady(b) then break end F.idle(1) end
    end
    local last = ""
    for i = 1, 4000 do
      local t = battleText()
      if t ~= last then last = t; textLog[#textLog + 1] = t end
      w.fn()
      if F.reportCrash("items2") then return false end
      if inBattle() and anyActionReady() and i > 30 and not fading() then F.idle(10); return true end
      if i % 16 == 0 then F.press("B", 2) else F.idle(1) end
    end
    return false
  end
  local function turn(tag, moveLeft, moveRight, itemLeft, itemRight, wantRuns)
    heal(); setItem(1, itemLeft); setItem(3, itemRight); setItem(0, 0); setItem(2, 0)
    F.w8(mon(0) + STAGES_OFF + 1, 0); F.w8(mon(2) + STAGES_OFF + 1, 0) -- Attack at its lowest: nobody faints
    local before, m0 = resources(), matrices()
    local w = iconWatcher("items2_" .. tag)
    local ok = bothAct(moveLeft, moveRight, w)
    F.idle(20)
    local after, m1 = resources(), matrices()
    F.L(string.format("  %s: %s | foes hold %d and %d | peak pals=%d | %s", tag, iconStr(w), item(1), item(3), w.peakPals, turnText():sub(1, 300)))
    F.check("items2 " .. tag .. ": turn completes", ok)
    F.check("items2 " .. tag .. ": " .. wantRuns .. " icons, one at a time", w.runs == wantRuns and w.max <= 1, iconStr(w))
    local good = true
    for _, px in ipairs(w.pxAll or {}) do if px.inked < 20 or px.colours < 4 then good = false end end
    F.check("items2 " .. tag .. ": every icon has a picture and a palette", good and #(w.pxAll or {}) == wantRuns)
    if wantRuns == 2 and w.pxAll and #w.pxAll == 2 then
      F.check("items2 " .. tag .. ": the two icons differ (one per item)", w.pxAll[1].tiles ~= w.pxAll[2].tiles)
    end
    F.check("items2 " .. tag .. ": both foes lost their items", item(1) == 0 and item(3) == 0, item(1) .. "/" .. item(3))
    F.check("items2 " .. tag .. ": nothing left behind", resSame(before, after) and m0 == m1,
      "before " .. resStr(before) .. " m=" .. m0 .. " after " .. resStr(after) .. " m=" .. m1)
  end
  bothAct(MV.SPLASH, MV.SPLASH, iconWatcher(nil))
  turn("knock_both", MV.KNOCK_OFF, MV.KNOCK_OFF, IT.LEFTOVERS, IT.SITRUS_BERRY, 2)
  turn("thief_both", MV.THIEF, MV.COVET, IT.CHOICE_BAND, IT.TM01, 2)
  turn("knock_and_thief", MV.KNOCK_OFF, MV.THIEF, IT.STICKY_BARB, IT.LEFTOVERS, 2)
  -- With the HP numbers up as well (Start), so the HUD holds its widest set of sprites.
  flag(FLAG_QOL_FOE_HP_PERCENT, true)
  F.press("Start", 2); F.idle(30)
  turn("knock_both_hud", MV.KNOCK_OFF, MV.THIEF, IT.LEFTOVERS, IT.SITRUS_BERRY, 2)
  flag(FLAG_QOL_FOE_HP_PERCENT, false)
  F.check("items2: field returns", runAway())
end

-- ---------------------------------------------------------------- field helpers for the later scenes
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= 0
end
local function d3(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
-- A debug warp onto an exact tile of a map.
local function warpToCoords(g, m, x, y, tag)
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d3(g)); F.spin(d3(m))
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
local function giveItem(id)
  local i1, i2 = le16(id)
  runFieldScript({ 0x44, i1, i2, 1, 0, 0x02 }); F.idle(30)
end
local function waitControl(maxFrames)
  local calm = 0
  for i = 1, maxFrames or 6000 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 30 then return true end
    if F.reportCrash("waitControl") then return false end
    if calm == 0 and i % 14 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return false
end
-- The party screen from the command menu and back, without switching.
local function partyRoundTrip(tag)
  F.press("Up", 2); F.idle(8); F.press("Left", 2); F.idle(8); F.press("Down", 2); F.idle(10); F.press("A", 2)
  local opened = false
  for _ = 1, 400 do
    if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then opened = true; break end
    F.idle(1)
  end
  if opened then F.idle(90); F.shot(tag .. "_party") end
  for i = 1, 900 do
    if inBattle() and anyActionReady() and not fading() and i > 30 then break end
    if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) and i % 20 == 0 then F.press("B", 2) else F.idle(1) end
  end
  F.idle(40)
  F.press("Up", 2); F.idle(8); F.press("Left", 2); F.idle(8)
  return opened and inBattle() and anyActionReady() ~= nil
end
local function bagRoundTrip()
  F.press("Up", 2); F.idle(8); F.press("Left", 2); F.idle(8); F.press("Right", 2); F.idle(10); F.press("A", 2); F.idle(120)
  for _ = 1, 600 do if inBattle() and anyActionReady() and not fading() then break end F.press("B", 2); F.idle(10) end
  F.idle(40)
  F.press("Up", 2); F.idle(8); F.press("Left", 2); F.idle(8)
end
local function startGhost(species, level)
  local fn = S.StartMarowakBattle | 1
  local g1, g2 = le16(species)
  runFieldScript({ 0xB6, g1, g2, level, 0, 0, 0, 0, 0, 0, 0, 0x23, fn & 255, (fn >> 8) & 255, (fn >> 16) & 255, fn >> 24, 0x27, 0x02 })
  for i = 1, 3000 do
    if inBattle() and F.r8(S.gBattlersCount) >= 2 and anyActionReady() then F.idle(40); return true end
    if F.reportCrash("ghost start") then return false end
    if i % 20 == 0 then F.press("A", 2) end
    F.idle(1)
  end
  return false
end
local function leaveByRun()
  F.press("Up", 2); F.idle(8); F.press("Left", 2); F.idle(8)
  F.press("Down", 2); F.idle(10); F.press("Right", 2); F.idle(10); F.press("A", 2)
  for _ = 1, 1500 do if F.ow() then break end F.press("B", 2); F.idle(8) end
  F.idle(90); F.dismiss(20)
  return F.ow()
end

-- The ghost again: the party screen is the third way back onto the battle screen, and a ghost the
-- Silph Scope has unveiled is an ordinary Pokemon that keeps its shadow.
local function sceneGhostReshow()
  for pass = 1, 2 do
    local tag = (pass == 1) and "ghost_hidden" or "ghost_scope"
    clearParty(); createMon(SPC.MEW, 100, { 33, 45, 14, 150 }, 0); createMon(SPC.SNORLAX, 100, { 33, 45, 14, 150 }, 0)
    if pass == 2 then giveItem(IT.SILPH_SCOPE) end
    F.check(tag .. ": the Bag " .. ((pass == 2) and "holds" or "lacks") .. " the Silph Scope", (F.itemCount(IT.SILPH_SCOPE) > 0) == (pass == 2))
    if F.check(tag .. ": ghost battle starts", startGhost(SPC.GASTLY, 30), string.format("flags=%08X", F.battleFlags())) then
      F.idle(60)
      local r0, v0 = resources(), visibleSprites()
      F.shot(tag .. "_start")
      F.check(tag .. ": the party screen opens and closes", partyRoundTrip(tag))
      F.shot(tag .. "_after_party")
      local v1 = visibleSprites()
      F.check(tag .. ": the party screen brings back the same sprites", v1 == v0, v0 .. " visible before, " .. v1 .. " after")
      bagRoundTrip(); F.shot(tag .. "_after_bag")
      local v2 = visibleSprites()
      F.check(tag .. ": the Bag brings back the same sprites", v2 == v0, v0 .. " visible before, " .. v2 .. " after")
      if openInfo(tag) then
        F.shot(tag .. "_status")
        infoKey("A", 30); F.shot(tag .. "_status_a")
        if infoInput() then closeInfo(tag) else infoKey("B"); waitInput(); closeInfo(tag) end
        F.idle(40); F.shot(tag .. "_after_status")
        local v3 = visibleSprites()
        F.check(tag .. ": Battle Status brings back the same sprites", v3 == v0, v0 .. " visible before, " .. v3 .. " after")
      else F.check(tag .. ": Battle Status opens", false) end
      local r1 = resources()
      F.check(tag .. ": nothing leaked across the three menus", resSame(r0, r1), "before " .. resStr(r0) .. " after " .. resStr(r1))
      F.check(tag .. ": field returns", leaveByRun())
    end
  end
end

-- ---------------------------------------------------------------- opposing HP percentage (#984)
local function pctSum(b)
  local hb = F.r8(S.gHealthboxSpriteIds + b)
  local s2 = F.r16(S.gSprites + hb * 68 + 6)
  local tn = F.r16(S.gSprites + s2 * 68 + 4) & 0x3FF
  local sum = 0
  for _, t in ipairs({ 5, 6, 7, 13, 14, 15 }) do
    for w = 0, 7 do sum = (sum * 31 + F.r32(0x06010000 + (tn + t) * 32 + w * 4)) & 0x7FFFFFFF end
  end
  return sum
end
-- Sets a foe's HP in the battle and in its party slot, then redraws the HUD through Battle Status.
local function foeHp(b, value, tag)
  F.w16(mon(b) + BP.hp, value)
  local slot = F.r16(S.gBattlerPartyIndexes + 2 * b)
  F.w16(S.gParties + (6 + slot) * S.Pokemon.size + S.Pokemon.hp, value)
  if not openInfo(tag) then return false end
  return closeInfo(tag)
end

local function scenePercent()
  flag(FLAG_QOL_FOE_HP_PERCENT, true)
  clearParty(); createMon(SPC.MEW, 100, { MV.FALSE_SWIPE, MV.TACKLE, MV.SPLASH, MV.RECOVER }, 0)
  if F.check("pct: wild battle starts", startWild(SPC.SNORLAX, 100)) then
    pacifyFoes(); setItem(1, 0) -- a wild Snorlax holds Leftovers
    local max = maxHp(1)
    local p100 = pctSum(1)
    F.shot("pct_full")
    F.check("pct: singles show the percentage at once", pctPixels(1) > 5, tostring(pctPixels(1)))
    foeHp(1, max - 1, "pct99"); local p99 = pctSum(1); F.shot("pct_one_below_full")
    F.check("pct: one HP below full does not read 100%", p99 ~= p100, max - 1 .. "/" .. max)
    foeHp(1, (max * 995) // 1000, "pct99b"); F.check("pct: one HP below full reads what 99.5% reads", pctSum(1) == p99)
    foeHp(1, 1, "pct1"); local p1 = pctSum(1); F.shot("pct_one_hp")
    foeHp(1, (max * 15) // 1000, "pct1b"); local p1b = pctSum(1); F.shot("pct_one_and_a_half_percent")
    F.check("pct: 1 HP of " .. max .. " reads what 1.5% reads, not 0%", p1 == p1b)
    foeHp(1, (max * 25) // 1000, "pct2"); F.check("pct: 2.5% reads something else", pctSum(1) ~= p1)
    -- The live path: False Swipe from 2 HP leaves 1.
    foeHp(1, 2, "pct_fs")
    F.check("pct: False Swipe plays", useMove(MV.FALSE_SWIPE))
    F.shot("pct_after_false_swipe")
    F.check("pct: the drained bar stops at the same 1%", hp(1) == 1 and pctSum(1) == p1, "hp=" .. hp(1))
    -- A substitute: the percentage drops with the HP paid for it and stays put while the doll is hit.
    foeHp(1, max, "pct_full2")
    F.check("pct: a full redraw reads 100% again", pctSum(1) == p100)
    pacifyFoes(MV.SUBSTITUTE); useMove(MV.SPLASH); useMove(MV.SPLASH); pacifyFoes()
    local hpSub, pSub = hp(1), pctSum(1)
    F.shot("pct_substitute_up")
    F.check("pct: the substitute cost HP and the percentage followed", hpSub < max and pSub ~= p100, hpSub .. "/" .. max)
    F.w8(mon(0) + STAGES_OFF + 1, 0)
    F.check("pct: Tackle hits the substitute", useMove(MV.TACKLE) and turnText():find("substitute took damage", 1, true) ~= nil, turnText():sub(1, 120))
    F.w8(mon(0) + STAGES_OFF + 1, 6)
    F.shot("pct_substitute_hit")
    F.check("pct: hitting the substitute leaves the percentage alone", hp(1) == hpSub and pctSum(1) == pSub,
      string.format("hp %d -> %d, sum %08X -> %08X, %s", hpSub, hp(1), pSub, pctSum(1), turnText():sub(1, 200)))
    tour("pct_status", { cards = 0 })
    F.check("pct: Battle Status brings the same percentage back", pctSum(1) == pSub)
    F.check("pct: the party screen opens and closes", partyRoundTrip("pct"))
    F.check("pct: the party screen brings the same percentage back", pctSum(1) == pSub)
    F.check("pct: field returns", runAway())
  end
  -- Transform: the foe keeps its own HP, so the reading keeps its meaning.
  clearParty(); createMon(SPC.MEW, 100, { MV.FALSE_SWIPE, MV.TACKLE, MV.SPLASH, MV.RECOVER }, 0)
  if F.check("pct transform: wild Ditto starts", startWild(SPC.DITTO, 100)) then
    pacifyFoes(MV.TRANSFORM)
    local max, p100 = maxHp(1), pctSum(1)
    useMove(MV.SPLASH); useMove(MV.SPLASH)
    F.shot("pct_transformed")
    F.check("pct transform: Ditto transformed", F.r16(mon(1) + SPECIES_OFF) == SPC.MEW or turnText():find("transformed", 1, true) ~= nil, turnText():sub(1, 100))
    F.check("pct transform: max HP is Ditto's own and the reading is still 100%", maxHp(1) == max and pctSum(1) == p100, maxHp(1) .. " vs " .. max)
    pacifyFoes()
    F.check("pct transform: False Swipe plays", useMove(MV.FALSE_SWIPE))
    F.shot("pct_transformed_hit")
    F.check("pct transform: a hit changes the reading", pctSum(1) ~= p100 and pctPixels(1) > 5)
    tour("pct_transform_status", { cards = 0 })
    F.shot("pct_transformed_after_status")
    F.check("pct transform: field returns", runAway())
  end
  -- Doubles: one foe faints, the player's Pokemon gains levels, and the other foe keeps its reading.
  clearParty(); createMon(SPC.UNOWN or 201, 10, { MV.TACKLE, MV.SWIFT, MV.SPLASH, MV.PROTECT }, 0)
  createMon(SPC.SNORLAX, 100, { MV.SPLASH, MV.TACKLE, MV.SWIFT, MV.PROTECT }, 0)
  if F.check("pct doubles: wild double starts", startWild(SPC.CHANSEY, 100, SPC.BLISSEY, 100)) then
    pacifyFoes()
    local off = pctPixels(1)
    F.press("Start", 2); F.idle(30)
    F.check("pct doubles: Start shows both percentages", pctPixels(1) > off + 5 and pctPixels(3) > off + 5 and hpFlags() == "1111", hpFlags())
    local level0 = F.r8(mon(0) + LEVEL_OFF)
    F.w16(mon(1) + BP.hp, 1)
    local p3 = pctSum(3)
    F.shot("pct_doubles_before")
    F.check("pct doubles: the knockout turn plays", useMove(MV.TACKLE))
    F.L("  " .. turnText():sub(1, 400))
    F.shot("pct_doubles_after_faint")
    F.check("pct doubles: one foe fainted and the player's Pokemon gained levels", hp(1) == 0 and F.r8(mon(0) + LEVEL_OFF) > level0,
      "hp=" .. hp(1) .. " level " .. level0 .. " -> " .. F.r8(mon(0) + LEVEL_OFF))
    F.check("pct doubles: the remaining foe keeps its percentage", pctSum(3) == p3 and hpFlags():sub(4, 4) == "1", hpFlags())
    F.press("Start", 2); F.idle(30); F.shot("pct_doubles_toggled_off")
    F.check("pct doubles: Start hides it", pctPixels(3) == off, pctPixels(3) .. " vs " .. off)
    F.press("Start", 2); F.idle(30); F.shot("pct_doubles_toggled_on")
    F.check("pct doubles: Start shows it again", pctSum(3) == p3)
    tour("pct_doubles_status", { cards = 0 })
    F.check("pct doubles: Battle Status keeps it", pctSum(3) == p3)
    F.check("pct doubles: field returns", runAway())
  end
  flag(FLAG_QOL_FOE_HP_PERCENT, false)
end

-- ---------------------------------------------------------------- the boss line for the player's last Pokemon (#985)
local ROX = { g = 11, m = 3, x = 5, y = 3, id = 265 }
local FLAG_HOENN_CHAMPION, FLAG_DEFEATED_RUSTBORO_GYM, FLAG_RECEIVED_TM_ROCK_TOMB = 0xA40 + 0x0A, 0x4F0, 0xA5
local MINE, HERS = "Your last", "This is my last"
local function partySlot(i) return S.gParties + i * S.Pokemon.size end
local function activeSlot() return F.r16(S.gBattlerPartyIndexes) end
local function partyChecksums()
  local t = {}
  for i = 0, F.r8(S.gPartiesCount) - 1 do t[#t + 1] = string.format("%04X", F.r16(partySlot(i) + 0x1C)) end
  return table.concat(t, ",")
end

-- Walks nowhere: a debug warp onto the tile under Roxanne, then A. answer picks the champion rematch prompt.
local function startRoxanne(tag, rematch)
  flag(0x500 + ROX.id, rematch and true or false)
  flag(FLAG_HOENN_CHAMPION, rematch and true or false)
  if rematch then flag(FLAG_DEFEATED_RUSTBORO_GYM, true); flag(FLAG_RECEIVED_TM_ROCK_TOMB, true) end
  local x, y = F.pos()
  if not (F.grp() == ROX.g and F.mapn() == ROX.m and x == ROX.x and y == ROX.y and hasControl() and not rematch) then
    if F.grp() == ROX.g and F.mapn() == ROX.m then warpToCoords(100, 0, 16, 4, tag .. "_hub") end
    if not warpToCoords(ROX.g, ROX.m, ROX.x, ROX.y, tag) then return false end
  end
  F.face("Up"); F.press("A", 2)
  for i = 1, 4000 do
    if inBattle() and F.r8(S.gBattlersCount) >= 2 and anyActionReady() then
      F.idle(30)
      return F.r16(S.gTrainerBattleParameter + 2) == ROX.id
    end
    if F.reportCrash(tag .. " start") then return false end
    if i % 20 == 0 then F.press("A", 2) end
    F.idle(1)
  end
  F.shot(tag .. "_no_battle")
  return false
end

-- One leader battle. plan(turn) picks the move for the Pokemon on the field (and may write state first);
-- it returns nil to stop. Every text of the battle is kept with the party slot that was out when it showed.
local function bossBattle(tag, plan, opts)
  opts = opts or {}
  local log, lines, shotMine, shotHers = {}, { mine = {}, hers = {} }, false, false
  local seenMine, seenHers, lineFrames = false, false, 0
  local held = { frames = 0, stillUp = nil }
  local watch = function()
    local t = battleText()
    local mine, hers = t:find(MINE, 1, true) ~= nil, t:find(HERS, 1, true) ~= nil
    if mine and not seenMine then lines.mine[#lines.mine + 1] = { slot = activeSlot(), hp = hp(0), at = #log }; lineFrames = 0 end
    if hers and not seenHers then lines.hers[#lines.hers + 1] = { slot = activeSlot(), foeHp = hp(1), at = #log }; lineFrames = 0 end
    if mine or hers then
      lineFrames = lineFrames + 1
      if lineFrames == 70 then
        if mine and not shotMine then shotMine = true; F.shot(tag .. "_line_mine") end
        if hers and not shotHers then shotHers = true; F.shot(tag .. "_line_hers") end
      end
    end
    seenMine, seenHers = mine, hers
    if opts.watch then opts.watch() end
  end
  -- The line ends in a wait for a button: left alone it must stay up, and one A must move on.
  if opts.hold then
    turnInput = function()
      local t = battleText()
      if t:find(MINE, 1, true) and held.stillUp == nil then
        held.frames = held.frames + 1
        if held.frames < 400 then F.idle(1); return true end
        held.stillUp = true
        F.shot(tag .. "_line_waiting")
        F.press("A", 2)
        local gone = false
        for _ = 1, 200 do F.idle(1); if not battleText():find(MINE, 1, true) then gone = true; break end end
        held.oneA = gone
        return true
      end
      return false
    end
  elseif opts.shiftYes then
    turnInput = function(i)
      if battleText():find("Will you switch", 1, true) then
        if i % 16 == 0 then F.press("A", 2) else F.idle(1) end
        return true
      end
      return false
    end
  elseif opts.mash then
    turnInput = function()
      local t = battleText()
      if t:find(MINE, 1, true) or t:find(HERS, 1, true) then
        if rand(2) == 0 then F.press(KEYS[1 + rand(#KEYS)], 1 + rand(2)) else F.idle(1) end
        return true
      end
      return false
    end
  end
  local turns, alive = 0, true
  for n = 1, opts.maxTurns or 40 do
    if not (inBattle() and anyActionReady()) then alive = false; break end
    local move = plan(n)
    if not move then break end
    setMove(0, move)
    turns = n
    local ok = playTurn(watch)
    for _, t in ipairs(textLog) do log[#log + 1] = t end
    log[#log + 1] = "#" .. n
    if not ok then alive = false; break end
  end
  turnInput = nil
  local ended = not alive
  local outcome
  if ended then
    waitControl(8000)
    outcome = F.outcome()
  end
  local text = table.concat(log, " | ")
  F.L(string.format("  %s: turns=%d outcome=%s mine=%d hers=%d", tag, turns, tostring(outcome), #lines.mine, #lines.hers))
  F.L("    " .. text:sub(1, 1500))
  return { log = log, text = text, lines = lines, outcome = outcome, turns = turns, held = held }
end
-- The foe always uses one move, and can be left on 1 HP so the next hit is a knockout.
local function foeUses(moveId) pacifyFoes(moveId) end
local function foeOnOneHp() if hp(1) > 1 then F.w16(mon(1) + BP.hp, 1) end end
local function countText(r, needle)
  local n = 0
  for _, t in ipairs(r.log) do if t:find(needle, 1, true) then n = n + 1 end end
  return n
end
local MAGIKARP_MOVES = { MV.SPLASH, MV.TACKLE, 175, 56 }
local SWEEPER_MOVES = { MV.SWIFT, MV.TACKLE, MV.SPLASH, MV.PROTECT }
local function weakling() createMon(SPC.MAGIKARP, 5, MAGIKARP_MOVES, 0) end
local function setPartyHp(slot, v) F.w16(partySlot(slot) + S.Pokemon.hp, v) end
local function afterWin(tag, r, sums)
  F.check(tag .. ": the battle is won", r.outcome == 1, "outcome=" .. tostring(r.outcome))
  F.check(tag .. ": control returns in the gym", hasControl() and F.grp() == ROX.g and F.mapn() == ROX.m and not F.reportCrash(tag))
  F.check(tag .. ": the field is walkable", F.step("Down") and F.step("Up"))
end

local function sceneBoss()
  setOptions(3, 1) -- Set
  local won = 0
  -- The sweeper: Swift against a foe held on 1 HP. The weak ones: Splash into the foe's Tackle.
  local function standardPlan(sweeperSlot)
    return function()
      foeUses(MV.TACKLE)
      if activeSlot() == sweeperSlot then foeOnOneHp(); return MV.SWIFT end
      F.w16(mon(0) + BP.hp, 1)
      return MV.SPLASH
    end
  end
  local function expectLines(tag, r, mine, hers, mineSlot)
    F.check(tag .. ": the line for the player's last Pokemon shows " .. mine .. " time(s)", #r.lines.mine == mine and countText(r, MINE) == mine,
      "seen " .. #r.lines.mine .. ", in the text " .. countText(r, MINE))
    F.check(tag .. ": the line for her own last Pokemon shows " .. hers .. " time(s)", #r.lines.hers == hers and countText(r, HERS) == hers,
      "seen " .. #r.lines.hers .. ", in the text " .. countText(r, HERS))
    if mine > 0 and mineSlot and r.lines.mine[1] then
      F.check(tag .. ": it shows when party slot " .. mineSlot .. " comes out, alive", r.lines.mine[1].slot == mineSlot and r.lines.mine[1].hp > 0,
        "slot " .. r.lines.mine[1].slot .. " hp " .. r.lines.mine[1].hp)
    end
  end

  -- Three Pokemon: nothing on the second, the line on the third, hers when her last comes out.
  clearParty(); weakling(); weakling(); createMon(SPC.MEW, 100, SWEEPER_MOVES, 0)
  if F.check("boss party3: Roxanne's battle starts", startRoxanne("boss_party3")) then
    local r = bossBattle("boss_party3", standardPlan(2), { hold = true })
    expectLines("boss party3", r, 1, 1, 2)
    F.check("boss party3: left alone the line waits for a button", r.held.stillUp == true)
    F.check("boss party3: one A moves on", r.held.oneA == true)
    afterWin("boss party3", r)
  end
  -- Two Pokemon: the line on the second.
  clearParty(); weakling(); createMon(SPC.MEW, 100, SWEEPER_MOVES, 0)
  if F.check("boss party2: Roxanne's battle starts", startRoxanne("boss_party2")) then
    local r = bossBattle("boss_party2", standardPlan(1), { mash = true })
    expectLines("boss party2", r, 1, 1, 1)
    afterWin("boss party2", r)
  end
  -- One Pokemon from the start: only her own line.
  clearParty(); createMon(SPC.MEW, 100, SWEEPER_MOVES, 0)
  if F.check("boss party1: Roxanne's battle starts", startRoxanne("boss_party1")) then
    local r = bossBattle("boss_party1", standardPlan(0))
    expectLines("boss party1", r, 0, 1)
    afterWin("boss party1", r)
  end
  -- A fainted third member does not count: the second is the last.
  clearParty(); weakling(); createMon(SPC.MEW, 100, SWEEPER_MOVES, 0); weakling(); setPartyHp(2, 0)
  if F.check("boss fainted_third: Roxanne's battle starts", startRoxanne("boss_fainted_third")) then
    local r = bossBattle("boss_fainted_third", standardPlan(1))
    expectLines("boss fainted_third", r, 1, 1, 1)
    afterWin("boss fainted_third", r)
  end
  -- Shift style: a switch the player chose is no last send-out. The line waits for the faint.
  setOptions(3, 0)
  clearParty(); createMon(SPC.MEW, 100, SWEEPER_MOVES, 0); createMon(SPC.CHANSEY, 100, MAGIKARP_MOVES, 0)
  if F.check("boss shift: Roxanne's battle starts", startRoxanne("boss_shift")) then
    local phase = 0
    local r = bossBattle("boss_shift", function()
      foeUses(MV.TACKLE)
      if activeSlot() == 0 then foeOnOneHp(); return MV.SWIFT end
      F.w16(mon(0) + BP.hp, 1); return MV.SPLASH
    end, { shiftYes = true })
    F.check("boss shift: the player switched at the prompt", countText(r, "Will you switch") >= 1 and r.text:find("Chansey", 1, true) ~= nil)
    expectLines("boss shift", r, 1, 1, 0)
    local firstSwitch = r.text:find("Will you switch", 1, true) or 0
    local firstLine = r.text:find(MINE, 1, true) or 0
    local faint = r.text:find("Chansey fainted", 1, true) or 0
    F.check("boss shift: the line comes after Chansey faints, not at the chosen switch", firstLine > faint and faint > firstSwitch,
      "switch@" .. firstSwitch .. " faint@" .. faint .. " line@" .. firstLine)
    afterWin("boss shift", r)
  end
  setOptions(3, 1)
  -- Forced switches while two are still standing: U-turn, Baton Pass, Roar, Eject Button, Red Card. Then the faint.
  clearParty(); createMon(SPC.MEW, 100, SWEEPER_MOVES, 0); createMon(SPC.CHANSEY, 100, MAGIKARP_MOVES, 0)
  if F.check("boss forced: Roxanne's battle starts", startRoxanne("boss_forced")) then
    local steps = {
      { name = "U-turn", move = MV.U_TURN, foe = MV.SPLASH },
      { name = "Baton Pass", move = MV.BATON_PASS, foe = MV.SPLASH },
      { name = "Roar", move = MV.SPLASH, foe = MV.ROAR },
      { name = "Eject Button", move = MV.SPLASH, foe = MV.TACKLE, own = IT.EJECT_BUTTON },
      { name = "Red Card", move = MV.TACKLE, foe = MV.SPLASH, theirs = IT.RED_CARD },
    }
    local i, tries, before, switched = 1, 0, activeSlot(), {}
    local r = bossBattle("boss_forced", function()
      -- Did the last step swap the Pokemon on the field?
      if i <= #steps and tries > 0 and activeSlot() ~= before then switched[#switched + 1] = steps[i].name; i = i + 1; tries = 0 end
      for b = 0, 1 do F.w16(mon(b) + BP.hp, maxHp(b)) end
      setItem(0, 0); setItem(1, 0)
      F.w8(mon(0) + STAGES_OFF + 1, 0) -- no knockouts by accident
      if i <= #steps and tries < 4 then
        local st = steps[i]
        before = activeSlot(); tries = tries + 1
        foeUses(st.foe)
        if st.own then setItem(0, st.own) end
        if st.theirs then setItem(1, st.theirs) end
        return st.move
      end
      -- All forced switches done (or one never happened): the weak one faints, then the sweeper wins.
      foeUses(MV.TACKLE)
      if F.r16(mon(0) + SPECIES_OFF) == SPC.CHANSEY then F.w16(mon(0) + BP.hp, 1); return MV.SPLASH end
      if F.r16(partySlot(1) + S.Pokemon.hp) > 0 then
        -- Mew is out with Chansey still alive: bring Chansey in by one more U-turn.
        foeUses(MV.SPLASH); return MV.U_TURN
      end
      F.w8(mon(0) + STAGES_OFF + 1, 6); foeOnOneHp(); return MV.SWIFT
    end, { maxTurns = 60 })
    F.check("boss forced: all five forced switches happened", #switched == #steps, table.concat(switched, ", "))
    expectLines("boss forced", r, 1, 1, 0)
    local faint = r.text:find("Chansey fainted", 1, true) or 0
    local firstLine = r.text:find(MINE, 1, true) or 0
    F.check("boss forced: the line comes only after the faint", faint > 0 and firstLine > faint, "faint@" .. faint .. " line@" .. firstLine)
    afterWin("boss forced", r)
  end
  -- Both leads faint together (Explosion): the player's last and then her next come out through the double-faint path.
  clearParty(); createMon(SPC.MEW, 100, { MV.EXPLOSION, MV.TACKLE, MV.SPLASH, MV.SWIFT }, 0); createMon(SPC.MEW, 100, SWEEPER_MOVES, 0)
  if F.check("boss both_faint: Roxanne's battle starts", startRoxanne("boss_both_faint")) then
    local r = bossBattle("boss_both_faint", function(n)
      foeUses(MV.SPLASH)
      foeOnOneHp()
      if n == 1 then return MV.EXPLOSION end
      return MV.SWIFT
    end)
    F.check("boss both_faint: both leads fainted on the first turn", r.text:find("Mew fainted", 1, true) ~= nil)
    expectLines("boss both_faint", r, 1, 1, 1)
    afterWin("boss both_faint", r)
  end
  -- A trainer's Pokemon can take the player's item: Pickpocket, Knock Off and Thief from the other side.
  clearParty(); createMon(SPC.MEW, 100, SWEEPER_MOVES, IT.LEFTOVERS)
  if F.check("boss items: Roxanne's battle starts", startRoxanne("boss_items")) then
    local cases = {
      { name = "pickpocket", move = MV.TACKLE, foe = MV.SPLASH, own = IT.LEFTOVERS, ability = AB.PICKPOCKET, ownAfter = 0, foeAfter = IT.LEFTOVERS },
      { name = "foe_knock_off", move = MV.SPLASH, foe = MV.KNOCK_OFF, own = IT.SITRUS_BERRY, ownAfter = 0, foeAfter = 0 },
      { name = "foe_thief", move = MV.SPLASH, foe = MV.THIEF, own = IT.KINGS_ROCK, ownAfter = 0, foeAfter = IT.KINGS_ROCK },
      { name = "foe_thief_holding", move = MV.SPLASH, foe = MV.THIEF, own = IT.KINGS_ROCK, theirs = IT.ORAN_BERRY, ownAfter = IT.KINGS_ROCK,
        foeAfter = IT.ORAN_BERRY, none = true },
    }
    local i, tries, w, r0, m0 = 0, 0, nil, nil, nil
    local results = {}
    local function settle()
      local c = cases[i]
      if not c or not w then return end
      local done = (item(0) == c.ownAfter and item(1) == c.foeAfter and (c.none or w.frames > 0)) or tries >= 3
      if not done then return false end
      results[#results + 1] = { c = c, w = w, own = item(0), foe = item(1), res = resSame(r0, resources()) and m0 == matrices() }
      return true
    end
    local r = bossBattle("boss_items", function()
      if i == 0 or settle() then i = i + 1; tries = 0 end
      local c = cases[i]
      for b = 0, 1 do F.w16(mon(b) + BP.hp, maxHp(b)) end
      F.w8(mon(0) + STAGES_OFF + 1, 0)
      if not c then F.w8(mon(0) + STAGES_OFF + 1, 6); setAbility(1, 5); foeUses(MV.SPLASH); foeOnOneHp(); return MV.SWIFT end
      tries = tries + 1
      setItem(0, c.own); setItem(1, c.theirs or 0); setAbility(1, c.ability or 5)
      foeUses(c.foe)
      F.idle(20)
      r0, m0 = resources(), matrices()
      w = iconWatcher("boss_items_" .. c.name)
      return c.move
    end, { maxTurns = 30, watch = function() if w then w.fn() end end })
    for _, x in ipairs(results) do
      local tag = "boss items " .. x.c.name
      F.L(string.format("    %s: %s | own %d foe %d", x.c.name, iconStr(x.w), x.own, x.foe))
      F.check(tag .. ": the items ended where they should", x.own == x.c.ownAfter and x.foe == x.c.foeAfter, x.own .. "/" .. x.foe)
      if x.c.none then F.check(tag .. ": no icon", x.w.frames == 0, iconStr(x.w))
      else
        F.check(tag .. ": the icon is shown once with a picture and a palette",
          x.w.runs == 1 and x.w.max == 1 and x.w.px ~= nil and x.w.px.inked >= 20 and x.w.px.colours >= 4, iconStr(x.w))
        F.check(tag .. ": the icon leaves from the player's Pokemon", x.w.first ~= nil and x.w.first.x < 120, iconStr(x.w))
      end
      F.check(tag .. ": nothing left behind", x.res)
    end
    F.check("boss items: all four cases played", #results == #cases, #results .. " of " .. #cases)
    afterWin("boss items", r)
    -- The trainer's side took three items in that battle. A wild battle shows what the Pokemon holds now.
    if startWild(SPC.MAGIKARP, 5) then
      F.check("boss items: the Pokemon holds its own item again after the battle", item(0) == IT.LEFTOVERS, tostring(item(0)))
      runAway()
    end
  end
  -- The champion rematch on the Hard team is the same trainer.
  clearParty(); weakling(); createMon(SPC.MEW, 100, SWEEPER_MOVES, 0)
  if F.check("boss rematch: Roxanne's rematch starts", startRoxanne("boss_rematch", true)) then
    local r = bossBattle("boss_rematch", standardPlan(1))
    expectLines("boss rematch", r, 1, 1, 1)
    afterWin("boss rematch", r)
  end
  flag(FLAG_HOENN_CHAMPION, false)
  -- What the last Pokemon meets on the way in (hazards, its own Intimidate) reads the same as it does for a
  -- Pokemon that is not the last: the line adds itself and changes nothing after it.
  local entry = {}
  for pass = 1, 2 do
    local tag = (pass == 1) and "boss_entry_last" or "boss_entry_not_last"
    clearParty(); createMon(SPC.CHANSEY, 100, MAGIKARP_MOVES, 0); createMon(SPC.GYARADOS, 100, SWEEPER_MOVES, 0)
    if pass == 2 then createMon(SPC.SNORLAX, 100, SWEEPER_MOVES, 0) end
    if F.check(tag .. ": Roxanne's battle starts", startRoxanne(tag)) then
      local laid = { MV.STEALTH_ROCK, MV.SPIKES, MV.TOXIC_SPIKES, MV.STICKY_WEB }
      local r = bossBattle(tag, function(n)
        if activeSlot() == 0 then
          F.w16(mon(1) + BP.hp, maxHp(1))
          if n <= 8 then
            F.w16(mon(0) + BP.hp, maxHp(0)); foeUses(laid[(n - 1) // 2 % 4 + 1]); return MV.SPLASH
          end
          foeUses(MV.TACKLE); F.w16(mon(0) + BP.hp, 1); return MV.SPLASH
        end
        if n > 14 then foeUses(MV.SPLASH); foeOnOneHp(); return MV.SWIFT end
        foeUses(MV.SPLASH); return MV.SPLASH
      end, { maxTurns = 30 })
      local from = r.text:find("Chansey fainted", 1, true)
      local till = from and r.text:find("What will", from, true)
      local seg = (from and till) and r.text:sub(from, till - 1) or ""
      seg = seg:gsub("Your last Pok%a*%? Show me what it has learned! | ", "")
      -- The HP bar's numbers pass through the same text buffer; they differ with the party, not the entry.
      seg = seg:gsub("%d+ | ", "")
      entry[pass] = seg
      F.L("    entry: " .. seg)
      F.check(tag .. ": the hazards were laid and met", seg:find("Pointed stones", 1, true) ~= nil and seg:find("Attack fell", 1, true) ~= nil, seg:sub(1, 200))
      expectLines(tag:gsub("_", " "), r, (pass == 1) and 1 or 0, 1, (pass == 1) and 1 or nil)
      afterWin(tag:gsub("_", " "), r)
    end
  end
  F.check("boss entry: the last Pokemon's way in reads like any other's", entry[1] ~= nil and entry[1] ~= "" and entry[1] == entry[2],
    tostring(entry[1]) .. " <> " .. tostring(entry[2]))
  -- Revived in mid-battle: the last one out a second time does not repeat the line. This one ends in a loss.
  clearParty(); weakling(); weakling()
  local money0 = F.money()
  if F.check("boss revive: Roxanne's battle starts", startRoxanne("boss_revive")) then
    local r = bossBattle("boss_revive", function(n)
      foeUses(MV.TACKLE)
      F.w16(mon(0) + BP.hp, 1)
      -- With the second one out, the first is brought back (as a Revive would) before it faints.
      if n == 2 then setPartyHp(0, 1) end
      return MV.SPLASH
    end)
    expectLines("boss revive", r, 1, 0, 1)
    F.check("boss revive: three Pokemon fainted in all", countText(r, "Magikarp fainted") == 3, tostring(countText(r, "Magikarp fainted")))
    F.check("boss revive: the battle is lost and control returns", r.outcome == 2 and hasControl() and not F.reportCrash("boss revive"),
      "outcome=" .. tostring(r.outcome))
    F.shot("boss_revive_after")
  end
  for b = 0x94F, 0x956 do flag(b, true) end
end

-- ---------------------------------------------------------------- Battle Status and the HUD in other battles
-- Doubles: Battle Status from the second Pokemon's command menu, then B back to the first.
local function sceneSecond()
  flag(FLAG_QOL_FOE_HP_PERCENT, true)
  clearParty(); createMon(SPC.MEW, 100, { MV.SPLASH, MV.TACKLE, 14, MV.SWIFT }, 0); createMon(SPC.SNORLAX, 100, { MV.SPLASH, MV.TACKLE, 45, 39 }, 0)
  if not F.check("second: wild double starts", startWild(SPC.CHANSEY, 100, SPC.PIDGEY, 100)) then return end
  pacifyFoes()
  local function firstPicks()
    pickFirstMove(0)
    for _ = 1, 120 do if actionReady(2) then break end F.idle(1) end
    F.idle(20)
    return actionReady(2)
  end
  for round = 1, 3 do
    F.check("second: round " .. round .. " the second Pokemon's menu opens", firstPicks())
    tour("second_r" .. round, { rows = 1 })
    F.check("second: round " .. round .. " the second Pokemon still has the menu", actionReady(2) and not actionReady(0))
    if round == 2 then mash("second", 8) end
    -- B gives the first Pokemon its choice back.
    F.press("B", 2)
    for _ = 1, 200 do if actionReady(0) then break end F.idle(1) end
    F.idle(20)
    F.check("second: round " .. round .. " B returns to the first Pokemon", actionReady(0) and not actionReady(2))
    tour("second_first_r" .. round, { cards = 0 })
  end
  F.check("second: the turn still plays", playTurn())
  F.L("  " .. turnText():sub(1, 300))
  F.check("second: both Pokemon moved", select(2, turnText():gsub("used Splash", "")) >= 2, turnText():sub(1, 200))
  F.check("second: field returns", runAway())
  flag(FLAG_QOL_FOE_HP_PERCENT, false)
end

-- A multi battle beside Steven: four cards under three trainers, and the player picks for one Pokemon only.
local function sceneMulti()
  flag(FLAG_QOL_FOE_HP_PERCENT, true)
  clearParty(); createMon(SPC.MEW, 100, { MV.SPLASH, MV.TACKLE, 14, MV.SWIFT }, 0)
  createMon(SPC.SNORLAX, 100, { MV.SPLASH, MV.TACKLE, 45, 39 }, 0); createMon(SPC.CHANSEY, 100, { MV.SPLASH, MV.TACKLE, 45, 39 }, 0)
  local sums = partyChecksums()
  F.dbg(); F.sel(0); F.sel(11)
  local menu = false
  for _ = 1, 600 do
    if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then menu = true; break end
    F.idle(1)
  end
  if not F.check("multi: the half-party screen opens", menu) then F.shot("multi_no_menu"); F.bOut(6); return end
  F.idle(60)
  for slot = 1, 3 do
    F.press("A", 2); F.idle(30); F.press("A", 2); F.idle(40)
    if slot < 3 then F.press("Down", 2); F.idle(20) end
  end
  F.press("Start", 2)
  local started = false
  for i = 1, 4000 do
    if inBattle() and F.r8(S.gBattlersCount) >= 4 and anyActionReady() then F.idle(30); started = true; break end
    if F.reportCrash("multi start") then break end
    if i % 20 == 0 then F.press("A", 2) end
    F.idle(1)
  end
  if not F.check("multi: the battle beside Steven starts", started, string.format("flags=%08X battlers=%d", F.battleFlags(), F.r8(S.gBattlersCount))) then
    F.shot("multi_no_battle"); return
  end
  F.check("multi: it is a partner battle against two trainers", F.battleFlags() & 0x400000 ~= 0 and F.battleFlags() & 0x8000 ~= 0,
    string.format("flags=%08X", F.battleFlags()))
  F.shot("multi_start")
  local off = pctPixels(1)
  tour("multi", { rows = 2, shootRows = true })
  mash("multi", 8)
  F.press("Start", 2); F.idle(30); F.shot("multi_hp_numbers")
  F.check("multi: Start shows both opposing percentages", pctPixels(1) > off + 5 and pctPixels(3) > off + 5, pctPixels(1) .. "/" .. pctPixels(3) .. " off " .. off)
  tour("multi_numbers", { cards = 0 })
  -- A few turns: the partner acts on its own, and the screen is opened again with the field changed.
  for n = 1, 3 do
    pacifyFoes(MV.SPLASH)
    if not F.check("multi: turn " .. n .. " plays", useMove(MV.SWIFT)) then break end
    F.L("  " .. turnText():sub(1, 300))
    tour("multi_t" .. n, { rows = 1 })
  end
  F.shot("multi_after_turns")
  -- Win it: the foes are held on 1 HP for Swift.
  local done = false
  for _ = 1, 30 do
    if not (inBattle() and anyActionReady()) then done = true; break end
    for b = 1, 3, 2 do if hp(b) > 1 then F.w16(mon(b) + BP.hp, 1) end end
    pacifyFoes(MV.SPLASH)
    if not useMove(MV.SWIFT) then done = true; break end
  end
  F.check("multi: the battle ends", done)
  F.check("multi: control returns", waitControl(12000) and not F.reportCrash("multi end"))
  F.check("multi: the battle was won", F.outcome() == 1, "outcome=" .. F.outcome())
  F.check("multi: the party came back in full", F.r8(S.gPartiesCount) == 3, "count=" .. F.r8(S.gPartiesCount))
  flag(FLAG_QOL_FOE_HP_PERCENT, false)
end

-- The catching tutorial plays itself. With the percentage on, the HUD must come through it clean.
local function sceneTutorial()
  flag(FLAG_QOL_FOE_HP_PERCENT, true)
  clearParty(); createMon(SPC.MEW, 100, { MV.SPLASH, MV.TACKLE, 14, MV.SWIFT }, 0)
  local sums = partyChecksums()
  F.dbg(); F.sel(0); F.sel(10)
  local seen, shots, pctSeen = false, 0, false
  for i = 1, 6000 do
    if inBattle() then
      seen = true
      if F.r8(S.gBattlersCount) >= 2 and i % 150 == 0 and shots < 12 then shots = shots + 1; F.shot("tutorial_" .. shots) end
      if F.r8(S.gBattlersCount) >= 2 and F.r8(S.gHealthboxSpriteIds + 1) < 64 and pctPixels(1) > 5 then pctSeen = true end
    elseif seen and F.ow() then break end
    if F.reportCrash("tutorial") then break end
    -- L is pressed all the way through: the tutorial's own controller must not open Battle Status.
    if i % 9 == 0 then F.press("L", 2) elseif i % 9 == 4 then F.press("B", 2) else F.idle(1) end
    if inInfo() then F.check("tutorial: Battle Status stays shut", false); closeInfo("tutorial"); break end
  end
  F.check("tutorial: the catching tutorial played", seen)
  F.check("tutorial: the opposing percentage was drawn", pctSeen)
  F.check("tutorial: control returns", waitControl(3000) and not F.reportCrash("tutorial end"))
  F.check("tutorial: the player's party is back unchanged", partyChecksums() == sums, partyChecksums() .. " vs " .. sums)
  flag(FLAG_QOL_FOE_HP_PERCENT, false)
end

-- A Safari battle: its own command menu, and a HUD with nothing of the player's on it.
local SAFARI = { g = 26, m = 3, x = 27, y = 33 }
local function sceneSafari()
  flag(FLAG_QOL_FOE_HP_PERCENT, true)
  clearParty(); createMon(SPC.MEW, 100, { MV.SPLASH, MV.TACKLE, 14, MV.SWIFT }, 0)
  if not F.check("safari: arrives in the Safari Zone", warpToCoords(SAFARI.g, SAFARI.m, SAFARI.x, SAFARI.y, "safari")) then return end
  flag(0x948 + 0x2C, true) -- FLAG_SYS_SAFARI_MODE
  F.w8(S.gNumSafariBalls, 30); F.w16(S.gSafariZoneStepCounter, 500)
  local dirs = { "Left", "Right" }
  for i = 1, 800 do
    if inBattle() then break end
    F.step(dirs[(i % 2) + 1])
    if F.reportCrash("safari walk") then break end
  end
  local ready = false
  for i = 1, 2000 do
    if inBattle() and F.r8(S.gBattlersCount) >= 2 and actionReady(0) then ready = true; break end
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  if F.check("safari: a Safari battle reaches its menu", ready and F.battleFlags() & 0x80 ~= 0, string.format("flags=%08X", F.battleFlags())) then
    F.idle(40); F.shot("safari_menu")
    F.check("safari: the opposing percentage is drawn", pctPixels(1) > 5, tostring(pctPixels(1)))
    local r0 = resources()
    -- L, Start and Select on the Safari menu open nothing.
    for _, k in ipairs({ "L", "Start", "L", "R", "L" }) do F.press(k, 2); F.idle(30) end
    F.check("safari: L opens no Battle Status here", inBattle() and not inInfo() and actionReady(0))
    F.check("safari: nothing changed on the screen", resSame(r0, resources()), "before " .. resStr(r0) .. " after " .. resStr(resources()))
    F.shot("safari_after_keys")
    -- RUN is the bottom right choice.
    F.press("Down", 2); F.idle(10); F.press("Right", 2); F.idle(10); F.press("A", 2)
    for _ = 1, 1500 do if F.ow() then break end F.press("B", 2); F.idle(8) end
  end
  flag(0x948 + 0x2C, false)
  F.check("safari: control returns", waitControl(3000) and not F.reportCrash("safari end"))
  flag(FLAG_QOL_FOE_HP_PERCENT, false)
  warpToCoords(100, 0, 16, 4, "safari_home")
end


-- ---------------------------------------------------------------- what Battle Status says (part 3)
-- Refs #1024, #1028, #1030, #1034, #1041. Every state is built with real moves from both sides and
-- read off the effects list and the description box of the opened card.
local X = { BRICK_BREAK = 280, TOXIC = 92, POISON_POWDER = 77, REFRESH = 287, THUNDERBOLT = 85, FLAMETHROWER = 53,
  DOUBLE_EDGE = 38,
  RAYQUAZA = 384, GOLDUCK = 55, CLOUD_NINE = 13, AIR_LOCK = 76 }
local function sideStatus(side) return F.r32(S.gSideStatuses + 4 * side) end
local function ability(b) return F.r16(mon(b) + ABILITY_OFF) end
local function status1(b) return F.r32(mon(b) + BP.status1) end
-- How many rows the effects list drew. Row n is printed 12 pixels below row n - 1.
local function rowsDrawn()
  local n = 0
  for r = 0, 5 do
    if effectsInk(10, 103, ROW0_Y0 + 12 * r + 2, ROW0_Y0 + 12 * r + 9) then n = n + 1 end
  end
  return n
end
-- A sum over the description box's pixels (the window at tile 17, 12): equal text draws equal sums.
local function descSum()
  for w = 0, 31 do
    local a = S.gWindows + w * S.Window.stride
    local data = F.r32(a + S.Window.tileData)
    if data ~= 0 and F.r8(a + S.Window.tilemapLeft) == 17 and F.r8(a + S.Window.tilemapTop) == 12 and F.r8(a + S.Window.bg) == 0 then
      local sum, ink = 0, 0
      for i = 0, F.r8(a + S.Window.width) * F.r8(a + S.Window.height) * 8 - 1 do
        local v = F.r32(data + 4 * i)
        if v ~= 0 then ink = ink + 1 end
        sum = (sum * 31 + v) % 0x7FFFFFFF
      end
      return sum, ink
    end
  end
  return -1, 0
end
-- Opens Battle Status on the foe's card (the first one) or, after `steps` presses of R, another
-- one, and returns the rows drawn and the description sum. `down` moves the row cursor first.
local function card(tag, steps, down)
  if not F.check(tag .. ": Battle Status opens", openInfo(tag)) then return -1, -1 end
  infoKey("A"); waitInput()
  for _ = 1, steps or 0 do infoKey("R"); waitInput() end
  for _ = 1, down or 0 do infoKey("Down", 12) end
  F.idle(10)
  local n, d = rowsDrawn(), descSum()
  F.shot(tag)
  infoKey("B"); waitInput()
  F.check(tag .. ": B returns to the command menu", closeInfo(tag))
  return n, d
end
local OWN = 1
local function romText(addr)
  local t, i = {}, 0
  while i < 400 do
    local b = F.r8(addr + i)
    if b == 255 then break end
    if b == 0xFD then t[#t + 1] = "{}"; i = i + 1
    elseif b >= 161 and b <= 170 then t[#t + 1] = string.char(48 + b - 161)
    elseif b >= 187 and b <= 212 then t[#t + 1] = string.char(65 + b - 187)
    elseif b >= 213 and b <= 238 then t[#t + 1] = string.char(97 + b - 213)
    elseif b == 0xBA then t[#t + 1] = "/" elseif b == 0xAE then t[#t + 1] = "-"
    elseif b == 0xB8 then t[#t + 1] = "," elseif b == 0xAD then t[#t + 1] = "."
    elseif b == 0x5B then t[#t + 1] = "%" elseif b == 0xB4 then t[#t + 1] = "'"
    elseif b == 0x1B then t[#t + 1] = "e"
    else t[#t + 1] = " " end
    i = i + 1
  end
  return table.concat(t)
end
-- The description the screen prints under the row with this name (sBattleInfoEffects, src/battle_info.c).
local function infoText(name)
  for i = 0, S.sBattleInfoEffects_size // 8 - 1 do
    local n = F.r32(S.sBattleInfoEffects + 8 * i)
    if n ~= 0 and romText(n) == name then return romText(F.r32(S.sBattleInfoEffects + 8 * i + 4)) end
  end
  return ""
end
local function healAll()
  for b = 0, F.r8(S.gBattlersCount) - 1 do
    if hp(b) > 0 then F.w16(mon(b) + BP.hp, maxHp(b)); F.w32(mon(b) + BP.status1, 0) end
  end
end
-- One turn: the player uses `move` and the foe `foeMove`, or Splash.
local function turn(tag, move, foeMove)
  healAll(); pacifyFoes(foeMove or MV.SPLASH)
  local ok = useMove(move)
  F.L(string.format("  %s: %s", tag, turnText():sub(1, 400)))
  return ok
end

-- #1024: a broken screen leaves the list at once, on either side, and is not announced again.
local function sceneBrick()
  clearParty(); createMon(SPC.MEW, 100, { 33, 45, 14, 150 }, IT.LIGHT_CLAY)
  if not F.check("brick: wild battle starts", startWild(SPC.SNORLAX, 100)) then return end
  turn("brick lead-in", MV.SPLASH)
  turn("brick reflect", MV.REFLECT)
  F.check("brick: Reflect is up on the player's side", sideStatus(0) & 1 ~= 0, string.format("%08X", sideStatus(0)))
  local n = card("brick_reflect", OWN)
  F.check("brick: the player's Reflect has its row (Light Clay, 7/8)", n == 1, "rows=" .. n)
  turn("brick light screen", MV.LIGHT_SCREEN)
  n = card("brick_two_screens", OWN)
  F.check("brick: Reflect and Light Screen have a row each", n == 2, "rows=" .. n)
  turn("brick break", MV.SPLASH, X.BRICK_BREAK)
  F.check("brick: the foe's Brick Break broke the screens", turnText():find("wore off", 1, true) ~= nil and sideStatus(0) & 3 == 0,
    string.format("side=%08X", sideStatus(0)))
  n = card("brick_broken", OWN)
  F.check("brick: both rows leave the player's list when the screens break (Refs #1024)", n == 0, "rows=" .. n)
  -- The screens are gone. Nothing may wear off a second time while their old turn counts run out.
  local again = 0
  for t = 1, 7 do
    turn("brick after " .. t, MV.SPLASH)
    if turnText():find("wore off", 1, true) then again = again + 1 end
  end
  F.check("brick: a broken screen does not wear off a second time", again == 0, "messages=" .. again)
  -- The foe's side, then Aurora Veil on the player's.
  turn("brick foe reflect", MV.SPLASH, MV.REFLECT)
  F.check("brick: Reflect is up on the foe's side", sideStatus(1) & 1 ~= 0, string.format("%08X", sideStatus(1)))
  n = card("brick_foe_reflect")
  F.check("brick: the foe's Reflect has its row", n == 1, "rows=" .. n)
  turn("brick own break", X.BRICK_BREAK)
  n = card("brick_foe_broken")
  F.check("brick: the row leaves the foe's list when the player breaks it", sideStatus(1) & 1 == 0 and n == 0,
    string.format("rows=%d side=%08X", n, sideStatus(1)))
  turn("brick snow", MV.SNOWSCAPE)
  turn("brick veil", MV.AURORA_VEIL)
  n = card("brick_veil", OWN)
  F.check("brick: snow and Aurora Veil have a row each", sideStatus(0) & 32 ~= 0 and n == 2, string.format("rows=%d side=%08X", n, sideStatus(0)))
  turn("brick veil break", MV.SPLASH, X.BRICK_BREAK)
  n = card("brick_veil_broken", OWN)
  F.check("brick: Aurora Veil leaves the list when it breaks", sideStatus(0) & 32 == 0 and n == 1,
    string.format("rows=%d side=%08X", n, sideStatus(0)))
  F.check("brick: field returns", runAway())
end

-- #1028: an intact substitute is a row on its owner's card and nowhere else.
local function sceneSub()
  clearParty(); createMon(SPC.MEW, 100, { 33, 45, 14, 150 }, 0); createMon(SPC.SNORLAX, 100, { 150, 33, 45, 39 }, 0)
  if not F.check("sub: wild battle starts", startWild(SPC.SNORLAX, 100)) then return end
  turn("sub lead-in", MV.SPLASH)
  local n = card("sub_none", OWN)
  F.check("sub: an empty list before the substitute", n == 0, "rows=" .. n)
  turn("sub made", MV.SUBSTITUTE)
  F.check("sub: the substitute was made", turnText():find("substitute", 1, true) ~= nil)
  n = card("sub_own", OWN)
  F.check("sub: the player's substitute has a row (Refs #1028)", n == 1, "rows=" .. n)
  n = card("sub_own_foe_card")
  F.check("sub: the foe's card does not list it", n == 0, "rows=" .. n)
  mash("sub", 6)
  turn("sub broken", MV.SPLASH, X.DOUBLE_EDGE)
  F.check("sub: the foe's Double-Edge broke it", turnText():find("faded", 1, true) ~= nil)
  n = card("sub_broken", OWN)
  F.check("sub: the row leaves when the substitute breaks", n == 0, "rows=" .. n)
  turn("sub remade", MV.SUBSTITUTE)
  n = card("sub_remade", OWN)
  F.check("sub: a second substitute has its row", n == 1, "rows=" .. n)
  turn("sub switched", MV.U_TURN)
  n = card("sub_switched", OWN)
  F.check("sub: the row is gone for the Pokemon that switched in", F.r16(mon(0)) == SPC.SNORLAX and n == 0,
    string.format("rows=%d species=%d", n, F.r16(mon(0))))
  turn("sub foe", MV.SPLASH, MV.SUBSTITUTE)
  n = card("sub_foe")
  F.check("sub: the foe's substitute has a row on the foe's card", n == 1, "rows=" .. n)
  n = card("sub_foe_own_card", OWN)
  F.check("sub: and none on the player's", n == 0, "rows=" .. n)
  F.check("sub: field returns", runAway())

  clearParty(); createMon(SPC.MEW, 100, { 33, 45, 14, 150 }, 0); createMon(SPC.SNORLAX, 100, { 150, 33, 45, 39 }, 0)
  if not F.check("sub: wild double starts", startWild(SPC.CHANSEY, 30, SPC.PIDGEY, 30)) then return end
  turn("sub double lead-in", MV.SPLASH)
  turn("sub double made", MV.SUBSTITUTE)
  local rows, total = {}, 0
  for c = 0, 3 do rows[c + 1] = card("sub_double_card" .. c, c); total = total + rows[c + 1] end
  F.check("sub: in a double battle one card of four lists the substitute", total == 1, "rows per card: " .. table.concat(rows, ","))
  F.check("sub: double field returns", runAway())
end

-- #1030: Cloud Nine and Air Lock keep the weather's row and say that it does nothing.
local function sceneCloud()
  clearParty(); createMon(SPC.MEW, 100, { 33, 45, 14, 150 }, 0); createMon(X.RAYQUAZA, 100, { 150, 33, 45, 39 }, 0)
  if not F.check("cloud: wild battle starts", startWild(SPC.SNORLAX, 100)) then return end
  turn("cloud lead-in", MV.SPLASH)
  turn("cloud rain", MV.RAIN_DANCE)
  local n, rain = card("cloud_rain", OWN)
  F.check("cloud: rain has its row", n == 1, "rows=" .. n)
  turn("cloud air lock in", MV.BATON_PASS)
  F.check("cloud: Rayquaza came in with Air Lock", ability(0) == X.AIR_LOCK, "ability=" .. ability(0))
  local quiet
  n, quiet = card("cloud_air_lock", OWN)
  F.check("cloud: the rain keeps its row under Air Lock", n == 1, "rows=" .. n)
  F.check("cloud: the row's text changes while Air Lock holds the rain back (Refs #1030)", quiet ~= rain,
    "rain=" .. rain .. " air lock=" .. quiet)
  local nf, quietFoe = card("cloud_air_lock_foe_card")
  F.check("cloud: the foe's card says the same", nf == 1 and quietFoe == quiet, "rows=" .. nf .. " sum=" .. quietFoe)
  turn("cloud air lock out", MV.BATON_PASS)
  local back
  n, back = card("cloud_rain_back", OWN)
  F.check("cloud: the rain's own text returns when Rayquaza leaves", ability(0) ~= X.AIR_LOCK and n == 1 and back == rain,
    string.format("rows=%d rain=%d now=%d ability=%d", n, rain, back, ability(0)))
  F.check("cloud: field returns", runAway())

  -- A wild Golduck has Damp or Cloud Nine. Meet one until it has Cloud Nine.
  local found = false
  for try = 1, 8 do
    clearParty(); createMon(SPC.MEW, 100, { 33, 45, 14, 150 }, 0)
    if not F.check("cloud: wild Golduck " .. try .. " starts", startWild(X.GOLDUCK, 50)) then return end
    if ability(1) == X.CLOUD_NINE then found = true; break end
    if not runAway() then break end
  end
  if F.check("cloud: met a Golduck with Cloud Nine", found) then
    turn("golduck lead-in", MV.SPLASH)
    turn("golduck rain", MV.RAIN_DANCE)
    local g
    n, g = card("cloud_golduck")
    F.check("cloud: the rain keeps its row under Cloud Nine", n == 1, "rows=" .. n)
    F.check("cloud: and reads as it does under Air Lock", g == quiet and g ~= rain, string.format("rain=%d air lock=%d cloud nine=%d", rain, quiet, g))
    F.check("cloud: Golduck field returns", runAway())
  end

  clearParty(); createMon(SPC.MEW, 100, { 33, 45, 14, 150 }, 0); createMon(SPC.SNORLAX, 100, { 150, 33, 45, 39 }, 0)
  createMon(X.RAYQUAZA, 100, { 150, 33, 45, 39 }, 0)
  if not F.check("cloud: wild double starts", startWild(SPC.CHANSEY, 30, SPC.PIDGEY, 30)) then return end
  turn("cloud double lead-in", MV.SPLASH)
  turn("cloud double rain", MV.RAIN_DANCE)
  local d
  n, d = card("cloud_double_rain")
  F.check("cloud: rain reads the same in a double battle", n == 1 and d == rain, "rows=" .. n .. " sum=" .. d)
  turn("cloud double air lock in", MV.BATON_PASS)
  local okAll, sums = true, {}
  for c = 0, 3 do
    n, d = card("cloud_double_air_lock" .. c, c)
    sums[#sums + 1] = d
    if n ~= 1 or d ~= quiet then okAll = false end
  end
  F.check("cloud: all four cards show the rain held back", ability(0) == X.AIR_LOCK and okAll,
    "ability=" .. ability(0) .. " sums " .. table.concat(sums, ",") .. " want " .. quiet)
  turn("cloud double air lock out", MV.BATON_PASS)
  n, d = card("cloud_double_back")
  F.check("cloud: and the rain's own text once Rayquaza has left", ability(0) ~= X.AIR_LOCK and ability(2) ~= X.AIR_LOCK and n == 1 and d == rain,
    string.format("rows=%d sum=%d abilities=%d,%d", n, d, ability(0), ability(2)))
  F.check("cloud: double field returns", runAway())
end

-- #1034: bad poison has a row, ordinary poison does not, and curing it removes the row.
local function sceneToxic()
  clearParty(); createMon(SPC.MEW, 100, { 33, 45, 14, 150 }, 0)
  if not F.check("toxic: wild battle starts", startWild(SPC.CHANSEY, 100)) then return end
  turn("toxic lead-in", MV.SPLASH)
  -- Poisons battler `b` with the move, again if it misses.
  local function poison(b, move, bit)
    for t = 1, 6 do
      F.w32(mon(b) + BP.status1, 0)
      pacifyFoes(b == 0 and move or MV.SPLASH)
      local ok = useMove(b == 1 and move or MV.SPLASH)
      F.L(string.format("  toxic %d: %s", t, turnText():sub(1, 300)))
      if not ok then return false end
      if status1(b) & bit ~= 0 then return true end
    end
    return false
  end
  F.check("toxic: Toxic badly poisons the foe", poison(1, X.TOXIC, 128), string.format("status=%08X", status1(1)))
  local n = card("toxic_foe")
  F.check("toxic: the badly poisoned foe has a row saying so (Refs #1034)", n == 1, "rows=" .. n)
  pacifyFoes(X.REFRESH); useMove(MV.SPLASH)
  F.L("  " .. turnText():sub(1, 300))
  n = card("toxic_foe_cured")
  F.check("toxic: the row leaves when the foe's Refresh cures it", status1(1) == 0 and n == 0,
    string.format("rows=%d status=%08X", n, status1(1)))
  F.check("toxic: Poison Powder poisons the foe", poison(1, X.POISON_POWDER, 8), string.format("status=%08X", status1(1)))
  n = card("toxic_foe_plain")
  F.check("toxic: ordinary poison has no such row", n == 0, "rows=" .. n)
  F.w32(mon(1) + BP.status1, 0)
  F.check("toxic: the foe's Toxic badly poisons the player's Pokemon", poison(0, X.TOXIC, 128), string.format("status=%08X", status1(0)))
  n = card("toxic_own", OWN)
  F.check("toxic: the player's badly poisoned Pokemon has the row", n == 1, "rows=" .. n)
  mash("toxic", 6)
  pacifyFoes(MV.SPLASH); useMove(X.REFRESH)
  F.L("  " .. turnText():sub(1, 300))
  n = card("toxic_own_cured", OWN)
  F.check("toxic: and loses it to its own Refresh", status1(0) == 0 and n == 0, string.format("rows=%d status=%08X", n, status1(0)))
  F.check("toxic: field returns", runAway())
end

-- #1041: the numbers in the Mud Sport, Water Sport and Salt Cure rows against what the battle does.
local function sceneFacts()
  clearParty(); createMon(SPC.MEW, 100, { 33, 45, 14, 150 }, 0)
  if not F.check("facts: wild battle starts", startWild(SPC.SNORLAX, 100)) then return end
  setItem(1, 0)
  turn("facts lead-in", MV.SPLASH)
  -- The damage of one hit on a healthy foe, or nil for a critical hit, a miss or a burn (which hurts again
  -- at the end of the turn).
  local function hit(tag, move)
    healAll(); pacifyFoes(MV.SPLASH)
    if not useMove(move) then return nil end
    local t = turnText()
    F.L(string.format("  %s: %d damage. %s", tag, maxHp(1) - hp(1), t:sub(1, 200)))
    if t:find("critical", 1, true) or t:find("burn", 1, true) or hp(1) == maxHp(1) then return nil end
    return maxHp(1) - hp(1)
  end
  turn("facts mud sport", MV.MUD_SPORT)
  turn("facts water sport", MV.WATER_SPORT)
  local n = card("facts_mud_sport", OWN)
  F.check("facts: Mud Sport and Water Sport have a row each", n == 2, "rows=" .. n)
  card("facts_water_sport", OWN, 1)
  local bolt = hit("bolt in Mud Sport", X.THUNDERBOLT)
  local fire = hit("fire in Water Sport", X.FLAMETHROWER)
  if not bolt then bolt = hit("bolt in Mud Sport again", X.THUNDERBOLT) end
  if not fire then fire = hit("fire in Water Sport again", X.FLAMETHROWER) end
  for t = 1, 4 do turn("facts wait " .. t, MV.SPLASH) end
  n = card("facts_sports_over", OWN)
  F.check("facts: both rows leave when the sports end", n == 0, "rows=" .. n)
  -- Without the sports: the mean of four hits, so one low or high roll does not decide the ratio.
  local function mean(tag, move)
    local sum, n = 0, 0
    for _ = 1, 10 do
      local d = hit(tag, move)
      if d then sum = sum + d; n = n + 1 end
      if n == 4 then return sum / 4 end
    end
  end
  local bolt0, fire0 = mean("bolt alone", X.THUNDERBOLT), mean("fire alone", X.FLAMETHROWER)
  if F.check("facts: all four hits measured", bolt and fire and bolt0 and fire0) then
    local rb, rf = bolt / bolt0, fire / fire0
    F.L(string.format("  Mud Sport %d / %.1f = %.3f, Water Sport %d / %.1f = %.3f", bolt, bolt0, rb, fire, fire0, rf))
    -- A third of the power with the 85% to 100% roll is about 0.32 to 0.39 of the mean hit (the damage
    -- formula adds a flat 2); a half would be 0.47 to 0.56.
    local third = rb > 0.26 and rb < 0.43 and rf > 0.26 and rf < 0.43
    local mud, water = infoText("Mud Sport"), infoText("Water Sport")
    F.L("  Mud Sport: " .. mud); F.L("  Water Sport: " .. water)
    F.check("facts: both sports leave about a third of the damage in this build", third, string.format("%.3f %.3f", rb, rf))
    F.check("facts: the Mud Sport row says a third, as the battle does (Refs #1041)",
      mud:find("1/3", 1, true) ~= nil and not mud:find("halved", 1, true), mud)
    F.check("facts: the Water Sport row says a third, as the battle does (Refs #1041)",
      water:find("1/3", 1, true) ~= nil and not water:find("halved", 1, true), water)
  end
  -- Salt Cure at the end of a turn: an eighth of max HP, a quarter for a Water or Steel type.
  local function saltLoss(tag)
    turn(tag .. " salt cure", MV.SALT_CURE)
    F.check(tag .. ": the foe is salt cured", turnText():find("salt cured", 1, true) ~= nil)
    healAll(); pacifyFoes(MV.SPLASH); useMove(MV.SPLASH)
    F.L(string.format("  %s: lost %d of %d. %s", tag, maxHp(1) - hp(1), maxHp(1), turnText():sub(1, 200)))
    return maxHp(1) - hp(1)
  end
  local lost = saltLoss("facts")
  local salt = infoText("Salt Cured")
  F.L("  Salt Cured: " .. salt)
  n = card("facts_salt_cure")
  F.check("facts: the salt cured foe has its row", n == 1, "rows=" .. n)
  F.check("facts: Salt Cure takes 1/8 of a Normal type's max HP each turn", lost == maxHp(1) // 8, lost .. " of " .. maxHp(1))
  F.check("facts: field returns", runAway())
  clearParty(); createMon(SPC.MEW, 100, { 33, 45, 14, 150 }, 0)
  if not F.check("facts: wild Gyarados starts", startWildHolding(SPC.GYARADOS, 100, 0)) then return end
  turn("facts water lead-in", MV.SPLASH)
  lost = saltLoss("facts water")
  card("facts_salt_cure_water")
  F.check("facts: Salt Cure takes 1/4 of a Water type's max HP each turn", lost == maxHp(1) // 4, lost .. " of " .. maxHp(1))
  F.check("facts: the Salt Cured row gives 1/8 and 1/4, as the battle does (Refs #1041)",
    salt:find("1/8", 1, true) ~= nil and salt:find("1/4", 1, true) ~= nil and not salt:find("1/16", 1, true), salt)
  F.check("facts: Gyarados field returns", runAway())
end

-- ---------------------------------------------------------------- stress pass 13: combinations
-- Memento, Explosion and Self-Destruct empty the user's bar in one step (INSTANT_HP_BAR_DROP) instead
-- of draining it. The box stays up through the rest of the move until the faint hides it, so the
-- opposing percentage beside the empty bar must read 0% by then, not the HP the foe had.
local function boxVisible(b)
  local hb = F.r8(S.gHealthboxSpriteIds + b)
  local f = F.r8(S.gSprites + hb * S.Sprite.stride + S.Sprite.inUse)
  return f & 1 ~= 0 and f & 4 == 0
end
local function sceneInstantDrop()
  flag(FLAG_QOL_FOE_HP_PERCENT, true)
  local cases = { { "memento", MV.MEMENTO }, { "explosion", MV.EXPLOSION }, { "self_destruct", 120 } }
  for _, c in ipairs(cases) do
    local tag = "instant " .. c[1]
    clearParty(); createMon(SPC.BLISSEY, 100, { MV.SPLASH, MV.TACKLE, MV.SWIFT, MV.PROTECT }, 0)
    if F.check(tag .. ": wild battle starts", startWild(SPC.SNORLAX, 30)) then
      pacifyFoes(c[2]); setItem(1, 0)
      local p100 = pctSum(1)
      F.check(tag .. ": the foe starts on 100%", hp(1) == maxHp(1) and pctPixels(1) > 5)
      local last, lastHp, seen, hidden, zeroFrames = nil, nil, false, false, 0
      local watch = function()
        if hidden then return end
        if boxVisible(1) then
          seen, last, lastHp = true, pctSum(1), hp(1)
          if hp(1) == 0 then
            zeroFrames = zeroFrames + 1
            if zeroFrames == 40 then F.shot("instant_" .. c[1] .. "_empty_bar") end
          end
        elseif seen and hp(1) == 0 then hidden = true end -- some animations hide the boxes for a while
      end
      setMove(0, MV.SPLASH)
      playTurn(watch)
      F.L(string.format("  %s: last=%s hp=%s zeroFrames=%d p100=%08X %s", tag, last and string.format("%08X", last) or "nil",
        tostring(lastHp), zeroFrames, p100, turnText():sub(1, 200)))
      F.check(tag .. ": the box showed the empty bar before the faint", hidden and lastHp == 0 and zeroFrames > 0,
        "hidden=" .. tostring(hidden) .. " hp=" .. tostring(lastHp))
      F.check(tag .. ": the percentage beside the empty bar no longer reads 100%", last ~= nil and last ~= p100,
        string.format("%08X vs %08X", last or 0, p100))
      F.check(tag .. ": control returns", waitControl(8000) and not F.reportCrash(tag))
    end
  end
  flag(FLAG_QOL_FOE_HP_PERCENT, false)
end

-- Mom's share of Roxanne's prize (#992) with an Amulet Coin held and Pay Day used on every knockout, at the
-- wallet's and the account's limits. The share comes out of the prize only, never out of Pay Day, and the
-- three lines must state what the wallet and the account actually gained.
local FLAG_MOM_ON, VAR_MOM_LO, VAR_MOM_HI, ITEM_AMULET_COIN, MOVE_PAY_DAY = 0x626A, 0xA0E2, 0xA0E3, 466, 6
local function key32() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function wallet() return F.r32(F.sb1() + S.SaveBlock1.money) ~ key32() end
local function setWallet(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key32()) end
local function regionVar(id) return F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2 end
local function momBalance() return F.r16(regionVar(VAR_MOM_LO)) | (F.r16(regionVar(VAR_MOM_HI)) << 16) end
local function setMomBalance(v) F.w16(regionVar(VAR_MOM_LO), v & 0xFFFF); F.w16(regionVar(VAR_MOM_HI), v >> 16) end
local function setScriptFlag(id, on)
  runFieldScript({ on and 0x29 or 0x2A, id & 255, id >> 8, 0x02 }); F.idle(20)
end
local function johtoFlag(id) return (F.r8(F.sb3() + S.SaveBlock3.johtoFlags + ((id - 0x6000) // 8)) >> (id % 8)) & 1 == 1 end
local function sceneMoney()
  setOptions(3, 1)
  local cases = {
    { tag = "money empty_wallet_full_account", wallet = 0, mom = 999990, on = true },
    { tag = "money full_wallet", wallet = 999000, mom = 0, on = true },
    { tag = "money account_at_limit", wallet = 5000, mom = 999999, on = true },
    { tag = "money saving_off_wallet_capped", wallet = 999999, mom = 1234, on = false },
  }
  for _, c in ipairs(cases) do
    local tag = c.tag
    clearParty(); createMon(SPC.MEW, 100, { MOVE_PAY_DAY, MV.SWIFT, MV.SPLASH, MV.PROTECT }, ITEM_AMULET_COIN)
    setScriptFlag(FLAG_MOM_ON, c.on)
    setWallet(c.wallet); setMomBalance(c.mom)
    F.check(tag .. ": setup", johtoFlag(FLAG_MOM_ON) == c.on and wallet() == c.wallet and momBalance() == c.mom,
      string.format("flag=%s wallet=%d mom=%d", tostring(johtoFlag(FLAG_MOM_ON)), wallet(), momBalance()))
    if F.check(tag .. ": Roxanne's battle starts", startRoxanne(tag:gsub(" ", "_"))) then
      local r = bossBattle(tag, function() foeUses(MV.TACKLE); foeOnOneHp(); return MOVE_PAY_DAY end)
      afterWin(tag, r)
      local prize = tonumber(r.text:match("You got (%d+) for winning") or "")
      local home = tonumber(r.text:match("(%d+) of it was sent home") or "")
      local picked = tonumber(r.text:match("You picked up (%d+)") or "")
      F.L(string.format("  %s: prize=%s home=%s payday=%s wallet %d -> %d, account %d -> %d", tag, tostring(prize),
        tostring(home), tostring(picked), c.wallet, wallet(), c.mom, momBalance()))
      if F.check(tag .. ": the prize and Pay Day lines show", prize ~= nil and picked ~= nil) then
        local share = c.on and math.min(prize * 25 // 100, 999999 - c.mom) or 0
        F.check(tag .. ": the sent-home line names the share, or is absent when nothing went", (home or 0) == share
          and (share > 0) == (home ~= nil), "share " .. share .. " line " .. tostring(home))
        F.check(tag .. ": the account gained the share", momBalance() == c.mom + share, momBalance() .. " vs " .. (c.mom + share))
        local want = math.min(999999, math.min(999999, c.wallet + prize - share) + picked)
        F.check(tag .. ": the wallet gained the rest of the prize and all of Pay Day", wallet() == want, wallet() .. " vs " .. want)
        F.check(tag .. ": the Amulet Coin doubled Pay Day", picked % 2 == 0 and picked >= 1000, tostring(picked))
      end
    end
  end
  setScriptFlag(FLAG_MOM_ON, false); setMomBalance(0); setWallet(3000)
end

-- Roxanne's line for the player's last Pokemon (#985) slides her picture in over her own Pokemon's sprite
-- buffer and then restores it. With her Pokemon behind a Substitute the doll must stay a doll, in the doll's
-- own colours, until the Substitute breaks. Then a Battle Status round trip, at Mid and at Instant text.
local function behindSub(b)
  local bd = F.r32(F.r32(S.gBattleSpritesDataPtr))
  return (F.r16(bd + b * 4) >> 2) & 1 == 1
end
local function objPalette(n)
  local t = {}
  for i = 0, 15 do t[#t + 1] = string.format("%04X", F.r16(0x05000200 + n * 32 + i * 2)) end
  return table.concat(t, "")
end
local function sceneBossSubstitute()
  -- Text speed 3 is Instant, 1 is Mid.
  for _, speed in ipairs({ 1, 3 }) do
    local tag = speed == 3 and "bosssub instant" or "bosssub"
    setOptions(speed, 1)
    -- Her AI may switch the doll's owner out first, which takes the Substitute with it; that battle is
    -- played to the end and the case is tried again.
    for attempt = 1, 4 do
    clearParty(); weakling(); createMon(SPC.MEW, 100, SWEEPER_MOVES, 0)
    if F.check(tag .. ": Roxanne's battle starts", startRoxanne(tag:gsub(" ", "_"))) then
      local palSub, palAfter, subAfter, statusPal, subBefore
      local r = bossBattle(tag, function(n)
        if n == 1 then foeUses(MV.SUBSTITUTE); return MV.SPLASH end
        if n == 2 then
          subBefore, palSub = behindSub(1), objPalette(1)
          F.shot(tag:gsub(" ", "_") .. "_doll_before")
          foeUses(MV.TACKLE); F.w16(mon(0) + BP.hp, 1)
          return MV.SPLASH
        end
        if n == 3 then
          subAfter, palAfter = behindSub(1), objPalette(1)
          F.shot(tag:gsub(" ", "_") .. "_doll_after_line")
          tour(tag .. " status", { cards = 0 })
          statusPal = objPalette(1)
        end
        foeUses(MV.TACKLE); foeOnOneHp()
        return MV.SWIFT
      end)
      F.L(string.format("  %s: sub %s -> %s pal %s -> %s (after Battle Status %s)", tag, tostring(subBefore), tostring(subAfter),
        tostring(palSub), tostring(palAfter), tostring(statusPal)))
      local switched = not (subBefore and subAfter)
      if switched and attempt < 4 then
        F.L("  " .. tag .. ": the doll's owner left the field, attempt " .. attempt .. " is played out and repeated")
        waitControl(8000)
      else
      F.check(tag .. ": her Pokemon was behind a Substitute when the player's last Pokemon came out", subBefore == true and subAfter == true)
      F.check(tag .. ": the line for the player's last Pokemon showed", countText(r, MINE) == 1, "seen " .. countText(r, MINE))
      F.check(tag .. ": the doll keeps the doll's colours after her line", palSub ~= nil and palSub == palAfter)
      F.check(tag .. ": a Battle Status round trip draws the same doll colours", statusPal == palSub)
      afterWin(tag, r)
      break
      end
    end
    end
  end
  setOptions(3, 1)
end

-- ---------------------------------------------------------------- held item icons after #1054
-- #1054 keeps the icon's sheet and palette registered with the animation until it ends instead of
-- freeing them as soon as the sprite exists. Plays Knock Off, Thief and Covet by the player and by
-- the foes, in a wild single, a wild double and the tag battle beside Steven, with rain falling,
-- the HP percentage up, Instant text, Battle Status opened between turns and A/B mashed through the
-- animations. Every turn: one icon per item that left its holder, each with a picture and a palette,
-- never two at once, and the sheets, palettes, sprites, matrices and heap the turn found.
local RAIN_BITS = 0x7 -- B_WEATHER_RAIN_TEMPORARY | DOWNPOUR | PERMANENT
local function raining() return F.r16(S.gBattleWeather) & RAIN_BITS ~= 0 end
local function itemsNow()
  local t = {}
  for b = 0, F.r8(S.gBattlersCount) - 1 do t[b] = item(b) end
  return t
end
-- One turn. own: the move of each player battler (0, and 2 when the player has it); foe: the move
-- every foe knows; hold: items written first, by battler. Returns the check counts.
local function iconTurn(tag, own, foe, hold, opts)
  opts = opts or {}
  -- Full HP for everyone, and the player's side (the partner too) at its lowest Attack and Sp. Atk,
  -- so nobody faints and the field stays the same from turn to turn. Battle Armor on everyone: a
  -- critical hit ignores the low Attack, and one can knock a foe out or make a Pokemon eat its
  -- Sitrus Berry, and neither shows the item icon.
  for b = 0, F.r8(S.gBattlersCount) - 1 do
    if hp(b) > 0 then F.w16(mon(b) + BP.hp, maxHp(b)) end
    setAbility(b, AB.BATTLE_ARMOR)
    F.w32(mon(b) + BP.status1, 0)
    local low = (b % 2 == 0) and 0 or 6
    F.w8(mon(b) + STAGES_OFF + 1, low); F.w8(mon(b) + STAGES_OFF + 4, low)
  end
  for b, it in pairs(hold) do setItem(b, it) end
  pacifyFoes(foe)
  setMove(0, own[1])
  if own[2] and F.r8(S.gBattlersCount) == 4 and not opts.partner then setMove(2, own[2]) end
  -- Steven's Pokemon still picks its own move, but knows only Splash: its Metal Claw on a foe that
  -- took a Sticky Barb hands the barb back, two icons that leave the item where it started.
  if opts.partner then
    for s = 0, 3 do F.w16(mon(2) + BP.moves + 2 * s, MV.SPLASH); F.w8(mon(2) + BP.pp + s, 30) end
  end
  local itemsBefore = itemsNow()
  local before, m0 = resources(), matrices()
  local rainBefore = raining()
  local faintedBefore = 0
  for b = 0, F.r8(S.gBattlersCount) - 1 do if hp(b) == 0 then faintedBefore = faintedBefore + 1 end end
  local w = iconWatcher(opts.shoot and ("icons_" .. tag) or nil)
  turnKey = "A"
  -- Mashed A and B land only while an animation plays, never on the command menu.
  if opts.mash then
    turnInput = function()
      if F.r8(S.gAnimScriptActive) ~= 0 then
        if rand(2) == 0 then F.press(rand(2) == 0 and "A" or "B", 1 + rand(2)) else F.idle(1) end
        return true
      end
      return false
    end
  end
  local ok = playTurn(w.fn, 5000)
  turnInput, turnKey = nil, nil
  if inInfo() then closeInfo("icons " .. tag) end
  F.idle(20)
  local after, m1 = resources(), matrices()
  local itemsAfter = itemsNow()
  local lost = 0
  for b = 0, F.r8(S.gBattlersCount) - 1 do
    if itemsBefore[b] ~= 0 and itemsAfter[b] == 0 then lost = lost + 1 end
  end
  F.L(string.format("  %s: %s | lost=%d rain=%s | %s", tag, iconStr(w), lost, tostring(raining()), turnText():sub(1, 260)))
  F.check("icons " .. tag .. ": turn completes", ok)
  local moved = {}
  for b = 0, F.r8(S.gBattlersCount) - 1 do moved[#moved + 1] = string.format("b%d %d>%d", b, itemsBefore[b], itemsAfter[b]) end
  if not F.check("icons " .. tag .. ": one icon per item that left its holder, never two at once",
    w.runs == lost and w.max <= 1 and (lost == 0 or w.frames >= 20 * lost),
    iconStr(w) .. " lost=" .. lost .. " items " .. table.concat(moved, " ")) then
    F.L("    turn: " .. turnText())
  end
  local good = true
  for _, px in ipairs(w.pxAll or {}) do if px.inked < 20 or px.colours < 4 then good = false end end
  F.check("icons " .. tag .. ": every icon has a picture and a palette", good and #(w.pxAll or {}) == w.runs, iconStr(w))
  -- The weather icon comes and goes with the rain, so the totals are compared on turns the rain kept.
  local fainted = 0
  for b = 0, F.r8(S.gBattlersCount) - 1 do if hp(b) == 0 then fainted = fainted + 1 end end
  if rainBefore == raining() and fainted == faintedBefore then
    F.check("icons " .. tag .. ": nothing left behind", resSame(before, after) and m0 == m1 and #allIcons() == 0,
      "before " .. resStr(before) .. " m=" .. m0 .. " after " .. resStr(after) .. " m=" .. m1)
  else
    F.check("icons " .. tag .. ": no icon left behind", #allIcons() == 0, "m=" .. m0 .. "/" .. m1)
  end
  if opts.expect and ok then
    F.check("icons " .. tag .. ": an item was taken", lost >= 1, "lost=" .. lost)
  end
  if opts.wildFoe and ok then
    F.check("icons " .. tag .. ": a wild foe takes no item from the player", lost == 0, "lost=" .. lost)
  end
  return ok, lost
end

-- Ends a battle: the foes on 1 HP, every player battler on Swift with no item and full Sp. Atk.
local function endWild(tag)
  for n = 1, 20 do
    if not (inBattle() and anyActionReady()) then break end
    for b = 1, F.r8(S.gBattlersCount) - 1, 2 do if hp(b) > 1 then F.w16(mon(b) + BP.hp, 1) end end
    pacifyFoes(MV.SPLASH)
    for b = 0, F.r8(S.gBattlersCount) - 1, 2 do setMove(b, MV.SWIFT); setItem(b, 0); F.w8(mon(b) + STAGES_OFF + 4, 6) end
    turnKey = "A"
    playTurn(nil, 5000)
    turnKey = nil
    F.L(string.format("  %s end turn %d: %s", tag, n, turnText():sub(1, 200)))
  end
  return waitControl(8000)
end

local function sceneIcons()
  F.idle(tonumber(os.getenv("PW_BUI_SHIFT") or "0")) -- the RNG advances every frame, so this moves every roll
  setOptions(3, 1) -- Instant text
  flag(FLAG_QOL_FOE_HP_PERCENT, true)
  -- Wild single.
  clearParty(); createMon(SPC.MEW, 100, { MV.KNOCK_OFF, MV.THIEF, MV.COVET, MV.RAIN_DANCE }, 0)
  if F.check("icons: wild single starts", startWildHolding(SPC.SNORLAX, 100, IT.LEFTOVERS)) then
    pacifyFoes(MV.SPLASH)
    iconTurn("single_rain", { MV.RAIN_DANCE }, MV.SPLASH, {})
    F.check("icons: rain is falling", raining(), string.format("weather=%04X", F.r16(S.gBattleWeather)))
    F.shot("icons_single_rain")
    local plan = {
      { "own_knock", { MV.KNOCK_OFF }, MV.RAIN_DANCE, { [0] = 0, [1] = IT.LEFTOVERS } },
      { "own_thief", { MV.THIEF }, MV.RAIN_DANCE, { [0] = 0, [1] = IT.SITRUS_BERRY } },
      { "own_covet", { MV.COVET }, MV.RAIN_DANCE, { [0] = 0, [1] = IT.CHOICE_BAND } },
      { "foe_knock", { MV.RAIN_DANCE }, MV.KNOCK_OFF, { [0] = IT.LEFTOVERS, [1] = 0 } },
      { "foe_thief", { MV.RAIN_DANCE }, MV.THIEF, { [0] = IT.SITRUS_BERRY, [1] = 0 } },
      { "foe_covet", { MV.RAIN_DANCE }, MV.COVET, { [0] = IT.CHOICE_BAND, [1] = 0 } },
    }
    for round = 1, 3 do
      for i, p in ipairs(plan) do
        local tag = "single_" .. p[1] .. "_r" .. round
        iconTurn(tag, p[2], p[3], p[4], { mash = round == 2, shoot = round == 1, expect = p[1]:sub(1, 3) == "own", wildFoe = p[1]:sub(1, 3) == "foe" })
        if round == 3 and i % 2 == 0 then tour("icons_" .. tag .. "_status", { cards = 2, rows = 2 }) end
      end
    end
    F.check("icons: the single field returns", endWild("single"))
  end
  -- Wild double, the HP numbers shown with Start.
  clearParty(); createMon(SPC.MEW, 100, { MV.KNOCK_OFF, MV.THIEF, MV.COVET, MV.RAIN_DANCE }, 0)
  createMon(SPC.SNORLAX, 100, { MV.KNOCK_OFF, MV.THIEF, MV.COVET, MV.RAIN_DANCE }, 0)
  if F.check("icons: wild double starts", startWildHolding(SPC.CHANSEY, 100, IT.LEFTOVERS, SPC.BLISSEY, 100, IT.SITRUS_BERRY)) then
    pacifyFoes(MV.SPLASH)
    F.press("Start", 2); F.idle(30)
    F.check("icons: doubles show the percentage", hpFlags() == "1111", hpFlags())
    iconTurn("double_rain", { MV.RAIN_DANCE, MV.SPLASH }, MV.SPLASH, {})
    local plan = {
      { "own_knock", { MV.KNOCK_OFF, MV.KNOCK_OFF }, MV.RAIN_DANCE, { [0] = 0, [1] = IT.LEFTOVERS, [2] = 0, [3] = IT.SITRUS_BERRY } },
      { "own_thief_covet", { MV.THIEF, MV.COVET }, MV.RAIN_DANCE, { [0] = 0, [1] = IT.CHOICE_BAND, [2] = 0, [3] = IT.TM01 } },
      { "foe_knock", { MV.RAIN_DANCE, MV.SPLASH }, MV.KNOCK_OFF, { [0] = IT.LEFTOVERS, [1] = 0, [2] = IT.STICKY_BARB, [3] = 0 } },
      { "foe_thief", { MV.RAIN_DANCE, MV.SPLASH }, MV.THIEF, { [0] = IT.SITRUS_BERRY, [1] = 0, [2] = IT.ORAN_BERRY, [3] = 0 } },
      { "foe_covet", { MV.RAIN_DANCE, MV.SPLASH }, MV.COVET, { [0] = IT.CHOICE_BAND, [1] = 0, [2] = IT.LEFTOVERS, [3] = 0 } },
    }
    for round = 1, 2 do
      for _, p in ipairs(plan) do
        local tag = "double_" .. p[1] .. "_r" .. round
        iconTurn(tag, p[2], p[3], p[4], { mash = round == 2, shoot = round == 1, expect = p[1]:sub(1, 3) == "own", wildFoe = p[1]:sub(1, 3) == "foe" })
      end
      tour("icons_double_status_r" .. round, { cards = 4, rows = 1 })
    end
    F.check("icons: the percentage is still drawn", hpFlags() == "1111", hpFlags())
    F.check("icons: the double field returns", endWild("double"))
  end
  -- The tag battle beside Steven: two trainers, a partner acting on its own.
  clearParty(); createMon(SPC.MEW, 100, { MV.KNOCK_OFF, MV.THIEF, MV.COVET, MV.RAIN_DANCE }, 0)
  createMon(SPC.SNORLAX, 100, { MV.SPLASH, MV.TACKLE, 45, 39 }, 0); createMon(SPC.CHANSEY, 100, { MV.SPLASH, MV.TACKLE, 45, 39 }, 0)
  F.dbg(); F.sel(0); F.sel(11)
  local menu = false
  for _ = 1, 600 do
    if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then menu = true; break end
    F.idle(1)
  end
  if not F.check("icons: the half-party screen opens", menu) then F.bOut(6); flag(FLAG_QOL_FOE_HP_PERCENT, false); return end
  F.idle(60)
  for slot = 1, 3 do
    F.press("A", 2); F.idle(30); F.press("A", 2); F.idle(40)
    if slot < 3 then F.press("Down", 2); F.idle(20) end
  end
  F.press("Start", 2)
  local started = false
  for i = 1, 4000 do
    if inBattle() and F.r8(S.gBattlersCount) >= 4 and anyActionReady() then F.idle(30); started = true; break end
    if F.reportCrash("icons multi start") then break end
    if i % 20 == 0 then F.press("A", 2) end
    F.idle(1)
  end
  if F.check("icons: the battle beside Steven starts", started and F.battleFlags() & 0x400000 ~= 0, string.format("flags=%08X", F.battleFlags())) then
    F.press("Start", 2); F.idle(30)
    iconTurn("multi_rain", { MV.RAIN_DANCE }, MV.SPLASH, {}, { partner = true })
    F.check("icons: rain is falling beside Steven", raining(), string.format("weather=%04X", F.r16(S.gBattleWeather)))
    local plan = {
      { "own_knock", { MV.KNOCK_OFF }, MV.RAIN_DANCE, { [0] = 0, [1] = IT.LEFTOVERS, [3] = IT.SITRUS_BERRY } },
      { "own_thief", { MV.THIEF }, MV.RAIN_DANCE, { [0] = 0, [1] = IT.CHOICE_BAND, [3] = IT.CHOICE_BAND } },
      { "own_covet", { MV.COVET }, MV.RAIN_DANCE, { [0] = 0, [1] = IT.TM01, [3] = IT.TM01 } },
      { "foe_knock", { MV.RAIN_DANCE }, MV.KNOCK_OFF, { [0] = IT.LEFTOVERS, [1] = 0, [2] = IT.SITRUS_BERRY, [3] = 0 } },
      { "foe_thief", { MV.RAIN_DANCE }, MV.THIEF, { [0] = IT.SITRUS_BERRY, [1] = 0, [2] = IT.LEFTOVERS, [3] = 0 } },
      { "foe_covet", { MV.RAIN_DANCE }, MV.COVET, { [0] = IT.CHOICE_BAND, [1] = 0, [2] = IT.STICKY_BARB, [3] = 0 } },
    }
    for round = 1, 2 do
      for _, p in ipairs(plan) do
        local tag = "multi_" .. p[1] .. "_r" .. round
        iconTurn(tag, p[2], p[3], p[4], { partner = true, mash = round == 2, shoot = round == 1, expect = p[1]:sub(1, 3) == "own" or p[1] == "foe_knock" })
        if not (inBattle() and anyActionReady()) then break end
      end
      -- A fainted foe with no replacement leaves a blank card that the tour cannot walk.
      local blank = false
      for b = 1, 3, 2 do if hp(b) == 0 then blank = true end end
      if inBattle() and anyActionReady() then tour("icons_multi_status_r" .. round, { cards = blank and 0 or 4, rows = 1 }) end
    end
    F.shot("icons_multi_end")
    F.check("icons: control returns after the tag battle", endWild("multi") and not F.reportCrash("icons multi end"))
    F.check("icons: the tag battle was won", F.outcome() == 1, "outcome=" .. F.outcome())
    F.check("icons: the party came back in full", F.r8(S.gPartiesCount) == 3, "count=" .. F.r8(S.gPartiesCount))
  end
  flag(FLAG_QOL_FOE_HP_PERCENT, false)
end

-- ---------------------------------------------------------------- stress pass 13: HP display sync
-- A move that sets HP without a damage step must still leave the box saying what the HP is: the bar,
-- the player's HP numbers and the opposing percentage (#984).
local SPRITE_DATA = 0x2E
local function sprData(id, n) return F.r16(S.gSprites + id * S.Sprite.stride + SPRITE_DATA + 2 * n) end
local function sprTile(id) return F.r16(S.gSprites + id * S.Sprite.stride + 4) & 0x3FF end
local function tileSum(tn, first, count)
  local sum = 0
  for t = first, first + count - 1 do
    for w = 0, 7 do sum = (sum * 31 + F.r32(0x06010000 + (tn + t) * 32 + w * 4)) & 0x7FFFFFFF end
  end
  return sum
end
local function hbox(b) return F.r8(S.gHealthboxSpriteIds + b) end
local function boxUp(b)
  local f = F.r8(S.gSprites + hbox(b) * S.Sprite.stride + S.Sprite.inUse)
  return f & 1 ~= 0 and f & 4 == 0
end
local function barSum(b) return tileSum(sprTile(sprData(hbox(b), 5)), 2, 6) end
-- The player's numbers are printed across the box's two halves.
local function numSum(b)
  local hb = hbox(b)
  return (tileSum(sprTile(hb), 0, 32) * 7 + tileSum(sprTile(F.r16(S.gSprites + hb * S.Sprite.stride + 6)), 0, 32)) & 0x7FFFFFFF
end
local function hudSum(b) if b % 2 == 1 then return pctSum(b) end return numSum(b) end

local MV2 = { FINAL_GAMBIT = 515, MISTY_EXPLOSION = 730, MIND_BLOWN = 673, STEEL_BEAM = 724, PAIN_SPLIT = 220,
  BELLY_DRUM = 187, CLANGOROUS_SOUL = 703, FILLET_AWAY = 796, STRUGGLE = 165, HEALING_WISH = 361, LUNAR_DANCE = 461 }
-- side: whose move it is (0 the player, 1 the wild foe). faint: the user faints from it.
local HPSYNC_CASES = {
  { name = "foe final_gambit", side = 1, move = MV2.FINAL_GAMBIT, faint = true },
  { name = "player final_gambit", side = 0, move = MV2.FINAL_GAMBIT, faint = true },
  { name = "player misty_explosion", side = 0, move = MV2.MISTY_EXPLOSION, faint = true },
  { name = "player healing_wish", side = 0, move = MV2.HEALING_WISH, faint = true },
  { name = "player lunar_dance", side = 0, move = MV2.LUNAR_DANCE, faint = true },
  { name = "player destiny_bond victim", side = 0, move = MV.TACKLE, faint = true, victim = true },
  { name = "foe mind_blown", side = 1, move = MV2.MIND_BLOWN },
  { name = "player mind_blown", side = 0, move = MV2.MIND_BLOWN, foeLevel = 100 },
  { name = "foe steel_beam", side = 1, move = MV2.STEEL_BEAM },
  { name = "player steel_beam", side = 0, move = MV2.STEEL_BEAM, foeLevel = 100 },
  { name = "foe pain_split", side = 1, move = MV2.PAIN_SPLIT, foeHp = 10 },
  { name = "player pain_split", side = 0, move = MV2.PAIN_SPLIT, foeHp = 10 },
  { name = "foe curse", side = 1, move = MV.CURSE, ghost = true },
  { name = "player curse", side = 0, move = MV.CURSE, ghost = true },
  { name = "foe belly_drum", side = 1, move = MV2.BELLY_DRUM },
  { name = "player belly_drum", side = 0, move = MV2.BELLY_DRUM },
  { name = "foe substitute", side = 1, move = MV.SUBSTITUTE },
  { name = "player substitute", side = 0, move = MV.SUBSTITUTE },
  { name = "foe clangorous_soul", side = 1, move = MV2.CLANGOROUS_SOUL },
  { name = "player clangorous_soul", side = 0, move = MV2.CLANGOROUS_SOUL },
  { name = "foe fillet_away", side = 1, move = MV2.FILLET_AWAY },
  { name = "player fillet_away", side = 0, move = MV2.FILLET_AWAY },
  { name = "foe struggle", side = 1, move = MV2.STRUGGLE },
  { name = "player struggle", side = 0, move = MV2.STRUGGLE, foeLevel = 100 },
}
local function sceneHpSync()
  flag(FLAG_QOL_FOE_HP_PERCENT, true)
  for _, c in ipairs(HPSYNC_CASES) do
    local tag, b = "hpsync " .. c.name, c.side
    clearParty()
    createMon(c.ghost and SPC.GENGAR or SPC.BLISSEY, 100, { MV.SPLASH, MV.TACKLE, MV.SWIFT, MV.PROTECT }, 0)
    createMon(SPC.CHANSEY, 100, { MV.SPLASH, MV.TACKLE, MV.SWIFT, MV.PROTECT }, 0)
    if F.check(tag .. ": wild battle starts", startWild(c.ghost and SPC.GENGAR or SPC.SNORLAX, c.foeLevel or (c.ghost and 60 or 30))) then
      setItem(1, 0)
      if c.foeHp then foeHp(1, c.foeHp, tag) end
      if c.victim then
        -- Destiny Bond: the foe bonds on one turn, and the player's Tackle knocks it out on the next, which
        -- takes the player's Pokemon down with it.
        pacifyFoes(MV.DESTINY_BOND); setMove(0, MV.SPLASH); playTurn()
        F.w16(mon(1) + BP.hp, 1)
      else
        pacifyFoes(b == 1 and c.move or MV.SPLASH)
      end
      local hp0, bar0, hud0 = hp(b), barSum(b), hudSum(b)
      local last, zeroFrames, fullBar, fullHud = nil, 0, 0, 0
      local watch = function(i)
        -- The faint clears the box's tiles before it hides it, so a blank box is not a reading.
        if inBattle() and boxUp(b) and barSum(b) ~= 0 and hudSum(b) ~= 0 then
          last = { hp = hp(b), bar = barSum(b), hud = hudSum(b) }
          if hp(b) == 0 then
            zeroFrames = zeroFrames + 1
            if last.bar == bar0 then fullBar = fullBar + 1 end
            if last.hud == hud0 then fullHud = fullHud + 1 end
            if zeroFrames == 2 then F.shot(tag:gsub(" ", "_") .. "_zero") end
          end
        end
      end
      setMove(0, b == 0 and c.move or MV.SPLASH)
      local ok = playTurn(watch)
      F.L(string.format("  %s: hp %d -> %s, bar %08X -> %s, hud %08X -> %s, zeroFrames=%d | %s", tag, hp0,
        last and tostring(last.hp) or "-", bar0, last and string.format("%08X", last.bar) or "-", hud0,
        last and string.format("%08X", last.hud) or "-", zeroFrames, turnText():sub(1, 160)))
      F.L(string.format("  %s: frames at 0 HP with the full bar %d, with the full-HP %s %d", tag, fullBar,
        b == 0 and "numbers" or "percentage", fullHud))
      if c.faint then
        F.check(tag .. ": the user's box showed 0 HP before the faint", last ~= nil and last.hp == 0 and zeroFrames > 0)
        F.check(tag .. ": no frame shows the full bar at 0 HP", fullBar == 0, fullBar .. " frames")
        F.check(tag .. ": no frame shows the full-HP " .. (b == 0 and "numbers" or "percentage") .. " at 0 HP",
          fullHud == 0, fullHud .. " frames")
      else
        F.check(tag .. ": the move changed the user's HP", ok and hp(b) ~= hp0 and hp(b) > 0, hp0 .. " -> " .. hp(b))
        -- Battle Status rebuilds both boxes from the real HP; what showed before must match it.
        local s1 = { barSum(0), hudSum(0), barSum(1), hudSum(1) }
        F.shot(tag:gsub(" ", "_") .. "_after")
        if openInfo(tag) and closeInfo(tag) then
          local s2 = { barSum(0), hudSum(0), barSum(1), hudSum(1) }
          F.check(tag .. ": the player's bar matches its HP", s1[1] == s2[1])
          F.check(tag .. ": the player's HP numbers match its HP", s1[2] == s2[2])
          F.check(tag .. ": the foe's bar matches its HP", s1[3] == s2[3])
          F.check(tag .. ": the foe's percentage matches its HP", s1[4] == s2[4])
        else F.check(tag .. ": Battle Status round trip", false) end
        runAway()
      end
      F.check(tag .. ": control returns", waitControl(8000) and not F.reportCrash(tag))
    end
  end
  flag(FLAG_QOL_FOE_HP_PERCENT, false)
end

-- ---------------------------------------------------------------- stress pass 14: the rest of the self-KO paths
-- #1055 made the controller redraw every side's HP text when a bar empties in one step, and #1060
-- drained Final Gambit's user through the passive update. Their neighbours are the other ways a
-- Pokemon's HP reaches 0 with no damage step on it: recoil, Life Orb, the target's Rocky Helmet,
-- Rough Skin and Aftermath, Perish Song, Destiny Bond on the foe's side, and the two instant drops in
-- a double battle. Each box must drain, and a battler the move leaves alive must not read a drained
-- box (Final Gambit into a Ghost, into Protect, and from behind the user's own Substitute).
function sceneHpSync2()
  local MV4 = { FINAL_GAMBIT = 515, DOUBLE_EDGE = 38, BRAVE_BIRD = 413, HEAD_SMASH = 457 }
  local IT4 = { LIFE_ORB = 479, ROCKY_HELMET = 496 }
  local AB4 = { ROUGH_SKIN = 24, NO_GUARD = 99, AFTERMATH = 106 }

  -- Sets a battler's HP in the battle and in its party slot, then redraws both boxes through Battle Status.
  local function setHp(b, value, tag)
    F.w16(mon(b) + BP.hp, value)
    local slot = F.r16(S.gBattlerPartyIndexes + 2 * b)
    F.w16(S.gParties + ((b % 2 == 0 and 0 or 6) + slot) * S.Pokemon.size + S.Pokemon.hp, value)
    if not openInfo(tag) then return false end
    return closeInfo(tag)
  end

  local function sideName(b) return (b % 2 == 0 and "player" or "foe") .. (b > 1 and " right" or "") end

  -- setMove writes slot 0 only and the AI then picks among the other three, so a foe that must use
  -- one move needs every slot.
  local function forceMoves(b, moveId)
    for s = 0, 3 do F.w16(mon(b) + BP.moves + 2 * s, moveId); F.w8(mon(b) + BP.pp + s, 30) end
  end
  -- endWild() ends a battle with Swift, which a Ghost is immune to. Same shape, with the move named.
  local function endWildWith(tag, moveId)
    for n = 1, 20 do
      if not (inBattle() and anyActionReady()) then break end
      for b = 1, F.r8(S.gBattlersCount) - 1, 2 do if hp(b) > 1 then F.w16(mon(b) + BP.hp, 1) end end
      pacifyFoes(MOVE_SPLASH)
      for b = 0, F.r8(S.gBattlersCount) - 1, 2 do forceMoves(b, moveId); setItem(b, 0) end
      turnKey = "A"; playTurn(nil, 5000); turnKey = nil
      F.L(string.format("  %s end turn %d: %s", tag, n, turnText():sub(1, 160)))
    end
    return waitControl(8000)
  end
  -- A case that sets up on top of a battle another case left open proves nothing (pass 13, #1064).
  local function freeField(tag)
    if F.ow() then return true end
    F.L("  " .. tag .. ": the field was not free, cb2=" .. string.format("%08X", F.cb2()))
    F.check(tag .. ": starts on a free field", false)
    return false
  end

  -- Watches the named boxes every frame of a turn: what they read, and whether they still read what they
  -- read before the move once the battler is at 0 HP.
  local function watchBoxes(list)
    local ref, st = {}, {}
    for _, b in ipairs(list) do
      ref[b] = { bar = barSum(b), hud = hudSum(b), hp = hp(b) }
      st[b] = { zero = 0, oldBar = 0, oldHud = 0, last = nil }
    end
    return st, ref, function()
      if not inBattle() then return end
      for _, b in ipairs(list) do
        -- The faint blanks the box's tiles before it hides it, so a blank box is not a reading.
        if boxUp(b) and barSum(b) ~= 0 and hudSum(b) ~= 0 then
          local s = st[b]
          s.last = { hp = hp(b), bar = barSum(b), hud = hudSum(b) }
          if s.last.hp == 0 then
            s.zero = s.zero + 1
            if s.last.bar == ref[b].bar then s.oldBar = s.oldBar + 1 end
            if s.last.hud == ref[b].hud then s.oldHud = s.oldHud + 1 end
          end
        end
      end
    end
  end

  local function reportBoxes(tag, list, st, ref)
    for _, b in ipairs(list) do
      local s, who = st[b], sideName(b)
      F.L(string.format("  %s [%s b%d]: hp %d -> %s, bar %08X -> %s, zeroFrames=%d oldBar=%d oldHud=%d", tag,
        who, b, ref[b].hp, s.last and tostring(s.last.hp) or "-", ref[b].bar,
        s.last and string.format("%08X", s.last.bar) or "-", s.zero, s.oldBar, s.oldHud))
      F.check(tag .. ": " .. who .. "'s box showed 0 HP before the faint", s.zero > 0, "zeroFrames=" .. s.zero)
      F.check(tag .. ": " .. who .. " never keeps its old bar at 0 HP", s.oldBar == 0, s.oldBar .. " frames")
      F.check(tag .. ": " .. who .. " never keeps its old " .. (b % 2 == 0 and "numbers" or "percentage")
        .. " at 0 HP", s.oldHud == 0, s.oldHud .. " frames")
    end
  end

  -- side: whose move it is. watch: the boxes to read. userHp/foeHp2: HP set before the move.
  local HPSYNC2_CASES = {
    { name = "player double_edge recoil", side = 0, move = MV4.DOUBLE_EDGE, hp0 = 10, watch = { 0 } },
    { name = "player brave_bird recoil", side = 0, move = MV4.BRAVE_BIRD, hp0 = 10, watch = { 0 } },
    -- Head Smash has 80 accuracy. Force a hit so this case always tests a recoil faint.
    { name = "player head_smash recoil", side = 0, move = MV4.HEAD_SMASH, hp0 = 10, ability0 = AB4.NO_GUARD, watch = { 0 } },
    { name = "foe double_edge recoil", side = 1, move = MV4.DOUBLE_EDGE, hp1 = 10, foeLevel = 100, watch = { 1 } },
    { name = "player life_orb", side = 0, move = MV.TACKLE, hp0 = 20, item0 = IT4.LIFE_ORB, watch = { 0 } },
    { name = "foe life_orb", side = 1, move = MV.TACKLE, hp1 = 20, item1 = IT4.LIFE_ORB, foeLevel = 100, watch = { 1 } },
    { name = "foe rocky_helmet", side = 1, move = MV.TACKLE, hp1 = 20, item0 = IT4.ROCKY_HELMET, foeLevel = 100, watch = { 1 } },
    { name = "foe rough_skin", side = 1, move = MV.TACKLE, hp1 = 20, ability0 = AB4.ROUGH_SKIN, foeLevel = 100, watch = { 1 } },
    { name = "aftermath both", side = 1, move = MV.TACKLE, hp0 = 1, hp1 = 40, ability0 = AB4.AFTERMATH,
      foeLevel = 100, watch = { 0, 1 } },
    -- The bond ends when its user moves again, so the foe needs the priority move to strike first.
    { name = "foe destiny_bond victim", side = 1, move = MV.QUICK_ATTACK, bondFirst = true, watch = { 0, 1 } },
  }

  local function hpSync2Case(c)
    local tag = "hpsync2 " .. c.name
    if not freeField(tag) then return end
    clearParty()
    createMon(SPC.BLISSEY, 100, { MV.SPLASH, MV.TACKLE, MV.SWIFT, MV.PROTECT }, 0)
    createMon(SPC.CHANSEY, 100, { MV.SPLASH, MV.TACKLE, MV.SWIFT, MV.PROTECT }, 0)
    if not F.check(tag .. ": wild battle starts", startWild(SPC.SNORLAX, c.foeLevel or 30)) then return end
    setItem(1, 0)
    if c.item0 then setItem(0, c.item0) end
    if c.item1 then setItem(1, c.item1) end
    if c.ability0 then setAbility(0, c.ability0) end
    pacifyFoes(c.side == 1 and c.move or MOVE_SPLASH)
    if c.bondFirst then
      -- The player's Pokemon bonds, the foe knocks it out, and the bond takes the foe with it.
      setMove(0, MV.DESTINY_BOND); pacifyFoes(MOVE_SPLASH); playTurn()
      pacifyFoes(c.move); setHp(0, 1, tag); setHp(1, 30, tag)
    else
      if c.hp0 then setHp(0, c.hp0, tag) end
      if c.hp1 then setHp(1, c.hp1, tag) end
    end
    local st, ref, watch = watchBoxes(c.watch)
    setMove(0, c.side == 0 and c.move or MOVE_SPLASH)
    playTurn(watch, 5000)
    F.L("  " .. tag .. ": " .. turnText():sub(1, 200))
    reportBoxes(tag, c.watch, st, ref)
    F.check(tag .. ": control returns", endWild(tag) and not F.reportCrash(tag))
  end

  -- Perish Song: both sides run out on the same turn and faint with no damage step at all.
  local function hpSync2Perish()
    local tag = "hpsync2 perish_song"
    if not freeField(tag) then return end
    clearParty()
    createMon(SPC.BLISSEY, 100, { MV.PERISH_SONG, MV.SPLASH, MV.SWIFT, MV.PROTECT }, 0)
    createMon(SPC.CHANSEY, 100, { MV.SPLASH, MV.TACKLE, MV.SWIFT, MV.PROTECT }, 0)
    if not F.check(tag .. ": wild battle starts", startWild(SPC.SNORLAX, 30)) then return end
    setItem(1, 0); pacifyFoes(MOVE_SPLASH)
    setMove(0, MV.PERISH_SONG); playTurn()
    setMove(0, MOVE_SPLASH)
    for turn = 1, 2 do
      if not (inBattle() and anyActionReady()) then break end
      playTurn()
      F.L(string.format("  %s turn %d: %s", tag, turn, turnText():sub(1, 160)))
    end
    if F.check(tag .. ": both sides are still up on the last count", inBattle() and anyActionReady()
      and hp(0) > 0 and hp(1) > 0, string.format("hp %d/%d", hp(0), hp(1))) then
      local st, ref, watch = watchBoxes({ 0, 1 })
      playTurn(watch, 6000)
      F.L("  " .. tag .. ": " .. turnText():sub(1, 200))
      reportBoxes(tag, { 0, 1 }, st, ref)
    end
    F.check(tag .. ": control returns", waitControl(8000) and not F.reportCrash(tag))
  end

  -- Memento and Explosion empty the user's bar in one step. BattleComboStress plays them in a wild
  -- single; in a double the other three boxes are up beside the one that drops.
  local function hpSync2Doubles()
    for _, c in ipairs({ { "memento", MV.MEMENTO }, { "explosion", MV.EXPLOSION } }) do
      local tag = "hpsync2 double " .. c[1]
      if not freeField(tag) then return end
      clearParty()
      createMon(SPC.BLISSEY, 100, { MV.SPLASH, MV.TACKLE, MV.SWIFT, MV.PROTECT }, 0)
      createMon(SPC.CHANSEY, 100, { MV.SPLASH, MV.TACKLE, MV.SWIFT, MV.PROTECT }, 0)
      createMon(SPC.SNORLAX, 100, { MV.SPLASH, MV.TACKLE, MV.SWIFT, MV.PROTECT }, 0)
      if F.check(tag .. ": wild double starts", startWild(SPC.SNORLAX, 5, SPC.SNORLAX, 5)) then
        setItem(1, 0); setItem(3, 0)
        pacifyFoes(MOVE_SPLASH); forceMoves(1, c[2])
        F.press("Start", 2); F.idle(30)
        F.check(tag .. ": all four boxes read out", hpFlags() == "1111", hpFlags())
        local st, ref, watch = watchBoxes({ 1 })
        forceMoves(0, MOVE_SPLASH); forceMoves(2, MOVE_SPLASH)
        -- Explosion can take both foes out and end the battle, after which gBattleMons is cleared,
        -- so the player's pair is read on the last frame the battle was live.
        local live = { hp(0), hp(2) }
        playTurn(function(i)
          watch(i)
          -- The battle ends with gBattleMons zeroed while the callback is still the battle's, so a
          -- reading only counts while the box still knows a maximum.
          if inBattle() and maxHp(0) > 0 and maxHp(2) > 0 then live = { hp(0), hp(2) } end
        end, 6000)
        F.L("  " .. tag .. ": " .. turnText():sub(1, 200))
        F.shot(tag:gsub(" ", "_"))
        reportBoxes(tag, { 1 }, st, ref)
        F.check(tag .. ": the player's pair is still alive", live[1] > 0 and live[2] > 0,
          string.format("hp %d/%d", live[1], live[2]))
        F.check(tag .. ": control returns", endWild(tag) and not F.reportCrash(tag))
      end
    end
  end

  -- Final Gambit when the move does not land. The user keeps its HP, so neither box may read the drain,
  -- and both must agree with what a Battle Status round trip redraws from the real HP.
  local GAMBIT_CASES = {
    { name = "ghost", foe = SPC.GENGAR, live = true },
    { name = "protect", foe = SPC.SNORLAX, foeMove = MV.PROTECT, live = true },
    { name = "behind_substitute", foe = SPC.SNORLAX, sub = true, live = false },
  }
  local function hpSync2Gambit()
    for _, c in ipairs(GAMBIT_CASES) do
      local tag = "hpsync2 gambit " .. c.name
      if not freeField(tag) then return end
      clearParty()
      createMon(SPC.BLISSEY, 100, { MV4.FINAL_GAMBIT, MV.SUBSTITUTE, MV.PSYCHIC, MV.PROTECT }, 0)
      createMon(SPC.CHANSEY, 100, { MV.SPLASH, MV.TACKLE, MV.PSYCHIC, MV.PROTECT }, 0)
      if F.check(tag .. ": wild battle starts", startWild(c.foe, 50)) then
        setItem(1, 0); pacifyFoes(c.foeMove or MOVE_SPLASH)
        if c.sub then
          setMove(0, MV.SUBSTITUTE); playTurn()
          F.check(tag .. ": the Substitute is up", battleText():find("SUBSTITUTE", 1, true) ~= nil
            or hp(0) < maxHp(0), string.format("hp %d/%d", hp(0), maxHp(0)))
        end
        local before = hp(0)
        local st, ref, watch = watchBoxes({ 0 })
        setMove(0, MV4.FINAL_GAMBIT)
        playTurn(watch, 6000)
        F.L(string.format("  %s: hp %d -> %d, zeroFrames=%d oldBar=%d oldHud=%d | %s", tag, before, hp(0),
          st[0].zero, st[0].oldBar, st[0].oldHud, turnText():sub(1, 180)))
        F.shot(tag:gsub(" ", "_"))
        if c.live then
          F.check(tag .. ": Final Gambit left its user standing", hp(0) == before,
            string.format("%d -> %d", before, hp(0)))
          F.check(tag .. ": no frame drew the user at 0 HP", st[0].zero == 0, st[0].zero .. " frames")
          local s1 = { barSum(0), hudSum(0), barSum(1), hudSum(1) }
          if openInfo(tag) and closeInfo(tag) then
            local s2 = { barSum(0), hudSum(0), barSum(1), hudSum(1) }
            F.check(tag .. ": the player's bar matches its HP", s1[1] == s2[1])
            F.check(tag .. ": the player's HP numbers match its HP", s1[2] == s2[2])
            F.check(tag .. ": the foe's bar matches its HP", s1[3] == s2[3])
            F.check(tag .. ": the foe's percentage matches its HP", s1[4] == s2[4])
          else F.check(tag .. ": Battle Status round trip", false) end
        else
          reportBoxes(tag, { 0 }, st, ref)
        end
        -- A Ghost is immune to endWild()'s Swift, so this teardown names a move that reaches it.
        F.check(tag .. ": control returns", endWildWith(tag, MV.PSYCHIC) and not F.reportCrash(tag))
      end
    end
  end

  local function runAll()
    flag(FLAG_QOL_FOE_HP_PERCENT, true)
    for _, c in ipairs(HPSYNC2_CASES) do hpSync2Case(c) end
    hpSync2Perish()
    hpSync2Doubles()
    hpSync2Gambit()
    flag(FLAG_QOL_FOE_HP_PERCENT, false)
  end
  runAll()
end

local P8 = {}
-- ---------------------------------------------------------------- stress pass 14: knockout edges
-- Knockouts that do not come from an ordinary damage step, and the two moves that sit on an exact
-- HP threshold. Every case asserts the box agrees with the HP it is standing on: the bar, the
-- player's HP numbers and the opposing percentage, read every frame and again through a Battle
-- Status round trip, which rebuilds both boxes from the real HP.
P8.MV3 = { ENDEAVOR = 283, COUNTER = 68, MIRROR_COAT = 243, DOUBLE_EDGE = 38, SELF_DESTRUCT = 120, TOXIC = 92 }
P8.IT3 = { LIFE_ORB = 479 }
P8.SWEEP4 = { MV.SPLASH, MV.TACKLE, MV.SWIFT, MV.PROTECT }

-- Writes a battler's HP in the battle and in the party slot it came from, so a redraw reads the same
-- number the box should already be showing.
function P8.setBattlerHp(b, v)
  F.w16(mon(b) + BP.hp, v)
  local slot = F.r16(S.gBattlerPartyIndexes + 2 * b)
  local base = (b % 2 == 0) and 0 or 6
  F.w16(S.gParties + (base + slot) * S.Pokemon.size + S.Pokemon.hp, v)
end
function P8.redraw(tag) return openInfo(tag) and closeInfo(tag) end
function P8.flagGet(n)
  return F.r8(F.sb1() + S.SaveBlock1.flags + n // 8) & (1 << (n % 8)) ~= 0
end
-- Counts the frames a battler's box spent at 0 HP still showing the bar and the HP readout it had
-- before the turn. The faint blanks the box's tiles before it hides it, so a blank box is no reading.
function P8.hudWatcher(b)
  local w = { zero = 0, fullBar = 0, fullHud = 0, bar0 = barSum(b), hud0 = hudSum(b), hp0 = hp(b) }
  w.fn = function()
    -- The faint blanks the box before it hides it, and in doubles with the numbers up the bar is
    -- legitimately blank, so the readout alone says the box is drawn.
    if inBattle() and boxUp(b) and hudSum(b) ~= 0 then
      w.last = { hp = hp(b), bar = barSum(b), hud = hudSum(b) }
      if hp(b) == 0 then
        w.zero = w.zero + 1
        -- A blank reading before the turn is no value to go stale.
        if w.bar0 ~= 0 and w.last.bar == w.bar0 then w.fullBar = w.fullBar + 1 end
        if w.hud0 ~= 0 and w.last.hud == w.hud0 then w.fullHud = w.fullHud + 1 end
      end
    end
  end
  return w
end
function P8.hudStr(b, w)
  return string.format("hp %d -> %s, bar %08X -> %s, hud %08X -> %s, frames at 0 HP %d (full bar %d, full readout %d)",
    w.hp0, w.last and tostring(w.last.hp) or "-", w.bar0, w.last and string.format("%08X", w.last.bar) or "-",
    w.hud0, w.last and string.format("%08X", w.last.hud) or "-", w.zero, w.fullBar, w.fullHud)
end
function P8.checkDrained(tag, b, w)
  F.L("  " .. tag .. ": " .. P8.hudStr(b, w))
  local what = b % 2 == 1 and "percentage" or "HP numbers"
  F.check(tag .. ": the box showed 0 HP before the faint", w.last ~= nil and w.last.hp == 0 and w.zero > 0)
  F.check(tag .. ": no frame shows the bar it had at 0 HP", w.fullBar == 0, w.fullBar .. " frames")
  F.check(tag .. ": no frame shows the " .. what .. " it had at 0 HP", w.fullHud == 0, w.fullHud .. " frames")
end
-- Both boxes must already match the real HP: a Battle Status round trip rebuilds them and may not
-- change a thing.
function P8.checkBoxesMatch(tag)
  local s1 = { barSum(0), hudSum(0), barSum(1), hudSum(1) }
  if not P8.redraw(tag) then F.check(tag .. ": Battle Status round trip", false); return end
  local s2 = { barSum(0), hudSum(0), barSum(1), hudSum(1) }
  F.check(tag .. ": the player's bar matches its HP", s1[1] == s2[1])
  F.check(tag .. ": the player's HP numbers match its HP", s1[2] == s2[2])
  F.check(tag .. ": the foe's bar matches its HP", s1[3] == s2[3])
  F.check(tag .. ": the foe's percentage matches its HP", s1[4] == s2[4])
end

function P8.sceneKoEdge()
  flag(FLAG_QOL_FOE_HP_PERCENT, true)

  -- The player's own Destiny Bond. The foe knocks the player's Pokemon out and the bond takes the
  -- foe with it from full HP, with no damage step: the foe's bar and percentage must drain.
  do
    local tag = "koedge own_destiny_bond"
    clearParty()
    createMon(SPC.BLISSEY, 100, { MV.DESTINY_BOND, MV.SPLASH, MV.TACKLE, MV.PROTECT }, 0)
    createMon(SPC.CHANSEY, 100, P8.SWEEP4, 0)
    if F.check(tag .. ": wild battle starts", startWild(SPC.SNORLAX, 30)) then
      -- The bond is set and cashed in on one turn: the player's Pokemon is faster, so it bonds and
      -- then goes down to the Tackle behind it. A bond set a turn earlier is cleared by its own move.
      setItem(1, 0); pacifyFoes(MV.TACKLE)
      P8.setBattlerHp(0, 1); P8.redraw(tag)
      local w = P8.hudWatcher(1)
      setMove(0, MV.DESTINY_BOND)
      playTurn(w.fn, 8000)
      P8.checkDrained(tag, 1, w)
      F.L("  " .. tag .. ": " .. turnText():sub(1, 200))
      F.check(tag .. ": the bond took the foe down", turnText():find("took its attacker down", 1, true) ~= nil)
      F.check(tag .. ": control returns", waitControl(9000) and not F.reportCrash(tag))
      F.check(tag .. ": the player won", F.outcome() == 1, "outcome=" .. F.outcome())
    end
  end

  -- Endeavor sets the target's HP to the user's with no bar to drain from a damage roll.
  for _, side in ipairs({ 0, 1 }) do
    local tag = "koedge endeavor " .. (side == 0 and "player" or "foe")
    clearParty()
    createMon(SPC.BLISSEY, 100, { P8.MV3.ENDEAVOR, MV.SPLASH, MV.TACKLE, MV.PROTECT }, 0)
    if F.check(tag .. ": wild battle starts", startWild(SPC.SNORLAX, 100)) then
      setItem(1, 0)
      pacifyFoes(side == 1 and P8.MV3.ENDEAVOR or MV.SPLASH)
      local other = 1 - side
      P8.setBattlerHp(side, 9); P8.redraw(tag)
      local before = hp(other)
      setMove(0, side == 0 and P8.MV3.ENDEAVOR or MV.SPLASH)
      playTurn(nil, 8000)
      F.L(string.format("  %s: %d -> %d (user on %d) | %s", tag, before, hp(other), hp(side), turnText():sub(1, 160)))
      F.shot(tag:gsub("[ ]", "_"))
      F.check(tag .. ": Endeavor brought the target down to the user's HP", hp(other) == 9, before .. " -> " .. hp(other))
      P8.checkBoxesMatch(tag)
      F.check(tag .. ": control returns", runAway() and not F.reportCrash(tag))
    end
  end

  -- Counter and Mirror Coat knock the foe out with twice the damage they took. The first turn
  -- measures the return, the second stands the foe on four fifths of it so the drain is visible.
  for _, c in ipairs({ { name = "counter", move = P8.MV3.COUNTER, foe = MV.TACKLE },
                       { name = "mirror_coat", move = P8.MV3.MIRROR_COAT, foe = MV.PSYCHIC } }) do
    local tag = "koedge " .. c.name
    clearParty()
    createMon(SPC.BLISSEY, 100, { c.move, MV.SPLASH, MV.TACKLE, MV.PROTECT }, 0)
    createMon(SPC.CHANSEY, 100, P8.SWEEP4, 0)
    if F.check(tag .. ": wild battle starts", startWild(SPC.SNORLAX, 100)) then
      setItem(1, 0); pacifyFoes(c.foe)
      local full = hp(1)
      setMove(0, c.move)
      playTurn(nil, 8000)
      local dealt = full - hp(1)
      F.L(string.format("  %s: the return was %d of %d | %s", tag, dealt, full, turnText():sub(1, 160)))
      F.check(tag .. ": it returned damage", dealt > 0, "dealt=" .. dealt)
      if dealt > 0 and inBattle() and anyActionReady() then
        P8.setBattlerHp(0, maxHp(0)); P8.setBattlerHp(1, math.max(1, dealt * 4 // 5)); P8.redraw(tag)
        local w = P8.hudWatcher(1)
        setMove(0, c.move)
        playTurn(w.fn, 8000)
        P8.checkDrained(tag, 1, w)
        F.check(tag .. ": the foe fainted", hp(1) == 0, "hp=" .. hp(1))
        F.check(tag .. ": control returns", waitControl(9000) and not F.reportCrash(tag))
        F.check(tag .. ": the player won", F.outcome() == 1, "outcome=" .. F.outcome())
      else
        F.check(tag .. ": control returns", runAway() and not F.reportCrash(tag))
      end
    end
  end

  -- Belly Drum needs more than half its HP and Substitute more than a quarter: on the threshold
  -- itself both fail and must leave the HP, the bar and the numbers exactly where they were.
  local THRESH = {
    { name = "belly_drum on half", move = MV2.BELLY_DRUM, div = 2, delta = 0, works = false, say = "But it failed" },
    { name = "belly_drum one above half", move = MV2.BELLY_DRUM, div = 2, delta = 1, works = true, say = "maximized its Attack" },
    { name = "substitute on a quarter", move = MV.SUBSTITUTE, div = 4, delta = 0, works = false, say = "enough HP left to make a substitute" },
    { name = "substitute one above a quarter", move = MV.SUBSTITUTE, div = 4, delta = 1, works = true, say = "put in a substitute" },
  }
  for _, c in ipairs(THRESH) do
    local tag = "koedge " .. c.name
    clearParty()
    createMon(SPC.BLISSEY, 100, { c.move, MV.SPLASH, MV.TACKLE, MV.PROTECT }, 0)
    if F.check(tag .. ": wild battle starts", startWild(SPC.SNORLAX, 30)) then
      setItem(1, 0); pacifyFoes(MV.SPLASH)
      local cost = math.max(1, maxHp(0) // c.div)
      P8.setBattlerHp(0, cost + c.delta); P8.redraw(tag)
      local bar0, num0 = barSum(0), numSum(0)
      local want = c.works and c.delta or (cost + c.delta)
      if want == 0 then want = cost + c.delta end
      setMove(0, c.move)
      -- The message that names the move is shot while it is up: a two-word name is substituted with a
      -- non-breaking space, which has to draw as a space.
      local nameShot = false
      playTurn(function()
        if not nameShot and battleText():find("used ", 1, true) then
          F.shot("name_" .. tag:gsub("[ ]", "_")); nameShot = true
        end
      end, 8000)
      F.idle(40)
      F.shot(tag:gsub("[ ]", "_"))
      F.L(string.format("  %s: max %d cost %d, %d -> %d, doll=%s | %s", tag, maxHp(0), cost, cost + c.delta, hp(0),
        tostring(behindSub(0)), turnText():sub(1, 200)))
      F.check(tag .. ": the HP left is right", hp(0) == want, "want " .. want .. ", got " .. hp(0))
      F.check(tag .. ": the text says so", turnText():find(c.say, 1, true) ~= nil, c.say)
      if c.move == MV.SUBSTITUTE then
        F.check(tag .. ": the doll is " .. (c.works and "up" or "not up"), behindSub(0) == c.works)
      end
      if not c.works then
        F.check(tag .. ": the bar did not move", barSum(0) == bar0)
        F.check(tag .. ": the HP numbers did not move", numSum(0) == num0)
      else
        F.check(tag .. ": the bar moved", barSum(0) ~= bar0)
        F.check(tag .. ": the HP numbers moved", numSum(0) ~= num0)
      end
      P8.checkBoxesMatch(tag)
      F.check(tag .. ": control returns", runAway() and not F.reportCrash(tag))
    end
  end
  flag(FLAG_QOL_FOE_HP_PERCENT, false)
end

-- ---------------------------------------------------------------- stress pass 14: both sides faint
-- The player's only Pokemon and the wild Pokemon go down on the same move. The battle is a draw,
-- which counts as a defeat, so the player may never get the field back with a party that cannot
-- battle.
function P8.sceneKoDraw()
  flag(FLAG_QOL_FOE_HP_PERCENT, true)
  local CASES = {
    { name = "explosion", move = MV.EXPLOSION, level = 50, foe = SPC.MAGIKARP, foeLevel = 5 },
    { name = "self_destruct", move = P8.MV3.SELF_DESTRUCT, level = 50, foe = SPC.MAGIKARP, foeLevel = 5 },
    { name = "recoil", move = P8.MV3.DOUBLE_EDGE, level = 50, foe = SPC.MAGIKARP, foeLevel = 5, ones = true },
  }
  for _, c in ipairs(CASES) do
    local tag = "kodraw " .. c.name
    clearParty()
    createMon(SPC.BLISSEY, c.level, { c.move, MV.SPLASH, MV.TACKLE, MV.PROTECT }, 0)
    if F.check(tag .. ": wild battle starts", startWild(c.foe, c.foeLevel)) then
      setItem(1, 0); pacifyFoes(MV.SPLASH)
      if c.ones then P8.setBattlerHp(0, 1); P8.setBattlerHp(1, 1); P8.redraw(tag) end
      local w0, w1 = P8.hudWatcher(0), P8.hudWatcher(1)
      setMove(0, c.move)
      playTurn(function() w0.fn(); w1.fn() end, 9000)
      P8.checkDrained(tag, 0, w0)
      P8.checkDrained(tag, 1, w1)
      F.L("  " .. tag .. ": " .. turnText():sub(1, 300))
      F.check(tag .. ": control returns", waitControl(12000) and not F.reportCrash(tag))
      F.shot(tag:gsub("[ ]", "_") .. "_after")
      local out = F.outcome()
      local lead = F.r16(partySlot(0) + S.Pokemon.hp)
      F.L(string.format("  %s: outcome=%d lead hp=%d grp=%d map=%d", tag, out, lead, F.grp(), F.mapn()))
      F.check(tag .. ": a double knockout is a draw", out == 3, "outcome=" .. out)
      F.check(tag .. ": the field never comes back with a party that cannot battle", lead > 0, "lead hp=" .. lead)
      F.check(tag .. ": the field is walkable", F.step("Down") and F.step("Up"))
    end
  end

  -- A leader's last Pokemon and the player's only Pokemon go down on the same Explosion. A draw
  -- counts as a defeat, so the leader may not be marked beaten and the badge may not be handed over.
  do
    local tag = "kodraw boss"
    clearParty()
    createMon(SPC.MEW, 100, { MV.SWIFT, MV.EXPLOSION, MV.SPLASH, MV.PROTECT }, 0)
    flag(FLAG_DEFEATED_RUSTBORO_GYM, false)
    if F.check(tag .. ": Roxanne's battle starts", startRoxanne("kodraw_boss")) then
      local boom = false
      local r = bossBattle(tag, function()
        foeUses(MV.SPLASH); foeOnOneHp()
        -- Her party is six slots on from the player's; the last one standing gets the Explosion.
        local alive = 0
        for i = 6, 11 do if F.r16(partySlot(i) + S.Pokemon.hp) > 0 then alive = alive + 1 end end
        if alive <= 1 then boom = true; return MV.EXPLOSION end
        return MV.SWIFT
      end, { maxTurns = 20 })
      F.check(tag .. ": the Explosion went off on her last Pokemon", boom)
      if inBattle() then F.L("  " .. tag .. ": the battle ran past its turn cap, ending it"); endWild(tag) end
      F.check(tag .. ": control returns", waitControl(12000) and not F.reportCrash(tag))
      F.shot("kodraw_boss_after")
      local out = r.outcome or F.outcome()
      local lead = F.r16(partySlot(0) + S.Pokemon.hp)
      F.L(string.format("  %s: outcome=%s lead hp=%d grp=%d map=%d badge=%s beaten=%s gym=%s", tag, tostring(out), lead,
        F.grp(), F.mapn(), tostring(P8.flagGet(0x94F)), tostring(P8.flagGet(0x500 + ROX.id)), tostring(P8.flagGet(FLAG_DEFEATED_RUSTBORO_GYM))))
      -- The badges are all on from the preamble, so only the two flags the win would set are read.
      F.check(tag .. ": a double knockout is a draw", out == 3, "outcome=" .. tostring(out))
      F.check(tag .. ": the leader is not marked beaten by a draw", P8.flagGet(0x500 + ROX.id) == false)
      F.check(tag .. ": the gym is not marked cleared by a draw", P8.flagGet(FLAG_DEFEATED_RUSTBORO_GYM) == false)
      F.check(tag .. ": the field never comes back with a party that cannot battle", lead > 0, "lead hp=" .. lead)
      F.check(tag .. ": the field is walkable", F.step("Down") and F.step("Up"))
    end
  end
  flag(FLAG_QOL_FOE_HP_PERCENT, false)
end

-- ---------------------------------------------------------------- stress pass 14: a trainer double
-- The player's own Memento and Explosion in the tag battle beside Steven, with the opposing
-- percentages showing. Four boxes, two of them the doubles layout that only draws a percentage once
-- Start has been pressed.
function P8.sceneKoDouble()
  flag(FLAG_QOL_FOE_HP_PERCENT, true)
  clearParty()
  createMon(SPC.MEW, 100, { MV.MEMENTO, MV.SPLASH, MV.TACKLE, MV.PROTECT }, 0)
  createMon(SPC.SNORLAX, 100, { MV.EXPLOSION, MV.SPLASH, MV.TACKLE, MV.PROTECT }, 0)
  createMon(SPC.CHANSEY, 100, { MV.SPLASH, MV.TACKLE, MV.SWIFT, MV.PROTECT }, 0)
  F.dbg(); F.sel(0); F.sel(11)
  local menu = false
  for _ = 1, 600 do
    if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then menu = true; break end
    F.idle(1)
  end
  if not F.check("kodouble: the half-party screen opens", menu) then F.shot("kodouble_no_menu"); F.bOut(6); return end
  F.idle(60)
  for slot = 1, 3 do
    F.press("A", 2); F.idle(30); F.press("A", 2); F.idle(40)
    if slot < 3 then F.press("Down", 2); F.idle(20) end
  end
  F.press("Start", 2)
  local started = false
  for i = 1, 4000 do
    if inBattle() and F.r8(S.gBattlersCount) >= 4 and anyActionReady() then F.idle(30); started = true; break end
    if F.reportCrash("kodouble start") then break end
    if i % 20 == 0 then F.press("A", 2) end
    F.idle(1)
  end
  if not F.check("kodouble: the battle beside Steven starts", started,
    string.format("flags=%08X battlers=%d", F.battleFlags(), F.r8(S.gBattlersCount))) then
    F.shot("kodouble_no_battle"); return
  end
  F.check("kodouble: it is a double against two trainers", F.battleFlags() & 0x400000 ~= 0 and F.battleFlags() & 0x8000 ~= 0,
    string.format("flags=%08X", F.battleFlags()))
  -- Start puts the opposing percentages up; in doubles they only draw in that state.
  F.press("Start", 2); F.idle(40)
  F.check("kodouble: both opposing percentages are up", pctPixels(1) > 5 and pctPixels(3) > 5,
    pctPixels(1) .. "/" .. pctPixels(3))
  for _, c in ipairs({ { name = "memento", move = MV.MEMENTO }, { name = "explosion", move = MV.EXPLOSION, last = true } }) do
    local tag = "kodouble " .. c.name
    -- The Explosion is the player's last act: the reserve is taken off the board first, so the
    -- battle ends on it instead of asking for a send-out the tag party screen cannot give.
    if c.last then for t = 0, 5 do if t ~= activeSlot() then F.w16(partySlot(t) + S.Pokemon.hp, 0) end end end
    if inBattle() and anyActionReady() then
      pacifyFoes(MV.SPLASH)
      local w = {}
      for b = 0, 3 do w[b] = P8.hudWatcher(b) end
      setMove(0, c.move)
      local ok = playTurn(function() for b = 0, 3 do w[b].fn() end end, 9000)
      F.idle(30)
      F.shot(tag:gsub("[ ]", "_"))
      F.L("  " .. tag .. ": " .. turnText():sub(1, 260))
      -- In doubles the player's bar is blank while the numbers are up, so only the readout is read.
      F.L("  " .. tag .. ": " .. P8.hudStr(0, w[0]))
      F.check(tag .. ": no frame shows the readout the user had at 0 HP", w[0].fullHud == 0, w[0].fullHud .. " frames")
      -- Whatever is still standing must have a box that reads its real HP.
      local s1, live = {}, {}
      for b = 0, 3 do if hp(b) > 0 then live[#live + 1] = b; s1[b] = { barSum(b), hudSum(b) } end end
      if inBattle() and P8.redraw(tag) then
        for _, b in ipairs(live) do
          if hp(b) > 0 then
            F.check(tag .. ": battler " .. b .. "'s bar matches its HP", barSum(b) == s1[b][1])
            F.check(tag .. ": battler " .. b .. "'s readout matches its HP", hudSum(b) == s1[b][2])
          end
        end
      end
      F.check(tag .. ": the turn played out", ok or not inBattle())
      F.check(tag .. ": no crash", not F.reportCrash(tag))
    else
      F.check(tag .. ": the battle is still running", false)
    end
  end
  local back = waitControl(12000)
  if not back then
    F.shot("kodouble_no_control")
    F.L(string.format("  kodouble: stuck cb2=%08X grp=%d map=%d outcome=%d lock=%d script=%d", F.cb2(), F.grp(),
      F.mapn(), F.outcome(), F.r8(S.sLockFieldControls), F.r8(S.sGlobalScriptContextStatus)))
  end
  F.check("kodouble: control returns", back and not F.reportCrash("kodouble"))
  F.L("  kodouble: outcome=" .. F.outcome())
  F.check("kodouble: the party came back in full", F.r8(S.gPartiesCount) == 3, "count=" .. F.r8(S.gPartiesCount))
  flag(FLAG_QOL_FOE_HP_PERCENT, false)
end

-- ---------------------------------------------------------------- stress pass 14: the player's slide
-- Roxanne's line for the player's last Pokemon (#985) slides her picture through her own Pokemon's
-- sprite tiles and then puts the Pokemon back (#1056). Which battler gets put back is read out of
-- gBattleScripting.battler, so the line is played after the Pokemon before it went down five ways:
-- her attack, her attack into the player's Rough Skin, the player's own recoil, poison at the end of
-- the turn and the player's own Life Orb.
P8.SCRIPTING_BATTLER = 0x17
function P8.scriptingBattler() return F.r8(S.gBattleScripting + P8.SCRIPTING_BATTLER) end
function P8.monGfxSum(b)
  local id = F.r8(S.gBattlerSpriteIds + b)
  if id >= 64 then return 0 end
  return tileSum(sprTile(id), 0, 64)
end

P8.SLIDE_CASES = {
  { name = "her attack", kind = "foeko" },
  -- An ability of the player's that fires on the hit that kills it writes gBattleScripting.battler
  -- on the way down, so the line has to put it back to the foe before it restores her sprite.
  { name = "rough skin", kind = "foeko", species = 318, level = 20 },
  { name = "own recoil", kind = "recoil", moves = { MV.SPLASH, P8.MV3.DOUBLE_EDGE, MV.TACKLE, MV.PROTECT } },
  { name = "poison", kind = "poison" },
  { name = "own life orb", kind = "lifeorb" },
}
function P8.sceneSlidePlayerLast()
  setOptions(1, 1) -- Mid text, so the line and the slide are on screen long enough to read
  for _, c in ipairs(P8.SLIDE_CASES) do
    local tag = "slide8 " .. c.name
    clearParty()
    createMon(c.species or SPC.MAGIKARP, c.level or 5, c.moves or { MV.SPLASH, MV.TACKLE, 175, 56 }, 0)
    createMon(SPC.MEW, 100, SWEEPER_MOVES, 0)
    if F.check(tag .. ": Roxanne's battle starts", startRoxanne("slide8_" .. c.kind)) then
      local st = { pre = nil, mid = nil, post = nil, scr = nil, seen = false, gone = 0 }
      local watch = function()
        if not inBattle() then return end
        local up = battleText():find(MINE, 1, true) ~= nil
        if up then
          st.seen = true; st.gone = 0
          st.mid = P8.monGfxSum(1)
          if st.scr == nil then st.scr = P8.scriptingBattler() end
        elseif st.seen then
          st.gone = st.gone + 1
          if st.gone == 90 then
            st.post = P8.monGfxSum(1)
            F.shot(tag:gsub("[ ]", "_") .. "_after_line")
          end
        end
      end
      local phase = 0
      local r = bossBattle(tag, function(n)
        -- Toxic can miss, so the poison case keeps asking for it until the status takes.
        if c.kind == "poison" and F.r32(mon(0) + BP.status1) & 0x88 == 0 then
          foeUses(P8.MV3.TOXIC); return MV.SPLASH
        end
        if n == 1 and c.kind == "lifeorb" then setItem(0, P8.IT3.LIFE_ORB) end
        if phase == 0 and activeSlot() == 0 then
          -- The Magikarp is about to go down; its box and the foe's sprite are read first.
          foeUses(c.kind == "foeko" and MV.TACKLE or MV.SPLASH)
          P8.setBattlerHp(0, 1)
          st.pre = P8.monGfxSum(1)
          phase = 1
          if c.kind == "recoil" then return P8.MV3.DOUBLE_EDGE end
          if c.kind == "lifeorb" then return MV.TACKLE end
          return MV.SPLASH
        end
        if activeSlot() == 0 then foeUses(MV.SPLASH); return MV.SPLASH end
        foeUses(MV.TACKLE); foeOnOneHp(); return MV.SWIFT
      end, { watch = watch, maxTurns = 30 })
      F.L(string.format("  %s: gBattleScripting.battler=%s foe sprite %s -> %s -> %s", tag, tostring(st.scr),
        st.pre and string.format("%08X", st.pre) or "-", st.mid and string.format("%08X", st.mid) or "-",
        st.post and string.format("%08X", st.post) or "-"))
      F.check(tag .. ": the line for the player's last Pokemon showed once", countText(r, MINE) == 1, "seen " .. countText(r, MINE))
      F.check(tag .. ": the battler the slide restores is the foe that slid in", st.scr == 1, "battler=" .. tostring(st.scr))
      if st.pre and st.post then
        F.check(tag .. ": her Pokemon's sprite is back after her line", st.post == st.pre,
          string.format("%08X vs %08X", st.pre, st.post))
      else
        F.check(tag .. ": the sprite was read before and after her line", false)
      end
      if inBattle() then F.L("  " .. tag .. ": the battle ran past its turn cap, ending it"); endWild(tag) end
      afterWin(tag, r)
    end
  end
  setOptions(3, 1)
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  setOptions(3, 1)
  -- All eight badges of the active region, so a level 100 Pokemon obeys.
  for id = 0x94F, 0x956 do flag(id, true) end
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, 3); F.w32(S.gCurrentRegion, 3)
  F.L("seed " .. seed)
  -- Three parts, because all of it does not fit one run's frame cap: this file runs the first eight
  -- scenarios, BattleItemBossStress.lua the next nine and BattleStatusFacts.lua the rest. A
  -- PW_BUI_ONLY filter picks from all of them.
  local part = 1
  local function want(name)
    if only then return name:find(only, 1, true) ~= nil end
    return part == PART
  end
  if want("singles") then sceneSingles() end
  if want("doubles") then sceneDoubles() end
  if want("effects") then sceneEffects() end
  if want("perish") then scenePerish() end
  if want("hud") then sceneHud() end
  if want("identified") then sceneIdentified() end
  if want("protect") then sceneProtect() end
  if want("ghost") then sceneGhost() end
  part = 2
  if want("items1") then sceneItems() end
  if want("items2") then sceneItemsDoubles() end
  if want("reshow") then sceneGhostReshow() end
  if want("pct") then scenePercent() end
  if want("boss") then sceneBoss() end
  if want("second") then sceneSecond() end
  if want("multi") then sceneMulti() end
  if want("tutorial") then sceneTutorial() end
  if want("safari") then sceneSafari() end
  part = 3
  if want("brick") then sceneBrick() end
  if want("sub") then sceneSub() end
  if want("cloud") then sceneCloud() end
  if want("toxic") then sceneToxic() end
  if want("facts") then sceneFacts() end
  part = 4
  if want("instant") then sceneInstantDrop() end
  if want("money") then sceneMoney() end
  if want("bosssub") then sceneBossSubstitute() end
  part = 5
  if want("icons") then sceneIcons() end
  part = 6
  if want("hpsync") then sceneHpSync() end
  part = 7
  if want("hpsync2") then sceneHpSync2() end
  part = 8
  if want("koedge") then P8.sceneKoEdge() end
  -- The tag battle is opened before any warp, because the Utilities cursor keeps its last row.
  if want("kodouble") then P8.sceneKoDouble() end
  if want("kodraw") then P8.sceneKoDraw() end
  if want("slide8") then P8.sceneSlidePlayerLast() end
  F.finish()
end)
