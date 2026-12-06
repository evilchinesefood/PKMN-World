-- Goldenrod Game Corner's Pokemon prize clerk across the nickname keyboard, with her coins box
-- still on screen.
--
-- `GoldenrodPrizeClerk.lua` drives her refusals, her Abra at exactly 120 and a full-party Dratini
-- to box 1, but it answers NO to every nickname question (`:100`), so her keyboard had never been
-- crossed. `CeladonPrizeMonsCoinsBox.lua` crosses Celadon's, but that is the BOX path
-- (`Common_EventScript_NameReceivedBoxMon`, `setvar VAR_0x8004, PC_MON_CHOSEN`, and a `lock` plus
-- `faceplayer` after the screen). Goldenrod's keyboard is the PARTY path:
-- `GoldenrodCity_GameCorner_PrizeRoom_EventScript_NicknamePartyMon` works the slot out as
-- `getpartysize - 1` and calls `Common_EventScript_NameReceivedPartyMon`
-- (`data/event_scripts.s:1770`), which is `fadescreen FADE_TO_BLACK` then `special
-- ChangePokemonNickname` and nothing else -- no re-`lock`, no `faceplayer`.
--
-- Her script shows the coins box at `ChoosePrizeMon` and hides it only at `EndPrizeExchange`, so a
-- nickname answered YES crosses that fadescreen round trip with the window live.
-- `naming_screen.c` ends on `FreeAllWindowBuffers()` and the field comes back through
-- `InitWindows`, which resets the whole window table, while `sCoinsWindowId` (`src/coins.c:13`)
-- survives; the `hidecoinsbox 0, 0` afterwards therefore clears and removes whatever now sits in
-- that slot.
--
-- Scenarios, all through her real multichoice board and Yes/No boxes:
--   nickname_no        ABRA at exactly 120 with one party member, nickname refused (the control)
--   nickname_yes       CLEFAIRY at exactly 500, nickname accepted and typed to the twelve-character
--                      cap, then OK. `CeladonPrizeMonsCoinsBox.lua` types one letter, so the cap
--                      is new ground: with `POKEMON_NAME_LENGTH` raised to 12 here, characters 11
--                      and 12 are not in `struct BoxPokemon.nickname` at all but in substruct 0's
--                      `nickname11` and `nickname12`, inside the encrypted block, so a
--                      full-length name is the only input that exercises that write and the
--                      checksum repair over it
--   nickname_last_slot WOBBUFFET at exactly 2,800 bought with five members, nickname accepted:
--                      the typed name must land on slot 5, the slot `getpartysize - 1` names, and
--                      no other member may be renamed
--   boxed_no_keyboard  DRATINI at exactly 5,500 with the party full: the PC notice prints, no
--                      nickname is offered, and the box slot wears the species name
-- Oracle: the live window table (`gWindows[i].window.bg != 0xFF`, with each window's bg, corner,
-- width and height) is censused on the field before she is first spoken to and must come back to
-- exactly that set after every scenario; the coin balance must fall by the row's own price and no
-- further; the species, level and nickname are read from the party or box slot; and the field must
-- still be walkable afterwards. The NO scenario is the control for the YES ones, so a leak is
-- attributable to the keyboard crossing and not to the purchase.
--
-- Prices and species are HGSS's, and the board rows (`MultichoiceList_PrizeMons`,
-- `src/data/script_menu.h:1210`) name ABRA, CLEFAIRY, WOBBUFFET, DRATINI, PORYGON in the order the
-- script's `case` list expects.
--
-- Setup is a coordinate warp, debug-given party members, the Coin Case and a coin write. Every A,
-- the prize row, the YES/NO answers and the typed letters are real input.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/GoldenrodPrizeMonNicknameKeyboard.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "GoldenrodPrizeMonNicknameKeyboard")

