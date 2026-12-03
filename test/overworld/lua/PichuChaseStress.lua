-- The spiky-eared Pichu chase in Viridian Forest, played adversarially (PRs #986, #998).
--
-- Setup gives the party, the Balls and the caught-Celebi flag and warps beside each of the
-- Pichu's three spots. Everything else is real input: talking to the Pichu, paging its text,
-- the battle menus, the Bag, the Start-menu save and Continue.
--
-- Order of play: no Pichu before the Celebi is caught; the first hint, with nothing left behind
-- on the south sand; a save beside the Pichu on the middle sand, a soft reset and Continue; the
-- second hint; at the flowers a run (it stays), a knock-out (it slips away and is back on the
-- next visit), a whiteout (control returns at the Center and the Pichu is back), then a catch
-- with a full party (it goes to the PC and the chase is over for good). The whole chase then
-- runs again under seeded mashes, where only the invariants are asserted.
--
-- After every step: no crash, the player has control, the party and PC decode cleanly with
-- nothing duplicated or lost, and the chase var, the Pichu's object and its template agree.
--
-- Then a save, soft reset and Continue at every stage of a fresh chase, each followed by the next
-- step with real input: beside the south sand before the first hint, right after each hint (the
-- Pichu has just hopped away), beside the flowers before the catch, and after the catch. The same
-- is played from three saves made on 4354136b20, before the split ran on Continue
-- (fixtures/pichu_4354136b20_stage{0,1,2}.srm): the Pichu must stand where the save's stage puts
-- it and the chase must run to the catch.
--
-- PW_PC_SEED=<n> reseeds the mashes. PW_PC_TRACE=<n> logs the battle driver every n frames.
-- PW_PC_ONLY=continue runs only the Continue part.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "PichuChaseStress")

local TRACE = tonumber(os.getenv("PW_PC_TRACE") or "")
local ONLY = os.getenv("PW_PC_ONLY")
local OUTDIR = os.getenv("PW_OUT") or "./"
local SEED = tonumber(os.getenv("PW_PC_SEED") or "") or 7731

local PARTY_SIZE, BOX_SLOTS = 6, 14 * 30
local MAX_SPECIES_BITS = 0x7FF
local GRP_FOREST, MAP_FOREST = 35, 0                         -- MAP_VIRIDIAN_FOREST
local LOCALID_PICHU = 13
local SPOTS = { { 20, 59 }, { 27, 24 }, { 40, 5 } }          -- south sand, middle sand, northern flowers
local FLAG_CAUGHT_CELEBI, FLAG_TEMP_1 = 0x608E, 0x1
local VAR_CHASE = 0xA065                                     -- VAR_VIRIDIAN_FOREST_PICHU_CHASE
local REGION_VARS_START = 0xA000
local TEMPLATES, TEMPLATE_STRIDE = 3988, 24                  -- SaveBlock1.objectEventTemplates
local USM_ICO_SAVE, SENTINEL = 7, 0xFFFF
local FLAG_VICTORY_CATCH = 0x4006
local FLAG_JOHTO_BASE = 0x6000
local REGION_KANTO = 1
local SPECIAL_GET_DAY_OF_WEEK = 334                         -- ScriptGetDayOfWeek in data/specials.inc
local WEEKDAY_FRI = 5
local VAR_REPEL_STEP_COUNT = 0x4021
local POCKET_BALLS = 1
local ITEM_POKE_BALL, ITEM_GREAT_BALL, ITEM_MASTER_BALL, ITEM_SURF_TOOL = 1, 2, 4, 876
local SP = { PICHU = 1023, MEWTWO = 9, CATERPIE = 10, METAPOD = 11, MAGIKARP = 129, PIDGEY = 16,
             RATTATA = 19, WEEDLE = 13, ZIGZAGOON = 263, POOCHYENA = 261 }
local MV = { SWIFT = 129, FALSE_SWIPE = 206, TOXIC = 92, EXPLOSION = 153, FINAL_GAMBIT = 515,
             PERISH_SONG = 195, CELEBRATE = 606, SPLASH = 150, TACKLE = 33 }
local OUT = { WON = 1, LOST = 2, DREW = 3, RAN = 4, CAUGHT = 7 }
local STATUS1_PSN_ANY = 0x08 | 0x80
local PLAYER_AVATAR_FLAG_SURFING = 1 << 3
local ST_WAIT_PRESS = 3

local rng = SEED
local function rnd(n) rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF; return (rng >> 8) % n end

-- ---- Pokemon decoding (same layout CatchSummaryStress.lua decodes) -----------------------------
local function monAt(a)
  local fl = F.r8(a + 19)
  local m = { present = (fl & 2) ~= 0, egg = (fl & 4) ~= 0, bad = (fl & 1) ~= 0, pid = F.r32(a) }
  if not m.present then return m end
  local key = F.r32(a) ~ F.r32(a + 4)
  local w, sum = {}, 0
  for i = 0, 11 do
    w[i] = F.r32(a + 32 + i * 4) ~ key
    sum = (sum + (w[i] & 0xFFFF) + (w[i] >> 16)) & 0xFFFF
  end
  m.species = w[F.r8(S.sSubstructOffsets + (m.pid % 24)) * 3] & MAX_SPECIES_BITS
  m.checksumOk = sum == F.r16(a + 28)
  return m
