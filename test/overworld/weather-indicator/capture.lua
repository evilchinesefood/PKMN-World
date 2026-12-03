-- Issue #661: battle weather indicator. Real moves, Bag/Party round trips, every icon,
-- Cloud Nine suppression, sprite exhaustion, battle exit and a repeated battle.
-- Run through run.sh, which supplies the PW_A_* addresses from the ELF.
package.path=assert(os.getenv('PW_FEATURE_LIB'))..'/?.lua;'..package.path
local mode=tonumber(os.getenv('PW_BATTLE_MODE') or '0')
local F,S,U,X,tap,hook,close,tasks,windows=require('swsh_helpers')('Weather'..mode)
local function A(n) return tonumber(assert(os.getenv('PW_A_'..n)),16) end
local WEATHER,CURSOR,TASK,MONS,SPR,V5,V6,V7=A('WEATHER'),A('CURSOR'),A('TASK'),A('MONS'),A('SPRITES'),A('V5'),A('V6'),A('V7')
local ANIM=A('ANIM')
local GFX=assert(os.getenv('PW_WI_GFX'))
local function action()
 for i=1,600 do
  if (F.r32(U.gBattlerControllerFuncs)&~1)==U.HandleInputChooseAction then F.idle(40);return true end
  tap('A',1,12)
 end
 return false
