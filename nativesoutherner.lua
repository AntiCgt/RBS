local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualInputManager = game:GetService("VirtualInputManager")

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
local isAutoFishing = false
local autoFishThread = nil
local autoFishBtnLabel = nil
local flyBtnLabel = nil
local screenGui = nil
local heldMousePos = nil
local isMouseHeld = false

local function releaseHeldMouse()
	if isMouseHeld and heldMousePos and VirtualInputManager then
		pcall(function()
			VirtualInputManager:SendMouseButtonEvent(heldMousePos.X, heldMousePos.Y, 0, false, game, 1)
		end)
	end
	isMouseHeld = false
	heldMousePos = nil
end

local function setAutoFishButtonText(enabled)
	if autoFishBtnLabel then
		autoFishBtnLabel.Text = enabled and "Auto Fish: ON" or "Auto Fish: OFF"
	end
end

-- ==========================================================
-- FUNCTIONS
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

local function findHotbar()
	local playerGui = LP:FindFirstChild("PlayerGui")
	if playerGui then
		local nsUi = playerGui:FindFirstChild("NS_UI")
		if nsUi then
			local root = nsUi:FindFirstChild("Root")
			if root and root:FindFirstChild("Hotbar") then
				return root.Hotbar
			end
		end
	end
	local nsCore = CoreGui:FindFirstChild("NS_UI")
	if nsCore then
		local root = nsCore:FindFirstChild("Root")
		if root and root:FindFirstChild("Hotbar") then
			return root.Hotbar
		end
	end
	return nil
end

local function findPadMain()
	local playerGui = LP:FindFirstChild("PlayerGui")
	if playerGui then
		local actionPad = playerGui:FindFirstChild("NS_ActionPad")
		if actionPad then
			local root = actionPad:FindFirstChild("Root")
			if root and root:FindFirstChild("Pad_main") then
				return root.Pad_main
			end
		end
	end
	local actionPadCore = CoreGui:FindFirstChild("NS_ActionPad")
	if actionPadCore then
		local root = actionPadCore:FindFirstChild("Root")
		if root and root:FindFirstChild("Pad_main") then
			return root.Pad_main
		end
	end
	return nil
end

local function getSlotText(slotObj)
	-- Сначала ContentText (кастомный UI)
	local ok, contentText = pcall(function() return slotObj.ContentText end)
	if ok and type(contentText) == "string" and contentText ~= "" then
		return contentText
	end

	if slotObj:IsA("TextButton") or slotObj:IsA("TextLabel") then
		if slotObj.Text and slotObj.Text ~= "" then
			return slotObj.Text
		end
	end

	-- Ищем в потомках
	for _, desc in ipairs(slotObj:GetDescendants()) do
		local ok2, ct = pcall(function() return desc.ContentText end)
		if ok2 and type(ct) == "string" and ct ~= "" then
			return ct
		end
		if (desc:IsA("TextLabel") or desc:IsA("TextButton")) and desc.Text and desc.Text ~= "" then
			return desc.Text
		end
	end

	return nil
end

local function humanClickAtScreenCoords(x, y, holdMin, holdMax)
	if not VirtualInputManager or x <= 0 or y <= 0 then
		return false
	end
	holdMin = holdMin or 0.09
	holdMax = holdMax or 0.17
	local jitterX = x + math.random(-3, 3)
	local jitterY = y + math.random(-3, 3)
	local holdTime = holdMin + math.random() * (holdMax - holdMin)

	pcall(function()
		VirtualInputManager:SendMouseMoveEvent(jitterX - 6, jitterY - 4, game)
		task.wait(0.03)
		VirtualInputManager:SendMouseMoveEvent(jitterX, jitterY, game)
		task.wait(0.04)
		VirtualInputManager:SendMouseButtonEvent(jitterX, jitterY, 0, true, game, 1)
		task.wait(holdTime)
		VirtualInputManager:SendMouseButtonEvent(jitterX, jitterY, 0, false, game, 1)
	end)
	return true
end

