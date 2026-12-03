local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local LP = Players.LocalPlayer
local httpRequest = request or http_request or (syn and syn.request) or (http and http.request)

-- ==========================================================
-- CONFIGURATION
-- ==========================================================
local CONFIG = {
    Title       = "BODYWORN🔫",
    Size        = UDim2.fromScale(0.42, 0.52),
    MinSize     = Vector2.new(320, 240),
    MaxSize     = Vector2.new(620, 480),
    AccentColor = Color3.fromRGB(0, 170, 255),
    BgColor     = Color3.fromRGB(16, 16, 16),
    PanelColor  = Color3.fromRGB(22, 22, 22),
    SideColor   = Color3.fromRGB(20, 20, 20),
    TextColor   = Color3.fromRGB(235, 235, 235),
    DimText     = Color3.fromRGB(150, 150, 150),
    LineColor   = Color3.fromRGB(38, 38, 38),
}

local KEY_CONFIG = {
    WorkInkLink = "https://work.ink/3cSH/bodyworn",
    SaveFile    = "BODYWORN_Key.txt",
}

local ESP_COLORS = {
    Hostile = Color3.fromRGB(0, 120, 255), -- Синий
    Player  = Color3.fromRGB(255, 45, 45),  -- Красный
}

-- ==========================================================
-- ESP STATES & LOGIC (ALL HUMANOIDS IN WORKSPACE)
-- ==========================================================
local hostileEspEnabled = false
local playerEspEnabled = false

local espHighlights = {}
local espSyncConnection = nil
local descendantAddedConn = nil
local descendantRemovingConn = nil

local function getPlayerCharacterSet()
    local set = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr.Character then
            set[plr.Character] = plr
        end
    end
    return set
end

local function isOwnCharacter(model)
    return LP.Character ~= nil and model == LP.Character
end

local function classifyHumanoidModel(model, playerCharSet)
    if not model or not model:IsA("Model") then return nil end
    if isOwnCharacter(model) then return nil end

    local humanoid = model:FindFirstChildOfClass("Humanoid")
    if not humanoid or humanoid.Health <= 0 then return nil end

    if playerCharSet[model] or Players:GetPlayerFromCharacter(model) then
        return "Player"
    end

    if model:IsDescendantOf(workspace) then
        return "Hostile"
    end

    return nil
end

local function applyHighlight(model, mode)
    local color = ESP_COLORS[mode]
    if not color then return end

    local entry = espHighlights[model]
    if entry and entry.highlight and entry.highlight.Parent == model then
        entry.mode = mode
        entry.highlight.FillColor = color
        entry.highlight.OutlineColor = color
        entry.highlight.Enabled = true
        return
    end

    if entry and entry.highlight then
        pcall(function() entry.highlight:Destroy() end)
    end

    local hl = Instance.new("Highlight")
    hl.Name = "BODYWORN_ESP"
    hl.Adornee = model
    hl.FillColor = color
    hl.OutlineColor = color
    hl.FillTransparency = 0.45
    hl.OutlineTransparency = 0
    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    hl.Parent = model

    espHighlights[model] = {
        highlight = hl,
        mode = mode,
    }
end

local function removeHighlightForModel(model)
    local entry = espHighlights[model]
    if entry then
        if entry.highlight then
            pcall(function() entry.highlight:Destroy() end)
        end
        espHighlights[model] = nil
    end
    local leftover = model and model:FindFirstChild("BODYWORN_ESP")
    if leftover then
        pcall(function() leftover:Destroy() end)
    end
end

local function clearAllEsp()
    for model, entry in pairs(espHighlights) do
        if entry.highlight then
            pcall(function() entry.highlight:Destroy() end)
        end
        espHighlights[model] = nil
    end
    for _, inst in ipairs(workspace:GetDescendants()) do
        if inst:IsA("Highlight") and inst.Name == "BODYWORN_ESP" then
            pcall(function() inst:Destroy() end)
        end
    end
