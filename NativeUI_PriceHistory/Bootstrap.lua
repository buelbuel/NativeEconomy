local _, ns = ...
local E = ns.economy
local revision = C_AddOns.GetAddOnMetadata("NativeUI_PriceHistory", "Version")
local lastClick = "none"

local function Open(value)
    if type(ns.open) ~= "function" then
        print("NativeUI Price History | Chart code did not initialize. Enable Lua errors and reload.")
        return
    end
    local ok, err = pcall(ns.open, value)
    if not ok then
        print("NativeUI Price History | "..tostring(err))
        geterrorhandler()(err)
    end
end

SLASH_NATIVEUIPRICEHISTORY1 = "/nph"
SlashCmdList.NATIVEUIPRICEHISTORY = function(msg)
    if msg == "" then
        if ns.economy then ns.economy.Toggle() end
        return
    end
    if msg == "wealth" or msg == "gold" then
        if ns.openWealth then ns.openWealth() end
        return
    end
    if msg == "status" then
        print("NativeUI Price History | "..revision.." | chart: "..type(ns.open)..
            " | data: "..(type(ns.data) == "table" and "loaded" or "missing")..
            " | last click: "..lastClick)
        print("NativeUI Price History | tooltip: "..tostring(ns.economy and ns.economy.tooltipHook or "not initialized").." | enabled: "..tostring(ns.economy and ns.economy.Enabled("tooltip")))
        if ns.economy and ns.economy.PriceStatus then print("NativeUI | "..ns.economy.PriceStatus()) end
        if type(ns.data) == "table" then
            print("NativeUI Price History | "..tostring(ns.data.market).." | snapshot: "..tostring(ns.data.updated and date("%d.%m %H:%M", ns.data.updated) or "unknown"))
        end
        return
    end
    Open(msg ~= "" and msg or nil)
end
function NativeUI_OpenPriceHistory(value) Open(value) end

local function Plain(value)
    return not (issecretvalue and issecretvalue(value))
end

local function RowItemID(row)
    if not row or not row.GetRowData then return end
    local data = row:GetRowData()
    if type(data) ~= "table" or (issecrettable and issecrettable(data)) then return end
    local key = data.itemKey
    if type(key) ~= "table" or (issecrettable and issecrettable(key)) then return end
    local id = key.itemID
    if Plain(id) and type(id) == "number" and id > 0 then return id end
end

local function MouseFoci()
    local foci = GetMouseFoci and GetMouseFoci()
    if not foci and GetMouseFocus then foci = {GetMouseFocus()} end
    return foci or {}
end

local function HoveredBagItem()
    for _, focus in ipairs(MouseFoci()) do
        local node = focus
        for i = 1, 24 do
            if not node then break end
            if node.GetBagID and node.GetSlotAndBagID and node.GetID then
                local bag, slot = node:GetBagID(), node:GetID()
                if not Plain(bag) or not Plain(slot) or type(bag) ~= "number"
                    or type(slot) ~= "number" or slot < 1 then return end
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if type(info) ~= "table" or (issecrettable and issecrettable(info)) then return end
                if not Plain(info.itemID) or not info.itemID then return end
                -- Observe safe modified clicks only. Never change a bag button's
                -- protected scripts or accidentally advertise loot/use as a chart-only action.
                if not IsModifiedClick() or not Plain(info.hasLoot) or info.hasLoot
                    or (MerchantFrame and MerchantFrame:IsShown())
                    or (CursorHasItem and CursorHasItem())
                    or IsModifiedClick("EXPANDITEM") or IsModifiedClick("SPLITSTACK") then
                    return nil, "bag click reserved by Blizzard; use /nph with an item ID or link instead"
                end
                return info.itemID
            end
            node = node.GetParent and node:GetParent()
        end
    end
end

