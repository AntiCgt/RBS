local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LP = Players.LocalPlayer
local httpRequest = request or http_request or (syn and syn.request) or (http and http.request)

-- ==========================================================
-- CONFIGURATION
-- ==========================================================
local CONFIG = {
    Title       = "In This World🌍",
    Size        = UDim2.fromScale(0.42, 0.55),
    MinSize     = Vector2.new(320, 260),
    MaxSize     = Vector2.new(620, 480),
    AccentColor = Color3.fromRGB(0, 170, 255),
    BgColor     = Color3.fromRGB(16, 16, 16),
    PanelColor  = Color3.fromRGB(22, 22, 22),
    SideColor   = Color3.fromRGB(20, 20, 20),
    TextColor   = Color3.fromRGB(235, 235, 235),
    DimText     = Color3.fromRGB(150, 150, 150),
    LineColor   = Color3.fromRGB(38, 38, 38),
}

-- ==========================================================
-- STATES
-- ==========================================================
local isFlying = false
local isNoclip = false
local flyConnection = nil
local noclipConnection = nil
local coinsCooldown = false

local farmPowerActive = false
local farmPowerThread = nil

-- ==========================================================
-- FUNCTIONS
-- ==========================================================

local function teleportToNearest(objectName)
    local char = LP.Character
    if not char or not char:FindFirstChild("HumanoidRootPart") then return end

    local closestPart = nil
    local shortestDistance = math.huge
    local myPos = char.HumanoidRootPart.Position

    for _, obj in ipairs(workspace:GetDescendants()) do
        if obj.Name == objectName and obj:IsA("BasePart") then
            local dist = (obj.Position - myPos).Magnitude
            if dist < shortestDistance then
                shortestDistance = dist
                closestPart = obj
            end
        end
    end

    if closestPart then
        char.HumanoidRootPart.CFrame = closestPart.CFrame + Vector3.new(0, 3, 0)
    end
end

-- ==========================================================
-- FARM POWER
-- ==========================================================
local function getMyPlot()
    local map = workspace:FindFirstChild("Map")
    if not map then return nil end
    local plots = map:FindFirstChild("Plots")
    if not plots then return nil end

    -- 1) ищем плот, где есть Curl.Base и который "наш"
    local fallback = nil
    for _, plot in ipairs(plots:GetChildren()) do
        local curl = plot:FindFirstChild("Curl")
        if curl and curl:FindFirstChild("Base") then
            if not fallback then fallback = plot end

            -- проверяем владельца по разным возможным полям
            for _, attrName in ipairs({"Owner", "owner", "UserId", "Player", "PlayerName", "Occupant"}) do
                local v = plot:GetAttribute(attrName)
                if v ~= nil then
                    if v == LP or v == LP.UserId or v == LP.Name then
                        return plot
                    end
                end
            end

            -- проверяем дочерние объекты на совпадение с игроком
            for _, child in ipairs(plot:GetDescendants()) do
                if child.Name == LP.Name or (child:IsA("ObjectValue") and child.Value == LP) then
                    return plot
                end
            end
        end
    end

    return fallback
end

local function stopFarmPower()
    if farmPowerThread then
        pcall(function() task.cancel(farmPowerThread) end)
        farmPowerThread = nil
    end
    farmPowerActive = false

    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    local act = remotes and remotes:FindFirstChild("Act")
    if act then
        pcall(function()
            act:FireServer("bench", false)
        end)
    end
end

local function startFarmPower()
    local plot = getMyPlot()
    if not plot then
        warn("[FarmPower] Не найден плот с Curl.Base")
        return false
    end

    local curl = plot:FindFirstChild("Curl")
    local base = curl and curl:FindFirstChild("Base")
    if not base then
        warn("[FarmPower] У плота нет Curl.Base")
        return false
    end

    local char = LP.Character
    if not char or not char:FindFirstChild("HumanoidRootPart") then
        warn("[FarmPower] Нет персонажа")
        return false
    end

    char.HumanoidRootPart.CFrame = base.CFrame + Vector3.new(0, 3, 0)

    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    local act = remotes and remotes:FindFirstChild("Act")
    if not act then
        warn("[FarmPower] Не найден Remotes.Act")
        return false
    end

    farmPowerActive = true
    farmPowerThread = task.spawn(function()
        while farmPowerActive do
            pcall(function()
                act:FireServer("curlBoost", 3)
            end)
            task.wait(1)
        end
    end)

    return true
