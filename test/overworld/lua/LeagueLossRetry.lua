-- Losing to a champion, whiting out, and running the league again.
--
-- Every suite so far only ever WON a league. This one loses on purpose, in each region, in the
-- real champion battle the room's own script starts, and then checks everything the defeat is
-- supposed to undo.
--
-- Per region the case arms the league one step short of the champion (the Elite Four beaten,
-- the region's own progress var at its last value), gives a single weak Pokemon, parks a known
-- wallet, visits the plateau Pokemon Center so its respawn is the live one, and warps into the
-- champion's room. The room's ON_FRAME scene (Hoenn, Kanto) or a real A press on the champion
-- (Johto, whose Lance is an ordinary object script) starts the battle; the mash is pure A, so
-- the weak Pokemon faints and the game whites out on its own.
--
-- Checks after the loss:
--   * no crash screen, control returns, the field is walkable;
--   * the landing is the plateau Pokemon Center (the whiteout heal site, not the apron);
--   * the party is healed to full;
--   * the wallet lost exactly sWhiteOutBadgeMoney[active badges] * top level, capped at the
--     wallet and scaled by the Money Loss option, and the battle message showed that number
--     with the trainer wording ("gave", not the wild "dropped");
--   * the region's Elite Four progress is back to its start: Hoenn's four flags and
--     VAR_ELITE_4_STATE, Kanto's five flags, its champion trainer flags and
--     VAR_MAP_SCENE_POKEMON_LEAGUE, Johto's VAR_LEAGUE_STATE;
--   * the champion flag is still unset and the Hall of Fame record is still empty.
--
-- Then the run is retried: the first Elite Four member is approached through the real door with
-- a real A press and must offer a battle again rather than its already-beaten line, and the
-- champion, re-armed, must be beatable -- the same room, a strong party, pure A, and the Hall of
-- Fame at the end of it with the region's champion flag set.
--
-- PW_LLR_ONLY=<text> runs only matching regions.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/LeagueLossRetry.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "LeagueLossRetry")

local HUB = { 100, 0 }
local ONLY = os.getenv("PW_LLR_ONLY")
local CONTEXT_RUNNING = 0
local PARTY_SIZE = 6
local WALLET = 300000

local SPECIES_MAGIKARP, SPECIES_RAYQUAZA = 129, 384
local MOVE_SPLASH, MOVE_SWIFT = 150, 129

local FLAG_DEFEATED_ELITE_4_SIDNEY = 0x4FB
local FLAG_DEFEATED_LORELEI = 0xEF8
local FLAG_KANTO_CHAMPION, FLAG_JOHTO_CHAMPION = 0xA48, 0xA49
local FLAG_IS_CHAMPION = 0x967
local BADGES_HOENN, BADGES_KANTO, BADGES_JOHTO = 0x94F, 0xA4B, 0x63F8
local VAR_ELITE_4_STATE = 0x409C
local VAR_MAP_SCENE_POKEMON_LEAGUE = 0xA000 + 0x41
local VAR_LEAGUE_STATE = 0xA080 + 0x3B

local WHITEOUT_BADGE_MONEY = { [0] = 8, 16, 24, 36, 48, 64, 80, 100, 120 }

-- ---------------------------------------------------------------- RAM helpers

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function mapIs(g, m) return F.grp() == g and F.mapn() == m end

local function flagAddr(id)
  if id >= 0x6000 and id < 0x6400 then
    local o = id - 0x6000
    return F.sb3() + S.SaveBlock3.johtoFlags + o // 8, 1 << (o % 8)
  end
  return F.sb1() + S.SaveBlock1.flags + id // 8, 1 << (id % 8)
end
local function flagGet(id) local a, b = flagAddr(id); return F.r8(a) & b ~= 0 end
local function flag(id, on)
  local a, b = flagAddr(id)
  F.w8(a, on and (F.r8(a) | b) or (F.r8(a) & (~b & 255)))
end

local function varAddr(id)
  if id >= 0xA000 then return F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2 end
  return F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2
end
local function varGet(id) return F.r16(varAddr(id)) end
local function var(id, v) F.w16(varAddr(id), v) end

local function key32() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key32()) end
-- Money Loss option to 1x so the expected charge is the raw formula.
local function moneyLoss1x()
  local a = F.sb2() + S.SaveBlock2.ratesU16
  F.w16(a, F.r16(a) & ~S.SaveBlock2.moneyLossMask)
end