local function pressAndHoldGuiObject(obj, yOffsetRatio, extraYOffset, duration)
	if not obj or not obj:IsA("GuiObject") or not VirtualInputManager then
		return false
	end
	releaseHeldMouse()

	local pos = obj.AbsolutePosition
	local size = obj.AbsoluteSize
	local x = pos.X + size.X * 0.5 + math.random(-3, 3)
	local y = pos.Y + size.Y * (yOffsetRatio or 0.5) + (extraYOffset or 0) + math.random(-3, 3)

	if x <= 0 or y <= 0 then
		return false
	end

	print(string.format("[AutoFish] Holding %s at (%.1f, %.1f), duration=%s", obj.Name, x, y, tostring(duration or "until release")))
	pcall(function()
		VirtualInputManager:SendMouseMoveEvent(x - 6, y - 4, game)
		task.wait(0.03)
		VirtualInputManager:SendMouseMoveEvent(x, y, game)
		task.wait(0.04)
		VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
	end)

	isMouseHeld = true
	heldMousePos = Vector2.new(x, y)

	if duration then
		local elapsed = 0
		while isAutoFishing and elapsed < duration do
			local step = math.min(0.05, duration - elapsed)
			task.wait(step)
			elapsed += step
		end
		releaseHeldMouse()
	end
	return true
end

local function clickGuiObjectOnce(obj, yOffsetRatio, extraYOffset, humanHold)
	if not obj then return end
	yOffsetRatio = yOffsetRatio or 0.5
	extraYOffset = extraYOffset or 0

	if obj:IsA("GuiObject") then
		local pos = obj.AbsolutePosition
		local size = obj.AbsoluteSize
		local x = pos.X + size.X * 0.5
		local y = pos.Y + size.Y * yOffsetRatio + extraYOffset
		print(string.format("[AutoFish] Single VIM click on %s at (%.1f, %.1f)", obj.Name, x, y))
		local minHold = humanHold and 0.13 or 0.07
		local maxHold = humanHold and 0.23 or 0.12
		if humanClickAtScreenCoords(x, y, minHold, maxHold) then
			return
		end
	end

	if obj:IsA("GuiButton") then
		pcall(function() obj:Activate() end)
	elseif firesignal then
		for _, sigName in ipairs({ "MouseButton1Click", "Activated" }) do
			if obj[sigName] then
				pcall(function() firesignal(obj[sigName]) end)
				break
			end
		end
	end
end

local function findBottleRodIn(container)
	if not container then return nil end
	for _, desc in ipairs(container:GetDescendants()) do
		if string.lower(desc.Name) == "bottle rod" then
			return desc
		end
	end
	return nil
end

local function isBottleRodEquipped()
	return findBottleRodIn(LP.Character) ~= nil
end

local function isBottleRodInBackpack()
	return findBottleRodIn(LP:FindFirstChild("Backpack")) ~= nil
end

local function ensureBottleRodEquipped()
	local equipped = isBottleRodEquipped()
	local inBackpack = isBottleRodInBackpack()
	print("[AutoFish] Start check -> equipped:", equipped, "inBackpack:", inBackpack)

	if equipped or not inBackpack then return end

	local hotbar = findHotbar()
	if not hotbar then
		warn("[AutoFish] Hotbar not found.")
		return
	end

	local bottleSlot = nil
	for _, child in ipairs(hotbar:GetChildren()) do
		if string.match(child.Name, "^Slot%d+$") and getSlotText(child) == "Bottle" then
			bottleSlot = child
			break
		end
	end

	if not bottleSlot then
		warn("[AutoFish] Slot with text 'Bottle' not found.")
		return
	end

	clickGuiObjectOnce(bottleSlot, 1.15, 18, false)

	local deadline = os.clock() + 1.5
	while isAutoFishing and os.clock() < deadline do
		if isBottleRodEquipped() or not isBottleRodInBackpack() then break end
		task.wait(0.05)
	end
	print("[AutoFish] After click -> equipped:", isBottleRodEquipped(), "inBackpack:", isBottleRodInBackpack())
end

-- ==========================================================
-- BUCKET LOGIC
-- ==========================================================
local function getAnyText(obj)
	if not obj then return nil end
	-- ContentText (кастомный UI)
	local ok, ct = pcall(function() return obj.ContentText end)
	if ok and type(ct) == "string" and ct ~= "" then
		return ct
	end
	-- обычный Text
	local ok2, t = pcall(function() return obj.Text end)
	if ok2 and type(t) == "string" and t ~= "" then
		return t
	end
	return nil
