local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")

local LP = Players.LocalPlayer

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
local flyConnection = nil
local speedConnection = nil
local autoBuildActive = false
local autoBuildConnection = nil
local noClipActive = false
local noclipConnection = nil
local autoBuildThread = nil
local blockedEarths = {}

-- ==========================================================
-- FUNCTIONS
-- ==========================================================

local function GetNil(Name, DebugId)
    for _, Object in ipairs(getnilinstances()) do
        if Object.Name == Name and Object:GetDebugId() == DebugId then
            return Object
        end
    end
end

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

local function toggleSpeedHack()
    if speedConnection then
        speedConnection:Disconnect()
        speedConnection = nil
        local char = LP.Character
        if char and char:FindFirstChild("Humanoid") then
            char.Humanoid.WalkSpeed = 16
        end
    else
        speedConnection = RunService.RenderStepped:Connect(function()
            local char = LP.Character
            if char and char:FindFirstChild("Humanoid") then
                char.Humanoid.WalkSpeed = 100
            end
        end)
    end
end

local function toggleNoclip()
    noClipActive = not noClipActive
    local char = LP.Character
    if not char then return end
    
    if noClipActive then
        noclipConnection = RunService.Stepped:Connect(function()
            if not noClipActive then return end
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

-- ==========================================================
-- AUTO BUILD FUNCTIONS
-- ==========================================================

-- Парсим разрешенные слои и высоты
local function getCarveAllowedData()
    local site = workspace:FindFirstChild("Site")
    if not site then return {} end
    
    local carveAllowed = site:GetAttribute("CarveAllowed")
    if not carveAllowed or type(carveAllowed) ~= "string" then return {} end
    
    local allowedData = {}
    -- Формат строки: "layer:height,layer:height"
    for layerStr, heightStr in carveAllowed:gmatch("(%d+):(%-?[%d.]+)") do
        local layer = tonumber(layerStr)
        local height = tonumber(heightStr)
        if layer and height then
            -- Если слой уже есть, берем минимальную высоту (как в оригинальном скрипте игры)
            if not allowedData[layer] or height < allowedData[layer] then
                allowedData[layer] = height
            end
        end
    end
    return allowedData
end

local function toggleAutoBuild()
    autoBuildActive = not autoBuildActive

    if autoBuildActive then
        if autoBuildThread then
            task.cancel(autoBuildThread)
            autoBuildThread = nil
        end

        blockedEarths = {}

        autoBuildThread = task.spawn(function()
            while autoBuildActive do
                local char = LP.Character
                if not char or not char:FindFirstChild("HumanoidRootPart") then
                    task.wait(0.5)
                    continue
                end
                local hrp = char.HumanoidRootPart

                local buildSite = workspace:FindFirstChild("BuildSite")
                if not buildSite then task.wait(0.5) continue end

                local event = game:GetService("ReplicatedStorage"):WaitForChild("ForestHouse"):WaitForChild("Remotes"):WaitForChild("Act")
                if not event then task.wait(0.5) continue end

                -- ЭТАП 1: Ghosts
                local ghostsFolder = buildSite:FindFirstChild("Ghosts")
                local ghostList = {}
                if ghostsFolder then
                    for _, g in ipairs(ghostsFolder:GetChildren()) do
                        if g.Name == "Ghost" then
                            table.insert(ghostList, g)
                        end
                    end
                end

                if #ghostList > 0 then
                    local ghost = ghostList[1]
                    local targetPos = ghost.Position
                    local teleportPos = targetPos + Vector3.new(0, 3, 0)
                    
                    hrp.CFrame = CFrame.new(teleportPos, targetPos)
                    
                    local lookDir = (targetPos - teleportPos).Unit
                    local fireLookVector = Vector3.new(lookDir.X, -0.52, lookDir.Z)

                    event:FireServer(1, GetNil("Ghost", ghost:GetDebugId()), targetPos, fireLookVector)
                    
                    local timeout = 0
                    while autoBuildActive and ghost.Parent and timeout < 30 do
                        task.wait(0.1)
                        timeout += 0.1
                    end
                    task.wait(0.2)
                else
                    -- ЭТАП 2: Earth
                    local props = buildSite:FindFirstChild("Props")
                    local earthFolder = props and props:FindFirstChild("Earth")
                    
                    if earthFolder then
                        local allEarths = {}
                        for _, earth in ipairs(earthFolder:GetChildren()) do
                            if earth.Name == "Earth" then
                                table.insert(allEarths, earth)
                            end
                        end

                        if #allEarths > 0 then
                            -- Группируем блоки по высоте (слоям)
                            local layers = {}
                            for _, earth in ipairs(allEarths) do
                                local y = math.round(earth.Position.Y * 10) / 10 -- Округляем до 0.1
                                if not layers[y] then
                                    layers[y] = {}
                                end
                                table.insert(layers[y], earth)
                            end

                            -- Выводим в лог количество блоков в каждом слое (сверху вниз)
                            local sortedYs = {}
                            for y in pairs(layers) do
                                table.insert(sortedYs, y)
                            end
                            table.sort(sortedYs, function(a, b) return a > b end)

                            print("=== СЛОИ EARTH ===")
                            for _, y in ipairs(sortedYs) do
                                print(string.format("Слой Y=%.1f: %d блоков", y, #layers[y]))
                            end
                            print("==================")

                            -- Находим первый доступный слой (игнорируя заблокированные)
                            local currentLayerY = nil
                            local candidates = {}
                            
                            for _, y in ipairs(sortedYs) do
                                local layerBlocks = layers[y]
                                -- Проверяем, есть ли в этом слое незаблокированные блоки
                                local hasUnblocked = false
                                for _, earth in ipairs(layerBlocks) do
                                    if not blockedEarths[earth] then
                                        hasUnblocked = true
                                        break
                                    end
                                end
                                
                                if hasUnblocked then
                                    currentLayerY = y
                                    for _, earth in ipairs(layerBlocks) do
                                        if not blockedEarths[earth] then
                                            table.insert(candidates, earth)
                                        end
                                    end
                                    break
                                end
                            end

                            if #candidates > 0 then
                                -- Вычисляем центр поля
                                local sumX, sumZ = 0, 0
                                for _, earth in ipairs(candidates) do
                                    sumX = sumX + earth.Position.X
                                    sumZ = sumZ + earth.Position.Z
                                end
                                local centerX = sumX / #candidates
                                local centerZ = sumZ / #candidates
                                local centerPos = Vector3.new(centerX, currentLayerY, centerZ)

                                -- Находим ближайший блок к центру
                                local closestEarth = nil
                                local minDist = math.huge
                                for _, earth in ipairs(candidates) do
                                    local dist = (earth.Position - centerPos).Magnitude
                                    if dist < minDist then
                                        minDist = dist
                                        closestEarth = earth
                                    end
                                end

                                if closestEarth then
                                    local targetPos = closestEarth.Position
                                    local teleportPos = targetPos + Vector3.new(0, 3, 0)
                                    
                                    hrp.CFrame = CFrame.new(teleportPos, targetPos)
                                    
                                    local lookDir = (targetPos - teleportPos).Unit
                                    local fireLookVector = Vector3.new(lookDir.X, -0.72, lookDir.Z)

                                    event:FireServer(2, closestEarth, targetPos, fireLookVector)
                                    
                                    local timeout = 0
                                    while autoBuildActive and closestEarth.Parent and timeout < 2 do
                                        task.wait(0.1)
                                        timeout += 0.1
                                    end
                                    
                                    if closestEarth.Parent then
                                        blockedEarths[closestEarth] = true
                                        task.wait(0.1)
                                    else
                                        task.wait(0.1)
                                    end
                                end
                            else
                                -- Все блоки на верхнем слое заблокированы, опускаемся ниже
                                local highestBlockedY = -math.huge
                                for earth in pairs(blockedEarths) do
                                    if earth and earth.Parent then
                                        highestBlockedY = math.max(highestBlockedY, earth.Position.Y)
                                    end
                                end
                                
                                if highestBlockedY > -math.huge then
                                    local newBlocked = {}
                                    for earth in pairs(blockedEarths) do
                                        if earth and earth.Parent and earth.Position.Y >= highestBlockedY - 0.5 then
                                            newBlocked[earth] = true
                                        end
                                    end
                                    blockedEarths = newBlocked
                                end
                                
                                task.wait(0.5)
                            end
                        else
                            task.wait(0.5)
                        end
                    else
                        task.wait(0.5)
                    end
                end
            end
        end)
    else
        if autoBuildThread then
            task.cancel(autoBuildThread)
            autoBuildThread = nil
        end
    end
end
-- ==========================================================
-- TABS DATA
-- ==========================================================
local TABS = {
    {
        Name = "Main",
        Buttons = {
            { Name = "Toggle Fly", Callback = function() toggleFly() end },
            { Name = "Toggle Speed Hack", Callback = function() toggleSpeedHack() end },
            { Name = "Toggle Noclip", Callback = function() toggleNoclip() end },
            { Name = "Toggle Auto Build", Callback = function() toggleAutoBuild() end },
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
main.Visible = true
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
