local _, ns = ...
local E = {}
ns.economy = E
local function plain(v) return not (issecretvalue and issecretvalue(v)) end
function E.Number(v) return plain(v) and type(v)=="number" and v>=0 end
function E.Table(v) return type(v)=="table" and not (issecrettable and issecrettable(v)) end
function E.Price(id)
    local data = ns.data
    if not E.Number(id) or not data or data.version~=1 then return end
    local p=data.current and data.current[id]
    if E.Number(p) and p>0 then return p end
end
function E.Money(v)
    if not E.Number(v) then return "—" end
    v=math.floor(v+0.5)
    local g,s,c=math.floor(v/10000),math.floor(v/100)%100,v%100
    local gold="|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t"
    local silver="|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t"
    local copper="|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t"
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
    local data=ns.data
    local series=data and data.daily and data.daily[id]
    if not series then medians[id]=false;return end
    local vals={}
    local first=math.floor(data.updated/86400)*86400-6*86400
    local i=0
    for value in series:gmatch("[^,]+") do
        i=i+1
        local n=tonumber(value)
        if n and n>0 and data.days[i] and data.days[i]>=first then vals[#vals+1]=n end
    end
    if #vals==0 then medians[id]=false;return end
    table.sort(vals)
    local mid=math.floor(#vals/2)
    local v=#vals%2==0 and (vals[mid]+vals[mid+1])/2 or vals[mid+1]
    medians[id]=v
    return v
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
                and row.itemKey.itemID==id and E.Number(row.quantity) and row.auctionID then
                return row.quantity
            end
        end
        owner=owner.GetParent and owner:GetParent()
    end
end

function E.StyleWindow(f)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetToplevel(true)
    local bg=f:CreateTexture(nil,"BACKGROUND",nil,-8)
    bg:SetPoint("TOPLEFT",6,-6)
    bg:SetPoint("BOTTOMRIGHT",-6,6)
    bg:SetColorTexture(0.055,0.055,0.055,1)
    f:HookScript("OnMouseDown",function(self) self:Raise() end)
    f:HookScript("OnShow",function(self) self:Raise() end)
end

local function AddPrices(tooltip,data)
    if not E.Enabled("tooltip") or InCombatLockdown() or
        (tooltip~=GameTooltip and tooltip~=ItemRefTooltip) then return end
    if tooltip.IsForbidden and tooltip:IsForbidden() then return end
    local id=TooltipItemID(tooltip,data)
    if not id then return end
    if not ns.data or ns.data.version~=1 then
        tooltip:AddLine("AH: no downloaded prices — sync companion and /reload",0.9,0.5,0.2,true)
        return
    end
    local price=E.Price(id)
    local median=Median7(id)
    tooltip:AddDoubleLine("AH latest / unit",price and E.Money(price) or "Not listed",0.85,0.75,0.42,1,1,1)
    local count=TooltipStack(tooltip,id)
    if count and count>1 then
        tooltip:AddDoubleLine("AH latest / x"..count,price and E.Money(price*count) or "Not listed",0.85,0.75,0.42,1,1,1)
    end
    if median then tooltip:AddDoubleLine("7d median of daily lows",E.Money(median),0.65,0.65,0.65,1,1,1) end
    if time()-ns.data.updated>7200 then
        tooltip:AddLine("AH snapshot older than 2 hours",0.9,0.5,0.2)
    end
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

local events=CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent",function(self)
    self:UnregisterAllEvents()
    if type(NativeUIPriceEconomyDB)~="table" then NativeUIPriceEconomyDB={} end
    if type(NativeUIPriceEconomyDB.options)~="table" then NativeUIPriceEconomyDB.options={} end
    InstallTooltips()
end)

function E.Panel(name,title,width,height)
    local f=CreateFrame("Frame",name,UIParent,"BackdropTemplate")
    f:SetSize(width,height)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart",f.StartMoving)
    f:SetScript("OnDragStop",f.StopMovingOrSizing)
    f:SetBackdrop({bgFile="Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile="Interface\\DialogFrame\\UI-DialogBox-Border",edgeSize=24,
        insets={left=6,right=6,top=6,bottom=6}})
    f:SetBackdropColor(0.06,0.06,0.06,1)
    E.StyleWindow(f)
    local close=CreateFrame("Button",nil,f,"UIPanelCloseButton")
    close:SetPoint("TOPRIGHT",-5,-5)
    close:SetScript("OnClick",function() f:Hide() end)
    tinsert(UISpecialFrames,name)
    f.title=f:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT",18,-18)
    f.title:SetText(title)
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
function E.Button(parent,label,x,y,width,click)
    local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    b:SetSize(width,22)
    b:SetPoint("TOPLEFT",x,y)
    b:SetText(label)
    b:SetScript("OnClick",click)
    return b
end
function E.RefreshSettings()
    if E.UpdateShell then E.UpdateShell() end
    if ns.wealthRefresh then ns.wealthRefresh() end
    if ns.craftingRefresh then ns.craftingRefresh() end
end


-- A single shell owns positioning, visibility, navigation and data actions.
-- Pages own content only; changing context never creates another window.
local shell,active
local pages={}
local tabs={{"wealth","Wealth"},{"market","Market"},{"crafting","Crafting"}}
local function UIState()
    local db=NativeUIPriceEconomyDB
    if not db then return {} end
    db.ui=type(db.ui)=="table" and db.ui or {}
    return db.ui
end
local function Select(tab)
    if InCombatLockdown() then return end
    if tab=="wealth" and not E.Enabled("wealth") then tab="market" end
    if tab=="crafting" and not E.Enabled("crafting") then tab="market" end
    if tab=="wealth" and ns.openWealth then ns.openWealth()
    elseif tab=="crafting" and ns.openCrafting then ns.openCrafting()
    elseif ns.showMarket then ns.showMarket() end
end
function E.UpdateShell()
    if not shell then return end
    local data=ns.data
    if data and data.version==1 then
        local age=math.max(0,math.floor((time()-data.updated)/60))
        shell.status:SetText(data.market.."  |  Prices: "..age.."m ago")
    else shell.status:SetText("No market prices loaded") end
    for key,button in pairs(shell.tabs) do
        button:SetEnabled(key~=active and (key=="market" or E.Enabled(key)))
    end
end
local function GetShell()
    if shell then return shell end
    local f=E.Panel("NativeUIEconomyFrame","Economy",640,530)
    shell=f
    f:SetScript("OnDragStop",function(self)
        self:StopMovingOrSizing()
        local x,y=self:GetCenter()
        if x and y then
            local state=UIState()
            state.x=x-UIParent:GetWidth()/2
            state.y=y-UIParent:GetHeight()/2
        end
    end)
    local state=UIState()
    if type(state.x)=="number" and type(state.y)=="number" then
        f:ClearAllPoints();f:SetPoint("CENTER",UIParent,"CENTER",state.x,state.y)
    end
    f.tabs={}
    for i,tab in ipairs(tabs) do
        local key=tab[1]
        f.tabs[key]=E.Button(f,tab[2],18+(i-1)*112,-43,108,function() Select(key) end)
    end
    f.status=E.Text(f,nil,20,-503,390)
    local reload=E.Button(f,"Load downloaded prices",440,-498,180,function()
        if InCombatLockdown() then return end
        local state=UIState()
        state.reopen=true
        ReloadUI()
    end)
    reload:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_TOP")
        GameTooltip:SetText("Load downloaded prices")
        GameTooltip:AddLine("Reloads the UI to import the companion's existing download. Does not scan or download prices.",1,1,1,true)
        GameTooltip:Show()
    end)
    reload:SetScript("OnLeave",function() GameTooltip:Hide() end)
    f:HookScript("OnShow",E.UpdateShell)
    return f
