-- The Union Cave Lapras and its Victory Catch, played adversarially (PRs #994, #1000, #1001).
--
-- Setup builds the party, the bag, the PC and the clock (a Friday), warps to the shore of Union
-- Cave B2F, and from there everything is real input: Surf out to the Lapras, talk to it, fight it
-- with moves picked on the battle menu, and answer the offer, the Ball pocket, the nickname
-- prompt, the full-party prompt, the party screen and the naming screen.
--
-- Cases: Yes and a Ball; No by B and by the cursor; an empty Ball pocket; a full party with full
-- boxes; a full party with room in the PC (sent to the box, and swapped into the party); backing
-- out of the Ball pocket; a Ball thrown before the win (refused, nothing spent, no R shortcut);
-- the pocket lock (Left, Right, L and R in the Ball pocket); a faint by poison at the end of the
-- turn; the lead fainting first (Explosion, Final Gambit, Perish Song with a second Pokemon behind
-- it); running; nicknames on (naming screen) and off; a level-up with an evolution after the
-- catch; the recoil of the move that wins (paid once whether the Ball is thrown or not, and no
-- offer when it takes the last Pokemon); leaving and coming back after each outcome; another
-- weekday; seeded mashes.
--
-- After every case: no crash, the field is walkable, the party and PC decode cleanly with nothing
-- duplicated or lost, the Ball count is what the case spent, the one-battle flag is clear, and the
-- Lapras object and its two flags agree with the outcome.
--
-- PW_VC_ONLY=<text> runs the cases whose tag contains <text>. PW_VC_SEED=<n> reseeds the mashes.
-- PW_VC_TRACE=<n> logs the driver state every n frames.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "VictoryCatchStress")

local ONLY = os.getenv("PW_VC_ONLY")
local TRACE = tonumber(os.getenv("PW_VC_TRACE") or "")
local SEED = tonumber(os.getenv("PW_VC_SEED") or "") or 9412

local PARTY_SIZE, BOX_SLOTS = 6, 14 * 30
local MAX_SPECIES_BITS = 0x7FF
local GRP_CAVE, MAP_B2F, MAP_B1F = 82, 4, 3                 -- MAP_UNION_CAVE_B2F, MAP_UNION_CAVE_B1F
local SHORE = { 5, 35 }                                      -- land beside the Lapras's water
local LAPRAS_XY, LOCALID_LAPRAS = { 15, 35 }, 6
local FLAG_HIDE_LAPRAS, FLAG_CAUGHT_LAPRAS = 0x6015, 0x6039
local FLAG_VICTORY_CATCH = 0x4006
local FLAG_JOHTO_BASE = 0x6000
local REGION_JOHTO = 2
local SPECIAL_GET_DAY_OF_WEEK = 334                         -- ScriptGetDayOfWeek in data/specials.inc
local WEEKDAY_FRI = 5
local VAR_REPEL_STEP_COUNT = 0x4021
local POCKET_BALLS = 1
local ITEM_POKE_BALL, ITEM_GREAT_BALL, ITEM_MASTER_BALL, ITEM_SURF_TOOL = 1, 2, 4, 876
local ITEM_LIFE_ORB = 479
local SP = { LAPRAS = 131, MEWTWO = 9, CATERPIE = 10, METAPOD = 11, MAGIKARP = 129, PIDGEY = 16,
             RATTATA = 19, WEEDLE = 13, ZIGZAGOON = 263, POOCHYENA = 261 }
