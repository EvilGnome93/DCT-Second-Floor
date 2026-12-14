    
                                                                                              
                                                                                                   
                                                 

                                                                                                  
                                                                                                 
                                                                   
                                                                                                 
                                                                                
                                                                                              
                               
                                                                                                
                                                                                     
                                                                                                
                                                                                               
                                                                                                
                                                                  
                                                                                                 
                                    
  

local DCT = require("DCTHelpers")

local Debug = {}
local FileName = "DCT debug log.txt"
local BeforeName = "DCT debug log (game before).txt"
local MaxBytes = 20 * 1024 * 1024                           

local Log = function() end
local State = { Out = nil, Where = nil, Sources = {}, Written = 0, Full = false, Marks = 0, Seen = nil }
local Move = { Last = nil, Pawn = nil, Window = 0, Told = 0, NextReport = 0 }

local function Valid(Object) return Object ~= nil and Object:IsValid() end
local function Try(Fn)
    local Ok, Value = pcall(Fn)
    if Ok then return Value end
    return nil
end

local function Exists(Path)
    local File = io.open(Path, "rb")
    if File then File:close() return true end
    return false
end

local function Append(Text)
    if State.Out == nil or State.Full then return false end
    local File = io.open(State.Out, "ab")
    if not File then return false end
    File:write(Text)
    File:close()
    State.Written = State.Written + #Text
    if State.Written > MaxBytes then
        State.Full = true
        File = io.open(State.Out, "ab")
        if File then
            File:write("\r\n==== the copy stops here: it reached 20 MB ====\r\n")
            File:close()
        end
    end
    return true
end

                                                                                    

                                                                                                
                                                                                                  
