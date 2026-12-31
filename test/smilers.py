# Night Smilers in a pretend world: flat ground, walls, a bunker, a clock, and friends on other PCs.
import lupa.lua54 as L, os, sys, tempfile
HERE=os.path.dirname(os.path.abspath(__file__))+'/'
BASE=sys.argv[1] if len(sys.argv)>1 else HERE+'../mods-src/NightSmilers/Scripts/'
KIT=HERE+'../kit/'
WORLD=r"""
os.getenv=function(n) return TMP..'/x' end
K=setmetatable({},{__index=function(_,k) return k end})
function rows() return table.concat(W.rowsOf(W.menu),' | ') end
function see(s) assert(rows():lower():find(s:lower(),1,true), 'missing '..s..' in: '..rows()) end
function look(on) W.menu.inView=on W.ctrl.bShowMouseCursor=on end
function told(s) for _,t in ipairs(W.notes) do if t:find(s,1,true) then return true end end return false end
function logged(s) for _,t in ipairs(W.log) do if t:find(s,1,true) then return true end end return false end
-- two loops of different speed
loops={} function LoopInGameThreadWithDelay(ms,fn) loops[#loops+1]={ms=ms,fn=fn,due=0} return #loops end
walls={} function wall(x0,y0,z0,x1,y1,z1) walls[#walls+1]={x0,y0,z0,x1,y1,z1} end
function W.run(s) local stop=W.now+s while W.now<stop-1e-9 do W.now=W.now+0.01 physics(0.01) for _,l in ipairs(loops) do if W.now>=l.due then l.due=W.now+l.ms/1000 l.fn() end end end end
-- bodies: gravity, and the boxes of the hidden places hold you
function boxesAt(x,y) local r={} for _,o in ipairs(W.all) do if o.alive and o.extent and o.profile=='BlockAll' and o.actor.alive then local a=o.actor.loc or {X=0,Y=0,Z=0}
  local c={X=o.rel.X+o.base.X,Y=o.rel.Y+o.base.Y,Z=o.rel.Z+o.base.Z} if math.abs(x-c.X)<o.extent.X and math.abs(y-c.Y)<o.extent.Y then r[#r+1]={lo=c.Z-o.extent.Z,hi=c.Z+o.extent.Z} end end end return r end
SURFACE=0
function physics(dt) for _,o in ipairs(W.all) do if o.class=='BP_SGKMasterCharacter_C' and o.alive and o.body then
  o.v=(o.v or 0)-980*(o.CharacterMovement.GravityScale or 1)*dt local z=o.loc.Z+o.v*dt local feet,old=z-90,o.loc.Z-90
  local floor=nil if old>=SURFACE-1 then floor=SURFACE end
  if old<SURFACE-100 then for _,b in ipairs(boxesAt(o.loc.X,o.loc.Y)) do if old>=b.hi-1 and (not floor or b.hi>floor) then floor=b.hi end end end
  if floor and feet<=floor then if o.v<-900 then o.Health=o.Health-40 o.hurtByFall=true end z=floor+90 o.v=0 end o.loc={X=o.loc.X,Y=o.loc.Y,Z=z} end end end
local base=W.init
function W.init()
  base(K)
  W.zone.BuildZone.GetScaledBoxExtent=function() return {X=700,Y=700,Z=300} end W.zone.loc={X=0,Y=0,Z=0}
  W.weather=W.obj('BP_MultiplayerDynamicWeatherManager_C',{['Current Time']=1200})
  W.manager=W.obj('BP_GlobalManager_C',{EmissionsCount=EMISSIONS or 15,TimeUntilEmmision=900})
  W.settings=W.obj('WorldSettings',{KillZ=-100000})
  W.obj('BP_CabinetWorld_C',{}) W.obj('BP_DeadBodyMil_C',{}) W.obj('BP_WordrobeWorld_C',{})
  W.world={IsValid=function() return true end} spawned={}
  function W.world:SpawnActor(class,at,rot) if REFUSE then return nil end local a=W.obj(class.name or 'Actor',{loc=at}) a.made=true a.parts={} spawned[#spawned+1]=a
    function a:AddComponentByClass(c,manual,t,def) assert(t.Rotation.W==1) local p=W.obj(c.name,{actor=self,rel=t.Translation,base=#self.parts>0 and self.base or {X=0,Y=0,Z=0}}) if #self.parts==0 then self.base=t.Translation p.rel={X=0,Y=0,Z=0} p.base=t.Translation end p.rot={Pitch=0,Yaw=0,Roll=0} self.parts[#self.parts+1]=p component(p) return p end
    function a:K2_DestroyActor() self.alive=false for _,p in ipairs(self.parts) do p.alive=false end end
    function a:SetActorHiddenInGame(h) self.hidden=h end function a:SetActorScale3D(s) self.scale=s.X end
    function a:K2_SetActorLocationAndRotation(l,r) self.loc=l self.rot=r end function a:K2_SetActorLocation(l) self.loc=l end
    return a end
  W.player.GetWorld=function() return W.world end W.player.K2_GetActorLocation=function() return W.pawn.loc end
  person(W.pawn) W.ctrl.PlayerCameraManager={IsValid=function() return true end,GetCameraLocation=function() return {X=W.pawn.loc.X,Y=W.pawn.loc.Y,Z=W.pawn.loc.Z+70} end,GetCameraRotation=function() return {Yaw=AIM or 0} end}
  W.ctrl.IsInputKeyDown=function(_,k) return k.KeyName==KEY end
  W.ctrl.PlayerState={IsValid=function() return true end,GetPlayerName=function() return W.str('Dominik') end}
end
function person(p) p.body=true p.Health=100 p.MaxHealth=100 p.CharacterMovement={IsValid=function() return true end,GravityScale=1,StopMovementImmediately=function() p.v=0 end}
  function p:K2_TeleportTo(l,r) self.loc={X=l.X,Y=l.Y,Z=l.Z} self.v=0 self.yaw=r.Yaw self.jumps=(self.jumps or 0)+1 return true end end
function component(p)
  function p:CreateMeshSection_LinearColor(i,v,t,n,uv,a,b,c,d,e,col,extra) if extra==nil then error('expected 12') end assert(#v==#uv and #v==#n and #t%3==0,'lists') for _,k in ipairs(t) do assert(k>=0 and k<#v,'corner') end for _,q in ipairs(uv) do assert(q.X>=0 and q.X<=1 and q.Y>=0 and q.Y<=1) end self.mesh=#v end
  function p:SetCollisionEnabled(v) self.collision=v end function p:SetMobility(v) self.fixed=v end
  function p:CreateDynamicMaterialInstance(i,m) assert(m.isMaterial) local d=W.obj('MID',{base=m,values={}}) function d:SetTextureParameterValue(n,t) assert(t.isPicture) self.values[n]=t end function d:SetVectorParameterValue(n,v) self.values[n]=v end function d:SetScalarParameterValue(n,v) self.values[n]=v end self.mat=d return d end
  function p:SetMaterial(i,m) self.mat=m end function p:K2_SetRelativeRotation(r) self.rot=r end function p:K2_SetRelativeLocationAndRotation(l,r) self.rel=l self.rot=r end
  function p:SetBoxExtent(e) self.extent=e end function p:SetCollisionProfileName(n) self.profile=n end
  function p:SetCapsuleSize() end function p:SetCollisionObjectType() end function p:SetCollisionResponseToAllChannels() end function p:SetCollisionResponseToChannel() end
  function p:SetMediaPlayer(m) self.media=m end function p:Start() self.started=true end function p:SetVolumeMultiplier(v) self.volume=v end
end
-- lines through the world: the ground, the walls, and the boxes underground
local function hitBox(a,b,x0,y0,z0,x1,y1,z1) local lo,hi=0,1 for _,k in ipairs({{a.X,b.X,x0,x1},{a.Y,b.Y,y0,y1},{a.Z,b.Z,z0,z1}}) do local s,e,m,n=table.unpack(k) local d=e-s if math.abs(d)<1e-9 then if s<m or s>n then return nil end else local t0,t1=(m-s)/d,(n-s)/d if t0>t1 then t0,t1=t1,t0 end lo=math.max(lo,t0) hi=math.min(hi,t1) end end if lo<=hi then return lo end end
traces=0
function trace(a,b) traces=traces+1 local best local function try(t) if t and t>=0 and (not best or t<best) then best=t end end
  if a.Z>=SURFACE and b.Z<SURFACE then try((a.Z-SURFACE)/(a.Z-b.Z)) end
  for _,w in ipairs(walls) do try(hitBox(a,b,table.unpack(w))) end
  if a.Z<SURFACE-100 then for _,o in ipairs(W.all) do if o.alive and o.extent then local c={X=o.rel.X+o.base.X,Y=o.rel.Y+o.base.Y,Z=o.rel.Z+o.base.Z} try(hitBox(a,b,c.X-o.extent.X,c.Y-o.extent.Y,c.Z-o.extent.Z,c.X+o.extent.X,c.Y+o.extent.Y,c.Z+o.extent.Z)) end end end
  return best end
hooks={} local reg=RegisterHook function RegisterHook(p,f) if p:find('KismetSystemLibrary') or p:find('GameplayStatics') then hooks[p:match(':(.+)$')]=f else reg(p,f) end end
local kismet={IsValid=function() return true end,IsServer=function() return W.host end}
function kismet:LineTraceSingle(ctx,a,b,ch,cx,ign,dbg,hit,self_) assert(type(ign)=='table') local t=trace(a,b) hit.bBlockingHit=t~=nil hit.Time=t or 1 hit.Component={get=function() return {GetOwner=function() return {GetFullName=function() return 'Landscape /Game/X.L_MainTerrain:P' end} end} end}
  if hooks.LineTraceSingle then hooks.LineTraceSingle({},{},box(a),box(b)) end return t~=nil end
function box(v) return {get=function() return v end} end
local gameplay={IsValid=function() return true end}
function gameplay:ApplyDamage(p,n) hits=(hits or 0)+1 if hooks.ApplyDamage then hooks.ApplyDamage({},{get=function() return p end},{get=function() return n end}) end if not DEAF then p.Health=p.Health-n end end
local picture={isPicture=true,IsValid=function() return not NOPIC end}
local stat=StaticFindObject
function StaticFindObject(p)
  if p:find('Default__KismetSystemLibrary') then return kismet elseif p:find('Default__GameplayStatics') then return gameplay end
  if p:find('KismetRenderingLibrary') then return {IsValid=function() return true end,ImportFileAsTexture2D=function(_,w,f) f=f:gsub('\\','/') assert(io.open(f,'rb'),'no file '..f) loadedPicture=f return picture end} end
  if p:find('Default__WidgetComponent') then local m={isMaterial=true,IsValid=function() return not NOMAT end} return {IsValid=function() return true end,OpaqueMaterial=m,MaskedMaterial={isMaterial=true,holes=true,IsValid=m.IsValid}} end
  if p:find('ProceduralMesh') or p:find('Engine.Actor$') or p:find('CapsuleComponent') or p:find('BoxComponent') or p:find('MediaAssets') or p:find('DamageType') then if NOMEDIA and p:find('MediaAssets') then return nil end return {name=p:match('%.(%w+)$'),IsValid=function() return true end} end
  if p:find('^/Engine/') then return nil end
  return stat(p) end
local make=StaticConstructObject opened={}
function StaticConstructObject(c,outer,...) if c.name=='MediaPlayer' then local m=W.obj('MediaPlayer',{}) function m:OpenFile(f) f=f:gsub('\\','/') assert(io.open(f,'rb'),'no file '..f) opened[#opened+1]=f:match('([^/]+)%.mp3$') return true end return m end return make(c,outer,...) end
-- what the game's classes keep
local cls=W.class
function W.class(n) local c=cls(n) c.name=c.name or n c.GetSuperStruct=function() return nil end if n=='BP_SGKMasterCharacter_C' then c.ForEachProperty=function(_,f) for _,x in ipairs(NOHEALTH and {'Speed'} or {'MaxHealth','Speed','Health'}) do f({GetFName=function() return W.str(x) end}) end end elseif not c.ForEachProperty then c.ForEachProperty=function() end end return c end
function at(x,y,z) W.pawn.loc={X=x*100,Y=y*100,Z=z or 90} W.pawn.v=0 end
function hour(h) W.weather['Current Time']=h*100 end
"""
def pc(host=True, pre="", names=('Dominik',)):
    lua=L.LuaRuntime(unpack_returned_tuples=True); lua.globals().TMP=tempfile.mkdtemp()
    lua.execute("package.path='%s?.lua;%s?.lua;%s?.lua'; W=require('world')"%(BASE,KIT,HERE)); lua.execute(WORLD); lua.execute(pre)
    lua.execute("W.host=%s W.init()"%('true' if host else 'false')); lua.execute("require('main') Host=require('host') View=require('view') Body=require('body') Under=require('under') math.randomseed(7)"); return lua