end
local function partyAddr(s) return S.gParties + s * S.Pokemon.size end
local function partyCount() return F.r8(S.gPartiesCount) end
local function boxAddr(s) return F.r32(S.gPokemonStoragePtr) + 4 + s * S.BoxPokemon.size end
local function level(s) return F.r8(partyAddr(s) + S.Pokemon.level) end

local function partySane()
  local n, bad = partyCount(), {}
  if n < 1 or n > PARTY_SIZE then bad[#bad + 1] = "count=" .. n end
  local occupied = 0
  for s = 0, PARTY_SIZE - 1 do
    local m = monAt(partyAddr(s))
    if m.present then
      occupied = occupied + 1
      if s >= n then bad[#bad + 1] = "slot" .. s .. " above count" end
      if m.bad then bad[#bad + 1] = "slot" .. s .. " bad egg" end
      if not m.checksumOk then bad[#bad + 1] = "slot" .. s .. " checksum" end
      local hp, mx, lv = F.r16(partyAddr(s) + S.Pokemon.hp), F.r16(partyAddr(s) + S.Pokemon.maxHP), level(s)
      if mx == 0 or hp > mx then bad[#bad + 1] = string.format("slot%d hp=%d/%d", s, hp, mx) end
      if lv < 1 or lv > 100 then bad[#bad + 1] = "slot" .. s .. " level=" .. lv end
    elseif s < n then
      bad[#bad + 1] = "slot" .. s .. " empty below count"
    end
  end
  if occupied ~= n then bad[#bad + 1] = string.format("occupied=%d count=%d", occupied, n) end
  return #bad == 0, (#bad == 0 and ("n=" .. n) or table.concat(bad, "; "))
end

local function census()
  local c = { total = 0, dups = 0, pids = {}, bad = 0, where = {}, target = 0 }
  local function add(a, where)
    local m = monAt(a)
    if m.present then
      c.total = c.total + 1
      if c.pids[m.pid] then c.dups = c.dups + 1 end
      c.pids[m.pid] = m.species
      c.where[m.pid] = where
      if m.species == SP.PICHU then c.target = c.target + 1; c.targetWhere = where end
      if not m.checksumOk or m.bad then c.bad = c.bad + 1 end
    end
  end
  for s = 0, PARTY_SIZE - 1 do add(partyAddr(s), "party" .. s) end
  for s = 0, BOX_SLOTS - 1 do add(boxAddr(s), "box" .. s) end
  return c
end

-- ---- setup helpers -----------------------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function scriptStatus() return F.r8(S.sGlobalScriptContextStatus) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function giveMon(species, lv, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, lv)
  if moves then
    le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
    for k = 1, 4 do le16(b, moves[k] or 0) end
  else
    le32(b, 0)
  end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
end
local function addItem(id, qty)
  local b = { 0x44 }; le16(b, id); le16(b, qty); b[#b + 1] = 0x02
  runScript(b); F.idle(10)
end
local function clearParty()
  for off = 0, PARTY_SIZE * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function clearBoxes()
  for s = 0, BOX_SLOTS - 1 do
    local a = boxAddr(s)
    for off = 0, S.BoxPokemon.size - 4, 4 do F.w32(a + off, 0) end
  end
end
local function fillBoxes(free)
  local src = partyAddr(0)
  for s = 0, BOX_SLOTS - 1 - (free or 0) do
    local a = boxAddr(s)
    for off = 0, S.BoxPokemon.size - 4, 4 do F.w32(a + off, F.r32(src + off)) end
  end
end
local function flagAddr(id)
  if id >= 0x6000 then return F.sb3() + S.SaveBlock3.johtoFlags + ((id - FLAG_JOHTO_BASE) // 8) end
  if id >= 0x4000 then return S.sSpecialFlags + ((id - 0x4000) // 8) end
  return F.sb1() + S.SaveBlock1.flags + (id // 8)
end
local function flagGet(id) return (F.r8(flagAddr(id)) & (1 << (id % 8))) ~= 0 end
local function flagSet(id, on)
  local a, m = flagAddr(id), 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function varSet(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2, v) end
local function encKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function ballSlots()
  return F.r32(S.gBagPockets + POCKET_BALLS * S.BagPocket.stride), F.pocketCap(POCKET_BALLS)
end
local function clearBalls()
  local ptr, cap = ballSlots()
  for slot = 0, cap - 1 do F.w16(ptr + slot * 4, 0); F.w16(ptr + slot * 4 + 2, encKey()) end
end
local function ballCount()
  local ptr, cap = ballSlots()
  local n = 0
  for slot = 0, cap - 1 do
    if F.r16(ptr + slot * 4) ~= 0 then n = n + (F.r16(ptr + slot * 4 + 2) ~ encKey()) end
  end
  return n
end
local function options() return F.sb2() + S.SaveBlock2.optionsU16 end
local function setTextSpeed(v) F.w16(options(), (F.r16(options()) & ~7) | v) end
local function setNicknames(on)
  local r = F.sb2() + S.SaveBlock2.ratesU16
  F.w16(r, on and (F.r16(r) & ~(1 << 5)) or (F.r16(r) | (1 << 5)))
end

local function now()
  local t = S.gLocalTime
  return F.rs16(t + S.Time.days), F.rs8(t + S.Time.hours), F.rs8(t + S.Time.minutes), F.rs8(t + S.Time.seconds)
end
-- gLocalTime = RTC - localTimeOffset; move the offset so the local clock reads the target.
local function windTo(days, h, m)
  local o = F.sb2() + S.SaveBlock2.localTimeOffset
  local function secs(d, hh, mm, ss) return ((d * 24 + hh) * 60 + mm) * 60 + ss end
  local d0, h0, m0, s0 = now()
  local off = secs(F.rs16(o), F.rs8(o + 2), F.rs8(o + 3), F.rs8(o + 4))
  local new = secs(d0, h0, m0, s0) + off - secs(days, h, m, 0)
  local nd = new // 86400
  local r = new - nd * 86400
  F.w16(o, nd & 0xFFFF); F.w8(o + 2, r // 3600); F.w8(o + 3, (r % 3600) // 60); F.w8(o + 4, r % 60)
end
-- The game's own weekday (special ScriptGetDayOfWeek into VAR_RESULT).
local function weekday()
  local b = { 0x26 }; le16(b, 0x800D); le16(b, SPECIAL_GET_DAY_OF_WEEK); b[#b + 1] = 0x02
  runScript(b); F.idle(6)
  return F.r16(S.gSpecialVar_Result)
end

-- ---- field -------------------------------------------------------------------------------------
local function surfing() return (F.r8(S.gPlayerAvatar) & PLAYER_AVATAR_FLAG_SURFING) ~= 0 end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and scriptStatus() ~= 0
end
local function waitControl(frames)
  for _ = 1, frames or 1200 do
    if hasControl() then F.idle(8); if hasControl() then return true end end
    F.idle(1)
  end
  return false
end
local function warp(group, num, x, y, tag)
  local b = { 0x39, group, num, 0xFF }; le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 900 do
    F.idle(1)
    local px, py = F.pos()
    if F.ow() and F.grp() == group and F.mapn() == num and px == x and py == y and scriptStatus() ~= 0 then break end
  end
  F.idle(60)
  F.w32(S.gCurrentRegion, REGION_KANTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_KANTO)
  local px, py = F.pos()
  local ok = F.grp() == group and F.mapn() == num and px == x and py == y
  if not ok then F.L(string.format("  warp %s landed grp=%d map=%d (%d,%d)", tag or "", F.grp(), F.mapn(), px, py)) end
  return ok
end
local function objectByLocalId(id)
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == id then
      return { x = F.rs16(b + 0x10) - 7, y = F.rs16(b + 0x12) - 7 }
    end
  end
  return nil
end

-- ---- battle reading ----------------------------------------------------------------------------
local function decode(addr, max)
  local t = {}
  for i = 0, (max or 300) - 1 do
    local b = F.r8(addr + i)
    if b == 255 then break end
    if b >= 161 and b <= 170 then t[#t + 1] = string.char(48 + b - 161)
    elseif b >= 187 and b <= 212 then t[#t + 1] = string.char(65 + b - 187)
    elseif b >= 213 and b <= 238 then t[#t + 1] = string.char(97 + b - 213)
    elseif b == 0 or b == 254 or b == 250 or b == 251 then t[#t + 1] = " "
    elseif b == 0xAB then t[#t + 1] = "!" elseif b == 0xAC then t[#t + 1] = "?"
    elseif b == 0x1B then t[#t + 1] = "e" end
  end
  return table.concat(t)
end
local function battleText() return decode(S.gDisplayedStringBattle, 400) end
local function ctl(b) return F.r32(S.gBattlerControllerFuncs + 4 * (b or 0)) & ~1 end
local function actionReady()
  local fn = ctl(0)
  for _, p in ipairs(S.ActionInputFunctions) do if fn == (p & ~1) then return true end end
  return false
end
local function moveMenu() return ctl(0) == (S.HandleInputChooseMove & ~1) end
local function yesNoUp() return ctl(0) == (S.PlayerHandleYesNoInput & ~1) end
local function inBag() local c = F.cb2(); return c == (S.CB2_Bag & ~1) or c == (S.CB2_BagMenuRun & ~1) end
local function foe() return S.gBattleMons + S.BattlePokemon.size end
local function foeHp() return F.r16(foe() + S.BattlePokemon.hp) end
local function foeStatus() return F.r32(foe() + S.BattlePokemon.status1) end
local function leadHp() return F.r16(S.gBattleMons + S.BattlePokemon.hp) end
local function vblank() return F.r32(S.gMain + 0x20) end

local cmdOpcode = {}
local function findOpcodes()
  for op = 0, 255 do
    local fn = F.r32(S.gBattleScriptingCommandsTable + op * 4) & ~1
    if fn == (S.Cmd_trygivecaughtmonnick & ~1) then cmdOpcode.nick = op end
    if fn == (S.Cmd_givecaughtmon & ~1) then cmdOpcode.give = op end
  end
end
local function curCmd()
  local instr = F.r32(S.gBattlescriptCurrInstr)
  if instr < 0x08000000 or instr >= 0x0A000000 then return nil end
  local op = F.r8(instr)
  if op == cmdOpcode.nick then return "nick" end
  if op == cmdOpcode.give then return "give" end
  return nil
end

-- One key toward an action-menu entry (0 Fight, 1 Bag, 2 Pokemon, 3 Run), then A on it.
local function actionKey(want)
  local cur = F.r8(S.gActionSelectionCursor)
  if cur == want then return "A" end
  if ((cur ~ want) & 1) ~= 0 then return (want & 1) ~= 0 and "Right" or "Left" end
  return (want & 2) ~= 0 and "Down" or "Up"
end
local function moveKey(want)
  local cur = F.r8(S.gMoveSelectionCursor)
  if cur == want then return "A" end
  if ((cur ~ want) & 1) ~= 0 then return (want & 1) ~= 0 and "Right" or "Left" end
  return (want & 2) ~= 0 and "Down" or "Up"
end

-- Drive from the Lapras's first message to the field. `o`:
--   move(r)        -> move slot to use this turn, or "run", or "bag"
--   offer          -> "yes" | "no" (cursor) | "b" | "mash"
--   bag            -> list of keys pressed in the Ball pocket (default A, A), then B until it closes
--   nick, swap     -> answers to the nickname and send-to-box prompts (swap = party slot or nil)
--   pageKey        -> key that pages battle text (default B)
--   mash           -> seed: random keys everywhere after the offer first shows
local MASH = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right", "A", "B", "A" }
local function drive(o)
  local r = { texts = {}, offerSeen = false, offers = 0, bagVisits = 0, nickPrompt = false, swapPrompt = false,
              named = false, evo = false, crash = false, frozen = false, field = false, turns = 0 }
  local lastVb, stall, pending, lastText = vblank(), 0, nil, ""
  local bagKeys, partyKey, wasBag, wasAction = nil, nil, false, false
  local mashing, bagNext = false, 0
  for i = 1, o.maxFrames or 40000 do
    if i % 30 == 0 then
      if F.reportCrash(o.tag) then r.crash = true; break end
      local vb = vblank()
      if vb == lastVb then stall = stall + 1 else stall = 0 end
      lastVb = vb
      if stall > 6 then r.frozen = true; break end
    end
    local battle = inBattle()
    if battle then
      r.sawBattle = true
      if F.outcome() ~= 0 then r.outcome = F.outcome() end
      local t = battleText()
      if t ~= lastText then
        lastText = t
        r.texts[#r.texts + 1] = t
        if t:find("is beaten", 1, true) then r.offerSeen = true end
      end
      r.flagInBattle = r.flagInBattle or flagGet(FLAG_VICTORY_CATCH)
    end
    if r.sawBattle and hasControl() then r.field = true; break end
    if F.cb2() == (S.CB2_EvolutionSceneUpdate & ~1) then r.evo = true end
    if F.cb2() == (S.CB2_NamingScreen & ~1) then r.named = true end
    local bag = inBag()
    if bag and not wasBag then
      r.bagVisits = r.bagVisits + 1
      bagKeys = {}
      for _, k in ipairs(o.bag or { "A", "A" }) do bagKeys[#bagKeys + 1] = k end
      r.bagPocketAtOpen = F.r8(S.gBagPosition + 5)
      bagNext = i + 90
      if o.onBag then F.idle(50); o.onBag(r) end
    end
    wasBag = bag
    if TRACE and i % TRACE == 0 then
      F.L(string.format("  t%d cb2=%08X ctl=%08X act=%d mv=%d ar=%s mm=%s key=%s cmd=%s hp=%d/%d text=%s", i, F.cb2(), ctl(0),
        F.r8(S.gActionSelectionCursor), F.r8(S.gMoveSelectionCursor), tostring(actionReady()), tostring(moveMenu()), tostring(pending), tostring(curCmd()),
        leadHp(), foeHp(), lastText:sub(1, 60)))
    end
    if i % 10 == 0 then
      local key
      local cmd = battle and curCmd() or nil
      if o.mashAll and r.sawBattle then mashing = true end
      if mashing then
        key = MASH[rnd(#MASH) + 1]
      elseif not r.sawBattle then
        key = "A"                                   -- the Lapras's own messages
      elseif bag then
        r.bagPocket = F.r8(S.gBagPosition + 5)
        if i >= bagNext and r.bagPocket ~= POCKET_BALLS and not mashing then
          key = "Right"; bagNext = i + 40                -- a normal battle Bag opens on the last pocket used
        elseif i >= bagNext then
          if #bagKeys == 0 and o.shotBag and not r.bagShot then r.bagShot = true; F.shot(o.tag .. "_bag") end
          key = table.remove(bagKeys, 1) or "B"; bagNext = i + 40
        end
      elseif F.cb2() == (S.CB2_NamingScreen & ~1) then
        o._name = (o._name or 0) + 1
        key = ({ "A", "A", "Start", "A" })[((o._name - 1) % 4) + 1]
      elseif F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then
        if r.swapPrompt and o.swap then
          F.idle(30)
          for _ = 1, 16 do
            if F.rs8(S.gPartyMenu + 9) == o.swap then break end
            F.press("Down", 2); F.idle(14)
          end
          F.press("A", 2); F.idle(50); F.press("A", 2); F.idle(40)
          key = nil
        else
          partyKey = partyKey or F.forcedSwitchKeys()
          key = partyKey()
        end
      elseif not battle then
        key = o.screenKey or "A"                     -- evolution scene, Pokedex page
      elseif lastText:find("is beaten", 1, true) then  -- the offer's Yes/No (yesnobox, cursor in gBattleCommunication[1])
        if not r.offerShot then r.offerShot = true; F.idle(100); F.shot(o.tag .. "_offer"); r.offers = r.offers + 1 end
        if o.onOffer then o.onOffer(r) end
        if o.offer == "mash" then mashing = true; key = MASH[rnd(#MASH) + 1]
        elseif o.offer == "yes" then key = "A"
        elseif o.offer == "b" then key = "B"
        else key = (F.r8(S.gBattleCommunication + 1) == 1) and "A" or "Down" end
      elseif yesNoUp() then
        key = "A"                                    -- "Use next Pokemon?"
      elseif actionReady() then
        if not wasAction then r.turns = r.turns + 1; r.want = o.move(r) end
        local want = r.want
        if want == "run" then key = actionKey(3)
        elseif want == "bag" then key = actionKey(1)
        else key = actionKey(0) end
      elseif moveMenu() then
        key = type(r.want) == "number" and moveKey(r.want) or "B"
      elseif cmd == "nick" and F.r8(S.gBattleCommunication) == 1 then
        if not r.nickPrompt then F.idle(20); F.shot(o.tag .. "_nick") end
        r.nickPrompt = true
        key = o.nick and "A" or "B"
      elseif cmd == "give" and F.r8(S.gBattleCommunication) == 2 then
        if not r.swapPrompt then F.idle(20); F.shot(o.tag .. "_swap") end
        r.swapPrompt = true
        local want = o.swap and 0 or 1
        key = (F.r8(S.gBattleCommunication + 1) ~= want) and ((want == 0) and "Up" or "Down") or "A"
      elseif F.r8(S.sLevelUpSummaryState) == ST_WAIT_PRESS then
        key = "A"
      else
        key = o.pageKey or "B"
      end
      wasAction = battle and actionReady()
      pending = key
    end
    if pending and i % 10 < 2 then joypad.set({ [pending] = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return r
end

-- ---- the chase ---------------------------------------------------------------------------------
local function chaseVar() return F.r16(F.sb3() + S.SaveBlock3.regionVars + (VAR_CHASE - REGION_VARS_START) * 2) end
local function setChaseVar(v)
  local b = { 0x16 }; le16(b, VAR_CHASE); le16(b, v); b[#b + 1] = 0x02
  runScript(b); F.idle(8)
end
local function templateXY()
  local t = F.sb1() + TEMPLATES + (LOCALID_PICHU - 1) * TEMPLATE_STRIDE
  return F.r8(t), F.rs16(t + 4), F.rs16(t + 6)
end
local function pichu() return objectByLocalId(LOCALID_PICHU) end
local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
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
local function softReset()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end

-- Leave the forest and come back beside spot `n`, so ON_TRANSITION places the Pichu.
local function enterBeside(n, tag)
  warp(100, 0, 16, 4, tag .. " out")
  local ok = warp(GRP_FOREST, MAP_FOREST, SPOTS[n][1] - 2, SPOTS[n][2], tag .. " in")
  varSet(VAR_REPEL_STEP_COUNT, 250)
  F.idle(30)
  -- One real step east, onto the tile beside the spot and facing it.
  F.step("Right"); F.idle(10)
  local x, y = F.pos()
  return ok and x == SPOTS[n][1] - 1 and y == SPOTS[n][2]
end

local function invariants(tag, before, caught)
  F.check(tag .. ": no crash", not F.reportCrash(tag))
  F.check(tag .. ": the player has control", waitControl(900))
  local ok, detail = partySane()
  F.check(tag .. ": party decodes cleanly", ok, detail)
  local after = census()
  F.check(tag .. (caught and ": one Pichu more, nothing duplicated or lost" or ": party and PC unchanged"),
    after.total == before.total + (caught and 1 or 0) and after.dups == before.dups and after.bad == 0
      and after.target == before.target + (caught and 1 or 0),
    string.format("before=%d after=%d dups=%d/%d bad=%d pichu=%d at %s", before.total, after.total, before.dups,
      after.dups, after.bad, after.target, tostring(after.targetWhere)))
  return after
end

-- Talk to the Pichu with A (or seeded keys) until control returns; collects the field text.
local function talk(tag, mash)
  local texts, last = {}, ""
  F.press("A", 2); F.idle(6)
  local started = scriptStatus() == 0 or F.r8(S.sLockFieldControls) ~= 0
  if not started then
    F.L(string.format("  %s: A did nothing at (%d,%d) facing=%d", tag, F.pos(), select(2, F.pos()), F.r8(S.gObjectEvents + S.ObjectEvent.facing) & 0xF))
    return texts, false, false
  end
  for _ = 1, 400 do
    if inBattle() then return texts, true, true end
    local t = decode(S.gStringVar4, 300)
    if t ~= last then last = t; texts[#texts + 1] = t end
    if hasControl() then break end
    F.press(mash and MASH[rnd(#MASH) + 1] or "A", 2); F.idle(10)
  end
  return texts, false, true
end
local function said(texts, needle)
  for _, t in ipairs(texts) do if t:find(needle, 1, true) then return true end end
  return false
end

local ACE = { 9, 100, { MV.SWIFT, MV.FALSE_SWIPE, MV.TOXIC, MV.CELEBRATE } }
local function party(list)
  clearParty()
  for _, m in ipairs(list) do giveMon(m[1], m[2], m[3]) end
end

-- One hint step: the Pichu at spot `n` hops away to spot `n + 1`.
local function hint(n, mash)
  local tag = (mash and "mash " or "") .. "hint " .. n
  local before = census()
  local p = pichu()
  if not F.check(tag .. ": the Pichu stands on its spot", p and p.x == SPOTS[n][1] and p.y == SPOTS[n][2] and not flagGet(FLAG_TEMP_1),
      p and string.format("(%d,%d)", p.x, p.y) or "absent") then F.shot(tag:gsub(" ", "_") .. "_missing"); return false end
  F.shot(tag:gsub(" ", "_") .. "_before")
  local texts, battle, started = talk(tag, mash)
  F.check(tag .. ": it answered", started and not battle, table.concat(texts, " | "))
  if not mash then
    F.check(tag .. ": it points at the next spot", said(texts, n == 1 and "sand in the middle" or "flowers"), table.concat(texts, " | "))
  end
  invariants(tag, before, false)
  F.idle(30); F.shot(tag:gsub(" ", "_") .. "_after")
  local lid, tx, ty = templateXY()
  F.check(tag .. ": the chase moved on one step", chaseVar() == n and lid == LOCALID_PICHU and tx == SPOTS[n + 1][1] and ty == SPOTS[n + 1][2],
    string.format("var=%d template lid%d (%d,%d)", chaseVar(), lid, tx, ty))
  -- addobject spawns it at the next spot at once, however far; it must not still be here.
  local q = pichu()
  F.check(tag .. ": nothing is left on the old spot", (q == nil or (q.x == SPOTS[n + 1][1] and q.y == SPOTS[n + 1][2]))
    and not flagGet(FLAG_TEMP_1),
    string.format("object=%s temp=%s", q and string.format("(%d,%d)", q.x, q.y) or "none", tostring(flagGet(FLAG_TEMP_1))))
  return true
end

-- The battle at the flowers. `o` is a drive() plan; returns the driver's record.
local function playWith(tag, o, expect)
  local before = census()
  local p = pichu()
  if not F.check(tag .. ": the Pichu waits at the flowers", p and p.x == SPOTS[3][1] and p.y == SPOTS[3][2],
      p and string.format("(%d,%d)", p.x, p.y) or "absent") then F.shot(tag .. "_missing"); return nil end
  o.tag = tag
  local r = drive(o)
  F.L(string.format("  drive: outcome=%s turns=%d bag=%d nick=%s swap=%s field=%s crash=%s frozen=%s", tostring(r.outcome), r.turns,
    r.bagVisits, tostring(r.nickPrompt), tostring(r.swapPrompt), tostring(r.field), tostring(r.crash), tostring(r.frozen)))
  F.check(tag .. ": no freeze, back on the field", not r.crash and not r.frozen and r.field)
  if expect then F.check(tag .. ": outcome is " .. expect, r.outcome == OUT[expect], "outcome=" .. tostring(r.outcome)) end
  -- The closing message ("slipped away") is field text; page it.
  for _ = 1, 20 do
    if hasControl() then break end
    F.press("A", 2); F.idle(20)
  end
  r.caught = r.outcome == OUT.CAUGHT
  r.after = invariants(tag, before, r.caught)
  F.idle(30); F.shot(tag .. "_after")
  return r
end


-- Save, soft reset and Continue where the player stands.
local function continueHere(tag)
  F.check(tag .. ": saved", driveSave() == "done")
  softReset()
  local ok = F.boot(GRP_FOREST, true) and F.mapn() == MAP_FOREST
  F.check(tag .. ": Continue lands in the forest", ok, string.format("grp=%d map=%d", F.grp(), F.mapn()))
  waitControl(600); F.idle(60)
  findOpcodes()
  F.shot(tag:gsub("%W+", "_"))
  return ok
end
-- The Pichu stands on spot n (or nowhere when n is nil), and the var says stage.
local function standsAt(tag, n, stage)
  local p = pichu()
  local lid, tx, ty = templateXY()
  local detail = string.format("var=%d object=%s template lid%d (%d,%d) temp=%s", chaseVar(),
    p and string.format("(%d,%d)", p.x, p.y) or "none", lid, tx, ty, tostring(flagGet(FLAG_TEMP_1)))
  if n then
    F.check(tag .. ": the Pichu stands on spot " .. n .. " and the chase is at " .. stage,
      chaseVar() == stage and p ~= nil and p.x == SPOTS[n][1] and p.y == SPOTS[n][2] and tx == SPOTS[n][1] and ty == SPOTS[n][2]
        and not flagGet(FLAG_TEMP_1), detail)
  else
    F.check(tag .. ": no Pichu and the chase is at " .. stage, chaseVar() == stage and p == nil and flagGet(FLAG_TEMP_1), detail)
  end
end
-- Right after a hint: the template names spot n and the object, if it is out, stands there.
local function movedTo(tag, n, stage)
  local p = pichu()
  local lid, tx, ty = templateXY()
  F.check(tag .. ": the chase is at " .. stage .. " and the Pichu waits on spot " .. n,
    chaseVar() == stage and lid == LOCALID_PICHU and tx == SPOTS[n][1] and ty == SPOTS[n][2] and not flagGet(FLAG_TEMP_1)
      and (p == nil or (p.x == SPOTS[n][1] and p.y == SPOTS[n][2])),
    string.format("var=%d object=%s template lid%d (%d,%d) temp=%s", chaseVar(),
      p and string.format("(%d,%d)", p.x, p.y) or "none", lid, tx, ty, tostring(flagGet(FLAG_TEMP_1))))
end
local function catchAtFlowers(tag)
  local r = playWith(tag, { move = function() return "bag" end, bag = { "A", "A" }, nick = false }, "CAUGHT")
  if r then F.check(tag .. ": the chase is over", chaseVar() == 3 and pichu() == nil, string.format("var=%d", chaseVar())) end
  return r
end
-- From a save on stage `stage` beside spot `stage + 1`: finish the chase.
local function finishFrom(tag, stage)
  for n = stage + 1, 2 do
    if n > stage + 1 then enterBeside(n, tag .. " walk " .. n) end
    if not hint(n) then return end
  end
  if stage < 2 then enterBeside(3, tag .. " flowers") end
  catchAtFlowers(tag .. " catch")
end

local function continuePart()
  party({ ACE })
  clearBoxes(); clearBalls()
  addItem(ITEM_MASTER_BALL, 3)
  flagSet(FLAG_CAUGHT_CELEBI, true)
  setChaseVar(0)
  enterBeside(1, "continue stage 0")
  if continueHere("continue beside the south sand") then
    standsAt("continue beside the south sand", 1, 0)
    hint(1)
  end
  if continueHere("continue after the first hint") then
    movedTo("continue after the first hint", 2, 1)
    enterBeside(2, "continue middle")
    hint(2)
  end
  if continueHere("continue after the second hint") then
    movedTo("continue after the second hint", 3, 2)
    enterBeside(3, "continue flowers")
    standsAt("continue flowers", 3, 2)
  end
  if continueHere("continue beside the flowers") then
    standsAt("continue beside the flowers", 3, 2)
    catchAtFlowers("continue catch")
  end
  if continueHere("continue after the catch") then
    standsAt("continue after the catch", nil, 3)
  end

  -- Saves made on 4354136b20 at each stage, beside the Pichu.
  for stage = 0, 2 do
    local fixture = "pichu_4354136b20_stage" .. stage
    local f = io.open(here .. "fixtures/" .. fixture .. ".srm", "rb")
    local img = f and f:read("a")
    if f then f:close() end
    if F.check(fixture .. ": fixture present", img ~= nil and #img >= 0x20000) then
      local path = OUTDIR .. fixture .. ".sav"
      f = assert(io.open(path, "wb")); f:write(img:sub(1, 0x20000)); f:close()
      client.loadsave(path)
      client.reboot_core()
      F.idle(60)
      if F.check(fixture .. ": Continue lands in the forest", F.boot(GRP_FOREST, true) and F.mapn() == MAP_FOREST) then
        waitControl(600); F.idle(60)
        findOpcodes()
        F.shot(fixture .. "_continued")
        standsAt(fixture, stage + 1, stage)
        finishFrom(fixture, stage)
      end
    end
  end
end

F.run(function()
  if not F.boot(100) then F.check("boot to overworld", false); F.finish(); return end
  findOpcodes()
  local fb = F.sb1() + S.SaveBlock1.flags + 0x948 // 8
  F.w8(fb, F.r8(fb) | 3)                                    -- Pokemon and Pokedex menus
  for _, badge in ipairs({ 0x956, 0xA52, 0x63FF }) do flagSet(badge, true) end   -- a Lv. 100 lead obeys
  setTextSpeed(2); setNicknames(true)
  party({ ACE })
  clearBoxes(); clearBalls()
  addItem(ITEM_MASTER_BALL, 3)
  if ONLY == "continue" then continuePart(); F.finish(); return end

  -- 1. Before the shrine Celebi is caught there is no Pichu.
  flagSet(FLAG_CAUGHT_CELEBI, false)
  if not F.check("warped beside the south sand", enterBeside(1, "no celebi")) then F.finish(); return end
  F.check("no Celebi: no Pichu, its hide flag set", pichu() == nil and flagGet(FLAG_TEMP_1) and chaseVar() == 0,
    string.format("object=%s temp=%s var=%d", tostring(pichu() ~= nil), tostring(flagGet(FLAG_TEMP_1)), chaseVar()))
  F.shot("no_celebi")

  -- 2. With the Celebi caught: the first hint.
  flagSet(FLAG_CAUGHT_CELEBI, true)
  enterBeside(1, "first")
  hint(1)

  -- 3. Out of order: nothing waits at the flowers yet.
  enterBeside(3, "early flowers")
  F.check("the flowers are empty while the Pichu is on the middle sand", pichu() == nil and chaseVar() == 1)

  -- 4. Save beside it on the middle sand, soft reset, Continue.
  enterBeside(2, "middle")
  F.check("middle sand: saved beside the Pichu", pichu() ~= nil and driveSave() == "done")
  softReset()
  if not F.check("Continue lands in the forest", F.boot(GRP_FOREST, true) and F.mapn() == MAP_FOREST) then F.finish(); return end
  waitControl(600); F.idle(60)
  findOpcodes()
  F.shot("continue_middle")
  hint(2)

  -- 5. At the flowers: running leaves it there.
  enterBeside(3, "flowers")
  local r = playWith("run", { move = function() return "run" end }, "RAN")
  if r then F.check("run: the Pichu stays and the chase holds", pichu() ~= nil and chaseVar() == 2) end

  -- 6. Knocked out: it slips away, and it is back on the next visit.
  r = playWith("faint", { move = function() return 0 end }, "WON")
  if r then
    F.check("faint: it is gone for now and the chase holds", pichu() == nil and chaseVar() == 2,
      string.format("object=%s var=%d", tostring(pichu() ~= nil), chaseVar()))
  end
  enterBeside(3, "after faint")
  F.check("after a knock-out it is back at the flowers", pichu() ~= nil and chaseVar() == 2)

  -- 7. Whiteout: a lone Lv. 2 Magikarp loses to it.
  party({ { SP.MAGIKARP, 2, { MV.SPLASH } } })
  r = playWith("whiteout", { move = function() return 0 end, maxFrames = 60000 }, "LOST")
  if r then
    F.check("whiteout: the player woke up outside the forest", not (F.grp() == GRP_FOREST and F.mapn() == MAP_FOREST),
      string.format("grp=%d map=%d", F.grp(), F.mapn()))
    F.check("whiteout: the chase holds", chaseVar() == 2)
  end
  party({ ACE })
  enterBeside(3, "after whiteout")
  F.check("after a whiteout it is back at the flowers", pichu() ~= nil and chaseVar() == 2)

  -- 8. Caught with a full party: it goes to the PC and never comes back.
  party({ ACE, { SP.PIDGEY, 30 }, { SP.RATTATA, 30 }, { SP.WEEDLE, 30 }, { SP.ZIGZAGOON, 30 }, { SP.POOCHYENA, 30 } })
  local threw = false
  r = playWith("catch", { move = function() if not threw then threw = true; return "bag" end return "bag" end,
    bag = { "A", "A" }, nick = false, swap = nil }, "CAUGHT")
  if r then
    F.check("catch: the chase is over", chaseVar() == 3 and pichu() == nil, string.format("var=%d object=%s", chaseVar(), tostring(pichu() ~= nil)))
    F.check("catch: the Pichu went to the PC", (r.after.targetWhere or ""):find("box", 1, true) ~= nil, tostring(r.after.targetWhere))
  end
  enterBeside(3, "after catch")
  F.check("after the catch the flowers stay empty", pichu() == nil and flagGet(FLAG_TEMP_1) and chaseVar() == 3)
  for n = 1, 2 do
    enterBeside(n, "after catch " .. n)
    F.check("after the catch spot " .. n .. " stays empty", pichu() == nil and flagGet(FLAG_TEMP_1))
  end

  -- 9. The chase again under seeded mashes (the var is rewound as setup).
  party({ ACE })
  for round = 1, 2 do
    setChaseVar(0)
    enterBeside(1, "mash")
    if hint(1, true) then
      enterBeside(2, "mash")
      if hint(2, true) then
        enterBeside(3, "mash")
        local m = playWith("mash" .. round, { move = function() return 0 end, mashAll = true, maxFrames = 30000 })
        if m then
          F.check("mash" .. round .. ": the var matches the outcome", chaseVar() == (m.caught and 3 or 2),
            string.format("var=%d outcome=%s", chaseVar(), tostring(m.outcome)))
        end
      end
    end
  end

  -- 10. Save and Continue at every stage, and the saves from 4354136b20.
  party({ ACE })
  continuePart()

  F.finish()
end)
