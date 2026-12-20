local _,ns=...
local E=ns.economy

function E.DefaultDays()
    return E.periods[NativeEconomyDB.period] or 7
end
function ns.registerSettings()
    local store=NativeEconomyDB
    local category,layout=Settings.RegisterVerticalLayoutCategory("NativeEconomy")
    if layout then
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Data by Umbral Market — https://umbralmarket.com/forever"))
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Alt + Right Click an auction, bag or profession item."))
    end
    local function Choice(key,label,get,apply,options,description)
        local proxy=Settings.RegisterProxySetting(category,"NativeEconomy_"..key,
            Settings.VarType.Number,label,2,get,function(v) store[key]=v; apply() end)
        Settings.CreateDropdown(category,proxy,function()
            local values=Settings.CreateControlTextContainer()
            for i,name in ipairs(options) do values:Add(i,name) end
            return values:GetData()
        end,description)
    end
    local periods={}
    for i,days in ipairs(E.periods) do periods[i]=E.PeriodLabel(days) end
    Choice("period","Default period",function() return E.periods[store.period] and store.period or 2 end,
        function() ns.inspectorRefresh(E.DefaultDays()) end,periods,"Choose the initial item chart period.")
    Choice("dock","Window docking",E.DockMode,
        function() if ns.refreshDock then ns.refreshDock(true) end end,{"Floating","Auction House","Combined Backpack"},
        "Open and close with the selected window. You can always open NativeEconomy manually. Choose Floating to move it.")
    for _, option in ipairs({{"tooltip","AH prices in item tooltips"},{"wealth","Track wealth and gold"},{"crafting","Show recipe list profit"}}) do
        local key,label=option[1],option[2]
        local proxy=Settings.RegisterProxySetting(category,"NativeEconomy_"..key,
            Settings.VarType.Boolean,label,true,
            function() return E.Enabled(key) end,
            function(v)
                local db=NativeEconomyCharacterDB
                if not db then return end
                db.options[key]=v
                if key=="wealth" then ns.wealthRefresh()
                elseif key=="crafting" then ns.craftingRefresh() end
            end)
        Settings.CreateCheckbox(category,proxy,"Enable or disable this feature independently.")
    end
    Settings.RegisterAddOnCategory(category)
end
