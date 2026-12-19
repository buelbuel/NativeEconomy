local _, ns = ...
local E = ns.economy
local frame, inspector
local fallback = "Interface\\Icons\\INV_Misc_QuestionMark"

local function ItemID(value)
    if issecretvalue(value) then return end
    if type(value) == "string" then
        value = tonumber(value:match("item:(%d+)") or value:match("^%s*(%d+)%s*$"))
    end
    if type(value) == "number" and value > 0 and value <= 2147483647 and value == math.floor(value) then return value end
end

function E.ItemInfo(id, entry)
    local name = entry and entry.name or C_Item.GetItemNameByID(id)
    local icon = entry and entry.icon or C_Item.GetItemIconByID(id)
    if issecretvalue(name) or not name or name == "" then name = "Item "..id end
    return name, E.Number(icon) and icon > 0 and icon or fallback
end

local function CopyLink(parent)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(328, 22)
    box:SetPoint("BOTTOMLEFT", 24, 20)
    box:SetAutoFocus(false)
    box:SetFontObject(ChatFontNormal)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEnterPressed", box.ClearFocus)
    box:SetScript("OnEditFocusLost", box.Hide)
    box:SetScript("OnTextChanged", function(self, user)
        if user then self:SetText(self.url); self:HighlightText() end
    end)
    box:Hide()
    local copy = E.Button(parent, "Copy Market Link", -20, 20, 160, function()
        box.url = "https://umbralmarket.com/forever/item/"..parent.itemID
        box:SetText(box.url)
        box:Show()
        box:SetFocus()
        box:HighlightText()
    end, "BOTTOMRIGHT")
    copy:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Umbral Market")
        GameTooltip:AddLine("Press Ctrl+C (Cmd+C on macOS) to copy the selected URL.", 1,1,1,true)
        GameTooltip:Show()
    end)
    copy:SetScript("OnLeave", GameTooltip_Hide)
    box:SetScript("OnShow", function() parent.status:Hide() end)
    box:SetScript("OnHide", function() box:ClearFocus(); parent.status:Show() end)
    return box
end

local function UpdateOwned(view)
    local count = E.OwnedQuantity(view.itemID)
    local price = E.Price(view.itemID)
    view.owned:SetText(count or "—")
    view.owned:SetTextColor(unpack(count and E.colors.inventory or E.colors.missing))
    E.Value(view.value, count and price and count*price, E.colors.inventory)
    local owner = GameTooltip:GetOwner()
    if owner == view.valueHover or owner == view.quantityHover then E.OwnedTooltip(owner) end
end

local function PriceChart(view)
    view.status:SetText(E.PriceStatus())
    local plot = view.plot
    local points, start, finish = E.History(view.itemID, plot.days == 1, plot.days)
    if plot.samples ~= points or plot.start ~= start then
        plot:Draw({{key="price", label="Market Price", color=E.colors.gold, points=points}}, start, finish)
    end
end

local function ShowItem(view, id, entry)
    view.itemID = id
    view.link:Hide()
    local name, icon = E.ItemInfo(id, entry)
    local panel = view:GetParent()
    panel:SetTitle("NativeEconomy · "..(panel.section and panel.section.." · " or "")..name)
    panel:SetPortraitToAsset(icon)
    panel:SetPortraitTexCoord(0,1,0,1)
    view:Show()
    E.Value(view.latest, E.Price(id), E.colors.gold)
    E.Value(view.median, E.Median7(id), E.colors.gold)
    UpdateOwned(view)
    PriceChart(view)
end

-- Both windows own one instance. Changing items reuses every control.
function E.Inspector(panel, days, onPeriod)
    local view = CreateFrame("Frame", nil, panel)
    view:SetPoint("TOPRIGHT")
    view:SetSize(560, panel:GetHeight())
    view.ShowItem, view.UpdateOwned = ShowItem, UpdateOwned
    for i, name in ipairs({"Latest Price", "7d Median", "Owned Quantity", "Owned Value"}) do
        local x = i%2 == 1 and 20 or 288
        local label = E.Text(view, "GameFontHighlightSmall", x, i <= 2 and -40 or -100, 250)
        label:SetText(name)
        label:SetTextColor(unpack(i <= 2 and E.colors.gold or E.colors.inventory))
    end
    view.latest = E.Text(view, "GameFontHighlightLarge", 20, -56, 250)
    view.median = E.Text(view, "GameFontHighlightLarge", 288, -56, 250)
    view.owned = E.Text(view, "GameFontHighlightSmall", 20, -115, 250)
    local function Hover(x)
        local hover = CreateFrame("Frame", nil, view)
        hover:SetPoint("TOPLEFT", x, -96)
        hover:SetSize(250, 36)
        hover:EnableMouse(true)
        hover:SetScript("OnEnter", E.OwnedTooltip)
        hover:SetScript("OnLeave", GameTooltip_Hide)
        return hover
    end
    view.quantityHover = Hover(20)
    view.valueHover = Hover(288)
    view.value = E.Text(view, "GameFontHighlightSmall", 288, -115, 250)
    view.status = E.Text(view, "GameFontHighlightSmall", 20, 35-panel:GetHeight(), 340)
    view.link = CopyLink(view)
    view.plot = E.Chart(view, days, function(period)
        if onPeriod then onPeriod(period) end
        PriceChart(view)
    end)
    view:SetScript("OnHide", function() view.link:Hide() end)
    view:Hide()
    return view
end

function ns.open(value)
    if InCombatLockdown() then
        print("NativeEconomy | Open NativeEconomy after combat.")
        return
    end
    if not value or value == "" then
        if GameTooltip:IsShown() then
            local _, link = GameTooltip:GetItem()
            value = link
            if not value then
                local data = GameTooltip:GetPrimaryTooltipData()
                if E.Table(data) and data.type == Enum.TooltipDataType.Item then value = data.id end
            end
        end
    end
    local id = ItemID(value)
    if not id then
        print("NativeEconomy | Hover an item or use /ne <item ID or link>.")
        return
    end
    if not frame then
        frame = E.Panel("NativeEconomyInspectorFrame", "NativeEconomy · Item Inspector", "inspector")
        inspector = E.Inspector(frame, E.DefaultDays())
        frame:SetScript("OnEvent", function(self, event, item, success)
            if issecretvalue(item) or item ~= inspector.itemID then return end
            self:UnregisterEvent(event)
            if success and self:IsVisible() then
                local name, icon = E.ItemInfo(item)
                self:SetTitle("NativeEconomy · "..name)
                self:SetPortraitToAsset(icon)
            end
        end)
        frame:HookScript("OnHide", function(self) self:UnregisterEvent("ITEM_DATA_LOAD_RESULT") end)
    end
    frame:Show()
    frame:Raise()
    inspector:ShowItem(id)
    if C_Item.IsItemDataCachedByID(id) then
        frame:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
    else
        frame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
        C_Item.RequestLoadItemDataByID(id)
    end
end

function ns.inspectorRefresh(days)
    if not inspector then return end
    if days then inspector.plot.days = days end
    if inspector:IsVisible() then inspector:ShowItem(inspector.itemID) end
end

function ns.inspectorPricesChanged()
    if inspector and inspector:IsVisible() then return ns.inspectorRefresh end
end

function ns.holdingsChanged(items, auctions)
    if inspector and inspector:IsVisible() then inspector:UpdateOwned() end
    ns.watchHoldingsChanged(items, auctions)
end