def test(name, script, pre="", errors=False):
    lua=pc(pre=pre)
    try:
        lua.execute(script)
        if not errors: lua.execute("for _,t in ipairs(W.log) do assert(not t:find('error'),t) end")
    except Exception as e:
        print('FAIL',name,'\n  ',str(e)[:700]); [print('    ',t) for t in list(lua.eval('W.log').values())[-12:]]; print('   notes',list(lua.eval('W.notes').values())[-8:]); raise SystemExit(1)
    print('ok  ',name)
OUT="at(300,0) "
NEAR="local function closest() local b for _,m in ipairs(Host.mobs()) do local d=math.sqrt((m.x-W.pawn.loc.X)^2+(m.y-W.pawn.loc.Y)^2)/100 if not b or d<b then b=d end end return b or 1e9 end "

test('by day nobody is out', OUT+"hour(12) W.run(60) assert(#Host.mobs()==0)")
test('at night they come, all around you and not too close', OUT+NEAR+"hour(20) W.run(6) assert(#Host.mobs()>0) assert(closest()>30,closest()) W.run(20) assert(#Host.mobs()==8,#Host.mobs()) assert(told('smiling')==false) ")
test('they are drawn, with different clothes, faces and heights', OUT+"hour(20) W.run(40) local looks,n={},0 for _,m in ipairs(Host.mobs()) do if not looks[m.look] then looks[m.look]=true n=n+1 end end assert(n>=4,n) local d=0 for _,a in ipairs(spawned) do if #a.parts>5 and a.parts[2].mesh and not a.hidden and a.alive then d=d+1 assert(a.scale and a.scale>0.9 and a.scale<1.1) for _,p in ipairs(a.parts) do if p.mesh then assert(p.mat and p.mat.values.SlateUI and p.mat.values.TintColorAndOpacity) end end end end assert(d>=6,d) assert(logged('the first figure is built'))")
test('new save: two weak ones, late save: eight tough ones', "at(300,0) hour(20) W.run(40) assert(#Host.mobs()==2,#Host.mobs()) assert(Host.mobs()[1].health==60) W.manager.EmissionsCount=8 W.run(40) assert(#Host.mobs()==5,#Host.mobs())", pre="EMISSIONS=0")
test('they walk slowly towards you', OUT+NEAR+"hour(20) W.run(3) local m=Host.mobs()[1] m.x,m.y=34000,0 local d0=40 W.run(10) local d=math.sqrt((m.x-30000)^2+m.y^2)/100 assert(d<d0-9 and d>d0-15,d)")
test('close up: it changes, sprints and hits', OUT+"hour(20) W.run(3) local m=Host.mobs()[1] m.x,m.y=30650,0 W.run(0.3) assert(m.state=='t') W.run(3) assert(m.form=='b') assert(W.pawn.Health<100,W.pawn.Health) assert(logged('their hits work'))")
test('the game ignores the damage: health goes down anyway', OUT+"DEAF=true hour(20) W.run(3) local m=Host.mobs()[1] m.x,m.y=30650,0 W.run(10) assert(W.pawn.Health<70,W.pawn.Health) assert(logged('ignored the hits'))")
test('health not found: no errors', OUT+"hour(20) W.run(3) local m=Host.mobs()[1] m.x,m.y=30650,0 W.run(10) assert(logged(\"couldn't find where\"))", pre="NOHEALTH=true")
test('in the bunker you are safe', "at(3,0) hour(20) lastly=0 W.run(5) at(12,0) W.run(6) at(3,0) for _=1,60 do W.run(2) for _,m in ipairs(Host.mobs()) do assert(math.abs(m.x)>1290 or math.abs(m.y)>1290,'inside: '..m.x..','..m.y) end end assert(W.pawn.Health==100)")
test('running inside ends the chase', "at(20,0) hour(20) W.run(8) local m=Host.mobs()[1] m.x,m.y=2700,0 W.run(1.6) assert(m.form=='b',m.form..m.state) at(3,0) W.run(2) assert(m.form=='s') W.pawn.Health=100 W.run(30) assert(W.pawn.Health==100) for _,o in ipairs(Host.mobs()) do assert(math.abs(o.x)>1290 or math.abs(o.y)>1290) end")
test('sunrise: they leave', OUT+"hour(20) W.run(30) assert(#Host.mobs()==8) hour(6.1) W.run(2) assert(told('leaving')) for _,m in ipairs(Host.mobs()) do assert((m.state=='l' or m.state=='g') and m.form=='s',m.state..m.form) end W.run(40) assert(#Host.mobs()==0,#Host.mobs()) hour(20) W.run(3) assert(told('getting dark'))")
test('walls: they go around', OUT+"wall(31500,-600,0,31600,600,300) hour(20) W.run(3) local m=Host.mobs()[1] m.x,m.y=33000,0 W.run(40) local d=math.sqrt((m.x-30000)^2+m.y^2)/100 assert(d<12 or m.form=='b',d) for _,o in ipairs(Host.mobs()) do assert(not(o.x>31500 and o.x<31600 and math.abs(o.y)<600)) end")
SHOOT="local function shoot(m) KEY='LeftMouseButton' W.run(0.07) local e={X=W.pawn.loc.X,Y=W.pawn.loc.Y,Z=W.pawn.loc.Z+70} local dx,dy,dz=m.x-e.X,m.y-e.Y,m.z+(HEAD or 110)-e.Z local l=math.sqrt(dx*dx+dy*dy+dz*dz) hooks.LineTraceSingle({},{},box(e),box({X=e.X+dx/l*9000,Y=e.Y+dy/l*9000,Z=e.Z+dz/l*9000})) W.run(0.07) KEY=nil W.run(0.2) end "
test('shots by the line of the bullet: it gets angry, then dies', OUT+SHOOT+"hour(20) W.run(12) local m=Host.mobs()[1] m.x,m.y=32000,0 W.run(1) local h=m.health shoot(m) assert(m.health==h-34,m.health) assert(m.state=='t') for _=1,12 do shoot(m) end assert(m.state=='d' or m.health<=0,m.health) W.run(7) for _,o in ipairs(Host.mobs()) do assert(o~=m) end")
test('head shots hurt more', OUT+SHOOT+"HEAD=175 hour(20) W.run(12) local m=Host.mobs()[1] m.x,m.y=32000,0 W.run(1) local h=m.health shoot(m) assert(m.health==h-80,m.health)")
test('no shots through walls', OUT+SHOOT+"wall(31000,-900,0,31100,900,400) hour(20) W.run(12) local m=Host.mobs()[1] m.x,m.y=32000,0 W.run(0.5) local h=m.health shoot(m) assert(m.health==h)")
test('aiming lines of the game are not shots', OUT+"hour(20) W.run(12) local m=Host.mobs()[1] m.x,m.y=32000,0 W.run(1) local e={X=30000,Y=0,Z=160} for _=1,20 do hooks.LineTraceSingle({},{},box(e),box({X=39000,Y=0,Z=20})) W.run(0.1) end local h=m.health KEY='LeftMouseButton' for _=1,20 do hooks.LineTraceSingle({},{},box(e),box({X=39000,Y=0,Z=20})) W.run(0.1) end assert(m.health==h)")
test("shots by the game's own damage", OUT+"hour(20) W.run(12) local m=Host.mobs()[1] m.x,m.y=32000,0 W.run(1) local a for _,s in ipairs(spawned) do if s.alive and #s.parts>5 and not s.hidden and s.loc and math.abs(s.loc.X-m.x)<150 and math.abs(s.loc.Y-m.y)<150 then a=s end end local h=m.health hooks.ApplyPointDamage({},{get=function() return a end},{get=function() return 20 end}) W.run(0.2) assert(m.health==h-20,m.health)")
test('knife or fists work up close', OUT+"hour(20) W.run(3) local m=Host.mobs()[1] AIM=0 for _=1,40 do if m.state=='d' then break end W.pawn.Health=100 m.x,m.y,m.z=30150,0,0 KEY='LeftMouseButton' W.run(0.4) KEY=nil W.run(0.4) end assert(m.state=='d',m.health)")
test('they talk to you, one after the other, and scream', OUT+"hour(20) W.run(3) for i,m in ipairs(Host.mobs()) do m.x,m.y=32000+i*100,0 m.talkAt=0 end W.run(14) local words=0 for _,t in ipairs(W.notes) do if t:sub(1,1)=='\"' then words=words+1 end end assert(words>=1 and words<=4,words) assert(#opened>=1) local m=Host.mobs()[1] m.x,m.y=30600,0 m.state='w' W.run(2) local s=false for _,f in ipairs(opened) do if f:find('scream') then s=true end end assert(s,table.concat(opened,','))")
test('no media player: text only', OUT+"hour(20) W.run(3) for i,m in ipairs(Host.mobs()) do m.x,m.y=32000,0 m.talkAt=0 end W.run(8) assert(logged('no voices')) local w for _,t in ipairs(W.notes) do if t:sub(1,1)=='\"' then w=true end end assert(w)", pre="NOMEDIA=true")
test('nothing can be drawn: says why, no errors', OUT+"hour(20) W.run(20) look(true) W.run(1) W.click(W.menu,'Night Smilers') W.run(1) see(\"Can't draw them: the material is missing\") for _,m in ipairs(Host.mobs()) do m.x,m.y=30300,0 end W.run(10) assert(W.pawn.Health==100)", pre="NOMAT=true")
test('the page: switches and the test button', "at(20,0) hour(12) W.run(3) look(true) W.run(1) W.click(W.menu,'Night Smilers') W.run(1) see(\"It's 12:00. They come at night\") see('CREATURES: ON') W.click(W.menu,'How many') W.run(0.5) see('HOW MANY: MANY') W.click(W.menu,'Light') W.run(0.5) see('LIGHT: BRIGHT') W.click(W.menu,'Test: put one here') W.run(1) see('m away') assert(#Host.mobs()==1) W.click(W.menu,'Creatures: on') W.run(0.5) see('CREATURES: OFF')")
test('switched off at night: they go', OUT+"hour(20) W.run(20) assert(#Host.mobs()>4) Host.on=false W.run(5) assert(#Host.mobs()==0)")
test('ten minutes at night: no pile of figures, not too many lines', OUT+"hour(20) W.run(20) traces=0 for i=1,30 do at(300+i*20,i*15) W.run(10) end assert(traces/300<700,traces/300) local alive=0 for _,a in ipairs(spawned) do if a.alive and #a.parts>5 and a.parts[2].mesh then alive=alive+1 end end assert(alive<=34,alive)")

