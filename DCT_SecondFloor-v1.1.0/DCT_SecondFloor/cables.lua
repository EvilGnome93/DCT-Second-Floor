    
                                                                                                
                                                     

                                                                                                 
                                                                                                  
                                                                                                 
                                                                                                  
                                                                                                  
                                                                                               
                                    

                                                                                                  
                                                                                                  
                                                                                               
                                                                                              
                                                                                                  
                                                                                        

                                                                                                 
                                                                                                
                                                                                                  
                                                   

                                                                                                  
                                                                                                 
                                                                                       
                                                                                                 
                                                                                               
                                                                                                  
                                                                 
  

local Cables = { On = true }

local Lift = 5                                                                                
local FloorLane = 7                                                   
local Beside = 75                                                                        
local InFront = 60                                           
local Beyond = 100                                    
local Approach = 25                                                      

                                                                                             

                                                                                                 
                                             
local function Nose(S, T)
    local Rise = S.Height / S.Steps
    if T <= 0 then return Rise end
    return math.min(S.Height, Rise * (T + S.Tread) / S.Tread)
end
Cables.Nose = Nose

                                                                                               
                                                                                             
                                                                            
function Cables.Drape(Points, S, SourceUp, ConsumerUp)
    local N = #Points
    if SourceUp == ConsumerUp then return nil, "both ends on one floor" end
    if N < 4 then return nil, "too few points" end
                                                                                               
    local Index, L = {}, {}
    for k = 1, N do
        local i = SourceUp and (N + 1 - k) or k
        Index[k] = i
        local T, A = S.ToLocal(Points[i].X, Points[i].Y)
        L[k] = { T = T, A = A }
    end
    local Half = S.Width / 2 + S.Well
                                                                                 
    local function OnStairs(k) return L[k].T >= -1 and L[k].T <= S.Run + S.Tread / 2 and math.abs(L[k].A) <= Half end
    local function Around(k)
        return L[k].T >= -InFront and L[k].T <= S.Run + Beyond and math.abs(L[k].A) <= Half + Beside
    end
                                                                                       
    local First, Last
    for k = 2, N - 1 do
        if OnStairs(k) then
            First = First or k
            Last = k
        end
    end
    if First == nil then return nil, "not laid along the stairs" end
                                                                                                 
    local J = First - 1
    while J > 1 and Around(J) do J = J - 1 end
    local M = Last - J                                                                  
    if M < 2 then return nil, "too few points on the stairs" end
                                                                                              
    local Across = {}
    for k = First, Last do if OnStairs(k) then Across[#Across + 1] = L[k].A end end
    table.sort(Across)
    local Edge = S.Width / 2 - 15
    local Side = math.max(-Edge, math.min(Edge, Across[math.floor((#Across + 1) / 2)]))
    local Base = S.Place.Z or 0
    local Out = {}
    for i = 1, N do Out[i] = { X = Points[i].X, Y = Points[i].Y, Z = Points[i].Z } end
                                                                                                   
    if ConsumerUp then
        for k = 1, J do Out[Index[k]].Z = Base + FloorLane end
    else
        for k = Last + 1, N do Out[Index[k]].Z = Base + S.Height end
    end
                                                                                                
                                                                         
    local Spots = {}
    if M >= 3 then Spots[1] = { T = -Approach, Z = Base + FloorLane } end
    local Count = M - #Spots
    local Top = S.Run - S.Tread
    local OnEdges = Count >= 3 and Count - 1 or Count
    for q = 0, OnEdges - 1 do
        local T = Top * q / (OnEdges - 1)
        Spots[#Spots + 1] = { T = T, Z = Base + Nose(S, T) + Lift }
    end
    if OnEdges < Count then Spots[#Spots + 1] = { T = S.Run, Z = Base + S.Height + Lift } end
    for q, Spot in ipairs(Spots) do
        local X, Y = S.ToWorld(Spot.T, Side)
        local P = Out[Index[J + q]]
        P.X, P.Y, P.Z = X, Y, Spot.Z
    end
    local Moved = 0
    for i = 1, N do
        local A, B = Points[i], Out[i]
        if math.abs(A.X - B.X) > 0.5 or math.abs(A.Y - B.Y) > 0.5 or math.abs(A.Z - B.Z) > 0.5 then Moved = Moved + 1 end
    end
    if Moved == 0 then return nil, "already on the stairs" end
    return Out, { Moved = Moved, OnStairs = M, Count = N }
end

                                                                               

local Log = function() end
local Kinds = { [0] = "power", "air", "network", "water", "drain", "medium-voltage", "high-voltage" }
                                                                                                  
                                                                                      
                           
local RackLines = {
    { Kind = "power", Source = "PowerSource", Points = "PowerCablePoints", Route = "PowerRoute", Outlet = "PowerOutlet" },
    { Kind = "air", Source = "CoolingSource", Points = "CoolingCablePoints", Route = "CoolingRoute", Outlet = "CoolingOutlet" },
    { Kind = "network", Source = "DataSource", Points = "DataCablePoints", Route = "DataRoute", Outlet = "DataOutlet" },
}
local Watch = { Seen = {}, Zs = {}, Lines = 0, MaxLines = 60, Broken = false, Checks = {}, Checked = 0, Avoiding = {}, Told = false }

local function Valid(Object) return Object ~= nil and Object:IsValid() end
local function Try(Fn)
    local Ok, Value = pcall(Fn)
    if Ok then return Value end
    return nil
end

local function Say(Text)
    if Watch.Lines >= Watch.MaxLines then return end
    Watch.Lines = Watch.Lines + 1
    Log("cables: " .. Text)
end

local function NameOf(Actor)
    if not Valid(Actor) then return "nothing" end
    for _, Field in ipairs({ "CustomName", "CustomRackName", "RackName", "DeviceName" }) do
        local Text = Try(function() return Actor[Field]:ToString() end)
        if type(Text) == "string" and Text ~= "" then return Text end
    end
    return Try(function() return Actor:GetClass():GetFName():ToString() end) or "?"
end

                                                                                             
local function IsUp(Actor, S)
    local Address = Try(function() return Actor:GetAddress() end)
    if Address == nil then return nil end
    local Kept = Watch.Zs[Address]
    if Kept == nil or os.clock() - Kept.At > 5 then
        Kept = { Z = Try(function() return Actor:K2_GetActorLocation().Z end), At = os.clock() }
        Watch.Zs[Address] = Kept
    end
    if Kept.Z == nil then return nil end
    return Kept.Z >= (S.Place.Z or 0) + S.Height - 60
end

local function Read(Array)
    local Out = {}
    for i = 1, Array:GetArrayNum() do
        local V = Array[i]
        Out[i] = { X = V.X, Y = V.Y, Z = V.Z }
    end
    return Out
end

local function Same(A, B)
    if #A ~= #B then return false end
    for i = 1, #A do
        if math.abs(A[i].X - B[i].X) > 0.1 or math.abs(A[i].Y - B[i].Y) > 0.1 or math.abs(A[i].Z - B[i].Z) > 0.1 then return false end
    end
    return true
end

local function Signature(Points)
    local Parts = { #Points }
    for _, P in ipairs(Points) do Parts[#Parts + 1] = string.format("%.0f,%.0f,%.0f", P.X, P.Y, P.Z) end
    return table.concat(Parts, ";")
end

                                                                                 
local function Write(Array, Points)
    for i, P in ipairs(Points) do
        local V = Array[i]
        V.X, V.Y, V.Z = P.X, P.Y, P.Z
    end
    if Same(Read(Array), Points) then return true, "point by point" end
                                              
    for i, P in ipairs(Points) do Array[i] = { X = P.X, Y = P.Y, Z = P.Z } end
    if Same(Read(Array), Points) then return true, "as whole points" end
    return false
end

                                                                                                  
local function DrawnZ(Tube)
    local Origin, Extent = {}, {}
    local Lib = Try(function() return require("UEHelpers").GetKismetSystemLibrary() end)
    if Lib == nil or not Valid(Tube) then return nil end
    local Ok = pcall(function() Lib:GetComponentBounds(Tube, Origin, Extent, {}) end)
    if not Ok or type(Extent.Z) ~= "number" then return nil end
    return Origin.Z - Extent.Z, Origin.Z + Extent.Z
end

                                                                            
local function CheckDrawn()
    for i = #Watch.Checks, 1, -1 do
        local C = Watch.Checks[i]
        if os.clock() >= C.At then
            table.remove(Watch.Checks, i)
            if Watch.Checked < 12 then
                Watch.Checked = Watch.Checked + 1
                local Low, High = DrawnZ(Try(C.Tube))
                Say(string.format("%s: the game draws it from z %s to z %s (its points go from z %.0f to %.0f)", C.Line,
                    Low and string.format("%.0f", Low) or "?", High and string.format("%.0f", High) or "?", C.Low, C.High))
            end
        end
    end
end

                                                                                              
                                                                                    
                                                            
local function Avoid(Key, Route, On)
    if On and not Watch.Avoiding[Key] then return true, false end
    local R = Route and Try(Route) or nil
    if not Valid(R) then return false, false end
    local Now = Try(function() return R.bAvoidObstacles end)
    if Now == nil then return false, false end
    Watch.Avoiding[Key] = (not On) or nil
    if Now == On then return true, false end
    if not On and not Watch.Told then
        Watch.Told = true
        local Bits = {}
        for _, F in ipairs({ "bAvoidObstacles", "ObstacleClearance", "ObstacleCheckHeight", "SocketClearance", "BendRadius", "SearchMargin" }) do
            local V = Try(function() return R[F] end)
            Bits[#Bits + 1] = F .. " " .. (type(V) == "number" and string.format("%.1f", V) or tostring(V))
        end
        Say("a drawn cable's settings: " .. table.concat(Bits, ", "))
    end
    if not pcall(function() R.bAvoidObstacles = On end) then return false, false end
    local Ok = Try(function() return R.bAvoidObstacles end) == On
    return Ok, Ok
end

                                                                                            
                                                                                                
                    
local function Handle(S, Key, Kind, Array, Source, Consumer, Redraw, Route)
    local Tube = Route and function() return Route().Tube end or nil
    if Watch.Broken then return end
    local SourceUp, ConsumerUp = IsUp(Source, S), IsUp(Consumer, S)
    if SourceUp == nil or ConsumerUp == nil or SourceUp == ConsumerUp then return end
    local Points = Read(Array)
    local Sig = Signature(Points)
    if Watch.Seen[Key] == Sig then return end
    Watch.Seen[Key] = Sig
    local Line = string.format("the %s cable from %s (%s) to %s (%s)", Kind, NameOf(Source),
        SourceUp and "upstairs" or "downstairs", NameOf(Consumer), ConsumerUp and "upstairs" or "downstairs")
    local New, Done = Cables.Drape(Points, S, SourceUp, ConsumerUp)
    if New == nil then
        Say(Line .. ": left as the game laid it (" .. Done .. ")")
        local _, Changed = Avoid(Key, Route, Done ~= "already on the stairs")
        if Changed then
            pcall(Redraw)
            Say(Line .. ": " .. (Done == "already on the stairs" and "its drawn cable no longer goes around the steps"
                or "its drawn cable goes around obstacles again"))
        end
        if Done == "already on the stairs" and Tube then                                          
            local Low, High = math.huge, -math.huge
            for _, P in ipairs(Points) do Low, High = math.min(Low, P.Z), math.max(High, P.Z) end
            Watch.Checks[#Watch.Checks + 1] = { At = os.clock() + 1, Tube = Tube, Line = Line, Low = Low, High = High }
        end
        return
    end
    local Ok, Written, How = pcall(Write, Array, New)
    if not Ok or not Written then
        Watch.Broken = true
        Say(Line .. ": couldn't move its points (" .. tostring(Ok and "the game kept the old ones" or Written) .. "), so cables stay as the game lays them")
        return
    end
    Watch.Seen[Key] = Signature(Read(Array))
    local NoAvoid = Avoid(Key, Route, false)
    local Drawn = pcall(Redraw)
    Try(function() Consumer:FlushNetDormancy() end)
    Say(string.format("%s: laid onto the stairs (%d of %d points moved, %d on the stairs; written %s%s%s)",
        Line, Done.Moved, Done.Count, Done.OnStairs, tostring(How), Drawn and "" or "; couldn't have it drawn again",
        Route and (NoAvoid and "; its drawn cable no longer goes around the steps" or "; couldn't stop its drawn cable going around the steps") or ""))
    if Tube then
        local Low, High = math.huge, -math.huge
        for _, P in ipairs(New) do Low, High = math.min(Low, P.Z), math.max(High, P.Z) end
        Watch.Checks[#Watch.Checks + 1] = { At = os.clock() + 1, Tube = Tube, Line = Line, Low = Low, High = High }
    end
end

                                                                                 
    
                                                                                             

                                                                                              
                                                                                                  
                                                                                                
                                                                                             
                                                                                             
                                                                                              
                                                                                                
                                                                                               
                                                                                                
                                                                                              
                    

                                                                                                
                                                                                                 
                                                                                               
                                                                                               
                                                                                                 
                                                                                                  

                                                                                                   
                                                                                                   
                                                                                                 
                                                                                              
  

                                                                                       
local SocketLookOk, SocketLook = pcall(require, "socketlook")
if not SocketLookOk or type(SocketLook) ~= "table" then
    SocketLook = { Update = function() end, Clear = function() end, Log = function() end }
end

local Reach = 200                                                                 
local Out = 22                                                                            
local PlateGap = 1                                               
local PlateDeep = 8                                                                    
local NearWall = 60                                                                            
local Sock = { On = true, Links = {}, Told = {}, Checks = {}, Failed = {}, Next = {}, Joined = {}, Lines = 0, MaxLines = 80,
    Report = function() end, IsHost = function() return true end, Material = function() return nil end }

local function SaySocket(Text)
    if Sock.Lines >= Sock.MaxLines then return end
    Sock.Lines = Sock.Lines + 1
    Log("floor sockets: " .. Text)
end

                                                                                              
                                                                                               
                                                                                                  
                                                                                             
                                                                
function Cables.Riser(From, To, FromUp, S, Duct)
    local Base = S.Place.Z or 0
    local Low, High = Base + FloorLane, Base + S.Height
    local Lower, Upper = From, To
    if FromUp then Lower, Upper = To, From end
    local RX, RY = Lower.X + Lower.DX * Out, Lower.Y + Lower.DY * Out
    if Duct then RX, RY = Duct.X, Duct.Y end
    local UX, UY = Upper.X + Upper.DX * Out, Upper.Y + Upper.DY * Out
    if Duct then
                                                                                                 
        local VX, VY = Duct.X - Upper.X, Duct.Y - Upper.Y
        local Len = math.sqrt(VX * VX + VY * VY)
        if Len < 1 or (Upper.DX * VX + Upper.DY * VY) / Len > 0.7 then UX, UY = Duct.X, Duct.Y end
    end
    local Pts
    if FromUp then
        Pts = { { X = UX, Y = UY, Z = High }, { X = RX, Y = RY, Z = High }, { X = RX, Y = RY, Z = Low } }
    else
        Pts = { { X = RX, Y = RY, Z = Low }, { X = RX, Y = RY, Z = High }, { X = UX, Y = UY, Z = High } }
    end
    local Clean = { Pts[1] }
    for i = 2, #Pts do
        local A, B = Clean[#Clean], Pts[i]
        if math.abs(A.X - B.X) + math.abs(A.Y - B.Y) + math.abs(A.Z - B.Z) > 1 then Clean[#Clean + 1] = B end
    end
    return Clean
end

local function Where(Actor)
    local L = Try(function() return Actor:K2_GetActorLocation() end)
    if L == nil then return nil end
    return { X = L.X, Y = L.Y, Z = L.Z }
end

local function Flat(A, B) return math.sqrt((A.X - B.X) ^ 2 + (A.Y - B.Y) ^ 2) end

                                                                    
local function FloorOf(Z, S)
    local Base = S.Place.Z or 0
    if Z >= Base + S.Height - 60 then return "up" end
    if Z <= Base + 60 then return "down" end
    return nil
end

local function AddressOf(Object) return Valid(Object) and Object:GetAddress() or nil end

                                                                                              
                                     
local function PortSpot(Port, Machine)
    local M = Where(Machine)
    local P = Valid(Port) and Try(function() return Port:K2_GetComponentLocation() end) or nil
    if P == nil then return M and { X = M.X, Y = M.Y, Z = M.Z, DX = 0, DY = 0 } or nil end
    local DX, DY = P.X - M.X, P.Y - M.Y
    local Len = math.sqrt(DX * DX + DY * DY)
    if Len < 1 then DX, DY = 0, 0 else DX, DY = DX / Len, DY / Len end
    return { X = P.X, Y = P.Y, Z = P.Z, DX = DX, DY = DY }
end

                                                                                                 
                                                                                                  
                                                                                                 
                                                   
                                                                                                    
                                                                                                 
                            
                                                                                             
function Cables.Shape(A, Room)
    local F = A.F
    local Dirs = { { X = F.X, Y = F.Y }, { X = -F.X, Y = -F.Y }, { X = -F.Y, Y = F.X }, { X = F.Y, Y = -F.X } }
    local B0 = A.Box
    local Wall, Gap
    if Room then
        local Gaps = { { (B0.X - B0.EX) - Room.X1, -1, 0 }, { Room.X2 - (B0.X + B0.EX), 1, 0 },
            { (B0.Y - B0.EY) - Room.Y1, 0, -1 }, { Room.Y2 - (B0.Y + B0.EY), 0, 1 } }
        table.sort(Gaps, function(P, Q) return P[1] < Q[1] end)
        Wall, Gap = { X = Gaps[1][2], Y = Gaps[1][3] }, Gaps[1][1]
    end
    local Best, BestToward
    if Wall and Gap <= NearWall then
                                             
        for _, D in ipairs(Dirs) do
            local Toward = D.X * Wall.X + D.Y * Wall.Y
            if Best == nil or Toward > BestToward + 1e-6 then Best, BestToward = D, Toward end
        end
    else
                                                                                                  
        local Scores, Least = {}, math.huge
        for i, D in ipairs(Dirs) do
            local Score = #A.Ports == 0 and 0 or -math.huge
            for _, P in ipairs(A.Ports) do Score = math.max(Score, P.X * D.X + P.Y * D.Y) end
            Scores[i], Least = Score, math.min(Least, Score)
        end
        for i, D in ipairs(Dirs) do
            if Scores[i] <= Least + 3 then
                local Toward = Wall and (D.X * Wall.X + D.Y * Wall.Y) or 0
                if Best == nil or Toward > BestToward + 1e-6 then Best, BestToward = D, Toward end
            end
        end
    end
    local D, B = Best, A.Box
    local Across = { X = -D.Y, Y = D.X }
    local Deep = math.abs(D.X) * B.EX + math.abs(D.Y) * B.EY                                   
    local Wide = math.abs(Across.X) * B.EX + math.abs(Across.Y) * B.EY
    local Along = (B.X - A.X) * D.X + (B.Y - A.Y) * D.Y                                                   
    local Side = (B.X - A.X) * Across.X + (B.Y - A.Y) * Across.Y
    local Back = Along + Deep                                                                    
    local Mid = Back + PlateGap + PlateDeep / 2
    local CX, CY = A.X + D.X * Mid + Across.X * Side, A.Y + D.Y * Mid + Across.Y * Side
    local Top = B.Z + B.EZ
    local High = (math.max(Top - A.Z, 40) + 45) / 2
    return {
        Back = D,
        Plate = { C = { X = CX, Y = CY, Z = A.Z + High }, D = D, Deep = PlateDeep / 2, Wide = math.max(30, Wide + 12), High = High, Top = Top },
        Duct = { X = CX, Y = CY },
    }
end

                                                                    
local function ShapeOf(Actor, S)
    local L = Where(Actor)
    if L == nil then return nil end
    local Fw = Try(function() local V = Actor:GetActorForwardVector() return { X = V.X, Y = V.Y } end) or { X = 1, Y = 0 }
    local Ports = {}
    local function AddPort(Port)
        local P = Valid(Port) and Try(function() return Port:K2_GetComponentLocation() end) or nil
        if P then Ports[#Ports + 1] = { X = P.X - L.X, Y = P.Y - L.Y } end
    end
    AddPort(Try(function() return Actor.InputPort end))
    AddPort(Try(function() return Actor.CablePort end))
    local Outlets = Try(function() return Actor.OutletPorts end)
    for i = 1, Outlets and (Try(function() return Outlets:GetArrayNum() end) or 0) or 0 do AddPort(Try(function() return Outlets[i] end)) end
                                                                             
    local Lib = Try(function() return require("UEHelpers").GetKismetSystemLibrary() end)
    local X1, X2, Y1, Y2, Z1, Z2
    for _, Name in ipairs({ "Body", "ArtMesh" }) do
        local C = Try(function() return Actor[Name] end)
        local O, E = {}, {}
        if Lib and Valid(C) and pcall(function() Lib:GetComponentBounds(C, O, E, {}) end) and type(E.X) == "number" and E.X + E.Y > 1 then
            X1, X2 = math.min(X1 or math.huge, O.X - E.X), math.max(X2 or -math.huge, O.X + E.X)
            Y1, Y2 = math.min(Y1 or math.huge, O.Y - E.Y), math.max(Y2 or -math.huge, O.Y + E.Y)
            Z1, Z2 = math.min(Z1 or math.huge, O.Z - E.Z), math.max(Z2 or -math.huge, O.Z + E.Z)
        end
    end
    local Box
    if X1 then
        Box = { X = (X1 + X2) / 2, Y = (Y1 + Y2) / 2, Z = (Z1 + Z2) / 2, EX = (X2 - X1) / 2, EY = (Y2 - Y1) / 2, EZ = (Z2 - Z1) / 2 }
    else
        local O, E = {}, {}
        if not pcall(function() Actor:GetActorBounds(true, O, E, false) end) or type(E.X) ~= "number" then return nil end
        Box = { X = O.X, Y = O.Y, Z = O.Z, EX = E.X, EY = E.Y, EZ = E.Z }
    end
    return Cables.Shape({ X = L.X, Y = L.Y, Z = L.Z, F = Fw, Ports = Ports, Box = Box }, S.Room)
end

                                                                                           
                                   
local function InUse(Source)
    local Key = AddressOf(Source)
    local Used, Count = {}, 0
    local function Add(From, Outlet)
        if AddressOf(From) == Key then
            Count = Count + 1
            if type(Outlet) == "number" then Used[Outlet] = true end
        end
    end
    for _, Rack in ipairs(FindAllOf("DCTServerRack") or {}) do
        if Valid(Rack) then
            for _, R in ipairs(RackLines) do Add(Try(function() return Rack[R.Source] end), Try(function() return Rack[R.Outlet] end)) end
        end
    end
    for _, Box in ipairs(FindAllOf("DCTDistributor") or {}) do
        if Valid(Box) then Add(Try(function() return Box.InputSource end), Try(function() return Box.InputOutlet end)) end
    end
    for _, Comp in ipairs(FindAllOf("DCTCableInputsComponent") or {}) do
        local States = Valid(Comp) and Try(function() return Comp.States end) or nil
        for i = 1, States and States:GetArrayNum() or 0 do
            local State = States[i]
            Add(Try(function() return State.Source end), Try(function() return State.Outlet end))
        end
    end
    for _, Char in ipairs(FindAllOf("DCTCharacter") or {}) do
        if Valid(Char) then Add(Try(function() return Char.CarriedCableSource end), Try(function() return Char.CarriedOutlet end)) end
    end
    return Used, Count
end

                                                                                          
local function FreeOutlet(Source)
    local Used, Count = InUse(Source)
    local Ports = Try(function() return Source.OutletPorts:GetArrayNum() end) or 0
    local Max = Try(function() return Source.MaxConnections end)
    if Ports > 0 then
        for i = 0, Ports - 1 do
            if not Used[i] then return i, string.format("outlet %d of %d", i + 1, Ports) end
        end
        return nil, string.format("all %d outlet(s) of the one with the cable are in use", Ports)
    end
    if type(Max) ~= "number" or Max <= 0 or Count < Max then
        return -1, string.format("its socket (%d cable(s) out of it before, %s at most)", Count, tostring(Max))
    end
    return nil, string.format("the one with the cable has %d cable(s) out of it already (%d at most)", Count, Max)
end

                                                                                               
local function Feeds(Target, Machine)
    local Key, At = AddressOf(Target), Machine
    for _ = 1, 40 do
        At = Try(function() return At.InputSource end)
        if not Valid(At) then return false end
        if At:GetAddress() == Key then return true end
    end
    return true
end

                                                                                              
                                                                           
local function SetPoints(Array, Points)
    if Array:GetArrayNum() == #Points then
        local Ok, Done, How = pcall(Write, Array, Points)
        if Ok and Done then return true, How end
    end
    pcall(function() Array:Empty() end)
    for i, P in ipairs(Points) do
        local Ok = pcall(function()
            local V = Array[i]
            V.X, V.Y, V.Z = P.X, P.Y, P.Z
        end)
        if not Ok then pcall(function() Array[i] = { X = P.X, Y = P.Y, Z = P.Z } end) end
    end
    if Same(Read(Array), Points) then return true, "as a new list" end
    return false
end

local function Near(A, B, Tol)
    if #A ~= #B then return false end
    for i = 1, #A do
        if math.abs(A[i].X - B[i].X) > Tol or math.abs(A[i].Y - B[i].Y) > Tol or math.abs(A[i].Z - B[i].Z) > Tol then return false end
    end
    return true
end

local function Spot(P) return string.format("(%.0f, %.0f)", P.X, P.Y) end
local function FloorName(Floor) return Floor == "up" and "upstairs" or "downstairs" end

                                                                     
local function Note(Key, Text)
    if Sock.Told[Key] == Text then return end
    Sock.Told[Key] = Text
    SaySocket(Text)
end

local function Describe(R) return string.format("the %s %s at %s", NameOf(R.A), FloorName(R.Floor), Spot(R.At)) end

                                                                                              
                                 
local function Wanted(U, F, Outlet, S)
    local Port = Outlet and Outlet >= 0 and Try(function() return F.A.OutletPorts[Outlet + 1] end)
        or Try(function() return F.A.CablePort end)
    local From = PortSpot(Port, F.A)
    local To = PortSpot(Try(function() return U.A.InputPort end), U.A)
    if From == nil or To == nil then return nil end
    local Lower = F.Floor == "up" and U or F
    local Shape = Lower.Shape or ShapeOf(Lower.A, S)
    return Cables.Riser(From, To, F.Floor == "up", S, Shape and Shape.Duct)
end

                                                                                    
local function Lay(U, Points)
    local Array = U.A.InputCablePoints
    local Ok, Written, How = pcall(SetPoints, Array, Points)
    Avoid(U.Key .. ":input", function() return U.A.InputRoute end, false)
    pcall(function() U.A:OnRep_Input() end)
    pcall(function() U.A:FlushNetDormancy() end)
    pcall(function() U.A:ForceNetUpdate() end)
    return Ok and Written, How
end

                                                          
local function Join(U, F, S, PairKey)
    if Sock.Failed[PairKey] or os.clock() < (Sock.Next[PairKey] or 0) then return end
    Sock.Next[PairKey] = os.clock() + 5
    for _, Char in ipairs(FindAllOf("DCTCharacter") or {}) do
        if Valid(Char) and AddressOf(Try(function() return Char.CarriedInputOwner end)) == U.Key then
            Note(PairKey, Describe(U) .. ": a player is plugging its cable in right now; left alone")
            return
        end
    end
    local Outlet, How = FreeOutlet(F.A)
    if Outlet == nil then
        Note(PairKey, string.format("%s and %s (%.0f cm apart) can't be joined: %s", Describe(U), Describe(F), Flat(U.At, F.At), How))
        return
    end
    local Points = Wanted(U, F, Outlet, S)
    if Points == nil then Note(PairKey, Describe(U) .. ": couldn't find its sockets") return end
    local Ok, Err = pcall(function()
        U.A.InputSource = F.A
        U.A.InputOutlet = Outlet
    end)
    if not Ok or AddressOf(Try(function() return U.A.InputSource end)) ~= F.Key then
        Sock.Failed[PairKey] = true
        SaySocket(string.format("%s: couldn't plug it into %s (%s)", Describe(U), Describe(F), Ok and "the game kept the old value" or tostring(Err)))
        return
    end
    local Laid, Wrote = Lay(U, Points)
    Sock.Links[U.Key] = F.Key
    SaySocket(string.format("joined through the floor: %s now takes its %s from %s, %.0f cm apart, %s; cable straight up through the floor, %d points %s",
        Describe(U), Kinds[U.Kind] or "input", Describe(F), Flat(U.At, F.At), How, #Points,
        Laid and ("written " .. tostring(Wrote)) or "(couldn't write its points)"))
                                                                                                   
                                                            
    local Again = Sock.Joined[PairKey]
    Sock.Joined[PairKey] = true
    Sock.Report(true, Again and string.format("Floor socket: the %s %s is plugged back in through the floor", NameOf(U.A), FloorName(U.Floor))
        or string.format("Floor socket: the %s %s now gets its %s through the floor from the one %s",
        NameOf(U.A), FloorName(U.Floor), Kinds[U.Kind] or "input", FloorName(F.Floor)))
    Sock.Checks[#Sock.Checks + 1] = { At = os.clock() + 3, U = U.A, F = F.A, Line = Describe(U), Stage = 1 }
end

                                                                                   
local function Keep(U, F, S, PairKey)
    Sock.Links[U.Key] = F.Key
    local Points = Wanted(U, F, Try(function() return U.A.InputOutlet end), S)
    if Points == nil then return end
    local Now = Read(U.A.InputCablePoints)
    if Near(Now, Points, 2) then
        local _, Changed = Avoid(U.Key .. ":input", function() return U.A.InputRoute end, false)
        if Changed then pcall(function() U.A:OnRep_Input() end) end
        Note(PairKey, Describe(U) .. " takes its " .. (Kinds[U.Kind] or "input") .. " through the floor from " .. Describe(F))
        return
    end
    if Sock.Failed[PairKey .. ":lay"] then return end
    local Laid, Wrote = Lay(U, Points)
    if not Laid then
        Sock.Failed[PairKey .. ":lay"] = true
        SaySocket(Describe(U) .. ": couldn't put its cable back straight up through the floor; left as the game laid it")
        return
    end
    Note(PairKey, string.format("%s: put its cable back straight up through the floor (the game had it in %d points; written %s)",
        Describe(U), #Now, tostring(Wrote)))
end

                                                                                              
local function CheckJoined()
    for i = #Sock.Checks, 1, -1 do
        local C = Sock.Checks[i]
        if os.clock() >= C.At then
            table.remove(Sock.Checks, i)
            if Valid(C.U) then
                local Live = Try(function() return C.U.bInputLive end)
                local Still = AddressOf(Try(function() return C.U.InputSource end)) == AddressOf(C.F)
                local R = Try(function() return C.U.Runtime end)
                local Num = function(Field) local V = R and Try(function() return R[Field] end) return type(V) == "number" and string.format("%.1f", V) or tostring(V) end
                local Low, High = DrawnZ(Try(function() return C.U.InputRoute.Tube end))
                SaySocket(string.format("%s, %d s after joining: still plugged into the other: %s; input live: %s; demand %s kW, delivered %s kW, live inputs %s; its cable drawn from z %s to z %s",
                    C.Line, C.Stage * 3, tostring(Still), tostring(Live), Num("DemandKW"), Num("DeliveredKW"), Num("LiveInputs"),
                    Low and string.format("%.0f", Low) or "?", High and string.format("%.0f", High) or "?"))
                local SourceLive = Try(function() return C.F.bInputLive end)
                if C.Stage == 1 and Still and Live ~= true and SourceLive == false then
                    SaySocket(C.Line .. ": the one it takes it from has nothing live plugged into it itself")
                elseif C.Stage == 1 and Still and Live ~= true then
                    local Asked = pcall(function() C.U:HandleBuildRegistryChanged() end)
                    pcall(function() C.F:HandleBuildRegistryChanged() end)
                    SaySocket(C.Line .. ": input not live yet; " .. (Asked and "asked the game to look at its machines again" or "couldn't ask the game to look again"))
                    Sock.Checks[#Sock.Checks + 1] = { At = os.clock() + 3, U = C.U, F = C.F, Line = C.Line, Stage = 2 }
                end
            end
        end
    end
end

local function SocketsTick(S)
    Sock.Links = {}
    CheckJoined()
    local List = {}
    for _, A in ipairs(FindAllOf("DCTLineRepeater") or {}) do
        local At = Valid(A) and Where(A) or nil
        local Floor = At and FloorOf(At.Z, S)
        if Floor then
            List[#List + 1] = { A = A, At = At, Floor = Floor, Key = A:GetAddress(), Kind = Try(function() return A.Kind end),
                Source = Try(function() return A.InputSource end) }
        end
    end
                                                             
    for _, R in ipairs(List) do
        local Best, BestD
        for _, O in ipairs(List) do
            if O.Floor ~= R.Floor and O.Kind == R.Kind then
                local D = Flat(R.At, O.At)
                if BestD == nil or D < BestD then Best, BestD = O, D end
            end
        end
        R.Pair, R.PairD = Best, BestD
        if Best and BestD > Reach then
            Note(R.Key .. ":far", string.format("%s: the nearest %s on the other floor is %.1f m away, %.1f m at most to join them",
                Describe(R), NameOf(Best.A), BestD / 100, Reach / 100))
        end
    end
                                         
    local Plates, Ducts = {}, {}
    for _, R in ipairs(List) do
        local O = R.Pair
        if O and R.PairD <= Reach and O.Pair == R then
            R.Shape = ShapeOf(R.A, S)
            if R.Shape then
                local P = R.Shape.Plate
                P.Kind = Kinds[R.Kind] or "power"
                Plates[#Plates + 1] = P
                if R.Floor == "down" then
                    Ducts[#Ducts + 1] = { X = R.Shape.Duct.X, Y = R.Shape.Duct.Y, D = R.Shape.Back, Wide = 8, Deep = PlateDeep / 2,
                        Z1 = P.C.Z + P.High, Z2 = (S.Place.Z or 0) + S.Height - (S.Slab or 20) }
                end
            end
        end
    end
    table.sort(Plates, function(A, B) return string.format("%.0f %.0f %.0f", A.C.X, A.C.Y, A.C.Z) < string.format("%.0f %.0f %.0f", B.C.X, B.C.Y, B.C.Z) end)
    table.sort(Ducts, function(A, B) return string.format("%.0f %.0f", A.X, A.Y) < string.format("%.0f %.0f", B.X, B.Y) end)
    SocketLook.Update(Plates, Ducts, Try(Sock.Material))
    for _, U in ipairs(List) do
        local F = U.Pair
        if F and U.PairD <= Reach and F.Pair == U then
            local PairKey = U.Key .. ">" .. F.Key
            local USource, FSource = AddressOf(U.Source), AddressOf(F.Source)
            if USource == F.Key then
                Keep(U, F, S, PairKey)
            elseif USource == nil and FSource ~= nil and FSource ~= U.Key and not Feeds(U.A, F.A) then
                if Sock.IsHost() then
                    Join(U, F, S, PairKey)
                else
                    Note(PairKey, string.format("%s and %s: the host's mod joins them", Describe(U), Describe(F)))
                end
            elseif USource == nil and FSource == nil and U.Key < F.Key then
                Note(PairKey, string.format("%s and %s (%.0f cm apart): plug a cable into either and the other gets it through the floor",
                    Describe(U), Describe(F), U.PairD))
            end
        end
    end
end

                                                                                  
function Cables.InitSockets(On, Report, IsHost, Material)
    Sock.On = On ~= false
    Sock.Report = Report or Sock.Report
    Sock.IsHost = IsHost or Sock.IsHost
    Sock.Material = Material or Sock.Material
    SocketLook.Log = Log
    if not Sock.On then Log("floor sockets: off (config)") end
end

function Cables.Init(LogFn, On)
    Log = LogFn or Log
    Cables.On = On ~= false
    if not Cables.On then Log("cables on the stairs: off (config)") end
end

                                                                                                 
                                     
function Cables.Tick(S)
    if S == nil or not Sock.On then
        if SocketLook.Sig ~= nil or SocketLook.Actor ~= nil then pcall(SocketLook.Clear) end
    end
    if S == nil then return end
    if Sock.On then
        local Ok, Err = pcall(SocketsTick, S)
        if not Ok then SaySocket("error: " .. tostring(Err)) end
    end
    if not Cables.On or Watch.Broken then return end
    CheckDrawn()
    for _, Rack in ipairs(FindAllOf("DCTServerRack") or {}) do
        if Valid(Rack) then
            local Address = Rack:GetAddress()
            for _, R in ipairs(RackLines) do
                local Source = Try(function() return Rack[R.Source] end)
                if Valid(Source) then
                    local Array = Rack[R.Points]
                    Handle(S, Address .. ":" .. R.Kind, R.Kind, Array, Source, Rack, function() Rack:OnRep_CablePoints() end,
                        function() return Rack[R.Route] end)
                end
            end
        end
    end
    for _, Box in ipairs(FindAllOf("DCTDistributor") or {}) do
        local Source = Valid(Box) and Try(function() return Box.InputSource end) or nil
        if Valid(Source) and Sock.Links[Box:GetAddress()] == nil then
            local Kind = Kinds[Try(function() return Box.Kind end)] or "input"
            Handle(S, Box:GetAddress() .. ":input", Kind, Box.InputCablePoints, Source, Box, function() Box:OnRep_Input() end,
                function() return Box.InputRoute end)
        end
    end
    for _, Comp in ipairs(FindAllOf("DCTCableInputsComponent") or {}) do
        local Owner = Valid(Comp) and Try(function() return Comp:GetOwner() end) or nil
        if Valid(Owner) then
            local Address = Comp:GetAddress()
            local States = Comp.States
            for i = 1, States:GetArrayNum() do
                local State = States[i]
                local Source = Try(function() return State.Source end)
                if Valid(Source) then
                    Handle(S, Address .. ":" .. i, Kinds[State.Kind] or tostring(State.Kind), State.Points, Source, Owner,
                        function() Comp:OnRep_States() end)
                end
            end
        end
    end
end

function Cables.OnWorldChanged()
    Watch.Seen, Watch.Zs, Watch.Checks, Watch.Avoiding = {}, {}, {}, {}
    Sock.Links, Sock.Told, Sock.Checks, Sock.Failed, Sock.Next, Sock.Joined = {}, {}, {}, {}, {}, {}
    SocketLook.Actor, SocketLook.Sig = nil, nil
end

return Cables
