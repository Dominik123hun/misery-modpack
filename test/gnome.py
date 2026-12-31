# Gnome Sorter on a pretend PC, and on two that only talk through the game's own messages.
import lupa.lua54 as L, os, random, tempfile, sys
HERE=os.path.dirname(os.path.abspath(__file__))+'/'
BASE=sys.argv[1] if len(sys.argv)>1 else HERE+'../mods-src/GnomeSorter/Scripts/'
mk=tempfile.mkdtemp
def new(setup, cfg="", pre=""):
    lua=L.LuaRuntime(unpack_returned_tuples=True); lua.globals().TMP=mk()
    lua.execute("package.path='%s?.lua;%s?.lua;%s?.lua'; os.getenv=function() return TMP..'/x' end; W=require('world')"%(BASE,HERE+'../kit/',HERE))
    lua.execute("shared={} ModRef={GetSharedVariable=function(_,k) return shared[k] end,SetSharedVariable=function(_,k,v) shared[k]=v end}"); lua.execute("""W.catalog={Ammo_9mm={'9mm rounds',60},Food_Bread={'Bread',1},Food_Can={'Canned meat',5},Drink_Vodka={'Vodka',1},Resource_Wood={'Wood',20},Resource_Nails={'Nails',50},Weapon_Rifle={'Rifle',1},Consumable_Bandage={'Bandage',5},Resource_Gnome={'Gnome',1},Resource_Watch={'Gold watch',1,'Can be sold to the trader.'},Resource_Ring={'Ring',1,'',50,0},Holdable_Axe={'Axe',1},Equipment_Coat={'Coat',1},Artifact_Orb={'Orb',1}}
    W.size={Weapon_Rifle={4,1},Holdable_Axe={1,2},Equipment_Coat={2,2}}
    C=require('config'); K=require('game').K"""); lua.execute(cfg); lua.execute(pre)
    lua.execute("""W.init(K)
    fridge=W.box('Fridge','BP_Fridge_C',4,4,300); mil=W.box('Military Box','BP_MilitaryBox_C',5,6,600); ward=W.box('Wardrobe','BP_Wardrobe_C',5,6,700)
    cup=W.box('Cupboard','BP_Cupboard_C',3,6,400); cab=W.box('Cabinet','BP_Cabinet_C',3,6,800)
    function total() local t={} for _,o in ipairs(W.all) do if o.slots then for w in W.items(o):gmatch('%S+') do local id,n=w:match('(.-):(%d+)'); t[id]=(t[id] or 0)+n end end end local r={} for k,v in pairs(t) do r[#r+1]=k..'='..v end table.sort(r) return table.concat(r,' ') end
    function has(inv,s) return W.items(inv):find(s,1,true)~=nil end
    function rows() return table.concat(W.rowsOf(W.menu),' | ') end
    function see(s) assert(rows():lower():find(s:lower(),1,true), 'missing '..s..' in: '..rows()) end
    function press(l) W.click(W.menu,l) W.run(0.4) end
    """); lua.execute(setup); lua.execute("before=total(); require('main')"); return lua
def test(name, setup, after, cfg="", loss=True, show=False, pre=""):
    lua=new(setup,cfg,pre)
    try:
        lua.execute(after)
        if loss: lua.execute("assert(before==total(), 'ITEMS LOST: '..before..' / '..total())")
        lua.execute("for _,l in ipairs(W.log) do assert(not l:find('error:') or ALLOW, l) end")
    except Exception as e:
        print("FAIL",name,"\n  ",e); [print("   ",l) for l in lua.eval("W.log").values()]; print("   notes",list(lua.eval("W.notes").values())); print("   menu", lua.eval("rows()")); raise SystemExit(1)
    print("ok  ",name)
    if show: [print("     ",l) for l in lua.eval("W.log").values()]; print("      menu:",lua.eval("rows()"))