# --- the trees
TREE="at(150,0) hour(12) W.run(25) local t=Host.trees_() assert(#t>=2 and #t<=3,#t) for i=1,#t do at((t[i].front.x)/100,(t[i].front.y)/100) W.run(1.5) end "
test('two or three trees per map, far apart, none near the bunker', TREE+"for i,a in ipairs(t) do assert(math.abs(a.x)>1300 or math.abs(a.y)>1300) for j,b in ipairs(t) do if i<j then assert(math.sqrt((a.x-b.x)^2+(a.y-b.y)^2)>7000) end end assert(a.room and a.floor<-4000) end W.run(60) assert(#Host.trees_()==#t)")
test('into the hollow: a gentle fall, loot, and out through the hole', TREE+"""require('config').GUEST={0,0}
  local a=t[1] local R=require('rooms')[a.room] at(a.front.x/100,a.front.y/100) W.run(2) assert(told('goes down a long way')) at(a.x/100,a.y/100) W.run(0.6)
  assert(W.pawn.loc.Z<-2500,'not in: '..W.pawn.loc.Z) assert(W.pawn.CharacterMovement.GravityScale==0.3) W.run(5)
  assert(math.abs(W.pawn.loc.Z-(a.floor+90))<3,'on the floor? '..W.pawn.loc.Z-a.floor) assert(W.pawn.Health==100 and not W.pawn.hurtByFall) assert(W.pawn.CharacterMovement.GravityScale==1)
  assert(a.loot and #a.loot>=1,'no loot') assert(logged('loot under tree')) W.run(20) assert(W.pawn.Health==100)
  W.pawn.loc={X=a.x+R.hole[1],Y=a.y+R.hole[2],Z=a.floor+95} W.run(4) assert(W.pawn.loc.Z>80 and W.pawn.loc.Z<300,'out? '..W.pawn.loc.Z) assert(W.pawn.Health==100) assert(W.pawn.CharacterMovement.GravityScale==1)
  local d=math.sqrt((W.pawn.loc.X-a.x)^2+(W.pawn.loc.Y-a.y)^2) assert(d>2000,'same place '..d)""")
