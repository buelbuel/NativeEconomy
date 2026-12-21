local _, ns = ...
local E = {}
ns.economy = E
E.colors = {
    net={0.35,0.78,1}, gold={1,0.74,0.14}, inventory={0.10,0.85,0.73},
    bank={0.87,0.38,0.95}, auctions={0.50,0.90,0.25}, missing={0.62,0.62,0.62},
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
    return (v<0 and "-" or "+")..E.Money(math.abs(v),compact)
end
function E.Enabled(key)
    local db=NativeEconomyCharacterDB
    return not db or not db.options or db.options[key]~=false
end

-- Two native item tooltips share a bounded cache with the inspector.
local quotes={}
local function Quote(id,now)
    local slot=id%128
    local q=quotes[slot]
    local day=math.floor(now/86400)
    local price,priceAt,priceSource=E.PriceInfo(id)
    if not q or q.id~=id or q.day~=day or q.priceAt~=priceAt or q.priceSource~=priceSource or q.price~=price then
        q={id=id,day=day,priceAt=priceAt,priceSource=priceSource,
            price=price,unit=price and E.Money(price) or "Not listed"}
        quotes[slot]=q
    end
    return q
end

function E.Median7(id)
    local q=Quote(id,time())
    if q.median~=nil then return q.median or nil end
    local vals={}
    for _,sample in ipairs(E.History(id,false,7)) do
        if sample.price then vals[#vals+1]=sample.price end
    end
    if #vals==0 then q.median=false;return end
    table.sort(vals)
    local mid=math.floor(#vals/2)
    q.median=#vals%2==0 and (vals[mid]+vals[mid+1])/2 or vals[mid+1]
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
        tooltip:AddDoubleLine(q.price and "7d median of daily lows" or "Historical · 7d median",q.formatted,0.65,0.65,0.65,unpack(E.colors.gold))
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
    local at,source=q.priceAt,q.priceSource
    state.id=id
    local count,location,info,bound=TooltipStack(tooltip,id)
    if not E.Number(count) or count<1 then count=1 end
    if at then
        local color=q.price and E.colors.gold or E.colors.missing
        tooltip:AddDoubleLine("AH latest / unit",q.unit,0.85,0.75,0.42,unpack(color))
        if count>1 and q.price then
            if count~=q.count then
                q.count=count
                q.label="AH latest / ×"..count
                q.stack=E.Money(q.price*count)
            end
            tooltip:AddDoubleLine(q.label,q.stack,0.85,0.75,0.42,unpack(color))
        end
        if now-at>7200 then tooltip:AddLine("AH snapshot older than 2 hours",0.9,0.5,0.2) end
        tooltip:AddLine(source.." · "..math.max(0,math.floor((now-at)/60)).."m old",0.55,0.55,0.55)
    elseif not E.Enabled("selling") then
        tooltip:AddLine("AH: no prices — scan from Economy",unpack(E.colors.missing))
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
    for _,tooltip in ipairs({GameTooltip,ItemRefTooltip}) do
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
function E.StyleRow(row,item)
    local odd=item.index%2==1
    if NativeEconomyDB.appearance=="modern" then
        row.stripe:SetColorTexture(.16,.36,.48,odd and .26 or .09)
        row.selected:SetColorTexture(.13,.72,.92,.35)
    else
        row.stripe:SetAtlas(odd and "auctionhouse-rowstripe-1" or "auctionhouse-rowstripe-2")
        row.selected:SetAtlas("auctionhouse-ui-row-select")
    end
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
    f:SetTitleOffsets(35,-24)
    f:SetPortraitToAsset(E.icon)
    local accent=f:CreateTexture(nil,"ARTWORK")
    accent:SetPoint("TOPLEFT",12,-32)
    accent:SetPoint("TOPRIGHT",-12,-32)
    accent:SetHeight(2)
    accent:SetColorTexture(.28,.64,.78,1)
    function ns.applyAppearance()
        local modern=NativeEconomyDB.appearance=="modern"
        accent:SetShown(modern)
        if f.scroll and f.list:IsVisible() then f.scroll:ForEachFrame(E.StyleRow) end
        if f.detail then f.detail.plot:Style(modern) end
        if ns.styleDashboard then ns.styleDashboard(modern) end
        if modern then
            f:SetBackgroundColor(CreateColor(.035,.07,.10,.98))
        elseif PANEL_BACKGROUND_COLOR then
            local r,g,b=PANEL_BACKGROUND_COLOR:GetRGB()
            f:SetBackgroundColor(CreateColor(r,g,b,.97))
        end
    end
    ns.applyAppearance()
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
function E.Button(parent,label,x,y,width,click,point)
    local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    b:SetSize(width,22)
    b:SetPoint(point or "TOPLEFT",x,y)
    b:SetText(label)
    b:SetScript("OnClick",click)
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
function E.Position(f)
    local dragging,docked,queued,resetPending
    local hooked={}
    local lastGeometry={}
    local function Resize(scale,height,narrow)
        local width=narrow and 640 or 1080
        if f:GetWidth()==width and f:GetScale()==scale and math.abs(f:GetHeight()-height)<0.01 then return end
        f:SetScale(scale)
        f.narrow=narrow
        f:SetSize(width,height)
        if f.geometryChanged then f.geometryChanged() end
    end
    local function Float()
        docked=nil
        local width,height=UIParent:GetWidth()-20,UIParent:GetHeight()-40
        local wide=math.min(1,width/1080,height/520)
        local stacked=math.min(1,width/640,height/640)
        local narrow=wide<.8 and stacked>wide
        local scale=narrow and stacked or wide
        if scale<=0 then return end
        Resize(scale,narrow and 600 or 480,narrow)
        local pos=UIState().main
        local x=type(pos)=="table" and type(pos.x)=="number" and pos.x or 0
        local y=type(pos)=="table" and type(pos.y)=="number" and pos.y or 0
        f:ClearAllPoints()
        f:SetPoint("CENTER",UIParent,"CENTER",x/scale,y/scale)
    end
    local function Geometry(target,mode)
        if not target then return end
        local factor=target:GetEffectiveScale()/UIParent:GetEffectiveScale()
        local left,right,top,bottom=target:GetLeft(),target:GetRight(),target:GetTop(),target:GetBottom()
        if hasanysecretvalues(left,right,top,bottom,factor) or not (left and right and top and bottom and factor>0) then return end
        left,right,top,bottom=left*factor,right*factor,top*factor,bottom*factor
        local width,screen=UIParent:GetWidth(),UIParent:GetHeight()
        local height=top-bottom
        if height<=0 then return end
        local function Fit(side)
            local space=side=="right" and width-right-16 or left-16
            -- Preserve text size by stacking the list above the chart before
            -- shrinking a wide panel. Short targets may extend vertically.
            local wide=math.min(1,factor,space/1080,(screen-8)/392)
            local stacked=math.min(1,factor,space/640,(screen-8)/592)
            local narrow=wide<.8 and stacked>wide
            local scale=narrow and stacked or wide
            if scale<.60 then return end
            local h=math.min(screen-8-32*scale,math.max(height,(narrow and 560 or 360)*scale))
            local y=math.min(screen-4,math.max(top,h+32*scale+4))
            return {side=side,scale=scale,narrow=narrow,height=h/scale,lift=y-top,left=left,right=right,top=top}
        end
        local preferred=mode==2 and "right" or "left"
        local first=Fit(preferred)
        if first and first.scale>=.8 and not first.narrow then return first end
        local other=Fit(preferred=="right" and "left" or "right")
        if not first or other and (other.scale>first.scale or other.scale==first.scale and not other.narrow) then return other end
        return first
    end
    local function Refresh(reset)
        if InCombatLockdown() or dragging or not f:IsVisible() then return end
        local mode=E.DockMode()
        f:SetMovable(mode==1)
        if mode==1 then
            if docked or reset then Float() end
            return
        end
        local target=E.DockTarget()
        if target and not hooked[target] then
            hooked[target]=true
            if mode==2 then
                target:HookScript("OnHide",function() ns.closeDock(2) end)
                target:HookScript("OnShow",function() ns.openDock(2) end)
            end
            target:HookScript("OnSizeChanged",function(self)
                if f:IsVisible() and E.DockTarget()==self then ns.refreshDock() end
            end)
        end
        local visible=target and target:IsVisible()
        local g=Geometry(target,mode)
        if g then lastGeometry[mode]=g
        elseif not visible then g=lastGeometry[mode] end
        if not g then
            Float()
        else
            Resize(g.scale,g.height,g.narrow)
            f:ClearAllPoints()
            local right=g.side=="right"
            local point=right and "TOPLEFT" or "TOPRIGHT"
            if visible then
                f:SetPoint(point,target,right and "TOPRIGHT" or "TOPLEFT",(right and 8 or -8)/g.scale,g.lift/g.scale)
            else
                local x=right and g.right+8 or g.left-8
                f:SetPoint(point,UIParent,"BOTTOMLEFT",x/g.scale,(g.top+g.lift)/g.scale)
            end
        end
        docked=true
    end
    function ns.refreshDock(reset)
        if reset then wipe(lastGeometry) end
        if not f:IsVisible() then return end
        resetPending=resetPending or reset
        if queued then return end
        queued=true
        C_Timer.After(0,function()
            queued=false
            local r=resetPending
            resetPending=nil
            Refresh(r)
        end)
    end
    Float()
    f:SetScript("OnDragStart",function(self)
        if E.DockMode()~=1 or InCombatLockdown() then return end
        dragging=true
        self:StartMoving()
    end)
    f:SetScript("OnDragStop",function(self)
        if not dragging then return end
        self:StopMovingOrSizing()
        dragging=nil
        local factor=self:GetEffectiveScale()/UIParent:GetEffectiveScale()
        local x,y=self:GetCenter()
        if x and y and E.DockMode()==1 then
            UIState().main={x=x*factor-UIParent:GetWidth()/2,y=y*factor-UIParent:GetHeight()/2}
        end
        if E.DockMode()~=1 then ns.refreshDock() end
    end)
    f:HookScript("OnHide",function(self)
        if dragging then self:StopMovingOrSizing();dragging=nil end
    end)
    f:HookScript("OnShow",function() ns.refreshDock(E.DockMode()==1) end)
end
function E.PriceStatus(id)
    local _,at,source=E.PriceInfo(id)
    if not at and E.HasPrices() then return "AH searches · partial coverage" end
    if not at then return "|cff9e9e9eNo market prices loaded|r" end
    return source.." · "..date("%H:%M",at).." · "..math.max(0,math.floor((time()-at)/60)).."m old"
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
function ns.itemPriceChanged(id,old,new,coverageChanged)
    local batch=ns.queueViews()
    -- A timestamp-only update still affects the inspector and tooltip.
    batch.items[id]=batch.items[id] or old~=new
    if old~=new then
        local refresh=ns.wealthPricesChanged(id,old,new,coverageChanged)
        batch.wealth=refresh or batch.wealth
        ns.invalidateRecipes(id,batch)
    end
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
    InstallTooltips()
    local state=UIState()
    if state.reopenDashboard then
        state.reopenDashboard=nil
        C_Timer.After(0,ns.openWealth)
    end
end
