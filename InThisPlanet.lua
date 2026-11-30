local TABS = {
    {
        Name = "Farm",
        Buttons = {
            { Name = "Auto Farm", Callback = function()
                print("Включён автофарм")
            end },
            { Name = "Stop", Callback = function()
                print("Стоп")
            end },
        }
    },
    {
        Name = "Visuals",
        Buttons = {
            { Name = "Fullbright", Callback = function()
                game:GetService("Lighting").Brightness = 3
            end },
        }
    },
}