local function Choose()
    local Dirs = {}
    local OneDrive, Home = os.getenv("OneDrive"), os.getenv("USERPROFILE")
    if OneDrive and OneDrive ~= "" then Dirs[#Dirs + 1] = { Path = OneDrive .. "\\Documents\\", Short = "Documents\\" } end
    if Home and Home ~= "" then Dirs[#Dirs + 1] = { Path = Home .. "\\Documents\\", Short = "Documents\\" } end
    Dirs[#Dirs + 1] = { Path = DCT.DataDir(), Short = nil }
    for _, Dir in ipairs(Dirs) do
        local Path = Dir.Path .. FileName
        if Exists(Path) then
                                                      
            os.remove(Dir.Path .. BeforeName)
            local Moved = os.rename(Path, Dir.Path .. BeforeName)
            local File = io.open(Path, Moved and "wb" or "ab")
            if File then
                File:close()
                return Path, (Dir.Short or Dir.Path) .. FileName
            end
        else
            local File = io.open(Path, "wb")
            if File then
                File:close()
                return Path, (Dir.Short or Dir.Path) .. FileName
            end
        end
    end
    return nil
end

                                                                                           
                                                                       
local function FindUE4SSLog()
    local Data = DCT.DataDir()
    for _, Path in ipairs({ Data .. "..\\UE4SS.log", Data .. "..\\AITycoon\\Binaries\\Win64\\ue4ss\\UE4SS.log",
        "ue4ss\\UE4SS.log", "UE4SS.log" }) do
        if Exists(Path) then return Path end
    end
    return nil
end

local function FindHitchLog()
    local Local = os.getenv("LOCALAPPDATA")
    if Local == nil or Local == "" then return nil end
    local Path = Local .. "\\AITycoon\\Saved\\Logs\\DCTHitches.log"
    return Exists(Path) and Path or nil
end

                                                                                                 
                                                                                                 
local function HitchStart(Path)
    local File = io.open(Path, "rb")
    if not File then return 0 end
    local Size = File:seek("end") or 0
    local From = math.max(0, Size - 65536)
    File:seek("set", From)
    local Tail = File:read("a") or ""
    File:close()
    local At, Stamp = nil, nil
    for Position, Y, Mo, D, H, Mi, S in Tail:gmatch("()# session (%d+)%-(%d+)%-(%d+)T(%d+):(%d+):(%d+)") do
        At, Stamp = Position, { year = tonumber(Y), month = tonumber(Mo), day = tonumber(D),
            hour = tonumber(H), min = tonumber(Mi), sec = tonumber(S) }
    end
    if At == nil then return Size end
                                                          
    local Age = os.time(os.date("!*t")) - os.time(Stamp)
    if Age < 0 or Age > 600 then return Size end
    return From + At - 1
end

                                                                           

                                                                                    
local function NewLines(Source)
    local File = io.open(Source.Path, "rb")
    if not File then return nil end
    local Size = File:seek("end")
    if Size == nil then File:close() return nil end
    if Size < Source.Offset then Source.Offset = 0 end                          
    if Size == Source.Offset then File:close() return nil end
    File:seek("set", Source.Offset)
    local Text = File:read(math.min(Size - Source.Offset, 4 * 1024 * 1024)) or ""
    File:close()
    local Cut = Text:match("^.*()\n")
    if Cut == nil then return nil end
    Text = Text:sub(1, Cut)
    Source.Offset = Source.Offset + #Text
    return Text
end

                                                                        
function Debug.Copy()
    if State.Out == nil or State.Full then return end
    for _, Source in ipairs(State.Sources) do
        local Text = NewLines(Source)
        if Text ~= nil then
            if Source.Prefix then
                Text = Text:gsub("([^\n]*\n)", function(Line)
                    if Line:match("^%s*$") then return Line end
                    return Source.Prefix .. Line
                end)
            end
            Append(Text)
        end
    end
                                     
    if DCT.InGame() then
        local GameState = Try(function() return DCT.GetGameState() end)
        local Address = GameState and Try(function() return GameState:GetAddress() end)
        if Address ~= nil and Address ~= State.Seen then
            State.Seen = Address
            local Name = Try(function() return DCT.GetPlayerController().PlayerState:GetPlayerName():ToString() end) or "?"
            Log(string.format("debug log: in a game as %s, %s", Name, DCT.IsHost() and "the host" or "in someone else's game"))
        end
    end
end

                                             
function Debug.Mark()
    if State.Out == nil then
        DCT.Toast("Debug log: no file could be written (see UE4SS.log)", DCT.UIState.Warn)
        return
    end
    Debug.Copy()
    State.Marks = State.Marks + 1
    Append(string.format("\r\n>>>>>>>>>> %s  MARK %d: the player pressed Ctrl+F10 here <<<<<<<<<<\r\n\r\n",
        os.date("%H:%M:%S"), State.Marks))
    Log(string.format("debug log: mark %d (Ctrl+F10)", State.Marks))
    DCT.Toast(string.format("Debug log: mark %d saved in %s", State.Marks, State.Where), DCT.UIState.Ok)
end

                                                                                                     

local Mobility = { [0] = "static", [1] = "stationary", [2] = "movable" }
local function BaseText(Pawn)
    local Base = Try(function() return Pawn:GetMovementBase() end)
    if not Valid(Base) then return "nothing (in the air)" end
    local Name = Try(function() return Base:GetFName():ToString() end) or "?"
    local Owner = Try(function() return Base:GetOwner():GetFName():ToString() end) or "?"
    return string.format("%s of %s (%s)", Name, Owner, Mobility[Try(function() return Base.Mobility end)] or "?")
end

                                                                                               
                                                                                               
function Debug.WatchMovement()
    if State.Out == nil or DCT.IsHost() or not DCT.InGame() then Move.Last = nil return end
    local Pawn = DCT.GetPawn()
    if not Valid(Pawn) then Move.Last = nil return end
    local Where = Try(function() return Pawn:K2_GetActorLocation() end)
    if Where == nil then return end
    local Now = os.clock()
    local Here = { X = Where.X, Y = Where.Y, Z = Where.Z, At = Now }
    local Address = Pawn:GetAddress()
    local Last = Move.Pawn == Address and Move.Last or nil
    Move.Pawn, Move.Last = Address, Here
    if Last ~= nil then
        local Gap = Now - Last.At
        local Distance = math.sqrt((Here.X - Last.X) ^ 2 + (Here.Y - Last.Y) ^ 2 + (Here.Z - Last.Z) ^ 2)
        if Gap > 0 and Distance > 100 and Distance / Gap > 1500 then
            Move.Window = Move.Window + 1
            if Move.Told < 20 then
                Move.Told = Move.Told + 1
                Log(string.format("co-op check: your character jumped %.1f m in %.2f s, from (%.0f, %.0f, %.0f) to (%.0f, %.0f, %.0f), standing on %s",
                    Distance / 100, Gap, Last.X, Last.Y, Last.Z, Here.X, Here.Y, Here.Z, BaseText(Pawn)))
            end
        end
    end
    if Now >= Move.NextReport then
        Move.NextReport = Now + 30
        local Ping = Try(function() return DCT.GetPlayerController().PlayerState:GetPingInMilliseconds() end)
        Log(string.format("co-op check: ping %s, at (%.0f, %.0f, %.0f) standing on %s, %d jump(s) in the last 30 s",
            Ping and string.format("%.0f ms", Ping) or "?", Here.X, Here.Y, Here.Z, BaseText(Pawn), Move.Window))
        Move.Window = 0
    end
end

                                                                                      
                                                                                             

local Kinds = { [0] = "power", "air", "network", "water", "drain", "medium-voltage", "high-voltage" }
local Results = { [0] = "Ok", "NotFound", "NoCable", "NotAllowed", "LockedByOther", "Stale", "TooManyPoints", "BadPoint",
    "OutOfReach", "PointBlocked", "NoWay", "SearchLimit", "TooLong", "FoldsBack", "NoChange", "ShelfFull", "NoShelf" }
local UpZ = 365                                                                        
local Cable = { Source = nil, Points = 0, Told = 0, Max = 200, CheckAt = nil, Last = nil, ScreenAt = 0, Screen = nil, Aimed = nil }
local Messages = { Told = 0, Max = 150, Last = nil, LastAt = -100 }

local function Floor(Z) return Z == nil and "?" or (Z >= UpZ and "upstairs" or "downstairs") end
local function ZOf(Actor) return Try(function() return Actor:K2_GetActorLocation().Z end) end
local function NameOf(Actor)
    if not Valid(Actor) then return "nothing" end
    for _, Field in ipairs({ "CustomName", "CustomRackName", "RackName", "DeviceName" }) do
        local Text = Try(function() return Actor[Field]:ToString() end)
        if type(Text) == "string" and Text ~= "" then return Text end
    end
    return Try(function() return Actor:GetClass():GetFName():ToString() end) or "?"
end
local function Say(Text)
    if Cable.Told >= Cable.Max then return end
    Cable.Told = Cable.Told + 1
    Log("cables: " .. Text)
end

                                                                                                 
                                                                                           
                                                                              
                                                                  
local RackLines = { { "power", "PowerSource" }, { "air", "CoolingSource" }, { "network", "DataSource" } }
local function Links(Source)
    local Between, From, Count = {}, {}, 0
    for _, Rack in ipairs(FindAllOf("DCTServerRack") or {}) do
        local RZ = Valid(Rack) and ZOf(Rack) or nil
        for _, R in ipairs(RackLines) do
            local Src = Valid(Rack) and Try(function() return Rack[R[2]] end) or nil
            if Valid(Src) then
                Count = Count + 1
                local SZ = ZOf(Src)
                local Line = string.format("%s cable %s (%s) -> %s (%s)", R[1], NameOf(Src), Floor(SZ), NameOf(Rack), Floor(RZ))
                if SZ and RZ and Floor(SZ) ~= Floor(RZ) then Between[#Between + 1] = Line end
                if Source and Src:GetAddress() == Source then From[#From + 1] = Line end
            end
        end
    end
    for _, Box in ipairs(FindAllOf("DCTDistributor") or {}) do
        local Src = Valid(Box) and Try(function() return Box.InputSource end) or nil
        if Valid(Src) then
            Count = Count + 1
            local SZ, BZ = ZOf(Src), ZOf(Box)
            local Line = string.format("%s cable %s (%s) -> %s (%s)", Kinds[Try(function() return Box.Kind end)] or "input",
                NameOf(Src), Floor(SZ), NameOf(Box), Floor(BZ))
            if SZ and BZ and Floor(SZ) ~= Floor(BZ) then Between[#Between + 1] = Line end
            if Source and Src:GetAddress() == Source then From[#From + 1] = Line end
        end
    end
    for _, Comp in ipairs(FindAllOf("DCTCableInputsComponent") or {}) do
        local Owner = Try(function() return Comp:GetOwner() end)
        local OZ = Valid(Owner) and ZOf(Owner) or nil
        pcall(function()
            local Kept = Comp.States                                      
            Kept:ForEach(function(_, Element)
                local S = Element:get()
                local Src = S.Source
                if not Valid(Src) then return end
                Count = Count + 1
                local SZ = ZOf(Src)
                local Line = string.format("%s cable %s (%s) -> %s (%s)", Kinds[S.Kind] or tostring(S.Kind),
                    NameOf(Src), Floor(SZ), NameOf(Owner), Floor(OZ))
                if SZ and OZ and Floor(SZ) ~= Floor(OZ) then Between[#Between + 1] = Line end
                if Source and Src:GetAddress() == Source then From[#From + 1] = Line end
            end)
        end)
    end
    return Between, From, Count
end

                                                                                                 
                                                                                               
                                                             
local Screen = { Hud = nil, Prompt = nil }
local Cards = {
    { Label = "cable card", Field = "CableCard", Texts = { "TitleText", "RouteText", "StatusText" } },
    { Label = "aim card", Field = "AimCard", Texts = { "NameText", "DetailText", "HintText", "MathText", "ReasonText" } },
    { Label = "prompt", Texts = { "ActionText", "ObjectText" } },
}
local function Shown(W) return Valid(W) and Try(function() return W:IsVisible() end) ~= false end
local function ScreenText()
    if not Valid(Screen.Hud) then Screen.Hud = FindFirstOf("DCTHUDWidget") end
    if not Valid(Screen.Prompt) then Screen.Prompt = FindFirstOf("DCTInteractionPromptWidget") end
    local Parts = {}
    for _, C in ipairs(Cards) do
        local W = C.Field and Valid(Screen.Hud) and Try(function() return Screen.Hud[C.Field] end) or (not C.Field and Screen.Prompt) or nil
        if Shown(W) then
            local Bits = {}
            for _, F in ipairs(C.Texts) do
                local TB = Try(function() return W[F] end)
                local S = Shown(TB) and Try(function() return TB:GetText():ToString() end)
                if type(S) == "string" and S ~= "" then
                    Bits[#Bits + 1] = string.format('%s "%s"', F:gsub("Text$", ""):lower(), (S:gsub("[\r\n]+", " / ")))
                end
            end
            if #Bits > 0 then Parts[#Parts + 1] = C.Label .. ": " .. table.concat(Bits, ", ") end
        end
    end
    return table.concat(Parts, " | ")
end

                                                                                
function Debug.WatchCables()
    if Cable.Told >= Cable.Max or not DCT.InGame() then return end
    local Pawn = DCT.GetPawn()
    if not Valid(Pawn) then return end
    local Source = Try(function() return Pawn.CarriedCableSource end)
    if Valid(Source) then
        local Address = Source:GetAddress()
        if Cable.Source ~= Address then
            local SZ = ZOf(Source)
            Cable.Source, Cable.Points, Cable.CheckAt = Address, 0, nil
            Cable.Last = { Address = Address, Name = NameOf(Source), Floor = Floor(SZ),
                Kind = Kinds[Try(function() return Source.Kind end)] or "?" }
            Say(string.format("took a %s cable at %s (%s, z %.0f)", Cable.Last.Kind, Cable.Last.Name, Cable.Last.Floor, SZ or -1))
        end
        local N = Try(function() return Pawn.CarriedCablePoints:GetArrayNum() end) or 0
        if N > Cable.Points then
            local P = Try(function() return Pawn.CarriedCablePoints[N] end)
            Say(P and string.format("pinned point %d at (%.0f, %.0f, %.0f), %s", N, P.X, P.Y, P.Z, Floor(P.Z))
                or string.format("pinned point %d", N))
        elseif N < Cable.Points then
            Say(string.format("took a point back (%d left)", N))
        end
        Cable.Points = N
        if os.clock() >= Cable.ScreenAt then                                                               
            Cable.ScreenAt = os.clock() + 1
            local Text = ScreenText()
            if Text ~= "" and Text ~= Cable.Screen then Say("on screen: " .. Text) end
            Cable.Screen = Text
        end
        return
    end
    if Cable.Source ~= nil then
        Cable.Source = nil
        local Pos = Try(function() return Pawn:K2_GetActorLocation() end)
        Say(string.format("put the %s cable from %s down (standing %s)", Cable.Last.Kind, Cable.Last.Name, Floor(Pos and Pos.Z)))
        Cable.CheckAt = os.clock() + 1.5
        Cable.Screen, Cable.Aimed = nil, nil
        return
    end
    if Cable.CheckAt and os.clock() >= Cable.CheckAt then
        Cable.CheckAt = nil
        local Between, From, Count = Links(Cable.Last.Address)
        Say(string.format("plugged in from %s now: %s", Cable.Last.Name, #From > 0 and table.concat(From, "; ") or "none"))
        Say(string.format("cables linking the two floors: %d of %d%s", #Between, Count,
            #Between > 0 and (": " .. table.concat(Between, "; ", 1, math.min(#Between, 8))) or ""))
    end
end

                                                                      
function Debug.HookCables()
    local Ok, Err = pcall(RegisterHook, "/Script/AITycoon.DCTPlayerController:ClientShowToast", function(_, _, _, Text)
        if Messages.Told >= Messages.Max then return end
        local T = Try(function() return Text:get():ToString() end)
        if not T or T == "" or (T == Messages.Last and os.clock() - Messages.LastAt < 3) then return end
        Messages.Last, Messages.LastAt, Messages.Told = T, os.clock(), Messages.Told + 1
        Log("game message: " .. T)
    end, function() end)
    if not Ok then Log("debug log: couldn't listen for the game's messages (" .. tostring(Err) .. ")") end
    Ok, Err = pcall(RegisterHook, "/Script/AITycoon.DCTPlayerController:ClientCableEditResult", function(_, Target, Kind, _, Result, Report)
        local R = Try(function() return Result:get() end)
        local Rep = Try(function() return Report:get() end)
        local T = Try(function() return Target:get() end)
        Say(string.format("the game answered a cable edit: %s (%s cable into %s, %s; planned %s of at most %s)",
            Results[R] or tostring(R), Kinds[Try(function() return Kind:get() end)] or "?", NameOf(T), Floor(Valid(T) and ZOf(T) or nil),
            tostring(Rep and Try(function() return Rep.PlannedLength end)), tostring(Rep and Try(function() return Rep.MaxLength end))))
    end, function() end)
    if not Ok then Log("debug log: couldn't listen for cable edits (" .. tostring(Err) .. ")") end
                                                                                                
    Ok, Err = pcall(RegisterHook, "/Script/AITycoon.DCTCharacter:ServerSetAimedCablePort", function(_, Port)
        if Cable.Source == nil then return end
        local P = Try(function() return Port:get() end)
        local Owner = Valid(P) and Try(function() return P:GetOwner() end) or nil
        local Text = Valid(Owner) and string.format("aiming at a socket of %s (%s)", NameOf(Owner), Floor(ZOf(Owner))) or "aiming at no socket"
        if Text ~= Cable.Aimed then
            Cable.Aimed = Text
            Say(Text)
        end
    end, function() end)
    if not Ok then Log("debug log: couldn't listen for the socket aimed at (" .. tostring(Err) .. ")") end
end

function Debug.OnWorldChanged()
    Move.Last, Move.Pawn, Move.NextReport = nil, nil, 0
    Cable.Source, Cable.Points, Cable.CheckAt = nil, 0, nil
    pcall(Debug.Copy)
end

                                                                         

                                                                                                  
function Debug.Start(LogFn)
    Log = LogFn or Log
    local Out, Where = Choose()
    if Out == nil then
        Log("debug log: couldn't write a file in Documents or next to the mods, so there is no debug log")
        return false
    end
    State.Out, State.Where = Out, Where
    local UE4SSLog, HitchLog = FindUE4SSLog(), FindHitchLog()
    State.Sources = {}
    if UE4SSLog then State.Sources[#State.Sources + 1] = { Path = UE4SSLog, Offset = 0 } end
    if HitchLog then State.Sources[#State.Sources + 1] = { Path = HitchLog, Offset = HitchStart(HitchLog), Prefix = "[game hitch] " } end
    Append(table.concat({
        "==== DCT debug log (made by the DCT_SecondFloor mod) ====",
        "Send this file to whoever asked for it. It has this game's UE4SS.log (what the mods did) and the",
        "game's own stutter log (lines starting [game hitch], times in UTC). Nothing was sent anywhere.",
        "Game started " .. os.date("%Y-%m-%d %H:%M:%S") .. " (this PC's time).",
        "UE4SS.log: " .. (UE4SSLog and "found" or "not found") .. ". Hitch log: " .. (HitchLog and "found" or "not found") .. ".",
        "Lines with MARK are where the player pressed Ctrl+F10.",
        "==========================================================", "", "" }, "\r\n"))
    Log(string.format("debug log: this game's log is copied to %s (Ctrl+F10 marks a moment)", Where))
    Debug.Copy()
    return true
end

return Debug
