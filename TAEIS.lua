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

    farmPowerActive = true
    farmPowerThread = task.spawn(function()
        while farmPowerActive do
            local playerGui = LP:FindFirstChild("PlayerGui")
            local curlHud = playerGui and playerGui:WaitForChild("CurlHud", 5)
            if not farmPowerActive then break end
            if not curlHud then
                task.wait(0.1)
                continue
            end

            -- ждём появления Lift (если его ещё нет)
            local lift = curlHud:FindFirstChild("Lift")
            if not lift then
                lift = curlHud:WaitForChild("Lift", 5)
            end
            if not farmPowerActive then break end
            if not lift then continue end

            -- ждём появления Button и сразу кликаем
            local button = lift:FindFirstChild("Button")
            if not button then
                button = lift:WaitForChild("Button", 5)
            end
            if not farmPowerActive then break end

            if button and (button:IsA("TextButton") or button:IsA("ImageButton")) then
                pcall(function()
                    button:Activate()
                end)
            end

            -- как только кликнули — ждём следующего появления кнопки
            -- (кнопка может исчезнуть и появиться снова)
            if button then
                local gone = false
                local conn
                conn = button.AncestryChanged:Connect(function(_, parent)
                    if not parent then gone = true end
                end)

                -- также отслеживаем удаление Lift
                local liftConn = lift.AncestryChanged:Connect(function(_, parent)
                    if not parent then gone = true end
                end)

                -- ждём пока кнопка не исчезнет, но не дольше 10 сек,
                -- чтобы не зависнуть навсегда
                local t0 = os.clock()
                while farmPowerActive and not gone and button.Parent and os.clock() - t0 < 10 do
                    RunService.Heartbeat:Wait()
                end

                if conn then conn:Disconnect() end
                if liftConn then liftConn:Disconnect() end
            end
        end
    end)

    return true
end