end

local cachedBucketSlot = nil

local function scanForBucketOnce()
	local hotbar = findHotbar()
	if not hotbar then
		return nil, "no_hotbar"
	end

	-- 1) Прямые дети
	for _, child in ipairs(hotbar:GetChildren()) do
		local txt = getSlotText(child) or getAnyText(child)
		if txt and string.lower(txt) == "bucket" then
			return child, "direct"
		end
	end

	-- 2) Глубокий поиск по потомкам Hotbar
	for _, desc in ipairs(hotbar:GetDescendants()) do
		local txt = getAnyText(desc)
		if txt and string.lower(txt) == "bucket" then
			local slot = desc
			while slot and slot ~= hotbar do
				if string.match(slot.Name, "^Slot%d+$") or string.find(string.lower(slot.Name), "slot") then
					return slot, "deep"
				end
				slot = slot.Parent
			end
			return desc, "text_obj"
		end
	end

	-- 3) Поиск по всему NS_UI (Hotbar иногда перестраивается)
	local function searchIn(root)
		if not root then return nil end
		for _, desc in ipairs(root:GetDescendants()) do
			local txt = getAnyText(desc)
			if txt and string.lower(txt) == "bucket" then
				local slot = desc
				local guard = 0
				while slot and slot.Parent and guard < 8 do
					if string.match(slot.Name, "^Slot%d+$") then
						return slot
					end
					slot = slot.Parent
					guard += 1
				end
				return desc
			end
		end
		return nil
	end

	local playerGui = LP:FindFirstChild("PlayerGui")
	if playerGui then
		local found = searchIn(playerGui:FindFirstChild("NS_UI"))
		if found then return found, "ns_ui" end
	end
	local found2 = searchIn(CoreGui:FindFirstChild("NS_UI"))
	if found2 then return found2, "core_ui" end

	return nil, "not_found"
end

local function findBucketSlot()
	-- Кэш, если ещё жив
	if cachedBucketSlot and cachedBucketSlot.Parent then
		local txt = getSlotText(cachedBucketSlot) or getAnyText(cachedBucketSlot)
		if txt and string.lower(txt) == "bucket" then
			return cachedBucketSlot
		end
		cachedBucketSlot = nil
	end

	-- UI слотов иногда появляется с задержкой после мини-игры — ретраи
	for attempt = 1, 8 do
		local slot, how = scanForBucketOnce()
		if slot then
			cachedBucketSlot = slot
			print(string.format("[Bucket] Found (attempt %d, via %s): %s", attempt, tostring(how), slot:GetFullName()))
			return slot
		end
		if attempt == 1 then
			print("[Bucket] Slot not ready yet, retrying...")
		end
		task.wait(0.25)
	end

	print("[Bucket] Slot with text 'Bucket' not found after retries.")
	return nil
end

local function getBucketCount()
	local slot = findBucketSlot()
	if not slot then
		return nil, nil
	end

	-- Ищем Count внутри слота
	local countLabel = slot:FindFirstChild("Count", true)
	if not countLabel then
		for _, desc in ipairs(slot:GetDescendants()) do
			local txt = getAnyText(desc)
			if txt and string.match(txt, "^%d+%s*/%s*%d+$") then
				countLabel = desc
				break
			end
		end
	end

	-- Если Count не внутри слота — ищем рядом / в hotbar
	if not countLabel then
		local hotbar = findHotbar()
		if hotbar then
			for _, desc in ipairs(hotbar:GetDescendants()) do
				local txt = getAnyText(desc)
				if txt and string.match(txt, "^%d+%s*/%s*%d+$") then
					-- проверяем, что это рядом с Bucket
					countLabel = desc
					break
				end
			end
		end
	end

	if not countLabel then
		print("[Bucket] Count label not found.")
		return nil, nil
	end

	local text = getAnyText(countLabel) or ""
	local current, max = string.match(text, "^(%d+)%s*/%s*(%d+)$")
	if current and max then
		current, max = tonumber(current), tonumber(max)
		print(string.format("[Bucket] Count: %d/%d", current, max))
		return current, max
	end

	print("[Bucket] Failed to parse Count text:", text)
	return nil, nil
