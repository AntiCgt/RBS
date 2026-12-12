local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local VirtualInputManager = game:GetService("VirtualInputManager")

local LP = Players.LocalPlayer

-- ==========================================================
-- CONFIGURATION
-- ==========================================================
local CONFIG = {
    Title       = "running monkeys🐵",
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

-- ESP CONFIG
local MONSTER_ESP_COLOR = Color3.fromRGB(255, 60, 60)
local ESP_FILL_TRANSPARENCY = 0.7
local ESP_OUTLINE_TRANSPARENCY = 0

-- KILL CONFIG
local FOLLOW_OFFSET = CFrame.new(0, 0, 1.8)
local FOLLOW_TIMEOUT = 8
local GRAB_ATTEMPT_INTERVAL = 0.08
local LMB_SPAM_DURATION = 5
local LMB_SPAM_INTERVAL = 0.05
local LMB_BOTTOM_LEFT_MARGIN = 24

-- ==========================================================
-- STATES
-- ==========================================================
local isFlying = false
local flyConnection = nil
local espEnabled = false
local espHighlights = {}   -- [Player] = Highlight
local espLoopThread = nil
local espConnections = {}
local isKilling = false
local isSpammingLMB = false

-- ==========================================================
-- FLY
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

-- ==========================================================
-- ESP: подсветка только монстра (атрибут role == "evil")
-- ==========================================================
local function removeESP(player)
    if espHighlights[player] then
        espHighlights[player]:Destroy()
        espHighlights[player] = nil
    end
end

local function clearAllESP()
    for player in pairs(espHighlights) do
        removeESP(player)
    end
end

local function getTargetESPColorForPlayer(player)
    local targetRole = player:GetAttribute("role")
    if targetRole == "evil" then
        return MONSTER_ESP_COLOR
    end
    return nil
end

local function createOrUpdateESP(player, color)
    if player == LP then return end
    local char = player.Character
    if not char then
        removeESP(player)
        return
    end

    local hl = espHighlights[player]
    if not hl or not hl.Parent or hl.Adornee ~= char then
        removeESP(player)
        hl = Instance.new("Highlight")
        hl.Name = "MonsterESP"
        hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        hl.Adornee = char
        hl.Parent = char
        espHighlights[player] = hl
    end

    hl.FillColor = color
    hl.FillTransparency = ESP_FILL_TRANSPARENCY
    hl.OutlineColor = color
    hl.OutlineTransparency = ESP_OUTLINE_TRANSPARENCY
end

local function refreshESP()
    if not espEnabled then
        clearAllESP()
        return
    end

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LP then
            local color = getTargetESPColorForPlayer(player)
            if color then
                createOrUpdateESP(player, color)
            else
                removeESP(player)
            end
        end
    end
end

local function hookPlayerESP(player)
    if player == LP or espConnections[player] then return end
    local conns = {}
    table.insert(conns, player:GetAttributeChangedSignal("role"):Connect(refreshESP))
    table.insert(conns, player.CharacterAdded:Connect(function()
        task.wait(0.2)
        refreshESP()
    end))
    table.insert(conns, player.CharacterRemoving:Connect(function()
        removeESP(player)
    end))
    espConnections[player] = conns
end

local function unhookPlayerESP(player)
    local conns = espConnections[player]
    if conns then
        for _, c in ipairs(conns) do
            c:Disconnect()
        end
        espConnections[player] = nil
    end
    removeESP(player)
end

local function setESPEnabled(state)
    espEnabled = state
    if espEnabled then
        for _, p in ipairs(Players:GetPlayers()) do
            hookPlayerESP(p)
        end
        refreshESP()

        if espLoopThread then task.cancel(espLoopThread) end
        espLoopThread = task.spawn(function()
            while espEnabled do
                refreshESP()
                task.wait(0.5)
            end
        end)
    else
        if espLoopThread then
            task.cancel(espLoopThread)
            espLoopThread = nil
        end
        clearAllESP()
    end
end

local function toggleESP()
    setESPEnabled(not espEnabled)
    print("[ESP] Monster ESP Enabled:", tostring(espEnabled))
end

Players.PlayerAdded:Connect(function(p)
    if espEnabled then
        hookPlayerESP(p)
        refreshESP()
    end
end)

Players.PlayerRemoving:Connect(function(p)
    unhookPlayerESP(p)
end)

-- ==========================================================
-- KILL: плотное преследование до нажатия C + 5s спам ЛКМ в левом нижнем углу
-- ==========================================================
local function pressKeyC()
    local ok = false
    pcall(function()
        VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.C, false, game)
        task.wait(0.03)
        VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.C, false, game)
        ok = true
    end)
    return ok
