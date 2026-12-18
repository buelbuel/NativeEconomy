local _, ns = ...
local E = ns.economy
local window, dirty = nil, true

local function SelectItem(entry)
    local db = NativeEconomyCharacterDB
    db.watchSelection = entry.token
    window.scroll:ForEachFrame(function(row, item)
        row.selected:SetShown(item == entry)
    end)
    window.detail:ShowItem(entry.key.itemID, entry)
end

local function SetupRow(row, entry)
    if not row.icon then
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row:GetHighlightTexture():SetAlpha(0.35)
        row.selected = row:CreateTexture(nil, "BACKGROUND")
        row.selected:SetAllPoints()
        row.selected:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        row.selected:SetBlendMode("ADD")
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(32,32)
        row.icon:SetPoint("LEFT", 4,0)
        row.label = E.Text(row, "GameFontHighlightSmall", 44,-6, 178)
        row.label:SetWordWrap(false)
        row.price = E.Text(row, "GameFontHighlightSmall", 44,-22, 178)
        row:SetScript("OnClick", function(self)
            local item = self:GetElementData()
            if item.token ~= NativeEconomyCharacterDB.watchSelection then SelectItem(item) end
        end)
    end
    local id = entry.key.itemID
    local name, icon = E.ItemInfo(id, entry)
    row.icon:SetTexture(icon)
    row.label:SetText(name)
    E.Value(row.price, E.Price(id), E.colors.gold)
    row.selected:SetShown(entry.token == NativeEconomyCharacterDB.watchSelection)
end

local function Populate()
    local db = NativeEconomyCharacterDB
    local items = {}
    for _, entry in pairs(db.favorites) do items[#items+1] = entry end
    table.sort(items, function(a,b)
        local left, right = a.name or "", b.name or ""
        if left == right then return a.token < b.token end
        return left < right
    end)
    local selected = db.favorites[db.watchSelection] or items[1]
    window.empty:SetShown(not selected)
    window.scroll:SetShown(selected ~= nil)
    window.bar:SetShown(selected ~= nil)
    if not selected then
        window:SetSize(420, 128)
        window:SetTitle("NativeEconomy · Watchlist")
        window:SetPortraitAtlasRaw("auctionhouse-icon-favorite")
        window.detail:Hide()
        window.scroll:SetDataProvider(CreateDataProvider())
    else
        window:SetSize(828, 424)
        window.scroll:SetDataProvider(CreateDataProvider(items), true)
        SelectItem(selected)
        window.scroll:ScrollToElementData(selected, ScrollBoxConstants.AlignNearest, 0, true)
    end
    dirty = false
end

local function CreateWindow()
    local f = E.Panel("NativeEconomyWatchlistFrame", "NativeEconomy · Watchlist", "watchlist", 828)
    f.empty = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.empty:SetPoint("CENTER", 0,-10)
    f.empty:SetTextColor(unpack(E.colors.missing))
    f.empty:SetText("No cached favorites. Open Favorites at the auction house.")
    f.scroll = CreateFrame("Frame", nil, f, "WowScrollBoxList")
    f.scroll:SetPoint("TOPLEFT", 20,-40)
    f.scroll:SetPoint("BOTTOMLEFT", 20,20)
    f.scroll:SetWidth(226)
    f.bar = CreateFrame("EventFrame", nil, f, "MinimalScrollBar")
    f.bar:SetPoint("TOPLEFT", f.scroll, "TOPRIGHT", 6,0)
    f.bar:SetPoint("BOTTOMLEFT", f.scroll, "BOTTOMRIGHT", 6,0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(40)
    view:SetElementInitializer("Button", SetupRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(f.scroll, f.bar, view)
    f.detail = E.Inspector(f, NativeEconomyCharacterDB.watchPeriod or E.DefaultDays(), function(days)
        NativeEconomyCharacterDB.watchPeriod = days
    end)
    return f
end

local stalePrices
local function UpdatePrice(row, entry)
    E.Value(row.price, E.Price(entry.key.itemID), E.colors.gold)
end
local function RefreshDetail()
    if not window.detail:IsVisible() then return end
    if stalePrices then
        window.scroll:ForEachFrame(UpdatePrice)
        stalePrices = nil
    end
    local entry = NativeEconomyCharacterDB.favorites[NativeEconomyCharacterDB.watchSelection]
    if entry then window.detail:ShowItem(entry.key.itemID, entry) end
end

function ns.toggleWatchlist()
    if window and window:IsShown() then window:Hide(); return end
    if InCombatLockdown() then return end
    if not window then window = CreateWindow() end
    window:Show()
    if dirty then Populate()
    elseif window.detail:IsShown() then
        RefreshDetail()
    end
end

function ns.favoritesChanged()
    dirty = true
    if window and window:IsVisible() then Populate() end
end

function ns.watchPricesChanged(changed)
    if not window then return end
    -- Sorting and rebuilding the provider is only for membership changes.
    stalePrices = stalePrices or changed
    if window.detail:IsVisible() then return RefreshDetail end
end

function ns.watchInventoryChanged()
    if window and window.detail:IsVisible() then window.detail:UpdateOwned() end
end
