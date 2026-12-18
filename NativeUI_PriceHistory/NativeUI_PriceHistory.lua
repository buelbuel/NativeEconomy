local _, ns = ...
local UI = NativeUI
-- Keep the chart and its commands usable even with an older NativeUI core.
local store = UI.Register("PriceHistory")
local registered = store ~= nil
if not store then
    store = {}
    print("NativeUI | Price History: update the NativeUI core for integrated settings.")
end
BINDING_HEADER_NATIVEUI_PRICEHISTORY = "NativeUI Price History"
BINDING_NAME_NATIVEUI_PRICEHISTORY_OPEN = "NativeUI: Show hovered item's price history"

local periods = {{"24h", 86400, true}, {"7d", 604800}, {"30d", 2592000}, {"90d", 7776000}}
local index, itemID, frame = 2
local function Money(copper)
    if copper >= 10000 then return string.format("%.2fg", copper / 10000) end
    if copper >= 100 then return string.format("%.2fs", copper / 100) end
    return tostring(math.floor(copper)).."c"
end

local function ItemID(value)
    if issecretvalue and issecretvalue(value) then return end
    if type(value) == "number" then return value > 0 and value <= 2147483647 and value == math.floor(value) and value or nil end
    if type(value) ~= "string" then return end
    local id = tonumber(value:match("item:(%d+)") or value:match("^%s*(%d+)%s*$"))
    if id and id > 0 and id <= 2147483647 then return id end
end

local function Label(parent, template, point, relative, relativePoint, x, y)
    local label = parent:CreateFontString(nil, "OVERLAY", template)
    label:SetPoint(point, relative, relativePoint, x, y)
    return label
end

local function CreateWindow()
    local f = CreateFrame("Frame", "NativeUIPriceHistoryFrame", UIParent, "BackdropTemplate")
    f:Hide()
    f:SetSize(480, 340)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop({bgFile="Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile="Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize=24,
        insets={left=6,right=6,top=6,bottom=6}})
    f:SetBackdropColor(0.06,0.06,0.06,0.98)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -5, -5)
    close:SetScript("OnClick", function() f:Hide() end)
    tinsert(UISpecialFrames, f:GetName())
    f.title = Label(f, "GameFontNormalLarge", "TOPLEFT", f, "TOPLEFT", 18, -18)
    f.title:SetWidth(420)
    f.title:SetJustifyH("LEFT")
    f.subtitle = Label(f, "GameFontHighlightSmall", "TOPLEFT", f.title, "BOTTOMLEFT", 0, -8)
    f.subtitle:SetWidth(440)
    f.subtitle:SetJustifyH("LEFT")
    f.buttons = {}
    for i, p in ipairs(periods) do
        local button = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        button:SetSize(65, 22)
        button:SetPoint("TOPLEFT", 18 + (i-1)*69, -65)
        button:SetText(p[1])
        local n = i
        button:SetScript("OnClick", function() index = n; f.Render() end)
        f.buttons[i] = button
    end
    local plot = CreateFrame("Frame", nil, f)
    plot:SetPoint("TOPLEFT", 78, -105)
    plot:SetPoint("BOTTOMRIGHT", -24, 84)
    f.plot = plot
    f.grid, f.ylabels, f.xlabels, f.lines, f.dots = {}, {}, {}, {}, {}
    for i=1,5 do
        local grid = plot:CreateTexture(nil, "BACKGROUND")
        grid:SetColorTexture(0.6,0.6,0.6,0.16)
        grid:SetHeight(1)
        f.grid[i] = grid
        f.ylabels[i] = plot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    end
    for i=1,3 do
        f.xlabels[i] = plot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    end
    f.status = Label(f, "GameFontHighlightSmall", "BOTTOMLEFT", f, "BOTTOMLEFT", 18, 60)
    f.status:SetWidth(444)
    f.status:SetJustifyH("LEFT")
    f.status:SetWordWrap(true)
    local source = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    source:SetSize(430, 20)
    source:SetPoint("BOTTOMLEFT", 21, 14)
    source:SetAutoFocus(false)
    source:SetFontObject(ChatFontNormal)
    source:SetScript("OnEscapePressed", source.ClearFocus)
    source:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    source:SetScript("OnTextChanged", function(self, user)
        if user then self:SetText(self.url or "") end
    end)
    f.source = source
    f.credit = Label(f, "GameFontDisableSmall", "BOTTOMLEFT", source, "TOPLEFT", 0, 4)
    f.credit:SetText("Data by Umbral Market • Blizzard Battle.net API • copy item URL below")
    f:Hide()
    return f
