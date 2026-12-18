local _,ns=...
local E=ns.economy
local lists=setmetatable({},{__mode="k"})
local rows=setmetatable({},{__mode="k"})
local cache={}
local function Estimate(recipe)
    if not E.Table(recipe) or not E.Number(recipe.recipeID) or not E.HasPrices() or recipe.isRecraft then return end
    local id=recipe.recipeID
    if cache[id]~=nil then return cache[id] or nil end
    local ok,s=pcall(C_TradeSkillUI.GetRecipeSchematic,id,false)
    local result
    if ok and E.Table(s) and not s.isRecraft and E.Number(s.outputItemID)
        and E.Number(s.quantityMin) and s.quantityMin>=1 and E.Number(s.quantityMax)
        and s.quantityMax>=s.quantityMin and E.Table(s.reagentSlotSchematics) then
        local price=E.Price(s.outputItemID)
        local cost,known=0,true
        for _,slot in ipairs(s.reagentSlotSchematics) do
            if not E.Table(slot) then known=false;break end
            if slot.required then
                local reagents=slot.reagents
                local reagent=E.Table(reagents) and #reagents==1 and reagents[1]
                local p=reagent and E.Price(reagent.itemID)
                if not p or not E.Number(slot.quantityRequired) then known=false;break end
                cost=cost+p*slot.quantityRequired
            end
        end
        if known and price then
            local fee=(E.Market() or ""):find("/ neutral",1,true) and 0.15 or 0.05
            result={profit=math.floor(price*s.quantityMin*(1-fee))-cost,variable=s.quantityMax>s.quantityMin}
        end
    end
    cache[id]=result or false
    return result
end
local function Clear(row)
    local state=rows[row]
    if not state then return end
    state.label:Hide()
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
    label:ClearAllPoints()
    local locked=row.LockedIcon and row.LockedIcon:IsShown()
    if locked then label:SetPoint("RIGHT",row.LockedIcon,"LEFT",-3,0)
    else label:SetPoint("RIGHT",row,"RIGHT",-5,0) end
    if value then
        label:SetText((value.variable and "≥" or "")..E.Signed(value.profit))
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
local function Attach()
    if InCombatLockdown() then return end
    local p=ProfessionsFrame
    local list=p and p.CraftingPage and p.CraftingPage.RecipeList
    local scroll=list and list.ScrollBox
    if not scroll or not ScrollUtil or not ScrollUtil.AddInitializedFrameCallback then return end
    if not lists[scroll] then
        lists[scroll]=true
        ScrollUtil.AddInitializedFrameCallback(scroll,function(_,row,node)
            UpdateRow(row,node)
        end,list,false)
        ScrollUtil.AddReleasedFrameCallback(scroll,function(_,row)
            Clear(row)
        end,list)
        list:HookScript("OnShow",function()
            cache={}
            scroll:ForEachFrame(function(row) UpdateRow(row) end)
        end)
    end
    if list:IsVisible() then scroll:ForEachFrame(function(row) UpdateRow(row) end) end
end
function ns.craftingRefresh()
    cache={}
    if not E.Enabled("crafting") then
        for row in pairs(rows) do Clear(row) end
        return
    end
    Attach()
end
-- Recipe rows are initialized/released by the native ScrollBox; no polling.
local event=CreateFrame("Frame")
for _,name in ipairs({"PLAYER_LOGIN","ADDON_LOADED","TRADE_SKILL_SHOW","TRADE_SKILL_LIST_UPDATE","PLAYER_REGEN_ENABLED"}) do
    pcall(event.RegisterEvent,event,name)
end
local queued=false
event:SetScript("OnEvent",function(self,name,addon)
    if name=="ADDON_LOADED" and addon~="Blizzard_Professions" then return end
    if not E.Enabled("crafting") or queued then return end
    queued=true
    C_Timer.After(0,function()
        queued=false
        if name=="TRADE_SKILL_SHOW" or name=="TRADE_SKILL_LIST_UPDATE" then cache={} end
        Attach()
    end)
end)
