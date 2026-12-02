local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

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
local CLICK_OFFSET = Vector2.new(0, 15)

local TOSS_CONFIG = {
    TopRatio           = 0.04, -- насколько близко к 0.0 (верх Bar) должен быть Marker для броска
    AfterThrowCooldown = 0.35, -- пауза после клика ЛКМ перед следующим броском
    EnterModeTimeout   = 2.5,  -- ожидание появления TossMeter после клика по Toss
    ThrowClickPos      = nil,  -- если nil, кликнет по центру экрана (или укажи Vector2.new(x, y))
}

-- ==========================================================
-- HELPERS: парсинг чисел
-- ==========================================================
local SUFFIX = { k = 1e3, m = 1e6, b = 1e9, t = 1e12, q = 1e15, qa = 1e15, qi = 1e18 }

local function parseNumber(str)
    if not str then return nil end
    local s = tostring(str):gsub("[%$%s,]", ""):lower()
    local num, suffix = s:match("^([%d%.]+)([a-z]*)$")
    if not num then return nil end
    local n = tonumber(num)
    if not n then return nil end
    if suffix and suffix ~= "" then
        if SUFFIX[suffix] then
            n = n * SUFFIX[suffix]
        else
            return nil
        end
    end
    return n
end

local function parsePrice(str)
    return parseNumber(str)
end

-- ==========================================================
-- BALANCE & UPGRADE
-- ==========================================================
local function getBalance()
    local playerGui = LP:FindFirstChild("PlayerGui")
    local tossHud = playerGui and playerGui:FindFirstChild("TossHud")
    local idle = tossHud and tossHud:FindFirstChild("Idle")
    local stats = idle and idle:FindFirstChild("Stats")
    local cash = stats and stats:FindFirstChild("Cash")
    local number = cash and cash:FindFirstChild("Number")
    local value = number and number:FindFirstChild("Value")
    if value and value:IsA("TextLabel") then
        return parseNumber(value.Text), value.Text
    end
    return nil, nil
end

local function getUpgradeInfo()
    local fx = workspace:FindFirstChild("CurlFx")
    if not fx then return nil end

    for _, curl in ipairs(fx:GetChildren()) do
        local upgradeBtn = curl:FindFirstChild("UpgradeButton")
        if upgradeBtn then
            local priceAnchor = upgradeBtn:FindFirstChild("PriceAnchor")
            local price = priceAnchor and priceAnchor:FindFirstChild("Price")
            local holder = price and price:FindFirstChild("Holder")
            local priceLabel = holder and holder:FindFirstChild("Price")
            if priceLabel and priceLabel:IsA("TextLabel") then
                local priceNum = parsePrice(priceLabel.Text)
                local part = upgradeBtn:IsA("BasePart") and upgradeBtn
                    or (upgradeBtn:IsA("Model") and upgradeBtn.PrimaryPart)
                    or upgradeBtn:FindFirstChildWhichIsA("BasePart", true)
                return {
                    curl = curl,
                    upgradeButton = upgradeBtn,
                    part = part,
                    price = priceNum,
                    priceText = priceLabel.Text,
                }
            end
        end
    end
    return nil
end

-- ==========================================================
-- STATES
-- ==========================================================
local isFlying = false
local isNoclip = false
local flyConnection = nil
local noclipConnection = nil

local farmPowerActive = false
local farmPowerThread = nil
local farmPowerUpgrading = false
local farmPowerConnections = {}

local farmPetsActive = false
local farmPetsThread = nil

-- ==========================================================
-- SHARED INPUT & REMOTES HELPERS
-- ==========================================================
local function getActRemote()
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    return remotes and remotes:FindFirstChild("Act")
end

local function exitBench()
    local act = getActRemote()
    if act then
        pcall(function() act:FireServer("bench", false) end)
    end
end

local function vimClickAt(x, y)
    pcall(function()
        VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 0)
        task.wait(0.05)
        VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 0)
    end)
end

local function vimClickGui(button)
    if not button or not button.Parent then return end
    local pos = button.AbsolutePosition
    local size = button.AbsoluteSize
    local clickX = pos.X + size.X * 0.5 + CLICK_OFFSET.X
    local clickY = pos.Y + size.Y * 0.75 + CLICK_OFFSET.Y
    vimClickAt(clickX, clickY)
    task.wait(0.1)
end

local function clickScreenLMB()
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
    local pos = TOSS_CONFIG.ThrowClickPos or Vector2.new(vp.X * 0.5, vp.Y * 0.5)
    vimClickAt(pos.X, pos.Y)
end

-- ==========================================================
-- FARM POWER
-- ==========================================================
local startFarmPower
local runFarmPowerLoop

