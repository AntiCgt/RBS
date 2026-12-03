local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LP = Players.LocalPlayer

-- ==========================================================
-- CONFIGURATION
-- ==========================================================
local CONFIG = {
    Title       = "Nail Farm 🔨",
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

local UPGRADES = {
    "Pack",
    "Hammer_Swing",
    "Hammer_Power",
    "Combo",
    "NailValue",
    "Luck",
    "TileBonus",
}

-- ==========================================================
-- STATES & SETTINGS
-- ==========================================================
local isFlying = false
local flyConnection = nil

local isAutoFarm = false
local isAutoUpgrade = false
local upgradeInterval = 3 -- Интервал отправки апгрейдов (сек)
local hitCounter = 0 -- Счетчик ударов (третий аргумент в Hit)
local farmDelay = 0.05 -- Задержка между отправкой пакетов (сек)
local tpOffset = Vector3.new(0, 3.5, 0) -- Смещение игрока относительно гвоздя при телепортации
local desiredSpeed = 16
local desiredJump = 50

-- ==========================================================
-- FUNCTIONS: MOVEMENT (FLY / SPEED / JUMP)
-- ==========================================================
local function toggleFly(state)
    if state ~= nil then
        isFlying = state
    else
        isFlying = not isFlying
    end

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

-- Постоянное поддержание скорости и прыжка (защита от сброса игрой)
RunService.Heartbeat:Connect(function()
    local char = LP.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if hum then
        if desiredSpeed ~= 16 then hum.WalkSpeed = desiredSpeed end
        if desiredJump ~= 50 then
            hum.UseJumpPower = true
            hum.JumpPower = desiredJump
        end
    end
end)

-- ==========================================================
-- FUNCTIONS: AUTO UPGRADE
-- ==========================================================
local function startAutoUpgradeLoop()
    task.spawn(function()
        local remotesFolder = ReplicatedStorage:WaitForChild("MN_Shared"):WaitForChild("Remotes")
        local buyUpgradeRemote = remotesFolder:WaitForChild("BuyUpgrade")

        while isAutoUpgrade do
            for _, upgradeName in ipairs(UPGRADES) do
                if not isAutoUpgrade then break end
                pcall(function()
                    buyUpgradeRemote:FireServer(upgradeName)
                end)
                task.wait(0.05)
            end

            local elapsed = 0
            while isAutoUpgrade and elapsed < upgradeInterval do
                task.wait(0.1)
                elapsed += 0.1
            end
        end
    end)
end

-- ==========================================================
-- FUNCTIONS: AUTO FARM & AUTO SELL
-- ==========================================================
local function isIgnored60000(pos)
    if not pos then return true end
    -- Игнорируем любые координаты в районе 60000 по X или Z
    if math.abs(pos.X - 60000) < 500 or math.abs(pos.Z - 60000) < 500 then
        return true
    end
    return false
end

local function teleportToPos(pos)
    local char = LP.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp or not pos or isIgnored60000(pos) then return false end

    local targetPos = pos + tpOffset
    hrp.AssemblyLinearVelocity = Vector3.zero
    hrp.AssemblyAngularVelocity = Vector3.zero
    hrp.CFrame = CFrame.lookAt(targetPos, Vector3.new(pos.X, targetPos.Y, pos.Z))
    return true
end

local function getPackStatus()
    local pg = LP:FindFirstChild("PlayerGui")
    local hud = pg and pg:FindFirstChild("MN_HUD")
    local pack = hud and hud:FindFirstChild("Pack")
    local label = pack and pack:FindFirstChild("PackLabel")
    
    if label and label:IsA("TextLabel") then
        local curStr, maxStr = label.Text:match("(%d+)%s*/%s*(%d+)")
        if curStr and maxStr then
            return tonumber(curStr), tonumber(maxStr)
        end
    end
    return nil, nil
end

local function handleSellAndReturn()
    local char = LP.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end

    local savedCFrame = hrp.CFrame

    local map = workspace:FindFirstChild("Map")
    local base = map and map:FindFirstChild("Base")
    local sell = base and base:FindFirstChild("Sell")
    local ring = sell and sell:FindFirstChild("CashierRing")

    if not ring then
        warn("[AutoFarm] CashierRing не найден по пути Workspace.Map.Base.Sell.CashierRing")
        return
    end

    local targetCFrame = ring:IsA("BasePart") and ring.CFrame or ring:GetPivot()

    local timeout = 0
    while isAutoFarm and timeout < 150 do
        local cur, _ = getPackStatus()
        if cur == 0 then
            break
        end
        
        if LP.Character and LP.Character:FindFirstChild("HumanoidRootPart") then
            LP.Character.HumanoidRootPart.CFrame = targetCFrame + Vector3.new(0, 3, 0)
        end
        
        task.wait(0.1)
        timeout += 1
    end

    task.wait(0.2)
    if LP.Character and LP.Character:FindFirstChild("HumanoidRootPart") then
        LP.Character.HumanoidRootPart.CFrame = savedCFrame
    end
    task.wait(0.3)
end

-- Проверка, что координата (только X или Z) оканчивается на .5
local function isHalfCoordinate(num)
    if type(num) ~= "number" then return false end
    return math.abs((num * 2) - math.round(num * 2)) < 1e-4
end

-- Проверка позиции: X и Z с окончанием на .5 и не рядом с 60000
local function isValidPos(p)
    if not p then return false end
    if isIgnored60000(p) then return false end
    return isHalfCoordinate(p.X) and isHalfCoordinate(p.Z)
end

-- Возвращает валидную позицию объекта, где X и Z оканчиваются на .5 (Y не проверяется)
local function getValidNailPosition(obj)
    if obj:IsA("BasePart") then
        local p = obj.Position
        if isValidPos(p) then
            return p
        end
        return nil
    elseif obj:IsA("Model") then
        if obj.PrimaryPart then
            local p = obj.PrimaryPart.Position
            if isValidPos(p) then
                return p
            end
        end
        for _, desc in ipairs(obj:GetDescendants()) do
            if desc:IsA("BasePart") then
                local p = desc.Position
                if isValidPos(p) then
                    return p
                end
            end
        end
    end
    return nil
end

-- Получаем список только настоящих гвоздей в L0
local function getNailsInL0()
    local nails = {}
    local field = workspace:FindFirstChild("Field")
    local l0 = field and field:FindFirstChild("L0")
    if l0 then
        for _, child in ipairs(l0:GetChildren()) do
            if child.Name == "MN_Nail" and getValidNailPosition(child) ~= nil then
                table.insert(nails, child)
            end
        end
    end
    return nails
end

-- Ищем ближайший валидный объект (с .5 по X и Z, не 60000) в L1 или L2 для прогрузки чанка/LOD
local function teleportToLODObject()
    local char = LP.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local field = workspace:FindFirstChild("Field")
    if not hrp or not field then return false end

    local bestPos = nil
    local shortestDist = math.huge
    local myPos = hrp.Position

    for _, folderName in ipairs({"L1", "L2"}) do
        local folder = field:FindFirstChild(folderName)
        if folder then
            for _, obj in ipairs(folder:GetChildren()) do
                local pos = getValidNailPosition(obj)
                if pos then
                    local dist = (pos - myPos).Magnitude
                    if dist < shortestDist then
                        shortestDist = dist
                        bestPos = pos
                    end
                end
            end
        end
        if bestPos then break end
    end

    if bestPos then
        return teleportToPos(bestPos)
    end
    return false
end

local function startAutoFarmLoop()
    task.spawn(function()
        local hitRemote = ReplicatedStorage:WaitForChild("MN_Shared"):WaitForChild("Remotes"):WaitForChild("Hit")

        while isAutoFarm do
            local curPack, maxPack = getPackStatus()
            if curPack and maxPack and maxPack > 0 and curPack >= maxPack then
                handleSellAndReturn()
                continue
            end

            local nails = getNailsInL0()

            if #nails > 0 then
                local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
                if hrp then
                    local pPos = hrp.Position
                    table.sort(nails, function(a, b)
                        local posA = getValidNailPosition(a) or Vector3.zero
                        local posB = getValidNailPosition(b) or Vector3.zero
                        return (posA - pPos).Magnitude < (posB - pPos).Magnitude
                    end)
                end

                for _, nail in ipairs(nails) do
                    if not isAutoFarm then break end

                    local c, m = getPackStatus()
                    if c and m and m > 0 and c >= m then
                        break
                    end

                    if nail and nail.Parent then
                        local pos = getValidNailPosition(nail)
                        if pos and not isIgnored60000(pos) then
                            if teleportToPos(pos) then
                                RunService.Heartbeat:Wait()

                                if nail and nail.Parent and isAutoFarm then
                                    hitCounter += 1
                                    hitRemote:FireServer(pos.X, pos.Z, hitCounter)
                                end

                                task.wait(farmDelay)
                            end
                        end
                    end
                end
            else
                local teleported = teleportToLODObject()
                if teleported then
                    task.wait(0.4)
                else
                    task.wait(0.5)
                end
            end
            
            task.wait()
        end
    end)
end

-- ==========================================================
-- GUI CREATION (STYLE FROM ITW.LUA, NO KEY SYSTEM)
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
floatBtn.Text = "🔨"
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
    isAutoFarm = false
    isAutoUpgrade = false
    if isFlying then toggleFly(false) end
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

local function createButton(parent, name, callback)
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
    lbl.Text = name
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
        local ok, err = pcall(callback or function() end)
        if not ok then warn("[Menu] Callback error: " .. tostring(err)) end
    end)
    return btn