end

local function refreshEsp()
    if not hostileEspEnabled and not playerEspEnabled then
        clearAllEsp()
        return
    end

    local playerCharSet = getPlayerCharacterSet()
    local activeModels = {}

    for _, desc in ipairs(workspace:GetDescendants()) do
        if desc:IsA("Humanoid") and desc.Parent and desc.Parent:IsA("Model") then
            local model = desc.Parent
            local mode = classifyHumanoidModel(model, playerCharSet)

            if mode == "Hostile" and hostileEspEnabled then
                activeModels[model] = true
                applyHighlight(model, "Hostile")
            elseif mode == "Player" and playerEspEnabled then
                activeModels[model] = true
                applyHighlight(model, "Player")
            end
        end
    end

    for model in pairs(espHighlights) do
        if not activeModels[model] then
            removeHighlightForModel(model)
        end
    end
end

local function ensureEspListeners()
    if not espSyncConnection then
        local elapsed = 0
        espSyncConnection = RunService.Heartbeat:Connect(function(dt)
            if not hostileEspEnabled and not playerEspEnabled then return end
            elapsed += dt
            if elapsed >= 0.35 then
                elapsed = 0
                refreshEsp()
            end
        end)
    end

    if not descendantAddedConn then
        descendantAddedConn = workspace.DescendantAdded:Connect(function(obj)
            if not hostileEspEnabled and not playerEspEnabled then return end
            if obj:IsA("Humanoid") or (obj:IsA("Model") and obj:FindFirstChildOfClass("Humanoid")) then
                task.defer(refreshEsp)
            end
        end)
    end

    if not descendantRemovingConn then
        descendantRemovingConn = workspace.DescendantRemoving:Connect(function(obj)
            if obj:IsA("Model") and espHighlights[obj] then
                removeHighlightForModel(obj)
            elseif obj:IsA("Humanoid") and obj.Parent and obj.Parent:IsA("Model") and espHighlights[obj.Parent] then
                removeHighlightForModel(obj.Parent)
            end
        end)
    end
end

local function stopEspListenersIfIdle()
    if hostileEspEnabled or playerEspEnabled then return end

    if espSyncConnection then
        espSyncConnection:Disconnect()
        espSyncConnection = nil
    end
    if descendantAddedConn then
        descendantAddedConn:Disconnect()
        descendantAddedConn = nil
    end
    if descendantRemovingConn then
        descendantRemovingConn:Disconnect()
        descendantRemovingConn = nil
    end
    clearAllEsp()
end

local function toggleHostileEsp()
    hostileEspEnabled = not hostileEspEnabled
    if hostileEspEnabled then
        ensureEspListeners()
        refreshEsp()
    else
        stopEspListenersIfIdle()
        if playerEspEnabled then
            refreshEsp()
        end
    end
    return hostileEspEnabled
end

local function togglePlayerEsp()
    playerEspEnabled = not playerEspEnabled
    if playerEspEnabled then
        ensureEspListeners()
        refreshEsp()
    else
        stopEspListenersIfIdle()
        if hostileEspEnabled then
            refreshEsp()
        end
    end
    return playerEspEnabled
end