end

local function isBucketFull()
	local current, max = getBucketCount()
	if current and max and max > 0 then
		return current >= max
	end
	return false
end

local function equipBucket()
	local slot = findBucketSlot()
	if not slot then
		warn("[Bucket] Cannot equip — Bucket slot not found.")
		return false
	end
	print("[Bucket] Equipping Bucket...")
	clickGuiObjectOnce(slot, 1.15, 18, false)
	task.wait(0.4)
	return true
end

local function getCagePrompt()
	local myCage = workspace:FindFirstChild("MyCagePrompts")
	if not myCage then return nil, nil end
	local cage = myCage:FindFirstChild("CagePrompt_1")
	if not cage then return nil, nil end
	local prompt = cage:FindFirstChildWhichIsA("ProximityPrompt", true)
	return cage, prompt
end

local function raycastGround(origin)
	-- Стреляем вниз, ищем твёрдую поверхность
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local char = LP.Character
	params.FilterDescendantsInstances = { char }
	params.IgnoreWater = true

	-- Сначала сверху вниз
	local result = workspace:Raycast(origin + Vector3.new(0, 8, 0), Vector3.new(0, -40, 0), params)
	if result then
		return result.Position, result.Normal
	end
	return nil, nil
end

local function getStandPositionNearCage(cage, prompt)
	local pivot = cage:GetPivot()
	local cagePos = pivot.Position

	-- Радиус активации промпта
	local maxDist = 8
	if prompt then
		pcall(function()
			maxDist = math.max(4, (prompt.MaxActivationDistance or 8) * 0.7)
		end)
	end

	local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
	local playerPos = hrp and hrp.Position or cagePos

	-- Много точек по кругу на разных радиусах
	local candidates = {}
	local radii = { 3, 4, 5, 6, 2.5, 7 }
	local angles = 12 -- шагов по кругу

	for _, radius in ipairs(radii) do
		for i = 0, angles - 1 do
			local angle = (i / angles) * math.pi * 2
			local offset = Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
			local probe = Vector3.new(cagePos.X + offset.X, cagePos.Y + 5, cagePos.Z + offset.Z)
			local groundPos = raycastGround(probe)
			if groundPos then
				-- точка стояния: чуть над землёй (высота HumanoidRootPart ~3)
				local standPos = groundPos + Vector3.new(0, 3, 0)
				local distToCage = (Vector3.new(standPos.X, cagePos.Y, standPos.Z) - cagePos).Magnitude
				local distToPlayer = (standPos - playerPos).Magnitude

				-- только если в радиусе промпта
				if distToCage <= maxDist + 1.5 then
					table.insert(candidates, {
						pos = standPos,
						distToCage = distToCage,
						distToPlayer = distToPlayer,
					})
				end
			end
		end
	end

	if #candidates == 0 then
		-- fallback: raycast прямо у клетки
		print("[Bucket] No good ground found, using fallback near cage.")
		local fallbackGround = raycastGround(cagePos + Vector3.new(0, 10, 0))
		if fallbackGround then
			return fallbackGround + Vector3.new(0, 3, 0)
		end
		return cagePos + Vector3.new(0, 5, 0)
	end

	-- Сортируем: ближайшие к игроку, но не дальше maxDist от клетки
	table.sort(candidates, function(a, b)
		-- приоритет: в радиусе промпта + ближе к игроку
		local scoreA = a.distToPlayer + a.distToCage * 0.3
		local scoreB = b.distToPlayer + b.distToCage * 0.3
		return scoreA < scoreB
	end)

	local best = candidates[1]
	print(string.format("[Bucket] Stand pos found: distToCage=%.1f, distToPlayer=%.1f, candidates=%d",
		best.distToCage, best.distToPlayer, #candidates))
	return best.pos
end

local function teleportTo(position)
	local char = LP.Character
	if not char then return false end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return false end

	-- Сохраняем ориентацию
	local look = hrp.CFrame.LookVector
	hrp.CFrame = CFrame.new(position, position + look)
	return true
end

local function triggerProximityPrompt(prompt)
	if not prompt then return false end

	-- Предпочитаем fireproximityprompt (есть почти во всех эксплойтах)
	if fireproximityprompt then
		print("[Bucket] Using fireproximityprompt")
		pcall(function()
			fireproximityprompt(prompt)
		end)
		return true
	end

	-- Fallback: симулируем нажатие E
	print("[Bucket] fireproximityprompt not found, simulating E key")
	pcall(function()
		VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.E, false, game)
		task.wait(0.15)
		VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.E, false, game)
	end)
	return true
