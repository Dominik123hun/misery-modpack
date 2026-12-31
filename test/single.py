# Several Gnome Sorters in one game: at most one may ever work. Each copy is its own Lua, as in the real game.
import lupa.lua54 as L, os, random, tempfile
HERE=os.path.dirname(os.path.abspath(__file__))+'/'; SRC=HERE+'../mods-src/GnomeSorter/Scripts/'
class Game:
    def __init__(s): s.now=100.0; s.notes={}; s.copies=[]
    def lua(s, path):
        l=L.LuaRuntime(unpack_returned_tuples=True); g=l.globals()
        g.get=lambda k: s.notes.get(k); g.set=lambda k,v: s.notes.__setitem__(k,v); g.clock=lambda: s.now
        l.execute("os.clock=clock ModRef={GetSharedVariable=function(_,k) return get(k) end,SetSharedVariable=function(_,k,v) set(k,v) end} package.path='%s?.lua'"%path); return l
    def new(s, version):   # 0.6.1 and later
        d=tempfile.mkdtemp()+'/'; open(d+'single.lua','w').write(open(SRC+'single.lua').read()); open(d+'version.lua','w').write(f'return "{version}"')
        l=s.lua(d); l.execute("S=require('single') S.mine()"); s.copies.append([version,lambda: l.eval("S.mine()"),True]); return s
    def v060(s):           # how 0.6.0 did it
        l=s.lua('/x/'); l.execute("""me=tostring({}) function mine() local o,at=ModRef:GetSharedVariable('GnomeSorter.owner'),ModRef:GetSharedVariable('GnomeSorter.at')
          if o and o~=me and at and os.clock()-at<3 then return false end ModRef:SetSharedVariable('GnomeSorter.owner',me) ModRef:SetSharedVariable('GnomeSorter.at',os.clock()) return true end""")
        s.copies.append(['0.6.0',lambda: l.eval("mine()"),True]); return s
    def tick(s): s.now+=.1; return [c[0] for c in s.copies if c[2] and c[1]()]
    def run(s,n): return [s.tick() for _ in range(n)]
def check(name, ok): print('ok  ' if ok else 'FAIL', name); ok or exit(1)
g=Game().new('0.6.1').new('0.6.1').new('0.6.1'); check('three of the same: exactly one works', all(len(r)==1 for r in g.run(500)))
g=Game().new('0.6.1').new('0.7.0'); check('a newer one gets the job, whatever the order', all(r==['0.7.0'] for r in g.run(300)))
g=Game().new('0.7.0').new('0.6.1'); check('and keeps it', all(r==['0.7.0'] for r in g.run(300)))
for order in (0,1):
    g=Game(); (g.v060().new('0.6.1') if order else g.new('0.6.1').v060()); r=g.run(400); check('together with 0.6.0', all(x==['0.6.1'] for x in r[1:]) and len(r[0])<=1)
g=Game().new('0.6.1').new('0.6.1'); g.run(20); owner=g.notes['GnomeSorter.owner']; g.now+=600; check('ten minutes frozen: nobody else jumps in', all(len(r)==1 for r in g.run(300)) and g.notes['GnomeSorter.owner']==owner)
g=Game().new('0.6.1').new('0.6.1'); g.run(20); g.copies[0][2]=False; r=g.run(300); check('the first one is gone for good: the next one takes over once', r[50]==[] and r[-1]==['0.6.1'] and all(len(x)<=1 for x in r))
for seed in range(150):
    rnd=random.Random(seed); g=Game()
    for _ in range(rnd.randint(2,5)): g.new(rnd.choice(['0.6.1','0.6.1','0.6.2','0.7.0']))
    for _ in range(12):
        if rnd.random()<.4: g.now+=rnd.uniform(1,90)
        rnd.shuffle(g.copies)
        assert all(len(x)<=1 for x in g.run(rnd.randint(1,60))), seed
print('ok   150 random mixes: never two')
# an old one from the Workshop, which can't be stopped
def install(old, hub=True, off=False):
    root=tempfile.mkdtemp(); win=f'{root}/steamapps/common/MISERY/MISERY/Binaries/Win64/ue4ss/Mods'; mod=win+'/GnomeSorter/Scripts'; os.makedirs(mod); os.makedirs(root+'/local/MISERY/Saved')
    for f in ('single.lua',): open(f'{mod}/{f}','w').write(open(SRC+f).read())
    open(mod+'/version.lua','w').write('return "0.6.1"')
    if hub: os.makedirs(win+'/MiseryModHub/Scripts'); open(win+'/MiseryModHub/Scripts/main.lua','w').write('--')
    if old: w=f'{root}/steamapps/workshop/content/2119830/3866865704'; os.makedirs(w); open(w+'/misery-mod.lua','w').write(f'return {{ id = "GnomeSorter", version = "{old}" }}')
    if off: open(root+'/local/MISERY/Saved/MiseryMods.hub.disabled.txt','w').write('Other\nGnomeSorter\n')
    g=Game(); l=g.lua(mod+'/'); l.execute(f"os.getenv=function() return '{root}/local' end S=require('single')"); return l.eval("S.mine()"), l.eval("S.blockedBy")
check('old Workshop version in the Hub: the new one stays idle', install('0.4.0')==(False,'0.4.0'))
check('switched off in the Hub: the new one works', install('0.4.0',off=True)==(True,None))
check('without the Hub nothing would load the old one', install('0.4.0',hub=False)==(True,None))
check('a Workshop version that knows the rule is fine', install('0.6.0')==(True,None) and install(None)==(True,None))
