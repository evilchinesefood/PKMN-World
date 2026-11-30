-- A manual save stores the visible map tiles. Simulate the former walls,
-- rails and signal posts in that view, then exercise an ordinary Continue.
local S = require('symbols')
local F = require('lib').new(S, 'TransitSignContinue')
local scenes = {
  {name='Hub west', group=100, map=0, x=6, y=4},
  {name='Hub east', group=100, map=0, x=18, y=4},
  {name='Olivine jetty', group=88, map=8, x=9, y=14},
  {name='Goldenrod stopped', group=84, map=23, x=16, y=21, state=0},
  {name='Goldenrod running', group=84, map=23, x=16, y=21, state=10},
}

local function addresses(scene)
  local blocks = {}
  local width = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local grid = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  local function block(x, y, before, after)
    local address = grid + 2 * ((y + 7) * width + x + 7)
    blocks[#blocks + 1] = {address=address, before=before, after=after}
  end
  if scene.group == 100 then
    for i, start in ipairs({3, 10, 15, 20}) do
      for j = 0, 2 do
        block(start + j, 0, 0x732 + j, 0x782 + (i-1)*3 + j)
      end
    end
  elseif scene.group == 88 then
    block(9, 15, 0x706, 0x7A2)
  else
    local signal = scene.state == 0 and 0x7F8 or 0x7F9
    block(15, 20, 0x78C, signal)
    block(17, 20, 0x78C, signal)
  end
  return blocks
end

local function enter(scene)
  local buffer = S.gStringVar4 + 900
  local warp = {0x39, scene.group, scene.map, 0xFF, scene.x, 0, scene.y, 0, 0x27, 0x02}
  for i, byte in ipairs(warp) do F.w8(buffer + i-1, byte) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buffer)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 240 do
    F.idle(4)
    local x, y = F.pos()
    if F.grp() == scene.group and F.mapn() == scene.map and x == scene.x and y == scene.y
      and F.ow() and F.r8(S.sLockFieldControls) == 0 then
      F.idle(60)
      return true
    end
  end
  return false
end

local function save()
  F.w16(S.gSaveAttemptStatus, 0xFFFF)
  F.press('Start', 2)
  F.idle(60)
  if not F.selectStartIcon(7) then return false end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= 0xFFFF then break end
    joypad.set(i % 20 == 1 and {A=true} or {})
    emu.frameadvance()
  end
  F.idle(120)
  return F.r16(S.gSaveAttemptStatus) == 1
end

local function adjacentTile(scene)
  local width = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local grid = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  return grid + 2 * ((scene.y + 7) * width + scene.x + 9)
end

local function continueScene(scene, marker)
  client.reboot_core()
  local resumed = F.boot(nil, true)
  local x, y = F.pos()
  F.check('Continue at ' .. scene.name, resumed and F.grp() == scene.group and F.mapn() == scene.map and x == scene.x and y == scene.y)
  local correct = true
  for _, block in ipairs(addresses(scene)) do
    correct = correct and F.r16(block.address) == block.after
  end
  F.check('complete current sign and collision at ' .. scene.name, correct)
  F.check('unrelated saved tile survives at ' .. scene.name, F.r16(adjacentTile(scene)) == marker)
  F.shot(scene.name:gsub(' ', '_'))
end

F.run(function()
  assert(F.boot(100))
  local flag = F.sb1() + S.SaveBlock1.flags + 0x860//8 -- FLAG_SYS_POKEMON enables saving.
  F.w8(flag, F.r8(flag) | 1)
  for _, scene in ipairs(scenes) do
    if scene.state then F.w16(F.sb3() + S.SaveBlock3.regionVars + 0x83*2, scene.state) end
    assert(enter(scene))
    for _, block in ipairs(addresses(scene)) do F.w16(block.address, block.before) end
    local marker = F.r16(adjacentTile(scene)) ~ 1
    F.w16(adjacentTile(scene), marker)
    assert(save())
    continueScene(scene, marker)
  end
  F.finish()
end)