local CONTEXT_SHUTDOWN = 2
local ITEM_COIN_CASE = 718
local WINDOWS_MAX = 32
local BOXES, PER_BOX = 14, 30
local MON = S.Pokemon.size
local NICKNAME = 8              -- struct BoxPokemon, plaintext nickname[min(10, 12)]
local NAME_CAP = 12             -- POKEMON_NAME_LENGTH, the nickname template's maxChars
local CLERK = { 84, 12, 16, 4 } -- MAP_GOLDENROD_CITY_GAME_CORNER, the tile below her counter
local SPECIES_MAGIKARP = 129   -- the filler party members, so the WOBBUFFET prize is unambiguous
local BUF = S.gStringVar4 + 900
-- row -> { species, price, level, name }, from GoldenrodCity_GameCorner/scripts.inc
local PRIZES = {
  [0] = { 63,  120,  15, "ABRA" },
  [1] = { 35,  500,  15, "CLEFAIRY" },
  [2] = { 202, 2800, 15, "WOBBUFFET" },
  [3] = { 147, 5500, 15, "DRATINI" },
  [4] = { 137, 6500, 15, "PORYGON" },
}

-- ---- harness ------------------------------------------------------------------------------------
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(bytes)
  for i, v in ipairs(bytes) do F.w8(BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 400 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then return end end
end
local function additem(id) runScript({ 0x44, id & 0xFF, id >> 8, 1, 0, 0x02 }) end
local function warp(at, tag)
  local g, n, x, y = at[1], at[2], at[3], at[4]
  for _ = 1, 3 do
    runScript({ 0x39, g, n, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
    for _ = 1, 600 do
      F.idle(2)
      local px, py = F.pos()
      if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(30); return true end
    end
  end
  local px, py = F.pos()
  F.L(string.format("  WARP %s failed: at %d/%d (%d,%d)", tag or "", F.grp(), F.mapn(), px, py))
  return false
end

-- ---- state --------------------------------------------------------------------------------------
local function key16() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function coins() return F.r16(F.sb1() + S.SaveBlock1.coins) ~ key16() end
local function setCoins(v) F.w16(F.sb1() + S.SaveBlock1.coins, v ~ key16()) end
local function partyCount() return F.r8(S.gPartiesCount) end
local function partyAddr(i) return S.gParties + i * MON end
local function boxAddr(i) return F.r32(S.gPokemonStoragePtr) + 4 + i * S.BoxPokemon.size end
local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function checksumOk(a)
  local key = F.r32(a) ~ F.r32(a + 4)
  local sum = 0
  for i = 0, 11 do
    local w = F.r32(a + 32 + i * 4) ~ key
    sum = sum + (w & 0xFFFF) + (w >> 16)
  end
  return (sum & 0xFFFF) == F.r16(a + 28)
end
local function monSpecies(a)
  local key = F.r32(a) ~ F.r32(a + 4)
  return (F.r32(a + 32 + order(F.r32(a))[0] * 4) ~ key) & 0x7FF
end
local function partyLevel(i) return F.r8(partyAddr(i) + S.Pokemon.level) end
local function firstFreeBoxSlot()
  for i = 0, BOXES * PER_BOX - 1 do if monSpecies(boxAddr(i)) == 0 then return i end end
  return nil
end
local function clearParty()
  for i = 0, 5 do for o = 0, MON - 4, 4 do F.w32(partyAddr(i) + o, 0) end end
  F.w8(S.gPartiesCount, 0)
end
local function clearBoxes()
  for i = 0, BOXES * PER_BOX - 1 do
    local a = boxAddr(i)
    for o = 0, S.BoxPokemon.size - 4, 4 do F.w32(a + o, 0) end
  end
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(slotId, species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = slotId
  le16(b, species); le16(b, level)
  le32(b, 0)
  b[#b + 1] = 0x02
  runScript(b)
end

local CH = {}
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
CH[0x00] = " "; CH[0xAB] = "!"; CH[0xAC] = "?"; CH[0xAD] = "."; CH[0xB4] = "'"; CH[0xB8] = ","; CH[0x1B] = "e"
local function decode(addr, n)
  local s = {}
  for i = 0, n - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    s[#s + 1] = CH[c] or "?"
  end
  return table.concat(s)
end
local function shownText() return decode(S.gStringVar4, 240) end

-- A nickname is twelve characters here (`POKEMON_NAME_LENGTH`, and the naming screen's
-- `maxChars`), but `struct BoxPokemon` carries only `nickname[min(10, POKEMON_NAME_LENGTH)]` in
-- plaintext: characters 11 and 12 live in substruct 0 as `nickname11` (word 1, bits 21-28) and
-- `nickname12` (word 2, bits 22-29), inside the XOR-encrypted block, written by
-- `SetBoxMonData(MON_DATA_NICKNAME)` (`src/pokemon.c:2665`). So a name typed to the cap only
-- survives if the substruct write and the checksum repair both land, which is why these scenarios
-- type to the cap instead of entering one letter.
local function nickChars(a)
  local key = F.r32(a) ~ F.r32(a + 4)
  local o0 = order(F.r32(a))[0]
  local c = {}
  for i = 0, 9 do c[#c + 1] = F.r8(a + NICKNAME + i) end
  c[11] = ((F.r32(a + 32 + (o0 + 1) * 4) ~ key) >> 21) & 0xFF
  c[12] = ((F.r32(a + 32 + (o0 + 2) * 4) ~ key) >> 22) & 0xFF
  return c
end
local function nickOf(a)
  local c, s = nickChars(a), {}
  for i = 1, 12 do
    if c[i] == 0xFF then break end
    s[#s + 1] = CH[c[i]] or "?"
  end
  return table.concat(s)
end

-- The window table as the field left it: a stray or removed window is a changed row here.
local function windowCensus()
  local w = {}
  for i = 0, WINDOWS_MAX - 1 do
    local a = S.gWindows + i * S.Window.stride
    local bg = F.r8(a + S.Window.bg)
    if bg ~= 0xFF then
      w[#w + 1] = string.format("%d:bg%d@%d,%d %dx%d", i, bg, F.r8(a + S.Window.tilemapLeft),
        F.r8(a + S.Window.tilemapTop), F.r8(a + S.Window.width), F.r8(a + S.Window.height))
    end
  end
  return table.concat(w, " ")
end

-- Talk to the clerk and drive her board with real input. `row` picks a prize row; `nick` answers
-- YES to the nickname question and types until the field is full.
local function ask(tag, row, nick)
  if not F.check(tag .. ": stand before the clerk", warp(CLERK, tag)) then return {} end
  F.face("Up")
  F.w8(S.gStringVar4, 0xFF)
  F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
  F.press("A", 2)
  local said, last, chose, named = {}, nil, false, false
  for i = 1, 6000 do
    local s = shownText()
    if s ~= last then last = s; if #s > 0 then said[#said + 1] = s; F.L("  " .. tag .. ": " .. s) end end
    if i > 40 and hasControl() then break end
    local btn = nil
    if row and not chose and F.r8(S.sMenu + S.Menu.maxCursorPos) == 5 then
      F.idle(30)
      for _ = 1, row do F.press("Down", 2); F.idle(10) end
      F.press("A", 2); chose = true
    elseif nick and not F.ow() then
      -- The naming screen, which opens with an empty field. A on a character key is the only
      -- input used: `KeyboardKeyHandler_Character` types, and when `AddTextCharacter` reports the
      -- field full it moves the cursor to OK itself (`STATE_MOVE_TO_OK_BUTTON`,
      -- `src/naming_screen.c:1498`), so the next A is OK. Holding to A alone therefore fills the
      -- field to `maxChars` and confirms, and it crosses the automatic swap to the lowercase page
      -- after the first capital (`SwapKeyboardToLowerAfterFirstCapitalLetter`) on the way. START
      -- is never pressed, because START also dismisses a crash screen.
      if not named then F.idle(60); named = true end
      F.press("A", 2); F.idle(24)
    elseif i % 22 == 0 and F.ow() then
      btn = shownText():lower():find("nickname") and (nick and "A" or "B") or "A"
    end
    joypad.set(btn and { [btn] = true } or {})
    emu.frameadvance()
  end
  if F.reportCrash(tag) then return said end
  F.shot(tag)
  F.check(tag .. ": control returns", hasControl(), "")
  return said
end
local function saidAny(said, pattern)
  for _, s in ipairs(said) do if s:lower():find(pattern:lower(), 1, true) then return true end end
  return false
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  clearParty(); clearBoxes()
  createMon(0, SPECIES_MAGIKARP, 10)
  if not F.check("reach the prize room", warp(CLERK, "arrive")) then F.finish(); return end
  additem(ITEM_COIN_CASE)

  local baseline = windowCensus()
  F.L("  window baseline: " .. baseline)

  -- ---- the control: a party prize whose nickname is refused ---------------------------------------
  local p = PRIZES[0]
  setCoins(p[2])
  local slot = partyCount()
  local said = ask("nickname_no", 0, false)
  F.check("nickname_no: the row names " .. p[4], saidAny(said, p[4]), table.concat(said, " | "))
  F.check("nickname_no: 120 coins taken and no more", coins() == 0, "coins=" .. coins())
  F.check("nickname_no: an ABRA joins the party at level 15",
    partyCount() == slot + 1 and monSpecies(partyAddr(slot)) == p[1] and partyLevel(slot) == p[3],
    string.format("party=%d species=%d level=%d", partyCount(), monSpecies(partyAddr(slot)), partyLevel(slot)))
  F.check("nickname_no: it keeps its species name", nickOf(partyAddr(slot)):upper() == p[4],
    nickOf(partyAddr(slot)))
  -- The control for the two substruct reads below, and the upstream contract they depend on.
  -- `givemon` names the mon from `GetSpeciesName`, which points at
  -- `gSpeciesInfo[].speciesName[POKEMON_NAME_LENGTH + 1]`, a 13-byte array the compiler
  -- zero-pads. `SetBoxMonData(MON_DATA_NICKNAME)` copies data[10] and data[11] unconditionally
  -- (`src/pokemon.c:2665`), so a short species name stores CHAR_SPACE, not EOS, in both -- in
  -- bounds, and exactly the case the getter's "vanilla Pokemon have 0s" branch
  -- (`src/pokemon.c:2113`) maps back to EOS so the name still reads as four characters. Pinning
  -- both halves here means a letter found in those fields after the keyboard is a real write and
  -- not a constant this suite happens to read.
  local cNo = nickChars(partyAddr(slot))
  F.check("nickname_no: a short species name leaves padding, not a letter, in characters 11 and 12",
    cNo[11] == 0x00 and cNo[12] == 0x00, string.format("c11=%02X c12=%02X", cNo[11], cNo[12]))
  F.check("nickname_no: and it still reads back as four characters",
    #nickOf(partyAddr(slot)) == 4, nickOf(partyAddr(slot)))
  F.check("nickname_no: no window left behind", windowCensus() == baseline, windowCensus())

  -- ---- the keyboard crossing ----------------------------------------------------------------------
  p = PRIZES[1]
  setCoins(p[2])
  slot = partyCount()
  said = ask("nickname_yes", 1, true)
  F.check("nickname_yes: 500 coins taken and no more", coins() == 0, "coins=" .. coins())
  F.check("nickname_yes: a CLEFAIRY joins the party at level 15",
    partyCount() == slot + 1 and monSpecies(partyAddr(slot)) == p[1] and partyLevel(slot) == p[3],
    string.format("party=%d species=%d level=%d", partyCount(), monSpecies(partyAddr(slot)), partyLevel(slot)))
  -- The keyboard opens empty and the A cadence fills it, so this is the maximum-length name case.
  F.check("nickname_yes: it wears the typed name, not CLEFAIRY",
    nickOf(partyAddr(slot)):upper() ~= p[4] and #nickOf(partyAddr(slot)) > 0,
    nickOf(partyAddr(slot)))
  F.check("nickname_yes: the name is typed to the twelve-character cap",
    #nickOf(partyAddr(slot)) == NAME_CAP, nickOf(partyAddr(slot)))
  local c = nickChars(partyAddr(slot))
  F.check("nickname_yes: characters 11 and 12 survive in the encrypted substruct",
    c[11] ~= 0xFF and c[12] ~= 0xFF, string.format("c11=%02X c12=%02X", c[11], c[12]))
  F.check("nickname_yes: the checksum still covers the substruct write", checksumOk(partyAddr(slot)),
    "checksum")
  F.check("nickname_yes: no window left behind after the naming screen",
    windowCensus() == baseline, windowCensus())

  -- ---- the slot the keyboard names ---------------------------------------------------------------
  -- Her script names `getpartysize - 1`, so fill the party to five first and check that the typed
  -- name lands on slot 5 and nothing else is touched.
  while partyCount() < 5 do createMon(partyCount(), SPECIES_MAGIKARP, 10); F.idle(10) end
  local before = {}
  for i = 0, 4 do before[i] = nickOf(partyAddr(i)) end
  p = PRIZES[2]
  setCoins(p[2])
  said = ask("nickname_last_slot", 2, true)
  F.check("nickname_last_slot: 2800 coins taken and no more", coins() == 0, "coins=" .. coins())
  F.check("nickname_last_slot: the WOBBUFFET lands in slot 5",
    partyCount() == 6 and monSpecies(partyAddr(5)) == p[1], "party=" .. partyCount())
  F.check("nickname_last_slot: slot 5 wears the typed name",
    nickOf(partyAddr(5)):upper() ~= p[4] and #nickOf(partyAddr(5)) > 0, nickOf(partyAddr(5)))
  local untouched = true
  for i = 0, 4 do if nickOf(partyAddr(i)) ~= before[i] then untouched = false end end
  F.check("nickname_last_slot: no other party member was renamed", untouched,
    table.concat(before, ",") .. " -> " .. (function()
      local t = {}; for i = 0, 4 do t[#t + 1] = nickOf(partyAddr(i)) end; return table.concat(t, ",")
    end)())
  F.check("nickname_last_slot: no window left behind", windowCensus() == baseline, windowCensus())

  -- ---- a full party: the PC notice and no keyboard at all ----------------------------------------
  p = PRIZES[3]
  setCoins(p[2])
  local box = firstFreeBoxSlot()
  said = ask("boxed_no_keyboard", 3, false)
  F.check("boxed_no_keyboard: 5500 coins taken and no more", coins() == 0, "coins=" .. coins())
  F.check("boxed_no_keyboard: the PC notice is shown", saidAny(said, "transferred to"),
    table.concat(said, " | "))
  F.check("boxed_no_keyboard: no nickname is offered for a boxed prize",
    not saidAny(said, "nickname"), table.concat(said, " | "))
  F.check("boxed_no_keyboard: the DRATINI is in the box under its species name",
    box ~= nil and monSpecies(boxAddr(box)) == p[1] and nickOf(boxAddr(box)):upper() == p[4],
    string.format("species=%d name=%s", box and monSpecies(boxAddr(box)) or -1, box and nickOf(boxAddr(box)) or "?"))
  F.check("boxed_no_keyboard: the party is still six", partyCount() == 6, "party=" .. partyCount())
  F.check("boxed_no_keyboard: no window left behind", windowCensus() == baseline, windowCensus())

  -- The field has to survive it. Step vertically; the counter is north of the player.
  F.idle(60); F.shot("field_after")
  local sx, sy = F.pos()
  local walked = F.step("Down") and F.step("Up")
  local ex, ey = F.pos()
  F.check("the field is walkable after the keyboard", walked and ex == sx and ey == sy,
    string.format("(%d,%d)->(%d,%d)", sx, sy, ex, ey))
  F.shot("field_after_steps")
  F.check("the window table is clean once the player has moved", windowCensus() == baseline, windowCensus())

  F.finish()
end)