end

local function createToggle(parent, name, defaultState, callback)
    local state = defaultState or false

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
    lbl.Size = UDim2.new(1, -56, 1, 0)
    lbl.Position = UDim2.new(0, 10, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = name
    lbl.TextColor3 = CONFIG.TextColor
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 13
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = btn

    local pill = Instance.new("Frame")
    pill.Size = UDim2.fromOffset(36, 18)
    pill.Position = UDim2.new(1, -46, 0.5, -9)
    pill.BackgroundColor3 = state and CONFIG.AccentColor or Color3.fromRGB(45, 45, 45)
    pill.BorderSizePixel = 0
    pill.Parent = btn
    Instance.new("UICorner", pill).CornerRadius = UDim.new(1, 0)

    local dot = Instance.new("Frame")
    dot.Size = UDim2.fromOffset(14, 14)
    dot.Position = state and UDim2.new(1, -16, 0.5, -7) or UDim2.new(0, 2, 0.5, -7)
    dot.BackgroundColor3 = Color3.fromRGB(240, 240, 240)
    dot.BorderSizePixel = 0
    dot.Parent = pill
    Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

    local function updateVisuals()
        TweenService:Create(pill, TweenInfo.new(0.15), {
            BackgroundColor3 = state and CONFIG.AccentColor or Color3.fromRGB(45, 45, 45)
        }):Play()
        TweenService:Create(dot, TweenInfo.new(0.15), {
            Position = state and UDim2.new(1, -16, 0.5, -7) or UDim2.new(0, 2, 0.5, -7)
        }):Play()
    end

    btn.MouseEnter:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.12), {BackgroundColor3 = Color3.fromRGB(32, 32, 32)}):Play()
        TweenService:Create(strokeBtn, TweenInfo.new(0.12), {Color = CONFIG.AccentColor}):Play()
    end)
    btn.MouseLeave:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.12), {BackgroundColor3 = CONFIG.PanelColor}):Play()
        TweenService:Create(strokeBtn, TweenInfo.new(0.12), {Color = CONFIG.LineColor}):Play()
    end)

    btn.MouseButton1Click:Connect(function()
        state = not state
        updateVisuals()
        local ok, err = pcall(callback, state)
        if not ok then warn("[Menu] Toggle error: " .. tostring(err)) end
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
    
    local strokeIn = Instance.new("UIStroke")
    strokeIn.Color = CONFIG.LineColor
    strokeIn.Thickness = 1
    strokeIn.Parent = frame

    local textBox = Instance.new("TextBox")
    textBox.Size = UDim2.new(1, -14, 1, 0)
    textBox.Position = UDim2.new(0, 10, 0, 0)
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

local tabButtons = {}
local tabPages = {}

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

local function addTab(name)
    local index = #tabButtons + 1

    local tabBtn = Instance.new("TextButton")
    tabBtn.Size = UDim2.new(1, -12, 0, 36)
    tabBtn.Position = UDim2.new(0, 6, 0, 6 + (index - 1) * 42)
    tabBtn.BackgroundColor3 = CONFIG.SideColor
    tabBtn.Text = name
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
        if not tabPages[index].Visible then
            TweenService:Create(tabBtn, TweenInfo.new(0.12), {TextColor3 = CONFIG.TextColor}):Play()
        end
    end)
    tabBtn.MouseLeave:Connect(function()
        if not tabPages[index].Visible then
            TweenService:Create(tabBtn, TweenInfo.new(0.12), {TextColor3 = CONFIG.DimText}):Play()
        end
    end)
    tabBtn.MouseButton1Click:Connect(function() showTab(index) end)

    tabButtons[index] = tabBtn

    local page = Instance.new("Frame")
    page.Name = "Page_" .. name
    page.Size = UDim2.new(1, 0, 1, 0)
    page.BackgroundTransparency = 1
    page.Visible = false
    page.Parent = content

    local pageLayout = Instance.new("UIListLayout")
    pageLayout.Padding = UDim.new(0, 8)
    pageLayout.SortOrder = Enum.SortOrder.LayoutOrder
    pageLayout.Parent = page

    tabPages[index] = page
    return page