GN="gen=W.obj('BP_GnomeGenerator_C',{loc={X=500,Y=0,Z=0}})\n"
MIX="W.put(cup,'Food_Bread',1,0) W.put(cup,'Ammo_9mm',20,1) W.put(cup,'Drink_Vodka',1,2) W.put(cup,'Consumable_Bandage',3,3) W.put(cup,'Quest_Thing',1,4) W.put(cup,'Equipment_Coat',1,6)\n"
SORTED="assert(has(fridge,'Bread') and has(fridge,'Vodka'), 'fridge '..W.items(fridge)); assert(has(mil,'Ammo')); assert(has(ward,'Coat')); assert(has(cup,'Quest'));"
test("sorts by itself",GN+MIX,"W.run(14) assert(W.moves==0) W.run(40) "+SORTED)
test("no pointless moves for 10 minutes",GN+MIX,"W.run(60) local m=W.moves W.run(600) assert(W.moves==m)")
test("wheel with an unknown name: still sorts, and says so","gen=W.obj('BP_HamsterThing_C',{loc={X=500,Y=0,Z=0}})\n"+MIX,"W.run(60) "+SORTED+" W.esc() press('Gnome') see('Gnome: not seen, sorting works anyway')")
test("huge map doesn't hold him up",GN+MIX+"for i=1,30000 do W.all[#W.all+1]=setmetatable({loc={X=1e6,Y=0,Z=0},class='Rock',alive=true},{__index=gen}) end","W.run(30) "+SORTED)
test("all containers mixed: he picks jobs himself","fridge.actor.alive=false mil.actor.alive=false ward.actor.alive=false fridge.alive=false mil.alive=false ward.alive=false\nbox3=W.box('Buffet','BP_Buffet_C',4,4,500)\nfor _,b in ipairs({cup,cab,box3}) do W.put(b,'Food_Bread',1,0) W.put(b,'Ammo_9mm',5,1) W.put(b,'Consumable_Bandage',2,2) W.put(b,'Resource_Nails',4,3) end before=total()","W.run(120) assert(W.moves>0) for _,id in ipairs({'Food_Bread','Ammo_9mm','Consumable_Bandage'}) do local n=0 for _,b in ipairs({cup,cab,box3}) do if has(b,id) then n=n+1 end end assert(n==1, id..' in '..n) end local m=W.moves W.run(300) assert(W.moves==m)")
test("Gnome sits right below Settings",GN+MIX,"W.run(5) W.esc() assert(rows()=='RESUME | SETTINGS | GNOME | SAVE | QUIT', rows()) for _,r in ipairs(W.menu.list.kids) do if r.class=='BP_MenuButton_C' then assert(r.Slot.Padding.Bottom==8,'spacing lost') end end",show=True)
test("the real menu from the screenshot",GN+MIX,"W.run(5) W.esc() assert(rows()=='RESUME | SAVE GAME | QUICK SAVE | SETTINGS | GNOME', rows()) assert(#W.menu.outer.kids==4 and W.menu.plate.minH==200) press('Gnome') see('SORTING: ON') W.run(4) press('Containers') press('Fridge') press('Back') press('Back') press('Back') assert(rows()=='RESUME | SAVE GAME | QUICK SAVE | SETTINGS | GNOME', rows())",pre="W.realMenu=true W.menuRows={{'RESUME','a'},{'SAVE GAME','b'},{'QUICK SAVE','c'},{'SETTINGS','d'}}",show=True)
test("long labels get smaller letters",GN,"W.run(20) W.esc() press('Gnome') W.run(4) press('Containers') local n=0 for _,k in ipairs(W.menu.list.kids) do if k.class=='VerticalBox' then for _,b in ipairs(k.kids) do if b.Text and #b.Text.text>15 then n=n+1 assert(b.Text.Font.Size<30, b.Text.text) assert(W.click and W.menu.list.kids[2].Text.Font.Size==30,'original changed') end end end end assert(n>0)")
test("same with boxed rows",GN+MIX,"W.run(5) W.esc() assert(rows()=='RESUME | SETTINGS | GNOME | SAVE | QUIT', rows()) assert(W.menu.list.kids[4].class=='SizeBox' and W.menu.list.kids[4].HeightOverride==60)",pre="W.wrapRows=true")
test("other language: found by its internal name",GN,"W.run(5) W.esc() assert(rows()=='Folytat | Beállít | Gnome | Kilép', rows())",pre="W.menuRows={{'Folytat','a'},{'Beállít','BP_MenuButton_Settings'},{'Kilép','c'}}")
test("no Settings row: sits below the last one",GN,"W.run(5) W.esc() assert(rows()=='A | B | C | GNOME', rows())",pre="W.menuRows={{'A','a'},{'B','b'},{'C','c'}}")
test("menu opens, shows status, closes with Back",GN+MIX,"W.run(60) W.esc() press('Gnome') see('GNOME') see('5 containers. Gnome: seen') see('Version '..require('version')) see('SORTING: ON') see('CONTAINERS') assert(not rows():find('RESUME')) press('Back') assert(rows()=='RESUME | SETTINGS | GNOME | SAVE | QUIT', rows())")
test("closing with Escape and opening again",GN+MIX,"W.run(20) W.esc() press('Gnome') W.esc() W.run(3) W.esc() assert(rows()=='RESUME | SETTINGS | GNOME | SAVE | QUIT', rows()) press('Gnome') see('SORTING')")
test("a brand-new Escape menu gets the button too",GN,"W.run(5) W.esc() W.esc() W.menu.alive=false W.menu=W.pauseMenu({{'RESUME','r'},{'SETTINGS','s'},{'QUIT','q'}}) W.esc() W.run(2) assert(rows()=='RESUME | SETTINGS | GNOME | QUIT', rows())")
test("turn sorting off and on",GN+MIX,"W.run(16) W.esc() press('Gnome') press('Sorting: on') see('SORTING: OFF') see(\"taking a break\") local m=W.moves W.esc() W.run(60) assert(W.moves==m) W.esc() press('Gnome') press('Sorting: off') see('SORTING: ON') W.esc() W.run(60) "+SORTED)
test("choose what goes in a container",GN+"W.put(cup,'Food_Bread',1,0)","W.run(5) W.esc() press('Gnome') W.run(3) press('Containers') see('CABINET 8M: ANYTHING') press('Cabinet') see('He decides what goes in here') press('Food: no') see('FOOD: YES') press('Back') see('CABINET 8M: FOOD') W.esc() W.run(60) assert(has(cab,'Bread'))",show=True)
test("second page of types, leave alone",GN+MIX,"W.run(5) W.esc() press('Gnome') W.run(3) press('Containers') press('Cupboard') press('More') press('More') press('Leave alone') see('touch this container') press('Back') see('CUPBOARD 4M: LEAVE ALONE') W.esc() W.run(100) assert(W.moves==0)")
test("never moves anything while the Gnome page is open",GN+MIX,"W.run(5) W.esc() press('Gnome') W.run(60) assert(W.moves==0) see('4 things to move. He starts when you close this page') W.esc() W.run(40) "+SORTED)
test("page opened in the middle of a round",GN+MIX,"W.run(16.5) local m=W.moves W.esc() press('Gnome') W.run(5) m=W.moves see('He waits while this page is open') W.run(60) assert(W.moves==m) press('Back') W.run(40) "+SORTED)
test("many containers: pages, closest first",GN+"for i=1,14 do W.box('Box'..i,'BP_Box'..i..'_C',3,3,100+i*10) end","W.run(30) W.esc() press('Gnome') W.run(4) press('Containers') see('BOX1 1M') see('MORE (1 OF 4)') press('More') see('BOX7 ') press('More') press('More') press('More') see('BOX1 1M') press('Back') see('SORTING')")
test("status names what has no container",GN+"cup.alive=false cab.alive=false W.put(fridge,'Consumable_Bandage',1,0) before=total()","W.run(40) W.esc() press('Gnome') W.run(5) see('No container for: Medical (1). Pick one under Containers')")
test("status names what is full",GN+"for i=0,15 do W.put(fridge,'Food_Bread',1,i) end W.put(cup,'Food_Bread',1,0) W.put(cup,'Quest_Thing',1,1) W.put(cup,'Quest_Thing',1,2) before=total()","W.run(40) assert(W.moves==0) W.esc() press('Gnome') W.run(5) see('No room left for: Food (1)')",show=True)
test("paused game: waits, then carries on",GN+MIX,"W.isPaused=true W.run(60) assert(W.moves==0) W.isPaused=false W.run(40) "+SORTED)
test("inventory open: waits",GN+MIX+"W.player.InventoryOpen=true","W.run(100) assert(W.moves==0) W.player.InventoryOpen=false W.run(40) "+SORTED)
test("joined someone else's game",GN+MIX+"W.host=false","W.run(100) assert(W.moves==0) W.esc() press('Gnome') W.run(8) see('No answer from the host') press('Back')")
test("host far away: still sorts the bunker",GN+MIX+"W.pawn.loc={X=900000,Y=0,Z=0}","W.run(60) "+SORTED)
test("container far outside untouched",GN+"out=W.box('Cupboard','BP_Cupboard_C',3,3,9000) W.put(out,'Food_Bread',1,0)","W.run(60) assert(has(out,'Bread'))")
test("container just outside the marked area counts",GN+"out=W.box('Shelf','BP_Shelf_C',3,3,2000) W.put(out,'Food_Bread',1,0)","W.run(60) assert(has(fridge,'Bread'))")
test("no build zone: works near you",GN+MIX+"W.zone.alive=false","W.run(60) "+SORTED)
test("single item rule",GN+MIX,"W.run(60) assert(has(cab,'Vodka') and has(fridge,'Bread'))","C.ITEMS={['vodka']='cabinet'}")
test("game refuses: backs off, then stops",GN+MIX+"W.refuse=true","W.run(3600) assert(W.moves<=12, W.moves) W.esc() press('Gnome') see('SORTING: OFF')")
test("waits while a save is loading",GN+MIX+"W.save.FirstLoadDone=false W.save.Loading=true","W.run(60) assert(W.moves==0) W.save.Loading=false W.run(60) "+SORTED)
test("leaving and rejoining",GN+MIX,"W.run(17) W.esc() press('Gnome') W.player.alive=false W.save.alive=false W.menu.alive=false W.run(20) W.player.alive=true W.save.alive=true W.menu=W.pauseMenu({{'RESUME','r'},{'SETTINGS','s'},{'QUIT','q'}}) W.run(60) "+SORTED+" W.esc() W.run(2) see('GNOME')")
test("friend takes an item mid-job",GN+MIX,"W.run(16.4) local s=cup.slots[2] if s[K.occupied] then W.take(cup,2) end W.run(60) assert(not has(fridge,'Vodka'))",loss=False)
test("stove, generator, gnome storage, world loot skipped",GN+"s1=W.box('Gas Stove','BP_Stove_C',3,3,300) W.put(s1,'Food_Bread',1,0) s2=W.box('Pot','BP_Pot_C',3,3,300) W.obj('BP_CookingComponent_C',{owner=s2.actor}) W.put(s2,'Food_Bread',1,0) s3=W.box('Dwarf','BP_Dwarf_C',3,3,300) W.put(s3,'Drink_Vodka',1,0) s4=W.box('Chest','BP_Chest_C',3,3,300,{Owners={}}) W.put(s4,'Food_Bread',1,0)","W.run(100) assert(W.moves==0)")
test("a script error doesn't spam",GN+MIX,"ALLOW=true local real=FindAllOf FindAllOf=function(c) if c=='BP_MasterInventory_C' then error('boom') end return real(c) end W.run(600) assert(#W.log<20,#W.log)")
test("menu without the known list: sorting still works",GN+MIX,"W.menu.BP_InGameStartMenu=nil W.run(5) W.esc() W.run(60) "+SORTED+" assert(#W.log<40) local n=0 for _,t in ipairs(W.notes) do if t:find('no button in the Esc menu') then n=n+1 end end assert(n==1,n)")

