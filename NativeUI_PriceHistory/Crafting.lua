local _,ns=...
local E=ns.economy
local window,source,queued
local function Hide()
    if not window then return end
    window.recipe:SetText("Select a recipe in your profession window")
    window.details:SetText("")
    window.mats:SetText("")
    window.total:SetText("")
    window.note:SetText("")
    window.child:SetHeight(1)
end
local function CreateWindow()
    local f=E.Page("crafting")
    f.recipe=E.Text(f,"GameFontNormal",18,-18,564)
    f.details=E.Text(f,nil,18,-44,564)
    f.total=E.Text(f,"GameFontHighlight",18,-290,564)
    f.note=E.Text(f,"GameFontDisableSmall",18,-350,564)
    local scroll=CreateFrame("ScrollFrame",nil,f,"UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT",18,-70);scroll:SetPoint("BOTTOMRIGHT",-32,135)
    local child=CreateFrame("Frame",nil,scroll);child:SetSize(550,1);scroll:SetScrollChild(child)
    f.mats=E.Text(child,nil,0,0,544);f.scroll=scroll;f.child=child
    return f
end
local function Render()
    queued=false
    if not E.IsActive("crafting") then return end
    if not E.Enabled("crafting") or not source or not source:IsVisible() then Hide();return end
    if InCombatLockdown() then return end
    local schematic=source.recipeSchematic
    if not E.Table(schematic) or schematic.isRecraft then Hide();return end
    if not window then window=CreateWindow() end
    local f=window
    f.recipe:SetText(schematic.name or "Recipe")
    local data=ns.data
    local fee=data and data.market:find("/ neutral",1,true) and 0.15 or 0.05
    local cost,known,lines=0,true,{}
    local slots=schematic.reagentSlotSchematics or {}
    local transaction=source.GetTransaction and source:GetTransaction()
    for _,slot in ipairs(slots) do
        if slot.required and slot.quantityRequired>0 then
            local reagents=slot.reagents or {}
            local reagent=#reagents==1 and reagents[1]
            local id=reagent and reagent.itemID
            local qty=slot.quantityRequired
            local price=E.Price(id)
            local name=id and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id) or (id and ("Item "..id) or "Alternative / currency reagent")
            if price then cost=cost+qty*price else known=false end
            lines[#lines+1]=string.format("%dx %s\n    %s / unit   |   %s",qty,name,E.Money(price),E.Money(price and qty*price))
        elseif transaction and transaction.HasAnyAllocations and transaction:HasAnyAllocations(slot.slotIndex) then
            known=false
            lines[#lines+1]="Selected optional reagent — not included"
        end
    end
    local output=schematic.outputItemID
    local unit=E.Price(output)
    local min=schematic.quantityMin or 1
    local max=schematic.quantityMax or min
    if min<1 or max<min then unit=nil end
    f.details:SetText("Output: "..min..(min~=max and ("–"..max) or "").." × "..E.Money(unit).." / unit")
    f.mats:SetText(#lines>0 and table.concat(lines,"\n\n") or "No required item reagents")
    f.child:SetHeight(math.max(1,f.mats:GetStringHeight()+8));f.scroll:SetVerticalScroll(0)
    local text="Materials: "..(known and E.Money(cost) or "incomplete ("..E.Money(cost).." known)")
    if unit and known then
        local low=math.floor(unit*min*(1-fee))-cost
        local high=math.floor(unit*max*(1-fee))-cost
        local color=low>=0 and "|cff70d080" or "|cffff7777"
        text=text.."\nNet sale: "..E.Money(math.floor(unit*min*(1-fee)))..
            (min~=max and (" – "..E.Money(math.floor(unit*max*(1-fee)))) or "")..
            "\nEstimated profit: "..color..E.Signed(low)..(min~=max and (" – "..E.Signed(high)) or "").."|r"
    else text=text.."\nEstimated profit: unavailable (missing or ambiguous price)" end
    f.total:SetText(text)
    f.note:SetText(string.format("AH cut: %d%% assumed. Materials valued at replacement cost; optional mats, lost deposits and sale probability excluded.",fee*100))

end
local function Queue(form)
    if form then source=form end
    if not E.Enabled("crafting") or not E.IsActive("crafting") or queued then return end
    queued=true;C_Timer.After(0,Render)
end
local attached=setmetatable({},{__mode="k"})
local function Attach()
    local p=ProfessionsFrame
    local f=p and p.CraftingPage and p.CraftingPage.SchematicForm
    if not f or attached[f] then return end
    attached[f]=true
    if f.Init then hooksecurefunc(f,"Init",function(self) Queue(self) end) end
    if f.Refresh then hooksecurefunc(f,"Refresh",function(self) Queue(self) end) end
    local events=ProfessionsRecipeSchematicFormMixin and ProfessionsRecipeSchematicFormMixin.Event
    if f.RegisterCallback and events and events.AllocationsModified then
        f:RegisterCallback(events.AllocationsModified,function() Queue(f) end, f)
    end
    f:HookScript("OnShow",function(self) Queue(self) end)
    f:HookScript("OnHide",Hide)
    if f:IsShown() then Queue(f) end
end
function ns.openCrafting()
    if InCombatLockdown() or not E.Enabled("crafting") then return end
    if not window then window=CreateWindow() end
    E.Activate("crafting")
    Attach()
    Render()
end
function ns.craftingRefresh()
    if not E.Enabled("crafting") then
        if E.IsActive("crafting") and ns.showMarket then ns.showMarket() end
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
    if E.Enabled("crafting") then Attach();if source and source:IsVisible() then Queue() end end
end)