-- ==========================================================
-- KEY SYSTEM FUNCTION (WORK.INK)
-- ==========================================================
local function verifyWorkInkKey(token)
    token = tostring(token or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if #token < 5 then return false end

    if not httpRequest then
        warn("[KeySystem] Экзекутор не поддерживает функцию request.")
        return false
    end

    local checkUrl = string.format("https://work.ink/_api/v2/token/isValid/%s", token)
    local success, response = pcall(function()
        return httpRequest({
            Url = checkUrl,
            Method = "GET",
            Headers = {
                ["User-Agent"] = "DeltaExecutor/1.0",
                ["Accept"] = "application/json",
            },
        })
    end)

    if not success or type(response) ~= "table" or type(response.Body) ~= "string" then
        warn("[KeySystem] Check request failed:", tostring(response))
        return false
    end

    local ok, data = pcall(function()
        return HttpService:JSONDecode(response.Body)
    end)

    if not (ok and data and data.valid == true) then
        warn("[KeySystem] Key is invalid or already used.")
        return false
    end

    local deleteUrl = string.format("https://work.ink/_api/v2/token/isValid/%s?deleteToken=1", token)
    pcall(function()
        httpRequest({
            Url = deleteUrl,
            Method = "GET",
            Headers = {
                ["User-Agent"] = "DeltaExecutor/1.0",
                ["Accept"] = "application/json",
            },
        })
    end)

    return true
end

-- ==========================================================
-- TABS DATA
-- ==========================================================
local TABS = {
    {
        Name = "ESP",
        Buttons = {
            {
                Name = "Hostile ESP (Blue)",
                IsToggle = true,
                GetState = function() return hostileEspEnabled end,
                Callback = function()
                    return toggleHostileEsp()
                end,
            },
            {
                Name = "Players ESP (Red)",
                IsToggle = true,
                GetState = function() return playerEspEnabled end,
                Callback = function()
                    return togglePlayerEsp()
                end,
            },
        },
    },
}

-- ==========================================================
-- GUI CREATION
-- ==========================================================
local OLD = CoreGui:FindFirstChild("BodywornMenu") or LP.PlayerGui:FindFirstChild("BodywornMenu")
if OLD then OLD:Destroy() end

local parentGui = (gethui and gethui()) or CoreGui
if not pcall(function() local f = Instance.new("Folder"); f.Parent = parentGui; f:Destroy() end) then
    parentGui = LP:WaitForChild("PlayerGui")
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "BodywornMenu"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = parentGui

local main = Instance.new("Frame")
main.Name = "Main"
main.Size = CONFIG.Size
main.AnchorPoint = Vector2.new(0.5, 0.5)
main.Position = UDim2.fromScale(0.5, 0.5)
main.BackgroundColor3 = CONFIG.BgColor
main.BorderSizePixel = 0
main.Visible = false
main.Active = true
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 8)
main.Parent = screenGui

local sizeConstraint = Instance.new("UISizeConstraint")
sizeConstraint.MinSize = CONFIG.MinSize
sizeConstraint.MaxSize = CONFIG.MaxSize
sizeConstraint.Parent = main

local stroke = Instance.new("UIStroke")
stroke.Color = CONFIG.LineColor
stroke.Thickness = 1
stroke.Parent = main

local topBar = Instance.new("Frame")
topBar.Name = "TopBar"
topBar.Size = UDim2.new(1, 0, 0, 36)
topBar.BackgroundColor3 = CONFIG.PanelColor
topBar.BorderSizePixel = 0
Instance.new("UICorner", topBar).CornerRadius = UDim.new(0, 8)
topBar.Parent = main

local topFix = Instance.new("Frame")
topFix.Size = UDim2.new(1, 0, 0, 12)
topFix.Position = UDim2.new(0, 0, 1, -12)
topFix.BackgroundColor3 = CONFIG.PanelColor
topFix.BorderSizePixel = 0
topFix.Parent = topBar

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -100, 1, 0)
title.Position = UDim2.new(0, 14, 0, 0)
title.BackgroundTransparency = 1
title.Text = CONFIG.Title
title.TextColor3 = CONFIG.TextColor
title.Font = Enum.Font.GothamMedium
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = topBar

local minimizeBtn = Instance.new("TextButton")
minimizeBtn.Size = UDim2.fromOffset(32, 32)
minimizeBtn.Position = UDim2.new(1, -76, 0.5, -16)
minimizeBtn.BackgroundColor3 = CONFIG.BgColor
minimizeBtn.Text = "_"
minimizeBtn.TextColor3 = CONFIG.TextColor
minimizeBtn.Font = Enum.Font.GothamBold
minimizeBtn.TextSize = 20
minimizeBtn.TextYAlignment = Enum.TextYAlignment.Top
minimizeBtn.BorderSizePixel = 0
minimizeBtn.AutoButtonColor = false
Instance.new("UICorner", minimizeBtn).CornerRadius = UDim.new(0, 4)
minimizeBtn.Parent = topBar

