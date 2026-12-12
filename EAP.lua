local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local RemoteEvent = ReplicatedStorage:WaitForChild("NetworkEvents"):WaitForChild("RemoteEvent")

-- Флаг для остановки цикла (в консоли можно прописать _G.AutoFarm = false)
_G.AutoFarm = true

-- Функция для извлечения числа из строки формата "$27/s" или "($68/s)"
local function parseIncome(text)
    if not text then return 0 end
    -- Убираем запятые (если числа большие, например $1,200/s) и ищем цифры
    local cleanText = string.gsub(text, ",", "")
    local num = string.match(cleanText, "%d+%.?%d*")
    return tonumber(num) or 0
end

-- Функция поиска плота локального игрока
local function getMyPlot()
    local plotsFolder = Workspace:FindFirstChild("Plots")
    if not plotsFolder then return nil end

    for _, plot in ipairs(plotsFolder:GetChildren()) do
        local data = plot:FindFirstChild("Data")
        local owner = data and data:FindFirstChild("Owner")
        if owner and (owner.Value == LocalPlayer.Name or tostring(owner.Value) == LocalPlayer.Name) then
            return plot
        end
    end
    return nil
end

-- Основной цикл
task.spawn(function()
    local myPlot = getMyPlot()
    if not myPlot then
        warn("Плот игрока не найден!")
        return
    end

    -- Кэшируем пути к UI для удобства
    local petsTracker = PlayerGui:WaitForChild("Main"):WaitForChild("PetsTracker")
    local activeLabel = petsTracker:WaitForChild("Header"):WaitForChild("Active")
    local holder = petsTracker:WaitForChild("Holder")

    while _G.AutoFarm do
        -- 1. Вызываем прокрут пета
        RemoteEvent:FireServer("BabyButtonPress")
        
        -- Небольшая пауза, чтобы сервер успел обновить UI и текст на плоту
        task.wait(0.5)

        -- 2. Получаем доход выпавшего пета на плоту
        local babySpawn = myPlot:FindFirstChild("BabySpawn")
        local babyShower = babySpawn and babySpawn:FindFirstChild("BabyShower")
        local incomeObj = babyShower and babyShower:FindFirstChild("Income")
        
        -- В Roblox у TextLabel используется свойство .Text (или .ContentText для RichText)
        local showerIncome = 0
        if incomeObj then
            local rawText = incomeObj.ContentText ~= "" and incomeObj.ContentText or incomeObj.Text
            showerIncome = parseIncome(rawText)
        end

        -- 3. Получаем текущее и максимальное количество петов ("1/5 Active")
        local activeText = activeLabel.ContentText ~= "" and activeLabel.ContentText or activeLabel.Text
        local currentPetsStr, maxPetsStr = string.match(activeText, "(%d+)%s*/%s*(%d+)")
        local currentPets = tonumber(currentPetsStr) or 0
        local maxPets = tonumber(maxPetsStr) or 0

        -- 4. Находим самый маленький доход среди текущих петов в Holder
        local minPetIncome = math.huge
        local foundPets = 0

        for _, child in ipairs(holder:GetChildren()) do
            if child:IsA("Frame") then
                local frameIncomeObj = child:FindFirstChild("Income")
                if frameIncomeObj then
                    local rawFrameText = frameIncomeObj.ContentText ~= "" and frameIncomeObj.ContentText or frameIncomeObj.Text
                    local petIncome = parseIncome(rawFrameText)
                    
                    if petIncome < minPetIncome then
                        minPetIncome = petIncome
                    end
                    foundPets += 1
                end
            end
        end

        -- Если петов вообще нет или есть свободные слоты (например, 2/5), 
        -- минимальный доход можно считать за 0, чтобы заполнить пустые места
        if foundPets == 0 or currentPets < maxPets then
            minPetIncome = 0
        end

        -- 5. Сравниваем и покупаем, если новый пет лучше
        if showerIncome > minPetIncome then
            RemoteEvent:FireServer("BuyBaby")
            task.wait(0.2)
            RemoteEvent:FireServer("PlaceBest")
        end

        -- Задержка перед следующей итерацией цикла (можно настроить под скорость анимации в игре)
        task.wait(0.5)
    end
end)
