-- The Lake of Rage fisherman's Magikarp sale (LakeOfRage_House2, after the Rocket event).
--
-- He buys a Magikarp from the party (removegenericmon). The sale must follow the same rules as
-- every other way a Pokemon leaves the party: it may not take the last healthy, non-Egg Pokemon,
-- an Egg is not a Magikarp, and a Magikarp holding Mail must take its letter with it. Before the
-- fix the script only refused a party of one, the species check read through Eggs, and the slot
-- was zeroed with the letter still allocated in the party mailbox.
--
-- Setup gives the party with the debug Give menu and `giveegg`, sets the Rocket event done and
-- warps into the house; talking to the fisherman, Yes, the party pick and every message are real
-- input:
--   1. Magikarp and an Egg: selling the Magikarp must be refused, nothing paid;
--   2. a Magikarp Egg and a Bulbasaur: picking the Egg must be refused as not a Magikarp;
--   3. control: Magikarp, Egg and Bulbasaur: the Magikarp sells for 2,000;
--   4. a second Magikarp holding Orange Mail: it sells, and its letter is freed;
--   5. a level 100 Magikarp: the 100,000 offer can be declined and accepted.
-- In 3 and 5 the Magikarp sold is the party lead, the Pokemon walking behind the player. Once it
-- is sold the follower must be the new lead at once: the sold Magikarp may not trail the player
-- around the room.
-- Stress pass 13 added the party menu's Follow choice: selling a slot 1 Magikarp while Pikachu is
-- chosen keeps Pikachu following, selling the chosen Magikarp from slot 2 hands the follower back to
-- the lead, a Magikarp beside a fainted Bulbasaur is refused, and a fainted Magikarp lead sells.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/LakeOfRageMagikarpSale.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "LakeOfRageMagikarpSale")

local PARTY_SIZE, MON = 6, S.Pokemon.size
local SPECIES_BULBASAUR, SPECIES_MAGIKARP = 1, 129
local ITEM_ORANGE_MAIL = 199
local MAIL_SIZE, MON_MAIL, MAIL_NONE = 36, 85, 0xFF
local VAR_MAHOGANY_TOWN_STATE = 0xA091
local HOUSE_G, HOUSE_M = 92, 8
local FISHER_APPROACH = { 5, 5 }   -- below the fisherman at (5,4)
local CONTEXT_SHUTDOWN = 2
local PARTY_MENU_SLOT = 9          -- struct PartyMenu.slotId

local function party(slot) return S.gParties + slot * MON end
local function mail(i) return F.sb1() + S.SaveBlock1.mail + i * MAIL_SIZE end
local function count() return F.r8(S.gPartiesCount) end

local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function words(a)
  local key = F.r32(a) ~ F.r32(a + 4)
  local w = {}
  for i = 0, 11 do w[i] = F.r32(a + 32 + i * 4) ~ key end
  return w, order(F.r32(a))
end
local function writeWords(a, w)
  local key = F.r32(a) ~ F.r32(a + 4)
  local sum = 0
  for i = 0, 11 do
    sum = (sum + (w[i] & 0xFFFF) + (w[i] >> 16)) & 0xFFFF
    F.w32(a + 32 + i * 4, w[i] ~ key)
  end
  F.w16(a + 28, sum)
end
local function species(a) local w, o = words(a); return w[o[0]] & 0x7FF end
local function isEgg(a) return (F.r8(a + 19) & 4) ~= 0 end
local function setHeldItem(a, item)
  local w, o = words(a)
  w[o[0]] = (w[o[0]] & ~(0x3FF << 16)) | (item << 16)
  writeWords(a, w)
end
local function checksumOk(a)
  local w = words(a)
  local sum = 0
  for i = 0, 11 do sum = sum + (w[i] & 0xFFFF) + (w[i] >> 16) end
  return (sum & 0xFFFF) == F.r16(a + 28)
