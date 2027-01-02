local _, ns = ...
local GameTooltip=ns.economy.Tooltip()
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
    E.StyleControl(box,"input")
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
    copy:SetScript("OnLeave", E.HideTip)
    box:SetScript("OnShow", function() parent.status:Hide() end)
    box:SetScript("OnHide", function() box:ClearFocus(); parent.status:Show() end)
    return box
end

local function UpdateOwned(view)
    local count = E.OwnedQuantity(view.itemID)
    local price = E.MarketValue(view.itemID)
    view.owned:SetText(count or "—")
    view.owned:SetTextColor(unpack(count and E.colors.inventory or E.colors.missing))
    E.Value(view.value, count and price and count*price, E.colors.inventory)
    local owner = GameTooltip:GetOwner()
    if owner == view.valueHover or owner == view.quantityHover then E.RefreshOwnedTooltip() end
end

local function Depth(view)
    local book,at,source=E.Depth(view.itemID,view.variant)
    local panel=view.depth
    local total=0
    if book then
        local _,priceAt,priceSource=E.PriceInfo(view.itemID,view.variant)
        local age=at==priceAt and source==priceSource and "" or (" · %dm old"):format(math.floor((time()-at)/60))
        panel.title:SetText(source..age.." · "..book.total.." units")
    else
        panel.title:SetText("Scan the faction AH or complete an item search for depth.")
    end
    for i,line in ipairs(panel.rows) do
        local k=4*i-3
        local price=book and book[k]
        line:SetShown(price~=nil)
        line.fill:SetShown(price~=nil)
        if price then
            local n=book[k+1]
            total=total+n
            line.fill:SetWidth(math.max(1,110*n/book.total))
            line:SetText(("%s / unit     × %d     ·     %d cumulative"):format(E.Money(price,true),n,total))
        end
    end
    panel.summary:SetText(book and book.mixed and "Mixed variants · search one variant in the AH." or "")
end

local function UpdatePrice(view)
    E.Value(view.market,E.MarketValue(view.itemID,view.variant),E.colors.gold)
    E.Value(view.latest,E.Price(view.itemID,view.variant),E.colors.gold)
    view.status:SetText(E.PriceStatus(view.itemID,view.variant))
    UpdateOwned(view)
    if view.depth:IsShown() then Depth(view) end
end

local function PriceChart(view)
    UpdatePrice(view)
    if view.depth:IsShown() then return end
    local plot = view.plot
    local points, start, finish = E.History(view.itemID, plot.days == 1, plot.days)
    local localData,provider=points.coverage.localData.n,points.coverage.provider.n
    local sources=localData and provider and "Local AH + Umbral Market" or localData and "Local AH" or "Umbral Market"
    if not points[1] then
        sources=points.edge and "Last known before this period" or "No observations"
        if points.dayOnly then
            sources=points.edge and "Last known · newer daily low" or "Daily low only"
        end
    elseif #points==1 then
        sources=points[1].source.." · one observation"
    end
    view.coverage:SetText("Base item · "..sources)
    -- Historical rows have no variant identity. Keep both the line and
    -- the current reference on the same basis even for a suffix selection.
    local reference=E.MarketValue(view.itemID)
    if plot.samples~=points or plot.start~=start or plot.reference~=reference then
        plot.reference=reference
        plot:Draw({{key="price",label="Observed price · base item",color=E.colors.gold,
            points=points,reference=reference}},start,finish)
    end
end

local function ShowItem(view, id, entry)
    view.itemID,view.variant = id,entry and entry.variant
    view.link:Hide()
    local name, icon = E.ItemInfo(id, entry)
    local panel = view:GetParent()
    panel:SetTitle("NativeEconomy · "..(panel.section and panel.section.." · " or "")..name)
    panel:SetPortraitToAsset(icon)
    panel:SetPortraitTexCoord(0,1,0,1)
    view:Show()
    PriceChart(view)
end

