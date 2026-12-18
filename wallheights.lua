-- Wall shelves and wall signs upstairs.
-- The game hangs them at fixed heights above the hall's ground floor: the wall cable shelf at WallShelfHeights
-- (DCTCableSettings, 94 and 204 cm) and the wall sign at its MountHeight (110 cm). Upstairs that is under the
-- floor: the preview can't be seen and a click places the thing downstairs. While the player stands upstairs with
-- one of these in build mode, both are raised by the floor's height; otherwise they are the game's own.
-- Only then: cables measure WallShelfHeights from the floor under them, so with raised values a cable upstairs went
-- up through the ceiling (pinned at 10.76 m instead of 6.5 m).
local WallHeights = {}

local SettingsPath = "/Script/AITycoon.Default__DCTCableSettings"
local SignPath = "/Game/DCT/Interactables/Decor/BP_DCT_WallSign.Default__BP_DCT_WallSign_C"
local SignDefinition = "/Game/DCT/Data/DA_Build_WallSign.DA_Build_WallSign"
local Below = 60            -- cm: feet this little under the floor's height still count as upstairs (as FloorOf)

local Original = nil        -- the game's own values, read while nothing is raised
local Raised = 0            -- cm the values are raised by now

local function Valid(Object)
    if Object == nil then return false end
    local Ok, Is = pcall(function() return Object:IsValid() end)
    return Ok and Is == true
end
local function Try(Fn)
    local Ok, Value = pcall(Fn)
    if Ok then return Value end
    return nil
end

local function Settings()
    local Object = StaticFindObject(SettingsPath)
    if Valid(Object) then return Object end
end
-- The class default of the wall sign the build menu places (also used for posters built on it).
local function Sign()
    local Object = StaticFindObject(SignPath)
    if Valid(Object) then return Object end
    local Definition = StaticFindObject(SignDefinition)
    local Class = Valid(Definition) and Try(function() return Definition.ActorClass end)
    Object = Valid(Class) and Try(function() return Class:GetCDO() end)
    if Valid(Object) then return Object end
end

local function ReadOriginal(S, W)
    local Shelf = {}
    if S then pcall(function() S.WallShelfHeights:ForEach(function(_, E) Shelf[#Shelf + 1] = E:get() end) end) end
    local Mount = W and Try(function() return W.MountHeight end)
    return { Shelf = Shelf, Sign = type(Mount) == "number" and Mount or nil }
end

local function Apply(Lift, Log)
    if Lift == Raised then return end
    local S, W = Settings(), Sign()
    if Original == nil then
        if Raised ~= 0 or (S == nil and W == nil) then return end
        Original = ReadOriginal(S, W)
    end
    if S then
        for I, Height in ipairs(Original.Shelf) do pcall(function() S.WallShelfHeights[I] = Height + Lift end) end
    end
    if W and Original.Sign then pcall(function() W.MountHeight = Original.Sign + Lift end) end
    Raised = Lift
    if Log then Log(Lift == 0 and "wall shelves and signs: ground floor heights"
        or string.format("wall shelves and signs: %d cm higher, the player holds one upstairs", Lift)) end
end

-- Is the player holding a wall shelf, a wall sign or something built on one (a poster) in build mode?
local function HoldsWallThing(Controller)
    local Builder = Valid(Controller) and Try(function() return Controller.Builder end)
    if not Valid(Builder) or Try(function() return Builder:IsSessionActive() end) ~= true then return false end
    local Definition = Try(function() return Builder.Definition end)
    if not Valid(Definition) then return false end
    local Names = { Try(function() return Definition:GetFName():ToString() end) or "",
        Try(function() return Definition.ActorClass:GetFName():ToString() end) or "" }
    for _, Name in ipairs(Names) do
        if Name:find("WallShelf", 1, true) or Name:find("WallSign", 1, true) then return true end
    end
    return false
end

-- Call often. Stairs: Floors.Stairs(), nil without a floor. Controller: the local player's controller.
function WallHeights.Tick(Stairs, Controller, Log)
    local Pawn = Valid(Controller) and Try(function() return Controller.Pawn end)
    if Stairs == nil or not Valid(Pawn) or not HoldsWallThing(Controller) then Apply(0, Log) return end
    local L = Try(function() return Pawn:K2_GetActorLocation() end)
    if L == nil then return end
    local Half = Try(function() return Pawn.CapsuleComponent:GetScaledCapsuleHalfHeight() end) or 90
    local Upstairs = L.Z - Half >= Stairs.Place.Z + Stairs.Height - Below
    Apply(Upstairs and Stairs.Height or 0, Log)
end

-- A new world: the values are class defaults and outlive it.
function WallHeights.Reset(Log) Apply(0, Log) end

return WallHeights