test('every place has a floor and a way out', TREE+"""require('config').GUEST={0,0}
  for name,R in pairs(require('rooms')) do local a=t[1] a.room=name a.loot=nil a.visited=true Host.treeVersion=Host.treeVersion+1 W.run(1) at(a.front.x/100,a.front.y/100) W.run(8) at(a.x/100,a.y/100) W.run(6)
  assert(math.abs(W.pawn.loc.Z-(a.floor+90))<3,name..' '..W.pawn.loc.Z-a.floor) for _,l in ipairs(R.loot) do local d for _,b in ipairs(boxesAt(a.x+l[1],a.y+l[2])) do if math.abs(b.hi-(a.floor+l[3]))<2 then d=true end end assert(d,name..': loot in the air') end
  W.pawn.loc={X=a.x+R.hole[1],Y=a.y+R.hole[2],Z=a.floor+95} W.run(9) assert(W.pawn.loc.Z>80,name..' no way out '..W.pawn.loc.Z) end""")
test('a guest waits down there late in the game', TREE+"""local C=require('config') C.GUEST={1,1} local a=t[2] at(a.x/100,a.y/100) W.run(6) local g for _,m in ipairs(Host.mobs()) do if m.home then g=m end end assert(g and g.form=='s') local x=g.x W.run(3) assert(g.x==x)
  local dx,dy=a.x-g.x,a.y-g.y local l=math.sqrt(dx*dx+dy*dy) W.pawn.loc={X=g.x+dx/l*150,Y=g.y+dy/l*60,Z=a.floor+90} W.run(3) assert(g.form=='b',a.room..g.form..g.state..W.pawn.loc.Z-a.floor) assert(math.abs(g.z-a.floor)<5,g.z-a.floor) assert(W.pawn.Health<100)""")
