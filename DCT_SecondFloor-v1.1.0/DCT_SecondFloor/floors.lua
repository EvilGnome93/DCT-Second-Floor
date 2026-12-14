    
                                                       

                                                                                               
                                                                                                 
                                                                                              
                                                                                               
                                                                                                 
                                                                                                 
                                                                                              
                                                                                                
                                                                                             
                                 
                                                                                              
                                                                                                  
                                                                                                
                                                                                                
                                                                                               
                                                                                         
                                                                                               
                                                                                                 
                                                                                                  
                                                        

                                                                                            
                                                                                              
                                                                                              
                                                                      

                                                                                                
                                                                                                
                                                                                           
  

local DCT = require("DCTHelpers")
local UEHelpers = require("UEHelpers")

local Floors = {}

                                                                              

local Height = 425                                                                        
local Slab = 20                                                    
local Steps = 11                                                                                      
local Tread = 35                                                                      
local StairWidth = 150
local Well = 15                                                                                 
local Gap = 150                                      
local RailHeight = 100
local Rail = 5
local Tag = "DCTModFloor"
local ShieldTag = "DCTModShield"                                                    

local Run = Steps * Tread                                       

local Modes = { whole = "whole room", gallery = "75%, open middle" }

local ModsDir = DCT.DataDir()                                                   
local PlaceFile = ModsDir .. "DCT_SecondFloor.floor.txt"

                                                                           
for _, Name in ipairs({ "floor.txt", "floorlook.txt", "floor.lights.txt" }) do
    local Found = io.open(ModsDir .. "DCT_SecondFloor." .. Name, "r")
    if Found then Found:close() else os.rename(ModsDir .. "DCT_ModMenu." .. Name, ModsDir .. "DCT_SecondFloor." .. Name) end
end

local State = {
    Actor = nil,                         
    Place = nil,                                                                                 
    TopRects = nil,                                                                      
    Restored = false,                                         
    InGameSince = nil,
    OnItAt = -100, OnIt = 0, OnItText = "", LoggedOnIt = -1,
}

                                                          
local Coop = {
    Told = {},                                                                    
    Remote = nil,                                                                                 
    Applied = nil,                              
    Building = false,                                                                
    Off = false,                                                                            
}
local CoopOffFile = ModsDir .. "DCT_SecondFloor.floor.coop.txt"
local TellPlayers, OnTeamMessage, BuildHostsFloor                                                  
do
    local File = io.open(CoopOffFile, "r")
    if File then File:close() Coop.Off = true end
end

local function Log(Message) print("[DCT_SecondFloor] " .. tostring(Message) .. "\n") end
local function Valid(Object) return Object ~= nil and Object:IsValid() end
local function Try(Fn)
    local Ok, Value = pcall(Fn)
    if Ok then return Value end
end

                                                                                                 
                                                                                              
local function IsRingEntry(Entry, Id)
    return Id:find("DA_Build_Shield", 1, true) == 1 and Try(function() return Entry.PaidCost end) == 0
end

                                                                               

local LoadPlace

local function PlaceText(Place)
    return string.format("floor mode=%s x=%.0f y=%.0f z=%.0f yaw=%.0f hall=%s paid=%d shield=%d", Place.Mode, Place.X, Place.Y, Place.Z,
        Place.Yaw, Place.Hall or "?", math.floor(Place.Paid or 0), math.floor(Place.Shield or 0))
end

                                                                                  
local function ParsePlace(Line)
    if Line:find("floor ", 1, true) ~= 1 then return nil end
    local F = {}
    for K, V in Line:gmatch("(%w+)=(%S+)") do F[K] = V end
    local Place = { X = tonumber(F.x), Y = tonumber(F.y), Z = tonumber(F.z), Yaw = tonumber(F.yaw), Mode = F.mode, Hall = F.hall,
        Paid = math.tointeger(tonumber(F.paid) or 0) or 0, Shield = math.tointeger(tonumber(F.shield) or 0) or 0 }
    if not (Place.X and Place.Y and Place.Z and Place.Yaw and Modes[Place.Mode or ""]) then return nil end
    return Place, F
end

local function SavePlace(Place)
    local File = io.open(PlaceFile, "w")
    if File == nil then return end
    if Place then File:write(PlaceText(Place) .. "\n") end
    File:close()
end

                                                                                       
function LoadPlace()
    local File = io.open(PlaceFile, "r")
    if File == nil then return nil end
    local Line = File:read("*l") or ""
    File:close()
    if Line:match("^%-?%d") then return nil, "old" end
    return (ParsePlace(Line))
end

                                                                            

                                                                                             
local function ToWorld(Place, X, Y)
    local A = math.rad(Place.Yaw)
    return Place.X + X * math.cos(A) - Y * math.sin(A), Place.Y + X * math.sin(A) + Y * math.cos(A)
end

local function ToLocal(Place, WX, WY)
    local A = math.rad(Place.Yaw)
    local DX, DY = WX - Place.X, WY - Place.Y
    return DX * math.cos(A) + DY * math.sin(A), -DX * math.sin(A) + DY * math.cos(A)
end

                                                                        
local function Rect(X1, X2, Y1, Y2)
    return { X1 = math.min(X1, X2), X2 = math.max(X1, X2), Y1 = math.min(Y1, Y2), Y2 = math.max(Y1, Y2) }
end

local function InRect(R, X, Y) return X > R.X1 and X < R.X2 and Y > R.Y1 and Y < R.Y2 end

local function Overlaps(A, B) return A.X1 < B.X2 and A.X2 > B.X1 and A.Y1 < B.Y2 and A.Y2 > B.Y1 end

                                                    
local function StairRect(Place, Margin)
    local AX, AY = ToWorld(Place, 0, -StairWidth / 2 - Margin)
    local BX, BY = ToWorld(Place, Run, StairWidth / 2 + Margin)
    return Rect(AX, BX, AY, BY)
end

