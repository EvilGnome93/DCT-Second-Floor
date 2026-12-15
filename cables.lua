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
local WallFlush = 3
local WallInto = 4
local WallPlate = 80
local InHeight = 40
local OutHeight = 18
local ColumnGap = 15
local GroupGap = 8
local Sock = { On = true, Links = {}, Told = {}, Checks = {}, Failed = {}, Next = {}, Joined = {}, Lines = 0, MaxLines = 200,
    Shapes = {}, Dressed = {}, Idle = nil, Logged = {}, Hidden = {}, Redrawn = 0,
    Report = function() end, IsHost = function() return true end, Material = function() return nil end }
local BodyParts = { "Body", "ArtMesh", "StatusLed", "StatusText", "Screen", "ScreenBezel", "InputMark", "OutputMark", "StackCollar" }
local function SaySocket(Text)
    if Sock.Lines >= Sock.MaxLines then return end
    Sock.Lines = Sock.Lines + 1
    Log("floor sockets: " .. Text)
end
function Cables.Riser(From, To, FromUp, S, Duct, Walls)
    local Base = S.Place.Z or 0
    local Low, High = Base + FloorLane, Base + S.Height
    local Lower, Upper = From, To
    if FromUp then Lower, Upper = To, From end
    if Walls and Walls.Lower and Walls.Upper then
        local function Into(W, X, Y)
            local Go = W.Face + WallInto - ((X - W.X) * W.D.X + (Y - W.Y) * W.D.Y)
            return X + W.D.X * Go, Y + W.D.Y * Go
        end
        local LX, LY = Into(Walls.Lower, Lower.X, Lower.Y)
        local UX, UY = Into(Walls.Upper, Upper.X, Upper.Y)
        local Pts = { { X = LX, Y = LY, Z = Lower.Z }, { X = LX, Y = LY, Z = Upper.Z }, { X = UX, Y = UY, Z = Upper.Z } }
        if FromUp then
            local Back = {}
            for i = #Pts, 1, -1 do Back[#Back + 1] = Pts[i] end
            Pts = Back
        end
        local Clean = { Pts[1] }
        for i = 2, #Pts do
            local A, B = Clean[#Clean], Pts[i]
            if math.abs(A.X - B.X) + math.abs(A.Y - B.Y) + math.abs(A.Z - B.Z) > 1 then Clean[#Clean + 1] = B end
        end
        return Clean
    end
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
local function Spot(P) return string.format("(%.0f, %.0f)", P.X, P.Y) end
local function FloorName(Floor) return Floor == "up" and "upstairs" or "downstairs" end
local function Describe(R) return string.format("the %s %s at %s", NameOf(R.A), FloorName(R.Floor), Spot(R.At)) end
local function PortSpot(Port, Machine)
    local M = Where(Machine)
    local P = Valid(Port) and Try(function() return Port:K2_GetComponentLocation() end) or nil
    if P == nil then return M and { X = M.X, Y = M.Y, Z = M.Z, DX = 0, DY = 0 } or nil end
    local DX, DY = P.X - M.X, P.Y - M.Y
    local Len = math.sqrt(DX * DX + DY * DY)
    if Len < 1 then DX, DY = 0, 0 else DX, DY = DX / Len, DY / Len end
    return { X = P.X, Y = P.Y, Z = P.Z, DX = DX, DY = DY }
end
function Cables.Shape(A, Room, Faces)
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
    local Scores, Least = {}, math.huge
    for i, D in ipairs(Dirs) do
        local Score = #A.Ports == 0 and 0 or -math.huge
        for _, P in ipairs(A.Ports) do Score = math.max(Score, P.X * D.X + P.Y * D.Y) end
        Scores[i], Least = Score, math.min(Least, Score)
    end
    local Best, BestToward, BestI
    if Wall and Gap <= NearWall then
        for i, D in ipairs(Dirs) do
            local Toward = D.X * Wall.X + D.Y * Wall.Y
            if Best == nil or Toward > BestToward + 1e-6 then Best, BestToward, BestI = D, Toward, i end
        end
    else
        for i, D in ipairs(Dirs) do
            if Scores[i] <= Least + 3 then
                local Toward = Wall and (D.X * Wall.X + D.Y * Wall.Y) or 0
                if Best == nil or Toward > BestToward + 1e-6 then Best, BestToward, BestI = D, Toward, i end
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
    if Wall and Gap <= WallFlush and Scores[BestI] <= Least + 3 then
        return Cables.WallShape(A, Room, Faces, D, Across, Deep, Wide, Along, Side, Back)
    end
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
function Cables.WallShape(A, Room, Faces, D, Across, Deep, Wide, Along, Side, Back)
    local B = A.Box
    local Face
    if math.abs(D.X) > 0.5 then
        local Edge = D.X > 0 and Room.X2 or Room.X1
        local W = Faces and (D.X > 0 and Faces.X2 or Faces.X1)
        if type(W) ~= "number" then W = Edge + 15 * D.X end
        Face = (W - A.X) * D.X
    else
        local Edge = D.Y > 0 and Room.Y2 or Room.Y1
        local W = Faces and (D.Y > 0 and Faces.Y2 or Faces.Y1)
        if type(W) ~= "number" then W = Edge + 15 * D.Y end
        Face = (W - A.Y) * D.Y
    end
    Face = math.max(Face, Back)
    local function At(AlongD, AcrossD, Z) return { X = A.X + D.X * AlongD + Across.X * AcrossD, Y = A.Y + D.Y * AlongD + Across.Y * AcrossD, Z = Z } end
    local Base = A.X * D.X + A.Y * D.Y
    local In = At(Face + WallInto, Side, 0)
    local Shape = { Back = D, Duct = { X = In.X, Y = In.Y }, Body = { X = B.X, Y = B.Y },
        Wall = { X = A.X, Y = A.Y, D = D, Face = Face, Plane = Base + Face, Front = Base + math.min(Back, Face - 2),
            Bottom = math.min(A.Z, B.Z - B.EZ), T = B.X * Across.X + B.Y * Across.Y, Wide = Wide, Half = (A.PortHalf or 5) + 0.8 } }
    local Plate, All = Cables.WallPlate({ Shape })
    Shape.Plate, Shape.Sockets = Plate, All[1]
    return Shape
end
function Cables.WallPlate(Shapes)
    local N, D = #Shapes, Shapes[1].Wall.D
    local Across = { X = -D.Y, Y = D.X }
    local Front, Rear, Bottom, Half = math.huge, -math.huge, math.huge, 0
    for _, S in ipairs(Shapes) do
        local W = S.Wall
        Front, Rear = math.min(Front, W.Front), math.max(Rear, W.Plane + 2)
        Bottom, Half = math.min(Bottom, W.Bottom), math.max(Half, W.Half)
    end
    local Mid = (Shapes[1].Wall.T + Shapes[N].Wall.T) / 2
    local function At(Out, T, Z) return { X = D.X * Out + Across.X * T, Y = D.Y * Out + Across.Y * T, Z = Z } end
    local Yaw = math.deg(math.atan(-D.Y, -D.X))
    local Plate = { C = At((Front + Rear) / 2, Mid, Bottom + WallPlate / 2), D = D, Deep = (Rear - Front) / 2,
        Wide = math.max(27.5, (N - 1) * ColumnGap / 2 + Half + 7.2), High = WallPlate / 2, Top = Bottom + InHeight + Half + 2,
        Frames = {}, Labels = {} }
    local All = {}
    for i = 1, N do
        local T = Mid + (i - (N + 1) / 2) * ColumnGap
        local Sockets = {}
        for _, Row in ipairs({ { "IN", InHeight }, { "OUT", OutHeight } }) do
            local C = At(Front - 0.3, T, Bottom + Row[2])
            Sockets[Row[1]] = C
            Plate.Frames[#Plate.Frames + 1] = { C = C, D = D, Half = Half }
            local L = At(Front - 0.7, T, C.Z - Half - 4)
            Plate.Labels[#Plate.Labels + 1] = { Text = N > 1 and (Row[1] .. " " .. i) or Row[1], X = L.X, Y = L.Y, Z = L.Z, Yaw = Yaw, Size = 4 }
        end
        All[i] = Sockets
    end
    return Plate, All
end
function Cables.WallGroups(Items)
    local Parent = {}
    for i = 1, #Items do Parent[i] = i end
    local function Root(i)
        while Parent[i] ~= i do
            Parent[i] = Parent[Parent[i]]
            i = Parent[i]
        end
        return i
    end
    for i = 1, #Items do
        local A, WA = Items[i], Items[i].Shape.Wall
        for j = i + 1, #Items do
            local B, WB = Items[j], Items[j].Shape.Wall
            if A.Kind == B.Kind and A.Floor == B.Floor and WA.D.X * WB.D.X + WA.D.Y * WB.D.Y > 0.99
                and math.abs(WA.Plane - WB.Plane) < 3 and math.abs(WA.T - WB.T) <= WA.Wide + WB.Wide + GroupGap then
                Parent[Root(j)] = Root(i)
            end
        end
    end
    local Groups, Order = {}, {}
    for i = 1, #Items do
        local R = Root(i)
        if Groups[R] == nil then
            Groups[R] = {}
            Order[#Order + 1] = R
        end
        local G = Groups[R]
        G[#G + 1] = Items[i]
    end
    local Plates = {}
    for _, R in ipairs(Order) do
        local G = Groups[R]
        table.sort(G, function(P, Q) return P.Shape.Wall.T < Q.Shape.Wall.T end)
        local Shapes = {}
        for i, It in ipairs(G) do Shapes[i] = It.Shape end
        local Plate, All = Cables.WallPlate(Shapes)
        Plate.Kind = G[1].Kind
        for i, It in ipairs(G) do It.Sockets = All[i] end
        Plates[#Plates + 1] = Plate
    end
    return Plates
end
local function Ident(A) return Try(function() return A:GetFName():ToString() end) end
local function Turn(X, Y, Yaw)
    local C, S = math.cos(Yaw), math.sin(Yaw)
    return { X = X * C - Y * S, Y = X * S + Y * C }
end
local function ShapeOf(Actor, S, L)
    L = L or Where(Actor)
    if L == nil then return nil end
    local Fw = Try(function() local V = Actor:GetActorForwardVector() return { X = V.X, Y = V.Y } end) or { X = 1, Y = 0 }
    local Key, Id = AddressOf(Actor), Ident(Actor)
    local Sig = string.format("%.1f %.1f %.1f %.3f %.3f %s", L.X, L.Y, L.Z, Fw.X, Fw.Y, S.Faces and tostring(S.Faces.Sig) or "-")
    local Kept = Key and Sock.Shapes[Key]
    if Kept and Kept.Sig == Sig and Kept.Id == Id and os.clock() < Kept.Until then return Kept.Shape end
    local Ports, In, Out = {}, nil, nil
    local Dressed = Key and Sock.Dressed[Key]
    if Dressed and Dressed.Id == Id and #Dressed.Ports > 0 then
        local Yaw = math.atan(Fw.Y, Fw.X)
        for _, P in ipairs(Dressed.Ports) do
            local O = Turn(P.Local.X, P.Local.Y, Yaw)
            Ports[#Ports + 1] = O
            if P.Name == "IN" then In = O else Out = O end
        end
    else
        Dressed = nil
        local function AddPort(Port)
            local P = Valid(Port) and Try(function() return Port:K2_GetComponentLocation() end) or nil
            if P == nil then return nil end
            local O = { X = P.X - L.X, Y = P.Y - L.Y }
            Ports[#Ports + 1] = O
            return O
        end
        In = AddPort(Try(function() return Actor.InputPort end))
        Out = AddPort(Try(function() return Actor.CablePort end))
        local Outlets = Try(function() return Actor.OutletPorts end)
        for i = 1, Outlets and (Try(function() return Outlets:GetArrayNum() end) or 0) or 0 do
            local P = AddPort(Try(function() return Outlets[i] end))
            if i == 1 and P and (Out == nil or Out == In) then Out = P end
        end
    end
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
    local Shape = Cables.Shape({ X = L.X, Y = L.Y, Z = L.Z, F = Fw, Ports = Ports, In = In, Out = Out, Box = Box,
        PortHalf = Dressed and Dressed.PortHalf }, S.Room, S.Faces)
    if Key then Sock.Shapes[Key] = { Sig = Sig, Id = Id, Until = os.clock() + 5, Shape = Shape } end
    return Shape
end
local function Each(List, Fn)
    if List == nil then return end
    if type(List) == "table" and rawget(List, "ForEach") == nil then
        for _, V in ipairs(List) do Fn(V) end
        return
    end
    List:ForEach(function(_, E) Fn(E:get()) end)
end
local function SetAt(C, X, Y, Z, Pitch, Yaw, Roll)
    local Now = Try(function() return C:K2_GetComponentLocation() end)
    local Rot = Try(function() return C:K2_GetComponentRotation() end)
    if Now and Rot and math.abs(Now.X - X) < 0.3 and math.abs(Now.Y - Y) < 0.3 and math.abs(Now.Z - Z) < 0.3
        and math.abs(((Rot.Yaw - Yaw) + 180) % 360 - 180) < 0.5 then
        return false
    end
    pcall(function() C:SetMobility(2) end)
    return pcall(function() C:K2_SetWorldLocationAndRotation({ X = X, Y = Y, Z = Z }, { Pitch = Pitch, Yaw = Yaw, Roll = Roll }, false, {}, true) end)
end
local function Record(R)
    local A = R.A
    local D = { Id = Ident(A), A = A, Parts = {}, Was = {}, Col = {}, Names = {}, Ports = {}, Next = 0, PortHalf = nil }
    local function Add(C, Name)
        if not Valid(C) then return end
        D.Parts[#D.Parts + 1] = C
        D.Was[#D.Parts] = Try(function() return C:IsVisible() end) ~= false
        D.Col[#D.Parts] = Try(function() return C:GetCollisionEnabled() end)
        D.Names[#D.Names + 1] = Name
    end
    for _, Name in ipairs(BodyParts) do Add(Try(function() return A[Name] end), Name) end
    local Kept = Try(function() return A.BlockoutParts end)
    pcall(Each, Kept, function(C) Add(C, "BlockoutPart") end)
    local L = Where(A)
    local Fw = Try(function() local V = A:GetActorForwardVector() return { X = V.X, Y = V.Y } end)
    local Body = R.Shape and R.Shape.Body
    if L == nil or Fw == nil or Body == nil then return D end
    local Yaw = math.atan(Fw.Y, Fw.X)
    local Lib = Try(function() return require("UEHelpers").GetKismetSystemLibrary() end)
    for _, P in ipairs({ { "IN", "InputPort" }, { "OUT", "CablePort" } }) do
        local C = Try(function() return A[P[2]] end)
        local W = Valid(C) and Try(function() return C:K2_GetComponentLocation() end) or nil
        local Rot = W and Try(function() return C:K2_GetComponentRotation() end) or nil
        local OX, OY = W and W.X - Body.X or 0, W and W.Y - Body.Y or 0
        local Len = math.sqrt(OX * OX + OY * OY)
        if W and Rot and Len > 3 then
            local Out = { X = OX / Len, Y = OY / Len }
            local Info = { Name = P[1], C = C, Local = Turn(W.X - L.X, W.Y - L.Y, -Yaw), Z = W.Z - L.Z,
                Yaw = Rot.Yaw - math.deg(Yaw), Pitch = Rot.Pitch, Roll = Rot.Roll, Out = Turn(Out.X, Out.Y, -Yaw),
                Reach = 2, DZ = 0, Half = 5 }
            local O, E = {}, {}
            if Lib and pcall(function() Lib:GetComponentBounds(C, O, E, {}) end) and type(E.X) == "number" and E.X + E.Y > 0.5 then
                Info.Reach = (O.X - W.X) * Out.X + (O.Y - W.Y) * Out.Y + E.X * math.abs(Out.X) + E.Y * math.abs(Out.Y)
                Info.DZ = W.Z - O.Z
                Info.Half = math.max(E.Z, E.X * math.abs(Out.Y) + E.Y * math.abs(Out.X))
            end
            local Sphere = Try(function() return C.CatchSphere end)
            if Valid(Sphere) then
                local Parent = Try(function() return Sphere:GetAttachParent() end)
                local SW = Try(function() return Sphere:K2_GetComponentLocation() end)
                Info.SphereFollows = AddressOf(Parent) == AddressOf(C)
                if not Info.SphereFollows and SW then
                    Info.Sphere, Info.SphereOff = Sphere, { Flat = Turn(SW.X - W.X, SW.Y - W.Y, -Yaw), Z = SW.Z - W.Z }
                end
            end
            D.Ports[#D.Ports + 1] = Info
            D.PortHalf = math.max(D.PortHalf or 0, Info.Half)
        end
    end
    return D
end
local function PlacePort(Info, L, Yaw, Face, Dir)
    local X, Y, Z, PYaw
    local Was = math.deg(Yaw) + Info.Yaw
    if Face then
        local Out = Turn(Info.Out.X, Info.Out.Y, Yaw)
        X, Y, Z = Face.X + Dir.X * Info.Reach, Face.Y + Dir.Y * Info.Reach, Face.Z + Info.DZ
        PYaw = Was + math.deg(math.atan(-Dir.Y, -Dir.X)) - math.deg(math.atan(Out.Y, Out.X))
    else
        local P = Turn(Info.Local.X, Info.Local.Y, Yaw)
        X, Y, Z, PYaw = L.X + P.X, L.Y + P.Y, L.Z + Info.Z, Was
    end
    local Moved = SetAt(Info.C, X, Y, Z, Info.Pitch, PYaw, Info.Roll)
    if Info.Sphere and Valid(Info.Sphere) then
        local O = Turn(Info.SphereOff.Flat.X, Info.SphereOff.Flat.Y, Yaw + math.rad(PYaw - Was))
        SetAt(Info.Sphere, X + O.X, Y + O.Y, Z + Info.SphereOff.Z, 0, 0, 0)
    end
    return Moved
end
local function Dress(R, Moved)
    local D = Sock.Dressed[R.Key]
    local Id = Ident(R.A)
    if D and D.Id ~= Id then D = nil end
    local Sockets = R.Sockets or R.Shape.Sockets or {}
    local Sig = string.format("%.1f %.1f %.1f %.1f %.1f %.1f", Sockets.IN and Sockets.IN.X or 0, Sockets.IN and Sockets.IN.Y or 0,
        Sockets.IN and Sockets.IN.Z or 0, Sockets.OUT and Sockets.OUT.X or 0, Sockets.OUT and Sockets.OUT.Y or 0, Sockets.OUT and Sockets.OUT.Z or 0)
    if D and os.clock() < D.Next and D.Sig == Sig then return end
    if D == nil then
        D = Record(R)
        Sock.Dressed[R.Key] = D
    end
    D.Next, D.Sig = os.clock() + 5, Sig
    local Hid = 0
    for _, C in ipairs(D.Parts) do
        if Valid(C) and Try(function() return C:IsVisible() end) ~= false then
            if pcall(function() C:SetVisibility(false, false) end) then Hid = Hid + 1 end
        end
        if Valid(C) and Try(function() return C:GetCollisionEnabled() end) ~= 0 then pcall(function() C:SetCollisionEnabled(0) end) end
    end
    local L = Where(R.A)
    local Fw = Try(function() local V = R.A:GetActorForwardVector() return { X = V.X, Y = V.Y } end)
    local Put, Failed = 0, {}
    if L and Fw then
        local Yaw = math.atan(Fw.Y, Fw.X)
        for _, Info in ipairs(D.Ports) do
            local Face = Sockets[Info.Name]
            if Face then
                local Ok, Did = pcall(PlacePort, Info, L, Yaw, Face, R.Shape.Back)
                if Ok and Did then Put = Put + 1 elseif not Ok then Failed[#Failed + 1] = Info.Name .. ": " .. tostring(Did) end
            end
        end
    end
    if Put > 0 then Moved[R.Key] = R.A end
    local Kind = Kinds[R.Kind] or "?"
    if (Hid > 0 or Put > 0) and not Sock.Logged["dress " .. Kind] then
        Sock.Logged["dress " .. Kind] = true
        local Said = {}
        for _, Info in ipairs(D.Ports) do
            Said[#Said + 1] = string.format("%s stood at (%.1f, %.1f, %.1f) its own, out (%.2f, %.2f), reaches %.1f cm out, face %.1f cm (half), catch sphere %s",
                Info.Name, Info.Local.X, Info.Local.Y, Info.Z, Info.Out.X, Info.Out.Y, Info.Reach, Info.Half,
                Info.SphereFollows and "follows it" or Info.Sphere and "moved with it" or "none found")
        end
        SaySocket(string.format("%s: a wall socket now, %d part(s) of its body hidden, without collision (%s); %d of %d socket(s) put on the wall%s; %s",
            Describe(R), Hid, table.concat(D.Names, ", "), Put, #D.Ports, #Failed > 0 and (" (failed: " .. table.concat(Failed, "; ") .. ")") or "",
            #Said > 0 and table.concat(Said, "; ") or "its sockets couldn't be read"))
    elseif (Hid > 0 or Put > 0) and D.Shown and not Sock.Logged["again " .. Kind] then
        Sock.Logged["again " .. Kind] = true
        SaySocket(string.format("%s: the game showed %d part(s) of its body / put %d socket(s) back again; done again (said once a kind)", Describe(R), Hid, Put))
    end
    D.Shown = true
end
local function Undress(Key, Moved)
    local D = Sock.Dressed[Key]
    Sock.Dressed[Key] = nil
    Sock.Shapes[Key] = nil
    if D == nil or not Valid(D.A) then return end
    for i, C in ipairs(D.Parts) do
        if D.Was[i] and Valid(C) then pcall(function() C:SetVisibility(true, false) end) end
        if type(D.Col[i]) == "number" and Valid(C) then pcall(function() C:SetCollisionEnabled(D.Col[i]) end) end
    end
    local L = Where(D.A)
    local Fw = Try(function() local V = D.A:GetActorForwardVector() return { X = V.X, Y = V.Y } end)
    if L and Fw then
        for _, Info in ipairs(D.Ports) do pcall(PlacePort, Info, L, math.atan(Fw.Y, Fw.X)) end
        if Moved then Moved[Key] = D.A end
    end
end
local function RedrawLinked(Moved)
    if next(Moved) == nil then return end
    local N = 0
    local function Is(Source) local K = AddressOf(Source) return K ~= nil and Moved[K] ~= nil end
    for _, A in pairs(Moved) do
        if Valid(A) and Valid(Try(function() return A.InputSource end)) and pcall(function() A:OnRep_Input() end) then N = N + 1 end
    end
    for _, Rack in ipairs(FindAllOf("DCTServerRack") or {}) do
        if Valid(Rack) then
            for _, R in ipairs(RackLines) do
                if Is(Try(function() return Rack[R.Source] end)) then
                    if pcall(function() Rack:OnRep_CablePoints() end) then N = N + 1 end
                    break
                end
            end
        end
    end
    for _, Box in ipairs(FindAllOf("DCTDistributor") or {}) do
        if Valid(Box) and Moved[AddressOf(Box)] == nil and Is(Try(function() return Box.InputSource end)) then
            if pcall(function() Box:OnRep_Input() end) then N = N + 1 end
        end
    end
    for _, Comp in ipairs(FindAllOf("DCTCableInputsComponent") or {}) do
        local States = Valid(Comp) and Try(function() return Comp.States end) or nil
        for i = 1, States and (Try(function() return States:GetArrayNum() end) or 0) or 0 do
            if Is(Try(function() return States[i].Source end)) then
                if pcall(function() Comp:OnRep_States() end) then N = N + 1 end
                break
            end
        end
    end
    Sock.Redrawn = Sock.Redrawn + 1
    if Sock.Redrawn <= 5 then
        local Count = 0
        for _ in pairs(Moved) do Count = Count + 1 end
        SaySocket(string.format("sockets of %d repeater(s) moved: %d cable(s) plugged into them drawn again", Count, N))
    end
end
local function RouteParts(A)
    local Route = Try(function() return A.InputRoute end)
    if not Valid(Route) then return {} end
    local Out = { Route }
    local Tube = Try(function() return Route.Tube end)
    if Valid(Tube) then Out[#Out + 1] = Tube end
    for _, Field in ipairs({ "Plugs", "Clips" }) do
        local Kept = Try(function() return Route[Field] end)
        pcall(Each, Kept, function(C) if Valid(C) then Out[#Out + 1] = C end end)
    end
    return Out
end
local function HideRoute(A, Hide)
    local N = 0
    for _, C in ipairs(RouteParts(A)) do
        local Shown = Try(function() return C:IsVisible() end) ~= false
        if Shown == Hide and pcall(function() C:SetVisibility(not Hide, false) end) then N = N + 1 end
    end
    return N
end
local function UndressAll()
    local Moved = {}
    for Key in pairs(Sock.Dressed) do Undress(Key, Moved) end
    for Key, H in pairs(Sock.Hidden) do
        if Valid(H.A) then HideRoute(H.A, false) pcall(function() H.A:OnRep_Input() end) end
        Sock.Hidden[Key] = nil
    end
    RedrawLinked(Moved)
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
local function Note(Key, Text)
    if Sock.Told[Key] == Text then return end
    Sock.Told[Key] = Text
    SaySocket(Text)
end
local function Wanted(U, F, Outlet, S)
    local Port = Outlet and Outlet >= 0 and Try(function() return F.A.OutletPorts[Outlet + 1] end)
        or Try(function() return F.A.CablePort end)
    local From = PortSpot(Port, F.A)
    local To = PortSpot(Try(function() return U.A.InputPort end), U.A)
    if From == nil or To == nil then return nil end
    local Lower, Upper = F, U
    if F.Floor == "up" then Lower, Upper = U, F end
    local LS = Lower.Shape or ShapeOf(Lower.A, S)
    local US = Upper.Shape or ShapeOf(Upper.A, S)
    local Walls = LS and US and LS.Wall and US.Wall and { Lower = LS.Wall, Upper = US.Wall } or nil
    return Cables.Riser(From, To, F.Floor == "up", S, LS and LS.Wall and LS.Duct or nil, Walls)
end
local function Lay(U, Points)
    if Sock.Hidden[U.Key] then Sock.Hidden[U.Key].Next = 0 end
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
        local HasRoot, Root = pcall(function() return A:K2_GetRootComponent() end)
        local At = Valid(A) and not (HasRoot and not Valid(Root)) and Where(A) or nil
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
    local Plates, WallKeys, Moved, Walled = {}, {}, {}, {}
    for _, R in ipairs(List) do
        local O = R.Pair
        if O and R.PairD <= Reach and O.Pair == R then
            R.Shape = ShapeOf(R.A, S, R.At)
            if R.Shape and R.Shape.Wall then
                WallKeys[R.Key] = true
                Walled[#Walled + 1] = R
            end
        end
    end
    for _, P in ipairs(Cables.WallGroups(Walled)) do
        P.Kind = Kinds[P.Kind] or "power"
        Plates[#Plates + 1] = P
    end
    for _, R in ipairs(Walled) do Dress(R, Moved) end
    for Key in pairs(Sock.Dressed) do
        if not WallKeys[Key] then Undress(Key, Moved) end
    end
    RedrawLinked(Moved)
    table.sort(Plates, function(A, B) return string.format("%.0f %.0f %.0f", A.C.X, A.C.Y, A.C.Z) < string.format("%.0f %.0f %.0f", B.C.X, B.C.Y, B.C.Z) end)
    SocketLook.Update(Plates, {}, Try(Sock.Material))
    local Idle, IdleWall, Hide = 0, 0, {}
    for _, U in ipairs(List) do
        local F = U.Pair
        if F and U.PairD <= Reach and F.Pair == U then
            local PairKey = U.Key .. ">" .. F.Key
            local USource, FSource = AddressOf(U.Source), AddressOf(F.Source)
            if USource == F.Key then
                Keep(U, F, S, PairKey)
                if U.Shape and U.Shape.Wall and F.Shape and F.Shape.Wall then Hide[U.Key] = U end
            elseif USource == nil and FSource ~= nil and FSource ~= U.Key and not Feeds(U.A, F.A) then
                if Sock.IsHost() then
                    Join(U, F, S, PairKey)
                else
                    Note(PairKey, string.format("%s and %s: the host's mod joins them", Describe(U), Describe(F)))
                end
            elseif USource == nil and FSource == nil and U.Key < F.Key then
                Idle = Idle + 1
                if U.Shape and U.Shape.Wall then IdleWall = IdleWall + 1 end
            end
        end
    end
    for Key, U in pairs(Hide) do
        local H = Sock.Hidden[Key]
        if H == nil or H.Id ~= Ident(U.A) then
            H = { A = U.A, Id = Ident(U.A), Next = 0 }
            Sock.Hidden[Key] = H
        end
        if os.clock() >= H.Next then
            H.Next = os.clock() + 2
            local N = HideRoute(U.A, true)
            if N > 0 and not Sock.Logged["hide"] then
                Sock.Logged["hide"] = true
                SaySocket(string.format("%s: its cable from the other one runs inside the wall; hidden (%d part(s))", Describe(U), N))
            end
        end
    end
    for Key, H in pairs(Sock.Hidden) do
        if Hide[Key] == nil then
            Sock.Hidden[Key] = nil
            if Valid(H.A) and HideRoute(H.A, false) > 0 then pcall(function() H.A:OnRep_Input() end) end
        end
    end
    if Idle ~= Sock.Idle then
        Sock.Idle = Idle
        if Idle > 0 then
            SaySocket(string.format("%d pair(s) with no cable in either (%d of them wall sockets): plug a cable into either and the other gets it through the floor",
                Idle, IdleWall))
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
        if next(Sock.Dressed) ~= nil then pcall(UndressAll) end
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
    Sock.Shapes, Sock.Dressed, Sock.Idle, Sock.Hidden = {}, {}, nil, {}
    SocketLook.Actor, SocketLook.Sig = nil, nil
end
return Cables
