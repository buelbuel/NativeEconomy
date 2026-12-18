local _, ns = ...
local UI = NativeUI
-- Keep the chart and its commands usable even with an older NativeUI core.
local ok, store = pcall(UI.Register, "PriceHistory")
if not ok then store = nil end
local registered = store ~= nil
if not store then
    store = {}
    print("NativeUI | Price History: update the NativeUI core for integrated settings.")
end
BINDING_HEADER_NATIVEUI_PRICEHISTORY = "NativeUI Price History"
BINDING_NAME_NATIVEUI_PRICEHISTORY_OPEN = "NativeUI: Show hovered item's price history"

local periods = {{"24h", 86400, true}, {"7d", 604800}, {"30d", 2592000}, {"90d", 7776000}}
local index, itemID, frame = 2
local Money = ns.economy.Money
local ExactMoney = Money

local function HideHover(plot)
    plot:SetScript("OnUpdate", nil)
    plot.crossX:Hide()
    plot.crossY:Hide()
    plot.marker:Hide()
    plot.hover:Hide()
    plot.lastSample = nil
end

local function UpdateHover(plot, elapsed)
    plot.elapsed = (plot.elapsed or 0) + elapsed
    if plot.elapsed < 0.033 then return end
    plot.elapsed = 0
    local width, height = plot:GetWidth(), plot:GetHeight()
    local left = plot:GetLeft()
    if not left or width <= 0 or height <= 0 or not plot.samples then return end
    local mouseX = GetCursorPosition()
    local x = math.max(0, math.min(width, mouseX / plot:GetEffectiveScale() - left))
    local fraction = x / width
    local stamp = plot.start + fraction * (plot.finish - plot.start)
    local best, distance
    for _, sample in ipairs(plot.samples) do
        local d = math.abs(sample[1] - stamp)
        if not distance or d < distance then best, distance = sample, d end
    end
    -- Do not snap over a missing interval. Daily buckets are labelled by
    -- their UTC calendar day, not the hour of an individual auction.
    if not best or distance > (plot.hourly and 1800 or 43200) then
        plot.crossX:Hide()
        plot.crossY:Hide()
        plot.marker:Hide()
        plot.hover:SetText((plot.hourly and date("%d.%m.%Y %H:%M", math.floor(stamp)) or date("!%d.%m.%Y UTC", math.floor(stamp))).."  |  No sample")
        plot.hover:Show()
        plot.lastSample = nil
        return
    end
    if plot.lastSample == best then return end
    plot.lastSample = best
    local sx = (best[1] - plot.start) / (plot.finish - plot.start) * width
    plot.crossX:ClearAllPoints()
    plot.crossX:SetPoint("BOTTOM", plot, "BOTTOMLEFT", sx, 0)
    plot.crossX:SetHeight(height)
    plot.crossX:Show()
    local when = plot.hourly and date("%d.%m.%Y %H:%M", best[1]) or date("!%d.%m.%Y (UTC day)", best[1])
    if not best[2] then
        plot.crossY:Hide()
        plot.marker:Hide()
        plot.hover:SetText(when.."  |  No listings")
    else
        local sy = (best[2] - plot.low) / (plot.high - plot.low) * height
        plot.crossY:ClearAllPoints()
        plot.crossY:SetPoint("LEFT", plot, "BOTTOMLEFT", 0, sy)
        plot.crossY:SetWidth(width)
        plot.crossY:Show()
        plot.marker:ClearAllPoints()
        plot.marker:SetPoint("CENTER", plot, "BOTTOMLEFT", sx, sy)
        plot.marker:Show()
        plot.hover:SetText(when.."  |  "..ExactMoney(best[2]).." / unit")
    end
    plot.hover:Show()
end