test('creatures above do not hunt you below', TREE+"local C=require('config') C.GUEST={0,0} hour(20) local a=t[1] at(a.x/100,a.y/100) W.run(6) W.run(40) assert(W.pawn.Health==100) for _,m in ipairs(Host.mobs()) do assert(m.form=='s' and m.z>-10) end")
test('good loot is rare', TREE+"local C=require('config') local good=0 for i=1,400 do local a=t[1] a.loot=nil Under.enter(Host.people()[1],a) for _,l in ipairs(a.loot) do if l.class=='BP_DeadBodyMil_C' then good=good+1 end l.alive=false end end assert(good>40 and good<130,good)")
test('the floor does not hold: back up, and the trees only move you', TREE+"require('config').GUEST={0,0} local a=t[1] at(a.x/100,a.y/100) W.run(0.5) for _,o in ipairs(W.all) do if o.profile then o.profile='x' end end W.run(9) assert(W.pawn.loc.Z>0,W.pawn.loc.Z) assert(logged(\"didn't hold\")) assert(W.pawn.Health==100) at(a.x/100,a.y/100) W.run(1) assert(W.pawn.loc.Z>0) local d=math.sqrt((W.pawn.loc.X-a.x)^2+(W.pawn.loc.Y-a.y)^2) assert(d>1500,d)")
test('the bomb falls while you are below: you are put outside first', TREE+"require('config').GUEST={0,0} local a=t[1] at(a.x/100,a.y/100) W.run(6) assert(W.pawn.loc.Z<-1000) W.manager.EmissionsCount=16 W.run(3) assert(W.pawn.loc.Z>0,W.pawn.loc.Z) W.run(20) assert(#Host.trees_()>=2)")
test('leaving the game below: you start next to the tree', TREE+"require('config').GUEST={0,0} local a=t[1] at(a.x/100,a.y/100) W.run(6) local z=W.pawn.loc.Z W.player.alive=false W.run(5) W.player.alive=true W.pawn.v=0 for _,s in ipairs(spawned) do s:K2_DestroyActor() end W.pawn.body=false W.run(4) W.pawn.body=true W.run(3) assert(W.pawn.loc.Z>0,W.pawn.loc.Z) assert(logged('you start next to it'))")
test('trees switched off are gone', TREE+"look(true) W.run(1) W.click(W.menu,'Night Smilers') W.run(1) W.click(W.menu,'Faraway trees: on') W.run(3) assert(#Host.trees_()==0)")
test('leaving the game and coming back', OUT+"hour(20) W.run(20) W.player.alive=false W.menu.alive=false for _,s in ipairs(spawned) do s:K2_DestroyActor() end W.run(5) W.player.alive=true W.menu=W.pauseMenu({{'RESUME','r'},{'SETTINGS','s'},{'QUIT','q'}}) W.run(25) assert(#Host.mobs()==8,#Host.mobs())")

