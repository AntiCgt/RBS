local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local mainUI = playerGui:WaitForChild("MainUI")

-- ==========================================
-- ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ ДЛЯ КНОПОК И ЛЕЙБЛОВ
-- ==========================================
local function disconnectSignals(obj)
	if typeof(getconnections) == "function" and obj then
		for _, sigName in ipairs({
			"MouseButton1Click",
			"MouseButton1Down",
			"MouseButton1Up",
			"Activated",
			"InputBegan",
		}) do
			local ok, conns = pcall(function()
				return obj[sigName]
			end)
			if ok and conns then
				local found, list = pcall(getconnections, conns)
				if found and list then
					for _, conn in ipairs(list) do
						conn:Disable()
					end
				end
			end
		end
		return true
	end
	return false
end

local function neutralizeButton(btn, onClickCallback)
	if not btn then return end
	local disabled = disconnectSignals(btn)
	if disabled then
		if onClickCallback and (btn:IsA("GuiButton") or btn:IsA("TextButton") or btn:IsA("ImageButton")) then
			btn.Activated:Connect(onClickCallback)
		end
	else
		local newBtn = btn:Clone()
		newBtn.Name = btn.Name
		newBtn.Parent = btn.Parent
		btn:Destroy()
		if onClickCallback and (newBtn:IsA("GuiButton") or newBtn:IsA("TextButton") or newBtn:IsA("ImageButton")) then
			newBtn.Activated:Connect(onClickCallback)
		end
		return newBtn
	end
	return btn
end

-- ==========================================
-- 1. МЕНЯЕМ ТЕКСТ НА "Owned" И ОТВЯЗЫВАЕМ BUY
-- ==========================================
local function setupShopFlyItem(buyGetter)
	task.spawn(function()
		local ok, buyObj = pcall(buyGetter)
		if not ok or not buyObj then return end

		-- Отключаем события на самом Buy и на родительской карточке
		disconnectSignals(buyObj)
		if buyObj.Parent then
			disconnectSignals(buyObj.Parent)
		end

		local face = buyObj:FindFirstChild("Face")
		local row = face and face:FindFirstChild("Row")
		local label = row and row:FindFirstChild("Label")

		if face then disconnectSignals(face) end
		if row then disconnectSignals(row) end

		if label and label:IsA("TextLabel") then
			disconnectSignals(label)
			label.Text = "Owned"
			label:GetPropertyChangedSignal("Text"):Connect(function()
				if label.Text ~= "Owned" then
					label.Text = "Owned"
				end
			end)
		end

		-- Если Buy — кнопка, убираем старые коннекты покупки, чтобы окно доната не открывалось
		if buyObj:IsA("GuiButton") then
			neutralizeButton(buyObj, nil)
		end
	end)
end

setupShopFlyItem(function()
	return mainUI:WaitForChild("ShopWindow")
		:WaitForChild("Body")
		:WaitForChild("Page")
		:WaitForChild("Hero")
		:WaitForChild("Slide_fly")
		:WaitForChild("Buy")
end)

setupShopFlyItem(function()
	return mainUI:WaitForChild("ShopWindow")
		:WaitForChild("Body")
		:WaitForChild("Page")
		:WaitForChild("Section_power")
		:WaitForChild("Grid")
		:WaitForChild("fly")
		:WaitForChild("Buy")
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

player.CharacterAdded:Connect(function()
	stopFly()
end)

-- ==========================================
-- 3. ПЕРЕХВАТ КНОПКИ HUD->RightTiles->Fly->Button
-- ==========================================
local flyHolder = mainUI:WaitForChild("HUD")
	:WaitForChild("RightTiles")
	:WaitForChild("Fly")

local flyButton = flyHolder:WaitForChild("Button")

disconnectSignals(flyHolder)
neutralizeButton(flyButton, toggleFly)
