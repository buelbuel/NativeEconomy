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
