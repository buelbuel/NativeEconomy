local _, ns = ...
local E = ns.economy

local launcher
function ns.initBagButtons()
    if launcher then return true end
    local bag=ContainerFrameCombinedBags
    if not bag or not bag.CloseButton or InCombatLockdown() then return end

    -- The combined frame owns this title strip even when Blizzard moves
    -- BagItemSearchBox to a separate bag or stretches it for gamepad input.
    -- Inherit the bag's visibility and scale without any combat-time layout.
    local close=bag.CloseButton
    local button=CreateFrame("Button",nil,bag,"SquareIconButtonTemplate")
    button:SetSize(24,24)
    button:SetPoint("RIGHT",close,"LEFT",-2,0)
    button:SetFrameLevel(close:GetFrameLevel()+1)
    button.Icon:SetSize(16,16)
    button:SetIcon(E.icon)
    button:SetTooltipInfo("NativeEconomy · Toggle last view")
    button:SetOnClickHandler(E.Toggle)
    launcher=button

    bag:HookScript("OnShow",function() ns.openDock(3) end)
    bag:HookScript("OnHide",function() ns.closeDock(3) end)
    if bag:IsVisible() then ns.openDock(3) end
    return true
end