end
function E.Page(key)
    local parent=GetShell()
    local f=CreateFrame("Frame",nil,parent)
    f:SetPoint("TOPLEFT",20,-76)
    f:SetSize(600,410)
    f:Hide()
    pages[key]=f
    return f
end
function E.Activate(key)
    local parent=GetShell()
    active=key
    UIState().tab=key
    for name,page in pairs(pages) do page:SetShown(name==key) end
    parent:Show();parent:Raise()
    E.UpdateShell()
end
function E.IsActive(key)
    return shell and shell:IsShown() and active==key
end
function E.Open()
    Select(UIState().tab or "wealth")
end
function E.Toggle()
    if shell and shell:IsShown() then shell:Hide() else E.Open() end
end
function E.RememberItem(id) UIState().item=id end
function E.RememberedItem() return UIState().item end
function NativeUI_ToggleEconomy() E.Toggle() end
function NativeUI_ToggleWealth() E.Toggle() end -- compatibility with old saved references
local restore=CreateFrame("Frame")
restore:RegisterEvent("PLAYER_LOGIN")
restore:SetScript("OnEvent",function(self)
    self:UnregisterAllEvents()
    if UIState().reopen then
        UIState().reopen=nil
        C_Timer.After(0,function() E.Open() end)
    end
end)