local function InitHover(plot, parent)
    plot:EnableMouse(true)
    plot.crossX = plot:CreateTexture(nil, "OVERLAY")
    plot.crossX:SetColorTexture(1,1,1,0.35)
    plot.crossX:SetWidth(1)
    plot.crossY = plot:CreateTexture(nil, "OVERLAY")
    plot.crossY:SetColorTexture(1,1,1,0.25)
    plot.crossY:SetHeight(1)
    plot.marker = plot:CreateTexture(nil, "OVERLAY", nil, 1)
    plot.marker:SetColorTexture(1,0.85,0.4,1)
    plot.marker:SetSize(7,7)
    plot.hover = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    plot.hover:SetPoint("TOPLEFT", plot, "BOTTOMLEFT", -92, -27)
    plot.hover:SetWidth(440)
    plot.hover:SetJustifyH("LEFT")
    plot:SetScript("OnEnter", function(self)
        self.elapsed = 1
        self:SetScript("OnUpdate", UpdateHover)
        UpdateHover(self, 0)
    end)
    plot:SetScript("OnLeave", HideHover)
    plot:SetScript("OnHide", HideHover)
    HideHover(plot)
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
    f:SetSize(540, 386)
    f:SetPoint("CENTER")
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop({bgFile="Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile="Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize=24,
        insets={left=6,right=6,top=6,bottom=6}})
    f:SetBackdropColor(0.06,0.06,0.06,1)
    ns.economy.StyleWindow(f)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -5, -5)
    close:SetScript("OnClick", function() f:Hide() end)
    tinsert(UISpecialFrames, f:GetName())
    f.title = Label(f, "GameFontNormalLarge", "TOPLEFT", f, "TOPLEFT", 18, -18)
    f.title:SetWidth(380)
    local wealth = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    wealth:SetSize(80, 22)
    wealth:SetPoint("TOPRIGHT", -36, -12)
    wealth:SetText("Wealth")
    wealth:SetScript("OnClick", function() if ns.openWealth then ns.openWealth() end end)
    f.title:SetJustifyH("LEFT")
    f.subtitle = Label(f, "GameFontHighlightSmall", "TOPLEFT", f.title, "BOTTOMLEFT", 0, -8)
    f.subtitle:SetWidth(500)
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
    local refresh = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    refresh:SetSize(145, 22)
    refresh:SetPoint("TOPRIGHT", -18, -65)
    refresh:SetText("Reload data")
    refresh:SetScript("OnClick", function()
        if InCombatLockdown() then
            print("NativeUI | Reload data after combat.")
        else
            print("NativeUI | Reloading downloaded data. In the companion, press Enter to request a sync.")
            if registered then
                store.reopenItem, store.reopenPeriod = itemID, index
            end
            ReloadUI()
        end
    end)
    refresh:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Reload downloaded data")
        GameTooltip:AddLine("Press Enter in the companion to request an update, then reload here.",1,1,1,true)
        GameTooltip:Show()
    end)
    refresh:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local plot = CreateFrame("Frame", nil, f)
    plot:SetPoint("TOPLEFT", 112, -105)
    plot:SetPoint("BOTTOMRIGHT", -24, 110)
    InitHover(plot, f)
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
    f.status = Label(f, "GameFontHighlightSmall", "BOTTOMLEFT", f, "BOTTOMLEFT", 18, 62)
    f.status:SetWidth(504)
    f.status:SetJustifyH("LEFT")
    f.status:SetWordWrap(true)
    -- Keep attribution on the source action, not in a permanent footer.
    -- LaunchURL is restricted in Forever; do not call it from addon code.
    local source = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    source:SetSize(328, 20)
    source:SetPoint("BOTTOMLEFT", 21, 14)
    source:SetAutoFocus(false)
    source:SetFontObject(ChatFontNormal)
    source:SetScript("OnEscapePressed", function(self) self:ClearFocus(); self:Hide() end)
    source:SetScript("OnEnterPressed", function(self) self:ClearFocus(); self:Hide() end)
    source:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    source:SetScript("OnTextChanged", function(self, user)
        if user then self:SetText(self.url or ""); self:HighlightText() end
    end)
    source:Hide()
    f.source = source
    local copy = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    copy:SetSize(150,22)
    copy:SetPoint("BOTTOMRIGHT",-18,13)
    copy:SetText("Copy market link")
    copy:SetScript("OnClick",function()
        source:SetText(source.url or "")
        source:Show()
        source:SetFocus()
        source:HighlightText()
    end)
    copy:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_TOP")
        GameTooltip:SetText("Umbral Market")
        GameTooltip:AddLine("Market data by Umbral Market / Blizzard Battle.net API.",1,1,1,true)
        GameTooltip:AddLine("Click, then press Ctrl+C (Cmd+C on macOS) to copy the item URL.",1,1,1,true)
        GameTooltip:Show()
    end)
    copy:SetScript("OnLeave",function() GameTooltip:Hide() end)
    f:HookScript("OnHide",function() source:ClearFocus();source:Hide() end)
    return f
end