minimizeBtn.MouseEnter:Connect(function()
    TweenService:Create(minimizeBtn, TweenInfo.new(0.15), {BackgroundColor3 = Color3.fromRGB(50, 50, 50)}):Play()
end)
minimizeBtn.MouseLeave:Connect(function()
    TweenService:Create(minimizeBtn, TweenInfo.new(0.15), {BackgroundColor3 = CONFIG.BgColor}):Play()
end)

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(32, 32)
closeBtn.Position = UDim2.new(1, -40, 0.5, -16)
closeBtn.BackgroundColor3 = CONFIG.BgColor
closeBtn.Text = "X"
closeBtn.TextColor3 = CONFIG.TextColor
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 14
closeBtn.BorderSizePixel = 0
closeBtn.AutoButtonColor = false
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 4)
closeBtn.Parent = topBar

closeBtn.MouseEnter:Connect(function()
    TweenService:Create(closeBtn, TweenInfo.new(0.15), {BackgroundColor3 = Color3.fromRGB(60, 30, 30), TextColor3 = Color3.fromRGB(255, 100, 100)}):Play()
end)
closeBtn.MouseLeave:Connect(function()
    TweenService:Create(closeBtn, TweenInfo.new(0.15), {BackgroundColor3 = CONFIG.BgColor, TextColor3 = CONFIG.TextColor}):Play()
end)

local floatBtn = Instance.new("TextButton")
floatBtn.Name = "FloatBtn"
floatBtn.Size = UDim2.fromOffset(48, 48)
floatBtn.AnchorPoint = Vector2.new(1, 0)
floatBtn.Position = UDim2.new(1, -20, 0, 20)
floatBtn.BackgroundColor3 = CONFIG.PanelColor
floatBtn.Text = "🔫"
floatBtn.TextColor3 = CONFIG.AccentColor
floatBtn.Font = Enum.Font.GothamBold
floatBtn.TextSize = 24
floatBtn.BorderSizePixel = 0
floatBtn.AutoButtonColor = false
floatBtn.Visible = false
Instance.new("UICorner", floatBtn).CornerRadius = UDim.new(1, 0)
floatBtn.Parent = screenGui

local floatStroke = Instance.new("UIStroke")
floatStroke.Color = CONFIG.LineColor
floatStroke.Thickness = 1
floatStroke.Parent = floatBtn

minimizeBtn.MouseButton1Click:Connect(function()
    main.Visible = false
    floatBtn.Visible = true
end)

closeBtn.MouseButton1Click:Connect(function()
    hostileEspEnabled = false
    playerEspEnabled = false
    stopEspListenersIfIdle()
    screenGui:Destroy()
end)

floatBtn.MouseButton1Click:Connect(function()
    main.Visible = true
    floatBtn.Visible = false
end)

do
    local dragging, dragStart, startPos
    floatBtn.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = floatBtn.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            floatBtn.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end)
end

do
    local dragging, dragStart, startPos
    topBar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = main.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end)
end

local sidebar = Instance.new("Frame")
sidebar.Name = "Sidebar"
sidebar.Size = UDim2.new(0.28, 0, 1, -36)
sidebar.Position = UDim2.new(0, 0, 0, 36)
sidebar.BackgroundColor3 = CONFIG.SideColor
sidebar.BorderSizePixel = 0
sidebar.Parent = main

local sidebarConstraint = Instance.new("UISizeConstraint")
sidebarConstraint.MinSize = Vector2.new(110, 0)
sidebarConstraint.MaxSize = Vector2.new(170, math.huge)
sidebarConstraint.Parent = sidebar

