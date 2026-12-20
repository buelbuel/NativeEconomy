local _, ns = ...
local E = ns.economy

function ns.initBagButtons()
    local bag, search = ContainerFrameCombinedBags, BagItemSearchBox
    local tools
    local function Button(x, icon, label, action)
        local button = CreateFrame("Button", nil, tools, "SquareIconButtonTemplate")
        button:SetSize(22,22)
        button:SetPoint("LEFT", x,0)
        if icon=="auctionhouse-icon-favorite" then button:SetAtlas(icon) else button:SetIcon(icon) end
        button:SetTooltipInfo(label)
        button:SetOnClickHandler(action)
    end
    local function Layout()
        if InCombatLockdown() then return end
        if not bag:IsShown() or search:GetParent() ~= bag or not search:IsShown() then
            if tools then tools:Hide() end
            return
        end
        if not tools then
            tools = CreateFrame("Frame", nil, bag)
            tools:SetSize(22,22)
            Button(0, E.icon, "NativeEconomy · Open last tab", ns.toggleBagEconomy)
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
    local function DockContext()
        if E.DockMode()==3 and ns.refreshDock then ns.refreshDock(true) end
    end
    bag:HookScript("OnShow", function() Layout();DockContext() end)
    bag:HookScript("OnHide", function()
        if ns.closeDock then ns.closeDock(3) end
    end)
    bag:HookScript("OnSizeChanged", Layout)
    ns.layoutBagButtons = Layout
    Layout()
end