local function ClearPlot(f)
    HideHover(f.plot)
    f.plot.samples = nil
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
    f.source:Hide()
    local data = ns.data
    if not data or data.version ~= 1 then
        f.subtitle:SetText("No downloaded data")
        f.status:SetText("No data imported. Restart the companion, wait for a successful sync, then /reload.")
        return
    end
    local current = data.current[itemID]
    local age = math.max(0, math.floor((time() - data.updated) / 60))
    f.subtitle:SetText(data.market.."  •  Latest: "..(current and ExactMoney(current) or "not listed").."  •  "..age.."m old")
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
    local points, samples, low, high, count = {}, {}, nil, nil, 0
    local n = 0
    for value in series:gmatch("[^,]+") do
        n = n + 1
        local stamp, price = stamps[n], tonumber(value)
        if stamp and stamp >= start and stamp <= finish then
            local sampleStamp = period[3] and stamp or stamp + 43200
            local sample = {sampleStamp, price and price > 0 and price or false}
            samples[#samples+1] = sample
            if price and price > 0 then
                points[#points+1] = sample
                low = low and math.min(low,price) or price
                high = high and math.max(high,price) or price
                count = count + 1
            else
                points[#points+1] = false -- missing listing, not a zero price
            end
        end
    end
    if not low then f.status:SetText("No listings recorded in this period."); return end
    local stale = time() - data.updated > 7200 and "  •  stale" or ""
    local metric = period[3] and "Hourly lowest" or "Daily lowest"
    f.status:SetText(metric.." / unit  •  "..count.." points  •  Snapshot "..date("%d.%m %H:%M", data.updated)..stale)
    local w,h = f.plot:GetWidth(),f.plot:GetHeight()
    if w <= 0 or h <= 0 then return end
    local pad = math.max(1, (high-low)*0.08, high*0.015)
    low, high = math.max(0,low-pad), high+pad
    f.plot.samples, f.plot.start, f.plot.finish = samples, start, finish
    f.plot.low, f.plot.high, f.plot.hourly = low, high, period[3]
    if f.plot:IsMouseOver() then f.plot.elapsed=1; f.plot:SetScript("OnUpdate", UpdateHover) end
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

local function OpenChart(value)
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
    if not frame then frame=CreateWindow(); frame.Render=Render end
    frame:Show()
    frame:Raise()
    Render()
end

local function RegisterSettings(category,layout)
    if layout then
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Data by Umbral Market — https://umbralmarket.com/forever"))
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Alt + Right Click an auction result or a supported bag item."))
    end
    local setting=Settings.RegisterProxySetting(category,"NativeUI_PriceHistory_DefaultPeriod",
        Settings.VarType.Number,"Default period",2,function() return periods[store.period] and store.period or 2 end,
        function(v) store.period=v; index=v; if frame and frame:IsShown() then Render() end end)
    Settings.CreateDropdown(category,setting,function()
        local options=Settings.CreateControlTextContainer()
        for i,p in ipairs(periods) do options:Add(i,p[1]) end
        return options:GetData()
    end,"Choose the initial chart period. Download prices using the companion.")
    for _, option in ipairs({{"tooltip","AH prices in item tooltips"},{"wealth","Track wealth and liquid gold"},{"crafting","Show crafting estimates"}}) do
        local key,label=option[1],option[2]
        local proxy=Settings.RegisterProxySetting(category,"NativeUI_PriceHistory_"..key,
            Settings.VarType.Boolean,label,true,
            function() return ns.economy.Enabled(key) end,
            function(v)
                local db=NativeUIPriceEconomyDB
                if not db then return end
                db.options=db.options or {}
                db.options[key]=v
                ns.economy.RefreshSettings()
            end)
        Settings.CreateCheckbox(category,proxy,"Enable or disable this feature independently.")
    end
end
if type(store.period)=="number" and periods[store.period] then index=store.period end
if registered then UI.settings.PriceHistory=RegisterSettings end
UI.initialized.PriceHistory=true
ns.open = OpenChart

-- A reload requested from the chart returns to the same item and period.
local reopenItem, reopenPeriod = ItemID(store.reopenItem), store.reopenPeriod
store.reopenItem, store.reopenPeriod = nil, nil
if reopenItem then
    local login = CreateFrame("Frame")
    login:RegisterEvent("PLAYER_LOGIN")
    login:SetScript("OnEvent", function(self)
        self:UnregisterAllEvents()
        C_Timer.After(0, function()
            if InCombatLockdown() then return end
            if type(reopenPeriod) == "number" and periods[reopenPeriod] then index = reopenPeriod end
            NativeUI_OpenPriceHistory(reopenItem)
        end)
    end)
end