local MV = { SWIFT = 129, FALSE_SWIPE = 206, TOXIC = 92, EXPLOSION = 153, FINAL_GAMBIT = 515,
             PERISH_SONG = 195, CELEBRATE = 606, SPLASH = 150, TACKLE = 33, DOUBLE_EDGE = 38 }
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
  local c = { total = 0, dups = 0, pids = {}, bad = 0, where = {}, lapras = 0 }
  local function add(a, where)
    local m = monAt(a)
    if m.present then
      c.total = c.total + 1
      if c.pids[m.pid] then c.dups = c.dups + 1 end
      c.pids[m.pid] = m.species
      c.where[m.pid] = where
      if m.species == SP.LAPRAS then c.lapras = c.lapras + 1; c.laprasWhere = where end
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
local function giveMon(species, lv, moves, heldItem)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, lv)
  if moves then
    -- createmon reads a flag word, then one halfword per flagged field: bit 0 the held item, bits 17 to 20 the moves.
    le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20) | (heldItem and 1 or 0))
    if heldItem then le16(b, heldItem) end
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
  F.w32(S.gCurrentRegion, REGION_JOHTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_JOHTO)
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
local function laprasShown() return objectByLocalId(LOCALID_LAPRAS) ~= nil end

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
    elseif b == 0xAB then t[#t + 1] = "!" elseif b == 0xAC then t[#t + 1] = "?" elseif b == 0xB4 then t[#t + 1] = "'"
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
--   shotText       -> needles; the first battle line holding one is shot once it has printed
local MASH = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right", "A", "B", "A" }
local function drive(o)
  local r = { texts = {}, offerSeen = false, offers = 0, bagVisits = 0, nickPrompt = false, swapPrompt = false,
              named = false, evo = false, crash = false, frozen = false, field = false, turns = 0,
              selfLost = 0, foeDealt = 0 }
  local lastLead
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
      -- HP the lead loses once the Lapras is down is what its own move or item cost it; before that it is
      -- the Lapras's doing (an Ice Shard goes first).
      local hp, fmax = leadHp(), F.r16(foe() + S.BattlePokemon.maxHP)
      if fmax > 0 and fmax < 1000 then r.foeMax = fmax end
      if lastLead and hp < lastLead and F.outcome() == 0 then      -- the battle's memory is cleared once it is over
        if foeHp() == 0 then r.selfLost = r.selfLost + (lastLead - hp) else r.foeDealt = r.foeDealt + (lastLead - hp) end
      end
      if F.battlers() >= 2 then lastLead = hp end
      if F.outcome() ~= 0 then r.outcome = F.outcome() end
      local t = battleText()
      if t ~= lastText then
        lastText = t
        r.texts[#r.texts + 1] = t
        if t:find("is beaten", 1, true) then r.offerSeen = true end
        for _, needle in ipairs(o.shotText or {}) do
          if not r.textShot and t:find(needle, 1, true) then r.textShot = true; F.idle(60); F.shot(o.tag .. "_line") end
        end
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
      if mashing then
        key = MASH[rnd(#MASH) + 1]
      elseif not r.sawBattle then
        key = "A"                                   -- the Lapras's own messages
      elseif bag then
        r.bagPocket = F.r8(S.gBagPosition + 5)
        if i >= bagNext then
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

-- ---- one visit ---------------------------------------------------------------------------------
local function toShore(tag)
  -- Leave and come back so ON_TRANSITION places the Lapras for today.
  if not warp(GRP_CAVE, MAP_B1F, 23, 41, tag .. " out") then
    F.L("  B1F landing differs; continuing")
  end
  local ok = warp(GRP_CAVE, MAP_B2F, SHORE[1], SHORE[2], tag .. " in")
  varSet(VAR_REPEL_STEP_COUNT, 250)
  return ok
end

local function surfToLapras(tag)
  if not surfing() then
    F.face("Right"); F.idle(20)
    for _ = 1, 8 do
      F.press("A", 2); F.idle(40)
      if surfing() then break end
    end
    F.idle(200)
  end
  if not surfing() then F.shot(tag .. "_nosurf"); return false end
  -- The Lapras wanders a tile around its home, so chase its live position and talk the moment
  -- the player is beside it. Its script locks it in place.
  for _ = 1, 80 do
    if inBattle() then return false end
    local o = objectByLocalId(LOCALID_LAPRAS)
    if not o then return false end
    local x, y = F.pos()
    local dx, dy = o.x - x, o.y - y
    if math.abs(dx) + math.abs(dy) == 1 then
      F.face(dx == 1 and "Right" or dx == -1 and "Left" or dy == 1 and "Down" or "Up")
      F.press("A", 2); F.idle(12)
      if scriptStatus() == 0 or F.r8(S.sLockFieldControls) ~= 0 then return true end
    elseif math.abs(dx) > 1 or (dx ~= 0 and dy ~= 0 and math.abs(dy) == 1) then
      F.step(dx > 0 and "Right" or "Left")
    else
      F.step(dy > 0 and "Down" or "Up")
    end
    F.idle(4)
  end
  return false
end

local function backToShore()
  for _ = 1, 40 do
    local x = F.pos()
    if x <= SHORE[1] then break end
    if not F.step("Left") then break end
  end
end

local CUR = ""
local function visit(o)
  if ONLY and not o.tag:find(ONLY, 1, true) then return nil end
  F.L("== " .. o.tag)
  CUR = o.tag
  clearParty()
  for _, m in ipairs(o.party) do giveMon(m[1], m[2], m[3], m[4]) end
  if o.leadHp then F.w16(partyAddr(0) + S.Pokemon.hp, o.leadHp) end   -- the lead walks in already hurt
  clearBoxes()
  if o.boxesFull then fillBoxes(o.boxFree or 0) end
  clearBalls()
  for _, b in ipairs(o.balls or { { ITEM_POKE_BALL, 1 } }) do addItem(b[1], b[2]) end
  setNicknames(o.nicknames ~= false)
  setTextSpeed(o.text or 2)
  flagSet(0x21, o.shared or false)
  if not o.keepCaught then flagSet(FLAG_CAUGHT_LAPRAS, false) end
  if not F.check(o.tag .. ": at the shore", toShore(o.tag)) then return nil end
  local shown = laprasShown()
  if o.expectAbsent then
    F.check(o.tag .. ": no Lapras in the water", not shown and flagGet(FLAG_HIDE_LAPRAS))
    return nil
  end
  if not F.check(o.tag .. ": the Lapras is in the water", shown and not flagGet(FLAG_HIDE_LAPRAS)) then return nil end

  local before = census()
  local ballsBefore = ballCount()
  local hp0, max0 = F.r16(partyAddr(0) + S.Pokemon.hp), F.r16(partyAddr(0) + S.Pokemon.maxHP)
  if not F.check(o.tag .. ": surfed up to the Lapras", surfToLapras(o.tag), string.format("pos=(%d,%d)", F.pos())) then
    F.shot(o.tag .. "_nav"); return nil
  end
  local r = drive(o)
  F.L(string.format("  drive: outcome=%s turns=%d offer=%s bag=%d(pocket %s) nick=%s swap=%s named=%s evo=%s field=%s crash=%s frozen=%s",
    tostring(r.outcome), r.turns, tostring(r.offerSeen), r.bagVisits, tostring(r.bagPocket), tostring(r.nickPrompt),
    tostring(r.swapPrompt), tostring(r.named), tostring(r.evo), tostring(r.field), tostring(r.crash), tostring(r.frozen)))
  r.hp0, r.max0 = hp0, max0
  F.L(string.format("  lead hp %d/%d -> %d/%d, %d to itself and %d to the Lapras (max HP %s)", hp0, max0,
    F.r16(partyAddr(0) + S.Pokemon.hp), F.r16(partyAddr(0) + S.Pokemon.maxHP), r.selfLost, r.foeDealt, tostring(r.foeMax)))
  F.check(o.tag .. ": no crash or freeze", not r.crash and not r.frozen)
  F.check(o.tag .. ": the flag was set during the battle", r.flagInBattle == true)
  if not F.check(o.tag .. ": control returns on the field", r.field and waitControl(600)) then
    F.shot(o.tag .. "_stuck")
    F.L("  last texts: " .. table.concat(r.texts, " | ", math.max(1, #r.texts - 5)))
    return r
  end
  F.idle(40); F.shot(o.tag .. "_after")
  F.check(o.tag .. ": the one-battle flag is clear afterwards", not flagGet(FLAG_VICTORY_CATCH))
  local ok, detail = partySane()
  F.check(o.tag .. ": party decodes cleanly", ok, detail)
  local after = census()
  local caught = r.outcome == OUT.CAUGHT
  r.caught, r.after, r.before = caught, after, before
  r.ballsSpent = ballsBefore - ballCount()
  if o.want then
    F.check(o.tag .. ": outcome is " .. o.want, r.outcome == OUT[o.want], "outcome=" .. tostring(r.outcome))
  end
  F.check(o.tag .. (caught and ": one Lapras more, nothing duplicated or lost" or ": no catch, party and PC unchanged"),
    after.total == before.total + (caught and 1 or 0) and after.dups == before.dups and after.bad == 0
      and after.lapras == before.lapras + (caught and 1 or 0),
    string.format("before=%d after=%d dups=%d/%d bad=%d lapras=%d at %s", before.total, after.total, before.dups,
      after.dups, after.bad, after.lapras, tostring(after.laprasWhere)))
  F.check(o.tag .. ": Balls spent " .. (caught and 1 or (o.spend or 0)), r.ballsSpent == (caught and 1 or (o.spend or 0)),
    "spent=" .. r.ballsSpent)
  if o.whiteout then
    -- The battle was lost, so the player is at the last heal point and the cave is left behind.
    F.check(o.tag .. ": the caught flag is clear", not flagGet(FLAG_CAUGHT_LAPRAS))
    F.check(o.tag .. ": the player left the cave", not (F.grp() == GRP_CAVE and F.mapn() == MAP_B2F),
      string.format("grp=%d map=%d", F.grp(), F.mapn()))
    if o.check then o.check(r) end
    return r
  end
  -- The object and the two flags after each outcome.
  local ran = r.outcome == OUT.RAN or r.outcome == 5
  F.check(o.tag .. ": the Lapras " .. (ran and "is still in the water" or "has left the water"),
    laprasShown() == ran and flagGet(FLAG_HIDE_LAPRAS) == not ran,
    string.format("shown=%s hide=%s", tostring(laprasShown()), tostring(flagGet(FLAG_HIDE_LAPRAS))))
  F.check(o.tag .. ": the caught flag is " .. (caught and "set" or "clear"), flagGet(FLAG_CAUGHT_LAPRAS) == caught)
  -- The field is walkable: surf a tile back and forth.
  local x0 = F.pos()
  local moved = F.step("Left")
  F.check(o.tag .. ": the player can move", moved and F.pos() < x0, string.format("x %d -> %d", x0, (F.pos())))
  if o.check then o.check(r) end
  backToShore()
  return r
end

local function sawText(r, needle)
  for _, t in ipairs(r.texts) do if t:find(needle, 1, true) then return true end end
  return false
end

F.run(function()
  if not F.boot(100) then F.check("boot to overworld", false); F.finish(); return end
  findOpcodes()
  F.check("catch commands found in the command table", cmdOpcode.nick and cmdOpcode.give)
  local fb = F.sb1() + S.SaveBlock1.flags + 0x948 // 8
  F.w8(fb, F.r8(fb) | 3)                                    -- Pokemon and Pokedex menus
  addItem(ITEM_SURF_TOOL, 1)
  for _, badge in ipairs({ 0x956, 0xA52, 0x63FF }) do flagSet(badge, true) end   -- eighth badge of each region: a Lv. 100 lead obeys

  -- A Friday afternoon by the game's own weekday special.
  local friday
  local d0 = now()
  for d = d0 + 1, d0 + 7 do
    windTo(d, 14, 0); F.idle(4)
    if weekday() == WEEKDAY_FRI then friday = d; break end
  end
  F.check("found a Friday on the clock", friday ~= nil, "day=" .. tostring(friday))
  if not friday then F.finish(); return end

  local ACE = { SP.MEWTWO, 100, { MV.SWIFT, MV.FALSE_SWIPE, MV.TOXIC, MV.CELEBRATE } }
  local BENCH = { SP.RATTATA, 30, { MV.TACKLE } }
  local FULL = { ACE, BENCH, { SP.PIDGEY, 30 }, { SP.WEEDLE, 30 }, { SP.ZIGZAGOON, 30 }, { SP.POOCHYENA, 30 } }
  local swift = function() return 0 end

  -- 1. Yes, one Poke Ball, nicknames on and declined.
  visit({ tag = "yes_ball", party = { ACE }, move = swift, offer = "yes", nick = false, want = "CAUGHT",
    check = function(r)
      F.check("yes_ball: the offer was shown and one Ball pocket visit made", r.offerSeen and r.bagVisits == 1)
      F.check("yes_ball: the Bag opened on the Ball pocket", r.bagPocketAtOpen == POCKET_BALLS, "pocket=" .. tostring(r.bagPocketAtOpen))
      F.check("yes_ball: nickname prompt shown", r.nickPrompt)
      F.check("yes_ball: Lapras joined the party at 1 HP or more", r.after.laprasWhere == "party1"
        and F.r16(partyAddr(1) + S.Pokemon.hp) >= 1, tostring(r.after.laprasWhere))
    end })
  -- 2. Once caught it never returns, Friday or not.
  visit({ tag = "caught_gone", party = { ACE }, keepCaught = true, expectAbsent = true })
  -- 3. No with B: it faints, and the same Friday it is back on the next visit.
  visit({ tag = "decline_b", party = { ACE }, move = swift, offer = "b", want = "WON",
    check = function(r) F.check("decline_b: offer shown, Bag never opened", r.offerSeen and r.bagVisits == 0) end })
  -- 4. No with the cursor.
  visit({ tag = "decline_cursor", party = { ACE }, move = swift, offer = "no", want = "WON",
    check = function(r) F.check("decline_cursor: offer shown, Bag never opened", r.offerSeen and r.bagVisits == 0) end })
  -- 5. Empty Ball pocket.
  visit({ tag = "no_balls", party = { ACE }, balls = {}, move = swift, offer = "yes", want = "WON",
    check = function(r)
      F.check("no_balls: told there are no Balls, no offer", sawText(r, "no Pok") and not r.offerSeen and r.bagVisits == 0)
    end })
  -- 6. Full party and full boxes.
  -- The line is the battle's own one for a Ball with no room (STRINGID_BOXISFULL, the Safari Ball's).
  visit({ tag = "no_room", party = FULL, boxesFull = true, move = swift, offer = "yes", want = "WON",
    shotText = { "BOX is full", "no room" },
    check = function(r)
      F.check("no_room: told the BOX is full, as a Ball is in battle, no offer",
        sawText(r, "The BOX is full! You can't catch any more!") and not r.offerSeen and r.bagVisits == 0,
        table.concat(r.texts, " | "):sub(-300))
    end })
  -- 7. Yes, then back out of the Ball pocket: nothing spent, it faints.
  visit({ tag = "bag_back", party = { ACE }, move = swift, offer = "yes", bag = { "B" }, want = "WON",
    check = function(r) F.check("bag_back: Bag opened once", r.bagVisits == 1) end })
  -- 8. The Ball pocket is locked: Left, Right, L and R stay on it, then the throw.
  visit({ tag = "pocket_lock", party = { ACE }, move = swift, offer = "yes", nicknames = false,
    balls = { { ITEM_GREAT_BALL, 3 } }, bag = { "Left", "Right", "L", "R", "Left", "A", "A" }, want = "CAUGHT",
    onBag = function() F.shot("pocket_lock_bag") end,
    check = function(r)
      F.check("pocket_lock: still the Ball pocket after Left, Right, L, R", r.bagPocket == POCKET_BALLS, "pocket=" .. tostring(r.bagPocket))
      F.check("pocket_lock: nicknames off, no prompt", not r.nickPrompt)
    end })
  -- 9. A Ball before the win is refused, costs nothing, and the fight goes on.
  local tried = false
  visit({ tag = "ball_before_win", party = { ACE }, offer = "b", want = "WON",
    move = function(r) if not tried then tried = true; r.rBefore = F.r8(S.gLastUsedBallMenuPresent); return "bag" end return 0 end,
    bag = { "Right", "A", "A" }, shotBag = true,
    check = function(r)
      F.check("ball_before_win: no R shortcut while it is unbeaten", r.rBefore == 0, "present=" .. tostring(r.rBefore))
      F.check("ball_before_win: the Bag was opened and the fight went on", r.bagVisits >= 1 and r.offerSeen)
    end })
  -- 10. Full party, room in the PC: sent to the box.
  visit({ tag = "full_to_box", party = FULL, move = swift, offer = "yes", nicknames = false, want = "CAUGHT",
    check = function(r)
      F.check("full_to_box: asked where to send it; it went to a box", r.swapPrompt and (r.after.laprasWhere or ""):find("box", 1, true) ~= nil,
        tostring(r.after.laprasWhere))
    end })
  -- 11. Full party, swapped in for slot 3, nickname typed.
  visit({ tag = "full_swap", party = FULL, move = swift, offer = "yes", nick = true, swap = 3, want = "CAUGHT",
    check = function(r)
      F.check("full_swap: Lapras took a party slot, naming screen seen", r.swapPrompt and r.named
        and (r.after.laprasWhere or ""):find("party", 1, true) ~= nil, tostring(r.after.laprasWhere))
    end })
  -- 12. Poison at the end of the turn (tryfaintmon's offer).
  visit({ tag = "poison", party = { ACE }, offer = "yes", nicknames = false, want = "CAUGHT",
    move = function()
      if foeHp() > 1 then return 1 end
      if (foeStatus() & STATUS1_PSN_ANY) == 0 then return 2 end
      return 3
    end,
    check = function(r) F.check("poison: offer shown", r.offerSeen) end })
  -- 13. The lead explodes with a second Pokemon behind it.
  visit({ tag = "explosion", party = { { SP.MEWTWO, 100, { MV.EXPLOSION } }, BENCH }, move = swift, offer = "yes",
    nicknames = false, want = "CAUGHT", check = function(r) F.check("explosion: offer shown", r.offerSeen) end })
  visit({ tag = "explosion_decline", party = { { SP.MEWTWO, 100, { MV.EXPLOSION } }, BENCH }, move = swift, offer = "b",
    want = "WON", check = function(r) F.check("explosion_decline: offer shown", r.offerSeen) end })
  -- 14. Final Gambit.
  visit({ tag = "final_gambit", party = { { SP.MEWTWO, 100, { MV.FINAL_GAMBIT } }, BENCH }, move = swift, offer = "yes",
    nicknames = false, want = "CAUGHT", check = function(r) F.check("final_gambit: offer shown", r.offerSeen) end })
  -- 15. Perish Song takes both at the end of the turn.
  visit({ tag = "perish", party = { { SP.MEWTWO, 100, { MV.PERISH_SONG, MV.CELEBRATE } }, BENCH }, offer = "yes",
    nicknames = false, want = "CAUGHT", maxFrames = 60000,
    move = function(r) return r.turns <= 1 and 0 or 1 end,
    check = function(r) F.check("perish: offer shown", r.offerSeen) end })
  visit({ tag = "perish_decline", party = { { SP.MEWTWO, 100, { MV.PERISH_SONG, MV.CELEBRATE } }, BENCH }, offer = "no",
    want = "WON", maxFrames = 60000,
    move = function(r) return r.turns <= 1 and 0 or 1 end,
    check = function(r) F.check("perish_decline: offer shown", r.offerSeen) end })
  -- 16. Running leaves it in the water and clears the flag.
  visit({ tag = "run", party = { ACE }, move = function() return "run" end, offer = "b", want = "RAN" })
  -- 17. A level-up and an evolution on the catch EXP (shared EXP on).
  visit({ tag = "evolve", party = { ACE, { SP.CATERPIE, 6 } }, shared = true, move = swift, offer = "yes",
    nicknames = false, want = "CAUGHT", pageKey = "A", maxFrames = 60000,
    check = function(r)
      F.check("evolve: the Caterpie evolved after the catch", r.evo and monAt(partyAddr(1)).species ~= SP.CATERPIE,
        "species=" .. tostring(monAt(partyAddr(1)).species))
    end })
  -- 18. The move that wins has recoil (#1023). The catch ends the battle, so the recoil is paid before the
  -- offer: once, the same with a Ball thrown as without, and with no offer when it takes the last Pokemon.
  local EDGE = { SP.MEWTWO, 100, { MV.DOUBLE_EDGE } }
  local MASTER = { { ITEM_MASTER_BALL, 1 } }
  local function leadHpNow() return F.r16(partyAddr(0) + S.Pokemon.hp), F.r16(partyAddr(0) + S.Pokemon.maxHP) end
  -- Double-Edge takes a third (33%) of the damage dealt, and the one hit deals the Lapras's whole HP.
  local function paidRecoil(tag)
    return function(r)
      local hp, mx = leadHpNow()
      local want = (r.foeMax or 0) * 33 // 100
      F.check(tag .. ": offer shown, recoil message shown", r.offerSeen and sawText(r, "recoil"))
      F.check(tag .. ": the attacker paid the recoil once", want > 0 and r.selfLost == want and mx - hp == want + r.foeDealt,
        string.format("recoil=%d want=%d hp=%d/%d", r.selfLost, want, hp, mx))
    end
  end
  visit({ tag = "recoil_yes", party = { EDGE }, balls = MASTER, move = swift, offer = "yes", nicknames = false, want = "CAUGHT",
    check = paidRecoil("recoil_yes") })
  visit({ tag = "recoil_decline", party = { EDGE }, balls = MASTER, move = swift, offer = "b", want = "WON",
    check = paidRecoil("recoil_decline") })
  -- The lead at 10 HP with a second Pokemon behind it: it faints to the recoil, and the win still gets its offer.
  visit({ tag = "recoil_faint_bench", party = { EDGE, BENCH }, leadHp = 10, balls = MASTER, move = swift, offer = "yes",
    nicknames = false, want = "CAUGHT",
    check = function(r)
      local hp = leadHpNow()
      F.check("recoil_faint_bench: offer shown", r.offerSeen)
      F.check("recoil_faint_bench: the attacker fainted to its recoil", hp == 0 and sawText(r, "recoil"), "hp=" .. hp)
    end })
  -- The only Pokemon, too hurt to take the recoil: both faint, the battle is not won, and there is no offer
  -- and no Ball spent. 10 HP outlasts a level 20 Ice Shard, so the Lapras cannot settle it first.
  local lastOutcome = {}
  for _, answer in ipairs({ "yes", "b" }) do
    visit({ tag = "recoil_last_" .. answer, party = { EDGE }, leadHp = 10, balls = MASTER, move = swift, offer = answer,
      whiteout = true, maxFrames = 60000,
      check = function(r)
        lastOutcome[answer] = r.outcome
        F.check("recoil_last_" .. answer .. ": both fainted, so the battle was drawn or lost",
          r.outcome == OUT.DREW or r.outcome == OUT.LOST, "outcome=" .. tostring(r.outcome))
        F.check("recoil_last_" .. answer .. ": no offer, the Bag never opened", not r.offerSeen and r.bagVisits == 0,
          string.format("offer=%s bag=%d", tostring(r.offerSeen), r.bagVisits))
        F.check("recoil_last_" .. answer .. ": the recoil was shown", sawText(r, "recoil"))
      end })
  end
  F.check("recoil_last: the same outcome whichever answer was ready", ONLY ~= nil and lastOutcome.yes == nil
    or lastOutcome.yes == lastOutcome.b, string.format("yes=%s b=%s", tostring(lastOutcome.yes), tostring(lastOutcome.b)))
  -- The same for a Life Orb, whose cost is also paid after the hit that wins.
  local ORB = { SP.MEWTWO, 100, { MV.SWIFT }, ITEM_LIFE_ORB }
  local function paidOrb(tag)
    return function(r)
      local hp, mx = leadHpNow()
      F.check(tag .. ": offer shown", r.offerSeen)
      F.check(tag .. ": the Life Orb took a tenth of its holder's HP once", r.selfLost == mx // 10 and mx - hp == mx // 10 + r.foeDealt,
        string.format("cost=%d want=%d hp=%d/%d", r.selfLost, mx // 10, hp, mx))
    end
  end
  visit({ tag = "orb_yes", party = { ORB }, balls = MASTER, move = swift, offer = "yes", nicknames = false, want = "CAUGHT",
    check = paidOrb("orb_yes") })
  visit({ tag = "orb_decline", party = { ORB }, balls = MASTER, move = swift, offer = "b", want = "WON",
    check = paidOrb("orb_decline") })
  for _, answer in ipairs({ "yes", "b" }) do
    visit({ tag = "orb_last_" .. answer, party = { ORB }, leadHp = 10, balls = MASTER, move = swift, offer = answer,
      whiteout = true, maxFrames = 60000,
      check = function(r)
        F.check("orb_last_" .. answer .. ": both fainted, so the battle was drawn or lost",
          r.outcome == OUT.DREW or r.outcome == OUT.LOST, "outcome=" .. tostring(r.outcome))
        F.check("orb_last_" .. answer .. ": no offer, the Bag never opened", not r.offerSeen and r.bagVisits == 0,
          string.format("offer=%s bag=%d", tostring(r.offerSeen), r.bagVisits))
      end })
  end
  -- 19. Seeded mashes from the offer on. Outcomes are free; the invariants in visit() are not.
  for k = 1, 4 do
    visit({ tag = "mash" .. k, party = (k % 2 == 0) and FULL or { ACE, BENCH }, balls = { { ITEM_POKE_BALL, 2 }, { ITEM_GREAT_BALL, 1 } },
      move = swift, offer = "mash", spend = 0, maxFrames = 30000 })
  end
  -- 20. Any other weekday: no Lapras.
  windTo(friday + 1, 14, 0); F.idle(4)
  visit({ tag = "saturday", party = { ACE }, expectAbsent = true })

  F.finish()
end)