end

-- Вкладка 1: Auto Farm
local farmPage = addTab("Auto Farm")

createToggle(farmPage, "Auto Farm Nails", false, function(state)
    isAutoFarm = state
    if isAutoFarm then
        startAutoFarmLoop()
    end
end)

createToggle(farmPage, "Auto Upgrade", false, function(state)
    isAutoUpgrade = state
    if isAutoUpgrade then
        startAutoUpgradeLoop()
    end
end)

createInput(farmPage, "Upgrade Interval (e.g. 3)", "3", function(text)
    local num = tonumber(text)
    if num and num >= 0.2 then
        upgradeInterval = num
    end
end)

createInput(farmPage, "Hit Delay (e.g. 0.05)", "0.05", function(text)
    local num = tonumber(text)
    if num and num >= 0 then
        farmDelay = num
    end
end)

createButton(farmPage, "Sell Now (CashierRing)", function()
    task.spawn(handleSellAndReturn)
end)

-- Вкладка 2: Player
local playerPage = addTab("Player")

createToggle(playerPage, "Fly (WASD + Space/Shift)", false, function(state)
    toggleFly(state)
end)

createInput(playerPage, "Speed Boost (default 16)", "16", function(text)
    local num = tonumber(text)
    if num then
        desiredSpeed = num
        local char = LP.Character
        if char and char:FindFirstChild("Humanoid") then
            char.Humanoid.WalkSpeed = num
        end
    end
end)

createInput(playerPage, "Jump Boost (default 50)", "50", function(text)
    local num = tonumber(text)
    if num then
        desiredJump = num
        local char = LP.Character
        if char and char:FindFirstChild("Humanoid") then
            char.Humanoid.UseJumpPower = true
            char.Humanoid.JumpPower = num
        end
    end
end)

createButton(playerPage, "Reset Speed & Jump", function()
    desiredSpeed = 16
    desiredJump = 50
    local char = LP.Character
    if char and char:FindFirstChild("Humanoid") then
        char.Humanoid.WalkSpeed = 16
        char.Humanoid.JumpPower = 50
    end
end)

showTab(1)