# --- a host and a friend on another PC
def party(name, script, modless=False, hostpre="", guestpre=""):
    h=pc(True,hostpre); net=[]
    h.globals().out=lambda t: net.append(('guest',t))
    h.execute("""fc=W.obj('BP_SGKController_C',{IsLocalController=function() return false end,PlayerState={IsValid=function() return true end,GetPlayerName=function() return W.str('Mike') end}}) function fc:ClientMessage(t) assert(#t<1400,'long '..#t) out(t) end
      fp=W.obj('BP_SGKMasterCharacter_C',{loc={X=30000,Y=0,Z=90}}) person(fp) fb=W.obj('BP_PlayerInventory_C',{owner=fc,SGKCharacter=fp}) function fb:ClientCreateNotification(t) out('note:'..t.Message_2_7839810D4B82BA098B267494175BD032) end at(3,0)""")
    g=None
    if not modless:
        g=pc(False,guestpre); g.globals().out=lambda t: net.append(('host',t)); g.execute("function W.ctrl:ServerExecRPC(t) assert(not t:find('[^%w _@,%-+%.]'),t) assert(#t<400) out(t) end W.pawn.body=false")
    def run(seconds):
        for n in range(int(round(seconds*10))):
            h.execute("W.run(0.1)")
            if g:
                x,y,z=h.eval("fp.loc.X"),h.eval("fp.loc.Y"),h.eval("fp.loc.Z"); g.execute(f"W.pawn.loc={{X={x},Y={y},Z={z}}} W.run(0.1)")
            for to,t in net[:]:
                net.remove((to,t))
                if to=='host': h.globals().T=t; h.execute("W.net.server({get=function() return fc end},{get=function() return W.str(T) end})")
                elif g and t.startswith('note:'): g.globals().T=t[5:]; g.execute("W.notes[#W.notes+1]=T")
                elif g: g.globals().T=t; g.execute("W.net.client({get=function() return W.ctrl end},{get=function() return W.str(T) end})")
    try:
        script(h,g,run)
        for l in (h,g):
            if l: l.execute("for _,t in ipairs(W.log) do assert(not t:find('error'),t) end")
    except Exception as e:
        print('FAIL',name,'\n  ',str(e)[:700])
        for l in (h,g):
            if l: print('  ---'); [print('    ',t) for t in list(l.eval('W.log').values())[-10:]]
        raise SystemExit(1)
    print('ok  ',name)
