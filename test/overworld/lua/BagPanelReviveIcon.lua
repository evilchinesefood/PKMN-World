-- The SwSh Bag's party column must take a Pokemon's FNT icon down as soon as a Revive brings it
-- round, not leave it up beside "<name>'s HP was restored" until the message closes.
--
-- The classic Bag hands the target to the party menu, whose ItemUseCB_Medicine redraws the ailment
-- (SetPartyMonAilmentGfx) before it prints the HP message; the SwSh Bag uses the item in its own
-- party column. A Revive, a Max Revive, a Revival Herb and a Sacred Ash are each used from the Bag on
-- a fainted Spearow, and an Antidote on a poisoned one (a status change, the control). On every frame
-- from the A press until control returns, Spearow's column icon must match its state: hidden once its
-- HP is above 0 and it has no status.
--
-- Party: Pikachu, Spearow (level 20). The faint (HP 0), the poison and the one item in the Items
-- pocket are setup; the Start menu, the Bag, Use, the target and the message are real input.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/BagPanelReviveIcon.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BagPanelReviveIcon")

local HUB_GROUP = 100
local USM_ICO_BAG = 2
local CONTEXT_RUNNING = 0
local POCKET_ITEMS = 0
local STATUS1_POISON = 0x08
local SPRITE_NONE = 0xFF
local SPRITE_INVISIBLE = 0x04
local SLOT = 1

local CASES = {
  { name = "revive", item = 33, faint = true },
  { name = "max_revive", item = 34, faint = true },
  { name = "revival_herb", item = 42, faint = true },
  { name = "sacred_ash", item = 54, faint = true, all = true },
  { name = "antidote", item = 43, poison = true },
}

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
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end

local function party(slot) return S.gParties + slot * S.Pokemon.size end
local function hp(slot) return F.r16(party(slot) + S.Pokemon.hp) end
local function status(slot) return F.r32(party(slot) + S.Pokemon.status) end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function awaitControl(budget)
  local calm = 0
  for i = 1, budget or 1200 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 20 then return true end
    if calm == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end

local function setBag(item, n)
  local ptr = F.r32(S.gBagPockets + POCKET_ITEMS * S.BagPocket.stride)
  local key = F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF
  for s = 0, F.pocketCap(POCKET_ITEMS) - 1 do F.w16(ptr + s * 4, 0); F.w16(ptr + s * 4 + 2, key) end
  F.w16(ptr, item); F.w16(ptr + 2, n ~ key)
  F.w8(S.gBagPosition + 5, POCKET_ITEMS)
  F.w16(S.gBagPosition + 8 + POCKET_ITEMS * 2, 0)
  F.w16(S.gBagPosition + 18 + POCKET_ITEMS * 2, 0)
end

-- The column icon for a party slot: nil when the Bag has none, else { shown, anim }.
local function icon(slot)
  local id = F.r8(S.sStatusIconSpriteIds + slot)
  if id == SPRITE_NONE then return nil end
  local spr = S.gSprites + id * S.Sprite.stride
  return { shown = (F.r16(spr + S.Sprite.inUse) & SPRITE_INVISIBLE) == 0, anim = F.r8(spr + S.Sprite.animNum) }
end
local function iconStr(ic)
  if not ic then return "none" end
  return string.format("%s anim=%d", ic.shown and "shown" or "hidden", ic.anim)
end

local function runCase(c, base)
  local tag = c.name
  client.loadstate(base); F.idle(10)
  if c.faint then F.w16(party(SLOT) + S.Pokemon.hp, 0) end
  if c.poison then F.w32(party(SLOT) + S.Pokemon.status, STATUS1_POISON) end
  setBag(c.item, 1)
  awaitControl(300)
  F.press("Start", 2); F.idle(60)
  if not F.check(tag .. ": the Start menu's BAG", F.selectStartIcon(USM_ICO_BAG)) then return end
  F.press("A", 2)
  for _ = 1, 150 do if F.cb2() == (S.CB2_BagMenuRun & ~1) then break end; F.idle(2) end
  F.idle(40)
  F.press("A", 2); F.idle(40)
  -- Sacred Ash takes no target: USE applies it to every fainted Pokemon at once.
  if not c.all then
    F.press("A", 2); F.idle(60)
    for _ = 1, SLOT do F.press("Down", 2); F.idle(14) end
  end
  local before = icon(SLOT)
  F.shot(tag .. "_target")
  F.check(tag .. ": before the item Spearow's icon is up", before ~= nil and before.shown, iconStr(before))
  F.press("A", 2)
  -- Sample until the message is answered and the column is back to its idle state.
  local frames, healed, wrong, first, shotTaken = 0, 0, 0, nil, false
  for i = 1, 400 do
    emu.frameadvance()
    frames = frames + 1
    if hp(SLOT) > 0 and status(SLOT) == 0 then
      healed = healed + 1
      local ic = icon(SLOT)
      if ic and ic.shown then
        wrong = wrong + 1
        first = first or string.format("frame %d: icon %s hp=%d", i, iconStr(ic), hp(SLOT))
      end
      if healed == 150 and not shotTaken then F.shot(tag .. "_message"); shotTaken = true end
    end
  end
  F.L(string.format("  %s: sampled=%d healed=%d icon_up_after_heal=%d", tag, frames, healed, wrong))
  F.check(tag .. ": the item worked", healed > 0, string.format("hp=%d status=%d", hp(SLOT), status(SLOT)))
  F.check(tag .. ": the icon is down while the message is up", wrong == 0, first or "")
  for i = 1, 600 do
    if i > 60 and hasControl() then break end
    if i % 15 == 0 then F.press("B", 2) else F.idle(1) end
  end
  F.check(tag .. ": control returns", awaitControl(300))
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.idle(40)
  createMon(25, 20, { 84, 0, 0, 0 })  -- Pikachu
  createMon(21, 20, { 64, 0, 0, 0 })  -- Spearow
  F.check("setup: Pikachu and Spearow", F.r8(S.gPartiesCount) == 2)
  local base = F.out .. "BagPanelReviveIcon_base.ss"
  client.savestate(base)
  for _, c in ipairs(CASES) do
    local ok, err = pcall(runCase, c, base)
    if not ok then F.check(c.name .. ": ran without a Lua error", false, tostring(err)) end
  end
  F.check("no crash screen", not F.reportCrash("end"))
  F.finish()
end)