local function clearFarmPowerConnections()
    for _, conn in ipairs(farmPowerConnections) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(farmPowerConnections)
end

local function getMyPlot()
    local map = workspace:FindFirstChild("Map")
    if not map then return nil end
    local plots = map:FindFirstChild("Plots")
    if not plots then return nil end

    local fallback = nil
    for _, plot in ipairs(plots:GetChildren()) do
        local curl = plot:FindFirstChild("Curl")
        if curl and curl:FindFirstChild("Base") then
            if not fallback then fallback = plot end
            for _, attrName in ipairs({"Owner", "owner", "UserId", "Player", "PlayerName", "Occupant"}) do
                local v = plot:GetAttribute(attrName)
                if v ~= nil and (v == LP or v == LP.UserId or v == LP.Name) then
                    return plot
                end
            end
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
    farmPowerActive = false
    farmPowerUpgrading = false
    clearFarmPowerConnections()

    if farmPowerThread then
        pcall(function() task.cancel(farmPowerThread) end)
        farmPowerThread = nil
    end

    exitBench()
end

local function triggerUpgradeInteract(upgradeInfo)
    if not upgradeInfo or not upgradeInfo.upgradeButton then return end

    local prompt = upgradeInfo.upgradeButton:FindFirstChildWhichIsA("ProximityPrompt", true)
    if prompt and type(fireproximityprompt) == "function" then
        pcall(function()
            fireproximityprompt(prompt)
        end)
    end

    local holdTime = (prompt and prompt.HoldDuration and prompt.HoldDuration > 0)
        and (prompt.HoldDuration + 0.15)
        or 0.25

    pcall(function()
        VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.E, false, game)
        task.wait(holdTime)
        VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.E, false, game)
    end)
end

local function doUpgradeAndRestart(upgradeInfo)
    if farmPowerUpgrading then return end
    farmPowerUpgrading = true
    farmPowerActive = false
    clearFarmPowerConnections()

    if farmPowerThread then
        pcall(function() task.cancel(farmPowerThread) end)
        farmPowerThread = nil
    end

    exitBench()
    task.wait(0.15)

    local char = LP.Character
    if char and char:FindFirstChild("HumanoidRootPart") and upgradeInfo and upgradeInfo.part then
        char.HumanoidRootPart.CFrame = upgradeInfo.part.CFrame + Vector3.new(0, 3, 0)
    end

    task.wait(0.35)
    if not farmPowerUpgrading then return end

    triggerUpgradeInteract(upgradeInfo)

    task.wait(0.45)
    if not farmPowerUpgrading then return end

    farmPowerUpgrading = false
    if type(startFarmPower) == "function" then
        startFarmPower()
    else
        warn("[FarmPower] startFarmPower не определена!")
    end
end

runFarmPowerLoop = function()
    clearFarmPowerConnections()
    if farmPowerThread then
        pcall(function() task.cancel(farmPowerThread) end)
        farmPowerThread = nil
    end

    farmPowerActive = true
    farmPowerThread = task.spawn(function()
        local playerGui = LP:WaitForChild("PlayerGui")
        local lastClicked = nil
        local lastClickTime = 0
        local CLICK_COOLDOWN = 0.6
        local LAST_UPGRADE_CHECK = 0
        local UPGRADE_CHECK_EVERY = 1.0

        local function tryClick(button)
            if not farmPowerActive then return end
            if not button or button == lastClicked then return end
            if not button.Parent then return end
            if os.clock() - lastClickTime < CLICK_COOLDOWN then return end
            lastClicked = button
            lastClickTime = os.clock()
            task.wait(0.1)
            if not farmPowerActive then return end
            vimClickGui(button)
            print("[FarmPower] Клик по Lift.Button (VIM)")
        end

        local function checkChain()
            if not farmPowerActive then return end
            local curlHud = playerGui:FindFirstChild("CurlHud")
            if not curlHud then return end
            local lift = curlHud:FindFirstChild("Lift")
            if not lift then return end
            local button = lift:FindFirstChild("Button")
            if button then tryClick(button) end
        end

        checkChain()

        local guiConn = playerGui.ChildAdded:Connect(function(child)
            if not farmPowerActive then return end
            if child.Name == "CurlHud" then
                checkChain()
                local hudConn = child.ChildAdded:Connect(function(sub)
                    if not farmPowerActive then return end
                    if sub.Name == "Lift" then
                        local btn = sub:FindFirstChild("Button")
                        if btn then tryClick(btn) end
                        local liftConn = sub.ChildAdded:Connect(function(b)
                            if not farmPowerActive then return end
                            if b.Name == "Button" then tryClick(b) end
                        end)
                        table.insert(farmPowerConnections, liftConn)
                    end
                end)
                table.insert(farmPowerConnections, hudConn)
            end
        end)
        table.insert(farmPowerConnections, guiConn)

        while farmPowerActive do
            local curlHud = playerGui:FindFirstChild("CurlHud")
            local lift = curlHud and curlHud:FindFirstChild("Lift")
            local button = lift and lift:FindFirstChild("Button")
            if button then tryClick(button) end

            if os.clock() - LAST_UPGRADE_CHECK >= UPGRADE_CHECK_EVERY then
                LAST_UPGRADE_CHECK = os.clock()
                local balance, rawBal = getBalance()
                local info = getUpgradeInfo()
                local price = info and info.price
                local priceText = info and info.priceText

                print(string.format(
                    "[FarmPower Debug] bal=%s (%s) | price=%s (%s) | part=%s",
                    tostring(balance), tostring(rawBal),
                    tostring(price), tostring(priceText),
                    tostring(info and info.part ~= nil)
                ))

                if balance and price and balance >= price then
                    print(string.format(
                        "[FarmPower] Апгрейд: баланс %s >= цена %s (%s)",
                        tostring(balance), tostring(price), tostring(priceText)
                    ))
                    farmPowerActive = false
                    task.defer(function()
                        doUpgradeAndRestart(info)
                    end)
                    break
                end
            end

            task.wait(0.2)
        end
    end)
