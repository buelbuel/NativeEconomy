-- Lua 5.1. Exercise the real list builder and sort without rendering rows.
local ns={}
assert(loadfile("NativeEconomy/Core.lua"))("",ns)
local E=ns.economy
local function noop() end
local function frame()
    return setmetatable({scripts={}}, {__index=function() return noop end})
end
function CreateFrame()
    local f=frame()
    function f:SetScript(k,fn) self.scripts[k]=fn end
    f.HookScript=f.SetScript
    function f:SetText(s) self.text=s end
    function f:GetText() return self.text end
    function f:GetName() return "Test" end
    function f:IsVisible() return true end
    function f:CreateTexture() return frame() end
    function f:SetDataProvider(items) self.items=items end
    return f
end
local w=CreateFrame()
E.Panel=function() return w end
E.Text,E.Button=frame,frame
E.DefaultDays=function() return 7 end
E.Holdings,ns.dashboard=noop,noop
E.Enabled=function() return true end
function issecretvalue() return false end
InCombatLockdown=issecretvalue
function wipe(t) for k in pairs(t) do t[k]=nil end end
function time() return 1800010000 end
strlower=string.lower
PanelTemplates_TabResize,PanelTemplates_SetTab=noop,noop
ScrollUtil={InitScrollBoxListWithScrollBar=noop}
ScrollBoxConstants={}
CreateScrollBoxListLinearView=frame
function CreateDataProvider(items) return items end
C_Item={IsItemDataCachedByID=function() return true end}
NativeEconomyCharacterDB={favorites={}}
assert(loadfile("NativeEconomy/Inspector.lua"))("",ns)
E.ItemInfo=function(id) return "Test "..id,123 end
E.Inspector=frame
assert(loadfile("NativeEconomy/Watchlist.lua"))("",ns)
E.transactions={}
for i=1,10000 do
    E.transactions[i]={at=time()-10001+i,kind="Bought",id=i%1000+1,amount=i,quantity=2}
end
local function history(query)
    ns.openTab(4,false,query)
    return w.scroll.items
end
assert(#history("999")==10 and #history("test 999")==10)
assert(#history("|Hitem:999:0|h[Test]|h")==10 and #history("absent")==0)
local function amount()
    local row=w.scroll.items[1]
    return (row.transaction or row).amount
end
assert(#history("")==10000 and amount()==10000)
w.headers[5].scripts.OnClick()
assert(amount()==1)
ns.openTab(1,false,"unchanged")
ns.openTab(4)
assert(w.search.box.text=="" and #w.scroll.items==10000)
ns.openTab(1)
assert(w.search.box.text=="unchanged")
print("History filters, ordering and per-tab queries passed")
if arg[1]=="bench" then
    for _,q in ipairs({"999","Test 999",""}) do
        history(q)
        local ms,kb={},{}
        for i=1,9 do
            collectgarbage("collect");collectgarbage("stop")
            local before,start=collectgarbage("count"),os.clock()
            history(q)
            ms[i],kb[i]=(os.clock()-start)*1000,collectgarbage("count")-before
            collectgarbage("restart")
        end
        table.sort(ms);table.sort(kb)
        print(string.format("%q  %d rows  %.2f ms  %.1f KiB allocated",q,#w.scroll.items,ms[5],kb[5]))
    end
end
