-- A pretend MISERY: just enough objects for the mod to run against.
local W = { now = 0, log = {}, nextAddr = 1, all = {}, keys = {}, host = true, refuse = false, moves = 0 }
os.clock = function() return W.now end
print = function(t) W.log[#W.log+1] = (t:gsub("\n$","")) end
local function str(s) return { ToString = function() return s end } end
local function obj(class, f)
  local o = f or {}; o.addr = W.nextAddr; W.nextAddr = W.nextAddr + 1; o.class = class; o.alive = true
  function o:IsValid() return self.alive end
  function o:GetAddress() return self.addr end
  function o:GetFullName() return (self.full or (class .. " /Game/Map." .. class .. "_1")) end
  function o:GetClass() return W.class(class) end
  function o:K2_GetActorLocation() return self.loc end
  function o:GetOwner() return self.owner end
  function o:IsA(c) if c.isCharacter then return self.character == true end return self.storage == true and c.isStorage == true end
  function o:GetAttachParentActor() return self.attached end
  function o:GetController() return self.brain end
  W.all[#W.all+1] = o; return o
end
W.obj = obj
W.str = str
local classes = {}
function W.class(n) if not classes[n] then W.nextAddr=W.nextAddr+1; local a=W.nextAddr; classes[n]={ IsValid=function() return true end, GetAddress=function() return a end, GetFName=function() return str(n) end } end return classes[n] end
W.notes = {}; function FText(t) return t end
-- widgets
function W.widget(class, f)
  local w = W.obj(class, f); w.vis = w.vis or 0; w.kids = {}
  function w:GetVisibility() return self.vis end
  function w:SetVisibility(v) self.vis = v end
  function w:GetParent() return self.parent end
  function w:GetChildrenCount() if self.isUser then error("no children") end return #self.kids end
  function w:GetChildAt(i) return self.kids[i+1] end
  function w:IsVisible() local p=self while p do if p.vis==1 or p.vis==2 then return false end p=p.parent end return true end
  local function add(self, c)
    assert(c.alive, 'adding a dead widget'); if c.parent then c.parent:RemoveChild(c) end
    self.kids[#self.kids+1]=c; c.parent=self
    local slot = { alive=true, Padding={Left=0,Top=0,Right=0,Bottom=0}, Size={Value=1,SizeRule=0}, HorizontalAlignment=0, VerticalAlignment=0 }
    function slot:IsValid() return self.alive end
    function slot:SetPadding(p) self.Padding=p end function slot:SetSize(p) self.Size=p end
    function slot:SetHorizontalAlignment(p) self.HorizontalAlignment=p end function slot:SetVerticalAlignment(p) self.VerticalAlignment=p end
    c.Slot=slot; return slot
  end
  w.AddChildToVerticalBox=add; w.SetContent=add
  function w:RemoveChild(c) for i,k in ipairs(self.kids) do if k==c then table.remove(self.kids,i); c.parent=nil; c.Slot.alive=false; c.Slot=nil; return true end end return false end
  function w:ClearChildren() while self.kids[1] do self:RemoveChild(self.kids[1]) end end
  function w:SetText(t) self.text=t end function w:GetText() return W.str(self.text or '') end
  function w:SetFont(f) self.Font={Size=f.Size} end function w:SetColorAndOpacity() end function w:SetJustification() end function w:SetAutoWrapText() end
  function w:SetWidthOverride(v) self.WidthOverride=v end function w:SetHeightOverride(v) self.HeightOverride=v end
  return w
end
function W.button(label, name)
  local b = W.widget("BP_MenuButton_C"); b.isUser=true; b.name=name
  b.Text = W.widget("TextBlock"); b.Text.text=label; b.Text.Font={Size=30}; b.Text.Justification=1
  b.RootButton = { WidgetStyle={}, SetStyle=function() end }
  b.GetFName = function() return W.str(name or 'BP_MenuButton_C_9') end
  return b
end
function W.pauseMenu(rows, wrap)
  local m = W.widget("BP_InGameMenu_C"); m.isUser=true; m.inView=false
  function m:IsInViewport() return self.inView end function m:GetOwningPlayer() return W.ctrl end
  local page = W.widget("BP_InGameStartMenu_C"); page.isUser=true; page.parent=m; m.BP_InGameStartMenu=page
  local canvas = W.widget("CanvasPanel"); canvas.parent=page; page.WidgetTree={RootWidget=canvas}
  local size = W.widget("SizeBox"); size.parent=canvas; canvas.kids={size}; size.Slot={IsValid=function() return true end}
  local list = W.widget("VerticalBox"); list.parent=size; size.kids={list}; list.Slot=size.Slot
  local title = W.widget("TextBlock"); title.text='PAUSED'; list:AddChildToVerticalBox(title)
  for _, r in ipairs(rows) do local b=W.button(r[1], r[2]); local row=b
    if wrap then row=W.widget("SizeBox"); row.bOverride_HeightOverride=true; row.HeightOverride=60; row:SetContent(b) end
    local s=list:AddChildToVerticalBox(row); s.Padding={Left=0,Top=0,Right=0,Bottom=8} end
  m.list=list
  if W.realMenu then
    m.inner=list; local outer=W.widget("VerticalBox"); size.kids={outer}; outer.parent=size; outer.Slot=size.Slot
    local plate=W.widget("SizeBox"); plate.bOverride_HeightOverride=true; plate.HeightOverride=200
    function plate:ClearHeightOverride() self.bOverride_HeightOverride=false end function plate:SetMinDesiredHeight(h) self.minH=h end
    local ov=W.widget("Overlay"); ov.SetContent=nil; list.parent=nil; plate:SetContent(ov); ov.kids={list}; list.parent=ov
    outer:AddChildToVerticalBox(plate); outer:AddChildToVerticalBox(W.widget("Spacer")); outer:AddChildToVerticalBox(W.button('DISCONNECT','BP_MenuButton_Quit')); outer:AddChildToVerticalBox(W.widget("TextBlock"))
    m.plate=plate; m.outer=outer
  end
  return m
end
local function btn(row) if row.class=="BP_MenuButton_C" then return row end return row.kids and row.kids[1] and btn(row.kids[1]) end
function W.rowsOf(m) local r={} for _,row in ipairs(m.list.kids) do local b=btn(row); if row.vis~=1 and b and row.class~='VerticalBox' then r[#r+1]=b.Text.text end if row.class=='VerticalBox' and row.vis~=1 then for _,k in ipairs(row.kids) do local kb=btn(k); r[#r+1]=kb and kb.Text.text or ('"'..k.text..'"') end end end return r end
function W.click(m, label) for _,row in ipairs(m.list.kids) do for _,k in ipairs(row.class=='VerticalBox' and row.kids or {row}) do local b=btn(k) if b and row.vis~=1 and b.Text.text:lower():find(label:lower(),1,true) then for _,h in ipairs(W.hooks) do h({get=function() return b end}) end return true end end end error('no button '..label..' in '..table.concat(W.rowsOf(m),' | ')) end
W.hooks={} W.net={} function RegisterHook(path, fn) if path:find('OnButtonClickedEvent') then W.hooks[#W.hooks+1]=fn elseif path:find('ServerExecRPC') then W.net.server=fn elseif path:find('ClientMessage') then W.net.client=fn else error(path) end end function FName(t) return t end
function StaticConstructObject(c, outer) assert(outer and outer.alive); local w=W.widget(c.umg); if c.umg=='TextBlock' then w.Font={Size=10} end return w end
local K
function W.inv(name, cols, rows, owner)
  local inv = obj("BP_MasterInventory_C", { owner = owner }); inv.slots = {}
  inv.InventoryDetails = { [K.columns] = cols, [K.containerName] = str(name) }
  for i = 0, cols*rows-1 do inv.slots[i] = { [K.cell]=i, [K.region]=0, [K.blocked]=false, [K.occupied]=false, [K.root]=-1 } end
  inv.cols, inv.rows = cols, rows
  inv.Inventory = { ForEach = function(_, fn) for i = 0, cols*rows-1 do fn(i+1, { get = function() return inv.slots[i] end }) end end }
  return inv
end
W.size = { }
local function dims(id, rot) local s = W.size[id] or {1,1}; if rot then return s[2], s[1] end return s[1], s[2] end
function W.put(inv, id, amount, root, rot)
  local w,h = dims(id, rot)
  if root % inv.cols + w > inv.cols or root // inv.cols + h > inv.rows then return false end
  local cells = {}
  for y=0,h-1 do for x=0,w-1 do local c = root + y*inv.cols + x; if inv.slots[c][K.occupied] then return false end cells[#cells+1]=c end end
  for _,c in ipairs(cells) do inv.slots[c][K.occupied]=true; inv.slots[c][K.root]=root end
  inv.slots[root][K.item] = { [K.id]=str(id), [K.amount]=amount, [K.rotated]=rot==true }
  return true
end
function W.take(inv, root) for i=0,inv.cols*inv.rows-1 do local s=inv.slots[i]; if s[K.root]==root then s[K.occupied]=false; s[K.root]=-1; s[K.item]=nil end end end
function W.items(inv) local r={} for i=0,inv.cols*inv.rows-1 do local s=inv.slots[i]; if s[K.occupied] and s[K.root]==i then r[#r+1]=s[K.item][K.id]:ToString()..":"..s[K.item][K.amount] end end table.sort(r) return table.concat(r," ") end
function W.box(name, class, cols, rows, x, extra)
  local o = obj(class, { loc={X=x,Y=0,Z=0}, storage=true, Owners={"me"} })
  for k,v in pairs(extra or {}) do o[k]=v end
  local i = W.inv(name, cols, rows, o); i.actor=o; return i
end
W.catalog = {}
function FindAllOf(c) local r={} for _,o in ipairs(W.all) do if o.alive and (o.class==c or (c=="Actor" and o.loc)) then r[#r+1]=o end end return #r>0 and r or nil end
function FindFirstOf(c) return (FindAllOf(c) or {})[1] end
local storageClass = { IsValid=function() return true end, isStorage=true }
local kismet = { IsValid=function() return true end, IsServer=function() return W.host end }
local gameplay = { IsValid=function() return true end, IsGamePaused=function() return W.isPaused==true end }
local widgets = { IsValid=function() return true end, Create=function(_, outer, class, owner) assert(owner==W.ctrl); local b=W.button('new'); return b end }
function StaticFindObject(p)
  if p:find("KismetSystem") then return kismet elseif p:find("GameplayStatics") then return gameplay elseif p:find("WidgetBlueprintLibrary") then return widgets
  elseif p:find("^/Script/UMG%.") then local n=p:match("UMG%.(%w+)$"); return { IsValid=function() return true end, umg=n } end
  if p=="/Script/Engine.Character" then return { IsValid=function() return true end, isCharacter=true } end
  if p:find("AIBlueprintHelperLibrary") then return W.legs end
  assert(p:find("BP_MasterStorageBuildPart"), p); return storageClass end
W.walks = 0
W.legs = { IsValid=function() return true end, SimpleMoveToLocation=function(_, brain, goal) W.walks=W.walks+1; brain.pawn.goal=goal end }
function W.gnome(x, class) local g=W.obj(class or 'BP_GnomeCharacter_C',{loc={X=x,Y=0,Z=0},character=true}); g.brain=W.obj('BP_GnomeAI_C',{}); g.brain.pawn=g; W.walkers=W.walkers or {}; W.walkers[#W.walkers+1]=g; return g end
function W.stepWalkers(dt) for _,g in ipairs(W.walkers or {}) do if g.goal and not g.stuck then local dx=g.goal.X-g.loc.X local d=math.abs(dx) local m=math.min(d,300*dt) g.loc={X=g.loc.X+(dx>0 and m or -m),Y=0,Z=0} if d<5 then g.goal=nil end end end end
Key = setmetatable({}, { __index=function(_,k) return k end })
function RegisterKeyBind() error('no keys any more') end
function W.esc() W.menu.inView=not W.menu.inView; W.ctrl.bShowMouseCursor=W.menu.inView; W.run(0.6) end
function LoopInGameThreadWithDelay(ms, fn) W.tick=fn; W.ms=ms; return 1 end
function W.run(s) for _=1, s*1000/W.ms do W.now = W.now + W.ms/1000; W.stepWalkers(W.ms/1000); if W.before then W.before() end W.tick() end end
function W.init(k)
  K = k
  local pawn = obj("BP_SGKMasterCharacter_C", { loc={X=0,Y=0,Z=0} })
  local ctrl = obj("BP_SGKController_C", { IsLocalController=function() return true end })
  W.pawn = pawn
  W.ctrl = ctrl; ctrl.bShowMouseCursor=false
  W.player = obj("BP_PlayerInventory_C", { owner=ctrl, SGKCharacter=pawn, InventoryOpen=false })
  function W.player:ClientCreateNotification(t) W.notes[#W.notes+1]=t.Message_2_7839810D4B82BA098B267494175BD032 end
  W.save = obj("BP_SaveSystem_C", { FirstLoadDone=true, Loading=false, SlotName=str("Save 1") })
  W.zone = obj("BP_BuildZone_C", { loc={X=500,Y=0,Z=0}, BuildZone={ IsValid=function() return true end, GetScaledBoxExtent=function() return {X=700,Y=700,Z=300} end } })
  W.menu = W.pauseMenu(W.menuRows or {{'RESUME','BP_MenuButton_Resume'},{'SETTINGS','BP_MenuButton_Settings'},{'SAVE','x'},{'QUIT','y'}}, W.wrapRows)
  W.bag = W.inv("Pockets", 3, 3, ctrl)
  function W.player:ServerMoveItem(a, b, rot, split, z)
    W.moves = W.moves + 1; if W.refuse then return end
    local f, fr, t, tr = a[K.slotInventory], a[K.slotIndex], b[K.slotInventory], b[K.slotIndex]
    local it = f.slots[fr][K.item]; local id, n = it[K.id]:ToString(), it[K.amount]
    local dst = t.slots[tr][K.item]
    if dst and dst[K.id]:ToString()==id then dst[K.amount]=dst[K.amount]+n; W.take(f, fr); return end
    if W.put(t, id, n, tr, rot) then W.take(f, fr) end
  end
  local rows, map = {}, {}
  for id, c in pairs(W.catalog) do rows[#rows+1] = { [K.itemName]=str(c[1]), [K.maxStack]=c[2], [K.allowStacking]=c[2]>1, Description_9_ABC=str(c[3] or "") , VendorDetails_7_X={SellPrice_1_Y=c[4] or 0, BuyPrice_2_Z=c[5] or 0} }; map[#map+1]={id,#rows-1} end
  local function prop(n, sub) return { GetFName=function() return str(n) end, GetInner=function() return { GetStruct=function() return sub end } end, GetStruct=function() return sub end } end
  local function struct(list) return { ForEachProperty=function(_, fn) for _,x in ipairs(list) do fn(x) end end } end
  W.class("BP_SGKGameInstance_C").ForEachProperty = struct({ prop("Other"), prop("CachedItemDetails", struct({ prop("Name_1"), prop("Description_9_ABC"), prop("VendorDetails_7_X", struct({ prop("SellPrice_1_Y"), prop("BuyPrice_2_Z") })) })) }).ForEachProperty
  obj("BP_SGKGameInstance_C", { CachedItemDetails=rows, CachedItemIDToDetailsIndex={ ForEach=function(_,fn) for _,m in ipairs(map) do fn({get=function() return str(m[1]) end},{get=function() return m[2] end}) end end } })
end
return W