local content = Instance.new("ScrollingFrame")
content.Name = "Content"
content.Size = UDim2.new(1 - sidebar.Size.X.Scale, -sidebar.Size.X.Offset, 1, -36)
content.Position = UDim2.new(sidebar.Size.X.Scale, sidebar.Size.X.Offset, 0, 36)
content.BackgroundColor3 = CONFIG.BgColor
content.BorderSizePixel = 0
content.ScrollBarThickness = 3
content.ScrollBarImageColor3 = CONFIG.AccentColor
content.CanvasSize = UDim2.new(0, 0, 0, 0)
content.AutomaticCanvasSize = Enum.AutomaticSize.Y
content.Parent = main

local contentPadding = Instance.new("UIPadding")
contentPadding.PaddingTop = UDim.new(0, 12)
contentPadding.PaddingLeft = UDim.new(0, 12)
contentPadding.PaddingRight = UDim.new(0, 12)
contentPadding.PaddingBottom = UDim.new(0, 12)
contentPadding.Parent = content

local contentLayout = Instance.new("UIListLayout")
contentLayout.Padding = UDim.new(0, 8)
contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
contentLayout.Parent = content

local tabButtons = {}
local tabPages = {}

local function createButton(parent, info)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 36)
    btn.BackgroundColor3 = CONFIG.PanelColor
    btn.Text = ""
    btn.AutoButtonColor = false
    btn.BorderSizePixel = 0
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 5)
    btn.Parent = parent

    local strokeBtn = Instance.new("UIStroke")
    strokeBtn.Color = CONFIG.LineColor
    strokeBtn.Thickness = 1
    strokeBtn.Parent = btn

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -16, 1, 0)
    lbl.Position = UDim2.new(0, 10, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = info.Name
    lbl.TextColor3 = CONFIG.TextColor
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 13
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = btn

    local function syncVisualState()
        if not info.IsToggle then return end
        local active = info.GetState and info.GetState() or false
        lbl.Text = info.Name .. (active and " [ON]" or " [OFF]")
        btn.BackgroundColor3 = active and Color3.fromRGB(28, 42, 56) or CONFIG.PanelColor
        strokeBtn.Color = active and CONFIG.AccentColor or CONFIG.LineColor
    end

    syncVisualState()

    btn.MouseEnter:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.12), {BackgroundColor3 = Color3.fromRGB(32, 32, 32)}):Play()
        TweenService:Create(strokeBtn, TweenInfo.new(0.12), {Color = CONFIG.AccentColor}):Play()
    end)
    btn.MouseLeave:Connect(function()
        local active = info.IsToggle and info.GetState and info.GetState()
        local targetBg = active and Color3.fromRGB(28, 42, 56) or CONFIG.PanelColor
        local targetStroke = active and CONFIG.AccentColor or CONFIG.LineColor
        TweenService:Create(btn, TweenInfo.new(0.12), {BackgroundColor3 = targetBg}):Play()
        TweenService:Create(strokeBtn, TweenInfo.new(0.12), {Color = targetStroke}):Play()
    end)
    btn.MouseButton1Click:Connect(function()
        local ok, err = pcall(info.Callback or function() end)
        if not ok then
            warn("[Menu] Callback error: " .. tostring(err))
        else
            syncVisualState()
        end
    end)
    return btn
end

local function showTab(index)
    for i, page in pairs(tabPages) do
        page.Visible = (i == index)
    end
    for i, btn in pairs(tabButtons) do
        local selected = (i == index)
        TweenService:Create(btn, TweenInfo.new(0.12), {
            BackgroundColor3 = selected and Color3.fromRGB(30, 30, 30) or CONFIG.SideColor,
            TextColor3 = selected and CONFIG.TextColor or CONFIG.DimText,
        }):Play()
        if btn:FindFirstChild("Indicator") then
            btn.Indicator.BackgroundTransparency = selected and 0 or 1
        end
    end
end