# --- types, sellables, rules
test("sellables are found by the game's own texts and prices",GN+"C.JOBS.sell={'cabinet'} W.put(cup,'Resource_Watch',1,0) W.put(cup,'Resource_Ring',1,1) W.put(cup,'Resource_Wood',2,2)","W.run(60) assert(has(cab,'Watch') and has(cab,'Ring') and not has(cab,'Wood'), W.items(cab))",cfg="")
test("several types in one container",GN+"W.pawn.loc={X=800,Y=0,Z=0} W.put(cup,'Consumable_Bandage',1,0) W.put(cup,'Holdable_Axe',1,1) W.put(cup,'Quest_Thing',1,3) W.put(cup,'Quest_Thing',1,4) W.put(cup,'Quest_Thing',1,5)","W.run(4) W.esc() press('Gnome') W.run(4) press('Containers') press('Cabinet') press('More') press('Tools: no') see('TOOLS: YES') see('MEDICAL: YES') press('Back') see('CABINET 0M: TOOLS, MEDICAL') W.esc() W.run(60) assert(has(cab,'Bandage') and has(cab,'Axe'), W.items(cab))")
test("one item always in one container",GN+"W.put(cab,'Drink_Vodka',1,0) W.put(cab,'Quest_Thing',1,1) W.put(cab,'Quest_Thing',1,2)","W.run(3) W.esc() press('Gnome') W.run(4) press('Containers') press('Cabinet') press('Items in here') see('VODKA') press('Vodka') press('Always in here') see('VODKA: CABINET') press('Back') press('Back') press('Back') press('Item rules') see('VODKA: CABINET') W.esc() W.run(60) assert(has(cab,'Vodka')) W.put(cup,'Drink_Vodka',1,0) before=total() W.run(40) assert(not has(cup,'Vodka') and not has(fridge,'Vodka'), W.items(cab)) W.esc() press('Gnome') press('Item rules') press('Vodka') press('Automatic') see('No rules yet') W.esc() W.run(60) assert(has(fridge,'Vodka'))")
test("never move, and things to sell by hand",GN+"C.JOBS.sell={'cabinet'} W.put(cup,'Food_Bread',1,0) W.put(cup,'Food_Can',1,1) W.put(cup,'Quest_Thing',1,3) W.put(cup,'Quest_Thing',1,4) W.put(cup,'Quest_Thing',1,5)","W.run(3) W.esc() press('Gnome') W.run(4) press('Containers') press('Cupboard') press('Items in here') press('Bread') press('Never move') see('BREAD: NEVER MOVE') press('Canned') press('Things to sell') see('CANNED MEAT: TO SELL') W.esc() W.run(60) assert(has(cup,'Bread') and has(cab,'Can'), W.items(cup)..' / '..W.items(cab))")
# --- moved containers
MOVE="function carry(b, x) local items={} for w in W.items(b):gmatch('%S+') do items[#items+1]=w end b.alive=false b.actor.alive=false local n=W.box('Cabinet','BP_Cabinet_C',3,6,x) return n end\n"
test("a container keeps its job after being moved",GN+MOVE,"W.run(3) W.esc() press('Gnome') W.run(4) press('Containers') press('Cabinet') press('Food: no') W.esc() W.run(60) cab.alive=false cab.actor.alive=false W.run(40) cab=W.box('Cabinet','BP_Cabinet_C',3,6,250) W.run(30) W.put(cup,'Food_Bread',1,0) before=total() W.run(60) assert(has(cab,'Bread'), W.items(fridge)..'|'..table.concat(W.log,'\\n')) local n=0 for _,t in ipairs(W.notes) do if t:find('remembered Cabinet: Food') then n=n+1 end end assert(n==1)")
test("moved quickly, between two looks",GN+MOVE,"W.run(3) W.esc() press('Gnome') W.run(4) press('Containers') press('Cabinet') press('Food: no') W.esc() W.run(60) cab=carry(cab,250) W.run(60) W.put(cup,'Food_Bread',1,0) before=total() W.run(60) assert(has(cab,'Bread'))")
test("an extra container of the same kind doesn't steal the job",GN,"W.run(3) W.esc() press('Gnome') W.run(4) press('Containers') press('Cabinet') press('Food: no') W.esc() W.run(60) extra=W.box('Cabinet','BP_Cabinet_C',3,6,250) W.run(200) cab.alive=false cab.actor.alive=false W.run(200) W.esc() press('Gnome') W.run(4) press('Containers') see('CABINET 2M: ANYTHING')")
test("host far away: nothing gets mixed up",GN,"W.run(3) W.esc() press('Gnome') W.run(4) press('Containers') press('Cabinet') press('Food: no') W.esc() W.run(60) W.pawn.loc={X=900000,Y=0,Z=0} cab.actor.alive=false cab.alive=false extra=W.box('Cabinet','BP_Cabinet_C',3,6,250) W.run(100) cab.actor.alive=true cab.alive=true W.pawn.loc={X=0,Y=0,Z=0} W.run(200) W.esc() press('Gnome') W.run(4) press('Containers') see('CABINET 8M: FOOD') see('CABINET 2M: ANYTHING')")
# --- walking
WALK="g=W.gnome(100)\n"
test("a free gnome walks, then the items move",WALK+MIX,"W.run(60) assert(W.walks>=4,W.walks) "+SORTED+" W.run(30) assert(math.abs(g.loc.X-100)<20,'not home '..g.loc.X) W.esc() press('Gnome') see('free to walk')",show=True)
test("items wait until he has arrived",WALK+"W.put(ward,'Food_Bread',1,0) W.put(ward,'Food_Can',1,1) local real=W.player.ServerMoveItem W.player.ServerMoveItem=function(self,...) assert(math.abs(g.loc.X-300)<=200,'moved while he was at '..g.loc.X) return real(self,...) end","W.run(50) assert(has(fridge,'Bread') and has(fridge,'Can'))")
test("gnome in his wheel stays there",WALK+"W.obj('BP_GnomeGenerator_C',{loc={X=150,Y=0,Z=0}})\n"+MIX,"W.run(60) assert(W.walks==0) "+SORTED+" W.esc() press('Gnome') see('busy at his wheel')")
test("held gnome stays there",WALK+"g.attached=gen or W.obj('X',{})\n"+MIX,"W.run(60) assert(W.walks==0) "+SORTED)
test("he gets stuck: sorting goes on",WALK+"g.stuck=true\n"+MIX,"W.run(90) "+SORTED+" W.run(600) assert(W.walks<20,W.walks)")
test("he disappears on the way",WALK+MIX,"W.run(17) g.alive=false W.run(60) "+SORTED)
test("walking switched off is remembered",WALK+MIX,"W.run(3) W.esc() press('Gnome') press('Walking: on') see('WALKING: OFF') W.esc() W.run(60) assert(W.walks==0) "+SORTED)
test("nobody near: no walking",WALK+MIX+"W.pawn.loc={X=900000,Y=0,Z=0}","W.run(60) assert(W.walks==0) "+SORTED)

