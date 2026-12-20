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
    local setting=Settings.RegisterProxySetting(category,"NativeEconomy_DefaultPeriod",
        Settings.VarType.Number,"Default period",2,function() return E.periods[store.period] and store.period or 2 end,
        function(v) store.period=v; ns.inspectorRefresh(E.DefaultDays()) end)
    Settings.CreateDropdown(category,setting,function()
        local options=Settings.CreateControlTextContainer()
        for i,days in ipairs(E.periods) do options:Add(i,E.PeriodLabel(days)) end
        return options:GetData()
    end,"Choose the initial item chart period.")
    local function Choice(key,label,default,options,get,apply,description)
        local proxy=Settings.RegisterProxySetting(category,"NativeEconomy_"..key,
            Settings.VarType.Number,label,default,get,function(v) store[key]=v; if apply then apply() end end)
        Settings.CreateDropdown(category,proxy,function()
            local values=Settings.CreateControlTextContainer()
            for i,name in ipairs(options) do values:Add(i,name) end
            return values:GetData()
        end,description)
    end
    Choice("dock","Window docking",2,{"Floating","Auction House","Combined Backpack"},E.DockMode,
        function() if ns.refreshDock then ns.refreshDock(true) end end,
        "Docking locks the window and closes it with the selected window. Choose Floating for independent access and movement.")
    Choice("theme","Appearance",1,{"Native","Modern"},function() return store.theme==2 and 2 or 1 end,nil,
        "Modern uses a flat dark style for NativeEconomy's own window. Changes apply after /reload.")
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
