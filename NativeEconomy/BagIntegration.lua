local _, ns = ...
local E = ns.economy

function ns.initBagButtons()
    local bag, search = ContainerFrameCombinedBags, BagItemSearchBox
    local tools
    local function Button(x, atlas, label, action)
        local button = CreateFrame("Button", nil, tools, "SquareIconButtonTemplate")
        button:SetSize(22,22)
        button:SetPoint("LEFT", x,0)
        if atlas then button:SetAtlas(atlas) else button:SetIcon(E.icon) end
        button:SetTooltipInfo(label)
        button:SetOnClickHandler(action)
    end
    local function Layout()
        if not bag:IsShown() or search:GetParent() ~= bag or not search:IsShown() or InCombatLockdown() then
            if tools then tools:Hide() end
            return
        end
        if not tools then
            tools = CreateFrame("Frame", nil, bag)
            tools:SetSize(48,22)
            Button(0, nil, "NativeEconomy", E.Toggle)
            Button(26, "auctionhouse-icon-favorite", "Watchlist", ns.toggleWatchlist)
        end
        -- Forever anchors search at (62,-37). Mouse mode uses a fixed
        -- width and a sort button. Gamepad mode stretches to the right edge.
        local gamepad = InputUtil.IsGamepadUIEnabled()
        local right = gamepad and 12 or 43
        local inset = right + tools:GetWidth() + 10
        local width = bag:GetWidth() - 62 - inset
        if width < 100 then tools:Hide(); return end
        if gamepad then
            search:SetPoint("TOPRIGHT", bag, "TOPRIGHT", -inset, -37)
        else
            search:SetWidth(math.min(330, width))
        end
        tools:SetPoint("TOPRIGHT", bag, "TOPRIGHT", -right, -35)
        tools:Show()
    end
    -- Blizzard reuses the same search box for separate bags and restores
    -- its own anchors and width on every UpdateSearchBox.
    hooksecurefunc(bag, "UpdateSearchBox", Layout)
    bag:HookScript("OnShow", Layout)
    bag:HookScript("OnSizeChanged", Layout)
    ns.layoutBagButtons = Layout
    Layout()
end