test("installed twice: the other one works, this one stays idle",GN+MIX,"W.run(60) assert(W.moves==0) W.esc() see('RESUME') assert(not rows():find('GNOME'),rows())",pre="shared['GnomeSorter.owner']='other' shared['GnomeSorter.version']='9.0.0' ModRef.GetSharedVariable=function(_,k) if k=='GnomeSorter.at' then return W.now end return shared[k] end")
test("the other one has stopped: this one takes over",GN+MIX,"W.run(60) "+SORTED,pre="shared['GnomeSorter.owner']='other' shared['GnomeSorter.version']='9.0.0' shared['GnomeSorter.at']=1")
# --- two PCs: a host and a friend who joined, talking only through the two game messages
def pair(name, setup, script, loss=True):
    host=new(setup); guest=new("W.host=false")
    toHost,toGuest=[],[]
    host.globals().toGuest=lambda t: toGuest.append(t); guest.globals().toHost=lambda t: toHost.append(t)
    host.execute("friend=W.obj('BP_SGKController_C',{IsLocalController=function() return false end}) function friend:ClientMessage(t) assert(#t<1000) toGuest(t) end")
    guest.execute("function W.ctrl:ServerExecRPC(t) assert(#t<400) toHost(t) end")
    def run(seconds, lag=2):
        for n in range(int(seconds*10)):
            host.execute("W.run(0.1)"); guest.execute("W.run(0.1)")
            if n%lag==0:
                for t in toHost[:]: host.globals().T=t; host.execute("W.net.server({get=function() return friend end},{get=function() return W.str(T) end})")
                for t in toGuest[:]: guest.globals().T=t; guest.execute("W.net.client({get=function() return W.ctrl end},{get=function() return W.str(T) end})")
                toHost.clear(); toGuest.clear()
    try:
        script(host,guest,run)
        if loss: host.execute("assert(before==total(),'LOST')")
        for l in (host,guest): l.execute("for _,t in ipairs(W.log) do assert(not t:find('error:'),t) end")
    except Exception as e:
        print("FAIL",name,"\n  ",e); print("   friend's menu:",guest.eval("rows()")); print("   host's menu:",host.eval("rows()"))
        for l in (host,guest): print("   ---"); [print("   ",t) for t in list(l.eval("W.log").values())[-14:]]
        raise SystemExit(1)
    print("ok  ",name)
