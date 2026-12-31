# Skip Shining on pretend PCs: a host and friends who only talk through the game's own two messages.
import lupa.lua54 as L, os, sys
HERE=os.path.dirname(os.path.abspath(__file__))+'/'
BASE=sys.argv[1] if len(sys.argv)>1 else HERE+'../mods-src/SkipShining/Scripts/'
KIT=HERE+'../kit/'
COMMON="""
K=setmetatable({},{__index=function(_,k) return k end})
function rows() return table.concat(W.rowsOf(W.menu),' | ') end
function see(s) assert(rows():lower():find(s:lower(),1,true), 'missing '..s..' in: '..rows()) end
function nope(s) assert(not rows():lower():find(s:lower(),1,true), 'unexpected '..s..' in: '..rows()) end
function look(on) W.menu.inView=on W.ctrl.bShowMouseCursor=on end
function told(s) for _,t in ipairs(W.notes) do if t:find(s,1,true) then return end end error('no note: '..s..' in '..table.concat(W.notes,' / ')) end
"""
BOMB="""
bomb=W.obj('BP_GlobalManager_C',{TimeUntilEmmision=900,EmissionsCount=3,['FreezeTimer?']=false}) siren,fell=0,nil
W.before=function() if bomb['FreezeTimer?'] or GAMESTUCK then if GAMESTUCK then bomb.TimeUntilEmmision=900 end return end
  local was=bomb.TimeUntilEmmision bomb.TimeUntilEmmision=was-W.ms/1000
  if was>120 and bomb.TimeUntilEmmision<=120 then siren=siren+1 end
  if bomb.TimeUntilEmmision<=0 then fell=W.now bomb.TimeUntilEmmision=1200 bomb.EmissionsCount=bomb.EmissionsCount+1 end end
"""
def pc(host, names):
    lua=L.LuaRuntime(unpack_returned_tuples=True)
    lua.execute("package.path='%s?.lua;%s?.lua;%s?.lua'; W=require('world')"%(BASE,KIT,HERE)); lua.execute(COMMON); lua.execute("W.host=%s W.init(K)"%('true' if host else 'false'))
    lua.execute("W.ctrl.PlayerState={IsValid=function() return true end,GetPlayerName=function() return W.str('%s') end}"%names[0])
    return lua
class Party:
    def __init__(s, *friends, modless=()):
        s.net=[]; s.host=pc(True,['Dominik']); s.host.execute(BOMB); s.guests={}
        for i,n in enumerate(friends):
            s.host.globals().out=lambda who,t: s.net.append((who,t))
            s.host.execute("""do local c=W.obj('BP_SGKController_C',{IsLocalController=function() return false end,PlayerState={IsValid=function() return true end,GetPlayerName=function() return W.str('%s') end}})
              function c:ClientMessage(t) assert(#t<1000,'too long') out('%s',t) end
              local p=W.obj('BP_SGKMasterCharacter_C',{loc={X=100,Y=0,Z=0}}) local b=W.obj('BP_PlayerInventory_C',{owner=c,SGKCharacter=p}) function b:ClientCreateNotification(t) out('note:%s',t.Message_2_7839810D4B82BA098B267494175BD032) end
              friends=friends or {} friends['%s']={c=c,b=b,p=p} end"""%(n,n,n,n))
            if n in modless: continue
            g=pc(False,[n]); g.globals().out=lambda t,n=n: s.net.append(('host',n,t)); g.execute("function W.ctrl:ServerExecRPC(t) assert(not t:find('[^%w _@,%-+%.]'),t) out(t) end"); s.guests[n]=g
        for l in s.all(): l.execute("require('main')")
    def all(s): return [s.host,*s.guests.values()]
    def run(s, seconds):
        for n in range(int(round(seconds*10))):
            for l in s.all(): l.execute("W.run(0.1)")
            if n%2==0:
                for m in s.net[:]:
                    s.net.remove(m)
                    if m[0]=='host':
                        s.host.globals().T,s.host.globals().N=m[2],m[1]; s.host.execute("if friends[N] then W.net.server({get=function() return friends[N].c end},{get=function() return W.str(T) end}) end")
                    elif m[0].startswith('note:'):
                        g=s.guests.get(m[0][5:]); g and (g.globals().__setitem__('T',m[1]), g.execute("W.notes[#W.notes+1]=T"))
                    elif m[0] in s.guests:
                        g=s.guests[m[0]]; g.globals().T=m[1]; g.execute("W.net.client({get=function() return W.ctrl end},{get=function() return W.str(T) end})")
    def pc(s,who): return s.host if who=='Dominik' else s.guests[who]
    def open(s,who): s.pc(who).execute("look(true)"); s.run(1); s.pc(who).execute("W.click(W.menu,'Skip Shining')"); s.run(1.5)
    def tap(s,who,label): s.pc(who).execute(f"W.click(W.menu,'{label}')"); s.run(1.5)
    def do(s,who,lua): s.pc(who).execute(lua)