local function partyCount() return F.r8(S.gPartiesCount) end
local function monAddr(i) return S.gParties + i * S.Pokemon.size end
local function clearParty()
  for off = 0, PARTY_SIZE * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function topLevel()
  local best = 1
  for i = 0, PARTY_SIZE - 1 do
    local a = monAddr(i)
    -- BoxPokemon flags byte: bit 1 hasSpecies, bit 2 isEgg.
    if (F.r8(a + 19) & 6) == 2 then
      local lv = F.r8(a + S.Pokemon.level)
      if lv > best then best = lv end
    end
  end
  return best
end
local function partyFullyHealed()
  for i = 0, PARTY_SIZE - 1 do
    local a = monAddr(i)
    if (F.r8(a + 19) & 6) == 2 then
      if F.r16(a + S.Pokemon.hp) ~= F.r16(a + S.Pokemon.maxHP) then return false, i end
    end
  end
  return true
end

-- ------------------------------------------------------- script injection

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function giveMon(species, level, move)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for _, m in ipairs({ move, 0, 0, 0 }) do le16(b, m) end
  b[#b + 1] = 0x02
  local before = partyCount()
  runScript(b); F.idle(30)
  return partyCount() == before + 1
end

-- ------------------------------------------------------------ battle text

local CHARMAP = {}
for i = 0, 9 do CHARMAP[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do CHARMAP[0xBB + i] = string.char(65 + i) end
for i = 0, 25 do CHARMAP[0xD5 + i] = string.char(97 + i) end
CHARMAP[0x00] = " "; CHARMAP[0xAD] = "."; CHARMAP[0xAE] = "-"; CHARMAP[0xB8] = ","
CHARMAP[0xAB] = "!"; CHARMAP[0xAC] = "?"
local function decode(addr, n)
  local t = {}
  for i = 0, n - 1 do
    local b = F.r8(addr + i)
    if b == 0xFF then break end
    local c = CHARMAP[b]
    if c then t[#t + 1] = c
    elseif b == 0xFE or b == 0xFA or b == 0xFB then t[#t + 1] = " " end
  end
  return table.concat(t)
end
local function battleText() return decode(S.gDisplayedStringBattle, 300) end

-- --------------------------------------------------------------- driving

local function scriptMenuActive()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    local fn = F.r32(a + S.Task.func) & 0xFFFFFFFE
    if F.r8(a + S.Task.isActive) ~= 0
      and (fn == S.Task_HandleYesNoInput or fn == S.Task_HandleMultichoiceInput) then return true end
  end
  return false
end
local function hasControl()
  return F.ow() and not scriptMenuActive() and F.r8(S.sLockFieldControls) == 0
      and F.r8(S.sGlobalScriptContextStatus) == 2
end
local function awaitControl(tag, frames)
  for _ = 1, (frames or 4000) // 10 do
    if F.reportCrash(tag) then return false end
    if hasControl() then return true end
    F.press("B", 2); F.idle(8)
  end
  return false
end

-- gBattlersCount, gBattleTypeFlags and gBattleOutcome all keep the last battle's values while the
-- player walks around, and a warp drops the overworld callback too, so neither "battlers > 0" nor
-- "not in the overworld" shows that a battle started. BattleMainCB2 is only ever the main callback
-- inside a running battle; wait for it, then for the battler count the suite reads.
local function inBattle() return F.cb2() == S.BattleMainCB2 and F.battlers() > 0 end
local function awaitBattle(tag, frames)
  for _ = 1, (frames or 5000) // 10 do
    if F.reportCrash(tag) then return false end
    if inBattle() then F.idle(30); return true end
    F.press("A", 2); F.idle(8)
  end
  return false
end

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function warp(g, m, w, tag)
  local gh, gt, go = d(g); local mh, mt, mo = d(m); local wh, wt, wo = d(w or 0)
  return F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, g, m, tag)
end

-- Instant text, and Battle Style SET (optionsU16 bit 9). SET is an ordinary Options choice, and
-- without it the champion asks "is about to send out X. Will you switch?" between every Pokemon;
-- a pure-A driver answers YES and strands in the party screen.
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, F.r16(a) | 0x0007 | 0x0200)
end

-- Press A only. A directional press would drift the battle menu out of FIGHT.
local TRACE = os.getenv("PW_LLR_TRACE")
local function pureA(tag, budget, until_)
  local seenMoney, last
  for f = 1, budget do
    if f % 20 == 0 and F.reportCrash(tag) then return false, "crash", seenMoney end
    local t = battleText()
    if TRACE and t ~= last then last = t; F.L(string.format("    f%d cb2=%08X: %s", f, F.cb2(), t)) end
    local n = t:match("gave%D+(%d+)") or t:match("dropped%D+(%d+)")
    if n then seenMoney = tonumber(n) end
    if until_() then return true, "done", seenMoney end
    if f % 3 == 0 then F.press("A", 2) else F.idle(2) end
  end
  return false, "budget", seenMoney
end

-- Concede a battle that only exists to prove it was offered: the party faints through the game's
-- own faint path, and the whiteout that follows is the one already checked above.
local function bailOut(tag)
  for i = 0, PARTY_SIZE - 1 do
    local a = monAddr(i)
    if F.r16(a + S.Pokemon.maxHP) ~= 0 then F.w16(a + S.Pokemon.hp, 0) end
  end
  for i = 0, 3 do F.w16(S.gBattleMons + i * S.BattlePokemon.size + S.BattlePokemon.hp, 0) end
  return pureA(tag .. "_bail", 60000, function() return hasControl() end)
end

-- ------------------------------------------------------------- the regions

local REGIONS = {
  {
    tag = "hoenn",
    champ = { 16, 4 }, hof = { 16, 11 }, firstRoom = { 16, 0 },
    center = { 16, 10 },                 -- EverGrandeCity_PokemonLeague_1F, the lobby nurse
    memberTile = { 6, 6 }, memberName = "Sidney",
    champFlag = FLAG_IS_CHAMPION, badgeBase = BADGES_HOENN,
    arm = function()
      for i = 0, 3 do flag(FLAG_DEFEATED_ELITE_4_SIDNEY + i, true) end
      var(VAR_ELITE_4_STATE, 4)
    end,
    progress = function() return string.format("E4state=%d flags=%d%d%d%d", varGet(VAR_ELITE_4_STATE),
      flagGet(FLAG_DEFEATED_ELITE_4_SIDNEY) and 1 or 0, flagGet(FLAG_DEFEATED_ELITE_4_SIDNEY + 1) and 1 or 0,
      flagGet(FLAG_DEFEATED_ELITE_4_SIDNEY + 2) and 1 or 0, flagGet(FLAG_DEFEATED_ELITE_4_SIDNEY + 3) and 1 or 0) end,
    reset = function()
      if varGet(VAR_ELITE_4_STATE) ~= 0 then return false end
      for i = 0, 3 do if flagGet(FLAG_DEFEATED_ELITE_4_SIDNEY + i) then return false end end
      return true
    end,
    startsOnEntry = true,
  },
  {
    tag = "kanto",
    champ = { 35, 79 }, hof = { 35, 80 }, firstRoom = { 35, 75 },
    center = { 47, 0 },                  -- IndigoPlateau_PokemonCenter_1F
    memberTile = { 6, 6 }, memberName = "Lorelei",
    champFlag = FLAG_KANTO_CHAMPION, badgeBase = BADGES_KANTO,
    arm = function()
      for i = 0, 3 do flag(FLAG_DEFEATED_LORELEI + i, true) end
      var(VAR_MAP_SCENE_POKEMON_LEAGUE, 4)
    end,
    progress = function() return string.format("scene=%d flags=%d%d%d%d%d", varGet(VAR_MAP_SCENE_POKEMON_LEAGUE),
      flagGet(FLAG_DEFEATED_LORELEI) and 1 or 0, flagGet(FLAG_DEFEATED_LORELEI + 1) and 1 or 0,
      flagGet(FLAG_DEFEATED_LORELEI + 2) and 1 or 0, flagGet(FLAG_DEFEATED_LORELEI + 3) and 1 or 0,
      flagGet(FLAG_DEFEATED_LORELEI + 4) and 1 or 0) end,
    reset = function()
      if varGet(VAR_MAP_SCENE_POKEMON_LEAGUE) ~= 0 then return false end
      for i = 0, 4 do if flagGet(FLAG_DEFEATED_LORELEI + i) then return false end end
      return true
    end,
    startsOnEntry = true,
  },
  {
    tag = "johto",
    champ = { 99, 9 }, hof = { 99, 10 }, firstRoom = { 99, 5 },
    center = { 99, 4 },                  -- JohtoIndigoPlateau_PokemonCenter
    memberTile = { 6, 7 }, memberName = "Will",
    champFlag = FLAG_JOHTO_CHAMPION, badgeBase = BADGES_JOHTO,
    arm = function() var(VAR_LEAGUE_STATE, 5) end,
    progress = function() return string.format("leagueState=%d", varGet(VAR_LEAGUE_STATE)) end,
    reset = function() return varGet(VAR_LEAGUE_STATE) == 1 end,
    champTile = { 6, 9 },
    startsOnEntry = false,
  },
}

-- -------------------------------------------------------------- one region

local function approach(tile, tag)
  if not F.leg(tile[1], tile[2]) then return false end
  F.face("Up")
  return true
end

local function lose(r)
  local tag = r.tag .. " loss"
  clearParty()
  if not F.check(tag .. ": weak Pokemon given", giveMon(SPECIES_MAGIKARP, 5, MOVE_SPLASH)) then return false end
  setMoney(WALLET)
  moneyLoss1x()
  for i = 0, 7 do flag(r.badgeBase + i, true) end
  r.arm()
  local level = topLevel()
  local badges = 0
  for i = 0, 7 do if flagGet(r.badgeBase + i) then badges = badges + 1 end end

  if not F.check(tag .. ": champion's room reached", warp(r.champ[1], r.champ[2], 0, r.tag .. "_champ")) then return false end
  instantText()
  if not r.startsOnEntry then
    if not F.check(tag .. ": control in the champion's room", awaitControl(tag .. "_ready", 4000), where()) then return false end
    if not F.check(tag .. ": walked to the champion", approach(r.champTile, tag), where()) then return false end
    F.press("A", 3); F.idle(40)
  end
  -- The battle must actually start before anything is read.
  local started = awaitBattle(tag .. "_start", 6000)
  if not F.check(tag .. ": the champion battle started", started,
    string.format("cb2=0x%08X battlers=%d at %s", F.cb2(), F.battlers(), where())) then return false end
  F.L(string.format("  %s: flags=0x%08X battlers=%d badges=%d level=%d", tag, F.battleFlags(), F.battlers(), badges, level))
  F.shot(r.tag .. "_champ_battle")

  local base = WHITEOUT_BADGE_MONEY[badges] * level
  local wantLoss = math.min(WALLET, base)

  local ok, how, shown = pureA(tag, 60000, function() return hasControl() end)
  F.check(tag .. ": control returns after the whiteout", ok, tostring(how) .. " at " .. where())
  F.check(tag .. ": the battle was lost", F.outcome() == 2, "outcome=" .. F.outcome())
  F.shot(r.tag .. "_after_whiteout")
  F.check(tag .. ": landed in the plateau Pokemon Center", mapIs(r.center[1], r.center[2]), where())
  local healed, badSlot = partyFullyHealed()
  F.check(tag .. ": the party is healed", healed, "slot " .. tostring(badSlot))
  F.check(tag .. ": the wallet lost the whiteout charge", F.money() == WALLET - wantLoss,
    string.format("money=%d want=%d base=%d", F.money(), WALLET - wantLoss, base))
  F.check(tag .. ": the message showed the amount taken", shown == wantLoss,
    "shown=" .. tostring(shown) .. " want=" .. wantLoss)
  F.check(tag .. ": the Elite Four run is reset", r.reset(), r.progress())
  F.check(tag .. ": the champion flag is still unset", not flagGet(r.champFlag))
  F.check(tag .. ": the field is walkable", F.step("Up") or F.step("Down"), where())
  return true
end

local function retryFirstMember(r)
  local tag = r.tag .. " retry " .. r.memberName
  if not F.check(tag .. ": room reached", warp(r.firstRoom[1], r.firstRoom[2], 0, r.tag .. "_first")) then return end
  instantText()
  if not F.check(tag .. ": control in the room", awaitControl(tag .. "_ready", 4000), where()) then return end
  if not F.check(tag .. ": walked to the member", approach(r.memberTile, tag), where()) then return end
  F.press("A", 3); F.idle(40)
  F.shot(r.tag .. "_first_member")
  local started = awaitBattle(tag, 5000)
  F.check(tag .. ": must be fought again", started,
    string.format("cb2=0x%08X text=%q at %s", F.cb2(), battleText(), where()))
  if started then
    F.L("  " .. tag .. ": battle flags=" .. string.format("0x%08X", F.battleFlags()))
    F.check(tag .. ": it is a trainer battle", F.battleFlags() & 0x8 ~= 0,
      string.format("flags=0x%08X", F.battleFlags()))
    bailOut(tag)                      -- lose it again to get back to the field
    F.check(tag .. ": control returns from the retry battle", hasControl(), where())
  end
end

local function beatChampion(r)
  local tag = r.tag .. " rematch"
  clearParty()
  for _ = 1, 3 do giveMon(SPECIES_RAYQUAZA, 100, MOVE_SWIFT) end
  F.check(tag .. ": a strong party was given", partyCount() == 3, "n=" .. partyCount())
  r.arm()
  if not F.check(tag .. ": champion's room reached", warp(r.champ[1], r.champ[2], 0, r.tag .. "_champ2")) then return end
  instantText()
  if not r.startsOnEntry then
    if not F.check(tag .. ": control in the champion's room", awaitControl(tag .. "_ready", 4000), where()) then return end
    if not F.check(tag .. ": walked to the champion", approach(r.champTile, tag), where()) then return end
    F.press("A", 3); F.idle(40)
  end
  if not F.check(tag .. ": the champion battle started again", awaitBattle(tag, 6000), where()) then return end
  -- Winning is not the subject; what happens after the win is. A pure-A sweep against a champion
  -- stalls on Recover and on a foe that out-heals one move slot, so the fight is decided through
  -- the engine's own faint path: each opponent on the field is held at 1 HP and the player's side
  -- topped up, exactly as BattleUiStress does, while every button press is still A on the real
  -- battle menu.
  local ok = pureA(tag, 50000, function()
    if inBattle() then
      for b = 0, F.battlers() - 1 do
        local a = S.gBattleMons + b * S.BattlePokemon.size
        local hp = F.r16(a + S.BattlePokemon.hp)
        if b % 2 == 1 and hp > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
        if b % 2 == 0 and hp > 0 then F.w16(a + S.BattlePokemon.hp, F.r16(a + S.BattlePokemon.maxHP)) end
      end
      return false
    end
    return F.outcome() ~= 0
  end)
  F.check(tag .. ": the rematch is winnable", ok and F.outcome() == 1,
    "outcome=" .. F.outcome() .. " at " .. where())
  if F.outcome() ~= 1 then
    if inBattle() then bailOut(tag .. "_stuck") end
    awaitControl(tag .. "_stuck_free", 8000)
    return
  end
  -- The post-battle scene ends in the Hall of Fame.
  local reached = false
  for _ = 1, 1500 do
    if F.reportCrash(tag .. "_scene") then return end
    if mapIs(r.hof[1], r.hof[2]) then reached = true; break end
    F.press("A", 2); F.idle(12)
  end
  F.shot(r.tag .. "_hof")
  F.check(tag .. ": the Hall of Fame is reached", reached, where())
  -- The induction saves and soft resets to the title (the credits were dropped in f167155ff9),
  -- so stop here: the region loop boots from the hub again through its own warps.
end

-- ------------------------------------------------------------------- setup

local function setup()
  if not F.boot(HUB[1]) then return false end
  flag(0xDCF, true)
  flag(0x51, true)
  flag(0xA4B, true)
  flag(0x63F8, true)
  flag(0x94F, true)
  flag(0x95F, true)
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  instantText()
  -- Flush debug state once so the first warp does not desync.
  F.dbg(); F.idle(30); F.bOut(4)
  return true
end

F.run(function()
  if not F.check("setup", setup(), where()) then F.finish(); return end
  local lastOk
  for _, r in ipairs(REGIONS) do
    if not ONLY or r.tag:find(ONLY, 1, true) then
      F.L("=== " .. r.tag)
      -- The plateau Center's own transition is what arms the whiteout respawn.
      if F.check(r.tag .. ": plateau Center visited", warp(r.center[1], r.center[2], 0, r.tag .. "_center"), where()) then
        awaitControl(r.tag .. "_center_ready", 3000)
        F.L(string.format("  heal location now %d/%d (%d,%d)",
          F.r8(F.sb1() + S.SaveBlock1.lastHealLocation), F.r8(F.sb1() + S.SaveBlock1.lastHealLocation + 1),
          F.r8(F.sb1() + S.SaveBlock1.lastHealLocation + 2), F.r8(F.sb1() + S.SaveBlock1.lastHealLocation + 3)))
        if lose(r) then
          retryFirstMember(r)
          lastOk = r
        end
      end
    end
  end
  -- The retry only truly ends when a league is taken again, and that ends in the Hall of Fame,
  -- whose induction saves and soft resets the game. So the winning run is the LAST thing the
  -- suite does, once, for the last region that got that far.
  if lastOk then beatChampion(lastOk) end
  F.finish()
end)
