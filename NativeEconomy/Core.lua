local _, ns = ...
local E = {}
ns.economy = E
E.colors = {
    net={0.35,0.78,1}, gold={1,0.74,0.14}, inventory={0.10,0.85,0.73},
    bank={0.87,0.38,0.95}, auctions={0.50,0.90,0.25}, missing={0.62,0.62,0.62},
}
local function plain(v) return not (issecretvalue and issecretvalue(v)) end
function E.Number(v) return plain(v) and type(v)=="number" and v>=0 end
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
function E.Signed(v)
    if not plain(v) or type(v)~="number" then return "—" end
    return (v<0 and "-" or "+")..E.Money(math.abs(v))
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
    local _,priceAt,priceSource=E.Latest()
    if not q or q.id~=id or q.day~=day or q.priceAt~=priceAt or q.priceSource~=priceSource then
        local price=E.Price(id)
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

-- Only use quantities from the actual tooltip owner, not a character's
-- total inventory count or an unrelated auction.
local function TooltipStack(tooltip,id)
    local owner=tooltip.GetOwner and tooltip:GetOwner()
    for i=1,16 do
        if not owner then break end
        if owner.GetBagID and owner.GetID then
            local bag,slot=owner:GetBagID(),owner:GetID()
            if plain(bag) and type(bag)=="number" and E.Number(slot) and slot>=1 then
                local info=C_Container.GetContainerItemInfo(bag,slot)
                if E.Table(info) and E.Number(info.itemID) and info.itemID==id and E.Number(info.stackCount) then
                    return info.stackCount
                end
            end
        end
        if owner.GetRowData then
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
        tooltip:AddDoubleLine("7d median of daily lows",q.formatted,0.65,0.65,0.65,unpack(E.colors.gold))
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
    state.id=id
    local prices,at,source=E.Latest()
    if not prices then
        tooltip:AddLine("AH: no prices — scan from Economy",unpack(E.colors.missing))
        return
    end
    local now=time()
    local q=Quote(id,now)
    local color=q.price and E.colors.gold or E.colors.missing
    tooltip:AddDoubleLine("AH latest / unit",q.unit,0.85,0.75,0.42,unpack(color))
    local count=TooltipStack(tooltip,id)
    if count and count>1 then
        if count~=q.count then
            q.count=count
            q.label="AH latest / x"..count
            q.stack=q.price and E.Money(q.price*count) or q.unit
        end
        tooltip:AddDoubleLine(q.label,q.stack,0.85,0.75,0.42,unpack(color))
    end
    if now-at>7200 then tooltip:AddLine("AH snapshot older than 2 hours",0.9,0.5,0.2) end
    tooltip:AddLine(source.." · "..math.max(0,math.floor((now-at)/60)).."m old",0.55,0.55,0.55)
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

-- Appearance is applied at login; only NativeEconomy's own controls are skinned.
local modern
function E.Modern() return modern==true end
function E.DockMode()
    local mode=NativeEconomyDB and NativeEconomyDB.dock
    return (mode==1 or mode==3) and mode or 2
end
function E.DockTarget()
    local mode=E.DockMode()
    if mode==2 then return AuctionHouseFrame end
    if mode==3 then return ContainerFrameCombinedBags end