end
local function icon() return tasks(TASK) end
-- OBJ palette of the indicator sprite, as a string. A slot taken mid-transition is later
-- overwritten by a battler palette, so the colours must survive a Bag/Party round trip.
local function palsig()
 for i=0,15 do local p=S.gTasks+i*40
  if F.r8(p+4)~=0 and (F.r32(p)&~1)==(TASK&~1) then
   local slot=F.r16(SPR+F.r16(p+8+2)*0x44+4)>>12;local t={}
   for c=1,15 do t[#t+1]=string.format('%04x',F.r16(0x5000200+slot*32+c*2)) end
   return table.concat(t)
  end
 end
 return 'none'
end
local function chosen() return (F.r32(U.gBattlerControllerFuncs)&~1)==U.HandleInputChooseAction end
-- Picks a move and watches every frame until the next command prompt. `anim` counts the frames a
-- battle animation was playing (the action phase) and `over` the ones among them with the icon up.
local function move(slot)
 local w={anim=0,over=0,frames=0}
 local function watch(n)
  for i=1,n do
   F.idle(1);w.frames=w.frames+1
   if F.r8(ANIM)~=0 then
    w.anim=w.anim+1
    if icon()~=0 then w.over=w.over+1;w.last=w.frames end
   end
  end
 end
 F.w8(CURSOR,slot);F.press('A',4);watch(40);F.w8(CURSOR,slot);F.press('A',4);watch(30)
 for i=1,600 do
  if chosen() then break end
  F.press('A',4);watch(12)
 end
 w.prompt=chosen()
 return w
end
local function bytes(path) local f=assert(io.open(path,'rb'));local d=f:read('a');f:close();return d end
-- The indicator sprite's OBJ tiles and colours against the graphic the build made from the PNG.
-- Returns the number of bytes and colours that differ, or -1 with no indicator up.
local function art(name)
 for i=0,15 do local p=S.gTasks+i*40
  if F.r8(p+4)~=0 and (F.r32(p)&~1)==(TASK&~1) then
   local attr2=F.r16(SPR+F.r16(p+8+2)*0x44+4)
   local tiles,pal=bytes(GFX..'/'..name..'.png.4bpp'),bytes(GFX..'/'..name..'.png.gbapal')
   assert(#tiles==0x100 and #pal==32,'unexpected indicator graphic size for '..name)
   local bad=0
   for b=0,#tiles-1 do if F.r8(0x6010000+(attr2&0x3ff)*32+b)~=tiles:byte(b+1) then bad=bad+1 end end
   for c=1,15 do if F.r16(0x5000200+(attr2>>12)*32+c*2)~=(pal:byte(c*2+1)|(pal:byte(c*2+2)<<8)) then bad=bad+1 end end
   return bad
  end
 end
 return -1
end
local function drawn(name,gfx) local bad=art(gfx);F.check(name..' draws the '..gfx..' graphic',bad==0,'differing bytes='..bad) end
local function bagcycle()
 local c=F.r8(S.gActionSelectionCursor)
 if c&2~=0 then tap('Up') end
 if c&1==0 then tap('Right') end
 tap('A',1,300);assert(tasks(U.Task_BagMenu_HandleInput)==1,'bag did not open')
 local inbag=icon()
 tap('B',1,300);assert(action())
 return inbag
end
local function tofight() local c=F.r8(S.gActionSelectionCursor);if c&1~=0 then tap('Left',1,30) end;if c&2~=0 then tap('Up',1,30) end end
local function poke(bits,name,expect,gfx)
 F.w16(WEATHER,bits);F.idle(40)
 F.check(name..(expect==1 and ' shows icon' or ' shows no icon'),icon()==expect);F.shot(name)
 if gfx then drawn(name,gfx) end
end
local function viaparty(name)
 local before=palsig()
 local c=F.r8(S.gActionSelectionCursor)
 if c&1~=0 then tap('Left',1,30) end
 if c&2==0 then tap('Down',1,30) end
 tap('A',1,300);local inmenu=icon()
 tap('B',1,300);assert(action())
 F.check(name..': Party open removes icon',inmenu==0);F.check(name..': Party cancel restores icon',icon()==1);F.check(name..': palette intact after Party',palsig()==before and before~='none');F.shot(name..'_party_return')
end
local function viabag(name)
 local before=palsig();local inbag=bagcycle();F.check(name..': Bag open removes icon',inbag==0);F.check(name..': Bag cancel restores icon',icon()==1);F.check(name..': palette intact after Bag',palsig()==before and before~='none');F.shot(name..'_bag_return')
end
F.run(function()
 assert(F.boot(100));hook(0);hook(43,0,30)
 local abil,monsz,sprsz=F.r16(V5),F.r16(V6),F.r16(V7)
 F.L(string.format('ability off=%d BattlePokemon=%d Sprite=%d',abil,monsz,sprsz))
 hook(13,mode,600)
 F.check('battle ready',action());F.check('no weather, no icon',icon()==0);F.shot('none')
 if mode==0 then
  -- Each move after the first is chosen with the previous weather's icon up, so the action phase
  -- must take that icon away. It is watched on every frame an animation plays, not at one moment.
  local moves={'rain','sun','hail','sandstorm'}
  for i,m in ipairs(moves) do
   F.check(m..' move: '..(i==1 and 'no icon before the first weather' or 'the '..moves[i-1]..' icon is up when the move is chosen'),icon()==(i==1 and 0 or 1))
   local w=move(i-1)
   F.L(string.format('%s move: %d frames to the next prompt, %d of them in an animation, icon up on %d (last at frame %s)',m,w.frames,w.anim,w.over,tostring(w.last)))
   F.check(m..' move: the action phase was watched',w.anim>0,'animation frames='..w.anim)
   F.check(m..' move: no icon over the action phase',w.over==0,w.over..' of '..w.anim..' animation frames, last at frame '..tostring(w.last))
   F.check(m..' next turn ready',w.prompt and action());F.check(m..' shows icon',icon()==1);F.shot(m)
   drawn(m,m)
  end
  F.check('sandstorm flag set by real move',F.r16(WEATHER)&(1<<5)~=0)
  viabag('sandstorm');viaparty('sandstorm')
  poke(1<<1,'heavy_rain',1,'heavy_rain');poke(1<<4,'harsh_sun',1,'intense_sun');poke(1<<9,'strong_winds',1,'strong_wind');poke(1<<8,'fog',1,'fog');poke(1<<7,'snow',1,'snow');poke(1<<2,'downpour',1,'rain')
  poke(0,'cleared',0)
  -- Cloud Nine on the foe suppresses weather effects, so GetWeather() reports none.
  local a=MONS+monsz*1+abil;local old=F.r16(a);F.w16(a,13);poke(1<<0,'cloud_nine_rain',0);F.w16(a,old)
  poke(1<<0,'rain_again',1,'rain')
  -- Sprite exhaustion: occupy every free slot, then ask for the icon again.
  local held={}
  assert(sprsz==0x44,'unexpected Sprite size')
  poke(0,'pre_exhaustion',0)
  for i=0,63 do local q=SPR+i*0x44+0x3e;local v=F.r8(q);if v&1==0 then F.w8(q,v|1);held[#held+1]=q end end
  F.w16(WEATHER,1<<3);F.idle(40)
  F.check('sprite exhaustion skips icon, no crash ('..#held..' slots held)',#held>0 and icon()==0 and not F.reportCrash('exhaust'))
  for _,q in ipairs(held) do F.w8(q,F.r8(q)&~1) end
  F.idle(40);F.check('icon appears once a sprite slot frees up',icon()==1);F.shot('after_exhaustion')
 else
  poke(1<<5,'doubles_sandstorm',1,'sandstorm');viabag('doubles_sandstorm');poke(1<<7,'doubles_snow',1,'snow');viabag('doubles_snow');poke(1<<0,'doubles_rain',1,'rain')
  tofight();tap('A',1,60);F.check('icon stays during move selection',icon()==1);F.shot('doubles_move_menu');tap('B',1,60)
 end
 tofight();F.w8(S.gBattleOutcome,1)
 for i=1,180 do if F.ow() then break end;tap('A',1,20) end
 F.check('battle exit reaches field',F.ow());F.check('no icon task after battle',icon()==0);assert(not F.reportCrash('exit'))
 hook(13,mode,600);F.check('second battle ready',action());F.check('second battle starts with no icon',icon()==0);F.shot('second_battle')
 F.finish()
end)