def gopen(g,run): g.execute("W.menu.inView=true W.ctrl.bShowMouseCursor=true"); run(1); g.execute("W.click(W.menu,'Gnome')"); run(3)
def tap(g,run,label): g.execute(f"W.click(W.menu,[[{label}]])"); run(1.5)
def friend_menu(h,g,run):
    run(40); gopen(g,run); g.execute("see('Everything is in its place') see('5 containers') see('SORTING: ON') see('Version '..require('version'))")
    tap(g,run,'Containers'); g.execute("see('FRIDGE 3M: FOOD, DRINKS, PLANTS') see('CABINET 8M')")
    tap(g,run,'Cabinet'); tap(g,run,'Food: no'); g.execute("see('FOOD: YES')"); h.execute("assert(require('store').get('box',(function() for _,b in ipairs(require('brain').body().boxes) do if b.name=='Cabinet' then return b.key end end end)()):find('food'))")
    h.execute("W.put(cup,'Food_Bread',1,0) before=total()"); run(20); h.execute("assert(has(cup,'Bread'),'moved while the friend had the page open')")
    g.execute("W.menu.inView=false W.ctrl.bShowMouseCursor=false"); run(60); h.execute("assert(has(cab,'Bread'), W.items(cab))")
pair("a friend sees the menu and changes a container",GN,friend_menu)
def friend_rules(h,g,run):
    run(8); gopen(g,run); tap(g,run,'Containers'); tap(g,run,'Cabinet'); tap(g,run,'Items in here'); run(2); g.execute("see('VODKA')")
    tap(g,run,'Vodka'); tap(g,run,'Always in here'); run(2); g.execute("see('VODKA: CABINET')"); tap(g,run,'Back'); tap(g,run,'Back'); tap(g,run,'Back'); tap(g,run,'Item rules'); g.execute("see('VODKA: CABINET')")
    tap(g,run,'Back'); tap(g,run,'Sorting: on'); g.execute("see('SORTING: OFF')"); h.execute("assert(require('brain').head().on==false)")