end

local function emptyBucketAtCage()
	local char = LP.Character
	if not char then return false end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return false end

	-- Запоминаем позицию рыбалки
	local originalCFrame = hrp.CFrame
	print("[Bucket] Saved fishing position.")

	-- Экипируем ведро
	if not equipBucket() then
		return false
	end

	local cage, prompt = getCagePrompt()
	if not cage or not prompt then
		warn("[Bucket] CagePrompt_1 or ProximityPrompt not found in Workspace.MyCagePrompts")
		-- Возвращаемся обратно даже при ошибке
		teleportTo(originalCFrame.Position)
		return false
	end

	-- Телепортируемся на твёрдую землю рядом с клеткой (raycast)
	local standPos = getStandPositionNearCage(cage, prompt)
	print("[Bucket] Teleporting to cage area:", standPos)
	teleportTo(standPos)
	task.wait(0.5)

	-- Взаимодействуем с промптом
	print("[Bucket] Triggering ProximityPrompt...")
	triggerProximityPrompt(prompt)

	-- Ждём, пока ведро опустеет (или таймаут)
	local emptyDeadline = os.clock() + 4
	while isAutoFishing and os.clock() < emptyDeadline do
		local cur, max = getBucketCount()
		if cur and cur == 0 then
			print("[Bucket] Bucket emptied successfully.")
			break
		end
		-- Иногда нужно ещё раз нажать
		if os.clock() - (emptyDeadline - 4) > 1.2 then
			triggerProximityPrompt(prompt)
		end
		task.wait(0.25)
	end

	task.wait(0.3)

	-- Возвращаемся на место рыбалки
	print("[Bucket] Teleporting back to fishing spot.")
	teleportTo(originalCFrame.Position)
	task.wait(0.25)

	-- Снова берём удочку
	ensureBottleRodEquipped()
	task.wait(0.3)

	return true
end

local function checkAndEmptyBucketIfNeeded()
	if not isAutoFishing then return end

	if isBucketFull() then
		print("[Bucket] Bucket is FULL — going to empty it.")
		emptyBucketAtCage()
	else
		print("[Bucket] Bucket not full, continuing fishing.")
	end
end

-- ==========================================================
-- CAST / BITE
-- ==========================================================
local function holdCastButton(duration)
	-- Пробуем найти Pad_main несколько раз (UI может подгружаться с задержкой)
	local padMain = nil
	for i = 1, 10 do
		padMain = findPadMain()
		if padMain then break end
		task.wait(0.15)
	end

	if padMain then
		print("[AutoFish] Casting -> holding Pad_main for", duration, "s:", padMain:GetFullName())
		pressAndHoldGuiObject(padMain, 0.85, 16, duration)
		return true
	else
		warn("[AutoFish] NS_ActionPad -> Root -> Pad_main not found.")
		return false
	end
end

local function holdOnBite()
	task.wait(0.3)
	if not isAutoFishing then return end

	local padMain = findPadMain()
	if padMain then
		print("[AutoFish] Bite -> holding Pad_main after 0.3s:", padMain:GetFullName())
		pressAndHoldGuiObject(padMain, 0.85, 16, nil)
	else
		warn("[AutoFish] NS_ActionPad -> Root -> Pad_main not found.")
	end
end

-- ==========================================================
-- MINI-GAME (CentreBar / Track / Fish + Streak1)
-- ==========================================================
local function findCentreBar()
	local playerGui = LP:FindFirstChild("PlayerGui")
	if playerGui then
		local nsUi = playerGui:FindFirstChild("NS_UI")
		if nsUi then
			local root = nsUi:FindFirstChild("Root")
			if root then
				local bar = root:FindFirstChild("CentreBar")
				if bar then return bar end
			end
		end
	end
	local nsCore = CoreGui:FindFirstChild("NS_UI")
	if nsCore then
		local root = nsCore:FindFirstChild("Root")
		if root then
			return root:FindFirstChild("CentreBar")
		end
	end
	return nil
