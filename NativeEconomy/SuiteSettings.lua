local name, ns = ...

-- Each participating product can ship this helper. Share only session handles.
function ns.RegisterSuitePage(build)
    local suite = NativeSuiteSettingsV1
    if not suite then
        local root, layout = Settings.RegisterVerticalLayoutCategory("NativeSuite")
        root:SetShouldSortAlphabetically(true)
        suite = { root = root, layout = layout, pages = {} }
        NativeSuiteSettingsV1 = suite
    end

    if suite.pages[name] then return suite.pages[name] end
    local page, layout = Settings.RegisterVerticalLayoutSubcategory(suite.root, name)
    suite.pages[name] = page
    build(page, layout)

    local function Open()
        if InCombatLockdown() then
            print("NativeSuite | Open settings after combat.")
            return
        end
        Settings.OpenToCategory(page:GetID())
    end
    suite.layout:AddInitializer(CreateSettingsButtonInitializer(name, "Open", Open,
        "Open "..name.." settings.", false))

    -- For a parented category Forever refreshes the list without adding a root.
    if suite.registered then
        Settings.RegisterAddOnCategory(page)
    else
        Settings.RegisterAddOnCategory(suite.root)
        suite.registered = true
    end
    return page
end

-- The saved field belongs to this product. Only the effective ID reaches its renderer.
local themes = { native = true, minimal = true, modern = true }
function ns.RegisterAppearance(page, db)
    if not themes[db.appearance] then db.appearance = "native" end
    local managed, setting, pending
    local function Apply()
        if InCombatLockdown() then
            if not pending then
                pending = true
                EventUtil.RegisterOnceFrameEventAndCallback("PLAYER_REGEN_ENABLED", Apply)
            end
            return
        end
        pending = nil
        local theme = managed or db.appearance
        if ns.theme == theme then return end
        ns.theme = theme
        ns.ApplyAppearance(theme)
    end
    if C_AddOns.DoesAddOnExist("NativeSkin") then
        EventUtil.ContinueOnAddOnLoaded("NativeSkin", function()
            if not NativeSkin then return end
            NativeSkin:RegisterConsumer(name, function(theme)
                if not themes[theme] then return end
                managed = theme
                Apply()
                if setting then setting:NotifyUpdate() end
            end)
        end)
    end
    if not managed then Apply() end

    local function Label()
        return managed and "Managed by NativeSkin" or "Appearance"
    end
    local function Set(theme)
        if managed or not themes[theme] then return end
        db.appearance = theme
        Apply()
    end
    setting = Settings.RegisterProxySetting(page, name.."_appearance", Settings.VarType.String,
        Label, function() return managed or "native" end, function() return managed or db.appearance end, Set)
    local control = Settings.CreateDropdown(page, setting, function()
        local options = Settings.CreateControlTextContainer()
        options:Add("native", "Native")
        options:Add("minimal", "Minimal")
        options:Add("modern", "Modern")
        return options:GetData()
    end, "When managed by NativeSkin, use /nskin to change appearance. Disable it and reload to restore your local choice.")
    control:AddModifyPredicate(function() return not managed end)
    return setting
end