end

startFarmPower = function()
    local plot = getMyPlot()
    if not plot then warn("[FarmPower] Не найден плот с Curl.Base") return false end

    local curl = plot:FindFirstChild("Curl")
    local base = curl and curl:FindFirstChild("Base")
    if not base then warn("[FarmPower] У плота нет Curl.Base") return false end

    local char = LP.Character
    if not char or not char:FindFirstChild("HumanoidRootPart") then
        warn("[FarmPower] Нет персонажа")
        return false
    end

    char.HumanoidRootPart.CFrame = base.CFrame + Vector3.new(0, 3, 0)
    runFarmPowerLoop()
    return true
end

local function toggleFarmPower()
    if farmPowerActive or farmPowerUpgrading then
        stopFarmPower()
        print("[FarmPower] Остановлено")
    else
        if startFarmPower() then print("[FarmPower] Запущено") end
    end
end

-- ==========================================================
-- FARM PETS (TossHud.TossHolder.Toss + TossMeter.Meter.Bar.Marker)
-- ==========================================================
local function stopFarmPets()
    farmPetsActive = false
    if farmPetsThread then
        pcall(function() task.cancel(farmPetsThread) end)
        farmPetsThread = nil
    end
end

local function getTossButton()
    local pg = LP:FindFirstChild("PlayerGui")
    local tossHud = pg and pg:FindFirstChild("TossHud")
    local tossHolder = tossHud and tossHud:FindFirstChild("TossHolder")
    return tossHolder and tossHolder:FindFirstChild("Toss")
end

local function getMarkerAndBar()
    local pg = LP:FindFirstChild("PlayerGui")
    local tossMeter = pg and pg:FindFirstChild("TossMeter")
    local meter = tossMeter and tossMeter:FindFirstChild("Meter")
    local bar = meter and meter:FindFirstChild("Bar")
    local marker = bar and bar:FindFirstChild("Marker")
    return marker, bar, tossMeter
end

local function getMarkerTopRatio(marker, bar)
    if not marker or not marker:IsA("GuiObject") then return nil end
    if bar and bar:IsA("GuiObject") and bar.AbsoluteSize.Y > 0 then
        local barTop = bar.AbsolutePosition.Y
        local barHeight = bar.AbsoluteSize.Y
        local markerTop = marker.AbsolutePosition.Y
        return (markerTop - barTop) / barHeight
    end
    return marker.Position.Y.Scale
end

local function clickScreenLMB()
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
    local pos = TOSS_CONFIG.ThrowClickPos or Vector2.new(vp.X * 0.5, vp.Y * 0.5)
    pcall(function()
        VirtualInputManager:SendMouseButtonEvent(pos.X, pos.Y, 0, true, game, 0)
        task.wait(0.05)
        VirtualInputManager:SendMouseButtonEvent(pos.X, pos.Y, 0, false, game, 0)
    end)
end

local function ensureThrowModeActive()
    local marker, _, tossMeter = getMarkerAndBar()
    if marker and marker:IsA("GuiObject") and marker.Visible and (not tossMeter or not tossMeter:IsA("LayerCollector") or tossMeter.Enabled) then
        return true
    end

    local tossBtn = getTossButton()
    if tossBtn and tossBtn:IsA("GuiButton") and tossBtn.Visible then
        vimClickGui(tossBtn)
    end

    local startWait = os.clock()
    while farmPetsActive and (os.clock() - startWait) < TOSS_CONFIG.EnterModeTimeout do
        marker, _, tossMeter = getMarkerAndBar()
        if marker and marker:IsA("GuiObject") and marker.Visible and (not tossMeter or not tossMeter:IsA("LayerCollector") or tossMeter.Enabled) then
            return true
        end
        RunService.RenderStepped:Wait()
    end

    return marker ~= nil
