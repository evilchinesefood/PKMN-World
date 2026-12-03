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
-- Knobs: PW_BUI_SEED=<n> mash seed, PW_BUI_ONLY=<text> scenario filter, PW_BUI_CYCLES=<n>.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BattleUiStress")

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
  MUK = 89, REGIGIGAS = 486, KLEFKI = 707 }
local AB = { STICKY_HOLD = 60, MAGICIAN = 170, PICKPOCKET = 124, SLOW_START = 112, FLASH_FIRE = 18 }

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
local textLog, partyKey, turnKey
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
      if i % 16 == 0 then F.press(turnKey or "B", 2) else F.idle(1) end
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
  for c = 1, opts.cards or cards do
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


F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  setOptions(3, 1)
  -- All eight badges of the active region, so a level 100 Pokemon obeys.
  for id = 0x94F, 0x956 do flag(id, true) end
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, 3); F.w32(S.gCurrentRegion, 3)
  F.L("seed " .. seed)
  local function want(name) return not only or name:find(only, 1, true) end
  if want("singles") then sceneSingles() end
  if want("doubles") then sceneDoubles() end
  if want("effects") then sceneEffects() end
  if want("perish") then scenePerish() end
  if want("hud") then sceneHud() end
  if want("identified") then sceneIdentified() end
  if want("protect") then sceneProtect() end
  if want("ghost") then sceneGhost() end
  F.finish()
end)