pair("a friend gives an item a rule and switches sorting off",GN+"W.put(cab,'Drink_Vodka',1,0) W.put(cab,'Quest_Thing',1,1) W.put(cab,'Quest_Thing',1,2)\n",friend_rules)
def big(h,g,run):
    run(60); gopen(g,run); run(6); tap(g,run,'Containers'); g.execute("see('OF 8')")
pair("forty containers arrive complete",GN+"for i=1,40 do W.box('Crate, no. '..i..'; ü%','BP_Crate'..i..'_C',3,3,100+i*10) end",big)
def both(h,g,run):
    run(30); gopen(g,run); gopen(h,run); tap(h,run,'Containers'); tap(h,run,'Cabinet'); tap(h,run,'Ammo: no'); run(3); tap(g,run,'Containers'); g.execute("see('CABINET 8M: AMMO')")
pair("host and friend use it at the same time",GN,both)
def junk(h,g,run):
    run(30)
    for t in ["GnomeSorter1 do box ../../x food","GnomeSorter1 do item a;b stay","GnomeSorter1 do box BP_Cabinet_C@80,0,0 rm+nothing","GnomeSorter1 look nothing","GnomeSorter1 hi","GnomeSorter1 do quit now","GnomeSorter1","hello","GnomeSorter1 do walking maybe"]:
        h.globals().T=t; h.execute("W.net.server({get=function() return friend end},{get=function() return W.str(T) end})")
    run(3); h.execute("assert(next(require('store').all('item'))==nil) assert(next(require('store').all('box'))==nil)")
