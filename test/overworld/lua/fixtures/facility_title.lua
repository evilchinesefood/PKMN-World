-- A genuinely earned, equipped Champion title on the lead entering a facility.
local T = {}

local function ribbonWord(F, S, mon)
  local pid = F.r32(mon)
  local misc = F.r8(S.sSubstructOffsets + 72 + pid % 24)
  return mon + 32 + 12 * misc + 8, pid ~ F.r32(mon + 4)
end

function T.id(F, mon)
  local header = F.r16(mon + 30)
  return ((header >> 12) & 3) | ((header >> 13) & 4) | ((F.r8(mon + 19) >> 4) & 8)
end

function T.equip(F, S, mon)
  local word, key = ribbonWord(F, S, mon)
  F.w32(word, ((F.r32(word) ~ key) | (1 << 15)) ~ key)
  local checksum = 0
  for offset = 32, 76, 4 do
    local value = F.r32(mon + offset) ~ key
    checksum = checksum + (value & 0xFFFF) + ((value >> 16) & 0xFFFF)
  end
  F.w16(mon + 28, checksum & 0xFFFF)
  F.w16(mon + 30, (F.r16(mon + 30) & 0x4FFF) | 0x1000)
  F.w8(mon + 19, F.r8(mon + 19) & 0x7F)
  return {pid = F.r32(mon), ot = F.r32(mon + 4)}
end

function T.isOriginalChampion(F, S, mon, original)
  local word, key = ribbonWord(F, S, mon)
  return F.r32(mon) == original.pid and F.r32(mon + 4) == original.ot
    and T.id(F, mon) == 1 and ((F.r32(word) ~ key) & (1 << 15)) ~= 0
end

return T
