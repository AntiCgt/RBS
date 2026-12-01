local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local VirtualInputManager = game:GetService("VirtualInputManager")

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

-- KEY SYSTEM CONFIG
local KEY_CONFIG = {
    WorkInkLink = "https://work.ink/3cSH/inthisworld",
    SaveFile = "InThisWorld_Key.txt"
}

-- ESP CONFIG
local RED_ESP_COLOR = Color3.fromRGB(255, 60, 60)
local BLUE_ESP_COLOR = Color3.fromRGB(0, 170, 255)
local ESP_FILL_TRANSPARENCY = 0.7
local ESP_OUTLINE_TRANSPARENCY = 0

-- ==========================================================
-- STATES
-- ==========================================================
local isFlying = false
local flyConnection = nil
local espEnabled = false
local espHighlights = {}   -- [Player] = Highlight
local espLoopThread = nil
local espConnections = {}
local isSpammingLMB = false

-- ==========================================================
-- FUNCTIONS
-- ==========================================================

local function verifyWorkInkKey(token)
    token = token:gsub("^%s+", ""):gsub("%s+$", "")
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
                ["Accept"] = "application/json"
            }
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
                ["Accept"] = "application/json"
            }
        })
    end)

    return true
end

-- ==========================================================
-- FLY (оставлен)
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
-- ESP: кнопка переключения + подсветка по статусам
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
    local myStatus = LP:GetAttribute("Status")
    local targetStatus = player:GetAttribute("Status")

    if myStatus == "Alive" and targetStatus == "Monster" then
        return RED_ESP_COLOR
    elseif myStatus == "Monster" and targetStatus == "Alive" then
        return BLUE_ESP_COLOR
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
        hl.Name = "RoleESP"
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
    table.insert(conns, player:GetAttributeChangedSignal("Status"):Connect(refreshESP))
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
        hookPlayerESP(LP)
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
    print("[ESP] Enabled:", tostring(espEnabled))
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
-- KILL: телепорт к ближайшему Alive + поворот камеры + эмуляция "C" + 5s LMB
-- ==========================================================
local function pressKeyC()
    pcall(function()
        VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.C, false, game)
        task.wait(0.05)
        VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.C, false, game)
    end)
end

local function clickLMBOnce()
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(800, 600)
    local x, y = vp.X * 0.5, vp.Y * 0.5

    pcall(function()
        VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
        task.wait(0.04)
        VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
    end)
end

local function spamLMBForDuration(duration)
    if isSpammingLMB then return end
    isSpammingLMB = true
    task.spawn(function()
        local endTime = os.clock() + duration
        while os.clock() < endTime do
            clickLMBOnce()
            task.wait(0.08)
        end
        isSpammingLMB = false
    end)
end

local function killNearestPlayer()
    local char = LP.Character
    if not char or not char:FindFirstChild("HumanoidRootPart") then return end

    -- Проверка: локальный игрок должен быть Monster
    if LP:GetAttribute("Status") ~= "Monster" then
        warn("[Kill] You must have Status='Monster'. Current: " .. tostring(LP:GetAttribute("Status")))
        return
    end

    local myHRP = char.HumanoidRootPart
    local myPos = myHRP.Position
    local cam = workspace.CurrentCamera

    -- Ищем ближайшего Alive
    local closestPlayer, shortestDistance = nil, math.huge
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LP
            and player.Character
            and player.Character:FindFirstChild("HumanoidRootPart")
            and player:GetAttribute("Status") == "Alive"
        then
            local d = (player.Character.HumanoidRootPart.Position - myPos).Magnitude
            if d < shortestDistance then
                shortestDistance = d
                closestPlayer = player
            end
        end
    end

    if not closestPlayer then
        warn("[Kill] No alive players found.")
        return
    end

    local targetHRP = closestPlayer.Character.HumanoidRootPart

    -- 1) Телепорт к цели (чуть позади)
    myHRP.CFrame = targetHRP.CFrame * CFrame.new(0, 0, 3)

    -- 2) Поворот камеры и персонажа на цель
    local targetPos = targetHRP.Position
    local myNewPos = myHRP.Position
    local lookAt = CFrame.new(myNewPos, targetPos)

    cam.CFrame = lookAt
    myHRP.CFrame = lookAt

    local lookVector = (targetPos - myNewPos).Unit

    -- 3) Эмуляция C (захват)
    task.wait(0.1)
    pressKeyC()

    -- 4) Дополнительно шлём ивент (если есть)
    local rs = game:GetService("ReplicatedStorage")
    local killRemote = rs:FindFirstChild("Remotes") and rs.Remotes:FindFirstChild("Kill")
    if killRemote then
        killRemote:FireServer({
            Kind = "Grab",
            Press = true,
            Dir = lookVector
        })
        print("[Kill] Fired event at " .. closestPlayer.Name)
    else
        warn("[Kill] Remote 'Kill' not found in ReplicatedStorage.Remotes")
    end

    -- 5) После захвата кликаем ЛКМ по экрану в течение 5 секунд
    spamLMBForDuration(5)
end

-- ==========================================================
-- TABS DATA
-- ==========================================================
local TABS = {
    {
        Name = "Main",
        Buttons = {
            { Name = "Kill Nearest Player", Callback = function() killNearestPlayer() end },
            { Name = "Toggle ESP", Callback = function() toggleESP() end },
            { Name = "Show My Status", Callback = function()
                print("[Status] You are: " .. tostring(LP:GetAttribute("Status")))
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
main.Visible = false
main.Active = true
main.Parent = screenGui
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 8)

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
closeBtn.MouseButton1Click:Connect(function()
    setESPEnabled(false)
    screenGui:Destroy()
end)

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
keyBox.Parent = keyOverlay
Instance.new("UICorner", keyBox).CornerRadius = UDim.new(0, 8)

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
kbInstr.Text = "Please complete the verification below to unlock the menu."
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
copyLinkBtn.Parent = keyBox
Instance.new("UICorner", copyLinkBtn).CornerRadius = UDim.new(0, 4)

copyLinkBtn.MouseButton1Click:Connect(function()
    if setclipboard then
        setclipboard(KEY_CONFIG.WorkInkLink)
        kbInstr.Text = "✅ Link copied! Complete the steps and paste your key below."
        kbInstr.TextColor3 = Color3.fromRGB(100, 255, 100)
        task.wait(3)
        kbInstr.Text = "Please complete the verification below to unlock the menu."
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
keyInput.Parent = keyBox
Instance.new("UICorner", keyInput).CornerRadius = UDim.new(0, 4)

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
activateBtn.Parent = keyBox
Instance.new("UICorner", activateBtn).CornerRadius = UDim.new(0, 4)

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