end

local function getTrackChildren()
	local bar = findCentreBar()
	if not bar then return nil, nil, nil, nil end
	local track = bar:FindFirstChild("Track")
	if not track then return bar, nil, nil, nil end
	return bar, track, track:FindFirstChild("Fish"), track:FindFirstChild("Streak1")
end

local function absCenterX(obj)
	return obj.AbsolutePosition.X + obj.AbsoluteSize.X * 0.5
end

local function tapAt(x, y, duration)
	if not VirtualInputManager or x <= 0 or y <= 0 then return false end
	pcall(function()
		VirtualInputManager:SendMouseMoveEvent(x, y, game)
		task.wait(0.01)
		VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
		task.wait(duration)
		VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
	end)
	return true
end

local function playMiniGame()
	-- Ждём появления CentreBar (до 4 сек)
	local deadline = os.clock() + 4
	while isAutoFishing and os.clock() < deadline do
		if findCentreBar() then break end
		task.wait(0.05)
	end

	if not isAutoFishing then return false end
	if not findCentreBar() then
		warn("[AutoFish] CentreBar did not appear.")
		return false
	end

	print("[AutoFish] CentreBar found. Waiting for Track, Fish, Streak1...")
	local elementsDeadline = os.clock() + 2
	local ready = false
	while isAutoFishing and os.clock() < elementsDeadline do
		local _, track, fish, streak = getTrackChildren()
		if track and fish and streak then
			if track.AbsoluteSize.X > 0 and fish.AbsoluteSize.X > 0 and streak.AbsoluteSize.X > 0 then
				ready = true
				break
			end
		end
		task.wait(0.05)
	end

	if not ready then
		warn("[AutoFish] Mini-game elements (Track/Fish/Streak) failed to load in time.")
		return false
	end

	print("[AutoFish] Mini-game started. Tracking Fish with Streak1...")

	local function clickPoint()
		local _, track = getTrackChildren()
		if not track then
			local cam = workspace.CurrentCamera
			local vp = cam.ViewportSize
			return vp.X * 0.5, vp.Y * 0.5
		end
		local p = track.AbsolutePosition
		local s = track.AbsoluteSize
		return p.X + s.X * 0.5, p.Y + s.Y * 0.5
	end

	local missCount = 0
	local isHoldingRight = false
	local holdX, holdY = 0, 0

	while isAutoFishing do
		local bar, track, fish, streak = getTrackChildren()
		
		if not bar or not bar.Parent or not bar.Visible or not track or not fish or not streak then
			missCount = missCount + 1
			if missCount > 5 then 
				break 
			end
			task.wait(0.02)
			continue
		end
		
		missCount = 0

		local fx = absCenterX(fish)
		local sx = absCenterX(streak)
		local diff = fx - sx
		local trackW = track.AbsoluteSize.X
		local deadZone = math.max(2, trackW * 0.02)

		local cx, cy = clickPoint()

		if math.abs(diff) <= deadZone then
			if isHoldingRight then
				releaseHeldMouse()
				isHoldingRight = false
			end
			task.wait(0.01)
		elseif diff > 0 then
			if not isHoldingRight then
				isHoldingRight = true
				holdX, holdY = cx, cy
				pcall(function()
					VirtualInputManager:SendMouseMoveEvent(holdX, holdY, game)
					VirtualInputManager:SendMouseButtonEvent(holdX, holdY, 0, true, game, 1)
				end)
				isMouseHeld = true
				heldMousePos = Vector2.new(holdX, holdY)
			end
			task.wait(0.01)
		else
			if isHoldingRight then
				releaseHeldMouse()
				isHoldingRight = false
			end
			task.wait(0.01)
		end
	end

	if isHoldingRight then
		releaseHeldMouse()
	end

	print("[AutoFish] Mini-game ended (CentreBar gone).")
	return true
end

