local _, ns = ...
local E = ns.economy
local revision = C_AddOns.GetAddOnMetadata("NativeEconomy", "Version")
local lastClick = "none"
BINDING_HEADER_NATIVECONOMY = "NativeEconomy"
BINDING_NAME_NATIVECONOMY_INSPECT = "Inspect hovered item"

local function Open(value)
    if type(ns.open) ~= "function" then
        print("NativeEconomy | Chart code did not initialize. Enable Lua errors and reload.")
        return
    end
    local ok, err = pcall(ns.open, value)
    if not ok then
        print("NativeEconomy | "..tostring(err))
        geterrorhandler()(err)
    end
end

SLASH_NATIVECONOMY1 = "/ne"
SlashCmdList.NATIVECONOMY = function(msg)
    if msg == "" then
        E.Toggle()
        return
    end
    if msg == "options" then
        if ns.category then Settings.OpenToCategory(ns.category:GetID()) end
        return
    end
    if msg == "wealth" or msg == "gold" then
        ns.openWealth()
        return
    end
    if msg=="history" then ns.openHistory();return end
    if msg == "search" then
        ns.openTab(5)
        return
    end
    local statusID=tonumber(msg:match("^status%s+(%d+)$"))
    if msg == "status" or statusID then
        print("NativeEconomy | "..revision.." | chart: "..type(ns.open)..
            " | data: "..(type(ns.data) == "table" and "loaded" or "missing")..
            " | inspect key: "..(GetBindingKey("NATIVECONOMY_INSPECT") or "unbound")..
            " | last inspection: "..lastClick)
        print("NativeEconomy | tooltip enabled: "..tostring(E.Enabled("tooltip")))
        print("NativeEconomy | "..E.PriceStatus())
        print("NativeEconomy | Import · "..E.ImportStatus())
        print("NativeEconomy | Owned auctions · "..E.OwnedStatus())
        if statusID then print("NativeEconomy | #"..statusID.." · "..E.PriceStatus(statusID)) end
        E.HistoryStatus(statusID or 2447)
        E.LedgerStatus()
        local db = NativeEconomyCharacterDB
        local market = E.Market() or "unknown"
        local wealth = db.markets and db.markets[market]
        local scans = E.LocalScans()
        print("NativeEconomy |", market, "· wealth", wealth and #wealth.history or 0,
            "· scans", scans and #scans.hours or 0, "· days", scans and #scans.days or 0)
        if type(ns.data) == "table" then
            print("NativeEconomy | "..tostring(ns.data.market).." | snapshot: "..tostring(E.Number(ns.data.updated) and ns.data.updated<=time() and date("%d.%m %H:%M", ns.data.updated) or "unknown"))
        end
        return
    end
    Open(msg)
end
function NativeEconomy_OpenItem(value) Open(value) end

local function Plain(value)
    return not (issecretvalue and issecretvalue(value))
end

local function RowItemID(row)
    if not row or not row.GetRowData then return end
    local data = row:GetRowData()
    if not E.Table(data) then return end
    local key = data.itemKey
    if not E.Table(key) then return end
    local id = key.itemID
    if Plain(id) and type(id) == "number" and id > 0 then return id end
end

-- Forever's ContainerFrameItemButtonMixin:OnClick selects the normal
-- use/sell/transfer path when RightButtonUp isn't a modified click.
local function BagRestriction(info)
    if not IsModifiedClick() then return "IsModifiedClick() false on release" end
    if not Plain(info.hasLoot) or info.hasLoot then return "lootable or restricted item" end
    if MerchantFrame and MerchantFrame:IsShown() then return "merchant open" end
    if CursorHasItem() or GetCursorInfo() or SpellIsTargeting() then return "busy cursor" end
    for _,action in ipairs({"EXPANDITEM","SPLITSTACK","CHATLINK","DRESSUP"}) do
        if IsModifiedClick(action) or GetModifiedClick(action)=="ALT-BUTTON2" then return action end
    end
end

local function HoveredBagItem(foci,click)
    for _, focus in ipairs(foci) do
        local node = focus
        for i = 1, 24 do
            if not node or node:IsForbidden() then break end
            if node.GetBagID and node.GetSlotAndBagID and node.GetID then
                local bag, slot = node:GetBagID(), node:GetID()
                if not Plain(bag) or type(bag)~="number" or not E.Number(slot) or slot<1 then
                    return nil,"invalid bag slot"
                end
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if not E.Table(info) or not E.ItemID(info.itemID) then return nil,"no readable bag item" end
                if click then
                    local reason=BagRestriction(info)
                    if reason then return nil,reason end
                end
                return info.itemID,nil,node
            end
            node = node.GetParent and node:GetParent()
        end
    end
end

local function HoveredProfessionItem(foci)
    local p=ProfessionsFrame
    local page=p and p.CraftingPage
    local form=page and page.SchematicForm
    if not p or not p:IsShown() or not form or not form:IsVisible() then return end
    for _,focus in ipairs(foci) do
        local node=focus
        for i=1,24 do
            if not node or node:IsForbidden() then break end
            if node==form.OutputIcon then
                if GameTooltip and GameTooltip:IsShown() and GameTooltip.GetOwner and GameTooltip:GetOwner()==node then
                    local _,link=GameTooltip:GetItem()
                    if Plain(link) and link then return link end
                end
                local schema=form.recipeSchematic
                if E.Table(schema)
                    and Plain(schema.outputItemID) and type(schema.outputItemID)=="number" and schema.outputItemID>0 then
                    return schema.outputItemID
                end
                return
            end
            if node.GetReagentSlotSchematic and node.GetReagent then
                local reagent=node:GetReagent()
                if E.Table(reagent)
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

local function HoveredAuctionItem(foci)
    local ah = AuctionHouseFrame
    if not ah or not ah:IsShown() then return end
    local inside = false
    -- Read the actual mouse focus at click time, including cells/icons.
    for _, focus in ipairs(foci) do
        local node = focus
        local candidate
        for i = 1, 24 do
            if not node or node:IsForbidden() then break end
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
    if inside and scroll and scroll.ForEachFrame then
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
        local data = GameTooltip:GetPrimaryTooltipData()
        if E.Table(data)
            and Plain(data.type) and data.type == Enum.TooltipDataType.Item and Plain(data.id) then
            return data.id
        end
    end
end

local function HoveredItem(click)
    local foci=GetMouseFoci()
    local item,reason,button=HoveredBagItem(foci,click)
    if item or reason then return item,reason,button end
    return HoveredProfessionItem(foci) or HoveredAuctionItem(foci)
end

local function ResolveHovered(click)
    if InCombatLockdown() then lastClick="combat";return end
    local ok,item,reason,button=pcall(HoveredItem,click)
    if not ok then lastClick="unreadable mouse focus";return end
    lastClick=reason or (item and tostring(item)) or "no supported item under mouse"
    return item,button
end

function NativeEconomy_InspectHoveredItem()
    local item=ResolveHovered(false)
    if item then Open(item) end
end

-- Observe only. A keybinding reads the same controls without dispatching
-- a mouse event. A bag gesture must still match on button release.
local pressed,bagButton,modifiedOnPress
local function AltOnly()
    return IsAltKeyDown() and not IsControlKeyDown() and not IsShiftKeyDown()
end
local function OnMouseDown(button)
    if button~="RightButton" then return end
    pressed,bagButton=nil,nil
    if AltOnly() then
        pressed,bagButton=ResolveHovered(false)
        modifiedOnPress=bagButton and IsModifiedClick()
    end
end
local function OnMouseUp(button)
    if button~="RightButton" or not pressed then return end
    local item,bag=pressed,bagButton
    pressed,bagButton=nil,nil
    if not AltOnly() or InCombatLockdown() then lastClick="gesture cancelled";return end
    if bag then
        local current,control=ResolveHovered(true)
        lastClick=lastClick.." (IsModifiedClick on press: "..tostring(modifiedOnPress)..")"
        if not current then return end
        if current~=item or control~=bag then lastClick="bag item changed";return end
    end
    C_Timer.After(0,function() if not InCombatLockdown() then Open(item) end end)
end

local listener = CreateFrame("Frame")
listener:RegisterEvent("PLAYER_LOGIN")
listener:SetScript("OnEvent", function(self, event, arg, second, auctionID)
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent(event)
        if type(NativeEconomyDB)~="table" then NativeEconomyDB={} end
        ns.initEconomy()
        ns.wealthEvent(event)
        ns.craftingEvent(event)
        ns.initFavorites()
        ns.initPurchases()
        E.ObserveOrders()
        ns.prepareWindow()
        if not ns.initBagButtons() then self:RegisterEvent("ADDON_LOADED") end
        for _, name in ipairs({
            "MODIFIER_STATE_CHANGED", "GLOBAL_MOUSE_DOWN", "GLOBAL_MOUSE_UP", "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE",
            "PLAYER_MONEY", "BAG_UPDATE", "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED",
            "PLAYERBANKSLOTS_CHANGED", "BANK_TABS_CHANGED", "OWNED_AUCTIONS_UPDATED", "AUCTION_HOUSE_THROTTLED_SYSTEM_READY",
            "ITEM_PURCHASED", "AUCTION_HOUSE_PURCHASE_COMPLETED", "AUCTION_HOUSE_SHOW_ERROR",
            "COMMODITY_PRICE_UPDATED", "COMMODITY_PRICE_UNAVAILABLE", "COMMODITY_PURCHASE_FAILED",
            "COMMODITY_PURCHASED", "COMMODITY_PURCHASE_SUCCEEDED",
            "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", "AUCTION_HOUSE_SHOW_NOTIFICATION",
            "AUCTION_CANCELED", "AUCTION_HOUSE_AUCTIONS_EXPIRED", "AUCTION_HOUSE_AUCTION_CREATED",
            "MAIL_SHOW", "MAIL_INBOX_UPDATE", "MAIL_SUCCESS", "MAIL_CLOSED", "PLAYER_LOGOUT",
            "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "REPLICATE_ITEM_LIST_UPDATE",
            "AUCTION_HOUSE_FAVORITES_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
            "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "AUCTION_HOUSE_BROWSE_FAILURE",
            "ITEM_DATA_LOAD_RESULT","AUCTION_HOUSE_POST_ERROR","ITEM_KEY_ITEM_INFO_RECEIVED", "ITEM_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_ADDED",
            "COMMODITY_SEARCH_RESULTS_UPDATED", "COMMODITY_SEARCH_RESULTS_ADDED",
            "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED",
        }) do self:RegisterEvent(name) end
        ns.registerSettings()
    elseif event == "ADDON_LOADED" then
        if ns.initBagButtons() then self:UnregisterEvent(event) end
    elseif event=="ITEM_DATA_LOAD_RESULT" then E.NameLoaded(arg)
    elseif event=="AUCTION_HOUSE_POST_ERROR" then E.PostFailed()
    elseif event == "MODIFIER_STATE_CHANGED" then
        if Plain(arg) and (arg=="LSHIFT" or arg=="RSHIFT") and E.Enabled("selling") and not InCombatLockdown() then
            E.RefreshTooltips()
        end
    elseif event == "GLOBAL_MOUSE_DOWN" then
        if Plain(arg) then OnMouseDown(arg) end
    elseif event == "GLOBAL_MOUSE_UP" then
        if Plain(arg) then OnMouseUp(arg) end
    elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_CLOSE" then
        ns.craftingEvent(event)
    elseif event == "AUCTION_HOUSE_SHOW" or event == "AUCTION_HOUSE_CLOSED" then
        ns.wealthEvent(event)
        ns.scanEvent(event)
        ns.favoriteEvent(event)
        if event=="AUCTION_HOUSE_CLOSED" then
            ns.closeDock(2)
        else ns.openDock(2) end
    elseif event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then
        if ns.refreshDock then ns.refreshDock(true) end
    elseif event == "PLAYER_REGEN_ENABLED" then
        ns.prepareWindow()
        ns.resumeDockOpen()
        if ns.initBagButtons() then self:UnregisterEvent("ADDON_LOADED") end
        if ns.refreshDock then ns.refreshDock(true) end
        ns.wealthEvent(event)
        ns.craftingEvent(event)
        ns.scanEvent(event)
        ns.holdingsChanged()
    elseif event == "REPLICATE_ITEM_LIST_UPDATE" or event == "PLAYER_REGEN_DISABLED" then
        ns.scanEvent(event)
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "COMMODITY_SEARCH_RESULTS_ADDED"
        or event == "ITEM_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_ADDED" then
        ns.searchEvent(event,arg)
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        ns.searchEvent(event,arg)
        ns.favoriteEvent(event,arg)
    elseif event == "ITEM_KEY_ITEM_INFO_RECEIVED" or event == "AUCTION_HOUSE_FAVORITES_UPDATED"
        or event == "AUCTION_HOUSE_BROWSE_FAILURE" then
        ns.favoriteEvent(event, arg)
    else
        ns.wealthEvent(event,arg,auctionID,second)
        if event == "BAG_UPDATE_DELAYED" and not E.Enabled("wealth") and not InCombatLockdown() then ns.holdingsChanged() end
    end
end)