for i, tabInfo in ipairs(TABS) do
    local tabBtn = Instance.new("TextButton")
    tabBtn.Size = UDim2.new(1, -12, 0, 36)
    tabBtn.Position = UDim2.new(0, 6, 0, 6 + (i - 1) * 42)
    tabBtn.BackgroundColor3 = CONFIG.SideColor
    tabBtn.Text = tabInfo.Name
    tabBtn.TextColor3 = CONFIG.DimText
    tabBtn.Font = Enum.Font.Gotham
    tabBtn.TextSize = 13
    tabBtn.BorderSizePixel = 0
    tabBtn.AutoButtonColor = false
    tabBtn.TextXAlignment = Enum.TextXAlignment.Left
    Instance.new("UICorner", tabBtn).CornerRadius = UDim.new(0, 5)
    tabBtn.Parent = sidebar

    local pad = Instance.new("UIPadding")
    pad.PaddingLeft = UDim.new(0, 10)
    pad.Parent = tabBtn

    local indicator = Instance.new("Frame")
    indicator.Name = "Indicator"
    indicator.Size = UDim2.new(0, 3, 0, 16)
    indicator.Position = UDim2.new(0, -6, 0.5, -8)
    indicator.BackgroundColor3 = CONFIG.AccentColor
    indicator.BorderSizePixel = 0
    indicator.BackgroundTransparency = 1
    Instance.new("UICorner", indicator).CornerRadius = UDim.new(1, 0)
    indicator.Parent = tabBtn

    tabBtn.MouseEnter:Connect(function()
        if not tabPages[i].Visible then
            TweenService:Create(tabBtn, TweenInfo.new(0.12), {TextColor3 = CONFIG.TextColor}):Play()
        end
    end)
    tabBtn.MouseLeave:Connect(function()
        if not tabPages[i].Visible then
            TweenService:Create(tabBtn, TweenInfo.new(0.12), {TextColor3 = CONFIG.DimText}):Play()
        end
    end)
    tabBtn.MouseButton1Click:Connect(function() showTab(i) end)

    tabButtons[i] = tabBtn

    local page = Instance.new("Frame")
    page.Name = "Page_" .. tabInfo.Name
    page.Size = UDim2.new(1, 0, 0, 0)
    page.AutomaticSize = Enum.AutomaticSize.Y
    page.BackgroundTransparency = 1
    page.Visible = false
    page.Parent = content

    local pageLayout = Instance.new("UIListLayout")
    pageLayout.Padding = UDim.new(0, 8)
    pageLayout.SortOrder = Enum.SortOrder.LayoutOrder
    pageLayout.Parent = page

    for _, b in ipairs(tabInfo.Buttons or {}) do
        createButton(page, b)
    end

    tabPages[i] = page
end

if #TABS > 0 then showTab(1) end

do
    local function clampMainToViewport()
        local vp = workspace.CurrentCamera.ViewportSize
        local abs = main.AbsolutePosition
        local absSize = main.AbsoluteSize

        local minX = -(absSize.X * 0.5)
        local maxX = vp.X - (absSize.X * 0.5)
        local minY = -(absSize.Y * 0.5)
        local maxY = vp.Y - (absSize.Y * 0.5)

        local centerX = abs.X + absSize.X * 0.5
        local centerY = abs.Y + absSize.Y * 0.5

        local newX = math.clamp(centerX, minX + absSize.X * 0.5, maxX)
        local newY = math.clamp(centerY, minY + absSize.Y * 0.5, maxY)

        if newX ~= centerX or newY ~= centerY then
            main.Position = UDim2.fromOffset(newX, newY)
        end
    end

    workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
        task.defer(clampMainToViewport)
    end)
end

-- ==========================================================
-- WORK.INK KEY SYSTEM UI
-- ==========================================================
local keyOverlay = Instance.new("Frame")
keyOverlay.Name = "KeyOverlay"
keyOverlay.Size = UDim2.fromScale(1, 1)
keyOverlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
keyOverlay.BackgroundTransparency = 0.7
keyOverlay.ZIndex = 100
keyOverlay.Parent = screenGui

