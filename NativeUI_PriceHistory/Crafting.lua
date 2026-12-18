local _,ns=...
local E=ns.economy
local source,queued
local forms=setmetatable({},{__mode="k"})

-- Read the native recipe form, never move its widgets or change its controls.
-- The header and each reagent label are ordinary noninteractive FontStrings.
local function Clear(form)
    local state=forms[form]
    if not state then return end
    for _,label in ipairs(state.header) do label:Hide() end
    for _,label in pairs(state.labels) do label:Hide() end
end

local function Header(form,state)
    if #state.header>0 then return end
    for i=1,3 do
        local label=form:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        label:SetPoint("TOPLEFT",form,"TOPLEFT",14+(i-1)*155,-8)
        label:SetWidth(151)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        state.header[i]=label
    end
end
local function SlotPrice(slot,state,text)
    if not slot.Name or not slot.Name:IsShown() then return end
    -- The native slot is 180x50 with the name centered in its 36px region.
    -- Do not cover wrapped reagent names. Full unit prices remain in tooltips.
    local height=slot.Name:GetStringHeight()
    if not E.Number(height) or height>18 then return end
    local label=state.labels[slot]
    if not label then
        label=slot:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
        label:SetPoint("BOTTOMLEFT",slot,"BOTTOMLEFT",46,1)
        label:SetWidth(108)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        state.labels[slot]=label
    end
    label:SetText(text)
    label:Show()
end

local function Render()
    queued=false
    local form=source
    if not form then return end
    Clear(form)
    if not E.Enabled("crafting") or not form:IsVisible() or InCombatLockdown() then return end
    local state=forms[form]
    local schematic=form.recipeSchematic
    if not state or not E.Table(schematic) or schematic.isRecraft or not E.Number(schematic.outputItemID) or schematic.outputItemID<=0 then return end
    if not form.OutputIcon or not form.OutputIcon:IsShown() then return end
    local slots=schematic.reagentSlotSchematics
    if not E.Table(slots) then return end
    Header(form,state)
    local data=ns.data
    local fee=data and data.market:find("/ neutral",1,true) and 0.15 or 0.05
    local cost,known=0,true
    local bySlot={}
    local transaction=form.GetTransaction and form:GetTransaction()
    for _,slot in ipairs(slots) do
        if E.Table(slot) and slot.required and E.Number(slot.quantityRequired) and slot.quantityRequired>0 then
            local reagents=slot.reagents
            local reagent=E.Table(reagents) and #reagents==1 and reagents[1]
            local id=reagent and reagent.itemID
            local price=E.Price(id)
            local total=price and price*slot.quantityRequired
            if total then cost=cost+total else known=false end
            if E.Number(slot.slotIndex) then bySlot[slot.slotIndex]=total or false end
        elseif E.Table(slot) and transaction and transaction.HasAnyAllocations and E.Number(slot.slotIndex)
            and transaction:HasAnyAllocations(slot.slotIndex) then
            known=false
        end
    end
    if form.GetSlots then
        for _,slot in ipairs(form:GetSlots()) do
            local schema=slot.GetReagentSlotSchematic and slot:GetReagentSlotSchematic()
            if E.Table(schema) and E.Number(schema.slotIndex) and bySlot[schema.slotIndex]~=nil then
                SlotPrice(slot,state,E.Money(bySlot[schema.slotIndex]))
            end
        end
    end
    local unit=E.Price(schematic.outputItemID)
    local min,max=schematic.quantityMin,schematic.quantityMax
    local fixed=E.Number(min) and E.Number(max) and min>=1 and max==min
    local variable=E.Number(min) and E.Number(max) and min>=1 and max>min
    local sale=unit and (fixed or variable) and unit*min or nil
    local profit=sale and known and math.floor(sale*(1-fee))-cost or nil
    local upper=profit and variable and math.floor(unit*max*(1-fee))-cost or nil
    local result
    if profit~=nil then
        result=(profit>=0 and "|cff70d080" or "|cffff7777")..E.Signed(profit).."|r"
        if upper~=nil then result="≥ "..result end
    else result="—" end
    state.header[1]:SetText("Cost: "..(known and E.Money(cost) or "—"))
    state.header[2]:SetText("Sale: "..(sale and variable and "≥ " or "")..E.Money(sale))
    state.header[3]:SetText("Net profit: "..result)
    for _,label in ipairs(state.header) do label:Show() end
    -- Profit is conservative for variable output counts; all values are
    -- estimates at replacement cost, before deposits and after AH commission.
end

local function Queue(form)
    if form then
        if source and source~=form then Clear(source) end
        source=form
    end
    if queued or not source or not source:IsVisible() then return end
    queued=true;C_Timer.After(0,Render)
end
local function Attach()
    local p=ProfessionsFrame
    local f=p and p.CraftingPage and p.CraftingPage.SchematicForm
    if not f then return end
    if forms[f] then if f:IsVisible() then Queue(f) end;return end
    forms[f]={header={},labels={}}
    if f.Init then hooksecurefunc(f,"Init",function(self) Queue(self) end) end
    if f.Refresh then hooksecurefunc(f,"Refresh",function(self) Queue(self) end) end
    if f.UpdateAllSlots then hooksecurefunc(f,"UpdateAllSlots",function(self) Queue(self) end) end
    local events=ProfessionsRecipeSchematicFormMixin and ProfessionsRecipeSchematicFormMixin.Event
    if f.RegisterCallback and events and events.AllocationsModified then
        f:RegisterCallback(events.AllocationsModified,function() Queue(f) end,f)
    end
    f:HookScript("OnShow",function(self) Queue(self) end)
    f:HookScript("OnHide",function(self) Clear(self) end)
    if f:IsVisible() then Queue(f) end
end
function ns.craftingRefresh()
    if not E.Enabled("crafting") then
        for form in pairs(forms) do Clear(form) end
        return
    end
    Attach();Queue()
end
local event=CreateFrame("Frame")
for _,name in ipairs({"PLAYER_LOGIN","ADDON_LOADED","TRADE_SKILL_SHOW","TRADE_SKILL_LIST_UPDATE","PLAYER_REGEN_ENABLED"}) do
    pcall(event.RegisterEvent,event,name)
end
event:SetScript("OnEvent",function(self,name,addon)
    if name=="ADDON_LOADED" and addon~="Blizzard_Professions" then return end
    if E.Enabled("crafting") then Attach() end
end)