local function Sorted(List)
    table.sort(List)
    local Out = {}
    for _, V in ipairs(List) do if Out[#Out] == nil or math.abs(V - Out[#Out]) > 0.5 then Out[#Out + 1] = V end end
    return Out
end

                                          
                                    
                                                                                            
                                                              
                                                             
                                                                                                   
                                                       
local function Plan(Place, Area)
    local Room = Rect(Area.X1, Area.X2, Area.Y1, Area.Y2)
    local Stairwell = StairRect(Place, Well)
    local Holes = { Stairwell }
    if Place.Mode == "gallery" then
        local function Snap(V) return math.floor(V / 25 + 0.5) * 25 end
        local CX, CY = (Room.X1 + Room.X2) / 2, (Room.Y1 + Room.Y2) / 2
        local HX, HY = (Room.X2 - Room.X1) / 4, (Room.Y2 - Room.Y1) / 4
        Holes[#Holes + 1] = Rect(Snap(CX - HX), Snap(CX + HX), Snap(CY - HY), Snap(CY + HY))
    end
                                                                             
    local Xs, Ys = { Room.X1, Room.X2 }, { Room.Y1, Room.Y2 }
    for _, H in ipairs(Holes) do
        for _, X in ipairs({ H.X1, H.X2 }) do if X > Room.X1 and X < Room.X2 then Xs[#Xs + 1] = X end end
        for _, Y in ipairs({ H.Y1, H.Y2 }) do if Y > Room.Y1 and Y < Room.Y2 then Ys[#Ys + 1] = Y end end
    end
    Xs, Ys = Sorted(Xs), Sorted(Ys)
    local NX, NY = #Xs - 1, #Ys - 1
    local Open = {}
    for i = 1, NX do
        Open[i] = {}
        for j = 1, NY do
            local CX, CY = (Xs[i] + Xs[i + 1]) / 2, (Ys[j] + Ys[j + 1]) / 2
            local O = false
            for _, H in ipairs(Holes) do if InRect(H, CX, CY) then O = true end end
            Open[i][j] = O
        end
    end
                                                                                          
    local Slabs = {}
    for j = 1, NY do
        local i = 1
        while i <= NX do
            if Open[i][j] then
                i = i + 1
            else
                local k = i
                while k < NX and not Open[k + 1][j] do k = k + 1 end
                local Joined = false
                for _, S in ipairs(Slabs) do
                    if S.X1 == Xs[i] and S.X2 == Xs[k + 1] and S.Y2 == Ys[j] then S.Y2 = Ys[j + 1] Joined = true break end
                end
                if not Joined then Slabs[#Slabs + 1] = Rect(Xs[i], Xs[k + 1], Ys[j], Ys[j + 1]) end
                i = k + 1
            end
        end
    end
                                                                                                
                                                                                   
    local TopX, TopY = ToWorld(Place, Run, 0)
    local TopLine = math.abs(math.cos(math.rad(Place.Yaw))) > 0.5 and "X" or "Y"
    local Segs = {}
    local function Add(Line, At, From, To, Solid)
        local Mid = (From + To) / 2
        if Line == TopLine then
            if Line == "X" and math.abs(At - TopX) < 1 and Mid > Stairwell.Y1 and Mid < Stairwell.Y2 then return end
            if Line == "Y" and math.abs(At - TopY) < 1 and Mid > Stairwell.X1 and Mid < Stairwell.X2 then return end
        end
        Segs[#Segs + 1] = { Line = Line, At = At, From = From, To = To, Solid = Solid }
    end
    for i = 1, NX do
        for j = 1, NY do
            if not Open[i][j] then
                if i < NX and Open[i + 1][j] then Add("X", Xs[i + 1], Ys[j], Ys[j + 1], -1) end
                if i > 1 and Open[i - 1][j] then Add("X", Xs[i], Ys[j], Ys[j + 1], 1) end
                if j < NY and Open[i][j + 1] then Add("Y", Ys[j + 1], Xs[i], Xs[i + 1], -1) end
                if j > 1 and Open[i][j - 1] then Add("Y", Ys[j], Xs[i], Xs[i + 1], 1) end
            end
        end
    end
    table.sort(Segs, function(A, B)
        if A.Line ~= B.Line then return A.Line < B.Line end
        if A.At ~= B.At then return A.At < B.At end
        if A.Solid ~= B.Solid then return A.Solid < B.Solid end
        return A.From < B.From
    end)
    local Rails = {}
    for _, S in ipairs(Segs) do
        local Last = Rails[#Rails]
        if Last and Last.Line == S.Line and Last.At == S.At and Last.Solid == S.Solid and math.abs(Last.To - S.From) < 0.5 then
            Last.To = S.To
        else
            Rails[#Rails + 1] = { Line = S.Line, At = S.At, From = S.From, To = S.To, Solid = S.Solid }
        end
    end
                                            
    local LX, LY = ToWorld(Place, Run + 30, 0)
    local Landing = false
    for _, S in ipairs(Slabs) do if InRect(S, LX, LY) then Landing = true end end
    return { Room = Room, Holes = Holes, Slabs = Slabs, Rails = Rails, Landing = Landing, Stairwell = Stairwell }
end

                                                                                   
                                                                                
local function LocalBox(Place, R, Z1, Z2)
    local AX, AY = ToLocal(Place, R.X1, R.Y1)
    local BX, BY = ToLocal(Place, R.X2, R.Y2)
    local X1, X2, Y1, Y2 = math.min(AX, BX), math.max(AX, BX), math.min(AY, BY), math.max(AY, BY)
    return { (X1 + X2) / 2, (Y1 + Y2) / 2, (Z1 + Z2) / 2, X2 - X1, Y2 - Y1, Z2 - Z1 }, { X1, X2, Y1, Y2 }
end

                                                                             

local Assets = {}
local function Asset(Path)
    local Object = Assets[Path]
    if not Valid(Object) then
        Object = StaticFindObject(Path)
        Assets[Path] = Object
    end
    if Valid(Object) then return Object end
end

local function Quat(Yaw)
    local A = math.rad(Yaw) / 2
    return { X = 0.0, Y = 0.0, Z = math.sin(A), W = math.cos(A) }
end

local function Transform(X, Y, Z, Yaw, SX, SY, SZ)
    return {
        Rotation = Quat(Yaw or 0),
        Translation = { X = X, Y = Y, Z = Z },
        Scale3D = { X = SX or 1.0, Y = SY or 1.0, Z = SZ or 1.0 },
    }
end

                                                                                              

                                                                                                 
                                                                                                 
                                                                                                  
                                                                                                          
                                                                                               
                                                                                                  
                                                                                               
                                                                                                
                                                                                                 
                                                                                                 
                                                                              
local ActiveHall, HallArea                                   
local HallLook = { Material = nil, Look = nil, Failed = nil }
local Probe = { Stage = 0 }

local Pixels = 512                                                                  
local Spot = 200                                                                                        
local SquareSize = 80

local function ArrayOf(Array)
    local Out = {}
    if Array == nil then return Out end
    pcall(function() Array:ForEach(function(_, Element) Out[#Out + 1] = Element:get() end) end)
    return Out
end

local function ShortName(Object)
    if not Valid(Object) then return "none" end
    return Try(function() return Object:GetFName():ToString() end) or "?"
end

local function HallShell()
    local Hall = ActiveHall()
    local Shell = Hall and Try(function() return Hall.Shell end)
    if Valid(Shell) then return Shell end
end

                                                          
local function HallMaterial()
    if Valid(HallLook.Material) then return HallLook.Material end
    local Shell = HallShell()
    HallLook.Material = Shell and Try(function() return Shell:GetMaterial(0) end)
    if Valid(HallLook.Material) then return HallLook.Material end
end

local function Colour(C) return C and string.format("(%.3f %.3f %.3f)", C[1], C[2], C[3]) or "?" end

local function Differs(A, B, Tol)
    return math.abs(A[1] - B[1]) > Tol or math.abs(A[2] - B[2]) > Tol or math.abs(A[3] - B[3]) > Tol
end

local function Luma(C) return 0.2126 * C[1] + 0.7152 * C[2] + 0.0722 * C[3] end

local function Median(List)
    if List == nil or #List == 0 then return nil end
    local Copy = {}
    for i, V in ipairs(List) do Copy[i] = V end
    table.sort(Copy)
    return Copy[math.floor((#Copy + 1) / 2)]
end

                                                          
local function MedianColour(List)
    if List == nil or #List == 0 then return nil end
    local Out = {}
    for ch = 1, 3 do
        local V = {}
        for i, C in ipairs(List) do V[i] = C[ch] end
        Out[ch] = Median(V)
    end
    return Out
end

                                                                                                
local function DescribeRuns(Line)
    local R = {}
    for i, C in ipairs(Line) do
        local Last = R[#R]
        if Last and not Differs(Last.C, C, 0.02) then Last.N = Last.N + 1
        else R[#R + 1] = { From = i - 1, N = 1, C = C } end
    end
    local Parts = {}
    for i = 1, math.min(#R, 40) do Parts[#Parts + 1] = string.format("%d+%d %s", R[i].From, R[i].N, Colour(R[i].C)) end
    return string.format("%d run(s): %s%s", #R, table.concat(Parts, ", "), #R > 40 and ", ..." or "")
end

                                                                                    
local function CommonColour(Line)
    local Count, Best, BestN = {}, nil, 0
    for _, C in ipairs(Line) do
        local K = string.format("%.0f %.0f %.0f", C[1] * 250, C[2] * 250, C[3] * 250)
        Count[K] = (Count[K] or 0) + 1
        if Count[K] > BestN then Best, BestN = C, Count[K] end
    end
    return Best, Best and BestN / #Line or 0
end

                          

local function NewMesh() return { Vertices = {}, Triangles = {}, Normals = {}, UV = {}, Colours = {} } end

                                                                                                
                                                              
local function AddRect(M, X1, X2, Y1, Y2, Z, C, UVOf)
    local First = #M.Vertices
    for _, P in ipairs({ { X1, Y1 }, { X1, Y2 }, { X2, Y2 }, { X2, Y1 } }) do
        M.Vertices[#M.Vertices + 1] = { X = P[1], Y = P[2], Z = Z }
        M.Normals[#M.Normals + 1] = { X = 0, Y = 0, Z = 1 }
        M.Colours[#M.Colours + 1] = { R = C[1], G = C[2], B = C[3], A = 1 }
        local U, V = UVOf(P[1], P[2])
        M.UV[#M.UV + 1] = { X = U, Y = V }
    end
                                           
    for _, K in ipairs({ 0, 1, 2, 0, 2, 3 }) do M.Triangles[#M.Triangles + 1] = First + K end
end

local function MakeMesh(Actor, M, Material, CameraOnly)
    local ProcClass = Asset("/Script/ProceduralMeshComponent.ProceduralMeshComponent")
    if ProcClass == nil then error("the procedural mesh class isn't loaded") end
    local C = Actor:AddComponentByClass(ProcClass, false, Transform(0, 0, 0, 0), false)
    if not Valid(C) then error("couldn't add a procedural mesh") end
    if CameraOnly then C.bVisibleInSceneCaptureOnly = true end
    C:CreateMeshSection_LinearColor(0, M.Vertices, M.Triangles, M.Normals, M.UV, {}, {}, {}, M.Colours, {}, false, false)
    if Material then C:SetMaterial(0, Material) end
    return C
end

                                                                                           
local function SpawnPoint(X, Y, Z, Yaw)
    local PointClass = Asset("/Script/Engine.TargetPoint")
    if PointClass == nil then return nil end
    local Statics = UEHelpers.GetGameplayStatics()
    local Root = Transform(X, Y, Z, Yaw)
                                            
    local Actor = Statics:BeginDeferredActorSpawnFromClass(UEHelpers.GetWorld(), PointClass, Root, 1, nil, 1)
    if not Valid(Actor) then return nil end
    Statics:FinishSpawningActor(Actor, Root, 1)
                                                                       
    pcall(function() Actor:SetActorHiddenInGame(false) end)
    pcall(function() Actor.Tags[#Actor.Tags + 1] = FName(Tag) end)
    return Actor
end

                  

local LineOffsets = { 0, 11, 29 }                                                                            

                                                                                          
                                 
local function ReadLine(Horizontal, Index, From, To)
    local RL = StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary")
    local World = UEHelpers.GetWorld()
    local RT = Probe.RT
    local Out = {}
    local Ok, Err = pcall(function()
        local Samples
        if Horizontal then Samples = RL:ReadRenderTargetRawPixelArea(World, RT, From, Index, To, Index + 1, false)
        else Samples = RL:ReadRenderTargetRawPixelArea(World, RT, Index, From, Index + 1, To, false) end
        if type(Samples) == "table" then
            for _, C in ipairs(Samples) do Out[#Out + 1] = { C.R, C.G, C.B } end
        else
            Samples:ForEach(function(_, Element)
                local C = Element:get()
                Out[#Out + 1] = { C.R, C.G, C.B }
            end)
        end
    end)
    if #Out == To - From then return Out end
    if not Probe.LoggedSlow then
        Probe.LoggedSlow = true
        Log(string.format("reading the picture by area gave %d of %d pixels%s; reading pixel by pixel", #Out, To - From,
            Ok and "" or (" (" .. tostring(Err) .. ")")))
    end
    Out = {}
    for i = From, To - 1 do
        local C = Try(function()
            local P = Horizontal and RL:ReadRenderTargetRawPixel(World, RT, i, Index, false) or RL:ReadRenderTargetRawPixel(World, RT, Index, i, false)
            return { P.R, P.G, P.B }
        end)
        if C == nil then return nil end
        Out[#Out + 1] = C
    end
    return Out
end

local function Shoot()
    local Cap = Probe.Cap
    Cap.CaptureSource = 7                                                                         
    Cap.PrimitiveRenderMode = 2                       
    Cap:ShowOnlyComponent(HallShell())
    if Valid(Probe.Mesh) then Cap:ShowOnlyComponent(Probe.Mesh) end
    Cap:CaptureScene()
end

local function ReadShot()
    local Started = os.clock()
    local Mid = Pixels / 2
    local Shot = { Rows = {}, Columns = {}, Spots = {} }
    for _, Off in ipairs(LineOffsets) do
        Shot.Rows[#Shot.Rows + 1] = { Off = Off, Line = ReadLine(true, Mid + Off, 0, Pixels) }
        Shot.Columns[#Shot.Columns + 1] = { Off = Off, Line = ReadLine(false, Mid + Off, 0, Pixels) }
    end
                                                                                              
    for _, D in ipairs({ { -Spot, -Spot }, { Spot, -Spot }, { -Spot, Spot }, { Spot, Spot } }) do
        local Line = ReadLine(true, Mid + D[2], Mid + D[1] - 20, Mid + D[1] + 21)
        Shot.Spots[#Shot.Spots + 1] = { DU = D[1], DV = D[2], Line = Line, C = MedianColour(Line) }
    end
    Log(string.format("picture of the floor (read in %.2f s):", os.clock() - Started))
    for _, R in ipairs(Shot.Rows) do Log(string.format("  row %+d: %s", R.Off, R.Line and DescribeRuns(R.Line) or "unreadable")) end
    for _, C in ipairs(Shot.Columns) do Log(string.format("  column %+d: %s", C.Off, C.Line and DescribeRuns(C.Line) or "unreadable")) end
    local Parts = {}
    for _, S in ipairs(Shot.Spots) do Parts[#Parts + 1] = string.format("(%+d, %+d) %s", S.DU, S.DV, Colour(S.C)) end
    Log("  diagonal spots: " .. table.concat(Parts, ", "))
    return Shot
end

                                                                                            
local function Crossing(List)
    local Best, BestN = nil, -1
    for _, L in ipairs(List) do
        if L.Line then
            local N = 0
            for i = 2, #L.Line do if Differs(L.Line[i], L.Line[i - 1], 0.01) then N = N + 1 end end
            if N > BestN then Best, BestN = L, N end
        end
    end
    return Best
end

                                                                     
local LookFile = ModsDir .. "DCT_SecondFloor.floorlook.txt"
local LookVersion = 3                                                       

local function HallClass()
    local Hall = ActiveHall()
    return Hall and (Try(function() return Hall:GetClass():GetFName():ToString() end) or "?") or "?"
end

local function SaveLook(Look)
    local File = io.open(LookFile, "w")
    if File == nil then return end
    local function RGB(C) return C and string.format("%.4f,%.4f,%.4f", C[1], C[2], C[3]) or "none" end
    local function N(V) return V and string.format("%.2f", V) or "none" end
    File:write(string.format("version=%d hall=%s tile=%s line=%s width=%s spacingx=%s offsetx=%s spacingy=%s offsety=%s materiallines=%d\n",
        LookVersion, HallClass(), RGB(Look.TileV), RGB(Look.LineV), N(Look.Width), N(Look.SpacingX), N(Look.OffsetX),
        N(Look.SpacingY), N(Look.OffsetY), Look.MaterialLines and 1 or 0))
    File:close()
end

local function LoadLook()
    local File = io.open(LookFile, "r")
    if File == nil then return nil end
    local Line = File:read("*l") or ""
    File:close()
    local F = {}
    for K, V in Line:gmatch("(%w+)=(%S+)") do F[K] = V end
    if tonumber(F.version) ~= LookVersion or F.hall ~= HallClass() then return nil end
    local function RGB(S)
        local R, G, B = (S or ""):match("^([%d%.]+),([%d%.]+),([%d%.]+)$")
        if R then return { tonumber(R), tonumber(G), tonumber(B) } end
    end
    local Look = { TileV = RGB(F.tile), LineV = RGB(F.line), Width = tonumber(F.width), SpacingX = tonumber(F.spacingx),
        OffsetX = tonumber(F.offsetx), SpacingY = tonumber(F.spacingy), OffsetY = tonumber(F.offsety), MaterialLines = F.materiallines == "1" }
    if Look.TileV == nil then return nil end
    return Look
end

                            

                                                                                             
                                                                                                 
                                                                               
local function MapFromSquares(Spots, Tile)
    local Map = { A = 0, B = 1, C = -1, D = 0, Note = "assumed" }
    if Spots == nil then return Map, nil end
    local Red, Redness = nil, -1
    for _, S in ipairs(Spots) do
        if S.C then
            local R = S.C[1] - (S.C[2] + S.C[3]) / 2
            if R > Redness then Red, Redness = S, R end
        end
    end
    if Red == nil or Redness < 0.05 then return Map, nil end
    local Rest = {}
    for _, S in ipairs(Spots) do if S ~= Red and S.C then Rest[#Rest + 1] = S end end
    if #Rest < 3 then return Map, nil end
                                                                                                  
    table.sort(Rest, function(P, Q)
        local DP = math.abs(P.C[1] - Tile[1]) + math.abs(P.C[2] - Tile[2]) + math.abs(P.C[3] - Tile[3])
        local DQ = math.abs(Q.C[1] - Tile[1]) + math.abs(Q.C[2] - Tile[2]) + math.abs(Q.C[3] - Tile[3])
        return DP < DQ
    end)
    local Floor, G1, G2 = Rest[1], Rest[2], Rest[3]
    if Luma(G1.C) > Luma(G2.C) then G1, G2 = G2, G1 end
    local Found = { Red = Red.C, Dark = G1.C, Light = G2.C, Floor = Floor.C }
                                                   
    local S2 = 2 * Spot
    local M = { A = (Red.DU + G1.DU) / S2, C = (Red.DV + G1.DV) / S2, B = (Red.DU - G1.DU) / S2, D = (Red.DV - G1.DV) / S2 }
    local Proper = math.abs(M.A) + math.abs(M.B) == 1 and math.abs(M.C) + math.abs(M.D) == 1 and math.abs(M.A) + math.abs(M.C) == 1
                                                  
    local Check = Proper and (-M.A + M.B) * Spot == G2.DU and (-M.C + M.D) * Spot == G2.DV
    if Check then M.Note = "from the test squares" return M, Found end
    Map.Note = "assumed (the test squares were not where expected)"
    return Map, Found
end

                                                                                          
local function FitResponse(Dark, Light)
    local Powers = {}
    for ch = 1, 3 do
        if Dark[ch] > 0.002 and Light[ch] > Dark[ch] * 1.2 then Powers[#Powers + 1] = math.log(Light[ch] / Dark[ch]) / math.log(3) end
    end
    local P = Median(Powers)
    if P == nil or P < 0.2 or P > 5 then return nil end
    local Gain = {}
    for ch = 1, 3 do Gain[ch] = Light[ch] / (0.6 ^ P) end
    return { Power = P, Gain = Gain }
end

local function VertexFor(Target, R)
    if Target == nil then return nil end
    local Out = {}
    for ch = 1, 3 do
        local G = R.Gain[ch]
        Out[ch] = G > 0.0001 and math.min(1, math.max(0, (math.max(Target[ch], 0) / G) ^ (1 / R.Power))) or 0
    end
    return Out
end

                                                                                              
                                                                                                      
local function FindLines(Line, Tile, WorldAt)
    local Runs, Current = {}, nil
                                                                              
    for i, C in ipairs(Line) do
        if Differs(C, Tile, 0.008) then
            if Current then Current.To = i else Current = { From = i, To = i } Runs[#Runs + 1] = Current end
        else
            Current = nil
        end
    end
    local Widths, Centres, Colours = {}, {}, {}
    for _, R in ipairs(Runs) do
        if R.From > 1 and R.To < #Line then                                                       
            Widths[#Widths + 1] = R.To - R.From + 1
            local Middle = (R.From + R.To) / 2
            Centres[#Centres + 1] = WorldAt(Middle - 1)
            Colours[#Colours + 1] = Line[math.floor(Middle)]
        end
    end
    local Gaps = {}
    for i = 2, #Centres do Gaps[#Gaps + 1] = math.abs(Centres[i] - Centres[i - 1]) end
    return { Count = #Centres, Colour = MedianColour(Colours), Width = Median(Widths), Spacing = Median(Gaps), At = Centres[1] }
end

local ApplyLook

local function FinishProbe(Shot)
    pcall(function() Probe.Actor:K2_DestroyActor() end)
    Probe.Actor = nil
    local Row, Column = Crossing(Shot.Rows), Crossing(Shot.Columns)
    if not (Row and Column) then
        HallLook.Failed = "the picture couldn't be read"
        Log("can't work out the floor's look: " .. HallLook.Failed)
        return
    end
    local Tile, Share = CommonColour(Row.Line)
    if Luma(Tile) < 0.002 then
        HallLook.Failed = "the camera didn't see the hall floor"
        Log("can't work out the floor's look: " .. HallLook.Failed)
        return
    end
    local Map, Found = MapFromSquares(Shot.Spots, Tile)
    Log(string.format("floor colour %s on %.0f%% of row %+d; picture lies %s (A %g B %g C %g D %g)",
        Colour(Tile), Share * 100, Row.Off, Map.Note, Map.A, Map.B, Map.C, Map.D))
    if Found then
        Log(string.format("test squares: red (1 0 0) came out %s, grey 0.2 %s, grey 0.6 %s; bare floor %s",
            Colour(Found.Red), Colour(Found.Dark), Colour(Found.Light), Colour(Found.Floor)))
    end
                                                                                                 
    local Mid = Pixels / 2
    local function Along(DU, DV) return Map.A * DU + Map.C * DV, Map.B * DU + Map.D * DV end
    local RowX = Map.A ~= 0                          
    local RowLines = FindLines(Row.Line, Tile, function(i)
        local WX, WY = Along(i + 0.5 - Mid, Row.Off + 0.5)
        return RowX and (Probe.CX + WX) or (Probe.CY + WY)
    end)
    local ColumnLines = FindLines(Column.Line, Tile, function(i)
        local WX, WY = Along(Column.Off + 0.5, i + 0.5 - Mid)
        return RowX and (Probe.CY + WY) or (Probe.CX + WX)
    end)
                                                          
    local LinesX = RowX and RowLines or ColumnLines
    local LinesY = RowX and ColumnLines or RowLines
    for _, L in ipairs({ { "X", LinesX }, { "Y", LinesY } }) do
        local V = L[2]
        Log(string.format("lines of constant %s: %d seen, colour %s, %s cm wide, every %s cm, one at %s %s", L[1], V.Count,
            Colour(V.Colour), tostring(V.Width), tostring(V.Spacing), string.lower(L[1]), V.At and string.format("%.1f", V.At) or "?"))
    end

    local Response = Found and FitResponse(Found.Dark, Found.Light)
    if Response == nil then
        HallLook.Failed = "the hall material didn't react to vertex colours"
        Log("can't copy the floor's look: " .. HallLook.Failed .. " (or the test squares weren't seen)")
        return
    end
                                                                                   
    local InMaterial = false
    for _, S in ipairs(Shot.Spots) do
        if S.C ~= Found.Floor and S.Line then
            for _, C in ipairs(S.Line) do if Differs(C, S.C, 0.008) then InMaterial = true end end
        end
    end
    local Look = {
        TileV = VertexFor(Tile, Response),
        LineV = VertexFor(LinesX.Colour or LinesY.Colour, Response),
        Width = Median({ LinesX.Width, LinesY.Width }) or LinesX.Width or LinesY.Width,
        SpacingX = LinesX.Spacing, SpacingY = LinesY.Spacing,
        OffsetX = LinesX.At and LinesX.Spacing and (LinesX.At % LinesX.Spacing),
        OffsetY = LinesY.At and LinesY.Spacing and (LinesY.At % LinesY.Spacing),
        MaterialLines = InMaterial,
    }
    Log(string.format("material response: colour = %s x vertex ^ %.2f; floor needs vertex colour %s, lines %s%s",
        Colour(Response.Gain), Response.Power, Colour(Look.TileV), Colour(Look.LineV),
        InMaterial and " (the material draws lines itself: none added)" or ""))
    HallLook.Look = Look
    SaveLook(Look)
    if Valid(State.Actor) and State.Place then ApplyLook(State.Actor, State.Place) end
end

local function StartProbe(Place)
    Probe = { Stage = 0, Shots = {} }
    if not Valid(HallShell()) then error("no hall mesh") end
    local Area = HallArea()
    if Area == nil then error("no build area") end
                                                                                                     
    local CX, CY = math.floor((Area.X1 + Area.X2) / 2 + 0.5), math.floor((Area.Y1 + Area.Y2) / 2 + 0.5)
    local Actor = SpawnPoint(CX, CY, Area.Z, 0)
    if not Actor then error("couldn't spawn the camera") end
    Probe.Actor, Probe.CX, Probe.CY = Actor, CX, CY
                                                                                           
                                   
    local M = NewMesh()
    local Half = SquareSize / 2
    for _, S in ipairs({ { Spot, Spot, { 1, 0, 0 } }, { Spot, -Spot, { 0.2, 0.2, 0.2 } }, { -Spot, Spot, { 0.6, 0.6, 0.6 } } }) do
        AddRect(M, S[1] - Half, S[1] + Half, S[2] - Half, S[2] + Half, 3, S[3], function(X, Y) return (CX + X) / 100, (CY + Y) / 100 end)
    end
    Probe.Mesh = MakeMesh(Actor, M, HallMaterial(), true)
                                                              
    local RL = StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary")
    Probe.RT = RL:CreateRenderTarget2D(UEHelpers.GetWorld(), Pixels, Pixels, 6, { R = 0, G = 0, B = 0, A = 0 }, false, false)           
    if not Valid(Probe.RT) then error("couldn't make a picture to capture into") end
    local CapClass = Asset("/Script/Engine.SceneCaptureComponent2D")
    if CapClass == nil then error("the scene capture class isn't loaded") end
    local Cap = Actor:AddComponentByClass(CapClass, false, { Rotation = { X = 0, Y = 0.70710678, Z = 0, W = 0.70710678 },
        Translation = { X = 0, Y = 0, Z = 250 }, Scale3D = { X = 1, Y = 1, Z = 1 } }, false)
    if not Valid(Cap) then error("couldn't add a camera") end
    Cap.bCaptureEveryFrame = false
    Cap.bCaptureOnMovement = false
    Cap.ProjectionType = 1                
    Cap.OrthoWidth = Pixels
    Cap.TextureTarget = Probe.RT
    Probe.Cap = Cap
    local F = Try(function() return Cap:GetForwardVector() end)
    Log(string.format("measuring the floor around (%d, %d): camera looks (%.2f, %.2f, %.2f)", CX, CY,
        F and F.X or 0, F and F.Y or 0, F and F.Z or 0))
    Probe.Stage = 1
end

                                                                            
local function StepProbe()
    if not Valid(Probe.Actor) then Probe.Stage = 0 return end
    local Ok, Err = pcall(function()
        if Probe.Stage == 1 then
            Shoot()
            Probe.Stage = 2
        else
            Probe.Stage = 0
            FinishProbe(ReadShot())
        end
    end)
    if not Ok then
        HallLook.Failed = tostring(Err)
        Log("measuring the floor failed: " .. HallLook.Failed)
        pcall(function() Probe.Actor:K2_DestroyActor() end)
        Probe.Stage = 0
    end
end

                                                                                     
                                                                                               
                                
function ApplyLook(Actor, Place)
    local Look = HallLook.Look
    if not (Look and Look.TileV and Valid(Actor)) then return end
    if Valid(State.Tops) then pcall(function() State.Tops:K2_DestroyComponent(State.Tops) end) end
    State.Tops = nil
    local M = NewMesh()
    local Rects = State.TopRects or {}
    local function UV(LX, LY)
        local WX, WY = ToWorld(Place, LX, LY)
        return WX / 100, WY / 100
    end
    local Strips = 0
    local Half = (Look.Width or 2) / 2
    for _, R in ipairs(Rects) do
        AddRect(M, R[1], R[2], R[3], R[4], R[5] + 0.3, Look.TileV, UV)
        if Look.LineV and not Look.MaterialLines then
            local AX, AY = ToWorld(Place, R[1], R[3])
            local BX, BY = ToWorld(Place, R[2], R[4])
            local X1, X2, Y1, Y2 = math.min(AX, BX), math.max(AX, BX), math.min(AY, BY), math.max(AY, BY)
                                                                                                  
            local function Lay(Spacing, Offset, Lo, Hi, Along)
                if Spacing == nil or Offset == nil or Spacing < 5 then return end
                local K = math.ceil((Lo - Half - Offset) / Spacing)
                while Offset + K * Spacing - Half < Hi do
                    local C = Offset + K * Spacing
                    local A1, A2 = math.max(Lo, C - Half), math.min(Hi, C + Half)
                    if A2 > A1 then
                        local P1X, P1Y, P2X, P2Y
                        if Along == "X" then P1X, P1Y, P2X, P2Y = A1, Y1, A2, Y2 else P1X, P1Y, P2X, P2Y = X1, A1, X2, A2 end
                        local L1X, L1Y = ToLocal(Place, P1X, P1Y)
                        local L2X, L2Y = ToLocal(Place, P2X, P2Y)
                        AddRect(M, math.min(L1X, L2X), math.max(L1X, L2X), math.min(L1Y, L2Y), math.max(L1Y, L2Y), R[5] + 0.5, Look.LineV, UV)
                        Strips = Strips + 1
                    end
                    K = K + 1
                end
            end
            Lay(Look.SpacingX, Look.OffsetX, X1, X2, "X")
            Lay(Look.SpacingY, Look.OffsetY, Y1, Y2, "Y")
        end
    end
    local Ok, Err = pcall(function() State.Tops = MakeMesh(Actor, M, HallMaterial(), false) end)
    if Ok then
        local T = State.Tops
        Log(string.format("floor look: %d top(s), %d line strip(s), floor %s, lines %s (visible %s, hidden in game %s, %s section(s))",
            #Rects, Strips, Colour(Look.TileV), Colour(Look.LineV), tostring(Try(function() return T:IsVisible() end)),
            tostring(Try(function() return T.bHiddenInGame end)), tostring(Try(function() return T:GetNumSections() end))))
    else
        Log("couldn't put the floor look on: " .. tostring(Err))
    end
end


                                                                                                
                                                                        
local function RemoveStale()
    local Removed = 0
    local Saved = LoadPlace()
    for _, Actor in ipairs(FindAllOf("TargetPoint") or {}) do
        local Ours = Valid(Actor) and Try(function() return Actor:ActorHasTag(FName(Tag)) end) == true
        if not Ours and Saved and Valid(Actor) then
            local L = Try(function() return Actor:K2_GetActorLocation() end)
            Ours = L ~= nil and math.abs(L.X - Saved.X) < 1 and math.abs(L.Y - Saved.Y) < 1 and math.abs(L.Z - Saved.Z) < 1
        end
        if Ours then
            pcall(function() Actor:K2_DestroyActor() end)
            Removed = Removed + 1
        end
    end
    return Removed
end

local function Destroy()
    if Valid(State.Actor) then pcall(function() State.Actor:K2_DestroyActor() end) end
    State.Actor, State.Tops, State.Lights = nil, nil, nil
                                                               
    RemoveStale()
    Probe.Stage = 0
end

                                                                                   

function ActiveHall()
    local Best = nil
    for _, Name in ipairs({ "BP_DCT_Location_Datacenter_C", "BP_DCT_Location_Logistics_C", "BP_DCT_Location_Warehouse_C",
        "BP_DCT_Location_Garage_C", "DCTLocation" }) do
        for _, Hall in ipairs(FindAllOf(Name) or {}) do
            if Valid(Hall) and Try(function() return Hall:IsActive() end) == true then Best = Hall break end
        end
        if Best then break end
    end
    return Best
end

                                                                                  
function HallArea()
    local Hall = ActiveHall()
    local Box = Hall and Try(function() return Hall.BuildZone.Area end)
    if not Valid(Box) then return nil end
    local C, E = Box:K2_GetComponentLocation(), Box:GetScaledBoxExtent()
    return { X1 = C.X - E.X, X2 = C.X + E.X, Y1 = C.Y - E.Y, Y2 = C.Y + E.Y, Z = C.Z - E.Z,
        Name = Try(function() return Hall.LocationName:ToString() end) or "hall" }
end

local function DefinitionName(Definition)
    return Try(function() return Definition.DisplayName:ToString() end) or Try(function() return Definition:GetFName():ToString() end) or "something"
end

                                                                                             
                                                                                             
                                                                                               
                                                                                               
                                                                                               
                                       
local function Machines()
    local Out = {}
    local function Add(Actor, Name, Definition)
        if not Valid(Actor) then return end
        local L = Try(function() return Actor:K2_GetActorLocation() end)
        local F = Definition and Try(function() if Definition.bAutoFootprint == false then return Definition.FootprintExtent end end)
        if L and F and type(F.X) == "number" and F.Z > 1 then
            local Yaw = Try(function() return Actor:K2_GetActorRotation().Yaw end) or 0
            local EX, EY = F.X, F.Y
            if math.abs(math.sin(math.rad(Yaw))) > 0.7 then EX, EY = F.Y, F.X end
            Out[#Out + 1] = { Name = Name, X1 = L.X - EX, X2 = L.X + EX, Y1 = L.Y - EY, Y2 = L.Y + EY, Z1 = L.Z, Z2 = L.Z + 2 * F.Z,
                From = "footprint" }
            return
        end
        local Origin, Extent = {}, {}
        if pcall(function() Actor:GetActorBounds(true, Origin, Extent, false) end) and type(Extent.X) == "number" then
            Out[#Out + 1] = { Name = Name, X1 = Origin.X - Extent.X, X2 = Origin.X + Extent.X, Y1 = Origin.Y - Extent.Y,
                Y2 = Origin.Y + Extent.Y, Z1 = Origin.Z - Extent.Z, Z2 = Origin.Z + Extent.Z, From = "colliding bounds" }
        end
    end
    local Manager = FindFirstOf("BaquBuildManager")
    if Valid(Manager) then
        pcall(function()
            local Kept = Manager.Placed                                                                                                                       
            Kept:ForEach(function(_, Element)
                local Entry = Element:get()
                local Definition = Entry.Definition
                local Id = Try(function() return Definition:GetFName():ToString() end) or ""
                if Id:find("DA_Part_", 1, true) == 1 then return end                          
                if IsRingEntry(Entry, Id) then return end
                Add(Entry.Actor, DefinitionName(Definition), Definition)
            end)
        end)
    end
    for _, Name in ipairs({ "BP_DCT_NetworkHub_C", "DCTNetworkHub", "DCTWaterMain", "DCTSewer" }) do
        for _, Actor in ipairs(FindAllOf(Name) or {}) do
            Add(Actor, Try(function() return Actor:GetClass():GetFName():ToString() end) or Name)
        end
    end
    return Out
end

                                                                               

                                                                               

                                                                                            
                                                                                             
                                                                                                           
                                                                                              
                                                                                                  
local GuardFile = ModsDir .. "DCT_SecondFloor.floor.building.txt"

local function Guard(Phase)
    State.GuardAt = os.time()
    local File = io.open(GuardFile, "w")
    if File then File:write((Coop.Building and "host's floor: " or "") .. Phase .. "\n") File:close() end
end

local function GuardClear()
    State.GuardAt = nil
    os.remove(GuardFile)
end

local function GuardRead()
    local File = io.open(GuardFile, "r")
    if File == nil then return nil end
    local Phase = File:read("*l")
    File:close()
    return Phase or "?"
end

                                                                                          

                                                                                                       
local LightsFile = ModsDir .. "DCT_SecondFloor.floor.lights.txt"

local function LightsWanted()
    if Coop.Building then return Coop.Remote ~= nil and Coop.Remote.Lights == true end                     
    local File = io.open(LightsFile, "r")
    if File == nil then return false end
    local Value = File:read("*l")
    File:close()
    return Value == "on"
end

local function SetLightsWanted(On)
    local File = io.open(LightsFile, "w")
    if File then File:write(On and "on\n" or "off\n") File:close() end
end

                                                                                      
local function RotationQuat(Pitch, Yaw, Roll)
    local H = math.pi / 360
    local SP, CP = math.sin(Pitch * H), math.cos(Pitch * H)
    local SY, CY = math.sin(Yaw * H), math.cos(Yaw * H)
    local SR, CR = math.sin(Roll * H), math.cos(Roll * H)
    return { X = CR * SP * SY - SR * CP * CY, Y = -CR * SP * CY - SR * CP * SY, Z = CR * CP * SY - SR * SP * CY,
        W = CR * CP * CY + SR * SP * SY }
end

                                                                                              
                                                                                            
                                                                    
                                                                                              
                                                                                                 
                                                                  
local function AddLights(Actor, Place, Slabs, Area)
    local Hall = ActiveHall()
    local LightClass = Asset("/Script/Engine.RectLightComponent")
    if not (Hall and LightClass) then return 0 end
    State.Lights = State.Lights or {}
    local Made, Seen, Logged = 0, 0, false
    local Z = Height - Slab - 2
    for _, L in ipairs(ArrayOf(Try(function() return Hall.Lights end))) do
        local P = Valid(L) and Try(function() return L:K2_GetComponentLocation() end)
        local Covered = false
        if P then
            Seen = Seen + 1
            for _, S in ipairs(Slabs) do if InRect(S, P.X, P.Y) then Covered = true end end
        end
        if Covered then
                                                                    
            local Above = math.max(P.Z - Area.Z, 100)
            local K = Z / Above
            local R = Try(function() local V = L:K2_GetComponentRotation() return { V.Pitch, V.Yaw, V.Roll } end) or { -90, 0, 0 }
            local S = {
                Intensity = (Try(function() return L.Intensity end) or 10) * K * K,
                Units = Try(function() return L.IntensityUnits end),
                Colour = Try(function() local C = L.LightColor return { R = C.R, G = C.G, B = C.B, A = C.A } end),
                Radius = math.max((Try(function() return L.AttenuationRadius end) or 1000) * K, 600),
                Width = Try(function() return L.SourceWidth end),
                Length = Try(function() return L.SourceHeight end),
                DoorAngle = Try(function() return L.BarnDoorAngle end),
                DoorLength = Try(function() return L.BarnDoorLength end),
                UseTemperature = Try(function() return L.bUseTemperature end) == true,
                Temperature = Try(function() return L.Temperature end),
            }
            local LX, LY = ToLocal(Place, P.X, P.Y)
            local T = { Rotation = RotationQuat(R[1], R[2] - Place.Yaw, R[3]), Translation = { X = LX, Y = LY, Z = Z },
                Scale3D = { X = 1.0, Y = 1.0, Z = 1.0 } }
            local Ok, Err = pcall(function()
                local C = Actor:AddComponentByClass(LightClass, false, T, true)                                
                if not Valid(C) then error("no light component") end
                C.Mobility = 2
                if Try(function() return C.Mobility end) ~= 2 then error("couldn't make the light movable, so it isn't switched on") end
                pcall(function() C.CastShadows = false end)
                C.Intensity = S.Intensity
                if S.Units then pcall(function() C.IntensityUnits = S.Units end) end
                if S.Colour then pcall(function() C.LightColor = S.Colour end) end
                pcall(function() C.AttenuationRadius = S.Radius end)
                if S.Width then pcall(function() C.SourceWidth = S.Width end) end
                if S.Length then pcall(function() C.SourceHeight = S.Length end) end
                if S.DoorAngle then pcall(function() C.BarnDoorAngle = S.DoorAngle end) end
                if S.DoorLength then pcall(function() C.BarnDoorLength = S.DoorLength end) end
                if S.UseTemperature and S.Temperature then
                    pcall(function() C.bUseTemperature = true C.Temperature = S.Temperature end)
                end
                Actor:FinishAddComponent(C, false, T)
                State.Lights[#State.Lights + 1] = C
            end)
            if Ok then Made = Made + 1 end
            if not Logged then
                Logged = true
                if not Ok then Log("couldn't copy a hall light: " .. tostring(Err)) end
                Log(string.format("hall light %s: %.0f cm above the floor, pointing pitch %.0f yaw %.0f roll %.0f, %.0f x %.0f cm, units %s; copies %.0f cm up get intensity %.2f, reach %.0f",
                    ShortName(L), Above, R[1], R[2], R[3], S.Width or 0, S.Length or 0, tostring(S.Units), Z, S.Intensity, S.Radius))
            end
        end
    end
    Log(string.format("%d of the hall's %d light(s) are over the floor: %d hung under it", Made, Seen, Made))
    return Made
end

local function RemoveLights()
    local Removed = 0
    for _, C in ipairs(State.Lights or {}) do
        if Valid(C) and pcall(function() C:K2_DestroyComponent(C) end) then Removed = Removed + 1 end
    end
    State.Lights = {}
    return Removed
end

local function Build(Place)
    Destroy()
    local Area = HallArea()
    if Area == nil then return false, "Couldn't find the hall's build area" end
    local P = Plan(Place, Area)
    local Cube = Asset("/Engine/BasicShapes/Cube.Cube")
    if Cube == nil then return false, "The cube mesh isn't loaded" end
                                                                                              
    local Material = HallMaterial() or Asset("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial")
    local MeshClass = Asset("/Script/Engine.StaticMeshComponent")
    if MeshClass == nil then return false, "Engine classes not found" end

                                                                       
    local Boxes, Tops = {}, {}
    for _, S in ipairs(P.Slabs) do
        local B, L = LocalBox(Place, S, Height - Slab, Height)
        Boxes[#Boxes + 1] = B
        Tops[#Tops + 1] = { L[1], L[2], L[3], L[4], Height }
    end
    for i = 1, Steps do
        local Top = Height * i / Steps
        Boxes[#Boxes + 1] = { (i - 0.5) * Tread, 0, Top / 2, Tread, StairWidth, Top }
        Tops[#Tops + 1] = { (i - 1) * Tread, i * Tread, -StairWidth / 2, StairWidth / 2, Top }
    end
    for _, R in ipairs(P.Rails) do
                                                                                                  
        local A = R.Solid < 0 and R.At - Rail or R.At
        local W = R.Line == "X" and Rect(A, A + Rail, R.From - Rail, R.To + Rail) or Rect(R.From - Rail, R.To + Rail, A, A + Rail)
        Boxes[#Boxes + 1] = LocalBox(Place, W, Height, Height + RailHeight)
    end

    Guard("blocks")
    local Actor = SpawnPoint(Place.X, Place.Y, Place.Z, Place.Yaw)
    if not Valid(Actor) then GuardClear() return false, "The game refused to spawn the floor" end
    State.Actor = Actor
    if Try(function() return Actor:ActorHasTag(FName(Tag)) end) ~= true then
        Log("could not tag the floor; after Ctrl+R an old copy may stay until the next load")
    end
                                                                                                      
                                                                                                  
                                                                                                
                                                                                             
                                                                                                
                                                         
    local Body = Try(function() return DCT.GetPawn().CapsuleComponent:GetCollisionObjectType() end)
    local PawnChannels = { 2 }                                                                       
    if type(Body) == "number" and Body ~= 2 then PawnChannels[2] = Body end
                                                   
    local Root = Try(function() return Actor.RootComponent end)
    if Valid(Root) and Try(function() return Root.Mobility end) ~= 0 then pcall(function() Root:SetMobility(0) end) end
    local Made, Solid, Failed, Visible = 0, 0, nil, {}
    for _, B in ipairs(Boxes) do
        local At = Transform(B[1], B[2], B[3], 0, B[4] / 100, B[5] / 100, B[6] / 100)
        local Part = nil
        local Ok, Err = pcall(function()
            Part = Actor:AddComponentByClass(MeshClass, false, At, false)
            if not Valid(Part) then error("no component") end
            Visible[#Visible + 1] = Part
            Part:SetMobility(2)
            Part:SetStaticMesh(Cube)
            if Material then Part:SetMaterial(0, Material) end
            Part:SetCollisionProfileName(FName("BlockAll"), true)
        end)
        if Ok then Made = Made + 1 elseif Failed == nil then Failed = tostring(Err) end
        local Walk, WalkErr = pcall(function()
            local Twin = Actor:AddComponentByClass(MeshClass, false, At, true)                                
            if not Valid(Twin) then error("no component") end
            Twin.Mobility = 0
            if Try(function() return Twin.Mobility end) ~= 0 then error("couldn't make it static") end
            Twin:SetStaticMesh(Cube)
            if Material then Twin:SetMaterial(0, Material) end                                             
            Twin.bHiddenInGame = true
            pcall(function() Twin.CastShadow = false end)
            Twin:SetCollisionProfileName(FName("BlockAll"), false)
            Actor:FinishAddComponent(Twin, false, At)
            pcall(function() Twin:SetHiddenInGame(true, false) end)
            pcall(function() Twin:SetVisibility(false, false) end)
            if Try(function() return Twin.bHiddenInGame end) ~= true and Try(function() return Twin.bVisible end) ~= false then
                pcall(function() Twin:K2_DestroyComponent(Twin) end)
                error("it couldn't be hidden")
            end
                                                                                                  
            local Want = Valid(Part) and Try(function() return Part:K2_GetComponentLocation() end)
            local Got = Try(function() return Twin:K2_GetComponentLocation() end)
            if not (Want and Got and math.abs(Want.X - Got.X) < 1 and math.abs(Want.Y - Got.Y) < 1 and math.abs(Want.Z - Got.Z) < 1) then
                pcall(function() Twin:K2_DestroyComponent(Twin) end)
                error("it didn't land on its part")
            end
        end)
        if Walk then
            Solid = Solid + 1
        elseif Failed == nil then
            Failed = "walkable copy: " .. tostring(WalkErr)
        end
    end
                                                                                      
    if Solid == #Boxes then
        for _, Part in ipairs(Visible) do
            if Valid(Part) then
                for _, Channel in ipairs(PawnChannels) do
                    pcall(function() Part:SetCollisionResponseToChannel(Channel, 0) end)              
                end
            end
        end
    end
    if Made == 0 then
        Destroy()
        GuardClear()
        return false, "Could not build the floor: " .. tostring(Failed)
    end
    State.Place, State.TopRects, State.Slabs, State.Area, State.Lights = Place, Tops, P.Slabs, Area, {}
    Log(string.format("built (%s) with the stairs at (%.0f, %.0f) facing %.0f: %d part(s) of %d - %d floor piece(s), %d steps, %d rail(s); "
        .. "characters stand on %s (player channel %s)%s",
        Modes[Place.Mode], Place.X, Place.Y, Place.Yaw, Made, #Boxes, #P.Slabs, Steps, #P.Rails,
        Solid == #Boxes and "static copies" or string.format("the movable parts (only %d of %d static copies made)", Solid, #Boxes),
        tostring(Body), Failed and (" (some failed: " .. Failed .. ")") or ""))

                                                                 
    Guard("floor look")
    if HallLook.Look == nil then
        HallLook.Look = LoadLook()
        if HallLook.Look then Log("floor look read from DCT_SecondFloor.floorlook.txt") end
    end
    if HallLook.Look then
        ApplyLook(Actor, Place)
    elseif HallLook.Failed == nil then
        local Ok, Err = pcall(StartProbe, Place)
        if not Ok then
            HallLook.Failed = tostring(Err)
            Log("can't measure the floor: " .. HallLook.Failed)
            if Valid(Probe.Actor) then pcall(function() Probe.Actor:K2_DestroyActor() end) end
            Probe.Stage = 0
        end
    end

                                          
    if LightsWanted() then
        Guard("lights")
        local Ok, Err = pcall(AddLights, Actor, Place, P.Slabs, Area)
        if not Ok then Log("lights failed: " .. tostring(Err)) end
    else
        Log("no lights under it (switched off with the Lights button)")
    end
    return true
end

                                                                                                          

                                                                                                   
                                                                                                
                                                                                                  
                                                                                              
                                                                                                 
                                                                                             
                                                                                              
                                                                                              
                                                                                            
                                                                                             
                                                                                            
                                                                                             
                                                      
local Panel = { Spots = nil, Tried = false,
    Kinds = { "Power", "Air", "Network", "Water", "Drain" },
    File = ModsDir .. "DCT_SecondFloor.floor.sockets.txt",
    Plate = 10,                                                                                           
    Spacing = 30,                                                                                       
    Clear = 100,                                                        
}
Floors.SocketsOn = true

function Panel.Sig(Place)
    return string.format("%.0f %.0f %.0f %.0f %s", Place.X, Place.Y, Place.Z, Place.Yaw, tostring(Place.Mode))
end

function Panel.Read()
    local Out = { Spots = {} }
    local File = io.open(Panel.File, "r")
    if File == nil then return Out end
    for Line in File:lines() do
        if Line == "off" then
            Out.Off = true
        elseif Line:find("^for ") then
            Out.For = Line:sub(5)
        else
            local K, X, Y, Z, Yaw = Line:match("^(%a+) (%S+) (%S+) (%S+) (%S+)$")
            if K and tonumber(X) and tonumber(Y) and tonumber(Z) and tonumber(Yaw) then
                Out.Spots[#Out.Spots + 1] = { Kind = K, X = tonumber(X), Y = tonumber(Y), Z = tonumber(Z), Yaw = tonumber(Yaw) }
            end
        end
    end
    File:close()
    return Out
end

function Panel.Write(T)
    local File = io.open(Panel.File, "w")
    if File == nil then return false end
    if T.Off then File:write("off\n") end
    if T.For then File:write("for " .. T.For .. "\n") end
    for _, S in ipairs(T.Spots or {}) do File:write(string.format("%s %.1f %.1f %.1f %.1f\n", S.Kind, S.X, S.Y, S.Z, S.Yaw)) end
    File:close()
    return true
end

                                                                                                     
function Panel.IsEntry(Entry, Id)
    if not Id:find("^DA_Build_%a+Repeater$") or Try(function() return Entry.PaidCost end) ~= 0 then return false end
    if Panel.Spots == nil then Panel.Spots = Panel.Read().Spots end
    local L = Try(function() return Entry.Actor:K2_GetActorLocation() end)
    if L == nil then return false end
    for _, S in ipairs(Panel.Spots) do
        if math.abs(L.X - S.X) < 5 and math.abs(L.Y - S.Y) < 5 and math.abs(L.Z - S.Z) < 5 then return true end
    end
    return false
end

function Panel.Assets(Kind)
    local ClassPath = string.format("/Game/DCT/Interactables/BP_DCT_%sRepeater.BP_DCT_%sRepeater_C", Kind, Kind)
    local DefPath = string.format("/Game/DCT/Data/DA_Build_%sRepeater.DA_Build_%sRepeater", Kind, Kind)
    local function Load(Path)
        local Object = Asset(Path)
        if Object == nil and type(LoadAsset) == "function" then
            pcall(LoadAsset, Path)
            Object = Asset(Path)
        end
        return Object
    end
    return Load(ClassPath), Load(DefPath)
end

function Panel.Spawn(Class, X, Y, Z, Yaw)
    local Statics = UEHelpers.GetGameplayStatics()
    local At = Transform(X, Y, Z, Yaw)
    local Actor = Statics:BeginDeferredActorSpawnFromClass(UEHelpers.GetWorld(), Class, At, 1, nil, 1)
    if not Valid(Actor) then return nil end
    Statics:FinishSpawningActor(Actor, At, 1)
    return Actor
end

                                                                                             
                                                                         
function Panel.Measure(Class, At)
    local Actor = Panel.Spawn(Class, At.X, At.Y, At.Z, 0)
    if not Valid(Actor) then return nil end
    local Out = nil
    pcall(function()
        local L = Actor:K2_GetActorLocation()
        local Ports = {}
        local function AddPort(Port)
            local P = Valid(Port) and Try(function() return Port:K2_GetComponentLocation() end) or nil
            if P then Ports[#Ports + 1] = { X = P.X - L.X, Y = P.Y - L.Y } end
        end
        AddPort(Try(function() return Actor.InputPort end))
        AddPort(Try(function() return Actor.CablePort end))
        local Outlets = Try(function() return Actor.OutletPorts end)
        for i = 1, Outlets and (Try(function() return Outlets:GetArrayNum() end) or 0) or 0 do AddPort(Try(function() return Outlets[i] end)) end
        local Lib = UEHelpers.GetKismetSystemLibrary()
        local X1, X2, Y1, Y2, Z2
        for _, Name in ipairs({ "Body", "ArtMesh" }) do
            local C = Try(function() return Actor[Name] end)
            local O, E = {}, {}
            if Valid(C) and pcall(function() Lib:GetComponentBounds(C, O, E, {}) end) and type(E.X) == "number" and E.X + E.Y > 1 then
                X1, X2 = math.min(X1 or math.huge, O.X - E.X), math.max(X2 or -math.huge, O.X + E.X)
                Y1, Y2 = math.min(Y1 or math.huge, O.Y - E.Y), math.max(Y2 or -math.huge, O.Y + E.Y)
                Z2 = math.max(Z2 or -math.huge, O.Z + E.Z)
            end
        end
        if X1 == nil then
            local O, E = {}, {}
            Actor:GetActorBounds(true, O, E, false)
            X1, X2, Y1, Y2, Z2 = O.X - E.X, O.X + E.X, O.Y - E.Y, O.Y + E.Y, O.Z + E.Z
        end
        Out = { Ports = Ports, Box = { X = (X1 + X2) / 2 - L.X, Y = (Y1 + Y2) / 2 - L.Y, EX = (X2 - X1) / 2, EY = (Y2 - Y1) / 2, Top = Z2 - L.Z } }
    end)
    pcall(function() Actor:K2_DestroyActor() end)
    return Out
end

                                                                                            
                                                                                             
                                           
function Floors.PanelShape(M)
    local Dirs = { { X = 1, Y = 0 }, { X = 0, Y = 1 }, { X = -1, Y = 0 }, { X = 0, Y = -1 } }
    local Best, BestScore
    for _, D in ipairs(Dirs) do
        local Score = #M.Ports == 0 and 0 or -math.huge
        for _, P in ipairs(M.Ports) do Score = math.max(Score, P.X * D.X + P.Y * D.Y) end
        if Best == nil or Score < BestScore - 3 then Best, BestScore = D, Score end
    end
    local B, Box = Best, M.Box
    return { B = B, Along = Box.X * B.X + Box.Y * B.Y, Deep = math.abs(B.X) * Box.EX + math.abs(B.Y) * Box.EY,
        Wide = math.abs(B.Y) * Box.EX + math.abs(B.X) * Box.EY, Side = -Box.X * B.Y + Box.Y * B.X }
end

                                                                                               
                                                                                                
                                                                                              
                                                                                              
                                                                    
function Floors.PanelSpot(Place, Area, P, Kinds, Machines)
    local Length, Depth = 0, 0
    for i, K in ipairs(Kinds) do
        Length = Length + 2 * K.S.Wide + (i > 1 and Panel.Spacing or 0)
        Depth = math.max(Depth, Panel.Plate + 2 * K.S.Deep)
    end
    Depth = Depth + Panel.Clear
    local Walls = {
        { Name = "west", N = { X = -1, Y = 0 }, Fixed = Area.X1, Min = Area.Y1, Max = Area.Y2 },
        { Name = "east", N = { X = 1, Y = 0 }, Fixed = Area.X2, Min = Area.Y1, Max = Area.Y2 },
        { Name = "south", N = { X = 0, Y = -1 }, Fixed = Area.Y1, Min = Area.X1, Max = Area.X2 },
        { Name = "north", N = { X = 0, Y = 1 }, Fixed = Area.Y2, Min = Area.X1, Max = Area.X2 },
    }
    for _, W in ipairs(Walls) do
        W.Gap = W.N.X ~= 0 and math.abs(Place.X - W.Fixed) or math.abs(Place.Y - W.Fixed)
        W.Foot = W.N.X ~= 0 and Place.Y or Place.X
    end
    table.sort(Walls, function(A, B) return A.Gap < B.Gap end)
    local Stairs = StairRect(Place, 60)
    local function OnFloor(X, Y)
        for _, H in ipairs(P.Holes) do if InRect(H, X, Y) then return false end end
        for _, S in ipairs(P.Slabs) do if X >= S.X1 and X <= S.X2 and Y >= S.Y1 and Y <= S.Y2 then return true end end
        return false
    end
    local function Box(W, T)
                                                                                                   
        local A1, A2 = T - Length / 2, T + Length / 2
        local In = W.Fixed - W.N.X * Depth - W.N.Y * Depth
        if W.N.X ~= 0 then return Rect(W.Fixed, In, A1, A2) end
        return Rect(A1, A2, W.Fixed, In)
    end
    local function Free(W, T)
        if T - Length / 2 < W.Min + 30 or T + Length / 2 > W.Max - 30 then return false end
        local R = Box(W, T)
        if Overlaps(R, Stairs) then return false end
        for _, H in ipairs(P.Holes) do if Overlaps(R, H) then return false end end
        for _, M in ipairs(Machines) do if Overlaps(R, M) then return false end end
        for _, C in ipairs({ { R.X1 + 1, R.Y1 + 1 }, { R.X1 + 1, R.Y2 - 1 }, { R.X2 - 1, R.Y1 + 1 }, { R.X2 - 1, R.Y2 - 1 },
            { (R.X1 + R.X2) / 2, (R.Y1 + R.Y2) / 2 } }) do
            if not OnFloor(C[1], C[2]) then return false end
        end
        return true
    end
    for _, W in ipairs(Walls) do
        local Reach = W.Max - W.Min
        for Step = 0, math.ceil(Reach / 25) do
            for _, Sign in ipairs(Step == 0 and { 1 } or { 1, -1 }) do
                local T = math.floor((W.Foot + Sign * Step * 25) / 25 + 0.5) * 25
                if Free(W, T) then
                    local Out, At = {}, T - Length / 2
                    for _, K in ipairs(Kinds) do
                        local S = K.S
                        local Mid = At + S.Wide
                        At = At + 2 * S.Wide + Panel.Spacing
                                                                                               
                        local In = Panel.Plate + S.Deep
                        local BX = (W.N.X ~= 0 and W.Fixed or Mid) - W.N.X * In
                        local BY = (W.N.X ~= 0 and Mid or W.Fixed) - W.N.Y * In
                                                                                    
                        local Yaw = math.deg(math.atan(W.N.Y, W.N.X) - math.atan(S.B.Y, S.B.X))
                        Yaw = (Yaw % 360 + 360) % 360
                                                                                               
                        local WA = { X = -W.N.Y, Y = W.N.X }
                        Out[#Out + 1] = { Kind = K.Kind, X = BX - S.Along * W.N.X - S.Side * WA.X, Y = BY - S.Along * W.N.Y - S.Side * WA.Y, Yaw = Yaw }
                    end
                    return Out, W.Name
                end
            end
        end
    end
    return nil, string.format("no free stretch of wall %.1f m long near the stairs on both floors", Length / 100)
end

function Panel.PlaceNow(Place, Area)
    local P = Plan(Place, Area)
    local Kinds, Missing = {}, {}
    local At = { X = (Area.X1 + Area.X2) / 2, Y = (Area.Y1 + Area.Y2) / 2, Z = Area.Z - 3000 }
    for _, Kind in ipairs(Panel.Kinds) do
        local Class, Def = Panel.Assets(Kind)
        local M = Class and Def and Panel.Measure(Class, At) or nil
        if M then
            local S = Floors.PanelShape(M)
            Kinds[#Kinds + 1] = { Kind = Kind, Class = Class, Def = Def, S = S }
            Log(string.format("floor sockets: a %s Repeater is %.0f x %.0f x %.0f cm, %d socket(s), its side without sockets (%.0f, %.0f)",
                Kind, 2 * M.Box.EX, 2 * M.Box.EY, M.Box.Top, #M.Ports, S.B.X, S.B.Y))
        else
            Missing[#Missing + 1] = Kind .. (Class == nil and " (no class)" or Def == nil and " (no build entry)" or " (couldn't measure it)")
        end
    end
    if #Missing > 0 then Log("floor sockets: left out: " .. table.concat(Missing, ", ")) end
    if #Kinds == 0 then return false, "none of the game's repeaters could be found" end
    local Spots, Wall = Floors.PanelSpot(Place, Area, P, Kinds, Machines())
    if Spots == nil then return false, Wall end
    local Manager = FindFirstOf("BaquBuildManager")
    if not Valid(Manager) then return false, "the game's build manager isn't there" end
    local Saved, Made, Failed = {}, 0, nil
    for i, K in ipairs(Kinds) do
        for _, Up in ipairs({ false, true }) do
            local Z = Place.Z + (Up and Height or 0)
            local Actor = Panel.Spawn(K.Class, Spots[i].X, Spots[i].Y, Z, Spots[i].Yaw)
            if Valid(Actor) then
                local Ok, Err = pcall(function() Manager:RegisterExistingActor(Actor, K.Def, nil, 0) end)
                if Ok and Try(function() return Manager:IsRegistered(Actor) end) == true then
                    Made = Made + 1
                    Saved[#Saved + 1] = { Kind = K.Kind, X = Spots[i].X, Y = Spots[i].Y, Z = Z, Yaw = Spots[i].Yaw }
                else
                    Failed = Failed or (Ok and "the game didn't list it" or tostring(Err))
                    pcall(function() Actor:K2_DestroyActor() end)
                end
            else
                Failed = Failed or ("couldn't spawn a " .. K.Kind .. " Repeater")
            end
        end
    end
    if Made == 0 then return false, "no repeater could be placed: " .. tostring(Failed) end
    Panel.Write({ For = Panel.Sig(Place), Spots = Saved })
    Panel.Spots = Saved
    Log(string.format("floor sockets: placed %d repeater(s) against the %s wall by the stairs, %s on each floor at (%.0f, %.0f)..(%.0f, %.0f)%s",
        Made, Wall, table.concat((function() local N = {} for _, K in ipairs(Kinds) do N[#N + 1] = K.Kind end return N end)(), ", "),
        Spots[1].X, Spots[1].Y, Spots[#Spots].X, Spots[#Spots].Y, Failed and (" (some failed: " .. Failed .. ")") or ""))
    return true, string.format("Floor sockets: %s on both floors against the wall by the stairs", Made == 2 * #Kinds and "a socket of each kind" or Made .. " sockets")
end

                                                                                             
                                                                                          
function Panel.Place()
    if not Floors.SocketsOn or not DCT.IsHost() then return nil end
    local Place, Area = State.Place, State.Area or HallArea()
    if Place == nil or Area == nil or not Valid(State.Actor) then return nil end
    local Saved = Panel.Read()
    if Saved.Off or Saved.For == Panel.Sig(Place) then return nil end
    Guard("floor sockets")
    local Ok, Done, Message = pcall(Panel.PlaceNow, Place, Area)
    if not Ok then Done, Message = false, tostring(Done) end
    if not Done then Log("floor sockets: no panel placed: " .. tostring(Message)) end
    return Done, Message
end

                                                                       
function Panel.Remove()
    local Saved = Panel.Read()
    local Removed = 0
    if #Saved.Spots > 0 then
        Panel.Spots = Saved.Spots
        local Doomed = {}
        local Manager = FindFirstOf("BaquBuildManager")
        if Valid(Manager) then
            pcall(function()
                local Kept = Manager.Placed                                                                                                                       
                Kept:ForEach(function(_, Element)
                    local Entry = Element:get()
                    local Id = Try(function() return Entry.Definition:GetFName():ToString() end) or ""
                    if Panel.IsEntry(Entry, Id) then Doomed[#Doomed + 1] = Entry.Actor end
                end)
            end)
        end
        for _, Actor in ipairs(Doomed) do
            if Valid(Actor) and pcall(function() Actor:K2_DestroyActor() end) then Removed = Removed + 1 end
        end
    end
    if not Saved.Off then os.remove(Panel.File) end
    Panel.Spots = nil
    return Removed
end

                                                                                

                                                                                               
                                                                                               
                                                                
local function BuildHere(Mode)
    if not DCT.InGame() then return false, "Load a save first" end
    local Pawn = DCT.GetPawn()
    if Pawn == nil then return false, "No character" end
    local Area = HallArea()
    if Area == nil then return false, "Couldn't find the hall's build area" end

    local L = Pawn:K2_GetActorLocation()
    local Half = Try(function() return Pawn.CapsuleComponent:GetScaledCapsuleHalfHeight() end) or 80
    if L.Z - Half - Area.Z > 60 then return false, "Stand on the ground floor first" end

                                                                     
    local F = Pawn:GetActorForwardVector()
    local Yaw
    if math.abs(F.X) >= math.abs(F.Y) then Yaw = F.X >= 0 and 0 or 180 else Yaw = F.Y >= 0 and 90 or 270 end
    local DX, DY = math.cos(math.rad(Yaw)), math.sin(math.rad(Yaw))
    local function Snap(V) return math.floor(V / 25 + 0.5) * 25 end
    local Place = { X = Snap(L.X + DX * Gap), Y = Snap(L.Y + DY * Gap), Z = Area.Z, Yaw = Yaw, Mode = Mode, Hall = HallClass(), Paid = 0 }

    local Stairs = StairRect(Place, 0)
    if Stairs.X1 < Area.X1 + 25 or Stairs.X2 > Area.X2 - 25 or Stairs.Y1 < Area.Y1 + 25 or Stairs.Y2 > Area.Y2 - 25 then
        return false, string.format("The stairs (%.2f m long, starting %.1f m in front of you) don't fit there: face into the room",
            Run / 100, Gap / 100)
    end
    local P = Plan(Place, Area)
    if not P.Landing then
        return false, Mode == "gallery" and "The stairs would end over the open middle: face another way, or start them elsewhere"
            or "The stairs would end at a wall: face into the room"
    end

    local Footprint = StairRect(Place, 20)
    local Under, Over = {}, {}
    for _, M in ipairs(Machines()) do
        local Up = M.Z1 >= Area.Z + Height - 5
        if not Up and Overlaps(M, Footprint) then
            Log(string.format("in the way of the stairs: %s, x %.0f..%.0f, y %.0f..%.0f, z %.0f..%.0f (by its %s)", M.Name, M.X1, M.X2,
                M.Y1, M.Y2, M.Z1, M.Z2, M.From))
            return false, "In the way of the stairs: " .. M.Name .. ". Move it, or start the stairs somewhere else"
        end
        if Up then
            for _, H in ipairs(P.Holes) do if Overlaps(M, H) then Over[#Over + 1] = M break end end
        elseif M.Z2 > Area.Z + Height - Slab - 2 then
            local Inner = { X1 = M.X1 + 2, X2 = M.X2 - 2, Y1 = M.Y1 + 2, Y2 = M.Y2 - 2 }
            for _, S in ipairs(P.Slabs) do if Overlaps(Inner, S) then Under[#Under + 1] = M break end end
        end
    end
    local function List(T, WithTop)
        local Parts = {}
        for i = 1, math.min(#T, 3) do
            Parts[#Parts + 1] = WithTop and string.format("%s (%.1f m tall, at %.0f, %.0f)", T[i].Name, (T[i].Z2 - Area.Z) / 100,
                (T[i].X1 + T[i].X2) / 2, (T[i].Y1 + T[i].Y2) / 2) or T[i].Name
            if WithTop then
                Log(string.format("  %s: z %.0f..%.0f, x %.0f..%.0f, y %.0f..%.0f (by its %s)", T[i].Name, T[i].Z1, T[i].Z2,
                    T[i].X1, T[i].X2, T[i].Y1, T[i].Y2, T[i].From))
            end
        end
        return table.concat(Parts, ", ") .. (#T > 3 and string.format(" and %d more", #T - 3) or "")
    end
    if #Under > 0 then
        Log("too tall to go under the floor: " .. List(Under, true))
        return false, string.format("Too tall to fit under the floor (its underside is %.2f m up): %s. Move or remove %s first",
            (Height - Slab) / 100, List(Under, true), #Under == 1 and "it" or "them")
    end
    if #Over > 0 then
        Log("upstairs, over an opening: " .. List(Over, true))
        return false, "Upstairs over where an opening would be: " .. List(Over) .. ". Start the stairs somewhere else"
    end

    local Ok, Reason = Build(Place)
    if not Ok then return false, Reason end
    SavePlace(Place)
    State.LoggedOnIt = -1
    return true, string.format("Second floor built (%s). Walk up the stairs and build on it", Modes[Mode])
end

function Floors.BuildWhole() return BuildHere("whole") end
function Floors.BuildGallery() return BuildHere("gallery") end

function Floors.Remove()
    local Had = Valid(State.Actor) or LoadPlace() ~= nil
    if DCT.IsHost() then
        local Ok, Gone = pcall(Panel.Remove)
        if Ok and Gone > 0 then Log(string.format("floor sockets: took the panel's %d repeater(s) away with the floor", Gone)) end
    end
    Destroy()
    GuardClear()
    State.Place, State.TopRects = nil, nil
    SavePlace(nil)
    if not Had then return false, "There's no second floor" end
    return true, "Second floor removed (machines upstairs stay where they are, in the air)"
end

function Floors.LightsOn() return LightsWanted() end

                                                                                               
                                                                                   
function Floors.Stairs()
    local Place = State.Place
    if Place == nil or not Valid(State.Actor) then return nil end
    return {
        Place = Place, Height = Height, Run = Run, Tread = Tread, Steps = Steps, Width = StairWidth, Well = Well,
        Slab = Slab, Room = State.Area,
        ToWorld = function(X, Y) return ToWorld(Place, X, Y) end,
        ToLocal = function(X, Y) return ToLocal(Place, X, Y) end,
    }
end

                                                                                  
function Floors.LookMaterial() return HallMaterial() end

function Floors.LightsDescribe()
    if not LightsWanted() then return "off", "Dim" end
    if Valid(State.Actor) then return string.format("on, %d light(s)", #(State.Lights or {})), "On" end
    return "on", "On"
end

function Floors.ToggleLights()
    if not DCT.IsHost() then return false, "Only the host can switch the second floor's lights" end
    local On = not LightsWanted()
    SetLightsWanted(On)
    if not Valid(State.Actor) then
        return true, On and "Lights will be hung under the second floor when it's built" or "No lights under the second floor"
    end
    if not On then
        return true, string.format("Lights under the second floor switched off (%d removed)", RemoveLights())
    end
    RemoveLights()
    Guard("lights")
    local Ok, Made = pcall(AddLights, State.Actor, State.Place, State.Slabs or {}, State.Area or HallArea())
    if not Ok then return false, "Couldn't hang the lights: " .. tostring(Made) end
    return true, string.format("%d light(s) hung under the second floor", Made)
end

                                                           
local function Upstairs()
    local Place = State.Place
    local Manager = FindFirstOf("BaquBuildManager")
    if Place == nil or not Valid(Manager) then return 0, "" end
    local Count, Names = 0, {}
    pcall(function()
        local Kept = Manager.Placed                                                                                                                       
        Kept:ForEach(function(_, Element)
            local Entry = Element:get()
            local Name = Try(function() return Entry.Definition:GetFName():ToString() end) or ""
            if Name:find("DA_Part_", 1, true) == 1 or IsRingEntry(Entry, Name) or Panel.IsEntry(Entry, Name) then return end
            local L = Try(function() return Entry.Actor:K2_GetActorLocation() end)
            if L == nil or L.Z < Place.Z + Height - 40 or L.Z > Place.Z + Height + 300 then return end
            Count = Count + 1
            if #Names < 3 then Names[#Names + 1] = string.format("%s at z %.0f", DefinitionName(Entry.Definition), L.Z) end
        end)
    end)
    return Count, table.concat(Names, ", ")
end

function Floors.Describe()
    if not Valid(State.Actor) then return "none", "Dim" end
    if os.clock() - State.OnItAt > 1 then
        State.OnItAt = os.clock()
        State.OnIt, State.OnItText = Upstairs()
    end
    local Kind = Modes[State.Place and State.Place.Mode or ""] or "built"
    if State.OnIt == 0 then return Kind .. ", nothing upstairs yet", "On" end
    return string.format("%s, %d machine(s) upstairs", Kind, State.OnIt), "On"
end

                                                                                                              

                                                                                                
                                                                                                
                                                                                           
Floors.PriceShare = 0.5
local FallbackPrice = 100000000                                           
local MinHallHeight = 850                                                                            
local Prices = { Costs = nil, Logged = false }

                                                                                       
local HallCache = { Hall = nil, At = -100 }
local function CachedHall()
    if Valid(HallCache.Hall) and os.clock() - HallCache.At < 3 then return HallCache.Hall end
    HallCache.Hall, HallCache.At = ActiveHall(), os.clock()
    return HallCache.Hall
end

                                                                                         
local function HallCosts()
    for _, Catalog in ipairs(FindAllOf("DCTProgressionCatalog") or {}) do
        if Valid(Catalog) then
            local Costs = {}
            pcall(function()
                local Kept = Catalog.HallStages                                                                                                                       
                Kept:ForEach(function(_, Element)
                    Costs[#Costs + 1] = tonumber(Try(function() return Element:get().Cost end)) or 0
                end)
            end)
            if #Costs > 0 then return Costs end
        end
    end
    return nil
end

                                                
local function Round(Value)
    if Value < 1000 then return math.floor(Value + 0.5) end
    local Unit = 10 ^ (math.floor(math.log(Value, 10)) - 2)
    return math.floor(math.floor(Value / Unit + 0.5) * Unit + 0.5)
end

                                                                            
function Floors.Prices()
    if Prices.Costs == nil then Prices.Costs = HallCosts() or false end
    local Hall = CachedHall()
    local Stage = Hall and Try(function() return Hall.Stage end)
    local Costs = Prices.Costs or {}
    local Base, From = Stage and Costs[Stage + 1], "the hall's own price"
    if not Base or Base <= 0 then
        Base, From = 0, "the dearest hall's price"
        for _, Cost in ipairs(Costs) do Base = math.max(Base, Cost) end
    end
    if Base <= 0 then Base, From = FallbackPrice / Floors.PriceShare, "a fixed price (the game's hall prices couldn't be read)" end
    local Whole = Round(Base * Floors.PriceShare)
    local Out = { whole = Whole, gallery = Round(Whole * 0.75) }
    if not Prices.Logged then
        Prices.Logged = true
        local List = {}
        for i, Cost in ipairs(Costs) do List[#List + 1] = string.format("stage %d $%s", i - 1, DCT.FormatShort(Cost)) end
        Log(string.format("prices: whole room $%s, 75%% $%s, from %s (hall prices: %s; this hall is stage %s)",
            DCT.FormatShort(Out.whole), DCT.FormatShort(Out.gallery), From, #List > 0 and table.concat(List, ", ") or "none read",
            tostring(Stage)))
    end
    return Out, From
end

                                                                                              
                                                                                    
function Floors.Info()
    local Hall = CachedHall()
    local Place = State.Place
    local Info = {
        Built = Valid(State.Actor) and Place ~= nil,
        Mode = Place and Place.Mode or nil,
        Paid = Place and Place.Paid or 0,
        Hall = Hall and Try(function() return Hall.LocationName:ToString() end) or nil,
        HallHeight = Hall and Try(function() return Hall.Height end) or nil,
        Upstairs = 0,
    }
    Info.ModeName = Info.Mode and Modes[Info.Mode] or nil
    Info.Fits = Hall ~= nil and (Info.HallHeight == nil or Info.HallHeight >= MinHallHeight)
    Info.Shield = Place and Place.Shield or 0
    Info.ShieldPrice = Floors.ShieldPrice()
    Info.ShieldWorks = Floors.ShieldingWorks()
    if Info.Built then
        if os.clock() - State.OnItAt > 1 then
            State.OnItAt = os.clock()
            State.OnIt, State.OnItText = Upstairs()
        end
        Info.Upstairs = State.OnIt or 0
    end
    return Info
end

                                                                       
                                                                     
function Floors.Buy(Mode, Price)
    if not Modes[Mode] then return false, "Unknown kind of floor" end
    if Valid(State.Actor) then return false, "There's a second floor already: remove it first" end
    if not DCT.IsHost() then return false, "Only the host can build the second floor" end
    local Info = Floors.Info()
    if not Info.Fits then return false, "The second floor needs a hall at least 8.5 m high (the Datacenter Hall)" end
    Price = math.tointeger(Price) or 0
    local Money = DCT.GetMoney()
    if Money and Money < Price then return false, "Not enough money: this floor costs $" .. DCT.FormatShort(Price) end
    local Ok, Message = BuildHere(Mode)
    if not Ok then return false, Message end
    if Price > 0 then
        local Paid, Why = DCT.AddMoney(-Price, DCT.Finance.Construction)
        if Paid and State.Place then
            State.Place.Paid = Price
            SavePlace(State.Place)
        elseif not Paid then
            Log("bought, but the money couldn't be taken: " .. tostring(Why))
        end
    end
    Log(string.format("bought: %s for $%s", Modes[Mode], DCT.FormatShort(Price)))
    Panel.Tried = true
    local Placed = Panel.Place()
    return true, string.format("Second floor bought (%s, $%s). Walk up the stairs and build on it%s", Modes[Mode], DCT.FormatShort(Price),
        Placed and "; floor sockets stand against the wall by the stairs" or "")
end

                                                                                                  
                                                                                                 
                                                                                                   
                                                                                                 
                                                                                                 
                                                                                                  
             
Floors.ShieldShare = 0.25

                                                                               
function Floors.ShieldPrice()
    local Prices = Floors.Prices()
    local Mode = State.Place and State.Place.Mode or "whole"
    return Round((Prices[Mode] or Prices.whole) * Floors.ShieldShare)
end

function Floors.Shielded() return State.Place ~= nil and (State.Place.Shield or 0) > 0 end

                                                          
function Floors.BuyShield(Price)
    if not Valid(State.Actor) or State.Place == nil then return false, "There's no second floor to shield" end
    if Floors.Shielded() then return false, "The second floor is shielded already" end
    if not Floors.ShieldingWorks() then return false, "Shielding can't work: see UE4SS.log (\"shield rings\")" end
    if not DCT.IsHost() then return false, "Only the host can shield the second floor" end
    Price = math.tointeger(Price) or 0
    local Money = DCT.GetMoney()
    if Money and Money < Price then return false, "Not enough money: shielding costs $" .. DCT.FormatShort(Price) end
    if Price > 0 then
        local Paid, Why = DCT.AddMoney(-Price, DCT.Finance.Construction)
        if not Paid then return false, "The money couldn't be taken: " .. tostring(Why) end
    end
    State.Place.Shield = math.max(Price, 1)
    SavePlace(State.Place)
    Log(string.format("radiation shielding bought for $%s", DCT.FormatShort(Price)))
    return true, string.format("Second floor shielded ($%s): the reactors upstairs get walled in, so their radiation stays upstairs", DCT.FormatShort(Price))
end

                                                                                                  
function Floors.Sell()
    if not DCT.IsHost() then return false, "Only the host can remove the second floor" end
    if not Valid(State.Actor) then return false, "There's no second floor" end
    local Count = Upstairs()
    if Count > 0 then
        return false, string.format("%d machine(s) stand upstairs: move or remove them first, or they'd float", Count)
    end
    local Paid = State.Place and ((State.Place.Paid or 0) + (State.Place.Shield or 0)) or 0
    local Ok, Message = Floors.Remove()
    if not Ok then return false, Message end
    local Back = math.floor(Paid / 2)
    if Back > 0 then
        DCT.AddMoney(Back, DCT.Finance.Construction)
        Log(string.format("removed, $%s paid back", DCT.FormatShort(Back)))
        return true, string.format("Second floor removed: $%s back (half its price)", DCT.FormatShort(Back))
    end
    return true, "Second floor removed"
end

                                                                                                                 

                                                                                             
                                                                                                 
                                          
                                                             
                                                                                                                        
                                                                    
                                                                                             
                                                                                                
                                                                                                 
                                                                                               
                                                                                                  
                                                                                              
                                                                                               
                       
  
                                                                                                   
                                                                                                 
                                                                                            
                                                                                            
  
                                                                                                
                                                                                                   
                                                                                             
                                                                                                 
                                                                                                  
                                                                                               
                                                                                                
                                                
local RulesFile = ModsDir .. "DCT_SecondFloor.floor.rules.txt"
local RulesGuardFile = ModsDir .. "DCT_SecondFloor.floor.rulesguard.txt"
local Rules = {
    Hooked = false, Enabled = true, Count = 0, Calls = 0, Errors = 0, Lines = 0, MaxLines = 80,
    Seen = {}, Manager = nil, Placed = nil, PlacedAt = -100, PlacedCount = -1, Dirty = false,
    Last = nil, LetThrough = 0, Silent = false, Shape = nil, Wrote = nil,
}

local function SetRulesWanted(On, Why)
    local File = io.open(RulesFile, "w")
    if File then File:write(On and "on\n" or ("off" .. (Why and (" " .. Why) or "") .. "\n")) File:close() end
end

                                                                                              
local function RulesWanted()
    local File = io.open(RulesFile, "r")
    if File == nil then return true end
    local Value = (File:read("*l") or ""):gsub("%s+$", "")
    File:close()
    if Value == "off" then
        SetRulesWanted(true)
        Log("neighbour rules: switched back on: an earlier version of the mod switched them off after the game was closed during their first checks, even without a crash")
        return true
    end
    return Value:find("^off") == nil
end

local function RulesGuard(Phase)
    local File = io.open(RulesGuardFile, "w")
    if File then File:write(Phase .. "\n") File:close() end
    Rules.GuardSince = os.clock()
end

local function RulesGuardDone(Why)
    if Rules.GuardSince == nil then return end
    Rules.GuardSince = nil
    os.remove(RulesGuardFile)
    Log("neighbour rules: " .. Why)
end

local function RulesLog(Key, Message)
    if Rules.Seen[Key] or Rules.Lines >= Rules.MaxLines then return end
    Rules.Seen[Key] = true
    Rules.Lines = Rules.Lines + 1
    Log("neighbour rules: " .. Message)
end

                                                                                                
                                                                                                  
                                                                                            
local function Trim(S) return ((S or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")) end

local function Named(Wanted)
    local W = Trim(Wanted)
    return function(M)
        for _, N in ipairs(M.Names) do
            if N == W or W:sub(1, #N + 1) == N .. " "
                or (#N >= 4 and #W >= 4 and (W:find(N, 1, true) or N:find(W, 1, true))) then
                return true
            end
        end
        return false
    end
end
local function IsDesk(M) return M.Number ~= nil end
local function IsReactor(M) return M.Id:find("Reactor", 1, true) ~= nil end

                                        
                                                                                               
                                                        
                                                                                                
                                                  
                                                              
                                                                                               
                                                                                                  
                                                                                              
                                                                                           
local function MakeRule(Label, R)
    local Base, Number = Label:match("^(.-)%s+(%d+)$")
    if Number and Base:lower() == "desk" then
        Number = tonumber(Number)
        R.Label, R.Exact, R.Kind, R.Unique = Label, function(M) return M.Number == Number end, R.Kind or IsDesk, true
        return R
    end
    local Like = Named(Label)
    R.Label, R.Exact, R.Kind = Label, Like, R.Kind or Like
    return R
end

local Dash = "%s*[\226\128\147%-]+%s*"                                    
local CellMargin = 60                                                                       
local SocketMargin = 75                                                                                   

                                
local function Distance(Text)
    local N, Unit = (Text or ""):match("([%d%.,]+)%s*(c?m)")
    N = N and tonumber((N:gsub(",", ".")))
    if not N then return 200 end
    return Unit == "cm" and N or N * 100
end

                                                                                                 
                                                                                  
                                                                                                  
                                                                                                
                                                                                                   
                                                                                                   
                                                                                                  
                                                                                                     
                                                                                                   
                                                                                                  
                                                                                                  
                        
local function Neighbour(Reason)
    local R = Reason:gsub("%s+$", "")
    local Low = R:lower()
    if Low:find("faces? a wall$") or Low:find("there is a wall$") or Low:find("to the wall$") then return nil end
    local Name = R:match("sockets of (.-) free$")
    if Name then return MakeRule(Name, { Cell = true, Margin = CellMargin, Sockets = true }) end
    Name = R:match("^Leave room in front of the service kit of (.+)$") or R:match("^Leave the cell behind (.-) free$")
    if Name then return MakeRule(Name, { Cell = true, Margin = CellMargin }) end
    Name = R:match(Dash .. "(.-) stands there$")
    if Name then
        local Clear = R:match("^Keep (.-) clear around the ")
        return MakeRule(Name, { Cell = true, Margin = Clear and Distance(Clear) + 30 or CellMargin })
    end
    if Low:find("^keep the parcel station clear") then return MakeRule("parcel station", { Cell = true, Margin = CellMargin }) end
    Name = R:match("^Keep (.-) clear" .. Dash .. "nothing goes on top of it$")
    if Name then return MakeRule(Name, { Cell = true, Margin = CellMargin }) end
    local Clear
    Clear, Name = R:match("^Keep (.-) clear around the (.+)$")
    if Name then return MakeRule(Name, { Cell = true, Margin = Distance(Clear) + 30 }) end
    Name = R:match("radiation zone %((.-)%)")
    if Name then return MakeRule(Name, { Reach = 2000, Radiation = true }) end
    if Low:find("another reactor", 1, true) then
        return { Label = "reactor(s)", Exact = IsReactor, Kind = IsReactor, Reach = 1500 }
    end
    Name = R:match("^[Tt]oo close to (.-)%s*$")
    if Name then
        local Bare, Radiation = Name:gsub(Dash .. "radiation$", "")
        if Radiation > 0 then return MakeRule(Bare, { Reach = 2000, Radiation = true, Kind = IsReactor }) end
        if not Bare:lower():find("wall", 1, true) then return MakeRule(Bare, { Reach = 600 }) end
    end
end

local function FloorOf(Z) return Z >= State.Place.Z + Height - 60 and "upstairs" or "downstairs" end

                                               

                                                                                               
                                                                                            
                                                    
local function Box(X, Y, Yaw, Extent, Center, Default)
    local EX, EY, CX, CY = Default or 60, Default or 60, 0, 0
    if Extent then EX, EY = Extent.X, Extent.Y end
    if Center then CX, CY = Center.X, Center.Y end
    local C, S = math.cos(math.rad(Yaw or 0)), math.sin(math.rad(Yaw or 0))
    return { X = X + CX * C - CY * S, Y = Y + CX * S + CY * C,
        EX = math.abs(EX * C) + math.abs(EY * S), EY = math.abs(EX * S) + math.abs(EY * C) }
end

                                                                                                  
local function Gap(A, B)
    return math.max(math.abs(A.X - B.X) - A.EX - B.EX, math.abs(A.Y - B.Y) - A.EY - B.EY, 0)
end

local function SocketNear(B, P, Margin)
    return math.abs(P.X - B.X) <= B.EX + Margin and math.abs(P.Y - B.Y) <= B.EY + Margin
end

                                                                                         
local function Footprint(Def)
    local E, C
    pcall(function()
        if Def.bAutoFootprint ~= false then return end
        local FE, FC = Def.FootprintExtent, Def.FootprintCenter
        if type(FE.X) == "number" and FE.X > 1 then
            E = { X = FE.X, Y = FE.Y }
            C = { X = FC.X, Y = FC.Y }
        end
    end)
    return E, C
end

local function QuatYaw(Q)
    local Ok, Yaw = pcall(function()
        return math.deg(math.atan(2 * (Q.W * Q.Z + Q.X * Q.Y), 1 - 2 * (Q.Y * Q.Y + Q.Z * Q.Z)))
    end)
    return Ok and Yaw or 0
end

local function Each(List, Fn)
    if type(List) == "table" then for _, V in ipairs(List) do Fn(V) end return end
    List:ForEach(function(_, E) Fn(E:get()) end)
end

                                                                                                   
                                                                                                
                                          
local Shapes = {}
local Classes = {}

local function ClassOf(Path)
    local C = Classes[Path]
    if C == nil or not Valid(C) then
        C = StaticFindObject(Path)
        Classes[Path] = Valid(C) and C or false
    end
    return Classes[Path] or nil
end

local function IsA(Actor, Path)
    local C = ClassOf(Path)
    return C ~= nil and Try(function() return Actor:IsA(C) end) == true
end

local function ApplyShape(M, S)
    for _, N in ipairs(S.Names) do M.Names[#M.Names + 1] = N end
    M.Ports = S.Ports
    if M.Rough and S.Bounds then M.Box, M.Rough = S.Bounds, false end
end

local function FillShape(Job)
    local Actor = Job.Actor
    if not Valid(Actor) then return end
    local S = { Key = Job.Key, Names = {}, Ports = {} }
    local Fields = {}
    if IsA(Actor, "/Script/AITycoon.DCTUtilityActor") then Fields = { "CustomName", "DeviceName" }
    elseif IsA(Actor, "/Script/AITycoon.DCTServerRack") then Fields = { "CustomRackName", "RackName" }
    elseif IsA(Actor, "/Script/AITycoon.DCTBotStation") then Fields = { "CustomName" } end
    for _, Field in ipairs(Fields) do
        local V = Try(function() return Actor[Field]:ToString() end)
        if type(V) == "string" and V ~= "" then S.Names[#S.Names + 1] = Trim(V) end
    end
    local PortClass = ClassOf("/Script/AITycoon.DCTCablePortComponent")
    if PortClass then
        pcall(function()
            local List = Actor:K2_GetComponentsByClass(PortClass)                                      
            Each(List, function(C)
                local P = Valid(C) and Try(function() return C:K2_GetComponentLocation() end)
                if P then S.Ports[#S.Ports + 1] = { X = P.X, Y = P.Y } end
            end)
        end)
    end
    if Job.Rough then
        local Origin, Extent = {}, {}
        if pcall(function() Actor:GetActorBounds(true, Origin, Extent, false) end) and type(Extent.X) == "number" and Extent.X > 1 then
            S.Bounds = { X = Origin.X, Y = Origin.Y, EX = Extent.X, EY = Extent.Y }
        end
    end
    Shapes[Job.Address] = S
    local M = Rules.ByAddress and Rules.ByAddress[Job.Address]
    if M and M.Key == Job.Key then ApplyShape(M, S) end
end

                                                                                                 
                                                                                                  
                                                                                              
                                                                                
local function RefreshPlaced(Manager, Count)
    local Out, ByAddress, Jobs = {}, {}, {}
    local Ok, Err = pcall(function()
        local Kept = Manager.Placed                                                                                                                       
        Kept:ForEach(function(_, Element)
            local Entry = Element:get()
            local Def = Entry.Definition
            local Id = Try(function() return Def:GetFName():ToString() end) or ""
            if IsRingEntry(Entry, Id) or Id:find("DA_Part_", 1, true) == 1 then return end                          
            local Actor = Entry.Actor
            local L = Try(function() return Actor:K2_GetActorLocation() end)
            if not L then return end
            local Yaw = Try(function() return Actor:K2_GetActorRotation().Yaw end) or 0
            local Class = Try(function() return Actor:GetClass():GetFName():ToString() end) or ""
            local Extent, Center = Footprint(Def)
            local Name = DefinitionName(Def)
            local M = { Name = Name, Names = { Trim(Name) }, X = L.X, Y = L.Y, Z = L.Z, Id = Id,
                Box = Box(L.X, L.Y, Yaw, Extent, Center, 150), Rough = Extent == nil, Ports = nil,
                Number = Class:find("Workstation", 1, true) and Try(function() return Actor.Number end) or nil,
                Address = Try(function() return Actor:GetAddress() end),
                Key = string.format("%.0f|%.0f|%.0f|%.0f", L.X, L.Y, L.Z, Yaw) }
            Out[#Out + 1] = M
            if M.Address then
                ByAddress[M.Address] = M
                local S = Shapes[M.Address]
                if S and S.Key == M.Key then ApplyShape(M, S)
                else Jobs[#Jobs + 1] = { Actor = Actor, Address = M.Address, Key = M.Key, Rough = M.Rough } end
            end
        end)
    end)
    if not Ok then
        RulesLog("list", "couldn't list the placed machines (" .. tostring(Err) .. ")")
        return
    end
    Rules.Placed, Rules.ByAddress, Rules.Jobs = Out, ByAddress, Jobs
    Rules.PlacedAt, Rules.PlacedCount, Rules.Dirty = os.clock(), Count, false
    local Desks, Up, ReactorsUp, ReactorsDown = {}, 0, 0, 0
    for _, M in ipairs(Out) do
        if M.Number then Desks[#Desks + 1] = tostring(M.Number) end
        local Upper = FloorOf(M.Z) == "upstairs"
        if Upper then Up = Up + 1 end
        if IsReactor(M) then
            if Upper then ReactorsUp = ReactorsUp + 1 else ReactorsDown = ReactorsDown + 1 end
        end
    end
    RulesLog("listed", string.format("placed things listed: %d (%d upstairs), desks numbered %s; reactors: %d downstairs, %d upstairs",
        #Out, Up, #Desks > 0 and table.concat(Desks, ", ") or "none found", ReactorsDown, ReactorsUp))
end

local function KeepPlacedFresh()
    if not (Rules.Hooked and Rules.Enabled and State.Place ~= nil) then return end
    if not Valid(Rules.Manager) then Rules.Manager = FindFirstOf("BaquBuildManager") end
    local Manager = Rules.Manager
    if not Valid(Manager) then return end
    local Count = Try(function() return Manager.Placed:GetArrayNum() end) or -1
    if Rules.Dirty or Rules.Placed == nil or Count ~= Rules.PlacedCount or os.clock() - Rules.PlacedAt > 4 then
        RefreshPlaced(Manager, Count)
    end
                                                                           
    local Jobs = Rules.Jobs
    if Jobs and #Jobs > 0 then
        for _ = 1, math.min(20, #Jobs) do FillShape(table.remove(Jobs)) end
        if #Jobs == 0 and not Rules.ShapesLogged then
            Rules.ShapesLogged = true
            local Ports, With = 0, 0
            for _, M in ipairs(Rules.Placed or {}) do
                if M.Ports and #M.Ports > 0 then With, Ports = With + 1, Ports + #M.Ports end
            end
            RulesLog("shapes", string.format("sockets found on %d of %d placed things (%d sockets)", With, #(Rules.Placed or {}), Ports))
        end
    end
end

                                                                                                
                                    
local function PlacedFresh()
    return Rules.Placed ~= nil and not Rules.Dirty and os.clock() - Rules.PlacedAt < 6
end

local function ReasonOf(Check)
    return Try(function()
        local V = Check.Reason
        if type(V) == "string" then return V end
        return V:ToString()
    end) or ""
end

                                                             
local function InTheWay(Rule, B, M, X, Y)
    if Rule.Reach then return math.sqrt((M.X - X) ^ 2 + (M.Y - Y) ^ 2) <= Rule.Reach end
    if Rule.Sockets and M.Ports and #M.Ports > 0 then
        for _, P in ipairs(M.Ports) do
            if SocketNear(B, P, SocketMargin) then return true end
        end
        return false
    end
    return Gap(B, M.Box) <= Rule.Margin
end

                                                                                                   
                                         
local function Decide(Check, Req)
    if Check.bAllowed ~= false then return false end
    local Reason = ReasonOf(Check)
    local T = Req.Transform.Translation
    local X, Y, Z = T.X, T.Y, T.Z
    local Def = Req.Definition
    local Spot = FloorOf(Z)
    local What = DefinitionName(Def)
    local At = string.format("(%.0f, %.0f, %.0f)", X, Y, Z)
    local Rot = Try(function() return Req.Transform.Rotation end)
    local Yaw = Rot and QuatYaw(Rot) or 0
    local Key = string.format("%s|%.0f|%.0f|%.0f|%.0f|%s", What, X, Y, Z, Yaw, Reason)
    if Rules.Last and Rules.Last.Key == Key and os.clock() - Rules.Last.At < 0.25 then return Rules.Last.Allow end
    local Shielded = Floors.Shielded()
                                                                                                
                             
    if Reason:lower():find("entrance would be in the radiation zone", 1, true) then
        local Allow = Spot == "upstairs" and Shielded
        if Allow then Rules.LetThrough = Rules.LetThrough + 1 end
        RulesLog((Allow and "yes|" or "no|") .. Spot .. What .. Reason, string.format("%s %s: %s at %s - \"%s\" (%s)",
            Allow and "let through" or "kept the refusal", Spot, What, At, Reason,
            Spot ~= "upstairs" and "on the entrance's own floor" or (Shielded and "the entrance is on the ground floor, under the shielded floor"
                or "radiation goes through the floor until it is shielded")))
        Rules.Last = { Key = Key, At = os.clock(), Allow = Allow }
        return Allow
    end
    local Rule = Neighbour(Reason)
    if not Rule then
        if Reason ~= "" then
            RulesLog("other|" .. Spot .. What .. Reason, string.format("refused %s, not a neighbour rule (left alone): %s at %s - \"%s\"", Spot, What, At, Reason))
        end
        return false
    end
    if Rule.Radiation and not Shielded then
        RulesLog("unshielded|" .. Spot .. What .. Reason, string.format("kept the refusal %s: %s at %s - \"%s\" (radiation goes through the floor until it is shielded)",
            Spot, What, At, Reason))
        return false
    end
    if not PlacedFresh() then
        RulesLog("stale", "the list of placed machines wasn't up to date yet, so a refusal was kept (it is read while build mode is open)")
        return false
    end
    local Extent, Center = Footprint(Def)
    local B = Box(X, Y, Yaw, Extent, Center, 100)
    local Same, SameAny, Other, Near = 0, 0, 0, {}
    local Moving = Try(function() return Req.MoveTarget:GetAddress() end)
    for _, M in ipairs(Rules.Placed) do
        if Moving == nil or M.Address ~= Moving then
            local Close = InTheWay(Rule, B, M, X, Y)
            if FloorOf(M.Z) == Spot then
                if Close then
                    SameAny = SameAny + 1
                    if #Near < 3 then Near[#Near + 1] = M.Name end
                    if Rule.Kind(M) then Same = Same + 1 end
                end
            elseif (Close or Rule.Unique) and Rule.Exact(M) then
                Other = Other + 1
            end
        end
    end
    local Allow = Same == 0 and (Other > 0 or (Rule.Cell == true and Spot == "upstairs" and SameAny == 0))
    local Range = Rule.Reach and string.format("within %.0f m", Rule.Reach / 100) or "in the way"
    if Allow then
        Rules.LetThrough = Rules.LetThrough + 1
        RulesLog("yes|" .. Spot .. What .. Reason, string.format("let through %s: %s at %s - the game said \"%s\", but %s",
            Spot, What, At, Reason, Other > 0 and (Rule.Unique and Rule.Label .. " is on the other floor"
                or string.format("the %d %s %s %s on the other floor", Other, Rule.Label, Range, Other == 1 and "is" or "are all"))
                or "nothing on this floor is in the way (the map's own things are all downstairs)"))
    else
        RulesLog("no|" .. Spot .. What .. Reason, string.format("kept the refusal %s: %s at %s - \"%s\": %d like it %s on the same floor, %d %s on the other; in the way on this floor: %s",
            Spot, What, At, Reason, Same, Range, Other, Rule.Label, #Near > 0 and table.concat(Near, ", ") or "nothing"))
    end
    Rules.Last = { Key = Key, At = os.clock(), Allow = Allow }
    return Allow
end

                                                                                                    
local function Counted()
    Rules.Count = Rules.Count + 1
    if Rules.Count == 1 then RulesGuard("first calls")
    elseif Rules.Count == 3 then RulesGuardDone("the game's rule check went through the hook 3 times without trouble") end
end

local function Active() return Rules.Enabled and Valid(State.Actor) and State.Place ~= nil end

                                                                                                  
                                                                                                 
                                                           
local function FindShape(...)
    local AnswerAt, RequestAt
    for I = 1, select("#", ...) do
        local P = select(I, ...)
        local V = Try(function() return P:get() end)
        if V ~= nil then
            if AnswerAt == nil and type(Try(function() return V.bAllowed end)) == "boolean" then
                AnswerAt = I
            elseif RequestAt == nil and Try(function() return V.Transform.Translation.X end) ~= nil then
                RequestAt = I
            end
        end
    end
    Log(string.format("neighbour rules: the hook gets %d value(s) after the context: the answer is %s, the request %s",
        select("#", ...), AnswerAt and ("#" .. AnswerAt) or "missing", RequestAt and ("#" .. RequestAt) or "missing"))
    if AnswerAt == nil or RequestAt == nil then return false end
    return { Answer = AnswerAt, Request = RequestAt }
end

                                                                                
local function RulesAfter(_, ...)
    Counted()
    if not Active() then return nil end
    if Rules.Shape == nil then Rules.Shape = FindShape(...) end
    if Rules.Shape == false then return nil end
    Rules.Calls = Rules.Calls + 1
    local Args = { ... }
    local Ok, Err = pcall(function()
        local Check = Args[Rules.Shape.Answer]:get()
        local Req = Args[Rules.Shape.Request]:get()
        if not Decide(Check, Req) then return end
        Check.bAllowed = true
        if Rules.Wrote == nil then
            Rules.Wrote = Check.bAllowed == true
            Log(Rules.Wrote and "neighbour rules: the game's answer took the yes"
                or "neighbour rules: writing the yes into the game's answer didn't stick, so nothing is let through")
        end
    end)
    if not Ok then
        Rules.Last = nil
        Rules.Errors = Rules.Errors + 1
        if Rules.Errors <= 3 then Log("neighbour rules: " .. tostring(Err)) end
    end
    return nil
end

local function HookRules()
    if Rules.Hooked then return true end
    RulesGuard("registering the hook")
    local Ok, Err = pcall(RegisterHook, "/Script/BaquBuild.BaquBuildRules:CanPlace", function() end, RulesAfter)
    os.remove(RulesGuardFile)
    Rules.GuardSince = nil
    if not Ok then
        Log("neighbour rules: could not hook the game's rule check (" .. tostring(Err) .. "); spots are checked flat")
        return false, tostring(Err)
    end
    Rules.Hooked = true
    Log("neighbour rules: on (machines on the other floor don't block a spot; radiation only once the floor is shielded)")
    return true
end

                                                                                                             

                                                                                                
                                                                                            
                                                                                           
                                                                                            
                                                                                                
                                                                                                  
                                                                                        
  
                                                                                                 
                                                                                      
                                                                                                
                                           
                                                                                               
                                                                                               
                                                                                               
                                                                                            
                                                                                              
                                                                                                 
                                                                                                
local ShieldPaths = {
    Block = "/Game/DCT/Interactables/Decor/BP_DCT_ShieldBlock.BP_DCT_ShieldBlock_C",
    Post = "/Game/DCT/Interactables/Decor/BP_DCT_ShieldPost.BP_DCT_ShieldPost_C",
}
local ShieldDefinitions = {
    Block = "/Game/DCT/Data/DA_Build_ShieldBlock.DA_Build_ShieldBlock",
    Post = "/Game/DCT/Data/DA_Build_ShieldPost.DA_Build_ShieldPost",
}
local ShieldTarget = 0.0005                                                                                 
local MaxRings = 8
local RingScaleZ = 0.5                                     
local RingsFile = ModsDir .. "DCT_SecondFloor.floor.rings.txt"
local Rings = { ByKey = {}, Dirty = true, CheckedAt = -100, PlacedCount = -1, Sizes = nil, Layers = nil,
    Problem = nil, Cleaned = false, Manager = nil, Counted = false, Down = {} }

local function RingsOff()
    local File = io.open(RingsFile, "r")
    if File == nil then return false end
    local Text = File:read("*a") or ""
    File:close()
    return Text:find("off", 1, true) ~= nil
end
Rings.Off = RingsOff()

local function ShieldClass(Kind)
    local Path = ShieldPaths[Kind]
    local Class = Asset(Path)
    if Class == nil and type(LoadAsset) == "function" then
        pcall(LoadAsset, Path)
        Class = Asset(Path)
    end
    return Class
end

local function Quieten(Actor)
    pcall(function() Actor:SetActorEnableCollision(false) end)
    pcall(function() Actor:SetActorHiddenInGame(true) end)
end

                                                                                                      
local function IsSavedRingPiece(Entry, Id)
    if Id:find("DA_Build_Shield", 1, true) ~= 1 or Try(function() return Entry.PaidCost end) ~= 0 then return false end
    local Z = Try(function() return Entry.Actor:GetActorScale3D().Z end)
    return Z ~= nil and math.abs(Z - RingScaleZ) < 0.01
end

local function SpawnShield(Class, X, Y, Z, Yaw)
    local Statics = UEHelpers.GetGameplayStatics()
    local At = Transform(X, Y, Z, Yaw, 1.0, 1.0, RingScaleZ)
    local Actor = Statics:BeginDeferredActorSpawnFromClass(UEHelpers.GetWorld(), Class, At, 1, nil, 1)
    if not Valid(Actor) then return nil end
    Statics:FinishSpawningActor(Actor, At, 1)
    Quieten(Actor)
    pcall(function() Actor.Tags[#Actor.Tags + 1] = FName(ShieldTag) end)
    return Actor
end

                                                                                                        
local function Measure(Actor)
    local Origin, Extent = {}, {}
    if not pcall(function() Actor:GetActorBounds(false, Origin, Extent, false) end) or type(Extent.X) ~= "number" then return nil end
    local Piece = Try(function() local S = Actor.PieceSize return string.format("%.0f x %.0f x %.0f", S.X, S.Y, S.Z) end)
    return { EX = Extent.X, EY = Extent.Y, EZ = Extent.Z / RingScaleZ, Piece = Piece or "?" }
end

local function RadiationSettings()
    return Try(function()
        local S = StaticFindObject("/Script/AITycoon.Default__DCTRadiationSettings")
        if not Valid(S) then return nil end
        return { Strength = S.ReactorStrength, Falloff = S.FalloffSquareMeters, Factor = S.ShieldFactor,
            Red = S.RedDose, Yellow = S.YellowDose, Cells = S.MaxGridCells, Penalty = S.YellowMoodPenalty }
    end)
end

local function RingCount(Settings)
    local F = Settings and tonumber(Settings.Factor)
    if F == nil or F <= 0 or F >= 1 then return 3 end
    return math.max(1, math.min(MaxRings, math.ceil(math.log(ShieldTarget) / math.log(F) - 1e-6)))
end

local function ShieldActors()
    local Out = {}
    for _, Name in ipairs({ "BP_DCT_ShieldBlock_C", "BP_DCT_ShieldPost_C" }) do
        for _, Actor in ipairs(FindAllOf(Name) or {}) do
            if Valid(Actor) then Out[#Out + 1] = Actor end
        end
    end
    return Out
end

local function IsOurs(Actor) return Try(function() return Actor:ActorHasTag(FName(ShieldTag)) end) == true end

local function Destroyed(Actor)
    return Valid(Actor) and pcall(function() Actor:K2_DestroyActor() end)
end

local function RemoveRing(Key)
    for _, Actor in ipairs(Rings.ByKey[Key] or {}) do Destroyed(Actor) end
    Rings.ByKey[Key] = nil
end

                                                                                                    
                                                                                    
local function RemoveAllRings()
    for Key in pairs(Rings.ByKey) do RemoveRing(Key) end
    Rings.ByKey = {}
    local Stray = 0
    for _, Actor in ipairs(ShieldActors()) do
        if IsOurs(Actor) and Destroyed(Actor) then Stray = Stray + 1 end
    end
    return Stray
end

                                                                                                 
                                                                                                   
                                                             
local function StaffByReactors()
    local Out = {}
    local Comp = FindFirstOf("DCTStaffComponent")
    if not Valid(Comp) or State.Place == nil then return Out end
    local Reactors = {}
    for _, List in pairs(Rings.ByKey) do
        local R = List.Reactor
        if R then Reactors[#Reactors + 1] = R end
    end
    pcall(function()
        local Kept = Comp.Employees                                                                                                                       
        Kept:ForEach(function(_, Element)
            local M = Element:get()
            local L = Try(function() return M.Workstation:K2_GetActorLocation() end)
            if L == nil or FloorOf(L.Z) == "upstairs" then return end
            local function Nearest(List)
                local Best
                for _, R in ipairs(List) do
                    local D = math.sqrt((L.X - R.X) ^ 2 + (L.Y - R.Y) ^ 2)
                    if Best == nil or D < Best then Best = D end
                end
                return Best
            end
            local Up = Nearest(Reactors)
            if Up and Up < 1000 then
                local Desk = L
                L = Try(function() return M.Pawn:K2_GetActorLocation() end)
                local Sits = L and Nearest(Reactors) or nil
                L = Desk
                Out[#Out + 1] = { Name = Try(function() return M.Name:ToString() end) or "?", Target = Try(function() return M.MoodTarget end),
                    Up = Up, Sits = Sits, Down = Nearest(Rings.Down or {}) }
            end
        end)
    end)
    return Out
end

local function DescribeStaff(List)
    local Parts = {}
    for I, S in ipairs(List) do
        if I > 16 then Parts[#Parts + 1] = "..." break end
        Parts[#Parts + 1] = string.format("%s %s (desk %.1f m from a reactor upstairs, sitting %s; %s downstairs)", S.Name,
            S.Target and string.format("%.1f", S.Target) or "?", S.Up / 100, S.Sits and string.format("%.1f m", S.Sits / 100) or "?",
            S.Down and string.format("%.1f m", S.Down / 100) or "none")
    end
    return #List == 0 and "nobody" or table.concat(Parts, ", ")
end

                                                                                    
local function Recompute()
    local Sub = FindFirstOf("DCTRadiationSubsystem")
    if not Valid(Sub) then return "the game's radiation subsystem wasn't found" end
    local Ok, Err = pcall(function() Sub:HandleRegistryChanged() end)
    if not Ok then return "asking the game to work radiation out again failed: " .. tostring(Err) end
    return "radiation worked out again"
end

                                                                                                
                                     
local function ScanPlaced(Manager)
    local Reactors, Shields, Saved, Down = {}, 0, {}, {}
    pcall(function()
        local Kept = Manager.Placed                                                                                                                       
        Kept:ForEach(function(_, Element)
            local Entry = Element:get()
            local Id = Try(function() return Entry.Definition:GetFName():ToString() end) or ""
            if Id:find("DA_Build_Shield", 1, true) == 1 then
                if IsSavedRingPiece(Entry, Id) then
                    if not IsOurs(Entry.Actor) then Saved[#Saved + 1] = Entry.Actor end
                else
                    Shields = Shields + 1
                end
                return
            end
            if not Id:find("Reactor", 1, true) then return end
            local L = Try(function() return Entry.Actor:K2_GetActorLocation() end)
            if L == nil or State.Place == nil then return end
            if FloorOf(L.Z) ~= "upstairs" then
                Down[#Down + 1] = { X = L.X, Y = L.Y }
                return
            end
                                                                         
            local R = { X = L.X, Y = L.Y, Z = L.Z, CX = L.X, CY = L.Y, Reach = 0 }
            pcall(function()
                local D = Entry.Definition
                if D.bAutoFootprint ~= false then return end
                local E, C = D.FootprintExtent, D.FootprintCenter
                local Yaw = math.rad(Entry.Actor:K2_GetActorRotation().Yaw)
                R.Reach = math.max(E.X, E.Y)
                R.CX = L.X + C.X * math.cos(Yaw) - C.Y * math.sin(Yaw)
                R.CY = L.Y + C.X * math.sin(Yaw) + C.Y * math.cos(Yaw)
                if not Rings.FootprintLogged then
                    Rings.FootprintLogged = true
                    Log(string.format("shield rings: a %s's footprint is %.0f x %.0f cm, its middle %.0f, %.0f cm off the reactor's place",
                        DefinitionName(D), 2 * E.X, 2 * E.Y, C.X, C.Y))
                end
            end)
            Reactors[#Reactors + 1] = R
        end)
    end)
    Rings.Down = Down
    return Reactors, Shields, Saved
end

                                                                                         
local function PrepareSizes(Manager, At)
    if Rings.Sizes then return true end
    local BlockClass, PostClass = ShieldClass("Block"), ShieldClass("Post")
    local BlockDef, PostDef = Asset(ShieldDefinitions.Block), Asset(ShieldDefinitions.Post)
    if BlockClass == nil or PostClass == nil or BlockDef == nil or PostDef == nil then
        Rings.Problem = "the game's Shield Block / Shield Post aren't loaded"
        Log("shield rings: " .. Rings.Problem)
        return false
    end
    local Block = SpawnShield(BlockClass, At.X, At.Y, At.Z, 0)
    local Post = SpawnShield(PostClass, At.X, At.Y, At.Z, 0)
    local MB, MP = Valid(Block) and Measure(Block) or nil, Valid(Post) and Measure(Post) or nil
    Destroyed(Block)
    Destroyed(Post)
    if MB == nil or MP == nil then
        Rings.Problem = "a Shield Block or Shield Post couldn't be spawned or measured"
    elseif math.max(MB.EX, MB.EY) < 10 or math.max(MB.EX, MB.EY) > 500 then
        Rings.Problem = string.format("a Shield Block measured %.0f x %.0f cm, which can't be right", 2 * MB.EX, 2 * MB.EY)
    end
    if Rings.Problem then
        Log("shield rings: " .. Rings.Problem .. "; no rings")
        return false
    end
    local Long, Thick, YawX
    if MB.EX >= MB.EY then Long, Thick, YawX = 2 * MB.EX, 2 * MB.EY, 0 else Long, Thick, YawX = 2 * MB.EY, 2 * MB.EX, 90 end
    Rings.Sizes = { Long = Long, Thick = Thick, YawX = YawX, Post = 2 * math.max(MP.EX, MP.EY) }
    local S = RadiationSettings()
    Rings.Layers = RingCount(S)
    Log(string.format("shield rings: a Shield Block measures %.0f x %.0f x %.0f cm (PieceSize %s), a Shield Post %.0f x %.0f cm (PieceSize %s); ShieldFactor %s; %d ring(s) a reactor",
        2 * MB.EX, 2 * MB.EY, 2 * MB.EZ, MB.Piece, 2 * MP.EX, 2 * MP.EY, MP.Piece,
        S and tostring(S.Factor) or "not readable", Rings.Layers))
    return true
end

                                                                                                   
                                                                                              
                                                                                               
                                                                                                   
                                                                                               
                                                                                              
                                                                                               
                                                                                             
local function RingPieces(X, Y)
    local Out, S = {}, Rings.Sizes
    for K = 0, Rings.Layers - 1 do
        Out[#Out + 1] = { "Block", X, Y, S.YawX }
        local Half = math.max(S.Thick, S.Post) / 2 + 5
        local Side = 2 * Half
        local N = math.max(1, math.ceil(Side / S.Long - 1e-6))
        for I = 0, N - 1 do
            local At = (N == 1) and 0 or (-Side / 2 + S.Long / 2 + I * (Side - S.Long) / (N - 1))
            Out[#Out + 1] = { "Block", X + At, Y + Half, S.YawX }
            Out[#Out + 1] = { "Block", X + At, Y - Half, S.YawX }
            Out[#Out + 1] = { "Block", X + Half, Y + At, S.YawX + 90 }
            Out[#Out + 1] = { "Block", X - Half, Y + At, S.YawX + 90 }
        end
        for _, C in ipairs({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
            Out[#Out + 1] = { "Post", X + C[1] * Half, Y + C[2] * Half, 0 }
        end
    end
    return Out
end

                                                                                               
                                    
local function BuildRing(Manager, R)
    local Classes = { Block = ShieldClass("Block"), Post = ShieldClass("Post") }
    local Defs = { Block = Asset(ShieldDefinitions.Block), Post = Asset(ShieldDefinitions.Post) }
    local List, Listed, Failed = {}, 0, nil
    for _, P in ipairs(RingPieces(R.X, R.Y)) do
        local Actor = Classes[P[1]] and SpawnShield(Classes[P[1]], P[2], P[3], R.Z, P[4]) or nil
        if Valid(Actor) then
            List[#List + 1] = Actor
            local Ok, Err = pcall(function() Manager:RegisterExistingActor(Actor, Defs[P[1]], nil, 0) end)
            if Ok and Try(function() return Manager:IsRegistered(Actor) end) == true then
                Listed = Listed + 1
            elseif Failed == nil then
                Failed = Ok and "the game didn't list it" or tostring(Err)
            end
        end
    end
    return List, Listed, Failed
end

                                                                                              
                                                                                                 
                            
local function UpdateRings()
    if Rings.Off or Rings.Problem then return end
    if not Rings.Cleaned then
        Rings.Cleaned = true
        local Stray = RemoveAllRings()
        if Stray > 0 then Log(string.format("shield rings: removed %d piece(s) left by the previous script", Stray)) end
    end
    if Rings.MoodAt and os.clock() >= Rings.MoodAt and not Rings.MoodLogged then
        Rings.MoodLogged = true
        Log("shield rings: their mood targets 30 s later (about " .. tostring((RadiationSettings() or {}).Penalty or "?") ..
            " higher if the rings count): " .. DescribeStaff(StaffByReactors()))
    end
    if not Valid(Rings.Manager) then Rings.Manager = FindFirstOf("BaquBuildManager") end
    local Manager = Rings.Manager
    if not Valid(Manager) then return end
    local Wanted = Valid(State.Actor) and State.Place ~= nil and Floors.Shielded()
    if not Wanted and next(Rings.ByKey) ~= nil then
        RemoveAllRings()
        Rings.Dirty = true
        Log("shield rings: taken away; " .. Recompute())
    end
    local Count = Try(function() return Manager.Placed:GetArrayNum() end) or -1
    local Now = os.clock()
    if Rings.Counted and not Rings.Dirty and Count == Rings.PlacedCount and Now - Rings.CheckedAt < 15 then return end
    Rings.Dirty, Rings.CheckedAt = false, Now

                                                                                             
    local Reactors, BuiltShields, Saved = ScanPlaced(Manager)
    local Removed = 0
    for _, Actor in ipairs(Saved) do
        if Destroyed(Actor) then Removed = Removed + 1 end
    end
    if not Rings.Counted then
        Rings.Counted = true
        Log(string.format("shield rings: %d reactor(s) upstairs; you built %d Shield Block/Post%s", #Reactors, BuiltShields,
            Removed > 0 and string.format("; %d ring piece(s) the save put back taken away", Removed) or ""))
    elseif Removed > 0 then
        Log(string.format("shield rings: %d ring piece(s) the save put back taken away", Removed))
    end
    if not Wanted then
        Rings.PlacedCount = Try(function() return Manager.Placed:GetArrayNum() end) or -1
        return
    end
    local Want = {}
    for _, R in ipairs(Reactors) do Want[string.format("%.0f,%.0f", R.X, R.Y)] = R end
    local Gone, Added, Pieces, Listed, Failed = 0, 0, 0, 0, nil
    for Key in pairs(Rings.ByKey) do
        if Want[Key] == nil then RemoveRing(Key) Gone = Gone + 1 end
    end
    for Key, R in pairs(Want) do
        if Rings.ByKey[Key] == nil and Added >= 2 then
                                                                                
            Rings.Dirty = true
            break
        end
        if Rings.ByKey[Key] == nil then
            Guard("shield rings")
            if not PrepareSizes(Manager, R) then return end
            local List, Took, Why = BuildRing(Manager, R)
            List.Reactor = R
            Rings.ByKey[Key] = List
            Added, Pieces, Listed, Failed = Added + 1, Pieces + #List, Listed + Took, Failed or Why
        end
    end
    Rings.PlacedCount = Try(function() return Manager.Placed:GetArrayNum() end) or -1
    if Gone + Added > 0 then
        Guard("shield rings")
        local Note = Recompute()
        if Added > 0 and not Rings.MoodAt then
            Rings.MoodAt = Now + 30
            Log("shield rings: mood targets of staff by the reactors now: " .. DescribeStaff(StaffByReactors()))
        end
        local Total = 0
        for _ in pairs(Rings.ByKey) do Total = Total + 1 end
        Log(string.format("shield rings: %d added (%d pieces, %d on the game's list of built things, %d ring(s) each%s), %d taken away; %d reactor(s) upstairs walled in; %s",
            Added, Pieces, Listed, Rings.Layers or 0, Failed and (", not listed: " .. Failed) or "", Gone, Total, Note))
    end
end

                                                                                         
function Floors.ShieldingWorks()
    return (not Rings.Off and Rings.Problem == nil) or (Rules.Enabled == true and Rules.Hooked == true)
end

                                            
function Floors.RingCount()
    local Total = 0
    for _ in pairs(Rings.ByKey) do Total = Total + 1 end
    return Total
end

                                                                                             

                                                                                            
                                                                                   
local Watch = { Builder = nil, Key = nil, Lines = 0, MaxLines = 60 }

local function NameOf(Object)
    if not Valid(Object) then return "none" end
    return Try(function() return Object:GetFName():ToString() end) or "?"
end

local function Where(T)
    local Place = State.Place
    if T == nil or Place == nil then return "?" end
    return T.Z > Place.Z + Height - 60 and "upstairs" or "ground floor"
end

                                                                                             
                                                                         
local Others = { At = -100, Here = false }
local function OthersHere()
    if os.clock() - Others.At < 5 then return Others.Here end
    Others.At = os.clock()
    Others.Here = Try(DCT.IsHost) == true and (Try(function() return DCT.GetGameState().PlayerArray:GetArrayNum() end) or 1) > 1
    return Others.Here
end

function Floors.WatchBuild()
    if Probe.Stage > 0 then StepProbe() end
    if not Valid(State.Actor) then return end
    if not Valid(Watch.Builder) then
        Watch.Builder = Try(function() return DCT.GetPlayerController().Builder end)
    end
    local B = Watch.Builder
    if not Valid(B) then return end
    if Try(function() return B:IsSessionActive() end) ~= true then
        Watch.Key = nil
        if OthersHere() then KeepPlacedFresh() end
        return
    end
    KeepPlacedFresh()
    if Watch.Lines >= Watch.MaxLines then return end
    local P = Try(function() return B.PlacementState end)
    if P == nil then return end
    local Key, Line
    if Try(function() return P.bHasTarget end) ~= true then
        Key, Line = "none", "build mode: not aiming at a spot"
    else
        local T = Try(function() return P.Request.Transform.Translation end)
        local Allowed = Try(function() return P.Check.bAllowed end)
        local Reason = Try(function() return P.Check.Reason:ToString() end) or ""
        local Def = NameOf(Try(function() return P.Request.Definition end))
        local Spot = Where(T)
        Key = table.concat({ Def, Spot, tostring(Allowed), Reason }, "|")
        Line = string.format("build mode: %s at %s (%s), mode %s: %s%s", Def,
            T and string.format("(%.0f, %.0f, %.0f)", T.X, T.Y, T.Z) or "?", Spot,
            tostring(Try(function() return P.Request.Mode end)),
            Allowed == true and "allowed" or (Allowed == false and "refused" or "?"), Reason ~= "" and (": " .. Reason) or "")
    end
    if Key ~= Watch.Key then
        Watch.Key = Key
        Watch.Lines = Watch.Lines + 1
        Log(Line)
        if Watch.Lines == Watch.MaxLines then Log("build mode: that's enough lines for this load") end
    end
end

                                                                                          
                                                                                                            

                                                                                               
                                                                                               
                                                                                                 
                                                                                                 
                                                                                               
                                                                                                   
local WireTag = "\2DCTFloor1\3"

local function IsDefaultObject(Object)
    return (Try(function() return Object:GetFName():ToString() end) or ""):find("^Default__") ~= nil
end

local function PlayerName(Controller)
    return Try(function() return Controller.PlayerState:GetPlayerName():ToString() end) or "a player"
end

                                                    
TellPlayers = function()
    local Mine = DCT.GetPlayerController()
    if not Valid(Mine) then return end
    local MyAddress = Mine:GetAddress()
    local Level = Try(function() return Mine:GetOuter():GetAddress() end)
    local Built = Valid(State.Actor) and State.Place ~= nil
    local Wire = WireTag .. (Built and string.format("%s lights=%d", PlaceText(State.Place), LightsWanted() and 1 or 0) or "none")
    local Now, Seen = os.clock(), {}
    for _, Controller in ipairs(FindAllOf("DCTPlayerController") or {}) do
                                                                                                 
        if Valid(Controller) and not IsDefaultObject(Controller) and Controller:GetAddress() ~= MyAddress
            and Valid(Try(function() return Controller.Player end))
            and Try(function() return Controller:GetOuter():GetAddress() end) == Level then
            local Address = Controller:GetAddress()
            Seen[Address] = true
            local Told = Coop.Told[Address]
            if Told == nil or Told.Wire ~= Wire or Now >= Told.Next then
                local Sent = pcall(function() Controller:ClientTeamMessage(nil, Wire, NAME_None, 0.0) end)
                local Count = (Told ~= nil and Told.Wire == Wire) and Told.Count + 1 or 1
                Coop.Told[Address] = { Wire = Wire, Count = Count, Next = Now + (Count < 3 and 15 or 60) }
                if Count == 1 and (Built or Told ~= nil) then
                    Log(string.format("co-op: %s %s", Sent and "sent the second floor to" or "could not send the second floor to",
                        PlayerName(Controller)) .. (Built and "" or " (no floor now)"))
                end
            end
        end
    end
    for Address in pairs(Coop.Told) do
        if not Seen[Address] then Coop.Told[Address] = nil end
    end
end

                                                                                                   
OnTeamMessage = function(Context, _, S)
    if DCT.IsHost() then return end
    local Target = Try(function() return Context:get() end)
    local Mine = DCT.GetPlayerController()
    if not (Valid(Target) and Valid(Mine) and Target:GetAddress() == Mine:GetAddress()) then return end
    local Text = Try(function() return S:get():ToString() end)
    if type(Text) ~= "string" or Text:sub(1, #WireTag) ~= WireTag then return end
    local Body = Text:sub(#WireTag + 1)
    local GameState = DCT.GetGameState()
    local Remote = { Text = Body, World = GameState and GameState:GetAddress() or nil }
    if Body ~= "none" then
        local Place, Fields = ParsePlace(Body)
        if Place == nil then return end
        Remote.Place, Remote.Lights = Place, Fields.lights == "1"
    end
    Coop.Remote = Remote
end

                                                                                 
BuildHostsFloor = function()
    local Remote = Coop.Remote
    if Remote == nil or Remote.Text == Coop.Applied or Coop.Off then return end
    local GameState = DCT.GetGameState()
    if Remote.World ~= nil and (GameState == nil or GameState:GetAddress() ~= Remote.World) then return end                     
    Coop.Applied = Remote.Text
    if Remote.Place == nil then
        if Valid(State.Actor) then
            Destroy()
            State.Place, State.TopRects = nil, nil
            Log("co-op: the host took the second floor away")
        end
        return
    end
    if Remote.Place.Hall ~= HallClass() then
        Log("co-op: the host's second floor belongs to another hall (" .. tostring(Remote.Place.Hall) .. ")")
        return
    end
    Coop.Building = true
    local Ok, Built, Reason = pcall(Build, Remote.Place)
    Coop.Building = false
    if Ok and Built then
        Log(string.format("co-op: built the host's second floor (%s, lights %s)", Modes[Remote.Place.Mode], Remote.Lights and "on" or "off"))
    else
        Log("co-op: could not build the host's second floor: " .. tostring(Ok and Reason or Built))
    end
end

function Floors.Init(Options)
    Options = Options or {}
    Floors.SocketsOn = Options.FloorSockets ~= false
    local Ok, Err = pcall(RegisterHook, "/Script/BaquBuild.BaquBuilderComponent:ClientBuildResult", function(_, Success, WasPlacement, Reason)
        Rules.Dirty = true
        Rings.Dirty = true
        if not Valid(State.Actor) then return end
        local S = Try(function() return Success:get() end)
        local W = Try(function() return WasPlacement:get() end)
        local R = Try(function() return Reason:get():ToString() end) or ""
        Log(string.format("build result: %s %s%s", W and "placement" or "removal/move", S and "succeeded" or "refused",
            R ~= "" and (": " .. R) or ""))
    end, function() end)
    if not Ok then Log("could not watch build results (" .. tostring(Err) .. ")") end
    local Hooked, Why = pcall(RegisterHook, "/Script/Engine.PlayerController:ClientTeamMessage", OnTeamMessage, function() end)
    if not Hooked then Log("co-op: could not listen for the host's floor (" .. tostring(Why) .. ")") end
                                                                                              
                                                                                     
    Rules.Enabled = Options.NeighbourRules == true and RulesWanted()
    local Crashed = io.open(RulesGuardFile, "r")
    if Crashed then
        local Phase = Crashed:read("*l") or "?"
        Crashed:close()
        os.remove(RulesGuardFile)
        if Rules.Enabled then
            Rules.Enabled = false
            SetRulesWanted(false, "(the game closed during \"" .. Phase .. "\", " .. os.date("%Y-%m-%d %H:%M") .. ")")
            Log("neighbour rules: the game closed during \"" .. Phase .. "\" last time, so the fix is off now (delete DCT_SecondFloor.floor.rules.txt to try again)")
        end
    end
    if Rules.Enabled then HookRules() end
end

                                                                           

                                                                                                  
function Floors.Tick()
    if not DCT.InGame() then State.InGameSince = nil return end
    State.InGameSince = State.InGameSince or os.time()
    if State.GuardAt and os.time() - State.GuardAt >= 3 then GuardClear() end
    if Rules.GuardSince and os.clock() - Rules.GuardSince >= 10 then
        RulesGuardDone(string.format("the game's rule check ran %d time(s) in 10 s without trouble", Rules.Count))
    end
    if not State.Restored and os.time() - State.InGameSince >= 2 then
        State.Restored = true
        local Removed = RemoveStale()
        if Removed > 0 then Log(string.format("removed %d floor(s) left by the previous script", Removed)) end
        local Crashed = GuardRead()
        if Crashed then
            GuardClear()
            if Crashed:find("host's floor", 1, true) == 1 then
                Coop.Off = true
                local File = io.open(CoopOffFile, "w")
                if File then File:write("off\n") File:close() end
                Log("the game closed while the host's second floor was being built last time (" .. Crashed .. "): in co-op the host's floor isn't built on this PC now (delete DCT_SecondFloor.floor.coop.txt to try again)")
            elseif Crashed == "lights" then
                SetLightsWanted(false)
                Log("the game closed while lights were being hung under the second floor last time: lights are switched off now (the Lights button on the Locations page turns them back on)")
            elseif Crashed == "floor sockets" then
                Panel.Write({ Off = true })
                Log("the game closed while the floor sockets were being placed last time: they won't be placed now (delete DCT_SecondFloor.floor.sockets.txt to try again)")
            elseif Crashed == "shield rings" then
                Rings.Off = true
                local File = io.open(RingsFile, "w")
                if File then File:write("off\n") File:close() end
                Log("the game closed while shield rings were being put around the reactors upstairs last time: rings are off now (delete DCT_SecondFloor.floor.rings.txt to try again)")
            else
                os.remove(PlaceFile .. ".crashed")
                os.rename(PlaceFile, PlaceFile .. ".crashed")
                Log("the game closed while the second floor was being built last time (" .. Crashed .. "), so it isn't put back; it was kept as DCT_SecondFloor.floor.txt.crashed. Buy it again on the Locations page")
            end
        end
        local Place, Old = LoadPlace()
        if Old then
            Log("the test platform from before isn't put back: buy the second floor on the Locations page")
            SavePlace(nil)
        end
        if Place and not DCT.IsHost() then
            Log("in someone else's game: your own saved second floor isn't put back here (the host's is, if the host has this mod)")
        elseif Place then
            if Place.Hall ~= HallClass() then
                Log("the saved second floor belongs to another hall (" .. tostring(Place.Hall) .. "), not putting it back")
            else
                local Ok, Reason = Build(Place)
                if not Ok then Log("could not put it back: " .. tostring(Reason)) end
            end
        end
    end
    if State.Restored then
        local Ok, Err = pcall(DCT.IsHost() and TellPlayers or BuildHostsFloor)
        if not Ok and not Coop.Errored then
            Coop.Errored = true
            Log("co-op: " .. tostring(Err))
        end
    end
    if State.Restored and os.time() - State.InGameSince >= 3 and DCT.IsHost() then
        local Ok, Err = pcall(UpdateRings)
        if not Ok and not Rings.Errored then
            Rings.Errored = true
            Log("shield rings: " .. tostring(Err))
        end
    end
    if State.Restored and not Panel.Tried and Valid(State.Actor) and os.time() - State.InGameSince >= 5 and DCT.IsHost() then
        Panel.Tried = true
        local Ok, Placed, Message = pcall(Panel.Place)
        if not Ok then
            Log("floor sockets: " .. tostring(Placed))
        elseif Placed then
            DCT.Toast(Message, DCT.UIState.Ok)
        end
    end
    State.Ticks = (State.Ticks or 0) + 1
    if Valid(State.Actor) and Rules.Hooked and Watch.Lines > 0 and Rules.Count == 0 and not Rules.Silent then
        Rules.Silent = true
        Log("neighbour rules: build mode is in use but the game's rule check never reached the hook; spots are still checked flat")
    end
    if Valid(State.Actor) and State.Ticks % 5 == 0 then
        local Count, Text = Upstairs()
        if Count ~= State.LoggedOnIt then
            State.LoggedOnIt = Count
            Log(string.format("%d machine(s) upstairs%s", Count, Text ~= "" and (": " .. Text) or ""))
        end
    end
end

function Floors.OnWorldChanged()
    State.Actor, State.Tops, State.Place, State.TopRects = nil, nil, nil, nil
    HallLook.Material, HallLook.Look, HallLook.Failed = nil, nil, nil
    Probe = { Stage = 0 }
    Watch.Builder, Watch.Key, Watch.Lines = nil, nil, 0
    Rules.Placed, Rules.Last, Rules.Manager, Rules.Silent = nil, nil, nil, false
    Rules.PlacedCount, Rules.Dirty = -1, false
    Rules.ByAddress, Rules.Jobs, Rules.ShapesLogged = nil, nil, false
    for K in pairs(Shapes) do Shapes[K] = nil end
    Others.At = -100
    Rings.ByKey, Rings.Manager, Rings.Cleaned, Rings.Counted, Rings.Dirty = {}, nil, false, false, true
    Rings.PlacedCount, Rings.CheckedAt, Rings.MoodAt, Rings.MoodLogged = -1, -100, nil, nil
    Panel.Tried, Panel.Spots = false, nil
    HallCache.Hall = nil
    Coop.Told, Coop.Applied = {}, nil
    State.Restored = false
    State.InGameSince = nil
    State.LoggedOnIt = -1
end

return Floors
