    
                                                                                                  
                                                                                            
                                                                                                  

                                   
                                                                                                                     

                                                                             
  

local DCT = require("DCTHelpers")
local UI = require("DCTWidgets")
local L = UI.Lib

local Look = {}

local function Log(Message) print("[DCTLook] " .. tostring(Message) .. "\n") end
local function Valid(Object) return Object ~= nil and Object:IsValid() end
local function Try(Fn) local Ok, Value = pcall(Fn) if Ok then return Value end return nil end

                                 
function Look.List(Array)
    local Out = {}
    if Array == nil then return Out end
    pcall(function() Array:ForEach(function(_, Element) Out[#Out + 1] = Element:get() end) end)
    return Out
end

function Look.Describe(Object)
    if not Valid(Object) then return "none" end
    return Try(function() return Object:GetClass():GetFName():ToString() .. ":" .. Object:GetFName():ToString() end) or "?"
end

function Look.Color4(X) return { R = X.R, G = X.G, B = X.B, A = X.A } end
function Look.ColorText(X) return string.format("(%.2f %.2f %.2f %.2f)", X.R, X.G, X.B, X.A) end
function Look.Margin4(P) return { Left = P.Left, Top = P.Top, Right = P.Right, Bottom = P.Bottom } end

local HudRef = nil

                                                     
function Look.GetHud()
    if Valid(HudRef) then return HudRef end
    HudRef = nil
    local PlayerController = DCT.GetPlayerController()
    if not Valid(PlayerController) then return nil end
    local Hud = Try(function() return PlayerController:GetHUD() end)
    if not Valid(Hud) then Hud = Try(function() return PlayerController.MyHUD end) end
    if Valid(Hud) then HudRef = Hud end
    return HudRef
end

                                                  
function Look.Reset() HudRef = nil end

                                                                                   
function Look.CopyFont(To, From, FallbackSize)
    local Ok = pcall(function()
        local Src, Dst = From.Font, To.Font
        Dst.FontObject = Src.FontObject
        Dst.TypefaceFontName = Src.TypefaceFontName
        Dst.Size = Src.Size
        Dst.LetterSpacing = Src.LetterSpacing
    end)
    if not Ok then L.StyleText(To, FallbackSize, false) end
    return Ok
end

function Look.CopyColor(To, From)
    return pcall(function()
        local Src = From.ColorAndOpacity
        To:SetColorAndOpacity({ SpecifiedColor = Look.Color4(Src.SpecifiedColor), ColorUseRule = Src.ColorUseRule })
    end)
end

                                                                                 
                                                                
function Look.Palette(Plain)
    local P = setmetatable({}, { __index = UI.Colors })
    local Style = not Plain and StaticFindObject("/Game/DCT/UI/DA_DCT_UIStyle.DA_DCT_UIStyle") or nil
    if Valid(Style) then
        for Ours, Theirs in pairs({ Text = "Text", Dim = "TextSubtle", Accent = "Accent", On = "Success", Warn = "Warning", Off = "Danger" }) do
            local Value = Try(function() return Look.Color4(Style[Theirs]) end)
            if Value and Value.A > 0 then P[Ours] = Value end
        end
    end
    local T, A = P.Text, P.Accent
    P.Clear = UI.Colors.Clear
    P.Track = { R = T.R, G = T.G, B = T.B, A = 0.10 }
    P.Hover = { R = T.R, G = T.G, B = T.B, A = 0.06 }
    P.ChipOff = { R = T.R, G = T.G, B = T.B, A = 0.08 }
    P.ChipHover = { R = T.R, G = T.G, B = T.B, A = 0.14 }
    P.Select = { R = A.R, G = A.G, B = A.B, A = 0.24 }
    return P
end

local StyledClass, NoGameButtons = nil, false

                                                                                                 
                                                             
function Look.NewGameButton(Kind, SelectedKind, Like)
    if NoGameButtons then return nil end
    if not Valid(StyledClass) then StyledClass = StaticFindObject("/Script/AITycoon.DCTStyledButton") end
    if not Valid(StyledClass) then NoGameButtons = true return nil end
    local Ok, Button = pcall(function()
        local B = StaticConstructObject(StyledClass, L.GetOuter())
        if Like then
            pcall(function() B.CornerRadius = Like.CornerRadius end)
            pcall(function() B.bPlaySounds = Like.bPlaySounds end)
            pcall(function() B.SelectedKind = Like.SelectedKind end)
            B:SetKind(Like:GetKind())
        else
            if SelectedKind then B.SelectedKind = SelectedKind end
            B:SetKind(Kind)
        end
        return B
    end)
    if Ok and Valid(Button) then return Button end
    NoGameButtons = true
    Log("the game's buttons could not be made (" .. tostring(Button) .. "); using plain ones")
    return nil
end

                                                                                           
                                                                                               
local GlyphChecked, GlyphWorks = false, true
function Look.CanUseGlyph()
    if not GlyphChecked then
        GlyphChecked = true
        local Lib = StaticFindObject("/Script/Engine.Default__KismetStringLibrary")
        local Length = Valid(Lib) and Try(function() return Lib:Len(utf8.char(0xE335)) end) or nil
        GlyphWorks = Length == nil or Length == 1
        if not GlyphWorks then Log("icon text came through as " .. tostring(Length) .. " characters; using the game's icons") end
    end
    return GlyphWorks
end

                                                                                             
function Look.PutText(Block, Value, Fallback)
    if not Valid(Block) or Value == nil then return end
    if pcall(function() Block:SetText(type(Value) == "string" and FText(Value) or Value) end) then return end
    if Fallback then pcall(function() Block:SetText(FText(Fallback)) end) end
end

                                                                        
function Look.ReadBoxSlot(Slot)
    return {
        Size = Try(function() return { SizeRule = Slot.Size.SizeRule, Value = Slot.Size.Value } end) or { SizeRule = 1, Value = 1.0 },
        Padding = Try(function() return Look.Margin4(Slot.Padding) end),
        H = Try(function() return Slot.HorizontalAlignment end),
        V = Try(function() return Slot.VerticalAlignment end),
    }
end

function Look.ApplyBoxSlot(Slot, Layout)
    pcall(function() Slot:SetSize(Layout.Size) end)
    if Layout.Padding then pcall(function() Slot:SetPadding(Layout.Padding) end) end
    if Layout.H then pcall(function() Slot:SetHorizontalAlignment(Layout.H) end) end
    if Layout.V then pcall(function() Slot:SetVerticalAlignment(Layout.V) end) end
end

return Look