def test(name, fn):
    try:
        p=fn(); p=p if isinstance(p,list) else [p]
        for x in p:
            for l in x.all(): l.execute("for _,t in ipairs(W.log) do assert(not t:find('error:'),t) end")
    except Exception as e:
        print('FAIL',name,'\n  ',e); raise SystemExit(1)
    print('ok  ',name)

def alone():
    p=Party(); p.run(3); p.do('Dominik',"look(true)"); p.run(1); p.do('Dominik',"assert(rows()=='RESUME | SETTINGS | SKIP SHINING | SAVE | QUIT',rows())")
    p.open('Dominik'); p.do('Dominik',"see('VOTE YES') see('0 of 1') nope('VOTE NO')"); p.tap('Dominik','Vote yes'); p.do('Dominik',"see('Get inside!') nope('VOTE YES')")
    p.do('Dominik',"start=W.now"); p.run(30); p.do('Dominik',"assert(fell and siren==1,'no bomb or siren'); assert(fell-start<25,fell-start); assert(bomb.EmissionsCount==4)"); p.run(5); p.do('Dominik',"see('VOTE YES') see('0 of 1')"); return p
test('alone: one vote, siren, then the bomb',alone)
def three():
    p=Party('Mike','Anna'); p.run(20); p.open('Mike'); p.do('Mike',"see('0 of 3') see('VOTE YES')"); p.tap('Mike','Vote yes'); p.do('Mike',"see('1 of 3') see('Yes: Mike. Waiting for: Dominik, Anna') see('TAKE VOTE BACK') see('VOTE NO')")
    for w in ('Dominik','Anna'): p.do(w,"told('Mike wants to skip to the bomb: 1 of 3')")
    p.open('Dominik'); p.tap('Dominik','Vote yes'); p.do('Dominik',"see('2 of 3')"); p.run(30); p.do('Dominik',"assert(not fell and siren==0,'fell too early')")
    p.open('Anna'); p.tap('Anna','Vote yes')
    for w in ('Dominik','Mike','Anna'): p.do(w,"told('Everyone voted yes') see('Get inside!') nope('VOTE NO')")
    p.run(30); p.do('Dominik',"assert(fell and siren==1)"); return p
test('three of three: the bomb falls, not before',three)
def no():
    p=Party('Mike','Anna'); p.run(5); p.open('Mike'); p.tap('Mike','Vote yes'); p.open('Anna'); p.tap('Anna','Vote no'); p.do('Mike',"told('Anna voted no') see('0 of 3')"); p.run(60); p.do('Dominik',"assert(not fell and bomb.TimeUntilEmmision<900 and bomb.TimeUntilEmmision>800)"); return p
test('one no ends the vote',no)
def back():
    p=Party('Mike'); p.run(5); p.open('Mike'); p.tap('Mike','Vote yes'); p.tap('Mike','Take vote back'); p.do('Mike',"see('0 of 2') see('VOTE YES')"); p.open('Dominik'); p.tap('Dominik','Vote yes'); p.run(20); p.do('Dominik',"assert(not fell) see('1 of 2')"); return p
test('a vote can be taken back',back)
def expires():
    p=Party('Mike'); p.run(5); p.open('Mike'); p.tap('Mike','Vote yes'); p.run(185); p.do('Mike',"told('ran out') see('0 of 2')"); return p