pair("strange messages change nothing",GN,junk)

keep=mk(); real=mk; mk=lambda:keep
lua=new(GN); lua.execute("W.run(5) W.esc() press('Gnome') W.run(3) press('Containers') press('Cabinet') press('Food: no')")
lua=new(GN+"W.put(cup,'Food_Bread',1,0)"); lua.execute("W.run(60) assert(has(cab,'Bread'),'choice lost')")
lua=new(GN+"W.save.SlotName=W.str('Other') W.put(cup,'Food_Bread',1,0)"); lua.execute("W.run(60) assert(has(fridge,'Bread'),'leaked into another save')")
mk=real; print("ok   choices are kept after a restart, per save")
ids="Ammo_9mm Food_Bread Food_Can Drink_Vodka Resource_Wood Resource_Nails Weapon_Rifle Consumable_Bandage Holdable_Axe Equipment_Coat Artifact_Orb Quest_Thing".split()
N=int(__import__('os').environ.get('N','200'))
for seed in range(N):
    r=random.Random(seed); s=GN
    for i in range(r.randint(0,6)): s+=f"b{i}=W.box('{r.choice(['Cupboard','Fridge','Safe','Bookcase','Storage Box','Table'])}','BP_X{i}_C',{r.randint(2,6)},{r.randint(1,6)},{r.randint(0,1000)}+{i}*0.5)\n"
    s+="local boxes={fridge,mil,ward,cup,cab,b0,b1,b2,b3,b4,b5}\n"
    if r.random()<.4: s+="fridge.alive=false mil.alive=false ward.alive=false\n"
    for _ in range(r.randint(5,90)): s+=f"do local b=boxes[{r.randint(1,11)}] or cup; if not b.alive then b=cab end local s={r.randint(0,40)}; if s<b.cols*b.rows then W.put(b,'{r.choice(ids)}',{r.randint(1,5)},s,{'true' if r.random()<.3 else 'false'}) end end\n"
    lua=new(s)
    try: lua.execute("W.run(900) assert(before==total(),'LOST') local m=W.moves W.run(300) assert(W.moves==m,'NOT SETTLED '..m..' '..W.moves) for _,l in ipairs(W.log) do assert(not l:find('error') and not l:find('refused') and not l:find('changed'),l) end")
    except Exception as e: print("FAIL seed",seed,e); [print("   ",l) for l in list(lua.eval("W.log").values())[-12:]]; raise SystemExit(1)
print(f"ok   {N} random bunkers: nothing lost, always settles")