def sees(h,g,run):
    h.execute("hour(20)"); run(25); h.execute("assert(#Host.mobs()>0) for _,m in ipairs(Host.mobs()) do assert(math.sqrt((m.x-30000)^2+m.y^2)/100<210) end")
    n=h.eval("#Host.mobs()"); assert g.eval("View.count()")==min(n,12), (n,g.eval("View.count()")); g.execute("look(true)"); run(1); g.execute("W.click(W.menu,'Night Smilers')"); run(1); g.execute("see('of them are out there') see('The host decides') assert(not rows():find('CREATURES'))")
party('a friend sees the same ones',sees)
def shoots(h,g,run):
    h.execute("hour(20)"); run(15); h.execute("m=Host.mobs()[1] m.x,m.y=32000,0"); run(1); before=h.eval("m.health")
    g.execute("KEY='LeftMouseButton'"); run(.2); g.execute("local e={X=30000,Y=0,Z=160} hooks.LineTraceSingle({},{},box(e),box({X=39000,Y=0,Z=-60}))"); run(.6); h.execute(f"assert(m.health=={before}-34,m.health)")
party("a friend's shots count",shoots)
def hurts(h,g,run): h.execute("hour(20)"); run(12); h.execute("m=Host.mobs()[1] m.x,m.y=30600,0"); run(5); h.execute("assert(fp.Health<100,fp.Health) assert(W.pawn.Health==100)")
party('they hunt the friend outside, not the host in the bunker',hurts)
def nomod(h,g,run): h.execute("hour(20)"); run(12); h.execute("for _,m in ipairs(Host.mobs()) do m.x,m.y=30600,0 end"); run(8); h.execute("assert(fp.Health==100)")
party('a friend without the mod is left alone',nomod,modless=True)
def falls(h,g,run):
    h.execute("require('config').GUEST={0,0}")
    h.execute("hour(12) fp.loc={X=15000,Y=0,Z=90}"); run(30); h.execute("t=Host.trees_() assert(#t>=2) a=t[1] fp.loc={X=a.front.x,Y=a.front.y,Z=90} at(a.front.x/100+2,a.front.y/100)"); run(4); assert '1' in g.eval("View.ready()"), g.eval("View.ready()")
    h.execute("fp.loc={X=a.x,Y=a.y,Z=90}"); run(.8); h.execute("assert(fp.loc.Z<-2500,fp.loc.Z)"); run(.3); g.execute("assert(W.pawn.CharacterMovement.GravityScale==0.3)"); run(6); h.execute("assert(math.abs(fp.loc.Z-a.floor-90)<3,fp.loc.Z-a.floor) assert(fp.Health==100)"); g.execute("assert(W.pawn.CharacterMovement.GravityScale==1)")
    h.execute("R=require('rooms')[a.room] fp.loc={X=a.x+R.hole[1],Y=a.y+R.hole[2],Z=a.floor+95}"); run(4); h.execute("assert(fp.loc.Z>80,fp.loc.Z)")