end

local function fireGrabRemote(lookVector)
    local rs = game:GetService("ReplicatedStorage")
    local killRemote = rs:FindFirstChild("Remotes") and rs.Remotes:FindFirstChild("Kill")
    if killRemote then
        pcall(function()
            killRemote:FireServer({
                Kind = "Grab",
                Press = true,
                Dir = lookVector
            })
        end)
        return true
    end
    return false
end

local function getBottomLeftClickPos()
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(800, 600)
    local x = math.clamp(LMB_BOTTOM_LEFT_MARGIN, 1, math.max(1, vp.X - 1))
    local y = math.clamp(vp.Y - LMB_BOTTOM_LEFT_MARGIN, 1, math.max(1, vp.Y - 1))
    return x, y
end

local function clickLMBOnce()
    local x, y = getBottomLeftClickPos()

    pcall(function()
        if VirtualInputManager.SendMouseMoveEvent then
            VirtualInputManager:SendMouseMoveEvent(x, y, game)
        end
        VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
        VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
    end)

    if type(mouse1click) == "function" then
        pcall(mouse1click)
    end
end

local function spamLMBForDuration(duration)
    while isSpammingLMB do
        RunService.Heartbeat:Wait()
    end
    isSpammingLMB = true
    local endTime = os.clock() + duration
    local lastClick = 0
    while os.clock() < endTime do
        local now = os.clock()
        if now - lastClick >= LMB_SPAM_INTERVAL then
            lastClick = now
            clickLMBOnce()
        end
        RunService.Heartbeat:Wait()
    end
    isSpammingLMB = false
end

local function isValidSurvivorTarget(player)
    if not player or player == LP or not player.Parent then
        return false
    end
    if player:GetAttribute("role") ~= "survivor" then
        return false
    end
    local char = player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then
        return false
    end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum and hum.Health <= 0 then
        return false
    end
    return true
end

local function findNearestSurvivorPlayer(fromPos, excludeSet)
    local closestPlayer, shortestDistance = nil, math.huge
    for _, player in ipairs(Players:GetPlayers()) do
        if isValidSurvivorTarget(player) and (not excludeSet or not excludeSet[player]) then
            local d = (player.Character.HumanoidRootPart.Position - fromPos).Magnitude
            if d < shortestDistance then
                shortestDistance = d
                closestPlayer = player
            end
        end
    end
    return closestPlayer
end

local function executeSingleTargetKill(preferredTarget, allowRetarget)
    local char = LP.Character
    if not char or not char:FindFirstChild("HumanoidRootPart") then return false end

    if LP:GetAttribute("role") ~= "evil" then
        warn("[Kill] You must have role='evil'. Current: " .. tostring(LP:GetAttribute("role")))
        return false
    end

    local currentTarget = preferredTarget
    if not isValidSurvivorTarget(currentTarget) then
        if allowRetarget then
            currentTarget = findNearestSurvivorPlayer(char.HumanoidRootPart.Position)
        else
            return false
        end
    end

    if not isValidSurvivorTarget(currentTarget) then
        return false
    end

    local grabbed = false
    local lastLookVector = Vector3.zero
    local startTime = os.clock()
    local lastAttemptTime = 0

    local function stickToTarget()
        if grabbed or (os.clock() - startTime) >= FOLLOW_TIMEOUT then
            return
        end
        if LP:GetAttribute("role") ~= "evil" then
            return
        end

        local myChar = LP.Character
        local myHRP = myChar and myChar:FindFirstChild("HumanoidRootPart")
        if not myHRP then return end

        if not isValidSurvivorTarget(currentTarget) then
            if allowRetarget then
                currentTarget = findNearestSurvivorPlayer(myHRP.Position)
            else
                return
            end
        end

        local targetHRP = currentTarget and currentTarget.Character and currentTarget.Character:FindFirstChild("HumanoidRootPart")
        if not targetHRP then return end

        local desiredPos = (targetHRP.CFrame * FOLLOW_OFFSET).Position
        local targetPos = targetHRP.Position
        local lookAt = CFrame.new(desiredPos, targetPos)

        myHRP.AssemblyLinearVelocity = Vector3.zero
        myHRP.AssemblyAngularVelocity = Vector3.zero
        myHRP.CFrame = lookAt

        local cam = workspace.CurrentCamera
        if cam then
            cam.CFrame = lookAt
        end

        local delta = targetPos - desiredPos
        if delta.Magnitude > 0.001 then
            lastLookVector = delta.Unit
        end
    end

    local renderConn = RunService.RenderStepped:Connect(stickToTarget)
    local heartbeatConn = RunService.Heartbeat:Connect(function()
        stickToTarget()
        if grabbed or (os.clock() - startTime) >= FOLLOW_TIMEOUT then
            return
        end
        if LP:GetAttribute("role") ~= "evil" then
            return
        end
        if not allowRetarget and not isValidSurvivorTarget(currentTarget) then
            return
        end
        if (os.clock() - lastAttemptTime) >= GRAB_ATTEMPT_INTERVAL then
            lastAttemptTime = os.clock()
            local cPressed = pressKeyC()
            fireGrabRemote(lastLookVector)
            if cPressed then
                grabbed = true
                print("[Kill] Pressed C and grabbed " .. tostring(currentTarget and currentTarget.Name))
            end
        end
    end)

    while not grabbed and (os.clock() - startTime) < FOLLOW_TIMEOUT do
        if LP:GetAttribute("role") ~= "evil" then
            break
        end
        if not allowRetarget and not isValidSurvivorTarget(currentTarget) then
            break
        end
        task.wait(0.03)
    end

    if renderConn then renderConn:Disconnect() end
    if heartbeatConn then heartbeatConn:Disconnect() end

    if grabbed then
        spamLMBForDuration(LMB_SPAM_DURATION)
        return true
    end

    return false
