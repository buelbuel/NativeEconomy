local _, ns = ...
local E = {}
ns.economy = E
-- NativeSuite Modern tokens; keep in sync with docs/ui-style.md.
E.modern = {
    surface = {22/255, 23/255, 25/255, 1},
    border = {8/255, 9/255, 11/255, 1},
    header = {32/255, 34/255, 38/255, 1},
    control = {38/255, 40/255, 45/255, 1},
    input = {16/255, 17/255, 20/255, 1},
    text = {230/255, 232/255, 235/255, 1},
    muted = {169/255, 173/255, 179/255, 1},
    accent = {212/255, 184/255, 120/255, 1},
}
E.colors = {
    net={.58,.81,.77}, gold={.94,.76,.41}, inventory={.55,.8,.71},
    bank={.76,.66,.82}, auctions={.64,.8,.55}, missing={0.62,0.62,0.62},
}
local function plain(v) return not (issecretvalue and issecretvalue(v)) end
function E.Number(v) return plain(v) and type(v)=="number" and v>=0 and v<math.huge end
function E.Table(v) return plain(v) and type(v)=="table" and not issecrettable(v) end
function E.Money(v, compact)
    if not E.Number(v) then return "—" end
    v=math.floor(v+0.5)
    local g,s,c=math.floor(v/10000),math.floor(v/100)%100,v%100
    local gold="|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t"
    local silver="|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t"
    local copper="|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t"
    if compact then
        local out={}
        if g>0 then out[#out+1]=g..gold end
        if s>0 then out[#out+1]=s..silver end
        if c>0 or #out==0 then out[#out+1]=c..copper end
        return table.concat(out," ")
    end
    if g>0 then return string.format("%d%s %02d%s %02d%s",g,gold,s,silver,c,copper) end
    if s>0 then return string.format("%d%s %02d%s",s,silver,c,copper) end
    return c..copper
end
function E.Signed(v,compact)
    if not plain(v) or type(v)~="number" then return "—" end
    local text=(v<0 and "-" or "+")..E.Money(math.abs(v),compact)
    if NativeEconomyDB.appearance=="modern" and v~=0 then return (v<0 and "|cffdb9292" or "|cff91c6a0")..text.."|r" end
    return text
end
function E.Enabled(key)
    local db=NativeEconomyCharacterDB
    return not db or not db.options or db.options[key]~=false
end

-- Two native item tooltips share a bounded cache with the inspector.
local quotes={}
local function Age(at,daily)
    if daily then
        local days=math.floor(time()/86400)-math.floor(at/86400)
        if days==0 then return "today (UTC day)" end
        return date("!%d %b UTC",at).." · "..days.."d old"
    end
    local minutes=math.max(0,math.floor((time()-at)/60))
    if minutes<60 then return minutes.."m old" end
    if minutes<1440 then return math.floor(minutes/60).."h "..(minutes%60).."m old" end
    return math.floor(minutes/1440).."d "..(math.floor(minutes/60)%24).."h old"
end

-- Mixed estimates report their oldest input once, at its recorded precision.
function E.IncludePrice(info,at,lastKnown,daily)
    if at and (not info.oldest or at<info.oldest) then
        info.oldest,info.daily=at,daily
    end
    if lastKnown then info.lastKnown=true end
end
function E.EstimateNote(info)
    if not info or not info.oldest then return E.PriceStatus() end
    return (info.lastKnown and "Last-known estimates · oldest " or "Oldest price · ")..Age(info.oldest,info.daily)
end

local function Quote(id,now)
    local slot=id%128
    local q=quotes[slot]
    local day=math.floor(now/86400)
    local price,priceAt,priceSource=E.PriceInfo(id)
    if not q or q.id~=id or q.day~=day or q.priceAt~=priceAt or q.priceSource~=priceSource or q.price~=price then
        q={id=id,day=day,priceAt=priceAt,priceSource=priceSource,
            price=price,unit=E.Money(price)}
        quotes[slot]=q
    end
    return q
end

function E.Median(points)
    if #points==0 then return end
    if not points.median then
        local values={}
        for i,p in ipairs(points) do values[i]=p.price end
        table.sort(values)
        local mid=math.floor(#values/2)
        points.median=#values%2==0 and (values[mid]+values[mid+1])/2 or values[mid+1]
    end
    return points.median
end

function E.Median7(id)
    local q=Quote(id,time())
    if q.median~=nil then return q.median or nil end
    q.median=E.Median(E.History(id,false,7)) or false
    if not q.median then return end
    q.formatted=E.Money(q.median)
    return q.median
end

local function TooltipItemID(tooltip,data)
    if E.Table(data) and E.Number(data.id) and data.id>0 then return data.id end
    if tooltip.GetItem then
        local _,link=tooltip:GetItem()
        if plain(link) and type(link)=="string" then
            return tonumber(link:match("item:(%d+)"))
        end
    end
end

-- Prefer Blizzard's actual tooltip target over an aggregate inventory count.
local function BagStack(bag,slot,id)
    if not plain(bag) or type(bag)~="number" or not E.Number(slot) or slot<1 then return end
    local info=C_Container.GetContainerItemInfo(bag,slot)
    if not E.Table(info) or not E.Number(info.itemID) or info.itemID~=id or not E.Number(info.stackCount) then return end
    local location
    if bag>=0 and bag<=NUM_TOTAL_BAG_FRAMES and E.Enabled("selling") then
        location=ItemLocation:CreateFromBagAndSlot(bag,slot)
    end
    return info.stackCount,location,info
end
local function TooltipStack(tooltip,id)
    local owner=tooltip:GetOwner()
    if owner and owner:IsForbidden() then return end
    if owner and owner.neListing then return owner:neListing(id) end
    local ah=AuctionHouseFrame
    if ah and ah:IsShown() then
        local sell=ah.CommoditiesSellFrame
        if not sell or not sell:IsShown() then sell=ah.ItemSellFrame end
        if owner and sell and sell:IsShown() and sell.ItemDisplay and
            (owner==sell.ItemDisplay or owner==sell.ItemDisplay.ItemButton) then
            local item=sell:GetItem()
            if item and item:IsValid() then
                local itemID=C_Item.GetItemID(item)
                if E.Number(itemID) and itemID==id then return sell:GetQuantity(),item end
            end
        end
    end
    local primary=tooltip:GetPrimaryTooltipInfo()
    if E.Table(primary) and plain(primary.getterName) and E.Table(primary.getterArgs) then
        if primary.getterName=="GetBagItem" then
            return BagStack(primary.getterArgs[1],primary.getterArgs[2],id)
        elseif primary.getterName=="GetInventoryItem" and plain(primary.getterArgs[1])
            and primary.getterArgs[1]=="player" then
            return 1,nil,nil,true
        end
    end
    for i=1,16 do
        if not owner then break end
        if owner.GetBagID and owner.GetID then
            return BagStack(owner:GetBagID(),owner:GetID(),id)
        elseif owner.GetRowData then
            local row=owner:GetRowData()
            if E.Table(row) and E.Table(row.itemKey) and E.Number(row.itemKey.itemID)
                and row.itemKey.itemID==id and E.Number(row.quantity) and E.Number(row.auctionID) then
                return row.quantity
            end
        end
        owner=owner.GetParent and owner:GetParent()
    end
end

function E.Value(label, value, color)
    label:SetText(E.Money(value))
    label:SetTextColor(unpack(value and color or E.colors.missing))
end

local tooltips={}
local function AddMedian(tooltip,q)
    if q.formatted then
        tooltip:AddDoubleLine(q.price and "7d median of recorded asks" or "Historical · 7d median",q.formatted,0.65,0.65,0.65,unpack(E.colors.gold))
    end
end

local function AddPrices(tooltip,data)
    local state=tooltips[tooltip]
    if not state or state.id or not E.Enabled("tooltip") or InCombatLockdown()
        or tooltip:IsForbidden() or not E.Table(data) then return end
    local primary=tooltip:GetPrimaryTooltipData()
    if not E.Table(primary) or data~=primary then return end
    local id=TooltipItemID(tooltip,data)
    if not id then return end
    local now=time()
    local q=Quote(id,now)
    local at=q.priceAt
    state.id=id
    local count,location,info,bound=TooltipStack(tooltip,id)
    if not E.Number(count) or count<1 then count=1 end
    if at then
        local color=q.price and E.colors.gold or E.colors.missing
        tooltip:AddDoubleLine("AH / unit",q.unit,0.85,0.75,0.42,unpack(color))
        if count>1 and q.price then
            if count~=q.count then
                q.count=count
                q.label="AH / ×"..count
                q.stack=E.Money(q.price*count)
            end
            tooltip:AddDoubleLine(q.label,q.stack,0.85,0.75,0.42,unpack(color))
        end
        tooltip:AddLine(E.PriceStatus(id),.78,.72,.56)
    else
        tooltip:AddLine(E.PriceIssue(id),unpack(E.colors.missing))
    end
    E.AddSelling(tooltip,id,count,q.price,data,location,info,bound)
    state.pending=q.median==nil
    if not state.pending then
        AddMedian(tooltip,q)
    elseif not state.queued then
        state.queued=true
        C_Timer.After(0,state.complete)
    end
end

local function InstallTooltips()
    for _,tooltip in ipairs({GameTooltip,ItemRefTooltip,E.Tooltip()}) do
        local state={}
        tooltips[tooltip]=state
        tooltip:HookScript("OnTooltipCleared",function() state.id,state.pending=nil,nil end)
        -- Several items may pass under the mouse in one frame. Only decode
        -- the last one if this tooltip is still displaying it.
        state.complete=function()
            state.queued=false
            local id=state.id
            if not id or not state.pending or not E.Enabled("tooltip") or InCombatLockdown() or tooltip:IsForbidden()
                or not tooltip:IsVisible() then return end
            local data=tooltip:GetPrimaryTooltipData()
            if E.Table(data) and TooltipItemID(tooltip,data)==id and E.Median7(id) then
                AddMedian(tooltip,quotes[id%128])
                tooltip:Show()
            end
        end
    end
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item,AddPrices)
end

function E.DockMode()
    local mode=NativeEconomyDB and NativeEconomyDB.dock
    return (mode==1 or mode==3) and mode or 2
end
function E.DockTarget()
    local mode=E.DockMode()
    if mode==2 then return AuctionHouseFrame end
    if mode==3 then return ContainerFrameCombinedBags end
end
function E.Panel()
    local name="NativeEconomyFrame"
    local f=CreateFrame("Frame",name,UIParent,"PortraitFrameFlatTemplate")
    f:SetSize(1080,480)
    f:SetScale(math.min(1,(UIParent:GetWidth()-20)/1080,(UIParent:GetHeight()-30)/520))
    f:SetPoint("CENTER")
    f:SetClampedToScreen(true)
    f:SetClampRectInsets(-4,4,4,-32)
    f:SetMovable(E.DockMode()==1)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    E.Position(f)
    f:SetBorder("HeldBagLayout")
    f:SetPortraitTextureSizeAndOffset(36,-4,1)
    f:SetTitleOffsets(35,-195)
    f:SetPortraitToAsset(E.icon)
    f:SetTitle("NativeEconomy")
    f.CloseButton:SetScript("OnClick",function() f:Hide() end)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetToplevel(true)
    f:HookScript("OnMouseDown",function(self) self:Raise() end)
    f:HookScript("OnShow",function(self) self:Raise() end)
    tinsert(UISpecialFrames,name)
    f:Hide()
    return f
end
function E.Text(parent,template,x,y,width)
    local f=parent:CreateFontString(nil,"OVERLAY",template or "GameFontHighlightSmall")
    f:SetPoint("TOPLEFT",x,y)
    f:SetWidth(width)
    f:SetJustifyH("LEFT")
    f:SetWordWrap(true)
    return f
end
function E.Button(parent,label,x,y,width,click,point,primary,segment)
    local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    b.primary,b.segment=primary,segment
    b:SetSize(width,22)
    b:SetPoint(point or "TOPLEFT",x,y)
    b:SetText(label)
    b:SetScript("OnClick",click)
    E.StyleControl(b,"button")
    return b
end
local function UIState()
    local db=NativeEconomyCharacterDB
    if not db then return {} end
    db.ui=type(db.ui)=="table" and db.ui or {}
    return db.ui
end
-- Store the floating center in UIParent units. Docking never moves the
-- target frame and does not change the persisted floating position.
function E.Width() return math.max(1040,math.min(1400,tonumber(NativeEconomyDB.width) or 1080)) end
function E.Scale() return math.max(60,math.min(125,tonumber(NativeEconomyDB.scale) or 100))/100 end
function E.Side()
    local side=NativeEconomyDB["side"..E.DockMode()]
    if side==1 or side==2 then return side end
    return E.DockMode()==3 and 1 or 2
end
function E.Position(f)
    local dragging,queued
    local hooked={}
    local function Resize(scale,height)
        local width=E.Width()
        if f:GetWidth()==width and f:GetScale()==scale and math.abs(f:GetHeight()-height)<.01 then return end
        f:SetScale(scale)
        f:SetSize(width,height)
        if f.geometryChanged then f.geometryChanged() end
    end
    local function Float(fallback)
        f.docked=false
        f:SetMovable(true)
        f.fallback:SetShown(fallback)
        local scale=math.min(E.Scale(),(UIParent:GetWidth()-20)/E.Width(),(UIParent:GetHeight()-40)/520)
        Resize(scale,480)
        local pos=UIState().main
        local x=type(pos)=="table" and tonumber(pos.x) or 0
        local y=type(pos)=="table" and tonumber(pos.y) or 0
        f:ClearAllPoints()
        f:SetPoint("CENTER",UIParent,"CENTER",x/scale,y/scale)
    end
    local function Refresh()
        queued=nil
        if InCombatLockdown() or dragging then return end
        if not f:IsVisible() then
            if f.docked then Float(false) end
            return
        end
        local target=E.DockTarget()
        if not target or not target:IsVisible() then Float(false);return end
        if not hooked[target] then
            hooked[target]=true
            local function Changed()
                if target==E.DockTarget() and f:IsVisible() then ns.refreshDock() end
            end
            if E.DockMode()==2 then
                target:HookScript("OnHide",function() ns.closeDock(2) end)
                target:HookScript("OnShow",function() ns.openDock(2) end)
            end
            target:HookScript("OnSizeChanged",Changed)
            for _,method in ipairs({"SetScale","SetPoint","StopMovingOrSizing","SetParent"}) do
                hooksecurefunc(target,method,Changed)
            end
        end
        local left,right,top,bottom=target:GetLeft(),target:GetRight(),target:GetTop(),target:GetBottom()
        local factor=target:GetEffectiveScale()/UIParent:GetEffectiveScale()
        if hasanysecretvalues(left,right,top,bottom,factor) or not (left and right and top and bottom) then Float(true);return end
        local scale=E.Scale()
        local east=E.Side()==2
        local space=east and UIParent:GetWidth()-right*factor or left*factor
        -- The native tabs extend below the panel. Include them in the fit.
        local height=(top-bottom)*factor/scale-28
        if space<E.Width()*scale+14 or height<360 or bottom*factor<4*scale or top*factor>UIParent:GetHeight()-4*scale then
            Float(true);return
        end
        f.docked=true
        f:SetMovable(false)
        f.fallback:Hide()
        Resize(scale,height)
        f:ClearAllPoints()
        f:SetPoint(east and "TOPLEFT" or "TOPRIGHT",target,east and "TOPRIGHT" or "TOPLEFT",(east and 8 or -8)/scale,0)
    end
    function ns.refreshDock()
        if queued or (not f:IsVisible() and not f.docked) then return end
        queued=true
        C_Timer.After(0,Refresh)
    end
    f.fallback=E.Text(f,"GameFontDisableSmall",0,0,180)
    f.fallback:ClearAllPoints()
    f.fallback:SetPoint("TOPRIGHT",-32,-6)
    f.fallback:SetJustifyH("RIGHT")
    f.fallback:SetText("Floating · insufficient space")
    Float(false)
    f:SetScript("OnDragStart",function(self)
        if self.docked or InCombatLockdown() then return end
        dragging=true
        self:StartMoving()
    end)
    f:SetScript("OnDragStop",function(self)
        if not dragging then return end
        self:StopMovingOrSizing()
        dragging=nil
        local factor=self:GetEffectiveScale()/UIParent:GetEffectiveScale()
        local x,y=self:GetCenter()
        if x and y and not self.docked then
            UIState().main={x=x*factor-UIParent:GetWidth()/2,y=y*factor-UIParent:GetHeight()/2}
        end
        ns.refreshDock()
    end)
    f:HookScript("OnHide",function(self)
        if dragging then self:StopMovingOrSizing();dragging=nil end
        if self.docked and not InCombatLockdown() then Float(false) end
    end)
    f:HookScript("OnShow",ns.refreshDock)
end
function E.PriceStatus(id)
    local _,at,source,lastKnown,daily=E.PriceInfo(id)
    if not at then return E.PriceIssue(id) end
    return (lastKnown and "Last known · " or "")..source.." · "..Age(at,daily)
end
function E.ClearQuotes()
    quotes={}
    for _,state in pairs(tooltips) do state.pending=nil end
end
local function RefreshTooltips(batch)
    for tooltip,state in pairs(tooltips) do
        if not tooltip:IsForbidden() and tooltip:IsVisible() then
            local owner=tooltip:GetOwner()
            local custom=owner and not owner:IsForbidden() and owner.neRefresh
            local id=state.id
            if custom and not id then
                local item=owner.GetElementData and owner:GetElementData()
                id=item and item.id or owner:GetParent().itemID
            end
            if batch.tooltips or batch.all or batch.items[id]~=nil or (batch.ownedTooltip and custom==E.OwnedTooltip) then
                if custom and not InCombatLockdown() then owner:neRefresh()
                elseif state.id then tooltip:RebuildFromTooltipInfo() end
            end
        end
    end
end

-- Detach before painting. Expiry during a lookup can queue another batch.
local pending,painting
local function FlushViews()
    local batch=pending
    pending=nil
    if batch.wealth then batch.wealth(batch.geometry) end
    if batch.crafting then ns.refreshRecipes(batch.crafting) end
    painting=batch
    ns.refreshWindow(batch)
    painting=nil
    RefreshTooltips(batch)
end
function ns.queueViews()
    if not pending then
        pending={items={}}
        C_Timer.After(0,FlushViews)
    end
    return pending
end
function E.RefreshOwnedTooltip()
    local batch=painting or ns.queueViews()
    batch.ownedTooltip=true
end
function E.RefreshTooltips()
    ns.queueViews().tooltips=true
end
function ns.pricesChanged(changed)
    local batch=ns.queueViews()
    batch.all=true
    if changed then
        batch.reprice=true
        batch.wealth=ns.wealthPricesChanged()
        batch.crafting=true
        ns.invalidateRecipes()
    end
end
function ns.itemPriceChanged(id,coverageChanged)
    local batch=ns.queueViews()
    batch.items[id]=true
    quotes[id%128]=nil
    ns.invalidateRecipes(id,batch)
    -- An unchanged amount can still change the oldest contributing price.
    batch.wealth=ns.wealthPricesChanged(id,coverageChanged) or batch.wealth
end
function E.LoadDownloadedPrices()
    if InCombatLockdown() then return end
    UIState().reopenDashboard=true
    ReloadUI()
end
function NativeEconomy_Toggle() E.Toggle() end
function ns.initEconomy()
    if type(NativeEconomyCharacterDB)~="table" then NativeEconomyCharacterDB={} end
    if type(NativeEconomyCharacterDB.options)~="table" then NativeEconomyCharacterDB.options={} end
    local db=NativeEconomyCharacterDB
    if not E.Number(db.lastScanAttempt) or db.lastScanAttempt>time() then db.lastScanAttempt=nil end
    local days=db.watchPeriod
    if days~=1 and days~=7 and days~=30 and days~=90 then db.watchPeriod=nil end
    E.icon=C_AddOns.GetAddOnMetadata("NativeEconomy","IconTexture")
    E.ResolvePrices(E.Market())
    ns.applyAppearance()
    InstallTooltips()
    local state=UIState()
    if state.reopenDashboard then
        state.reopenDashboard=nil
        C_Timer.After(0,ns.openWealth)
    end
end
