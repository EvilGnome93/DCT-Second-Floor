    
                                                                                            

                                                                                                 
                                                                                                  
                                                                                               
                                                                                             
                                                                                                
                                                                                                
                                                                                  
  

local Look = { Actor = nil, Sig = nil, Failed = nil, Log = function() end }
local Tag = "DCTModSocketLook"

local Colours = {
    power = { 0.95, 0.72, 0.08 }, air = { 0.25, 0.75, 0.95 }, network = { 0.25, 0.85, 0.35 },
    water = { 0.15, 0.4, 0.95 }, drain = { 0.5, 0.33, 0.15 }, ["medium-voltage"] = { 0.95, 0.5, 0.1 },
    ["high-voltage"] = { 0.9, 0.15, 0.15 },
}
                                                                                                   
                                                                                                
                                                                               
local Steel = { 0.05, 0.055, 0.065 }
local DuctColour = { 0.075, 0.08, 0.09 }
local Names = { power = "POWER", air = "AIR", network = "NETWORK", water = "WATER", drain = "DRAIN",
    ["medium-voltage"] = "MV", ["high-voltage"] = "HV" }

local function Valid(Object) return Object ~= nil and Object:IsValid() end
local function Try(Fn)
    local Ok, Value = pcall(Fn)
    if Ok then return Value end
    return nil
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

local function Transform(X, Y, Z, Yaw)
    local A = math.rad(Yaw or 0) / 2
    return { Rotation = { X = 0.0, Y = 0.0, Z = math.sin(A), W = math.cos(A) }, Translation = { X = X, Y = Y, Z = Z },
        Scale3D = { X = 1.0, Y = 1.0, Z = 1.0 } }
end

                                                                                              