end

local function ClearPlot(f)
    for _, list in ipairs({f.grid,f.ylabels,f.xlabels,f.lines,f.dots}) do
        for _, region in ipairs(list) do region:Hide() end
    end
end

local function Render()
    local f = frame
    ClearPlot(f)
    for i, button in ipairs(f.buttons) do
        if i == index then button:Disable() else button:Enable() end
    end
    local name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID) or C_Item.GetItemInfo(itemID)
    if issecretvalue and issecretvalue(name) then name = nil end
    f.title:SetText((name or ("Item "..itemID)).." — Price history")
    f.source.url = "https://umbralmarket.com/forever/item/"..itemID
    f.source:SetText(f.source.url)
    f.source:ClearFocus()
    local data = ns.data
    if not data or data.version ~= 1 then
        f.subtitle:SetText("No downloaded data")
        f.status:SetText("Run the companion, then /reload.")
        return
    end
    f.subtitle:SetText(data.market.."  •  Snapshot "..date("%d.%m %H:%M", data.updated))
    local period = periods[index]
    local stamps = period[3] and data.hours or data.days
    local series = period[3] and data.hourly[itemID] or (not period[3] and data.daily[itemID])
    if not series or #stamps == 0 then
        f.status:SetText("No history for this item/market in this period.")
        return
    end
    local now = data.updated
    local start = now - period[2]
    -- Daily timestamps refer to midnight UTC. Include today's bucket.
    if not period[3] then start = math.floor(now / 86400)*86400 - period[2] + 86400 end
    local finish = period[3] and now or math.floor(now / 86400)*86400 + 86400
    local points, low, high, count = {}, nil, nil, 0
    local n = 0
    for value in series:gmatch("[^,]+") do
        n = n + 1
        local stamp, price = stamps[n], tonumber(value)
        if stamp and stamp >= start and stamp <= finish then
            if price and price > 0 then
                points[#points+1] = {stamp, price}
                low = low and math.min(low,price) or price
                high = high and math.max(high,price) or price
                count = count + 1
            else
                points[#points+1] = false -- missing listing, not a zero price
            end
        end
    end
    if not low then f.status:SetText("No listings recorded in this period."); return end
    local current = data.current[itemID]
    local stale = time() - data.updated > 7200 and "  •  data older than 2h" or ""
    local metric = period[3] and "Hourly lowest" or "Daily lowest"
    f.status:SetText(metric.." / unit  •  "..count.." points  •  Latest: "..
        (current and Money(current) or "not listed")..stale)
    local w,h = f.plot:GetWidth(),f.plot:GetHeight()
    if w <= 0 or h <= 0 then return end
    local pad = math.max(1, (high-low)*0.08, high*0.015)
    low, high = math.max(0,low-pad), high+pad
    for i=1,5 do
        local y = h*(i-1)/4
        local line,label = f.grid[i],f.ylabels[i]
        line:ClearAllPoints()
        line:SetPoint("BOTTOMLEFT", f.plot, "BOTTOMLEFT", 0,y)
        line:SetWidth(w)
        line:Show()
        label:ClearAllPoints()
        label:SetPoint("RIGHT", f.plot, "BOTTOMLEFT", -7,y)
        label:SetText(Money(low+(high-low)*(i-1)/4))
        label:Show()
    end
    for i=1,3 do
        local fraction=(i-1)/2
        local label=f.xlabels[i]
        label:ClearAllPoints()
        label:SetPoint("TOP", f.plot, "BOTTOMLEFT", w*fraction,-6)
        label:SetText(date(period[3] and "%H:%M" or "!%d.%m", start+(finish-start)*fraction))
        label:Show()
    end
    local prev, used, dots = nil, 0, 0
    for _, p in ipairs(points) do
        if p then
            local x=(p[1]-start)/(finish-start)*w
            local y=(p[2]-low)/(high-low)*h
            dots=dots+1
            local dot=f.dots[dots]
            if not dot then
                dot=f.plot:CreateTexture(nil,"OVERLAY")
                dot:SetColorTexture(1,0.78,0.25,1)
                dot:SetSize(3,3)
                f.dots[dots]=dot
            end
            dot:ClearAllPoints()
            dot:SetPoint("CENTER",f.plot,"BOTTOMLEFT",x,y)
            dot:Show()
            local maxGap = period[3] and 5400 or 90000
            if prev and p[1]-prev[3] <= maxGap then
                used=used+1
                local line=f.lines[used]
                if not line then
                    line=f.plot:CreateLine(nil,"ARTWORK")
                    line:SetColorTexture(0.95,0.72,0.2,1)
                    line:SetThickness(1.5)
                    f.lines[used]=line
                end
                line:SetStartPoint("BOTTOMLEFT",prev[1],prev[2])
                line:SetEndPoint("BOTTOMLEFT",x,y)
                line:Show()
            end
            prev={x,y,p[1]}
        else prev=nil end
    end
    if count == 1 then f.status:SetText(f.status:GetText().." • not enough for a line") end
end

function NativeUI_OpenPriceHistory(value)
    if InCombatLockdown() then
        print("NativeUI | Open Price History after combat.")
        return
    end
    if not value or value == "" then
        if GameTooltip and GameTooltip:IsShown() then
            local _, link = GameTooltip:GetItem()
            value = link
            if not value and GameTooltip.GetTooltipData then
                local data = GameTooltip:GetTooltipData()
                if data and not (issecrettable and issecrettable(data)) and data.type == Enum.TooltipDataType.Item then value = data.id end
            end
        end
    end
    local id = ItemID(value)
    if not id or id <= 0 then
        print("NativeUI | Hover an item or use /nph <item ID or link>.")
        return
    end
    itemID=id
    UI.Try("PriceHistory", "open chart", function()
        if not frame then frame=CreateWindow(); frame.Render=Render end
        frame:Show()
        Render()
    end)
end

SLASH_NATIVEUIPRICEHISTORY1="/nph"
SlashCmdList.NATIVEUIPRICEHISTORY=NativeUI_OpenPriceHistory
local function RegisterSettings(category,layout)
    if layout then
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Data by Umbral Market — https://umbralmarket.com/forever"))
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Alt + Right Click an auction browse result."))
    end
    local setting=Settings.RegisterProxySetting(category,"NativeUI_PriceHistory_DefaultPeriod",
        Settings.VarType.Number,"Default period",2,function() return periods[store.period] and store.period or 2 end,
        function(v) store.period=v; index=v; if frame and frame:IsShown() then Render() end end)
    Settings.CreateDropdown(category,setting,function()
        local options=Settings.CreateControlTextContainer()
        for i,p in ipairs(periods) do options:Add(i,p[1]) end
        return options:GetData()
    end,"Choose the initial chart period. Download prices using the companion.")
end
if type(store.period)=="number" and periods[store.period] then index=store.period end
if registered then UI.settings.PriceHistory=RegisterSettings end
UI.initialized.PriceHistory=true


-- Forever's browse rows are recycled by ScrollBox. Bind once per row,
-- resolve the current row data at click time, and preserve every other click.
local bound = setmetatable({}, {__mode="k"})
local attached
local function BindBrowseRow(row)
    if bound[row] or not row.GetRowData or row:IsProtected() then return end
    local original = row:GetScript("OnClick")
    if not original then return end
    bound[row] = true
    row:SetScript("OnClick", function(self, button, ...)
        if button == "RightButton" and IsAltKeyDown() and not InCombatLockdown() then
            local data = self:GetRowData()
            if data and not (issecrettable and issecrettable(data)) then
                local key = data.itemKey
                if key and not (issecrettable and issecrettable(key)) then
                    local id = ItemID(key.itemID)
                    if id then NativeUI_OpenPriceHistory(id); return end
                end
            end
        end
        original(self, button, ...)
    end)
end

local function AttachBrowseRows()
    if attached or InCombatLockdown() then return end
    local ah = AuctionHouseFrame
    local browse = ah and ah.BrowseResultsFrame
    local list = browse and browse.ItemList
    local scroll = list and list.ScrollBox
    if not scroll or not ScrollUtil or not ScrollUtil.AddInitializedFrameCallback then return end
    -- Wait until Blizzard has initialized the view (the browse tab may not
    -- have been shown yet if the player starts on another tab).
    if not list.isInitialized then return end
    scroll:ForEachFrame(BindBrowseRow)
    ScrollUtil.AddInitializedFrameCallback(scroll, function(_, row)
        BindBrowseRow(row)
    end, list, false)
    attached = true
end

local events = CreateFrame("Frame")
events:RegisterEvent("AUCTION_HOUSE_SHOW")
events:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
events:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function()
    if attached then return end
    UI.Try("PriceHistory", "attach auction rows", AttachBrowseRows)
    if attached then events:UnregisterAllEvents() end
end)