local keyBox = Instance.new("Frame")
keyBox.Name = "KeyBox"
keyBox.Size = UDim2.fromOffset(380, 280)
keyBox.Position = UDim2.fromScale(0.5, 0.5)
keyBox.AnchorPoint = Vector2.new(0.5, 0.5)
keyBox.BackgroundColor3 = CONFIG.BgColor
keyBox.BorderSizePixel = 0
keyBox.ZIndex = 101
Instance.new("UICorner", keyBox).CornerRadius = UDim.new(0, 8)
keyBox.Parent = keyOverlay

local kbStroke = Instance.new("UIStroke")
kbStroke.Color = CONFIG.AccentColor
kbStroke.Thickness = 2
kbStroke.Parent = keyBox

local kbTitle = Instance.new("TextLabel")
kbTitle.Size = UDim2.new(1, 0, 0, 40)
kbTitle.BackgroundTransparency = 1
kbTitle.Text = "🔐 Access Required"
kbTitle.TextColor3 = CONFIG.TextColor
kbTitle.Font = Enum.Font.GothamBold
kbTitle.TextSize = 18
kbTitle.ZIndex = 101
kbTitle.Parent = keyBox

local kbInstr = Instance.new("TextLabel")
kbInstr.Size = UDim2.new(1, -20, 0, 50)
kbInstr.Position = UDim2.new(0, 10, 0, 45)
kbInstr.BackgroundTransparency = 1
kbInstr.Text = "Please complete the verification below to unlock BODYWORN🔫."
kbInstr.TextColor3 = CONFIG.DimText
kbInstr.Font = Enum.Font.Gotham
kbInstr.TextSize = 12
kbInstr.TextWrapped = true
kbInstr.ZIndex = 101
kbInstr.Parent = keyBox

local copyLinkBtn = Instance.new("TextButton")
copyLinkBtn.Size = UDim2.new(1, -20, 0, 36)
copyLinkBtn.Position = UDim2.new(0, 10, 0, 95)
copyLinkBtn.BackgroundColor3 = CONFIG.PanelColor
copyLinkBtn.Text = "📋 Copy Verification Link"
copyLinkBtn.TextColor3 = CONFIG.AccentColor
copyLinkBtn.Font = Enum.Font.GothamMedium
copyLinkBtn.TextSize = 13
copyLinkBtn.BorderSizePixel = 0
copyLinkBtn.ZIndex = 101
Instance.new("UICorner", copyLinkBtn).CornerRadius = UDim.new(0, 4)
copyLinkBtn.Parent = keyBox

copyLinkBtn.MouseEnter:Connect(function()
    TweenService:Create(copyLinkBtn, TweenInfo.new(0.15), {BackgroundColor3 = Color3.fromRGB(32, 32, 32)}):Play()
end)
copyLinkBtn.MouseLeave:Connect(function()
    TweenService:Create(copyLinkBtn, TweenInfo.new(0.15), {BackgroundColor3 = CONFIG.PanelColor}):Play()
end)

copyLinkBtn.MouseButton1Click:Connect(function()
    if setclipboard then
        setclipboard(KEY_CONFIG.WorkInkLink)
        kbInstr.Text = "✅ Link copied! Complete the steps and paste your key below."
        kbInstr.TextColor3 = Color3.fromRGB(100, 255, 100)
        task.wait(3)
        kbInstr.Text = "Please complete the verification below to unlock BODYWORN🔫."
        kbInstr.TextColor3 = CONFIG.DimText
    else
        kbInstr.Text = "⚠️ Clipboard not supported. Link: " .. KEY_CONFIG.WorkInkLink
    end
end)