end

local function toggleFarmPower()
    if farmPowerActive then
        stopFarmPower()
        print("[FarmPower] Остановлено")
    else
        if startFarmPower() then
            print("[FarmPower] Запущено")
        end
    end
end

-- ==========================================================
-- FLY / NOCLIP
-- ==========================================================
local function toggleFly()
    isFlying = not isFlying
    local char = LP.Character
    if not char then return end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local humanoid = char:FindFirstChild("Humanoid")

    if not hrp or not humanoid then return end

    if isFlying then
        humanoid.PlatformStand = true
        local bodyVelocity = Instance.new("BodyVelocity")
        bodyVelocity.Name = "FlyVelocity"
        bodyVelocity.MaxForce = Vector3.new(1e5, 1e5, 1e5)
        bodyVelocity.Velocity = Vector3.zero
        bodyVelocity.Parent = hrp

        local bodyGyro = Instance.new("BodyGyro")
        bodyGyro.Name = "FlyGyro"
        bodyGyro.MaxTorque = Vector3.new(1e5, 1e5, 1e5)
        bodyGyro.P = 1000
        bodyGyro.Parent = hrp

        flyConnection = RunService.RenderStepped:Connect(function()
            if not isFlying then return end
            local cam = workspace.CurrentCamera
            local moveDir = Vector3.zero

            if UserInputService:IsKeyDown(Enum.KeyCode.W) then moveDir += cam.CFrame.LookVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.S) then moveDir -= cam.CFrame.LookVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.A) then moveDir -= cam.CFrame.RightVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) then moveDir += cam.CFrame.RightVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.Space) then moveDir += Vector3.new(0, 1, 0) end
            if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then moveDir -= Vector3.new(0, 1, 0) end

            bodyVelocity.Velocity = moveDir * 50
            bodyGyro.CFrame = cam.CFrame
        end)
    else
        humanoid.PlatformStand = false
        if hrp:FindFirstChild("FlyVelocity") then hrp.FlyVelocity:Destroy() end
        if hrp:FindFirstChild("FlyGyro") then hrp.FlyGyro:Destroy() end
        if flyConnection then flyConnection:Disconnect() flyConnection = nil end
    end
end

local function toggleNoclip()
    isNoclip = not isNoclip
    local char = LP.Character
    if not char then return end

    if isNoclip then
        noclipConnection = RunService.Stepped:Connect(function()
            if not isNoclip then return end
            local currentChar = LP.Character
            if currentChar then
                for _, part in ipairs(currentChar:GetDescendants()) do
                    if part:IsA("BasePart") and part.CanCollide then
                        part.CanCollide = false
                    end
                end
            end
        end)
    else
        if noclipConnection then noclipConnection:Disconnect() noclipConnection = nil end
        local currentChar = LP.Character
        if currentChar then
            for _, part in ipairs(currentChar:GetDescendants()) do
                if part:IsA("BasePart") then
                    part.CanCollide = true
                end
            end
        end
    end
end

