-- Lua 5.1. Simulate native frame geometry, hooks and next-frame ordering.
local ns,queue,combat={},{}
C_Timer={After=function(_,fn) queue[#queue+1]=fn end}
function InCombatLockdown() return combat end
function hasanysecretvalues() return false end
function wipe(t) for k in pairs(t) do t[k]=nil end end
local function flush()
    while #queue>0 do table.remove(queue,1)() end
end
local function frame(left,right,top,bottom)
    local f={left=left,right=right,top=top,bottom=bottom,scale=1,height=top-bottom}
    function f:GetLeft() return self.left end
    function f:GetRight() return self.right end
    function f:GetTop() return self.top end
    function f:GetBottom() return self.bottom end
    function f:GetWidth() return self.right-self.left end
    function f:GetHeight() return self.height end
    function f:GetScale() return self.scale end
    f.GetEffectiveScale=f.GetScale
    function f:SetHeight(v) self.height=v end
    function f:SetScale(v) self.scale=v end
    function f:IsVisible() return self.shown end
    function f:SetPoint(...) self.anchor={...} end
    function f:ClearAllPoints() self.anchor=nil end
    function f:SetMovable(v) self.movable=v end
    function f:SetScript(k,fn) assert(not self[k],"duplicate hook");self[k]=fn end
    f.HookScript=f.SetScript
    return f
end
UIParent=frame(0,2000,980,0)
NativeEconomyDB={dock=2}
NativeEconomyCharacterDB={ui={lastTab=4,main={x=75,y=22}}}
for _,file in ipairs({"Core","Watchlist"}) do assert(loadfile("NativeEconomy/"..file..".lua"))("",ns) end
local f=frame(0,1080,480,0)
ns.economy.Position(f)
f.shown=true
f:OnShow();flush()
assert(not f.movable and f.anchor[1]=="CENTER")
local ah=frame(20,820,850,250)
AuctionHouseFrame=ah
ns.refreshDock();flush()
assert(f.anchor[2]==UIParent and f.anchor[1]=="TOPLEFT")
ah.shown=true
ns.refreshDock();flush()
assert(f.anchor[2]==ah and f.height==600)
ah.bottom=100
ah:OnSizeChanged();flush()
assert(f.height==750)
ah.left,ah.right=400,1600
ns.refreshDock();flush()
assert(f.anchor[1]=="CENTER" and not f.movable)
NativeEconomyDB.dock=3
local bag=frame(1450,1990,830,180)
ContainerFrameCombinedBags=bag
bag.shown=true
ns.refreshDock(true);flush()
assert(f.anchor[1]=="TOPRIGHT" and f.anchor[2]==bag)
NativeEconomyDB.dock=1
ns.refreshDock(true);flush()
assert(f.movable and f.anchor[4]==75 and f.anchor[5]==22)
UIParent.right=900
ns.refreshDock(true);flush()
assert(f.scale<1)
local opens=0
ns.openTab=function(tab) assert(tab==4);opens=opens+1 end
ns.openDock(3);flush()
assert(opens==0)
NativeEconomyDB.dock=2
ah:OnShow();ah:OnHide();flush()
assert(opens==0)
ah:OnShow();ns.openDock(2);flush()
assert(opens==1)
combat=true
ah:OnShow();flush()
assert(opens==1)
combat=false
ns.resumeDockOpen();flush()
assert(opens==2)
print("Docking geometry, switching, hidden parents, combat and event ordering passed")
