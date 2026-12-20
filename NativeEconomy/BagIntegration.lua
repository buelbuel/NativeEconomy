local _, ns = ...
local E = ns.economy

function ns.initBagButtons()
    local bag, search = ContainerFrameCombinedBags, BagItemSearchBox
    local button
    if not bag or not search then return end
    local function Layout()
        if InCombatLockdown() then return end
        if not bag:IsShown() or search:GetParent() ~= bag or not search:IsShown() then
            if button then button:Hide() end
            return
        end
        if not button then
            button = CreateFrame("Button", nil, bag, "SquareIconButtonTemplate")
            button:SetSize(22,22)
            button:SetIcon(E.icon)
            button:SetTooltipInfo("NativeEconomy · Toggle last tab")
            button:SetOnClickHandler(ns.toggleBagEconomy)
        end
        -- Forever anchors search at (62,-37). Mouse mode uses a fixed
        -- width and a sort button. Gamepad mode stretches to the right edge.
        local gamepad = InputUtil.IsGamepadUIEnabled()
        local right = gamepad and 12 or 43
        local inset = right + button:GetWidth() + 10
        local width = bag:GetWidth() - 62 - inset
        if width < 100 then button:Hide(); return end
        if gamepad then
            search:SetPoint("TOPRIGHT", bag, "TOPRIGHT", -inset, -37)
        else
            search:SetWidth(math.min(330, width))
        end
        button:SetPoint("TOPRIGHT", bag, "TOPRIGHT", -right, -35)
        button:Show()
    end
    -- Blizzard reuses the same search box for separate bags and restores
    -- its own anchors and width on every UpdateSearchBox.
    hooksecurefunc(bag, "UpdateSearchBox", Layout)
    local function DockContext()
        if ns.openDock then ns.openDock(3) end
    end
    bag:HookScript("OnShow", function() Layout();DockContext() end)
    bag:HookScript("OnHide", function()
        if ns.closeDock then ns.closeDock(3) end
    end)
    bag:HookScript("OnSizeChanged", Layout)
    ns.layoutBagButtons = Layout
    Layout()
end