local function HoveredProfessionItem()
    local p=ProfessionsFrame
    local page=p and p.CraftingPage
    local form=page and page.SchematicForm
    if not p or not p:IsShown() or not form or not form:IsVisible() then return end
    for _,focus in ipairs(MouseFoci()) do
        local node=focus
        for i=1,24 do
            if not node then break end
            if node==form.OutputIcon then
                if GameTooltip and GameTooltip:IsShown() and GameTooltip.GetOwner and GameTooltip:GetOwner()==node then
                    local _,link=GameTooltip:GetItem()
                    if Plain(link) and link then return link end
                end
                local schema=form.recipeSchematic
                if type(schema)=="table" and not (issecrettable and issecrettable(schema))
                    and Plain(schema.outputItemID) and type(schema.outputItemID)=="number" and schema.outputItemID>0 then
                    return schema.outputItemID
                end
                return
            end
            if node.GetReagentSlotSchematic and node.GetReagent then
                local reagent=node:GetReagent()
                if type(reagent)=="table" and not (issecrettable and issecrettable(reagent))
                    and Plain(reagent.itemID) and type(reagent.itemID)=="number" and reagent.itemID>0 then
                    return reagent.itemID
                end
                return
            end
            if node==form or node==p then break end
            node=node.GetParent and node:GetParent()
        end
        -- Flyouts and item icons use the native item tooltip; only accept
        -- the tooltip belonging to the actual hovered profession control.
        local owner=GameTooltip and GameTooltip:IsShown() and GameTooltip:GetOwner()
        if owner then
            local within=false
            local ancestor=focus
            for i=1,24 do
                if not ancestor then break end
                if ancestor==owner then within=true;break end
                ancestor=ancestor.GetParent and ancestor:GetParent()
            end
            if within then
                ancestor=owner
                for i=1,24 do
                    if not ancestor then break end
                    if ancestor==p then
                        local _,link=GameTooltip:GetItem()
                        if Plain(link) and link then return link end
                        break
                    end
                    ancestor=ancestor.GetParent and ancestor:GetParent()
                end
            end
        end
    end
end

local function HoveredAuctionItem()
    local ah = AuctionHouseFrame
    if not ah or not ah:IsShown() then return end
    local inside = false
    -- Read the actual mouse focus at click time, including cells/icons.
    for _, focus in ipairs(MouseFoci()) do
        local node = focus
        local candidate
        for i = 1, 24 do
            if not node then break end
            candidate = candidate or RowItemID(node)
            if node == ah then
                inside = true
                if candidate then return candidate end
                break
            end
            node = node.GetParent and node:GetParent()
        end
    end
    -- Some table cells are not the mouse focus. Examine only visible
    -- browse rows, once per explicit click, never on a frame update.
    local browse = ah.BrowseResultsFrame
    local list = browse and browse:IsShown() and browse.ItemList
    local scroll = list and list.ScrollBox
    if scroll and scroll.ForEachFrame then
        local id
        scroll:ForEachFrame(function(row)
            if not id and row:IsVisible() and row:IsMouseOver() then
                id = RowItemID(row)
            end
        end)
        if id then return id end
    end
    if inside and GameTooltip and GameTooltip:IsShown() then
        local _, link = GameTooltip:GetItem()
        if Plain(link) and link then return link end
        local data = GameTooltip.GetTooltipData and GameTooltip:GetTooltipData()
        if type(data) == "table" and not (issecrettable and issecrettable(data))
            and Plain(data.type) and data.type == Enum.TooltipDataType.Item and Plain(data.id) then
            return data.id
        end
    end
end

local function OnMouseDown(button)
    if button ~= "RightButton" or not IsAltKeyDown() or IsControlKeyDown() or IsShiftKeyDown() or InCombatLockdown() then return end
    local success, item, reason = pcall(function()
        local bagItem, bagReason = HoveredBagItem()
        if bagItem or bagReason then return bagItem, bagReason end
        return HoveredProfessionItem() or HoveredAuctionItem()
    end)
    if not success then
        lastClick = "error: "..tostring(item)
        print("NativeUI Price History | "..lastClick)
        return
    end
    if not item then
        lastClick = reason or "no supported item under mouse"
        if reason then print("NativeUI Price History | "..lastClick) end
        return
    end
    lastClick = tostring(item)
    -- Snapshot the item before Blizzard's click changes the tooltip.
    -- Open after the native mouse handler, without replacing protected scripts.
    C_Timer.After(0, function() Open(item) end)
end

