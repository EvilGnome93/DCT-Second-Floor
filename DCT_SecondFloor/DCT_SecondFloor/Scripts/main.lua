local ModName = "DCT_SecondFloor"
local DCT = require("DCTHelpers")
local Floors = require("floors")
local Locations = require("locations")

local okConfig, Config = pcall(require, "config")
if not okConfig or type(Config) ~= "table" then Config = {} end
Floors.PriceShare = tonumber(Config.PriceShare) or Floors.PriceShare
Floors.ShieldShare = tonumber(Config.ShieldPriceShare) or Floors.ShieldShare
Floors.Init({ NeighbourRules = Config.NeighbourRules == true })

local function Log(Message) print(string.format("[%s] %s\n", ModName, tostring(Message))) end

local function Report(Ok, Message)
    if Message == nil then return end
    Log(Message)
    DCT.Toast(tostring(Message), Ok == false and DCT.UIState.Warn or DCT.UIState.Ok)
end

local function Run(Fn)
    local Ok, Err = pcall(Fn)
    if not Ok then Log("error: " .. tostring(Err)) end
end

local function Settling()
    local Ready = DCT.Settled(12)
    return DCT.InGame() and not Ready
end

RegisterKeyBind(Key.LEFT_MOUSE_BUTTON, function()
    ExecuteInGameThread(function()
        if Locations.IsShown() then Run(function() Locations.Click(Report) end) end
    end)
end)

DCT.GameLoop(200, function() if not Settling() then Run(Locations.Tick) end end, ModName)
DCT.GameLoop(300, function() if not Settling() then Run(Floors.WatchBuild) end end, ModName)
DCT.GameLoop(1000, function() if not Settling() then Run(Floors.Tick) end end, ModName)

RegisterInitGameStatePostHook(function()
    DCT.Unsettle()
    Locations.OnWorldChanged()
    Floors.OnWorldChanged()
end)

Log("loaded: buy the second floor on the Locations page (Company menu)")