test('an old vote runs out',expires)
def leaves():
    p=Party('Mike','Anna'); p.run(5); p.open('Mike'); p.tap('Mike','Vote yes'); p.open('Dominik'); p.tap('Dominik','Vote yes'); p.do('Dominik',"friends.Anna.c.alive=false friends.Anna.b.alive=false friends.Anna=nil"); p.run(30); p.do('Dominik',"assert(fell)"); return p
test('someone leaves: the others are enough',leaves)
def joins():
    p=Party('Mike'); p.run(5); p.open('Mike'); p.tap('Mike','Vote yes'); p.do('Dominik',"""W.obj('BP_SGKController_C',{IsLocalController=function() return false end,PlayerState={IsValid=function() return true end,GetPlayerName=function() return W.str('Late') end},ClientMessage=function() end})"""); p.open('Dominik'); p.tap('Dominik','Vote yes'); p.run(30); p.do('Dominik',"assert(not fell) see('2 of 3') see('without this mod: Late')"); return p
test('someone joins during the vote: he counts too',joins)
def modless():
    p=Party('Mike',modless=('Mike',)); p.run(20); p.open('Dominik'); p.do('Dominik',"see('vote without this mod: Mike')"); p.tap('Dominik','Vote yes'); p.run(20); p.do('Dominik',"assert(not fell)"); return p
test('a friend without the mod is named',modless)
def outside():
    p=Party('Mike'); p.run(5); p.do('Dominik',"friends.Mike.p.loc={X=90000,Y=0,Z=0}"); p.open('Mike'); p.do('Mike',"see('Not in the bunker: you')"); p.open('Dominik'); p.do('Dominik',"see('Not in the bunker: Mike')"); return p
test('warns about players outside',outside)
def paused():
    p=Party('Mike'); p.do('Dominik',"bomb['FreezeTimer?']=true"); p.run(5); p.open('Mike'); p.do('Mike',"see('paused') nope('VOTE YES')"); p.do('Dominik',"bomb['FreezeTimer?']=false"); p.run(3); p.do('Mike',"see('VOTE YES')"); return p
test('paused timer: nothing to skip',paused)
def stuck():
    p=Party(); p.do('Dominik',"GAMESTUCK=true"); p.run(5); p.open('Dominik'); p.tap('Dominik','Vote yes'); p.run(10); p.do('Dominik',"told('put its bomb timer back') see('put its bomb timer back') see('VOTE YES')"); return p
test('the game resets its timer: says so',stuck)
def late():
    p=Party(); p.do('Dominik',"bomb.TimeUntilEmmision=60"); p.run(2); p.open('Dominik'); p.tap('Dominik','Vote yes'); p.do('Dominik',"start=W.now"); p.run(25); p.do('Dominik',"assert(fell and fell-start<21)")
    q=Party(); q.do('Dominik',"bomb.TimeUntilEmmision=15"); q.run(1); q.open('Dominik'); q.tap('Dominik','Vote yes'); q.run(1); q.do('Dominik',"assert(bomb.TimeUntilEmmision<15,'made it later')"); return [p,q]
test('siren already on, or seconds left: never makes it later',late)
def noanswer():
    p=Party('Mike'); p.host.execute("friends.Mike.c.ClientMessage=function() end"); p.run(5); p.open('Mike'); p.run(8); p.do('Mike',"see('No answer from the host')"); return p
test('host without the mod: says so',noanswer)
def junk():
    p=Party('Mike'); p.run(5)
    for t in ('SkipShining1 vote maybe','SkipShining1 vote','SkipShining1 page x','SkipShining1','GnomeSorter1 hi','vote yes'): p.net.append(('host','Mike',t)); p.run(.5)
    p.run(3); p.open('Dominik'); p.do('Dominik',"see('0 of 2')"); return p
test('strange messages change nothing',junk)
def rejoin():
    p=Party('Mike'); p.run(5); p.open('Dominik'); p.tap('Dominik','Vote yes'); p.do('Dominik',"W.player.alive=false W.menu.alive=false"); p.run(5); p.do('Dominik',"W.player.alive=true W.menu=W.pauseMenu({{'RESUME','r'},{'SETTINGS','s'},{'QUIT','q'}})"); p.run(4); p.open('Dominik'); p.do('Dominik',"see('0 of 2')"); return p
test('leaving the game clears the votes',rejoin)
