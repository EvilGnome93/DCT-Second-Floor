    
                                                                                              
                                                                                               
                                                                                                 
                                                                                           

                                                                                                
                                                                                                
                                                                                         
                                                                                                                                                                
                                                                                            
                                    
  

local ModName = "DCT_SecondFloor"
local DCT = require("DCTHelpers")

                                                                                          
if DCT.LauncherCopyInstalled(ModName) then
    print(string.format("[%s] not started: this mod is also installed through the DCT Launcher (DCTMods), which runs it\n", ModName))
    return
end

                                                                                                        
for _, Name in ipairs(DCT.CopyOldData({ "DCT_SecondFloor.floor.txt", "DCT_SecondFloor.floorlook.txt",
    "DCT_SecondFloor.floor.lights.txt", "DCT_SecondFloor.floor.rules.txt", "DCT_SecondFloor.floor.rings.txt",
    "DCT_SecondFloor.floor.sockets.txt" })) do
    print(string.format("[%s] copied %s over from ue4ss\\Mods\n", ModName, Name))
end

local Floors = require("floors")
local Locations = require("locations")
local Debug = require("debuglog")
local Cables = require("cables")

                                                                                                   
local Config = DCT.LoadConfig({ PriceShare = 0.5, ShieldPriceShare = 0.25, NeighbourRules = true, CablesOnStairs = true, FloorSockets = true, DebugLog = true })
Floors.PriceShare = tonumber(Config.PriceShare) or Floors.PriceShare
Floors.ShieldShare = tonumber(Config.ShieldPriceShare) or Floors.ShieldShare
Floors.Init({ NeighbourRules = Config.NeighbourRules == true, FloorSockets = Config.FloorSockets ~= false })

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
Cables.Init(Log, Config.CablesOnStairs ~= false)
Cables.InitSockets(Config.FloorSockets ~= false, Report, DCT.IsHost, Floors.LookMaterial)
DCT.GameLoop(1000, function() if not Settling() then Run(function() Cables.Tick(Floors.Stairs()) end) end end, ModName)

                                                                                        
local DebugOn = Config.DebugLog ~= false and Debug.Start(Log)
if DebugOn then
    DCT.GameLoop(5000, function() Run(Debug.Copy) end, ModName)
    DCT.GameLoop(100, function() Run(Debug.WatchMovement) Run(Debug.WatchCables) end, ModName)
    Debug.HookCables()
    RegisterKeyBind(Key.F10, { ModifierKey.CONTROL }, function()
        ExecuteInGameThread(function() Run(Debug.Mark) end)
    end)
end

                                                                       
RegisterInitGameStatePostHook(function()
    DCT.Unsettle()
    Locations.OnWorldChanged()
    Floors.OnWorldChanged()
    Cables.OnWorldChanged()
    if DebugOn then Debug.OnWorldChanged() end
end)

Log("loaded: buy the second floor on the Locations page (Company menu)")