-- ==========================================================
-- AUTO FISH
-- ==========================================================
local function setAutoFish(enabled)
	if enabled and autoFishThread then return end
	isAutoFishing = enabled

	if not isAutoFishing then
		releaseHeldMouse()
		if autoFishThread then
			task.cancel(autoFishThread)
			autoFishThread = nil
		end
		setAutoFishButtonText(false)
		return
	end

	setAutoFishButtonText(true)

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local fishingEvent = remotes:WaitForChild("FishingEvent")

	local function runOneCycle()
		if not isAutoFishing then return false end

		local biteReceived = false
		local conn
		conn = fishingEvent.OnClientEvent:Connect(function(eventType)
			if eventType == "Bite" and not biteReceived then
				biteReceived = true
				if conn then
					conn:Disconnect()
					conn = nil
				end
			end
		end)

		-- Каст: если Pad_main не найден — сразу выходим, не ждём Bite
		local castOk = holdCastButton(2)
		if not castOk then
			if conn then conn:Disconnect() end
			releaseHeldMouse()
			return false
		end

		if not isAutoFishing then
			if conn then conn:Disconnect() end
			releaseHeldMouse()
			return false
		end

		print("[AutoFish] Waiting for Bite...")
		while isAutoFishing and not biteReceived do
			task.wait(0.05)
		end

		if conn then conn:Disconnect() conn = nil end
		if not isAutoFishing then
			releaseHeldMouse()
			return false
		end

		holdOnBite()

		local played = playMiniGame()

		-- После успешной ловли проверяем ведро
		if played and isAutoFishing then
			task.wait(1.2) -- пауза: UI слотов + Count успевают обновиться
			checkAndEmptyBucketIfNeeded()
		end

		return played
	end

	autoFishThread = task.spawn(function()
		ensureBottleRodEquipped()
		if not isAutoFishing then
			autoFishThread = nil
			setAutoFishButtonText(false)
			return
		end

		-- Цикл пока включён Auto Fish (можно остановить кнопкой)
		while isAutoFishing do
			local played = runOneCycle()
			if not isAutoFishing then break end

			if played then
				-- После поимки рыбы есть анимация ~5 секунд — ждём её
				print("[AutoFish] Fish caught. Waiting 5s for catch animation...")
				local animWait = 5
				local t0 = os.clock()
				while isAutoFishing and (os.clock() - t0) < animWait do
					task.wait(0.1)
				end
				if not isAutoFishing then break end
				print("[AutoFish] Animation done, starting next cycle...")
			else
				print("[AutoFish] Cycle failed, retrying in 1.2s...")
				task.wait(1.2)
			end
		end

		autoFishThread = nil
		setAutoFishButtonText(false)
	end)
end

-- ==========================================================
-- TABS DATA
-- ==========================================================
local TABS = {
	{
		Name = "Main",
		Buttons = {
			{
				Name = "Auto Fish: OFF",
				OnCreated = function(lbl) autoFishBtnLabel = lbl end,
				Callback = function()
					setAutoFish(not isAutoFishing)
				end
			},
			{
				Name = "Empty Bucket",
				Callback = function()
					task.spawn(function()
						print("[Bucket] Manual empty requested.")
						-- временно разрешаем логику, даже если авторыбалка выключена
						local wasAuto = isAutoFishing
						isAutoFishing = true
						emptyBucketAtCage()
						if not wasAuto then
							isAutoFishing = false
						end
					end)
				end
			},
		}
	},
	{
		Name = "Player",
		Buttons = {
			{
				Name = "Toggle Fly: OFF",
				OnCreated = function(lbl) flyBtnLabel = lbl end,
				Callback = function()
					toggleFly()
					if flyBtnLabel then
						flyBtnLabel.Text = isFlying and "Toggle Fly: ON" or "Toggle Fly: OFF"
					end
				end
			},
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

screenGui = Instance.new("ScreenGui")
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
	setAutoFish(false)
	if isFlying then toggleFly() end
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

	if info.OnCreated then info.OnCreated(lbl) end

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

	local inputStroke = Instance.new("UIStroke")
	inputStroke.Color = CONFIG.LineColor
	inputStroke.Thickness = 1
	inputStroke.Parent = frame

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