local function completeQuests()
    local player = Players.LocalPlayer
    local playerGui = player:FindFirstChild("PlayerGui")
    if not playerGui then warn("[Menu] Error: PlayerGui not found") return end

    local ui = playerGui:FindFirstChild("UI")
    if not ui then warn("[Menu] Error: UI not found in PlayerGui") return end

    local hud = ui:FindFirstChild("Hud")
    if not hud then warn("[Menu] Error: Hud not found in UI") return end

    local missionTracker = hud:FindFirstChild("Mission_Tracker")
    if not missionTracker then warn("[Menu] Error: Mission_Tracker not found in Hud") return end

    local slider = missionTracker:FindFirstChild("Slider")
    if not slider then warn("[Menu] Error: Slider not found in Mission_Tracker") return end

    local foundAny = false

    local function processMission(missionName)
        local mission = slider:FindFirstChild(missionName)
        if not mission then return end

        local card = mission:FindFirstChild("Card")
        if not card then return end

        local nameLabel = card:FindFirstChild("Name_Label")
        if not nameLabel then return end

        local text = nameLabel.Text

        if string.lower(text):match("dash (%d+) times") then
            foundAny = true

            local totalNeeded = tonumber(string.lower(text):match("dash (%d+) times")) or 10
            local progressLabel = card:FindFirstChild("Progress_Label")
            if not progressLabel then
                warn("[Menu] Error: Progress_Label not found")
                return
            end

            local attempts = 0
            while attempts < 100 do
                attempts = attempts + 1

                local progressText = progressLabel.Text
                local doneStr = progressText:match("(%d+)/")
                local currentDone = tonumber(doneStr) or 0

                local timesToDo = totalNeeded - currentDone

                if timesToDo <= 0 then
                    break
                end

                local VirtualInputManager = game:GetService("VirtualInputManager")
                if VirtualInputManager then
                    VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Q, false, game)
                    task.wait(0.1)
                    VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Q, false, game)
                else
                    if keypress then
                        keypress(Enum.KeyCode.Q)
                        task.wait(0.1)
                        keyrelease(Enum.KeyCode.Q)
                    end
                end

                task.wait(3.5)
            end
        end
    end

    processMission("Mission_1")
    processMission("Mission_2")
    processMission("Mission_3")

    if not foundAny then
        warn("[Menu] No active 'Dash' quests found.")
    end
end

-- ==========================================================
-- TABS DATA
-- ==========================================================
local TABS = {
    {
        Name = "Main",
        Buttons = {
            { Name = "Teleport Up", Callback = function()
                local char = LP.Character
                if char and char:FindFirstChild("HumanoidRootPart") then
                    char.HumanoidRootPart.CFrame += Vector3.new(0, 50, 0)
                end
            end },
            { Name = "Get 30 coins(5 min cd)", Callback = function()
                if coinsCooldown then
                    warn("[Menu] Button is on cooldown! Please wait.")
                    return
                end

                coinsCooldown = true
                teleportToNearest("SkyFinish")
                task.wait(1)
                teleportToNearest("Finish")

                task.spawn(function()
                    task.wait(300)
                    coinsCooldown = false
                end)
            end },
            { Name = "Complete Quests", Callback = function()
                completeQuests()
            end },
            { Name = "Farm Power", Callback = function()
                toggleFarmPower()
            end },
        }
    },
    {
        Name = "Player",
        Buttons = {
            { Name = "Reset Character", Callback = function()
                local char = LP.Character
                if char and char:FindFirstChild("Humanoid") then
                    char.Humanoid.Health = 0
                end
            end },
            { Name = "Toggle Fly", Callback = function() toggleFly() end },
            { Name = "Toggle Noclip", Callback = function() toggleNoclip() end },
        }
    },
}

-- ==========================================================
-- GUI CREATION
-- ==========================================================
local OLD = CoreGui:FindFirstChild("LaconicMenu") or LP.PlayerGui:FindFirstChild("LaconicMenu")
if OLD then OLD:Destroy() end

local parentGui = (gethui and gethui()) or CoreGui
if not pcall(function() local f = Instance.new("Folder"); f.Parent = parentGui; f:Destroy() end) then
    parentGui = LP:WaitForChild("PlayerGui")
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "LaconicMenu"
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
main.Visible = true -- ключи отключены, меню сразу открыто
main.Active = true
main.Parent = screenGui
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 8)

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
topBar.Parent = main
Instance.new("UICorner", topBar).CornerRadius = UDim.new(0, 8)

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
minimizeBtn.Parent = topBar
Instance.new("UICorner", minimizeBtn).CornerRadius = UDim.new(0, 4)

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
closeBtn.Parent = topBar
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 4)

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
floatBtn.Text = "🌍"
floatBtn.TextColor3 = CONFIG.AccentColor
floatBtn.Font = Enum.Font.GothamBold
floatBtn.TextSize = 24
floatBtn.BorderSizePixel = 0
floatBtn.AutoButtonColor = false
floatBtn.Visible = false
floatBtn.Parent = screenGui
Instance.new("UICorner", floatBtn).CornerRadius = UDim.new(1, 0)

