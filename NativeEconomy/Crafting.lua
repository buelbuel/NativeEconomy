local _,ns=...
local E=ns.economy
local rows=setmetatable({},{__mode="k"})
local list,queued
local recipes,estimates
local dependents={}
local function Index(item,id)
    local set=dependents[item] or {}
    dependents[item]=set
    set[id]=true
end

-- Keep only the output and unambiguous required reagents for this
-- profession. ScrollBox recycling and price changes reuse these quantities.
local function Requirements(id)
    local ok,s=pcall(C_TradeSkillUI.GetRecipeSchematic,id,false)
    if not ok or not E.Table(s) then return end
    if issecretvalue(s.isRecraft) or s.isRecraft or not E.Number(s.outputItemID) or s.outputItemID==0 or not E.Number(s.quantityMin)
        or s.quantityMin<1 or not E.Number(s.quantityMax) or s.quantityMax<s.quantityMin
        or not E.Table(s.reagentSlotSchematics) then return false end
    local items={output=s.outputItemID,count=s.quantityMin,max=s.quantityMax,variable=s.quantityMax>s.quantityMin}
    for _,slot in ipairs(s.reagentSlotSchematics) do
        if not E.Table(slot) or issecretvalue(slot.required) then return false end
        if slot.required then
            local r=slot.reagents
            if not E.Table(r) or #r~=1 or not E.Table(r[1]) or not E.Number(r[1].itemID)
                or r[1].itemID==0 or not E.Number(slot.quantityRequired) or slot.quantityRequired==0 then return false end
            items[#items+1]=r[1].itemID
            items[#items+1]=slot.quantityRequired
        else items.optional=true end
    end
    if #items>0 then return items end
end

local function Estimate(recipe)
    if not E.Table(recipe) or not E.Number(recipe.recipeID) or issecretvalue(recipe.isRecraft) or recipe.isRecraft then return end
    local id=recipe.recipeID
    if not recipes then recipes={} end
    if not estimates then estimates={} end
    if estimates[id]~=nil then return estimates[id] end
    if recipes[id]==nil then
        local req=Requirements(id)
        recipes[id]=req
        if req then
            Index(req.output,id)
            for i=1,#req,2 do Index(req[i],id) end
        end
    end
    local items=recipes[id]
    if not items then return end
    local result={variable=items.variable,count=items.count}
    local function Unit(item)
        local price=E.MarketValue(item)
        if not price then
            result.issue=result.issue or ((item==items.output and "Missing output price · " or "Missing reagent price · ")..E.ItemInfo(item).." (#"..item..")")
            return
        end
        return price
    end
    local output=Unit(items.output)
    if output then result.net=E.SaleNet(output*items.count) end
    local cost=0
    for i=1,#items,2 do
        local unit=Unit(items[i])
        if cost and unit then cost=cost+unit*items[i+1] else cost=nil end
    end
    result.cost=cost
    if cost and result.net then
        result.profit=result.net-cost
        local sign=result.profit<0 and "-" or result.profit>0 and "+" or ""
        result.text=(items.variable and "≥" or "")..sign..E.Money(math.abs(result.profit),true)
    end
    estimates[id]=result
    return result
end

local function MarginColor(value)
    local margin=value and value.profit
    if margin and margin>0 then return .35,.85,.45 end
    if margin and margin<0 then return 1,.35,.35 end
    return .78,.78,.78
end

local function Explain(frame)
    local value=frame.estimate
    if not value or InCombatLockdown() then return end
    GameTooltip:SetOwner(frame,"ANCHOR_RIGHT")
    GameTooltip:SetText("Crafting Margin")
    local output=value.variable and "Minimum output ×"..value.count or value.count>1 and "Output ×"..value.count or "Output"
    GameTooltip:AddDoubleLine(output.." after 5% AH cut",E.Money(value.net))
    GameTooltip:AddDoubleLine("Material value",E.Money(value.cost))
    GameTooltip:AddDoubleLine("Estimated margin",value.text or "—",1,1,1,MarginColor(value))
    if value.issue then GameTooltip:AddLine(value.issue,1,.65,.4,true) end
    GameTooltip:AddLine("Uses Market Value, including materials you own.",.7,.7,.7,true)
    GameTooltip:Show()
end
local function Leave(frame)
    if GameTooltip:IsOwned(frame) then GameTooltip:Hide() end
end
local function Clear(row,initialized)
    local state=rows[row]
    if not state then return end
    state.label:Hide()
    Leave(state.hover)
    state.hover:Hide()
    state.hover.estimate=nil
    state.recipeID=nil
    -- Blizzard recalculates Label width during Init. Never restore the
    -- previous recipe's width over a newly initialized pooled button.
    if not initialized and state.originalWidth and row.Label then
        if InCombatLockdown() then return end
        row.Label:SetWidth(state.originalWidth)
    end
    state.originalWidth=nil
end
local function UpdateRow(row,node,initialized)
    local hovering=rows[row] and GameTooltip:IsOwned(rows[row].hover)
    Clear(row,initialized==true)
    if not E.Enabled("crafting") or InCombatLockdown() or not row.Label or not row.SkillUps then return end
    node=node or (row.GetElementData and row:GetElementData())
    local data=node and node.GetData and node:GetData()
    if not E.Table(data) or not E.Table(data.recipeInfo) then return end
    local recipe=data.recipeInfo
    if Professions and Professions.GetHighestLearnedRecipe then
        recipe=Professions.GetHighestLearnedRecipe(recipe) or recipe
    end
    local value=Estimate(recipe)
    if not value then return end
    local state=rows[row]
    if not state then
        local label=row:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        label:SetJustifyH("RIGHT");label:SetWordWrap(false)
        local hover=CreateFrame("Frame",nil,row)
        hover:SetAllPoints(label)
        hover:SetScript("OnEnter",Explain)
        hover:SetScript("OnLeave",Leave)
        hover:SetScript("OnHide",Leave)
        hover:SetMouseClickEnabled(false)
        hover:SetMouseMotionEnabled(true)
        state={label=label,hover=hover};rows[row]=state
    end
    state.recipeID=E.Number(recipe.recipeID) and recipe.recipeID or nil
    local label=state.label
    local locked=row.LockedIcon and row.LockedIcon:IsShown() or false
    if state.locked~=locked then
        label:ClearAllPoints()
        if locked then label:SetPoint("RIGHT",row.LockedIcon,"LEFT",-3,0)
        else label:SetPoint("RIGHT",row,"RIGHT",-5,0) end
        state.locked=locked
    end
    label:SetText(value.text or "—")
    label:SetTextColor(MarginColor(value))
    -- Measure independently of the previous occupant's fixed width.
    local width=math.ceil(label:GetUnboundedStringWidth())+2
    label:SetWidth(width)
    local count=row.Count and row.Count:IsShown() and row.Count:GetStringWidth() or 0
    local left=row.Label:GetLeft()
    local right=locked and row.LockedIcon:GetLeft() or row:GetRight()
    state.originalWidth=row.Label:GetWidth()
    local available=left and right and right-left or row:GetWidth()-30
    available=available-width-count-(locked and 7 or 9)
    row.Label:SetWidth(math.max(1,math.min(state.originalWidth,available)))
    label:Show()
    state.hover.estimate=value
    state.hover:Show()
    if hovering and state.hover:IsMouseOver() then Explain(state.hover) end
end
local function RefreshRows()
    queued=false
    if not E.Enabled("crafting") or InCombatLockdown() then return end
    if not list then
        local page=ProfessionsFrame and ProfessionsFrame.CraftingPage
        if not page or not page.RecipeList or not page.RecipeList.ScrollBox then return end
        list=page.RecipeList
        ScrollUtil.AddInitializedFrameCallback(list.ScrollBox,function(_,row,node)
            if list:IsVisible() then UpdateRow(row,node,true) else Clear(row,true) end
        end,list,false)
        ScrollUtil.AddReleasedFrameCallback(list.ScrollBox,function(_,row) Clear(row) end,list)
        list:HookScript("OnShow",RefreshRows)
    end
    if list:IsVisible() then list.ScrollBox:ForEachFrame(UpdateRow) end
end
function ns.invalidateRecipes(item,batch)
    if not item then estimates=nil;return end
    local set=dependents[item]
    if not set or not estimates then return end
    for id in pairs(set) do
        estimates[id]=nil
        if batch.crafting~=true then
            batch.crafting=batch.crafting or {}
            batch.crafting[id]=true
        end
    end
end
function ns.refreshRecipes(ids)
    if not list or not list:IsVisible() or not E.Enabled("crafting") then return end
    list.ScrollBox:ForEachFrame(function(row,node)
        local state=rows[row]
        if ids==true or (state and ids[state.recipeID]) then UpdateRow(row,node) end
    end)
end
function ns.craftingRefresh()
    estimates=nil
    if not E.Enabled("crafting") then
        recipes=nil
        wipe(dependents)
        for row in pairs(rows) do Clear(row) end
    elseif ProfessionsFrame and ProfessionsFrame:IsVisible() then
        RefreshRows()
    end
end
function ns.craftingEvent(name)
    if name=="PLAYER_REGEN_ENABLED" then
        for row,state in pairs(rows) do
            if state.originalWidth and not state.recipeID then Clear(row) end
        end
    end
    if name=="TRADE_SKILL_CLOSE" then
        recipes,estimates=nil,nil
        wipe(dependents)
    elseif E.Enabled("crafting") and not queued and (name=="TRADE_SKILL_SHOW"
        or (ProfessionsFrame and ProfessionsFrame:IsVisible())) then
        queued=true
        C_Timer.After(0,RefreshRows)
    end
end

