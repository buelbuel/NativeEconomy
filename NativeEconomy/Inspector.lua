local _, ns = ...
local E = ns.economy
local fallback = "Interface\\Icons\\INV_Misc_QuestionMark"

function E.ItemID(value)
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
    if owner == view.valueHover or owner == view.quantityHover then E.RefreshOwnedTooltip() end
end

local function Depth(view)
    local book=E.Depth(view.itemID)
    local panel=view.depth
    local total=0
    panel.title:SetText(book and ("Buyouts · "..book.total.." units · "..book.source.." "..date("%H:%M",book.at))
        or "Scan the faction AH or complete an item search for depth.")
    for i,line in ipairs(panel.rows) do
        local price=book and book[2*i-1]
        line:SetShown(price~=nil)
        if price then
            local n=book[2*i]
            total=total+n
            line:SetText(("Level %d     %s / unit     × %d     ·     %d cumulative"):format(i,E.Money(price,true),n,total))
        end
    end
end

local function UpdatePrice(view)
    E.Value(view.latest,E.Price(view.itemID),E.colors.gold)
    view.status:SetText(E.PriceStatus(view.itemID))
    UpdateOwned(view)
    if view.depth:IsShown() then Depth(view) end
end

local function PriceChart(view)
    view.status:SetText(E.PriceStatus(view.itemID))
    if view.depth:IsShown() then Depth(view);return end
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

-- Shared by the lists and Search.
function E.Inspector(panel, days, onPeriod)
    local view = CreateFrame("Frame", nil, panel)
    view:SetPoint("TOPRIGHT")
    view:SetPoint("BOTTOMRIGHT")
    view:SetWidth(560)
    view.ShowItem, view.UpdateOwned, view.UpdatePrice = ShowItem, UpdateOwned, UpdatePrice
    local fields = {"latest", "median", "owned", "value"}
    for i, name in ipairs({"Latest Price", "7d Median", "Owned Quantity", "Owned Value"}) do
        local x = 20 + (i-1)*132
        local label = E.Text(view, "GameFontHighlightSmall", x, -45, 124)
        label:SetText(name)
        label:SetTextColor(unpack(i <= 2 and E.colors.gold or E.colors.inventory))
        local value = E.Text(view, "GameFontHighlight", x, -62, 124)
        value:SetWordWrap(false)
        view[fields[i]] = value
        if i >= 3 then
            local hover = CreateFrame("Frame", nil, view)
            hover:SetPoint("TOPLEFT", x, -40)
            hover:SetSize(124, 42)
            hover:EnableMouse(true)
            hover.neRefresh=E.OwnedTooltip
            hover:SetScript("OnEnter", E.OwnedTooltip)
            hover:SetScript("OnLeave", GameTooltip_Hide)
            view[i==3 and "quantityHover" or "valueHover"] = hover
        end
    end
    view.status = E.Text(view, "GameFontHighlightSmall", 20, 0, 340)
    view.status:ClearAllPoints();view.status:SetPoint("BOTTOMLEFT",20,23)
    view.link = CopyLink(view)
    view.plot = E.Chart(view, days, function(period)
        if onPeriod then onPeriod(period) end
        PriceChart(view)
    end)
    local depth=CreateFrame("Frame",nil,view)
    view.depth=depth
    depth:SetPoint("TOPLEFT",20,-127)
    depth:SetPoint("BOTTOMRIGHT",-20,64)
    depth.title=E.Text(depth,"GameFontNormalSmall",0,0,510)
    depth.rows={}
    for i=1,5 do depth.rows[i]=E.Text(depth,"GameFontHighlightSmall",0,-i*20,510) end
    depth:Hide()
    function view:SetDepth(show)
        depth:SetShown(show)
        self.plot:SetShown(not show)
        for _,button in pairs(self.plot.buttons) do button:SetShown(not show) end
        self.toggle:SetText(show and "Price chart" or "Market depth")
    end
    view.toggle=E.Button(view,"Market depth",20,-94,135,function()
        view:SetDepth(not depth:IsShown())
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
    if issecretvalue(value) then return end
    if not value or value == "" then
        if GameTooltip:IsShown() then
            local _, link = GameTooltip:GetItem()
            if issecretvalue(link) then return end
            value = link
            if not value then
                local data = GameTooltip:GetPrimaryTooltipData()
                if E.Table(data) and not issecretvalue(data.type) and data.type == Enum.TooltipDataType.Item then value = data.id end
            end
        end
    end
    if issecretvalue(value) then return end
    ns.openTab(5,false,value or "")
end
