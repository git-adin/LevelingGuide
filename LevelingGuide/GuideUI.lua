local _, ns = ...

local function moveToDefault(frame, y)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, y)
end

ns.guideUI = {}

function ns.guideUI.attach(options)
    local guide, pointer, settings = options.guide, options.pointer, options.settings
    -- An unparented tracker cannot drive updates while closed. Keep the
    -- updater on its own empty frame beneath UIParent instead.
    local driver = CreateFrame("Frame", nil, UIParent)
    driver:SetScript("OnUpdate", options.update)
    local controller = {driver = driver}

    local menu = CreateFrame("Frame", "LevelingGuideOptions", UIParent)
    if menu.SetFrameStrata then menu:SetFrameStrata("DIALOG") end
    if menu.SetClampedToScreen then menu:SetClampedToScreen(true) end
    menu:EnableMouse(true)
    local background = menu:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(menu)
    background:SetColorTexture(0.035, 0.055, 0.075, 0.97)
    menu:Hide()

    local buttons = {}
    local function addButton(label, action, currentLabel)
        local item = CreateFrame("Button", nil, menu, "UIPanelButtonTemplate")
        item:SetSize(188, 24)
        item:SetPoint("TOP", menu, "TOP", 0, -5 - #buttons * 26)
        item:SetText(label)
        item:SetScript("OnClick", function()
            menu:Hide()
            action()
        end)
        buttons[#buttons + 1] = {item = item, label = currentLabel}
    end

    function controller:resetPositions()
        settings.point, settings.relative, settings.x, settings.y = nil, nil, nil, nil
        settings.arrowPoint, settings.arrowRelative, settings.arrowX, settings.arrowY = nil, nil, nil, nil
        moveToDefault(guide, 0)
        moveToDefault(pointer, 180)
    end

    function controller:toggleOptions(anchor)
        if menu:IsShown() then menu:Hide(); return end
        menu:ClearAllPoints()
        if anchor then
            menu:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4)
        else
            menu:SetPoint("CENTER", UIParent, "CENTER")
        end
        for _, button in ipairs(buttons) do
            if button.label then button.item:SetText(button.label()) end
        end
        menu:Show()
    end

    addButton("Hide tracker", function()
        if guide:IsShown() then guide:Hide() else guide:Show() end
    end, function() return guide:IsShown() and "Hide tracker" or "Show tracker" end)
    addButton("Hide arrow", options.toggleArrow, function()
        return settings.hideArrow and "Show arrow" or "Hide arrow"
    end)
    addButton("Route layout", options.toggleLayout, function()
        return settings.layout == "route" and "Slim layout" or "Route layout"
    end)
    if options.resume then addButton("Resume from my quests", options.resume) end
    if options.toggleTransport then
        addButton("Transport planning", options.toggleTransport, function()
            return settings.disableTransport and "Enable transport planning" or "Disable transport planning"
        end)
    end
    addButton("Reset positions", function() controller:resetPositions() end)
    addButton("Close", function() end)
    menu:SetSize(198, #buttons * 26 + 8)

    if Minimap then
        local launcher = CreateFrame("Button", "LevelingGuideMinimapButton", Minimap, "UIPanelButtonTemplate")
        launcher:SetSize(30, 22)
        launcher:SetPoint("BOTTOMRIGHT", Minimap, "BOTTOMRIGHT", 1, 1)
        launcher:SetText("LG")
        launcher:SetScript("OnClick", function() controller:toggleOptions(launcher) end)
    end

    return controller
end
