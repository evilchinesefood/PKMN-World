-- The SwSh Bag's party slot art (5fac7e7f4d) under every party state the panel draws on top of it.
--
-- BagPartyFrames checks the six rounded slots against the background diagonal for one healthy
-- species repeated. This suite fills the party with what the panel decorates differently: a held
-- item, a fainted Pokemon, an Egg, poison, paralysis and sleep, at three and at six members. With
-- real input it opens the Bag, then Potion > Use (the HP bars and status icons follow the target)
-- and Potion > Give (the held-item icons follow it) and walks the target down and back up through
-- every slot, cancelling at the end. At each stop BG2 is read back from VRAM: every occupied slot
-- must be the rounded silhouette on palette 0, the target on palette 2, empty slots and everything
-- between them the untouched diagonal. Screenshots of each stop are for review; the HP bar, the
-- status and item icons and the egg icon must sit inside their slot.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BagPartyStates")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local ITEM_POTION = 28
local STATUS_SLEEP, STATUS_POISON, STATUS_PARALYSIS = 3, 8, 0x40
local MON_STATUS, MON_HP = 0x50, 0x56

local function tap(key, frames) F.press(key, 2); F.idle(frames or 60) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(b)
  local buf = S.gStringVar4 + 960
  for i, v in ipairs(b) do F.w8(buf + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end
local function createMon(species, level, item)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, item and 1 or 0)
  if item then le16(b, item) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function giveEgg(species) local b = { 0x7A }; le16(b, species); b[#b + 1] = 0x02; runScript(b) end
local function clearParty()
  for off = 0, 6 * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function mon(i) return S.gParties + i * S.Pokemon.size end

local function openBag()
  tap("Start", 90)
  assert(F.selectStartIcon(2), "missing Items icon")
  tap("A", 180)
  assert(F.taskLive(S.Task_BagMenu_HandleInput), "Bag input unavailable")
end
local function closeBag()
  for _ = 1, 10 do if hasControl() then break end; tap("B", 60) end
  F.ensureFree()
end

-- The 4bpp BG2 pixels of the panel (x 8..55, y 8..151), with each pixel's palette in the high bits.
local function framePixels()
  local control = F.r16(0x0400000C)
  local map = 0x06000000 + ((control >> 8) & 31) * 0x800
  local tiles = 0x06000000 + ((control >> 2) & 3) * 0x4000
  local pixels = {}
  for y = 8, 151 do
    for x = 8, 55 do
      local entry = F.r16(map + ((y // 8) * 32 + x // 8) * 2)
      local dx = (x % 8) ~ ((entry & 0x400 ~= 0) and 7 or 0)
      local dy = (y % 8) ~ ((entry & 0x800 ~= 0) and 7 or 0)
      local packed = F.r8(tiles + (entry & 0x3FF) * 32 + dy * 4 + dx // 2)
      pixels[#pixels + 1] = ((packed >> (4 * (dx % 2))) & 15) | ((entry >> 12) << 4)
    end
  end
  return pixels
end
local SLOT_PIXELS = 48 * 24
local empty, mask
local function checkFrame(tag, count, selected)
  local actual = framePixels()
  local bad = 0
  for i, background in ipairs(empty) do
    local slot = (i - 1) // SLOT_PIXELS
    local expected = background
    if slot < count then
      if mask[(i - 1) % SLOT_PIXELS + 1] then expected = 4 end
      if slot == selected then expected = expected | 0x20 end
    end
    if expected ~= actual[i] then bad = bad + 1 end
  end
  F.check(tag, bad == 0, bad .. " mismatched BG pixels")
end

-- Potion is the Items pocket's first row. Its action menu is a 2x2 grid: Use, Give / Toss, Cancel.
local function walkTargets(tag, count, actionKey)
  tap("A", 90)
  if actionKey then tap(actionKey, 30) end
  tap("A", 120)
  for slot = 0, count - 1 do
    checkFrame(string.format("%s: target slot %d", tag, slot + 1), count, slot)
    F.shot(string.format("%s_slot%d", tag, slot + 1))
    if slot < count - 1 then tap("Down", 40) end
  end
  for slot = count - 2, 0, -1 do
    tap("Up", 40)
    checkFrame(string.format("%s: back up to slot %d", tag, slot + 1), count, slot)
  end
  tap("B", 90)
  checkFrame(tag .. ": cancel restores every slot", count)
  F.check(tag .. ": back on the item list", F.taskLive(S.Task_BagMenu_HandleInput))
end

F.run(function()
  assert(F.boot(100), "fresh hub")
  local fa = F.sb1() + S.SaveBlock1.flags + (0x948 // 8)
  F.w8(fa, F.r8(fa) | 1) -- FLAG_SYS_POKEMON_GET
  clearParty()
  local items = F.r32(S.gBagPockets)
  F.w16(items, ITEM_POTION)
  F.w16(items + 2, 3 ~ (F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF))
  F.w8(S.gBagPosition + 5, 0)
  openBag(); empty = framePixels(); closeBag()

  createMon(25, 20, 139)                       -- Pikachu holding an Oran Berry
  openBag()
  local first, filled = framePixels(), 0
  mask = {}
  for i = 1, SLOT_PIXELS do mask[i] = first[i] == 4; if mask[i] then filled = filled + 1 end end
  F.check("one member draws the rounded slot", filled > 0 and filled < SLOT_PIXELS, filled .. " pixels")
  closeBag()

  createMon(1, 20)                             -- Bulbasaur, fainted
  F.w16(mon(1) + MON_HP, 0)
  giveEgg(4)                                   -- Charmander Egg
  F.check("setup: held item, fainted, egg", F.r8(S.gPartiesCount) == 3, "party=" .. F.r8(S.gPartiesCount))
  openBag()
  checkFrame("three members", 3)
  F.shot("three_members")
  walkTargets("three_use", 3)
  walkTargets("three_give", 3, "Right")
  closeBag()

  createMon(7, 20); F.w32(mon(3) + MON_STATUS, STATUS_POISON)
  createMon(52, 20); F.w32(mon(4) + MON_STATUS, STATUS_PARALYSIS)
  createMon(129, 20, 28); F.w32(mon(5) + MON_STATUS, STATUS_SLEEP)
  F.check("setup: six members", F.r8(S.gPartiesCount) == 6, "party=" .. F.r8(S.gPartiesCount))
  openBag()
  checkFrame("six members", 6)
  F.shot("six_members")
  tap("Right", 90); checkFrame("six members on the next pocket", 6); tap("Left", 90)
  walkTargets("six_use", 6)
  walkTargets("six_give", 6, "Right")
  closeBag()
  F.check("control returns", hasControl())
  F.check("no crash", not F.crashScreen())
  F.finish()
end)
