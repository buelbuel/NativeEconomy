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
    E.Latest()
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
    local price=E.FreshPrice(items.output)
    estimates[id]=false
    if not price then return end
    local cost=0
    for i=1,#items,2 do
        local p=E.FreshPrice(items[i])
        if not p then return end
        cost=cost+p*items[i+1]
    end
    local profit=E.SaleNet(price*items.count)-cost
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
    state.recipeID=E.Number(recipe.recipeID) and recipe.recipeID or nil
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
    if name=="TRADE_SKILL_CLOSE" then
        recipes,estimates=nil,nil
        wipe(dependents)
    elseif E.Enabled("crafting") and not queued and (name=="TRADE_SKILL_SHOW"
        or (ProfessionsFrame and ProfessionsFrame:IsVisible())) then
        queued=true
        C_Timer.After(0,RefreshRows)
    end
end

-- Recipe previews never create stock. Correlate actual product events
-- with one complete batch of bag deltas before consuming any FIFO lots.
local craft,loot
function E.ProductionEvent(event,arg,fromItem)
    if not E.Enabled("wealth") or InCombatLockdown() then craft,loot=nil,nil;return end
    if event=="LOOT_OPENED" then
        loot=nil
        if issecretvalue(fromItem) or fromItem~=false then return end
        local count=GetNumLootItems()
        if not E.Number(count) then return end
        loot={}
        for i=1,count do
            local _,_,n,currency,_,locked,quest=GetLootSlotInfo(i)
            local link=GetLootSlotLink(i)
            if not hasanysecretvalues(n,currency,locked,quest,link) and not currency and not locked and not quest
                and E.Number(n) and n>0 and type(link)=="string" then
                local id=E.ItemID(link)
                if id then loot[i]={id=id,n=n} end
            end
        end
    elseif event=="LOOT_SLOT_CLEARED" then
        local item=loot and E.Number(arg) and loot[arg]
        if item then
            loot[arg]=nil
            E.Acquire(item.id,{n=item.n,used=0,amount=0})
        end
    elseif event=="LOOT_CLOSED" then loot=nil
    elseif event=="TRADE_SKILL_CRAFT_BEGIN" then
        if not E.Number(arg) then craft=nil;return end
        if craft and craft.recipe==arg and time()-craft.at<15 then craft.at=time();return end
        craft=nil
        local req=Requirements(arg)
        if not req or req.optional then return end
        local inputs={}
        for i=1,#req,2 do
            local id=req[i]
            if id==req.output then return end
            inputs[id]=(inputs[id] or 0)+req[i+1]
        end
        craft={at=time(),recipe=arg,inputs=inputs,id=req.output,n=0,min=req.count,max=req.max}
    elseif craft and event=="TRADE_SKILL_ITEM_CRAFTED_RESULT" then
        if not E.Table(arg) or not E.Number(arg.itemID) or not E.Number(arg.quantity)
            or issecretvalue(arg.firstCraftReward) or arg.firstCraftReward then return end
        if arg.itemID~=craft.id or arg.quantity==0 or time()-craft.at>15 then craft=nil;return end
        craft.n=craft.n+arg.quantity
        craft.at=time()
    end
end

function E.ProductionBatch(delta,bags)
    local c=craft
    if not c or c.n==0 or not delta[c.id] then return end
    craft=nil
    if time()-c.at>10 or delta[c.id]~=c.n then return end
    local direct,materials,casts=0,0
    for id,n in pairs(c.inputs) do
        local used=-(delta[id] or 0)
        if used<=0 or used%n~=0 or casts and casts~=used/n then return end
        casts=used/n
        local cost=E.IngredientCost(id,used,bags[id])
        local price=E.FreshPrice(id)
        direct=direct and cost and direct+cost
        materials=materials and price and materials+used*price
    end
    if c.n<casts*c.min or c.n>casts*c.max then return end
    E.Acquire(c.id,{n=c.n,used=0,amount=direct,materials=materials,recipe=c.recipe,at=c.at})
    -- The client may issue a single begin event for a run of crafts.
    c.n=0
    craft=c
end