end

local function killNearestPlayer()
    if isKilling then return end

    local char = LP.Character
    if not char or not char:FindFirstChild("HumanoidRootPart") then return end

    if LP:GetAttribute("role") ~= "evil" then
        warn("[Kill] You must have role='evil'. Current: " .. tostring(LP:GetAttribute("role")))
        return
    end

    local target = findNearestSurvivorPlayer(char.HumanoidRootPart.Position)
    if not target then
        warn("[Kill] No survivors found.")
        return
    end

    isKilling = true
    task.spawn(function()
        local ok = executeSingleTargetKill(target, true)
        if not ok then
            warn("[Kill] Timed out or failed before C was pressed.")
        end
        isKilling = false
    end)
end

local function killAllPlayersOnce()
    if isKilling then return end

    local char = LP.Character
    if not char or not char:FindFirstChild("HumanoidRootPart") then return end

    if LP:GetAttribute("role") ~= "evil" then
        warn("[KillAll] You must have role='evil'. Current: " .. tostring(LP:GetAttribute("role")))
        return
    end

    local targets = {}
    for _, player in ipairs(Players:GetPlayers()) do
        if isValidSurvivorTarget(player) then
            table.insert(targets, player)
        end
    end

    if #targets == 0 then
        warn("[KillAll] No survivors found.")
        return
    end

    isKilling = true
    print("[KillAll] Attacking " .. tostring(#targets) .. " survivors once...")

    task.spawn(function()
        for _, target in ipairs(targets) do
            if not isKilling then break end
            if LP:GetAttribute("role") ~= "evil" then
                warn("[KillAll] Role is no longer evil.")
                break
            end
            if isValidSurvivorTarget(target) then
                executeSingleTargetKill(target, false)
            end
        end

        isKilling = false
        print("[KillAll] Done.")
    end)
end

-- ==========================================================
-- TABS DATA
-- ==========================================================
local TABS = {
    {
        Name = "Main",
        Buttons = {
            { Name = "Kill Nearest Survivor", Callback = function() killNearestPlayer() end },
            { Name = "Kill All Survivors", Callback = function() killAllPlayersOnce() end },
            { Name = "Toggle Monster ESP", Callback = function() toggleESP() end },
            { Name = "Show My Role", Callback = function()
                print("[Role] Your role is: " .. tostring(LP:GetAttribute("role")))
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
        }
    },
}

-- ==========================================================
-- GUI CREATION (безопасная инициализация без падения на gethui)
-- ==========================================================
local parentGui = CoreGui
if type(gethui) == "function" then
    local ok, res = pcall(gethui)
    if ok and res then
        parentGui = res
    end
end

if not pcall(function() local f = Instance.new("Folder"); f.Parent = parentGui; f:Destroy() end) then
    parentGui = LP:WaitForChild("PlayerGui")
end

local OLD = parentGui:FindFirstChild("LaconicMenu") or CoreGui:FindFirstChild("LaconicMenu") or LP.PlayerGui:FindFirstChild("LaconicMenu")
if OLD then OLD:Destroy() end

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
title.Size = UDim2.new(1, -116, 1, 0)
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
floatBtn.Text = "🐵"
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
    isKilling = false
    isSpammingLMB = false
    setESPEnabled(false)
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
