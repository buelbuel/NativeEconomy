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
    xpcall(function() build(page, layout) end, geterrorhandler())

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

-- Only the requested ID crosses the product boundary. A failed render must
-- remain retryable even if a previous attempt left some regions changed.
local themes = { native = true, minimal = true, modern = true }
function ns.RegisterAppearance(page, db)
    if not themes[db.appearance] then db.appearance = "native" end
    local setting, pending, failed
    local function Apply(theme)
        ns.renderingTheme = theme
        local ok, result = xpcall(function() return ns.ApplyAppearance(theme) end, geterrorhandler())
        ns.renderingTheme = nil
        failed = not ok or result == false
        if not failed then ns.theme = theme end
        return not failed
    end
    local function Local()
        if ns.managedTheme then return end
        if InCombatLockdown() then
            if not pending then
                pending = true
                EventUtil.RegisterOnceFrameEventAndCallback("PLAYER_REGEN_ENABLED", function()
                    pending = nil
                    Local()
                end)
            end
        else
            Apply(db.appearance)
        end
    end
    local function Managed(theme)
        if not themes[theme] or InCombatLockdown() then return false end
        ns.managedTheme = theme
        local success = Apply(theme)
        if setting then setting:NotifyUpdate() end
        return success
    end
    local function Connect()
        if C_AddOns.DoesAddOnHaveLoadError("NativeSkin") or type(NativeSkin) ~= "table"
            or type(NativeSkin.RegisterConsumer) ~= "function" then return end
        xpcall(function() NativeSkin:RegisterConsumer(name, Managed) end, geterrorhandler())
    end
    if C_AddOns.DoesAddOnExist("NativeSkin") then
        EventUtil.ContinueOnAddOnLoaded("NativeSkin", Connect)
    end
    -- Let the provider finish its own login event. A missing, disabled or
    -- broken provider cannot prevent the standalone selection from applying.
    if not ns.managedTheme then
        if NativeSkin then EventUtil.ContinueOnPlayerLogin(function() C_Timer.After(0, Local) end)
        else Local() end
    end

    local function Set(theme)
        if ns.managedTheme or not themes[theme] then return end
        db.appearance = theme
        Local()
    end
    -- Forever evaluates function-valued names and defaults while registering
    -- the proxy. Keep that metadata static and format status in the menu only.
    setting = Settings.RegisterProxySetting(page, name.."_appearance", Settings.VarType.String,
        "Appearance", "native", function() return ns.managedTheme or db.appearance end, Set)
    local control = Settings.CreateDropdown(page, setting, function()
        local options = Settings.CreateControlTextContainer()
        local suffix = ns.managedTheme and " (NativeSkin)" or ""
        if failed then suffix = suffix.." - failed" end
        options:Add("native", "Native"..suffix)
        options:Add("minimal", "Minimal"..suffix)
        options:Add("modern", "Modern"..suffix)
        return options:GetData()
    end, "Managed by NativeSkin when active. Use /nskin to change or retry. Disable it and reload to restore your local choice.")
    control:AddModifyPredicate(function() return not ns.managedTheme end)
    return setting
end
