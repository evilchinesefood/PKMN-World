-- Link and wireless entry points played with no partner. The merged game retired every link
-- service; what is left on reachable maps is a set of sealed desks and the mart questionnaire.
--
-- Case "LinkDesksQuestionnaire" (this file's own row): the questionnaire on the counter of the Pewter (Kanto),
-- Petalburg (Hoenn) and Battle Frontier marts, by real input. NO at its YES/NO; YES and back out of
-- the Easy Chat screen; YES, one word and confirm. A filled questionnaire ends with the clerk facing
-- down for the thank-you, as FireRed and Emerald do (pokefirered field_specials.c sMartMaps names
-- Pewter's clerk, local id 3; every other mart's is 1). Then a save, a soft reset inside the Easy
-- Chat screen and Continue: the player stands where the save was, party, Bag and money intact, and
-- the questionnaire answers again. Mystery Gift never unlocks.
--
-- Case "LinkDesksSealed": the sealed desks, each talked to with a seeded mash: the Battle Tower
-- LINK MULTI attendant, the Lilycove LINK CONTEST receptionist and link Berry Blender, the Two
-- Island and Mossdeep game corner hosts, and the World Transit 2F wireless monitor tile (inert in
-- the hub). Each must give its text and hand control back with party, Bag and money intact.
--
-- Case "LinkDesksMainMenu": FLAG_SYS_MYSTERY_GIFT_ENABLE and FLAG_SYS_MYSTERY_EVENT_ENABLE set,
-- saved, then the title screen and main menu: three rows only, every row walked, OPTION in and
-- out, and CONTINUE back to the field where the save was.
--
-- PW_SEED reseeds the mashes (default 1).
-- Run via test/overworld/mgba-run.sh test/overworld/lua/LinkDesksNoPartner.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
-- The wrappers LinkDesksSealed.lua, LinkDesksMainMenu.lua and LinkDesksCenterExit.lua set
-- PW_LINKDESKS_CASE; run directly, this file plays the questionnaire.
local CASE = PW_LINKDESKS_CASE or "LinkDesksQuestionnaire"
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or (PW_LINKDESKS_CASE or "LinkDesksNoPartner"))

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local PARTY_SIZE = 6
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local DIR_SOUTH, DIR_EAST = 1, 4
local FLAG_SYS_MYSTERY_GIFT_ENABLE = 0x948 + 0x7B
local FLAG_SYS_MYSTERY_EVENT_ENABLE = 0x948 + 0x4C

local seed = tonumber(os.getenv("PW_SEED") or "") or 1
local function rand(n)
  seed = (seed * 1103515245 + 12345) % 2147483648
  return (seed >> 16) % n + 1
end
local MASH_KEYS = { "A", "B", "Up", "Down", "Left", "Right", "Start", "Select", "L", "R" }

local BUF = S.gStringVar4 + 900
local function runScript(bytes)
  for i, v in ipairs(bytes) do F.w8(BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, 0)
  for _ = 1, 4 do le16(b, 0) end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function awaitControl(n)
  local steady = 0
  for i = 1, n do
    if hasControl() then steady = steady + 1 else steady = 0 end
    if steady >= 20 then return true end
    emu.frameadvance()
    if i % 120 == 0 and F.reportCrash("await") then return false end
  end
  return false
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