local keyInput = Instance.new("TextBox")
keyInput.Size = UDim2.new(1, -20, 0, 40)
keyInput.Position = UDim2.new(0, 10, 0, 140)
keyInput.BackgroundColor3 = CONFIG.PanelColor
keyInput.Text = ""
keyInput.PlaceholderText = "Paste your key here..."
keyInput.PlaceholderColor3 = CONFIG.DimText
keyInput.TextColor3 = CONFIG.TextColor
keyInput.Font = Enum.Font.GothamMedium
keyInput.TextSize = 14
keyInput.BorderSizePixel = 0
keyInput.ZIndex = 101
keyInput.ClearTextOnFocus = false
Instance.new("UICorner", keyInput).CornerRadius = UDim.new(0, 4)
keyInput.Parent = keyBox

local kiStroke = Instance.new("UIStroke")
kiStroke.Color = CONFIG.LineColor
kiStroke.Thickness = 1
kiStroke.Parent = keyInput

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -20, 0, 20)
statusLabel.Position = UDim2.new(0, 10, 0, 185)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = ""
statusLabel.TextColor3 = Color3.fromRGB(255, 80, 80)
statusLabel.Font = Enum.Font.GothamMedium
statusLabel.TextSize = 12
statusLabel.ZIndex = 101
statusLabel.Parent = keyBox

local activateBtn = Instance.new("TextButton")
activateBtn.Size = UDim2.new(1, -20, 0, 40)
activateBtn.Position = UDim2.new(0, 10, 0, 210)
activateBtn.BackgroundColor3 = CONFIG.AccentColor
activateBtn.Text = "Unlock Menu"
activateBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
activateBtn.Font = Enum.Font.GothamBold
activateBtn.TextSize = 14
activateBtn.BorderSizePixel = 0
activateBtn.ZIndex = 101
Instance.new("UICorner", activateBtn).CornerRadius = UDim.new(0, 4)
activateBtn.Parent = keyBox

activateBtn.MouseEnter:Connect(function()
    if activateBtn.Interactable ~= false then
        TweenService:Create(activateBtn, TweenInfo.new(0.15), {BackgroundColor3 = Color3.fromRGB(0, 190, 255)}):Play()
    end
end)
activateBtn.MouseLeave:Connect(function()
    if activateBtn.Interactable ~= false then
        TweenService:Create(activateBtn, TweenInfo.new(0.15), {BackgroundColor3 = CONFIG.AccentColor}):Play()
    end
end)

activateBtn.MouseButton1Click:Connect(function()
    local enteredKey = keyInput.Text
    if #enteredKey < 5 then
        statusLabel.Text = "⚠️ Invalid key format."
        return
    end

    statusLabel.Text = "⏳ Verifying with server..."
    statusLabel.TextColor3 = CONFIG.TextColor
    activateBtn.Text = "Checking..."
    activateBtn.Interactable = false

    task.spawn(function()
        local isValid = verifyWorkInkKey(enteredKey)
        task.wait()

        if isValid then
            statusLabel.Text = "✅ Success! Key accepted."
            statusLabel.TextColor3 = Color3.fromRGB(100, 255, 100)
            task.wait(0.8)

            if writefile then
                pcall(function() writefile(KEY_CONFIG.SaveFile, enteredKey) end)
            end

            keyOverlay:Destroy()
            main.Visible = true
        else
            statusLabel.Text = "❌ Key invalid, expired, or already used."
            statusLabel.TextColor3 = Color3.fromRGB(255, 80, 80)
            activateBtn.Text = "Unlock Menu"
            activateBtn.Interactable = true
        end
    end)
end)

local function checkSavedKey()
    if readfile and isfile then
        if isfile(KEY_CONFIG.SaveFile) then
            local savedKey = readfile(KEY_CONFIG.SaveFile)
            if verifyWorkInkKey(savedKey) then
                keyOverlay:Destroy()
                main.Visible = true
                return
            else
                pcall(function() delfile(KEY_CONFIG.SaveFile) end)
            end
        end
    end
    main.Visible = false
end

checkSavedKey()