local function NewMesh() return { Vertices = {}, Triangles = {}, Normals = {}, UV = {}, Colours = {} } end
Look.NewMesh = NewMesh

                                                                                               
                                                                                                   
                                                                   
function Look.AddBox(M, C, D, Deep, Wide, High, Col)
    local Across = { X = -D.Y, Y = D.X }
    local function At(A, B, H)
        return { X = C.X + D.X * A + Across.X * B, Y = C.Y + D.Y * A + Across.Y * B, Z = C.Z + H }
    end
    local Faces = {}
    for _, S in ipairs({ 1, -1 }) do
        Faces[#Faces + 1] = { N = { X = D.X * S, Y = D.Y * S, Z = 0 },
            Q = { At(S * Deep, -Wide, -High), At(S * Deep, Wide, -High), At(S * Deep, Wide, High), At(S * Deep, -Wide, High) } }
        Faces[#Faces + 1] = { N = { X = Across.X * S, Y = Across.Y * S, Z = 0 },
            Q = { At(-Deep, S * Wide, -High), At(Deep, S * Wide, -High), At(Deep, S * Wide, High), At(-Deep, S * Wide, High) } }
        Faces[#Faces + 1] = { N = { X = 0, Y = 0, Z = S },
            Q = { At(-Deep, -Wide, S * High), At(Deep, -Wide, S * High), At(Deep, Wide, S * High), At(-Deep, Wide, S * High) } }
    end
    for _, F in ipairs(Faces) do
        local A, B, Q3 = F.Q[1], F.Q[2], F.Q[3]
        local U = { X = B.X - A.X, Y = B.Y - A.Y, Z = B.Z - A.Z }
        local V = { X = Q3.X - A.X, Y = Q3.Y - A.Y, Z = Q3.Z - A.Z }
        local Cross = { X = U.Y * V.Z - U.Z * V.Y, Y = U.Z * V.X - U.X * V.Z, Z = U.X * V.Y - U.Y * V.X }
        local Q = F.Q
        if Cross.X * F.N.X + Cross.Y * F.N.Y + Cross.Z * F.N.Z > 0 then Q = { Q[1], Q[4], Q[3], Q[2] } end
        local First = #M.Vertices
        for _, P in ipairs(Q) do
            M.Vertices[#M.Vertices + 1] = P
            M.Normals[#M.Normals + 1] = F.N
            M.Colours[#M.Colours + 1] = { R = Col[1], G = Col[2], B = Col[3], A = 1 }
            M.UV[#M.UV + 1] = { X = 0, Y = 0 }
        end
        for _, K in ipairs({ 0, 1, 2, 0, 2, 3 }) do M.Triangles[#M.Triangles + 1] = First + K end
    end
end

                                                                                            
                                                                                            
                          
function Look.Shapes(Plates, Ducts)
    local M, Texts = NewMesh(), {}
    for _, P in ipairs(Plates) do
        Look.AddBox(M, P.C, P.D, P.Deep, P.Wide, P.High, Steel)
                                                                                             
        local BandZ = P.C.Z + P.High - 12
        local Front = { X = P.C.X - P.D.X * (P.Deep + 0.5), Y = P.C.Y - P.D.Y * (P.Deep + 0.5), Z = BandZ }
        Look.AddBox(M, Front, P.D, 0.75, P.Wide - 3, 5, Colours[P.Kind] or { 0.8, 0.8, 0.8 })
                                                                            
        local TextZ = (math.max(P.Top, P.C.Z - P.High) + BandZ - 5) / 2
        local Yaw = math.deg(math.atan(-P.D.Y, -P.D.X))
        Texts[#Texts + 1] = { Text = Names[P.Kind] or string.upper(tostring(P.Kind)), X = P.C.X - P.D.X * (P.Deep + 1.5),
            Y = P.C.Y - P.D.Y * (P.Deep + 1.5), Z = TextZ, Yaw = Yaw }
    end
    for _, U in ipairs(Ducts) do
        if U.Z2 - U.Z1 > 2 then
            Look.AddBox(M, { X = U.X, Y = U.Y, Z = (U.Z1 + U.Z2) / 2 }, U.D, U.Deep, U.Wide, (U.Z2 - U.Z1) / 2, DuctColour)
        end
    end
    return M, Texts
end

                                                                               

function Look.Clear()
    if Valid(Look.Actor) then pcall(function() Look.Actor:K2_DestroyActor() end) end
    Look.Actor, Look.Sig = nil, nil
    for _, Actor in ipairs(FindAllOf("TargetPoint") or {}) do
        if Valid(Actor) and Try(function() return Actor:ActorHasTag(FName(Tag)) end) == true then
            pcall(function() Actor:K2_DestroyActor() end)
        end
    end
end

local function Build(M, Texts, Material)
    local PointClass = Asset("/Script/Engine.TargetPoint")
    local ProcClass = Asset("/Script/ProceduralMeshComponent.ProceduralMeshComponent")
    if PointClass == nil or ProcClass == nil then error("engine classes not loaded") end
    local UEHelpers = require("UEHelpers")
    local Statics = UEHelpers.GetGameplayStatics()
    local Root = Transform(0, 0, 0, 0)
    local Actor = Statics:BeginDeferredActorSpawnFromClass(UEHelpers.GetWorld(), PointClass, Root, 1, nil, 1)
    if not Valid(Actor) then error("the game refused to spawn it") end
    Statics:FinishSpawningActor(Actor, Root, 1)
    Look.Actor = Actor
    pcall(function() Actor:SetActorHiddenInGame(false) end)
    pcall(function() Actor.Tags[#Actor.Tags + 1] = FName(Tag) end)
    local Mesh = Actor:AddComponentByClass(ProcClass, false, Transform(0, 0, 0, 0), false)
    if not Valid(Mesh) then error("couldn't add its mesh") end
    Mesh:CreateMeshSection_LinearColor(0, M.Vertices, M.Triangles, M.Normals, M.UV, {}, {}, {}, M.Colours, {}, false, false)
    if Material then Mesh:SetMaterial(0, Material) end
    pcall(function() Mesh:SetCollisionEnabled(0) end)
    local TextClass = Asset("/Script/Engine.TextRenderComponent")
    local Shown = 0
    for _, T in ipairs(TextClass and Texts or {}) do
        local Ok = pcall(function()
            local C = Actor:AddComponentByClass(TextClass, false, Transform(T.X, T.Y, T.Z, T.Yaw), false)
            C:K2_SetText(FText(T.Text))
            C:SetWorldSize(13)
            C:SetHorizontalAlignment(1)           
            C:SetVerticalAlignment(1)                           
            C:SetTextRenderColor({ R = 235, G = 238, B = 242, A = 255 })
            pcall(function() C:SetCollisionEnabled(0) end)
        end)
        if Ok then Shown = Shown + 1 end
    end
    return Shown
end

                                                                                    
function Look.Update(Plates, Ducts, Material)
    if Look.Failed then return end
    local Parts = {}
    for _, P in ipairs(Plates) do
        Parts[#Parts + 1] = string.format("%s %.0f %.0f %.0f %.2f %.2f %.0f %.0f %.0f %.0f", P.Kind, P.C.X, P.C.Y, P.C.Z, P.D.X, P.D.Y, P.Deep, P.Wide, P.High, P.Top)
    end
    for _, U in ipairs(Ducts) do Parts[#Parts + 1] = string.format("duct %.0f %.0f %.0f %.0f", U.X, U.Y, U.Z1, U.Z2) end
    local Sig = table.concat(Parts, ";")
    if Sig == Look.Sig and (Sig == "" or Valid(Look.Actor)) then return end
    Look.Clear()
    if Sig == "" then Look.Sig = "" return end
    local M, Texts = Look.Shapes(Plates, Ducts)
    local Ok, Shown = pcall(Build, M, Texts, Material)
    if not Ok then
        Look.Failed = tostring(Shown)
        Look.Clear()
        Look.Log("floor sockets: couldn't build their wall-socket look (" .. Look.Failed .. "); they work without it")
        return
    end
    Look.Sig = Sig
    Look.Log(string.format("floor sockets: wall-socket look built: %d plate(s), %d duct(s), %d of %d name(s) shown%s", #Plates, #Ducts,
        Shown, #Texts, Material and "" or " (without the hall's material)"))
end

return Look