end

local function startFarmPets()
    stopFarmPets()
    farmPetsActive = true

    farmPetsThread = task.spawn(function()
        while farmPetsActive do
            local ready = ensureThrowModeActive()
            if not farmPetsActive then break end

            if not ready then
                task.wait(0.25)
                continue
            end

            local firedThisCycle = false
            while farmPetsActive do
                local marker, bar, tossMeter = getMarkerAndBar()
                local meterOpen = marker and marker:IsA("GuiObject") and marker.Visible
                    and (not tossMeter or not tossMeter:IsA("LayerCollector") or tossMeter.Enabled)

                if not meterOpen then
                    break
                end

                local ratio = getMarkerTopRatio(marker, bar)
                if ratio and ratio <= TOSS_CONFIG.TopRatio then
                    clickScreenLMB()
                    firedThisCycle = true
                    break
                end

                RunService.RenderStepped:Wait()
            end

            if not farmPetsActive then break end

            if firedThisCycle then
                task.wait(TOSS_CONFIG.AfterThrowCooldown)
            else
                task.wait(0.1)
            end
        end
    end)

    return true
end

local function toggleFarmPets()
    if farmPetsActive then
        stopFarmPets()
        print("[FarmPets] Остановлено")
    else
        if startFarmPets() then
            print("[FarmPets] Запущено")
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
        local bv = Instance.new("BodyVelocity")
        bv.Name = "FlyVelocity"
        bv.MaxForce = Vector3.new(1e5, 1e5, 1e5)
        bv.Velocity = Vector3.zero
        bv.Parent = hrp
        local bg = Instance.new("BodyGyro")
        bg.Name = "FlyGyro"
        bg.MaxTorque = Vector3.new(1e5, 1e5, 1e5)
        bg.P = 1000
        bg.Parent = hrp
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
            bv.Velocity = moveDir * 50
            bg.CFrame = cam.CFrame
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
            local c = LP.Character
            if c then
                for _, part in ipairs(c:GetDescendants()) do
                    if part:IsA("BasePart") and part.CanCollide then part.CanCollide = false end
                end
            end
        end)
    else
        if noclipConnection then noclipConnection:Disconnect() noclipConnection = nil end
        local c = LP.Character
        if c then
            for _, part in ipairs(c:GetDescendants()) do
                if part:IsA("BasePart") then part.CanCollide = true end
            end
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
            { Name = "Farm Power", Callback = function() toggleFarmPower() end },
            { Name = "Farm Pets", Callback = function() toggleFarmPets() end },
        }
    },
    {
        Name = "Player",
        Buttons = {
            { Name = "Reset Character", Callback = function()
                local char = LP.Character
                if char and char:FindFirstChild("Humanoid") then char.Humanoid.Health = 0 end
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
    if farmPowerActive or farmPowerUpgrading then stopFarmPower() end
    if farmPetsActive then stopFarmPets() end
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

    local strokeInput = Instance.new("UIStroke")
    strokeInput.Color = CONFIG.LineColor
    strokeInput.Thickness = 1
    strokeInput.Parent = frame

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
        if tabPages[i] and not tabPages[i].Visible then
            TweenService:Create(tabBtn, TweenInfo.new(0.12), {TextColor3 = CONFIG.TextColor}):Play()
        end
    end)
    tabBtn.MouseLeave:Connect(function()
        if tabPages[i] and not tabPages[i].Visible then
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
                if num then char.Humanoid.WalkSpeed = num else warn("[Menu] Please enter a number!") end
            end
        end)
        createInput(page, "Jump Power (e.g. 100)", "50", function(text)
            local char = LP.Character
            if char and char:FindFirstChild("Humanoid") then
                local num = tonumber(text)
                if num then char.Humanoid.JumpPower = num else warn("[Menu] Please enter a number!") end
            end
        end)
        createButton(page, { Name = "Reset Speed (16)", Callback = function()
            local char = LP.Character
            if char and char:FindFirstChild("Humanoid") then char.Humanoid.WalkSpeed = 16 end
        end })
        createButton(page, { Name = "Reset Jump (50)", Callback = function()
            local char = LP.Character
            if char and char:FindFirstChild("Humanoid") then char.Humanoid.JumpPower = 50 end
        end })
    end

    tabPages[i] = page
end

if #TABS > 0 then showTab(1) end