end
local function putBytes(base, value) for i = 1, #value do F.w8(base + i - 1, value:byte(i)) end end
local function letter(seed, item)
  local w = {}
  for i = 0, 8 do w[#w + 1] = string.char((seed + i) & 255, (seed >> 8) & 255) end
  return table.concat(w) .. "PLAYER\255\255\0\0\0\0" .. string.char(SPECIES_MAGIKARP, 0, item & 255, item >> 8, 0, 0)
end

local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function runScript(b)
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function giveEgg(sp)
  local before = count()
  local b = { 0x7A }; le16(b, sp); b[#b + 1] = 0x02   -- giveegg, end
  runScript(b); F.idle(30)
  return count() == before + 1
end

local function digits(n) n = n - 1; return n // 100, (n // 10) % 10, n % 10 end
local function giveMon(sp, level)
  local before = count()
  for _ = 1, 3 do
    F.dbg(); F.sel(3); F.sel(1); F.idle(20)
    F.spin(digits(sp)); F.idle(20)
    F.spin(digits(level)); F.idle(60); F.bOut(4)
    if count() == before + 1 and species(party(before)) == sp then return true end
    F.idle(60)
  end
  return false
end
local function clearParty()
  for off = 0, PARTY_SIZE * MON - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end

local function hasMagikarp()
  for i = 0, PARTY_SIZE - 1 do
    if F.r32(party(i)) ~= 0 and not isEgg(party(i)) and species(party(i)) == SPECIES_MAGIKARP then return true end
  end
  return false
end
-- The Pokemon walking behind the player: the species its object event draws and its tile, or nil.
local ID_FOLLOWER, OBJ_GRAPHICS_ID, OBJ_SPECIES_MASK, OBJ_INVISIBLE = 254, 0x04, 0x0FFF, 1 << 13
local function follower()
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == ID_FOLLOWER then
      return { species = F.r16(b + OBJ_GRAPHICS_ID) & OBJ_SPECIES_MASK, x = F.r16(b + S.ObjectEvent.x) - 7,
               y = F.r16(b + S.ObjectEvent.y) - 7, shown = (F.r32(b) & OBJ_INVISIBLE) == 0 }
    end
  end
end
local function followerText()
  local f = follower()
  local x, y = F.pos()
  if not f then return string.format("no follower, player at (%d,%d)", x, y) end
  return string.format("follower species %d at (%d,%d) shown=%s, player at (%d,%d)", f.species, f.x, f.y,
    tostring(f.shown), x, y)
end
local function checkFollower(tag)
  local f = follower()
  F.check(tag .. ": the sold Magikarp does not keep following the player", not f or f.species ~= SPECIES_MAGIKARP,
    followerText())
  F.check(tag .. ": the new lead follows at once", f ~= nil and f.species == SPECIES_BULBASAUR, followerText())
  -- Walk a loop so the follower is out on the floor behind the player.
  local walked = F.step("Down") and F.step("Left") and F.step("Left")
  F.idle(30)
  f = follower()
  F.shot(tag:gsub("%W", "_") .. "_follower")
  F.check(tag .. ": the player walked three steps", walked, followerText())
  F.check(tag .. ": the new lead is the one behind the player", f ~= nil and f.shown and f.species == SPECIES_BULBASAUR,
    followerText())
end

local function inPartyMenu() return F.cb2() == (S.CB2_UpdatePartyMenu & ~1) end
local function scriptDone() return F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN end


-- The party menu's Follow (src/swsh_party_menu.c): the field action list ends Follow, Nickname,
-- Cancel. Real input from the Start menu.
local USM_ICO_PARTY = 1
local function followerSlot() return F.r8(F.sb2() + S.SaveBlock2.followerSlot) end
local function partyFollow(slot, tag)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then return false end
  F.press("A", 2); F.idle(90)
  if not inPartyMenu() then return false end
  for _ = 1, slot do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(40)
  for _ = 1, F.rs8(S.sMenu + S.Menu.maxCursorPos) - 2 do F.press("Down", 2); F.idle(12) end
  F.shot(tag:gsub("%W", "_") .. "_follow_row")
  F.press("A", 2); F.idle(60)
  F.press("A", 2); F.idle(40)
  for _ = 1, 4 do
    F.press("B", 2); F.idle(60)
    if F.ow() then break end
  end
  -- The Start menu stays open over the field: close it too.
  for _ = 1, 3 do F.press("B", 2); F.idle(30) end
  F.idle(40)
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and scriptDone()
end
-- The follower must draw `want` right after a sale and after three steps bring it out.
local function checkFollowerIs(tag, want)
  local f = follower()
  F.check(tag .. ": the follower draws species " .. want .. " at once", f ~= nil and f.species == want, followerText())
  local walked = F.step("Down") and F.step("Left") and F.step("Left")
  F.idle(30)
  f = follower()
  F.shot(tag:gsub("%W", "_") .. "_follower")
  F.check(tag .. ": the player walked three steps", walked, followerText())
  F.check(tag .. ": species " .. want .. " walks behind the player", f ~= nil and f.shown and f.species == want,
    followerText())
end
local function setHp(slot, hp) F.w16(party(slot) + 0x56, hp) end
local function partyOk(tag, n)
  local ok = count() == n
  for i = 0, n - 1 do ok = ok and F.r32(party(i)) ~= 0 and checksumOk(party(i)) end
  F.check(tag .. ": the party has " .. n .. " Pokemon with valid checksums", ok, "count=" .. count())
end

-- Talk to the fisherman, answer Yes, pick party slot `slot`, then clear every message.
local function sell(slot, tag, declineOffer)
  if not F.leg(FISHER_APPROACH[1], FISHER_APPROACH[2]) then F.check(tag .. ": reached the fisherman", false); return end
  F.face("Up"); F.press("A", 2); F.idle(40)
  local picked = false
  for _ = 1, 300 do
    if inPartyMenu() then
      F.idle(30)
      for _ = 1, 10 do
        local s = F.rs8(S.gPartyMenu + PARTY_MENU_SLOT)
        if s == slot then break end
        F.press(s < slot and "Down" or "Up", 2); F.idle(16)
      end
      picked = F.rs8(S.gPartyMenu + PARTY_MENU_SLOT) == slot
      F.press("A", 2); F.idle(90)
      F.shot(tag:gsub("%W", "_") .. "_answer")
      if declineOffer then F.press("Down", 2); F.idle(15); F.press("A", 2); F.idle(50) end
    elseif F.ow() and scriptDone() then
      break
    else
      F.press("A", 2); F.idle(30)
    end
  end
  F.idle(30)
  F.check(tag .. ": picked party slot " .. slot, picked)
  F.check(tag .. ": back in control", F.ow() and scriptDone())
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  F.w16(F.sb3() + S.SaveBlock3.regionVars + (VAR_MAHOGANY_TOWN_STATE - 0xA000) * 2, 14)
  F.check("warp: Lake of Rage fisherman's house", F.warpTo(0, 9, 2, 0, 0, 8, 0, 0, 0, HOUSE_G, HOUSE_M, "house"))
  instantText()

  do
    local tag = "Magikarp and an Egg"
    clearParty()
    F.check(tag .. ": setup", giveMon(SPECIES_MAGIKARP, 20) and giveEgg(SPECIES_BULBASAUR) and count() == 2)
    local pid, money = F.r32(party(0)), F.money()
    sell(0, tag)
    F.check(tag .. ": the Magikarp is still in the party", F.r32(party(0)) == pid and count() == 2,
      string.format("count=%d", count()))
    F.check(tag .. ": nothing was paid", F.money() == money, string.format("%d -> %d", money, F.money()))
  end

  do
    local tag = "a Magikarp Egg"
    clearParty()
    F.check(tag .. ": setup", giveEgg(SPECIES_MAGIKARP) and giveMon(SPECIES_BULBASAUR, 20) and count() == 2
      and isEgg(party(0)))
    local pid, money = F.r32(party(0)), F.money()
    sell(0, tag)
    F.check(tag .. ": the Egg is still in the party", F.r32(party(0)) == pid and count() == 2,
      string.format("count=%d", count()))
    F.check(tag .. ": nothing was paid", F.money() == money, string.format("%d -> %d", money, F.money()))
  end

  do
    local tag = "control"
    clearParty()
    F.check(tag .. ": setup", giveMon(SPECIES_MAGIKARP, 20) and giveEgg(SPECIES_BULBASAUR)
      and giveMon(SPECIES_BULBASAUR, 20) and count() == 3)
    local money = F.money()
    local personality = F.r32(party(0))
    sell(0, "decline regular offer", true)
    F.check("declining 2,000 keeps the same Magikarp and money", F.r32(party(0)) == personality and count() == 3 and F.money() == money)
    sell(0, tag)
    F.check(tag .. ": the Magikarp was sold", count() == 2 and not hasMagikarp(), string.format("count=%d", count()))
    F.check(tag .. ": 2,000 was paid", F.money() == money + 2000, string.format("%d -> %d", money, F.money()))
    checkFollower(tag)
  end

  do
    local tag = "a Magikarp holding Mail"
    F.check(tag .. ": setup", giveMon(SPECIES_MAGIKARP, 20) and count() == 3)
    for i = 0, 15 do for b = 0, MAIL_SIZE - 1 do F.w8(mail(i) + b, 0) end end
    putBytes(mail(0), letter(0x4321, ITEM_ORANGE_MAIL))
    for i = 0, 1 do F.w8(party(i) + MON_MAIL, MAIL_NONE) end
    setHeldItem(party(2), ITEM_ORANGE_MAIL)
    F.w8(party(2) + MON_MAIL, 0)
    local money = F.money()
    sell(2, tag)
    F.check(tag .. ": the Magikarp was sold", count() == 2, string.format("count=%d", count()))
    F.check(tag .. ": its letter was freed", F.r16(mail(0) + 32) == 0, "mail[0].itemId=" .. F.r16(mail(0) + 32))
    F.check(tag .. ": 2,000 was paid", F.money() == money + 2000, string.format("%d -> %d", money, F.money()))
  end

  do
    clearParty()
    F.check("premium sale setup", giveMon(SPECIES_MAGIKARP, 100) and giveMon(SPECIES_BULBASAUR, 20))
    local money, personality = F.money(), F.r32(party(0))
    sell(0, "decline premium offer", true)
    F.check("declining 100,000 keeps the same Magikarp and money", count() == 2 and F.r32(party(0)) == personality and F.money() == money)
    sell(0, "accept premium offer")
    F.check("premium sale removes one Magikarp and pays 100,000", count() == 1 and not hasMagikarp() and F.money() == money + 100000)
    checkFollower("premium sale")
  end

  -- A wallet with less room than the price: the fisherman says how much fits and asks again.
  do
    local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey)) end
    for _, case in ipairs({ { name = "wallet 999,000", money = 999000 }, { name = "wallet full", money = 999999 } }) do
      clearParty()
      F.check(case.name .. ": setup", giveMon(SPECIES_MAGIKARP, 20) and giveMon(SPECIES_BULBASAUR, 20))
      setMoney(case.money)
      local personality = F.r32(party(0))
      sell(0, case.name .. " declined", true)
      F.check(case.name .. ": declining keeps the Magikarp and the money",
        count() == 2 and F.r32(party(0)) == personality and F.money() == case.money, string.format("money %d", F.money()))
      sell(0, case.name .. " accepted")
      F.check(case.name .. ": the Magikarp is sold and the wallet stops at 999,999",
        count() == 1 and not hasMagikarp() and F.money() == 999999, string.format("count %d money %d", count(), F.money()))
    end
  end

  -- Stress pass 13: the follower chosen with the party menu's Follow, and a fainted party.
  local SPECIES_PIKACHU = 25
  F.w32(F.sb1() + S.SaveBlock1.money, 10000 ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey))
  do
    local tag = "slot 1 Magikarp, Pikachu chosen to follow"
    clearParty()
    F.check(tag .. ": setup", giveMon(SPECIES_MAGIKARP, 20) and giveMon(SPECIES_BULBASAUR, 20)
      and giveMon(SPECIES_PIKACHU, 20) and count() == 3)
    F.check(tag .. ": Follow chosen on Pikachu", partyFollow(2, tag) and followerSlot() == 3, "slot=" .. followerSlot())
    local f = follower()
    F.check(tag .. ": Pikachu follows before the sale", f ~= nil and f.species == SPECIES_PIKACHU, followerText())
    local money, pika = F.money(), F.r32(party(2))
    sell(0, tag)
    F.check(tag .. ": the Magikarp was sold for 2,000", count() == 2 and not hasMagikarp() and F.money() == money + 2000,
      string.format("count=%d money %d -> %d", count(), money, F.money()))
    F.check(tag .. ": Pikachu moved up to slot 2", F.r32(party(1)) == pika, "")
    checkFollowerIs(tag, SPECIES_PIKACHU)
    F.check(tag .. ": the choice now names Pikachu's new slot", followerSlot() == 2, "slot=" .. followerSlot())
    partyOk(tag, 2)
  end

  do
    local tag = "the chosen follower is the Magikarp in slot 2"
    clearParty()
    F.check(tag .. ": setup", giveMon(SPECIES_BULBASAUR, 20) and giveMon(SPECIES_MAGIKARP, 20)
      and giveMon(SPECIES_PIKACHU, 20) and count() == 3)
    F.check(tag .. ": Follow chosen on the Magikarp", partyFollow(1, tag) and followerSlot() == 2, "slot=" .. followerSlot())
    local f = follower()
    F.check(tag .. ": the Magikarp follows before the sale", f ~= nil and f.species == SPECIES_MAGIKARP, followerText())
    local money = F.money()
    sell(1, tag)
    F.check(tag .. ": the Magikarp was sold for 2,000", count() == 2 and not hasMagikarp() and F.money() == money + 2000,
      string.format("count=%d money %d -> %d", count(), money, F.money()))
    checkFollowerIs(tag, SPECIES_BULBASAUR)
    F.check(tag .. ": the lead follows again", followerSlot() == 0, "slot=" .. followerSlot())
    partyOk(tag, 2)
  end

  do
    local tag = "the last Pokemon standing"
    clearParty()
    F.check(tag .. ": setup", giveMon(SPECIES_BULBASAUR, 20) and giveMon(SPECIES_MAGIKARP, 20) and count() == 2)
    setHp(0, 0)
    local pid, money = F.r32(party(1)), F.money()
    sell(1, tag)
    F.check(tag .. ": the Magikarp is still in the party", count() == 2 and F.r32(party(1)) == pid,
      string.format("count=%d", count()))
    F.check(tag .. ": nothing was paid", F.money() == money, string.format("%d -> %d", money, F.money()))
    local f = follower()
    F.check(tag .. ": the Magikarp still follows", f ~= nil and f.species == SPECIES_MAGIKARP, followerText())
    partyOk(tag, 2)
  end

  do
    local tag = "a fainted Magikarp lead"
    clearParty()
    F.check(tag .. ": setup", giveMon(SPECIES_MAGIKARP, 20) and giveMon(SPECIES_BULBASAUR, 20) and count() == 2)
    setHp(0, 0)
    local money = F.money()
    sell(0, tag)
    F.check(tag .. ": the fainted Magikarp was sold for 2,000", count() == 1 and not hasMagikarp() and F.money() == money + 2000,
      string.format("count=%d money %d -> %d", count(), money, F.money()))
    checkFollowerIs(tag, SPECIES_BULBASAUR)
    partyOk(tag, 1)
  end

  F.check("no crash", not F.reportCrash("end"))
  F.finish()
end)
