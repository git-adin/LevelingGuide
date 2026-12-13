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

    local reminder = CreateFrame("Frame", "LevelingGuideDungeonReminder", UIParent)
    reminder:SetSize(360, 94)
    reminder:SetPoint("TOP", UIParent, "TOP", 0, -125)
    reminder:SetFrameStrata("DIALOG")
    local shade = reminder:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints(reminder)
    shade:SetColorTexture(0.035, 0.055, 0.075, 0.97)
    local title = reminder:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -10)
    local message = reminder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    message:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    local open = CreateFrame("Button", nil, reminder, "UIPanelButtonTemplate")
    local dismiss = CreateFrame("Button", "LevelingGuideDungeonReminderDismiss", reminder, "UIPanelButtonTemplate")
    open:SetPoint("BOTTOMLEFT", 12, 8)
    dismiss:SetPoint("BOTTOMRIGHT", -12, 8)
    open:SetSize(142, 24)
    dismiss:SetSize(142, 24)
    dismiss:SetText("Keep questing")
    reminder:Hide()

    function controller:hideDungeonReminder()
        reminder:Hide()
    end

    function controller:showDungeonReminder(name, prep, respond)
        title:SetText(name)
        message:SetText(prep and "Dungeon prep quests are available." or "Your dungeon quests are ready to run.")
        open:SetText(prep and "Show prep" or "Show dungeon")
        open:SetScript("OnClick", function() reminder:Hide(); respond(true) end)
        dismiss:SetScript("OnClick", function() reminder:Hide(); respond(false) end)
        reminder:Show()
    end

    local menu = CreateFrame("Frame", "LevelingGuideOptions", UIParent)
    if menu.SetFrameStrata then menu:SetFrameStrata("DIALOG") end
    if menu.SetClampedToScreen then menu:SetClampedToScreen(true) end
    menu:EnableMouse(true)
    local background = menu:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(menu)
    background:SetColorTexture(0.035, 0.055, 0.075, 0.97)
    menu:Hide()

    local buttons = {}
    local function addButton(label, action, currentLabel, visible)
        local item = CreateFrame("Button", nil, menu, "UIPanelButtonTemplate")
        item:SetSize(188, 24)
        item:SetPoint("TOP", menu, "TOP", 0, -5 - #buttons * 26)
        item:SetText(label)
        item:SetScript("OnClick", function()
            menu:Hide()
            action()
        end)
        buttons[#buttons + 1] = {item = item, label = currentLabel, visible = visible}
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
        local count = 0
        for _, button in ipairs(buttons) do
            local visible = not button.visible or button.visible()
            if visible then
                button.item:ClearAllPoints()
                button.item:SetPoint("TOP", menu, "TOP", 0, -5 - count * 26)
                if button.label then button.item:SetText(button.label()) end
                count = count + 1
            end
            button.item:SetShown(visible == true)
        end
        menu:SetSize(198, count * 26 + 8)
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
    if options.routeMode then
        for _, entry in ipairs({{"current", "Current route"}, {"a", "A · Committed hub loops"}, {"b", "B · Regional route"}}) do
            local mode, label = entry[1], entry[2]
            addButton(label, function() options.setRouteMode(mode) end, function()
                return options.routeMode() == mode and ("✓ " .. label) or label
            end)
        end
        addButton("Do nearby work", options.chooseNearby, options.nearbyOption, function()
            return options.nearbyOption() ~= nil
        end)
    end
    if options.resume then addButton("Resume from my quests", options.resume) end
    if options.toggleTransport then
        addButton("Transport planning", options.toggleTransport, function()
            return settings.disableTransport and "Enable transport planning" or "Disable transport planning"
        end)
    end
    if options.dungeonOptions then
        addButton("Run with current quests", options.runDungeon, nil, function()
            local _, canRun = options.dungeonOptions()
            return canRun
        end)
        addButton("Keep questing", options.deferDungeon, nil, options.dungeonOptions)
    end
    if options.toggleDungeonReminders then
        addButton("Dungeon reminders", options.toggleDungeonReminders, function()
            return settings.dungeonReminders and "Dungeon reminders: On" or "Dungeon reminders: Off"
        end)
    end
    if options.traceEnabled then
        addButton("Start playtest trace", options.toggleTrace, function()
            return options.traceEnabled() and "Stop playtest trace" or "Start playtest trace"
        end)
        addButton("Add playtest note", options.addTraceNote)
        addButton("Copy playtest trace", options.showTrace)

        local note = CreateFrame("Button", "LevelingGuideNoteButton", guide, "UIPanelButtonTemplate")
        note:SetPoint("TOPLEFT", guide, "TOPLEFT", 17, -34)
        note:SetSize(59, 17)
        note:SetText("Note")
        note:SetScript("OnClick", options.addTraceNote)
        local confirmation = 0
        function controller:confirmNote()
            if not (C_Timer and C_Timer.After) then return end
            confirmation = confirmation + 1
            local id = confirmation
            note:SetText("Logged")
            C_Timer.After(2, function() if id == confirmation then note:SetText("Note") end end)
        end
    end
    addButton("Reset positions", function() controller:resetPositions() end)
    addButton("Close", function() end)
    menu:SetSize(198, #buttons * 26 + 8)

    if Minimap then
        local launcher = CreateFrame("Button", "LevelingGuideMinimapButton", UIParent, "UIPanelButtonTemplate")
        launcher:SetSize(30, 22)
        launcher:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -10, -160)
        local lastX, lastY, elapsedSincePosition = nil, nil, 0
        local function updateLauncher()
            if EditModeManagerFrame and EditModeManagerFrame:IsShown() then
                launcher:Hide()
                menu:Hide()
                return
            end
            if Minimap.IsVisible and not Minimap:IsVisible() then
                launcher:Hide()
                return
            end
            local x = Minimap.GetRight and Minimap:GetRight()
            local y = Minimap.GetBottom and Minimap:GetBottom()
            if issecretvalue and (issecretvalue(x) or issecretvalue(y)) then return end
            if x and y and Minimap.GetEffectiveScale and UIParent.GetEffectiveScale then
                local scale = Minimap:GetEffectiveScale() / UIParent:GetEffectiveScale()
                x, y = x * scale, y * scale
            end
            if x and y and (x ~= lastX or y ~= lastY) then
                lastX, lastY = x, y
                launcher:ClearAllPoints()
                launcher:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMLEFT", x + 1, y + 1)
            end
            launcher:Show()
        end
        driver:SetScript("OnUpdate", function(self, elapsed)
            options.update(self, elapsed)
            elapsedSincePosition = elapsedSincePosition + elapsed
            if elapsedSincePosition < 0.2 then return end
            elapsedSincePosition = 0
            updateLauncher()
        end)
        updateLauncher()
        launcher:SetText("LG")
        launcher:SetScript("OnClick", function() controller:toggleOptions(launcher) end)
    end

    return controller
end
