local _,ns=...
local E=ns.economy

function E.DefaultDays()
    return E.periods[NativeEconomyDB.period] or 7
end
function ns.registerSettings()
    local store=NativeEconomyDB
    local category,layout=Settings.RegisterVerticalLayoutCategory("NativeEconomy")
    ns.category=category
    local controls={}
    local function Header(title)
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(title))
    end
    local function Option(key,kind,title,default,get,set)
        local proxy=Settings.RegisterProxySetting(category,"NativeEconomy_"..key,kind,title,default,get,set)
        controls[#controls+1]=proxy
        return proxy
    end
    local function Choice(key,label,get,apply,options,description)
        local proxy=Option(key,Settings.VarType.Number,label,2,get,function(v)
            store[key]=v
            apply()
        end)
        Settings.CreateDropdown(category,proxy,function()
            local values=Settings.CreateControlTextContainer()
            for i,name in ipairs(options) do values:Add(i,name) end
            return values:GetData()
        end,description)
    end
    Header("Appearance")
    local style=Option("appearance",Settings.VarType.String,"Appearance","native",
        function() return store.appearance=="modern" and "modern" or "native" end,
        function(v)
            store.appearance=v
            ns.applyAppearance()
        end)
    Settings.CreateDropdown(category,style,function()
        local options=Settings.CreateControlTextContainer()
        options:Add("native","Native")
        options:Add("modern","Modern")
        return options:GetData()
    end,"Native uses Blizzard artwork. Modern uses compact charcoal controls. Only NativeEconomy changes.")
    local periods={}
    for i,days in ipairs(E.periods) do periods[i]=E.PeriodLabel(days) end
    Choice("period","Default period",function() return E.periods[store.period] and store.period or 2 end,
        function() ns.inspectorRefresh(E.DefaultDays()) end,periods,"Choose the initial item chart period.")
    Choice("dock","Window docking",E.DockMode,
        ns.dockChanged,{"Floating","Auction House","Combined Backpack"},
        "Open and close alongside the Auction House or Combined Backpack. Choose Floating to drag the window freely.")
    local side=Option("side",Settings.VarType.Number,"Docking side",2,E.Side,function(v)
        store["side"..E.DockMode()]=v
        ns.dockChanged()
    end)
    Settings.CreateDropdown(category,side,function()
        local list=Settings.CreateControlTextContainer()
        list:Add(1,"Left")
        list:Add(2,"Right")
        return list:GetData()
    end,"Saved separately for each docking target. The window floats temporarily if it cannot fit on that side.")
    local function Slider(key,title,default,min,max,step,get,help)
        local proxy=Option(key,Settings.VarType.Number,title,default,get,function(v)
            store[key]=v
            if ns.refreshDock then ns.refreshDock() end
        end)
        Settings.CreateSlider(category,proxy,Settings.CreateSliderOptions(min,max,step),help)
    end
    Slider("width","Window width",1080,1040,1400,20,E.Width,"Width in UI units before scale.")
    Slider("scale","UI scale (%)",100,60,125,5,function() return E.Scale()*100 end,"Reduce scale to fit a smaller docking area.")
    Header("Prices and tracking")
    local threshold=Option("minimumProfit",
        Settings.VarType.Number,"Minimum AH gain",5,E.MinimumProfit,
        function(v) store.minimumProfit=v; E.RefreshTooltips() end)
    local amounts=Settings.CreateSliderOptions(0,100,1)
    amounts:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right,function(v)
        return v==0 and "Any gain" or v==100 and "1 gold" or v.." silver"
    end)
    Settings.CreateSlider(category,threshold,amounts,"Minimum extra estimated AH return over vendor proceeds for the entire listing, after the AH cut. Smaller positive differences show as Small AH gain.")
    for _, option in ipairs({
        {"tooltip","Show Market Value in item tooltips","Show unit and stack values, plus Latest Price when it differs. To inspect without clicking, assign Inspect hovered item under Settings → Keybindings → NativeEconomy."},
        {"selling","Compare auctions with vendors","Compare Estimated Net after the 5% AH cut with the vendor return. Hold Shift for fees, break-even price and available deposit details."},
        {"wealth","Track Net Worth and gold","Record this character's balances, holdings and auction transactions. Market prices stay shared within the same market."},
        {"crafting","Show Crafting Margin in the recipe list","Estimate the return per craft after the AH cut and the value of all required materials, including those you own."},
    }) do
        local key,label=option[1],option[2]
        local proxy=Option(key,
            Settings.VarType.Boolean,label,true,
            function() return E.Enabled(key) end,
            function(v)
                local db=NativeEconomyCharacterDB
                if not db then return end
                db.options[key]=v
                if key=="wealth" then ns.wealthRefresh()
                elseif key=="crafting" then ns.craftingRefresh()
                else E.RefreshTooltips() end
            end)
        Settings.CreateCheckbox(category,proxy,option[3])
    end
    Header("Reset")
    local function Reset(title,callback,description)
        layout:AddInitializer(CreateSettingsButtonInitializer(title,"Reset",function()
            if InCombatLockdown() then print("NativeEconomy | Reset after combat.");return end
            callback()
        end,description,false))
    end
    Reset("Reset settings",function()
        for _,proxy in ipairs(controls) do proxy:SetValueToDefault() end
        store.side1,store.side2,store.side3=nil,nil,nil
        ns.dockChanged()
        ns.inspectorRefresh(E.DefaultDays())
    end,"Restore display and tracking defaults. Keeps window position, scans, favorites and wealth history.")
    Reset("Reset position",function()
        NativeEconomyCharacterDB.ui.main=nil
        if ns.refreshDock then ns.refreshDock(true) end
    end,"Center the floating window without changing the docking mode.")
    Header("Data by Umbral Market — https://umbralmarket.com/forever")
    Settings.RegisterAddOnCategory(category)
end
