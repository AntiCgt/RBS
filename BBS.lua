local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local mainUI = playerGui:WaitForChild("MainUI")

-- ==========================================
-- 1. МЕНЯЕМ ТЕКСТ В МАГАЗИНЕ НА "Owned"
-- ==========================================
local function setOwnedLabel(pathGetter)
	task.spawn(function()
		local ok, label = pcall(pathGetter)
		if ok and label and label:IsA("TextLabel") then
			label.Text = "Owned"
			-- Не даём скриптам игры вернуть цену обратно
			label:GetPropertyChangedSignal("Text"):Connect(function()
				if label.Text ~= "Owned" then
					label.Text = "Owned"
				end
			end)
		end
	end)
end

setOwnedLabel(function()
	return mainUI:WaitForChild("ShopWindow")
		:WaitForChild("Body")
		:WaitForChild("Page")
		:WaitForChild("Hero")
		:WaitForChild("Slide_fly")
		:WaitForChild("Buy")
		:WaitForChild("Face")
		:WaitForChild("Row")
		:WaitForChild("Label")
end)

setOwnedLabel(function()
	return mainUI:WaitForChild("ShopWindow")
		:WaitForChild("Body")
		:WaitForChild("Page")
		:WaitForChild("Section_power")
		:WaitForChild("Grid")
		:WaitForChild("fly")
		:WaitForChild("Buy")
		:WaitForChild("Face")
		:WaitForChild("Row")
		:WaitForChild("Label")
end)

-- ==========================================
-- 2. ЛОГИКА ПОЛЁТА (FLY TOGGLE)
-- ==========================================
local flying = false
local flySpeed = 60
local bodyGyro, bodyVelocity, flyConnection

local function stopFly()
	flying = false
	if flyConnection then
		flyConnection:Disconnect()
		flyConnection = nil
	end
	if bodyGyro then
		bodyGyro:Destroy()
		bodyGyro = nil
	end
	if bodyVelocity then
		bodyVelocity:Destroy()
		bodyVelocity = nil
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.PlatformStand = false
	end
end

local function startFly()
	local character = player.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not rootPart or not humanoid then return end

	stopFly()
	flying = true
	humanoid.PlatformStand = true

	bodyGyro = Instance.new("BodyGyro")
	bodyGyro.P = 9e4
	bodyGyro.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
	bodyGyro.CFrame = rootPart.CFrame
	bodyGyro.Parent = rootPart

	bodyVelocity = Instance.new("BodyVelocity")
	bodyVelocity.Velocity = Vector3.zero
	bodyVelocity.MaxForce = Vector3.new(9e9, 9e9, 9e9)
	bodyVelocity.Parent = rootPart

	flyConnection = RunService.RenderStepped:Connect(function()
		if not flying or not rootPart or not rootPart.Parent then
			stopFly()
			return
		end

		local camera = workspace.CurrentCamera
		local moveDir = Vector3.zero

		if UserInputService:IsKeyDown(Enum.KeyCode.W) then
			moveDir += camera.CFrame.LookVector
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.S) then
			moveDir -= camera.CFrame.LookVector
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.A) then
			moveDir -= camera.CFrame.RightVector
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) then
			moveDir += camera.CFrame.RightVector
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
			moveDir += Vector3.new(0, 1, 0)
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then
			moveDir -= Vector3.new(0, 1, 0)
		end

		if moveDir.Magnitude > 0 then
			moveDir = moveDir.Unit
		end

		bodyVelocity.Velocity = moveDir * flySpeed
		bodyGyro.CFrame = camera.CFrame
	end)
end

local function toggleFly()
	if flying then
		stopFly()
	else
		startFly()
	end
end

-- Сброс полёта при респавне персонажа
player.CharacterAdded:Connect(function()
	stopFly()
end)

-- ==========================================
-- 3. ПЕРЕХВАТ КНОПКИ HUD->RightTitles->Fly->Button
-- ==========================================
local flyButton = mainUI:WaitForChild("HUD")
	:WaitForChild("RightTitles")
	:WaitForChild("Fly")
	:WaitForChild("Button")

local function disableOldConnections(btn)
	if typeof(getconnections) == "function" then
		for _, sigName in ipairs({"MouseButton1Click", "MouseButton1Down", "Activated"}) do
			local ok, conns = pcall(getconnections, btn[sigName])
			if ok and conns then
				for _, conn in ipairs(conns) do
					conn:Disable()
				end
			end
		end
		return true
	end
	return false
end

if disableOldConnections(flyButton) then
	-- Старые сигналы покупки отключены, вешаем свой клик
	flyButton.Activated:Connect(toggleFly)
else
	-- Запасной вариант: заменяем кнопку чистым клоном без привязок игры
	local newButton = flyButton:Clone()
	newButton.Name = flyButton.Name
	newButton.Parent = flyButton.Parent
	flyButton:Destroy()

	newButton.Activated:Connect(toggleFly)
end