local function flagGet(id) return (F.r8(F.sb1() + S.SaveBlock1.flags + id // 8) >> (id % 8)) & 1 == 1 end
local function flagSet(id)
  local a = F.sb1() + S.SaveBlock1.flags + id // 8
  F.w8(a, F.r8(a) | (1 << (id % 8)))
end

-- Text the field message box last expanded (msgbox writes it to gStringVar4).
local CH = { [0x00] = " ", [0x1B] = "e", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-", [0xB0] = "...",
  [0xB4] = "'", [0xB8] = ",", [0xFA] = " ", [0xFB] = " ", [0xFE] = " " }
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
local function shownText()
  local s = {}
  for i = 0, 399 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    s[#s + 1] = CH[c] or "~"
  end
  return table.concat(s)
end
local Seen = { all = {} }
local function noteText()
  local t = shownText()
  if t ~= "" and t ~= Seen.last then Seen.last = t; Seen.all[#Seen.all + 1] = t end
end
local function heard() return table.concat(Seen.all, " | ") end
local function resetHeard() Seen.all, Seen.last = {}, nil; F.w8(S.gStringVar4, 0xFF) end
local function frame(keys) joypad.set(keys or {}); emu.frameadvance(); noteText() end
local function idleN(n) for _ = 1, n do frame() end end
local function tap(k, hold) for _ = 1, (hold or 2) do frame({ [k] = true }) end frame() end
local function has(s, w) return s:find(w, 1, true) ~= nil end

-- Party, Bag and money as one comparable string.
local function stateParts()
  local t = { tostring(F.r8(S.gPartiesCount)), tostring(F.money()) }
  for i = 0, PARTY_SIZE * S.Pokemon.size - 1, 4 do t[#t + 1] = string.format("%08x", F.r32(S.gParties + i)) end
  for p = 0, 4 do
    local ptr = F.r32(S.gBagPockets + p * S.BagPocket.stride)
    local cap = F.pocketCap(p)
    if ptr >= 0x02000000 and ptr < 0x02040000 and cap > 0 and cap < 400 then
      local key = F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF
      for s = 0, cap - 1 do
        -- the quantity is XORed with the key, which a return to the field may re-roll
        t[#t + 1] = string.format("%d:%d", F.r16(ptr + s * 4), F.r16(ptr + s * 4 + 2) ~ key)
      end
    end
  end
  return t
end
local function stateSig() return table.concat(stateParts(), ",") end
local function stateDiff(a, b)
  local d = {}
  for i = 1, math.max(#a, #b) do if a[i] ~= b[i] then d[#d + 1] = string.format("%d:%s>%s", i, tostring(a[i]), tostring(b[i])) end end
  return table.concat(d, " ", 1, math.min(#d, 8))
end

local function objByLocalId(id)
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + S.ObjectEvent.localId) == id then return o end
  end
end
local function facing(id)
  local o = objByLocalId(id)
  return o and (F.r8(o + S.ObjectEvent.facing) & 0xF) or -1
end

local function warp(g, n, x, y)
  runScript({ 0x39, g, n, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(30); return true end
  end
  return false
end

-- Pages and mashes until control returns. mash=true adds seeded keys while a script holds the field.
local function settle(tag, mash, n)
  local steady = 0
  for i = 1, n or 3000 do
    if hasControl() then
      steady = steady + 1
      frame()
      if steady >= 30 then return true end
    else
      steady = 0
      if mash and i % 3 == 0 then frame({ [MASH_KEYS[rand(#MASH_KEYS)]] = true })
      elseif i % 30 == 0 then frame({ B = true })
      else frame() end
    end
    if i % 200 == 0 and F.reportCrash(tag) then return false end
  end
  return false
end

local function saveNow()
  for try = 1, 3 do
    awaitControl(1800)
    F.w16(S.gSaveAttemptStatus, SENTINEL)
    F.press("Start", 2); F.idle(60)
    if F.selectStartIcon(USM_ICO_SAVE) then
      for i = 1, 3000 do
        if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
          F.idle(30)
          for _ = 1, 6 do F.press("B", 2); F.idle(20) end
          if F.r16(S.gSaveAttemptStatus) == 1 then return true end
          break
        end
        if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
        emu.frameadvance()
      end
    end
    F.L("  save attempt " .. try .. " failed")
    for _ = 1, 6 do F.press("B", 2); F.idle(20) end
  end
  return false
end

local function softReset()
  local before = F.cb2()
  for held = 1, 600 do
    joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance()
    if held >= 10 and F.cb2() ~= before then break end
  end
  joypad.set({})
end

local function walkable(tag)
  local x, y = F.pos()
  local ok = F.step("Down") or F.step("Left") or F.step("Right")
  if ok then
    local nx, ny = F.pos()
    if ny > y then F.step("Up") elseif nx < x then F.step("Right") elseif nx > x then F.step("Left") end
  end
  return F.check(tag .. ": the field is walkable", ok, where())
end

-- ---------------------------------------------------------------------------------------------
-- Questionnaire
-- ---------------------------------------------------------------------------------------------
local MARTS = {
  { name = "Pewter",   g = 40, n = 3,  sx = 1, sy = 5, clerk = 3 },
  { name = "Petalburg", g = 8, n = 5,  sx = 0, sy = 5, clerk = 1 },
  { name = "Frontier", g = 26, n = 55, sx = 0, sy = 5, clerk = 1 },
}

-- Face the questionnaire and press A; true once its YES/NO box is up.
local function openQuestionnaire(m, tag)
  local x, y = F.pos()
  if x ~= m.sx or y ~= m.sy then
    if not F.leg(m.sx, m.sy) then F.check(tag .. ": reaches the counter", false, where()); return false end
  end
  F.face("Up")
  F.w8(S.sMenu + S.Menu.cursorPos, 0)
  F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
  resetHeard()
  tap("A")
  for i = 1, 900 do
    if F.r8(S.sMenu + S.Menu.maxCursorPos) == 1 and not hasControl() then idleN(8); break end
    if i % 40 == 0 then tap("A") end
    frame()
  end
  local up = F.r8(S.sMenu + S.Menu.maxCursorPos) == 1
  F.check(tag .. ": the questionnaire asks YES/NO", up and has(heard(), "questionnaire"), heard())
  return up
end

local function waitEasyChat(tag)
  for i = 1, 900 do
    if F.cb2() == S.CB2_EasyChatScreen then idleN(90); return true end
    frame()
  end
  F.check(tag .. ": the Easy Chat screen opens", false, string.format("cb2=%08x", F.cb2()))
  return false
end

local function questionnaireTrials(m)
  local T = m.name
  if not F.check(T .. ": warp into the mart", warp(m.g, m.n, m.sx, m.sy + 1), where()) then return end
  local clerk0 = facing(m.clerk)
  local sig0 = stateParts()

  -- NO
  if openQuestionnaire(m, T .. " NO") then
    tap("B")
    F.check(T .. " NO: control returns", settle(T .. "_no", false, 900), where())
    F.check(T .. " NO: the clerk did not turn", facing(m.clerk) == clerk0, tostring(facing(m.clerk)))
  end

  -- YES, then back out of the Easy Chat screen without a word
  if openQuestionnaire(m, T .. " back out") then
    tap("A")
    if waitEasyChat(T .. " back out") then
      F.shot(T .. "_easychat")
      tap("B"); idleN(90)
      F.shot(T .. "_quit_prompt")
      tap("Up"); idleN(10)  -- the prompt opens on No
      tap("A")              -- Yes, quit editing
      local back = false
      for _ = 1, 900 do if F.ow() then back = true; break end frame() end
      F.check(T .. " back out: returns to the field", back, string.format("cb2=%08x", F.cb2()))
      F.check(T .. " back out: control returns", settle(T .. "_backout", false, 900), where())
      F.check(T .. " back out: no thank-you for an empty form", not has(heard(), "Thank you"), heard())
      F.check(T .. " back out: the clerk did not turn", facing(m.clerk) == clerk0, tostring(facing(m.clerk)))
    end
  end

  -- YES, one word, confirm
  if openQuestionnaire(m, T .. " fill") then
    tap("A")
    if waitEasyChat(T .. " fill") then
      tap("A"); idleN(60)   -- open the keyboard on the first word slot
      tap("A"); idleN(60)   -- open the first word group
      tap("A"); idleN(60)   -- take its first word
      F.shot(T .. "_one_word")
      tap("Start"); idleN(60)
      F.shot(T .. "_confirm_prompt")
      tap("A")              -- YES, these words
      local back = false
      for _ = 1, 900 do if F.ow() then back = true; break end frame() end
      F.check(T .. " fill: returns to the field", back, string.format("cb2=%08x", F.cb2()))
      F.L(string.format("  result=%d 0x8004=%d", F.r16(S.gSpecialVar_Result), F.r16(S.gSpecialVar_0x8004)))
      local turned = -1
      for i = 1, 600 do
        frame()
        if has(heard(), "Thank you") then idleN(20); turned = facing(m.clerk); break end
      end
      F.shot(T .. "_thank_you")
      F.check(T .. " fill: the thank-you", has(heard(), "Thank you"), heard())
      F.check(T .. " fill: the clerk faces down for it", turned == DIR_SOUTH,
        string.format("clerk local id %d facing %d (was %d)", m.clerk, turned, clerk0))
      F.check(T .. " fill: control returns", settle(T .. "_fill", true, 2400), where())
    end
  end

  F.check(T .. ": Mystery Gift still locked", not flagGet(FLAG_SYS_MYSTERY_GIFT_ENABLE)
    and not flagGet(FLAG_SYS_MYSTERY_EVENT_ENABLE), "")
  F.check(T .. ": party, Bag and money intact", stateDiff(sig0, stateParts()) == "", stateDiff(sig0, stateParts()))
  F.check(T .. ": no crash screen", not F.reportCrash(T), "")
  walkable(T)
end

local function questionnaireReset()
  local m = MARTS[1]
  local T = "reset"
  if not warp(m.g, m.n, m.sx, m.sy) then F.check(T .. ": warp into the mart", false, where()); return end
  F.face("Up")
  if not F.check(T .. ": save at the counter", saveNow(), where()) then return end
  local sx, sy = F.pos()
  local sig0 = stateParts()
  if openQuestionnaire(m, T) then
    tap("A")
    if waitEasyChat(T) then
      tap("A"); idleN(30 + rand(60))
      F.shot("reset_in_easychat")
      softReset()
      F.idle(60)
      local booted = F.boot(nil, true)
      F.check(T .. ": Continue reaches the field", booted)
      if booted then
        F.check(T .. ": no crash screen", not F.reportCrash(T), "")
        local x, y = F.pos()
        F.check(T .. ": resumes where it saved", F.grp() == m.g and F.mapn() == m.n and x == sx and y == sy, where())
        F.check(T .. ": control returns", awaitControl(2400), where())
        F.check(T .. ": party, Bag and money from the save", stateDiff(sig0, stateParts()) == "", stateDiff(sig0, stateParts()))
        F.shot("reset_continued")
        if openQuestionnaire(m, T .. " again") then
          tap("B")
          F.check(T .. " again: control returns", settle(T .. "_again", false, 900), where())
        end
        walkable(T)
      end
    end
  end
end

-- ---------------------------------------------------------------------------------------------
-- Sealed desks
-- ---------------------------------------------------------------------------------------------
local DESKS = {
  -- The hub's name on every sign, ticket and save window is WORLD TRANSIT; REGION HUB is the map's
  -- internal name.
  { tag = "tower_link_multi", g = 26, n = 5, x = 18, y = 6, face = "Up", want = "BATTLE NET",
    names = "WORLD TRANSIT", never = "REGION HUB" },
  { tag = "contest_link",     g = 13, n = 4, x = 15, y = 4, face = "Up", want = "LINK CONTESTS are not" },
  { tag = "blender_link",     g = 13, n = 4, x = 23, y = 4, face = "Down", want = "out of service" },
  { tag = "mossdeep_info",    g = 14, n = 11, x = 4, y = 3, face = "Up", want = "serviced" },
  { tag = "mossdeep_oldman",  g = 14, n = 11, x = 6, y = 3, face = "Up", want = "serviced" },
  { tag = "hub2f_monitor",    g = 100, n = 1, x = 8, y = 4, face = "Up", want = nil },
}

local function talkDesk(d)
  if not F.check(d.tag .. ": warp", warp(d.g, d.n, d.x, d.y), where()) then return end
  F.face(d.face)
  local sig0 = stateParts()
  resetHeard()
  tap("A")
  local ran = false
  for _ = 1, 60 do if not hasControl() then ran = true; break end frame() end
  idleN(30)
  F.shot(d.tag)
  local ok = settle(d.tag, true, 3000)
  if d.want then
    F.check(d.tag .. ": gives its text", ran and has(heard(), d.want), heard())
    if d.names then
      F.check(d.tag .. ": names the hub " .. d.names, has(heard(), d.names) and not has(heard(), d.never), heard())
    end
  else
    F.check(d.tag .. ": A at the tile starts nothing", not ran, heard())
  end
  F.check(d.tag .. ": control returns", ok, where())
  F.check(d.tag .. ": party, Bag and money intact", stateDiff(sig0, stateParts()) == "", stateDiff(sig0, stateParts()))
  F.check(d.tag .. ": no crash screen", not F.reportCrash(d.tag), "")
  walkable(d.tag)
end

-- ---------------------------------------------------------------------------------------------
-- Main menu with the Mystery Gift and Mystery Event unlocks set
-- ---------------------------------------------------------------------------------------------
local HAS_SAVED_GAME = 1
-- Task_MainMenu* keeps tMenuType in data[0], tCurrItem in data[1], tItemCount in data[12].
local function findMenuTask()
  for i = 0, S.Task.count - 1 do
    local b = S.gTasks + i * S.Task.stride
    if F.r8(b + S.Task.isActive) ~= 0 then
      local typ, cur, n = F.rs16(b + S.Task.data), F.rs16(b + S.Task.data + 2), F.rs16(b + S.Task.data + 24)
      if typ >= 0 and typ <= 3 and n == typ + 2 and cur >= 0 and cur < n then return i, typ, cur, n end
    end
  end
end
local function menuCursor(i) return F.rs16(S.gTasks + i * S.Task.stride + S.Task.data + 2) end

-- From the title screen to a drawn main menu, pressing Start only (A would pick CONTINUE).
local function reachMainMenu(tag)
  for f = 1, 6000 do
    local i = findMenuTask()
    if i and F.cb2() == S.CB2_MainMenu then F.idle(120); return findMenuTask() end
    if f % 30 == 0 then F.press("Start", 2) end
    F.idle(1)
  end
  F.check(tag .. ": the main menu opens", false, string.format("cb2=%08x", F.cb2()))
end

local function mainMenuCase()
  flagSet(FLAG_SYS_MYSTERY_GIFT_ENABLE)
  flagSet(FLAG_SYS_MYSTERY_EVENT_ENABLE)
  if not F.check("menu: save with both unlocks set", saveNow(), where()) then return end
  local sg, sn = F.grp(), F.mapn()
  local sx, sy = F.pos()
  local sig0 = stateParts()
  softReset()
  local i, typ, cur, n = reachMainMenu("menu")
  if not i then return end
  F.shot("main_menu")
  F.check("menu: no MYSTERY GIFT or MYSTERY EVENTS row", typ == HAS_SAVED_GAME and n == 3,
    string.format("tMenuType=%d tItemCount=%d", typ, n))
  local maxCur = cur
  for _ = 1, 6 do F.press("Down", 2); F.idle(12); maxCur = math.max(maxCur, menuCursor(i)) end
  F.check("menu: the cursor stops on OPTION, the third row", maxCur == 2 and menuCursor(i) == 2,
    string.format("max %d now %d", maxCur, menuCursor(i)))
  F.press("A", 2)
  local opened = false
  for _ = 1, 600 do if F.cb2() ~= S.CB2_MainMenu then opened = true; break end F.idle(1) end
  F.check("menu: OPTION opens", opened, string.format("cb2=%08x", F.cb2()))
  F.idle(90); F.shot("option_menu")
  F.press("B", 2)
  local j, typ2, cur2, n2
  for _ = 1, 900 do
    if F.cb2() == S.CB2_MainMenu then F.idle(60); j, typ2, cur2, n2 = findMenuTask(); break end
    F.idle(1)
  end
  F.check("menu: back from OPTION to the same three rows, on OPTION", j ~= nil and n2 == 3 and cur2 == 2,
    j and string.format("tItemCount=%d tCurrItem=%d", n2, cur2) or string.format("cb2=%08x", F.cb2()))
  if not j then return end
  for _ = 1, 4 do F.press("Up", 2); F.idle(12) end
  F.check("menu: the cursor back on CONTINUE", menuCursor(j) == 0, tostring(menuCursor(j)))
  F.press("A", 2)
  local booted = F.boot(nil, true)
  F.check("menu: CONTINUE reaches the field", booted)
  if not booted then return end
  local x, y = F.pos()
  F.check("menu: resumes where it saved", F.grp() == sg and F.mapn() == sn and x == sx and y == sy, where())
  F.check("menu: control returns", awaitControl(2400), where())
  F.check("menu: party, Bag and money from the save", stateDiff(sig0, stateParts()) == "", stateDiff(sig0, stateParts()))
  F.check("menu: no crash screen", not F.reportCrash("menu"), "")
  walkable("menu")
end

-- ---------------------------------------------------------------------------------------------
-- Leaving a Pokemon Center after a cancelled link-desk visit, one center per region
-- ---------------------------------------------------------------------------------------------
local MAP_HEADER_MUSIC = 0x10
local CENTERS = {
  { name = "Oldale",   g = 2,  n = 2, tx = 11, door = { 7, 8 }, og = 0,  on = 10, ox = 6,  oy = 16, music = 363 },
  { name = "Viridian", g = 39, n = 4, tx = 12, door = { 7, 8 }, og = 37, on = 1,  ox = 26, oy = 26, music = 526 },
  -- Violet's aide stands at (9,4), so that walk drops a row first.
  { name = "Violet",   g = 78, n = 4, tx = 12, door = { 7, 8 }, og = 75, on = 6,  ox = 39, oy = 45, music = 657,
    path = { { 12, 4 }, { 10, 4 }, { 10, 5 }, { 7, 5 } } },
}
local function linkState()
  return string.format("comm=%d remote=%d status=%08x open=%d", F.r8(S.gWirelessCommType),
    F.r8(S.gReceivedRemoteLinkPlayers), F.r32(S.gLinkStatus), F.r8(S.sLinkOpen))
end
local function followerNear()
  local x, y = F.pos()
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + S.ObjectEvent.localId) == 0xFE then
      local hidden = ((F.r8(o + 1) >> 5) & 1) == 1
      local fx, fy = F.rs16(o + 0x10) - 7, F.rs16(o + 0x12) - 7
      return not hidden and math.abs(fx - x) + math.abs(fy - y) <= 1, string.format("(%d,%d) hidden=%s", fx, fy, tostring(hidden))
    end
  end
  return false, "none"
end

local function centerExit(c)
  local T = c.name
  if not F.check(T .. ": warp into the center", warp(c.g, c.n, c.tx, 2), where()) then return end
  local link0 = linkState()
  local sig0 = stateParts()
  -- The Battle Net terminal took the link desks' place: open it and back out with B.
  F.face("Up")
  resetHeard()
  tap("A")
  local menu = false
  for i = 1, 900 do
    if F.r8(S.sMenu + S.Menu.maxCursorPos) >= 1 and not hasControl() and has(heard(), "BATTLE NET") then menu = true; idleN(20); break end
    if i % 30 == 0 then tap("A") end
    frame()
  end
  F.check(T .. ": the terminal menu opens", menu, heard())
  tap("B")
  F.check(T .. ": B backs out", settle(T .. "_terminal", false, 1500), where())
  -- A Start menu round trip runs the map's ON_RESUME table (CableClub_OnResume).
  F.press("Start", 2); F.idle(60); F.press("B", 2)
  F.check(T .. ": the Start menu closes", awaitControl(900), where())
  local walked = true
  for _, p in ipairs(c.path or { { c.tx, 4 } }) do walked = walked and F.leg(p[1], p[2]) end
  if not (walked and F.leg(c.door[1], c.door[2] - 1)) then F.check(T .. ": walks to the door", false, where()); return end
  for _ = 1, 120 do
    if F.grp() ~= c.g or F.mapn() ~= c.n then break end
    frame({ Down = true })
  end
  frame()
  F.check(T .. ": control returns outside", awaitControl(1500), where())
  local x, y = F.pos()
  F.check(T .. ": the door leads to the town's center door", F.grp() == c.og and F.mapn() == c.on
    and x == c.ox and y == c.oy + 1, where())
  F.check(T .. ": the town's music plays", F.r16(S.sCurrentMapMusic) == c.music
    and F.r16(S.gMapHeader + MAP_HEADER_MUSIC) == c.music,
    string.format("playing %d header %d want %d", F.r16(S.sCurrentMapMusic), F.r16(S.gMapHeader + MAP_HEADER_MUSIC), c.music))
  F.step("Down"); F.idle(30)
  local near, fdesc = followerNear()
  F.check(T .. ": the follower walks out beside the player", near, fdesc)
  F.check(T .. ": the link stays closed", linkState() == link0 and F.r8(S.gWirelessCommType) == 0
    and F.r8(S.gReceivedRemoteLinkPlayers) == 0 and F.r8(S.sLinkOpen) == 0, link0 .. " -> " .. linkState())
  F.check(T .. ": party, Bag and money intact", stateDiff(sig0, stateParts()) == "", stateDiff(sig0, stateParts()))
  F.check(T .. ": no crash screen", not F.reportCrash(T), "")
  F.shot(T .. "_outside")
end

F.run(function()
  client.speedmode(800)
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  createMon(25, 20)
  createMon(1, 15)
  F.check("two Pokemon in the party", F.r8(S.gPartiesCount) == 2, tostring(F.r8(S.gPartiesCount)))
  F.L("case " .. CASE .. " seed " .. tostring(seed))

  if CASE == "LinkDesksCenterExit" then
    for _, c in ipairs(CENTERS) do centerExit(c) end
  elseif CASE == "LinkDesksMainMenu" then
    mainMenuCase()
  elseif CASE == "LinkDesksSealed" then
    for _, d in ipairs(DESKS) do talkDesk(d) end
  else
    for _, m in ipairs(MARTS) do questionnaireTrials(m) end
    questionnaireReset()
  end
  F.finish()
end)