local floatStroke = Instance.new("UIStroke")
floatStroke.Color = CONFIG.LineColor
floatStroke.Thickness = 1
floatStroke.Parent = floatBtn

minimizeBtn.MouseButton1Click:Connect(function()
    main.Visible = false
    floatBtn.Visible = true
end)

closeBtn.MouseButton1Click:Connect(function()
    -- при закрытии меню корректно останавливаем фарм, чтобы не спамить ивенты
    if farmPowerActive then stopFarmPower() end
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
    btn.Parent = parent
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 5)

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

    btn.MouseEnter:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.12), {BackgroundColor3 = Color3.fromRGB(32, 32, 32)}):Play()
        TweenService:Create(strokeBtn, TweenInfo.new(0.12), {Color = CONFIG.AccentColor}):Play()
    end)
    btn.MouseLeave:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.12), {BackgroundColor3 = CONFIG.PanelColor}):Play()
        TweenService:Create(strokeBtn, TweenInfo.new(0.12), {Color = CONFIG.LineColor}):Play()
    end)
    btn.MouseButton1Click:Connect(function()
        local ok, err = pcall(info.Callback or function() end)
        if not ok then warn("[Menu] Callback error: " .. tostring(err)) end
    end)
    return btn
end

local function createInput(parent, placeholder, defaultText, callback)
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(1, 0, 0, 36)
    frame.BackgroundColor3 = CONFIG.PanelColor
    frame.BorderSizePixel = 0
    frame.Parent = parent
    Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 5)

    local stroke = Instance.new("UIStroke")
    stroke.Color = CONFIG.LineColor
    stroke.Thickness = 1
    stroke.Parent = frame

    local textBox = Instance.new("TextBox")
    textBox.Size = UDim2.new(1, -10, 1, 0)
    textBox.Position = UDim2.new(0, 5, 0, 0)
    textBox.BackgroundTransparency = 1
    textBox.Text = defaultText or ""
    textBox.PlaceholderText = placeholder
    textBox.TextColor3 = CONFIG.TextColor
    textBox.PlaceholderColor3 = CONFIG.DimText
    textBox.Font = Enum.Font.Gotham
    textBox.TextSize = 13
    textBox.TextXAlignment = Enum.TextXAlignment.Left
    textBox.ClearTextOnFocus = false
    textBox.Parent = frame

    textBox.FocusLost:Connect(function()
        callback(textBox.Text)
    end)

    return frame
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
    tabBtn.Parent = sidebar
    Instance.new("UICorner", tabBtn).CornerRadius = UDim.new(0, 5)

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
    indicator.Parent = tabBtn
    Instance.new("UICorner", indicator).CornerRadius = UDim.new(1, 0)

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
    page.Size = UDim2.new(1, 0, 1, 0)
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

    if tabInfo.Name == "Player" then
        createInput(page, "Speed (e.g. 50)", "16", function(text)
            local char = LP.Character
            if char and char:FindFirstChild("Humanoid") then
                local num = tonumber(text)
                if num then
                    char.Humanoid.WalkSpeed = num
                else
                    warn("[Menu] Please enter a number!")
                end
            end
        end)

        createInput(page, "Jump Power (e.g. 100)", "50", function(text)
            local char = LP.Character
            if char and char:FindFirstChild("Humanoid") then
                local num = tonumber(text)
                if num then
                    char.Humanoid.JumpPower = num
                else
                    warn("[Menu] Please enter a number!")
                end
            end
        end)

        createButton(page, { Name = "Reset Speed (16)", Callback = function()
            local char = LP.Character
            if char and char:FindFirstChild("Humanoid") then
                char.Humanoid.WalkSpeed = 16
            end
        end })

        createButton(page, { Name = "Reset Jump (50)", Callback = function()
            local char = LP.Character
            if char and char:FindFirstChild("Humanoid") then
                char.Humanoid.JumpPower = 50
            end
        end })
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
