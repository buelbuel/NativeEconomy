local _, ns = ...
local E = ns.economy

local dockBag, layoutBag
function ns.initBagButtons()
    local bag, search = ContainerFrameCombinedBags, BagItemSearchBox
    if not bag then return end
    -- Dock visibility is independent of the search box and cosmetic launcher.
    if dockBag~=bag then
        dockBag=bag
        bag:HookScript("OnShow",function() ns.openDock(3) end)
        bag:HookScript("OnHide",function() ns.closeDock(3) end)
        if bag:IsVisible() then ns.openDock(3) end
    end
    if not search or layoutBag==bag then return end
    layoutBag=bag
    local button
    local function Layout()
        if InCombatLockdown() then return end
        if not bag:IsShown() or search:GetParent() ~= bag or not search:IsShown() then
            if button then button:Hide() end
            return
        end
        if not button then
            button = CreateFrame("Button", nil, bag, "SquareIconButtonTemplate")
            button:SetSize(28,26)
            button.Icon:SetSize(16,16)
            button.Icon:SetPoint("CENTER",-1,0)
            local glow=button:GetHighlightTexture()
            glow:ClearAllPoints()
            glow:SetSize(24,23)
            glow:SetPoint("CENTER")
            button:SetIcon(E.icon)
            button:SetTooltipInfo("NativeEconomy · Toggle last tab")
            button:SetOnClickHandler(E.Toggle)
        end
        -- Forever anchors search at (62,-37). Mouse mode uses a fixed
        -- width and a sort button. Gamepad mode stretches to the right edge.
        local gamepad = InputUtil.IsGamepadUIEnabled()
        local right = gamepad and 12 or 41
        local inset = right + button:GetWidth() + 10
        local width = bag:GetWidth() - 62 - inset
        if width < 100 then button:Hide(); return end
        if gamepad then
            search:SetPoint("TOPRIGHT", bag, "TOPRIGHT", -inset, -37)
        else
            search:SetWidth(math.min(330, width))
        end
        button:SetPoint("TOPRIGHT", bag, "TOPRIGHT", -right, -34)
        button:Show()
    end
    -- Blizzard reuses the same search box for separate bags and restores
    -- its own anchors and width on every UpdateSearchBox.
    hooksecurefunc(bag, "UpdateSearchBox", Layout)
    bag:HookScript("OnShow", Layout)
    bag:HookScript("OnSizeChanged", Layout)
    ns.layoutBagButtons = Layout
    Layout()
end
