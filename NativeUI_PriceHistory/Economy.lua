local _, ns = ...
local E = {}
ns.economy = E
local function plain(v) return not (issecretvalue and issecretvalue(v)) end
function E.Number(v) return plain(v) and type(v)=="number" and v>=0 end
function E.Table(v) return type(v)=="table" and not (issecrettable and issecrettable(v)) end
function E.Price(id)
    local data = ns.data
    if not E.Number(id) or not data or data.version~=1 then return end
    local p=data.current[id]
    if E.Number(p) and p>0 then return p end
end
function E.Money(v)
    if not E.Number(v) then return "—" end
    v=math.floor(v+0.5)
    local g,s,c=math.floor(v/10000),math.floor(v/100)%100,v%100
    if g>0 then return string.format("%dg %02ds %02dc",g,s,c) end
    if s>0 then return string.format("%ds %02dc",s,c) end
    return c.."c"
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
    local series=data and data.daily[id]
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

local function AddPrices(tooltip,data)
    if not E.Enabled("tooltip") or InCombatLockdown() or tooltip~=GameTooltip then return end
    if not E.Table(data) or not E.Number(data.id) then return end
    local price=E.Price(data.id)
    if not price then return end
    tooltip:AddDoubleLine("AH latest / unit",E.Money(price),0.85,0.75,0.42,1,1,1)
    local median=Median7(data.id)
    if median then tooltip:AddDoubleLine("7d median of daily lows",E.Money(median),0.65,0.65,0.65,1,1,1) end
    if ns.data and time()-ns.data.updated>7200 then
        tooltip:AddLine("AH snapshot older than 2 hours",0.9,0.5,0.2)
    end
end

local events=CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent",function(self)
    self:UnregisterAllEvents()
    if type(NativeUIPriceEconomyDB)~="table" then NativeUIPriceEconomyDB={} end
    if type(NativeUIPriceEconomyDB.options)~="table" then NativeUIPriceEconomyDB.options={} end
    if TooltipDataProcessor and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item,AddPrices)
    end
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
    f:SetBackdropColor(0.06,0.06,0.06,0.98)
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
    if ns.wealthRefresh then ns.wealthRefresh() end
    if ns.craftingRefresh then ns.craftingRefresh() end
end