end
function E.SkinButton(b)
    if not modern then return end
    for _,r in ipairs({b:GetRegions()}) do
        if r:IsObjectType("Texture") then r:SetAlpha(0) end
    end
    local bg=b:CreateTexture(nil,"BACKGROUND")
    bg:SetAllPoints()
    local hover=b:CreateTexture(nil,"HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1,1,1,0.075)
    b.flatBackground=bg
    b:SetNormalFontObject(GameFontHighlightSmall)
    b:SetDisabledFontObject(GameFontDisableSmall)
    local function Enabled(self)
        local v=self:IsEnabled() and 0.14 or 0.09
        bg:SetColorTexture(v,v+0.01,v+0.02,1)
    end
    b:HookScript("OnEnable",Enabled)
    b:HookScript("OnDisable",Enabled)
    Enabled(b)
end
local function ModernPanel(f)
    if not modern then return end
    f.NineSlice:Hide()
    f.Bg:Hide()
    f.PortraitContainer:Hide()
    f:SetTitleOffsets(12,-30)
    f:SetTitleColor(CreateColor(0.85,0.87,0.89,1))
    local bg=f:CreateTexture(nil,"BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.065,0.07,0.08,0.99)
    local header=f:CreateTexture(nil,"ARTWORK")
    header:SetPoint("TOPLEFT",1,-1)
    header:SetPoint("TOPRIGHT",-1,-1)
    header:SetHeight(22)
    header:SetColorTexture(0.11,0.12,0.13,1)
    for _,edge in ipairs({"TOP","BOTTOM","LEFT","RIGHT"}) do
        local line=f:CreateTexture(nil,"BORDER")
        if edge=="TOP" or edge=="BOTTOM" then
            line:SetPoint(edge.."LEFT");line:SetPoint(edge.."RIGHT");line:SetHeight(1)
        else
            line:SetPoint("TOP"..edge);line:SetPoint("BOTTOM"..edge);line:SetWidth(1)
        end
        line:SetColorTexture(0.23,0.25,0.27,1)
    end
    local close=f.CloseButton
    E.SkinButton(close)
    close:ClearAllPoints()
    close:SetPoint("TOPRIGHT",-3,-3)
    close:SetSize(18,18)
    local x=close:CreateFontString(nil,"OVERLAY","GameFontHighlight")
    x:SetPoint("CENTER");x:SetText("×")
end

function E.Panel()
    local name="NativeEconomyFrame"
    local f=CreateFrame("Frame",name,UIParent,"PortraitFrameFlatTemplate")
    f:SetSize(1080,480)
    f:SetScale(math.min(1,(UIParent:GetWidth()-20)/1080,(UIParent:GetHeight()-30)/520))
    f:SetPoint("CENTER")
    f:SetClampedToScreen(true)
    f:SetMovable(E.DockMode()==1)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    E.Position(f)
    f:SetBorder("HeldBagLayout")
    f:SetPortraitTextureSizeAndOffset(36,-4,1)
    f:SetTitleOffsets(35,-24)
    f:SetPortraitToAsset(E.icon)
    -- Retain the bag palette, with a mostly opaque body for overlapping charts.
    if PANEL_BACKGROUND_COLOR then
        local r,g,b=PANEL_BACKGROUND_COLOR:GetRGB()
        f:SetBackgroundColor(CreateColor(r,g,b,0.97))
    end
    f:SetTitle("NativeEconomy")
    ModernPanel(f)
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
    E.SkinButton(b)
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
    local function Resize(scale,height)
        if f:GetScale()==scale and math.abs(f:GetHeight()-height)<0.01 then return end
        f:SetScale(scale)
        f:SetHeight(height)
        if f.geometryChanged then f.geometryChanged() end
    end
    local function Float(pos)
        docked=nil
        local scale=math.min(1,(UIParent:GetWidth()-20)/1080,(UIParent:GetHeight()-40)/520)
        if scale<=0 then return end
        Resize(scale,480)
        pos=pos or UIState().main
        local x=type(pos)=="table" and type(pos.x)=="number" and pos.x or 0
        local y=type(pos)=="table" and type(pos.y)=="number" and pos.y or 0
        f:ClearAllPoints()
        f:SetPoint("CENTER",UIParent,"CENTER",x/scale,y/scale)
    end
    local function Geometry()
        local mode=E.DockMode()
        local target=E.DockTarget()
        if not target then return end
        local factor=target:GetEffectiveScale()/UIParent:GetEffectiveScale()
        local left,right,top,bottom=target:GetLeft(),target:GetRight(),target:GetTop(),target:GetBottom()
        if not (left and right and top and bottom and factor>0) then return end
        left,right,top,bottom=left*factor,right*factor,top*factor,bottom*factor
        local width,height=UIParent:GetWidth(),top-bottom
        local function Fit(side)
            local space=side=="right" and width-right-16 or left-16
            local scale=math.min(1,factor,space/1080,height/360)
            if scale<0.58 then return end
            local lift=math.max(0,32*scale+4-bottom)
            if top+lift>UIParent:GetHeight()-4 then return end
            return scale,lift
        end
        local side=mode==2 and "right" or "left"
        local scale,lift=Fit(side)
        if not scale then side=side=="right" and "left" or "right";scale,lift=Fit(side) end
        if not scale then return end
        return target,side,scale,height/scale,lift,left,right,top
    end
    local function Dock(target,side,scale,height,lift)
        Resize(scale,height)
        f:ClearAllPoints()
        if side=="right" then f:SetPoint("TOPLEFT",target,"TOPRIGHT",8/scale,lift/scale)
        else f:SetPoint("TOPRIGHT",target,"TOPLEFT",-8/scale,lift/scale) end
        docked=target
    end
    local function Refresh(reset)
        if InCombatLockdown() or dragging then return end
        local floating=E.DockMode()==1
        f:SetMovable(floating)
        if not f:IsVisible() then return end
        if floating then
            if docked or reset then Float() end
            return
        end
        local anchor=E.DockTarget()
        if anchor and not hooked[anchor] then
            hooked[anchor]=true
            anchor:HookScript("OnSizeChanged",function() ns.refreshDock() end)
            anchor:HookScript("OnHide",function(self)
                if E.DockTarget()==self then f:Hide() end
            end)
        end
        local mode=E.DockMode()
        local target,side,scale,height,lift,left,right,top=Geometry()
        if target then
            lastGeometry[mode]={side=side,scale=scale,height=height,lift=lift,left=left,right=right,top=top}
        end
        if target and target:IsVisible() then
            Dock(target,side,scale,height,lift)
        elseif lastGeometry[mode] then
            local g=lastGeometry[mode]
            Resize(g.scale,g.height)
            f:ClearAllPoints()
            if g.side=="right" then
                f:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",(g.right+8)/g.scale,(g.top+g.lift)/g.scale)
            else
                f:SetPoint("TOPRIGHT",UIParent,"BOTTOMLEFT",(g.left-8)/g.scale,(g.top+g.lift)/g.scale)
            end
            docked=mode
        else
            -- A small screen can lack adjacent space. Stay locked and
            -- close with the selected target even in this fallback.
            Float()
            docked=mode
        end
    end
    function ns.closeDock(mode)
        if E.DockMode()==mode then f:Hide() end
    end
    function ns.refreshDock(reset)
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
    f:HookScript("OnShow",function() ns.refreshDock() end)
end
function E.PriceStatus()
    local _,at,source=E.Latest()
    if not at then return "|cff9e9e9eNo market prices loaded|r" end
    return source.." · "..date("%H:%M",at).." · "..math.max(0,math.floor((time()-at)/60)).."m old"
end
function E.ClearQuotes()
    quotes={}
    for _,state in pairs(tooltips) do state.pending=nil end
end
local function RefreshTooltips()
    for tooltip,state in pairs(tooltips) do
        if state.id and not tooltip:IsForbidden() and tooltip:IsVisible() then
            if tooltip.RebuildFromTooltipInfo then tooltip:RebuildFromTooltipInfo()
            else tooltip:Hide() end
        end
    end
end
-- Invalidate synchronously. Queue only visible views, one per frame.
function ns.pricesChanged(changed)
    local views={}
    if changed then
        views[1]=ns.wealthPricesChanged()
        views[#views+1]=ns.craftingRefresh(true)
    end
    views[#views+1]=ns.watchPricesChanged(changed)
    RefreshTooltips()
    if #views==0 then return end
    local i=0
    local function RefreshView()
        i=i+1
        if views[i+1] then C_Timer.After(0,RefreshView) end
        views[i]()
    end
    C_Timer.After(0,RefreshView)
end
function E.LoadDownloadedPrices()
    if InCombatLockdown() then return end
    UIState().reopenDashboard=true
    ReloadUI()
end
function E.Toggle()
    ns.openTab(0,true)
end
function NativeEconomy_Toggle() E.Toggle() end
function ns.initEconomy()
    modern=NativeEconomyDB and NativeEconomyDB.theme==2
    if type(NativeEconomyCharacterDB)~="table" then NativeEconomyCharacterDB={} end
    if type(NativeEconomyCharacterDB.options)~="table" then NativeEconomyCharacterDB.options={} end
    E.icon=C_AddOns.GetAddOnMetadata("NativeEconomy","IconTexture")
    E.ResolvePrices(E.Market())
    InstallTooltips()
    local state=UIState()
    if state.reopenDashboard then
        state.reopenDashboard=nil
        C_Timer.After(0,ns.openWealth)
    end
end