-- Shared by the lists and Search.
function E.Inspector(panel, days, onPeriod)
    local view = CreateFrame("Frame", nil, panel)
    view:SetPoint("TOPRIGHT")
    view:SetPoint("BOTTOMRIGHT")
    view:SetWidth(560)
    view.ShowItem, view.UpdateOwned, view.UpdatePrice = ShowItem, UpdateOwned, UpdatePrice
    local stats={}
    local fields = {"market", "latest", "owned", "value"}
    for i, name in ipairs({"Market Value", "Latest Price", "Owned", "Owned Value"}) do
        local x = 20 + (i-1)*132
        local label = E.Text(view, "GameFontHighlightSmall", x, -45, 124)
        label:SetText(name)
        label:SetTextColor(unpack(i <= 2 and E.colors.gold or E.colors.inventory))
        local value = E.Text(view, "GameFontHighlight", x, -62, 124)
        value:SetWordWrap(false)
        view[fields[i]] = value
        stats[i]={label=label,value=value}
        if i >= 3 then
            local hover = CreateFrame("Frame", nil, view)
            hover:SetPoint("TOPLEFT", x, -40)
            stats[i].hover=hover
            hover:SetSize(124, 42)
            hover:EnableMouse(true)
            hover.neRefresh=E.OwnedTooltip
            hover:SetScript("OnEnter", E.OwnedTooltip)
            hover:SetScript("OnLeave", E.HideTip)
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
    depth.title=E.Text(depth,"GameFontNormalSmall",0,0,480)
    depth.rows={}
    for i=1,5 do
        local line=E.Text(depth,"GameFontHighlightSmall",0,-i*18,350)
        line:SetWordWrap(false)
        line.fill=depth:CreateTexture(nil,"ARTWORK")
        line.fill:SetHeight(4)
        line.fill:SetPoint("TOPLEFT",355,-i*18-4)
        line.fill:SetColorTexture(.58,.81,.77,.56)
        depth.rows[i]=line
    end
    depth.summary=E.Text(depth,"GameFontHighlightSmall",0,-110,480)
    view.coverage=E.Text(view,"GameFontDisableSmall",20,-120,292)
    view.coverage:SetWordWrap(false)
    local key=view.plot:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    key:SetPoint("TOPRIGHT",view,"TOPRIGHT",-20,-120)
    key:SetText("MV · Current Market Value")
    key:SetTextColor(unpack(E.colors.net))
    key:Hide()
    view.plot.referenceKey=key
    view.plot.top=148
    depth:Hide()
    function view:Layout(width)
        local w=(width-40)/4
        for i,pair in ipairs(stats) do
            local x=20+(i-1)*w
            pair.label:SetPoint("TOPLEFT",x,-45)
            pair.label:SetWidth(w-6)
            pair.value:SetPoint("TOPLEFT",x,-62)
            pair.value:SetWidth(w-6)
            if pair.hover then pair.hover:SetPoint("TOPLEFT",x,-40);pair.hover:SetWidth(w) end
        end
        self.status:SetWidth(width-205)
        self.link:SetWidth(width-220)
        depth.summary:SetWidth(width-40)
    end
    function view:SetDepth(show)
        depth:SetShown(show)
        self.plot:SetShown(not show)
        self.coverage:SetShown(not show)
        for _,button in pairs(self.plot.buttons) do button:SetShown(not show) end
        self.history:SetEnabled(show)
        self.ladder:SetEnabled(not show)
    end
    function view:SetHistoryOnly(only)
        self:SetDepth(false)
        self.history:SetShown(not only)
        self.ladder:SetShown(not only)
    end
    local function Mode(show)
        view:SetDepth(show)
        PriceChart(view)
    end
    view.history=E.Button(view,"History",20,-94,84,function() Mode(false) end,nil,false,true)
    view.ladder=E.Button(view,"Market depth",105,-94,122,function() Mode(true) end,nil,false,true)
    view:SetScript("OnHide", function() view.link:Hide() end)
    view:Hide()
    return view
end

function ns.open(value)
    local GameTooltip=_G.GameTooltip
    if issecretvalue(value) then return end
    -- Explicit searches need no access to the live Blizzard tooltip.
    if InCombatLockdown() then return ns.openView("allItems",false,value or "") end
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
    ns.openView("allItems",false,value or "")
end