local UI = NativeUI
-- Keep the chart and its commands usable even with an older NativeUI core.
local ok, store = pcall(UI.Register, "PriceHistory")
if not ok then store = nil end
local registered = store ~= nil
if not store then
    store = {}
    print("NativeUI | Price History: update the NativeUI core for integrated settings.")
end

function E.DefaultDays()
    return E.periods[store.period] or 7
end
local function RegisterSettings(category,layout)
    if layout then
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Data by Umbral Market — https://umbralmarket.com/forever"))
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Alt + Right Click an auction, bag or profession item."))
    end
    local setting=Settings.RegisterProxySetting(category,"NativeUI_PriceHistory_DefaultPeriod",
        Settings.VarType.Number,"Default period",2,function() return E.periods[store.period] and store.period or 2 end,
        function(v) store.period=v; ns.inspectorRefresh(E.DefaultDays()) end)
    Settings.CreateDropdown(category,setting,function()
        local options=Settings.CreateControlTextContainer()
        for i,days in ipairs(E.periods) do options:Add(i,E.PeriodLabel(days)) end
        return options:GetData()
    end,"Choose the initial item chart period.")
    for _, option in ipairs({{"tooltip","AH prices in item tooltips"},{"wealth","Track wealth and gold"},{"crafting","Show recipe list profit"}}) do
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
if registered then UI.settings.PriceHistory=RegisterSettings end
UI.initialized.PriceHistory=true

local listener = CreateFrame("Frame")
listener:RegisterEvent("PLAYER_LOGIN")
listener:SetScript("OnEvent", function(self, event, arg, success)
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent(event)
        ns.initEconomy()
        ns.wealthEvent(event)
        ns.craftingEvent(event)
        ns.initFavorites()
        ns.initBagButtons()
        for _, name in ipairs({
            "GLOBAL_MOUSE_DOWN", "ADDON_LOADED", "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE",
            "PLAYER_MONEY", "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED",
            "PLAYERBANKSLOTS_CHANGED", "BANK_TABS_CHANGED", "OWNED_AUCTIONS_UPDATED",
            "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "REPLICATE_ITEM_LIST_UPDATE",
            "AUCTION_HOUSE_FAVORITES_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
            "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "AUCTION_HOUSE_BROWSE_FAILURE",
            "ITEM_KEY_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT",
            "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
        }) do self:RegisterEvent(name) end
        print("NativeUI Price History | "..revision.." | chart: "..(type(ns.open) == "function" and "ready" or "FAILED").." | Alt + Right Click in AH, bags or professions.")
        if store.reopenItem then
            local item, days = store.reopenItem, E.periods[store.reopenPeriod]
            store.reopenItem, store.reopenPeriod = nil, nil
            C_Timer.After(0, function()
                Open(item)
                if days then ns.inspectorRefresh(days) end
            end)
        end
    elseif event == "GLOBAL_MOUSE_DOWN" then
        OnMouseDown(arg)
    elseif event == "ITEM_DATA_LOAD_RESULT" then
        if success then ns.inspectorItemLoaded(arg) end
    elseif event == "ADDON_LOADED" or event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE" then
        ns.craftingEvent(event, arg)
    elseif event == "AUCTION_HOUSE_SHOW" or event == "AUCTION_HOUSE_CLOSED" then
        ns.wealthEvent(event)
        ns.scanEvent(event)
        ns.favoriteEvent(event)
    elseif event == "PLAYER_REGEN_ENABLED" then
        ns.layoutBagButtons()
        ns.wealthEvent(event)
        ns.craftingEvent(event)
        ns.scanEvent(event)
        ns.updateInventory()
    elseif event == "REPLICATE_ITEM_LIST_UPDATE" or event == "PLAYER_REGEN_DISABLED" then
        ns.scanEvent(event)
    elseif event == "ITEM_KEY_ITEM_INFO_RECEIVED" or event == "AUCTION_HOUSE_FAVORITES_UPDATED"
        or event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED"
        or event == "AUCTION_HOUSE_BROWSE_FAILURE" then
        ns.favoriteEvent(event, arg)
    else
        ns.wealthEvent(event)
        if event == "BAG_UPDATE_DELAYED" and not InCombatLockdown() then ns.updateInventory() end
    end
end)
