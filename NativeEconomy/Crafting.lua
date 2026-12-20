local _,ns=...
local E=ns.economy
local rows=setmetatable({},{__mode="k"})
local list,queued
local recipes,estimates

-- Keep only the output and unambiguous required reagents for this
-- profession. ScrollBox recycling and price changes reuse these quantities.
local function Requirements(id)
    local ok,s=pcall(C_TradeSkillUI.GetRecipeSchematic,id,false)
    if not ok or not E.Table(s) then return end
    if issecretvalue(s.isRecraft) or s.isRecraft or not E.Number(s.outputItemID) or s.outputItemID==0 or not E.Number(s.quantityMin)
        or s.quantityMin<1 or not E.Number(s.quantityMax) or s.quantityMax<s.quantityMin
        or not E.Table(s.reagentSlotSchematics) then return false end
    local items={output=s.outputItemID,count=s.quantityMin,variable=s.quantityMax>s.quantityMin}
    for _,slot in ipairs(s.reagentSlotSchematics) do
        if not E.Table(slot) or issecretvalue(slot.required) then return false end
        if slot.required then
            local r=slot.reagents
            if not E.Table(r) or #r~=1 or not E.Table(r[1]) or not E.Number(r[1].itemID)
                or r[1].itemID==0 or not E.Number(slot.quantityRequired) or slot.quantityRequired==0 then return false end
            items[#items+1]=r[1].itemID
            items[#items+1]=slot.quantityRequired
        end
    end
    if #items>0 then return items end
end

local function Estimate(recipe)
    if not E.Table(recipe) or not E.Number(recipe.recipeID) or not E.HasPrices() or issecretvalue(recipe.isRecraft) or recipe.isRecraft then return end
    local id=recipe.recipeID
    if not recipes then recipes={} end
    if not estimates then estimates={} end
    if estimates[id]~=nil then return estimates[id] end
    if recipes[id]==nil then recipes[id]=Requirements(id) end
    local items=recipes[id]
    if not items then return end
    local price=E.Price(items.output)
    estimates[id]=false
    if not price then return end
    local cost=0
    for i=1,#items,2 do
        local p=E.Price(items[i])
        if not p then return end
        cost=cost+p*items[i+1]
    end
    local profit=math.floor(price*items.count*0.95)-cost
    estimates[id]={profit=profit,text=(items.variable and "≥" or "")..E.Signed(profit)}
    return estimates[id]
end
local function Clear(row)
    local state=rows[row]
    if not state then return end
    state.label:Hide()
    if InCombatLockdown() then return end
    if state.originalWidth and row.Label then row.Label:SetWidth(state.originalWidth) end
    state.originalWidth=nil
end
local function UpdateRow(row,node)
    Clear(row)
    if not E.Enabled("crafting") or InCombatLockdown() or not row.Label or not row.SkillUps then return end
    node=node or (row.GetElementData and row:GetElementData())
    local data=node and node.GetData and node:GetData()
    if not E.Table(data) or not E.Table(data.recipeInfo) then return end
    local recipe=data.recipeInfo
    if Professions and Professions.GetHighestLearnedRecipe then
        recipe=Professions.GetHighestLearnedRecipe(recipe) or recipe
    end
    local value=Estimate(recipe)
    local state=rows[row]
    if not state then
        local label=row:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        label:SetJustifyH("RIGHT");label:SetWordWrap(false)
        state={label=label};rows[row]=state
    end
    local label=state.label
    local locked=row.LockedIcon and row.LockedIcon:IsShown() or false
    if state.locked~=locked then
        label:ClearAllPoints()
        if locked then label:SetPoint("RIGHT",row.LockedIcon,"LEFT",-3,0)
        else label:SetPoint("RIGHT",row,"RIGHT",-5,0) end
        state.locked=locked
    end
    if value then
        label:SetText(value.text)
        if value.profit>0 then label:SetTextColor(0.35,0.85,0.45)
        elseif value.profit<0 then label:SetTextColor(1,0.35,0.35)
        else label:SetTextColor(0.75,0.75,0.75) end
    else
        label:SetText("—");label:SetTextColor(0.5,0.5,0.5)
    end
    local width=math.max(76,label:GetStringWidth()+6)
    label:SetWidth(width)
    local count=row.Count and row.Count:IsShown() and row.Count:GetStringWidth() or 0
    local left=row.Label:GetLeft()
    local right=row:GetRight()
    state.originalWidth=row.Label:GetWidth()
    local available=left and right and right-left or row:GetWidth()-30
    available=available-width-count-10-(locked and row.LockedIcon:GetWidth()+3 or 0)
    row.Label:SetWidth(math.max(1,math.min(state.originalWidth,available)))
    label:Show()
end
local function RefreshRows()
    queued=false
    if not E.Enabled("crafting") or InCombatLockdown() then return end
    if not list then
        local page=ProfessionsFrame and ProfessionsFrame.CraftingPage
        if not page or not page.RecipeList or not page.RecipeList.ScrollBox then return end
        list=page.RecipeList
        ScrollUtil.AddInitializedFrameCallback(list.ScrollBox,function(_,row,node)
            if list:IsVisible() then UpdateRow(row,node) end
        end,list,false)
        ScrollUtil.AddReleasedFrameCallback(list.ScrollBox,function(_,row) Clear(row) end,list)
        list:HookScript("OnShow",RefreshRows)
    end
    if list:IsVisible() then list.ScrollBox:ForEachFrame(UpdateRow) end
end
function ns.craftingRefresh(defer)
    estimates=nil
    if not E.Enabled("crafting") then
        recipes=nil
        for row in pairs(rows) do Clear(row) end
    elseif ProfessionsFrame and ProfessionsFrame:IsVisible() then
        if defer then
            if InCombatLockdown() then
                for _,state in pairs(rows) do state.label:Hide() end
                return
            end
            return RefreshRows
        end
        RefreshRows()
    end
end
function ns.craftingEvent(name)
    if name=="TRADE_SKILL_CLOSE" then
        recipes,estimates=nil,nil
    elseif E.Enabled("crafting") and not queued and (name=="TRADE_SKILL_SHOW"
        or (ProfessionsFrame and ProfessionsFrame:IsVisible())) then
        queued=true
        C_Timer.After(0,RefreshRows)
    end
end
