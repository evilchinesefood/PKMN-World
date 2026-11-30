-- #663: seed earned ribbons, select titles through the summary,
-- then start a wild encounter with the same party and capture the send-out.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "RibbonTitles")

local function tap(key, frames)
  F.press(key, 2)
  F.idle(frames or 30)
end

local function seedMon(mon, ribbonBit, nickname)
  local pid = F.r32(mon)
  local key = pid ~ F.r32(mon + 4)
  local misc = F.r8(S.sSubstructOffsets + 3 * 24 + pid % 24)
  if nickname then
    for i = 1, 10 do F.w8(mon + 7 + i, nickname:byte(i) - 65 + 0xBB) end
    local growth = mon + 32 + F.r8(S.sSubstructOffsets + pid % 24) * 12
    local function setChar(offset, shift, index)
      local word = F.r32(growth + offset) ~ key
      local char = nickname:byte(index) - 65 + 0xBB
      F.w32(growth + offset, ((word & ~(0xFF << shift)) | (char << shift)) ~ key)
    end
    setChar(4, 21, 11)
    setChar(8, 22, 12)
  end
  local ribbonWord = mon + 32 + misc * 12 + 8
  F.w32(ribbonWord, ((F.r32(ribbonWord) ~ key) | (1 << ribbonBit)) ~ key)
  local checksum = 0
  for offset = 32, 76, 4 do
    local word = F.r32(mon + offset) ~ key
    checksum = checksum + (word & 0xFFFF) + (word >> 16)
  end
  F.w16(mon + 28, checksum & 0xFFFF)
end

local function itemPanel()
  for i = 0, 31 do
    local win = S.gWindows + i * S.Window.stride
    if F.r8(win + S.Window.bg) == 0 and F.r8(win + S.Window.tilemapLeft) == 1
      and F.r8(win + S.Window.tilemapTop) == 12 then
      local tiles = F.r32(win + S.Window.tileData)
      local words = {}
      for offset = 0, 32 * F.r8(win + S.Window.width) * F.r8(win + S.Window.height) - 4, 4 do
        words[#words + 1] = F.r32(tiles + offset)
      end
      return table.concat(words, ",")
    end
  end
end

local function wildDouble()
  -- setwildbattle PIDGEY, 2, NONE, RATTATA, 2; dowildbattle; end
  local script = {0xB6, 16, 0, 2, 0, 0, 19, 0, 2, 0, 0, 0xB7, 0x02}
  local addr = S.gStringVar4 + 960
  for i, byte in ipairs(script) do F.w8(addr + i - 1, byte) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, addr)
  F.w8(S.sGlobalScriptContextStatus, 0)
end

local function battleLine()
  local text = {}
  for i = 0, 127 do
    local b = F.r8(S.gDisplayedStringBattle + i)
    if b == 0xFF then break end
    if b >= 0xBB and b <= 0xD4 then text[#text+1] = string.char(65 + b - 0xBB)
    elseif b >= 0xD5 and b <= 0xEE then text[#text+1] = string.char(97 + b - 0xD5)
    elseif b == 0xAB then text[#text+1] = "!"
    else text[#text+1] = " " end
  end
  return (table.concat(text):lower():gsub(" +", " "))
end

F.run(function()
  if not F.check("boot", F.boot(100)) then F.finish(); return end
  F.dbg(); F.sel(2); F.sel(9); F.bOut(6)
  if not F.check("debug party created", F.r8(S.gPartiesCount) == 1) then F.finish(); return end
  local lead = S.gParties
  local second = lead + S.Pokemon.size
  for slot = 1, 3 do
    for offset = 0, S.Pokemon.size - 1 do
      F.w8(lead + slot * S.Pokemon.size + offset, F.r8(lead + offset))
    end
  end
  F.w8(S.gPartiesCount, 4)
  seedMon(lead + 3 * S.Pokemon.size, 0) -- Cool contest ribbon only
  seedMon(lead, 18, "WILLOWBRANCH")
  seedMon(second, 15)
  local function selected(mon)
    return ((F.r16(mon + 30) >> 12) & 3) | ((F.r16(mon + 30) >> 13) & 4) | ((F.r8(mon + 19) >> 4) & 8)
  end
  local partyFlag = 0x948 -- FLAG_SYS_POKEMON_GET
  local flags = F.sb1() + S.SaveBlock1.flags + partyFlag // 8
  F.w8(flags, F.r8(flags) | (1 << (partyFlag % 8)))
  tap("Start", 60)
  if not F.check("party icon available", F.selectStartIcon(1)) then F.finish(); return end
  tap("A", 120)
  tap("A")
  tap("A", 150)
  F.shot("artist_info_prompt")
  tap("A")
  F.shot("current_no_title")
  tap("Right")
  F.shot("artist_preview")
  tap("B")
  F.check("B cancels the preview", selected(lead) == 0)
  tap("A")
  tap("Right")
  tap("A")
  F.check("A equips Artist", selected(lead) == 4)
  F.shot("artist_equipped")
  tap("Left")
  tap("A")
  F.check("No title clears Artist", selected(lead) == 0)
  tap("Right")
  tap("A")
  tap("B")
  tap("Down", 100)
  tap("A")
  tap("Right")
  tap("A")
  F.check("second Pokemon equips Champion", selected(second) == 1 and selected(lead) == 4)
  tap("B")
  for _, fixture in ipairs({"no_ribbons", "contest_only"}) do
    tap("Down", 100)
    F.shot(fixture .. "_info")
    -- The preview draws on the held-item window. Compare its pixels alone:
    -- the Summary background behind transparent tiles scrolls every frame.
    local before = itemPanel()
    tap("A")
    F.check(fixture .. ": A stays on Info", before ~= nil and before == itemPanel())
  end
  for i = 1, 8 do
    tap("B", 50)
    if F.ow() and F.ensureFree() then break end
  end
  if not F.check("returned to field", F.ow()) then F.finish(); return end
  wildDouble()
  local line
  local expected = "go!.*willowbranch the model for paintings.*and buffie the champion!"
  for frame = 1, 1800 do
    F.idle(1)
    line = battleLine()
    if line:match(expected) then break end
    if frame % 45 == 0 then F.press("A", 1) end
  end
  if F.check("double send-out names both Pokemon with their selected titles", line:match(expected), line) then
    -- Both titles fit the two-line BW window. Capture after the slow text has
    -- finished printing and before the send-out animation clears the window.
    F.idle(90)
    tap("A", 208)
  end
  F.shot("battle_send_out")
  F.finish()
end)
