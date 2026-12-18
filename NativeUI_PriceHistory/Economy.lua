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
function E.Price(id)
    if not E.Number(id) then return end
    local prices,at,source=E.Latest()
    local p=prices and prices[id]
    if E.Number(p) and p>0 then return p,at,source end
end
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
    local db=NativeUIPriceEconomyDB
    return not db or not db.options or db.options[key]~=false
end

local medians={}
local function Median7(id)
    if medians[id]~=nil then return medians[id] or nil end
    local vals={}
    for _,sample in ipairs(E.History(id,false,7)) do
        if sample[2] then vals[#vals+1]=sample[2] end
    end
    if #vals==0 then medians[id]=false;return end
    table.sort(vals)
    local mid=math.floor(#vals/2)
    local v=#vals%2==0 and (vals[mid]+vals[mid+1])/2 or vals[mid+1]
    medians[id]=v
    return v
end
E.Median7=Median7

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
                and row.itemKey.itemID==id and E.Number(row.quantity) and row.auctionID then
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

local function AddPrices(tooltip,data)
    if not E.Enabled("tooltip") or InCombatLockdown() or
        (tooltip~=GameTooltip and tooltip~=ItemRefTooltip) then return end
    if tooltip.IsForbidden and tooltip:IsForbidden() then return end
    local id=TooltipItemID(tooltip,data)
    if not id then return end
    if not E.HasPrices() then
        tooltip:AddLine("AH: no prices — scan from Economy",unpack(E.colors.missing))
        return
    end
    local price=E.Price(id)
    local median=Median7(id)
    local priceColor=price and E.colors.gold or E.colors.missing
    tooltip:AddDoubleLine("AH latest / unit",price and E.Money(price) or "Not listed",0.85,0.75,0.42,unpack(priceColor))
    local count=TooltipStack(tooltip,id)
    if count and count>1 then
        tooltip:AddDoubleLine("AH latest / x"..count,price and E.Money(price*count) or "Not listed",0.85,0.75,0.42,unpack(priceColor))
    end
    if median then tooltip:AddDoubleLine("7d median of daily lows",E.Money(median),0.65,0.65,0.65,unpack(E.colors.gold)) end
    local _,at,source=E.Latest()
    if at and time()-at>7200 then
        tooltip:AddLine("AH snapshot older than 2 hours",0.9,0.5,0.2)
    end
    if source and at then tooltip:AddLine(source.." · "..math.max(0,math.floor((time()-at)/60)).."m old",0.55,0.55,0.55) end
end

local function InstallTooltips()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item,AddPrices)
        E.tooltipHook="postcall"
    else
        local hooked=false
        for _,tooltip in ipairs({GameTooltip,ItemRefTooltip}) do
            if tooltip.HasScript and tooltip:HasScript("OnTooltipSetItem") then
                tooltip:HookScript("OnTooltipSetItem",function(self) AddPrices(self) end)
                hooked=true
            end
        end
        E.tooltipHook=hooked and "legacy" or "unavailable"
    end
end

function E.Panel(name,title,key,width)
    local f=CreateFrame("Frame",name,UIParent,"PortraitFrameFlatTemplate")
    f:SetSize(width or 560,424)
    f:SetPoint("CENTER")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart",f.StartMoving)
    E.Position(f,key)
    f:SetBorder("HeldBagLayout")
    f:SetPortraitTextureSizeAndOffset(36,-4,1)
    f:SetTitleOffsets(35,-24)
    f:SetPortraitToAsset("Interface\\Icons\\INV_Misc_Coin_01")
    -- Retain the bag palette, with a mostly opaque body for overlapping charts.
    if PANEL_BACKGROUND_COLOR then
        local r,g,b=PANEL_BACKGROUND_COLOR:GetRGB()
        f:SetBackgroundColor(CreateColor(r,g,b,0.97))
    end
    f:SetTitle(title)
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
function E.RefreshSettings()
    if ns.wealthRefresh then ns.wealthRefresh() end
    if ns.craftingRefresh then ns.craftingRefresh() end
end


-- Shared window helpers. No feature tabs or automatic window navigation.
local function UIState()
    local db=NativeUIPriceEconomyDB
    if not db then return {} end
    db.ui=type(db.ui)=="table" and db.ui or {}
    return db.ui
end
function E.Position(f,key)
    local state=UIState()
    local pos=state[key]
    if type(pos)=="table" and type(pos.x)=="number" and type(pos.y)=="number" then
        f:ClearAllPoints()
        f:SetPoint("CENTER",UIParent,"CENTER",pos.x,pos.y)
    elseif key=="dashboard" and type(state.x)=="number" and type(state.y)=="number" then
        -- Preserve the previous unified window's position for the dashboard.
        f:ClearAllPoints()
        f:SetPoint("CENTER",UIParent,"CENTER",state.x,state.y)
    elseif key=="inspector" then
        f:ClearAllPoints()
        f:SetPoint("CENTER",UIParent,"CENTER",160,0)
    end
    f:SetScript("OnDragStop",function(self)
        self:StopMovingOrSizing()
        local x,y=self:GetCenter()
        if x and y then
            UIState()[key]={x=x-UIParent:GetWidth()/2,y=y-UIParent:GetHeight()/2}
        end
    end)
end
function E.PriceStatus()
    local _,at,source=E.Latest()
    if not at then return "|cff9e9e9eNo market prices loaded|r" end
    return source.." · "..date("%H:%M",at).." · "..math.max(0,math.floor((time()-at)/60)).."m old"
end
function ns.pricesChanged()
    medians={}
    if ns.wealthRefresh then ns.wealthRefresh() end
    if ns.craftingRefresh then ns.craftingRefresh() end
    ns.inspectorRefresh()
    ns.watchPricesChanged()
end
function E.LoadDownloadedPrices()
    if InCombatLockdown() then return end
    UIState().reopenDashboard=true
    ReloadUI()
end
function E.Toggle()
    if ns.toggleWealth then ns.toggleWealth() end
end
function NativeUI_ToggleEconomy() E.Toggle() end
function NativeUI_ToggleWealth() E.Toggle() end
function ns.initEconomy()
    if type(NativeUIPriceEconomyDB)~="table" then NativeUIPriceEconomyDB={} end
    if type(NativeUIPriceEconomyDB.options)~="table" then NativeUIPriceEconomyDB.options={} end
    InstallTooltips()
    local state=UIState()
    if state.reopenDashboard or state.reopen then
        state.reopenDashboard=nil;state.reopen=nil
        C_Timer.After(0,function() if ns.openWealth then ns.openWealth() end end)
    end
end