party('a friend falls down a tree and comes out again',falls)
def notyet(h,g,run): h.execute("hour(12) fp.loc={X=15000,Y=0,Z=90}"); run(30); h.execute("a=Host.trees_()[1] fp.loc={X=a.x,Y=a.y,Z=90} at(a.front.x/100+2,a.front.y/100)"); run(4); h.execute("assert(fp.loc.Z>0,fp.loc.Z)"); g.execute("assert(told('You need the Night Smilers mod'))")
party('nobody falls into a place his PC could not build',notyet,guestpre="NOMAT=true")
def junk(h,g,run):
    run(3)
    for t in ("NightSmilers1 hurt 1 99999","NightSmilers1 hurt x y","NightSmilers1 hello","NightSmilers1 hello 5 ,,, 1","NightSmilers1 fall 1","NightSmilers1 mobs 1"): h.globals().T=t; h.execute("W.net.server({get=function() return fc end},{get=function() return W.str(T) end})")
    for t in ("NightSmilers1 mobs 1,2,3;x,y","NightSmilers1 mobs 1,1,1;5,beast+tree,1,s,w,1,2,3,4,5","NightSmilers1 mobs 1,1,1;5,os+io,1,s,w,1,2,3,4,5","NightSmilers1 trees 4;1,2,3,4,5,nowhere,7","NightSmilers1 trees","NightSmilers1 mobs "): g.globals().T=t; g.execute("W.net.client({get=function() return W.ctrl end},{get=function() return W.str(T) end})"); run(.3)
    run(3)
party('strange messages change nothing',junk)
