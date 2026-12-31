# The launcher's templates for new mods, and two pack mods side by side in one Escape menu.
import lupa.lua54 as L, os
HERE=os.path.dirname(os.path.abspath(__file__))+'/'
KIT=HERE+'../kit/'; SRC=HERE+'../mods-src/'
def pc(*folders):
    lua=L.LuaRuntime(unpack_returned_tuples=True)
    lua.execute("package.path='%s'; W=require('world')"%';'.join(f+'?.lua' for f in (*folders,KIT,HERE)))
    lua.execute("""os.getenv=function() return '/tmp/none' end
    K=setmetatable({},{__index=function(_,k) return k end})
    function rows() return table.concat(W.rowsOf(W.menu),' | ') end
    function see(s) assert(rows():lower():find(s:lower(),1,true), 'missing '..s..' in: '..rows()) end
    function press(l) W.click(W.menu,l) W.run(0.4) end""")
    return lua
def load(lua, name):
    code=open(HERE+'../launcher/Templates/'+name+'.lua').read().replace('{{ID}}','MyMod').replace('{{NAME}}','My \\"best\\" mod' if name=='message' else 'My Mod')
    lua.execute('W.init(K)'); lua.execute(code)
def clean(lua): lua.execute("for _,t in ipairs(W.log) do assert(not t:find('error'),t) end")
l=pc(); load(l,'message'); l.execute("W.run(5) assert(#W.notes==1 and W.notes[1]=='My \"best\" mod works!',W.notes[1]) W.player.alive=false W.run(3) W.player.alive=true W.run(3) assert(#W.notes==2)"); clean(l); print('ok   template: message')
l=pc(); load(l,'empty'); l.execute("W.run(5)"); clean(l); print('ok   template: empty')
l=pc(); load(l,'menu'); l.execute("W.run(3) W.esc() press('My Mod') see('LUCKY: OFF') press('Lucky') see('LUCKY: ON') see('Lucky is on') press('Show a message') assert(W.notes[1]=='Hello from My Mod!') press('Back') see('RESUME')"); clean(l); print('ok   template: menu')

l=pc(SRC+'GnomeSorter/Scripts/',SRC+'SkipShining/Scripts/')
l.execute("""W.init(require('game').K)
bomb=W.obj('BP_GlobalManager_C',{TimeUntilEmmision=900,EmissionsCount=0,['FreezeTimer?']=false})
W.ctrl.PlayerState={IsValid=function() return true end,GetPlayerName=function() return W.str('Me') end}
require('main') local first=W.tick
for name in pairs(package.loaded) do if name~='world' and not _G[name] and name~='_G' then package.loaded[name]=nil end end
package.path=package.path:gsub('GnomeSorter','X',1)
require('main') local second=W.tick W.tick=function() first() second() end""")
l.execute("""W.run(20) W.esc() assert(rows()=='RESUME | SETTINGS | SKIP SHINING | GNOME | SAVE | QUIT' or rows()=='RESUME | SETTINGS | GNOME | SKIP SHINING | SAVE | QUIT',rows())
press('Gnome') see('SORTING: ON') assert(not rows():find('SKIP SHINING')) press('Back')
press('Skip Shining') see('VOTE YES') assert(not rows():find('GNOME')) press('Back') assert(#W.rowsOf(W.menu)==6,rows())
W.esc() W.run(2) W.esc() assert(#W.rowsOf(W.menu)==6,rows()) press('Gnome') press('Containers') press('Back') press('Back') press('Skip Shining') press('Vote yes') see('Get inside')"""); clean(l); print('ok   both mods in one Escape menu')
