    
                                                                                                 
                                                      

                                                                                                
                                                                                                 
                                                                                                 
                                                                                       
                                                                                            
                                                                                                  
                                                                                                             
                                                                                              
                                          
                                                                                                          
                                                                                                

                                                                                         
                                                                                               
                                                                                          
  

local DCT = require("DCTHelpers")
local UI = require("DCTWidgets")
local Look = require("DCTLook")
local Floors = require("floors")

local LC = { Enabled = true }
local L = UI.Lib

local Prefix = "DCTFloorCard_"
local ConfirmSeconds = 4
local LocationsPage = 4                             
local Glyph = 0xE53B                              
local Kinds = { Primary = 0, Secondary = 1, Success = 4, Danger = 5 }

local State = { Page = nil, SearchedAt = -100, BuildFailedAt = -100, Confirm = nil, ConfirmAt = -100, LastInfo = nil }
local W = nil                                                 
local Counter = 0
local LogCounts = {}

local function Log(Message) print("[DCT_SecondFloor] " .. tostring(Message) .. "\n") end
local function LogLimited(Key, Message, Max)
    LogCounts[Key] = (LogCounts[Key] or 0) + 1
    if LogCounts[Key] <= (Max or 1) then Log(Message) end
end
local function Now() return os.clock() end
local function Valid(Object) return Object ~= nil and Object:IsValid() end
local function Try(Fn) local Ok, Value = pcall(Fn) if Ok then return Value end return nil end
local function Hovered(Widget) return Valid(Widget) and Try(function() return Widget:IsHovered() end) == true end
local function Unique(Tag)
    Counter = Counter + 1
    return string.format("%s%s%d_%d", Prefix, Tag, os.time() % 100000, Counter)
end
local function Money(N) return "$" .. DCT.FormatShort(N) end

                                                                                    
local function Kind(Widget, Name)
    local Class = L.GetClass(Name)
    return Class ~= nil and Valid(Widget) and Try(function() return Widget:IsA(Class) end) == true
end

local PanelClass = nil
local function IsPanel(Widget)
    if not Valid(PanelClass) then PanelClass = StaticFindObject("/Script/UMG.PanelWidget") end
    return Valid(PanelClass) and Valid(Widget) and Try(function() return Widget:IsA(PanelClass) end) == true
end

                                                                                   

                                                                 
local function OpenPage()
    local Hud = Look.GetHud()
    local Menu = Hud and Try(function() return Hud.CompanyMenuWidget end)
    if not Valid(Menu) then return nil end
    if Try(function() return Hud:IsCompanyMenuOpen() end) == false then return nil end
    local Shown = Try(function() return Menu:GetPage() end)
    if Shown ~= nil and Shown ~= LocationsPage then return nil end
    if not Valid(State.Page) then
        State.Page = nil
        if Now() - State.SearchedAt < 2 then return nil end
        State.SearchedAt = Now()
        for _, Page in ipairs(FindAllOf("DCTLocationsPageWidget") or {}) do
            if Valid(Page) and Valid(Try(function() return Page.MilestoneCard end)) then State.Page = Page break end
        end
        if State.Page == nil then return nil end
    end
    if Shown == nil and Try(function() return State.Page:IsVisible() end) ~= true then return nil end
    return State.Page
end

                                                                                     
local function Column(Card)
    local Child = Card
    for _ = 1, 4 do
        local Parent = Try(function() return Child:GetParent() end)
        if not Valid(Parent) then break end
        if Kind(Parent, "VerticalBox") or Kind(Parent, "ScrollBox") then return Parent, Child end
        Child = Parent
    end
    error("the Milestones card isn't in a column (" .. Look.Describe(Try(function() return Card:GetParent() end)) .. ")")
end

                                                                                            
local function HeaderParts(Card)
    local Title, Icon, Tile, FirstWord = nil, nil, nil, nil
    local Seen = 0
    local function Walk(Widget, Depth)
        if Depth > 6 or Seen > 60 or (Title and Icon) then return end
        Seen = Seen + 1
        if Kind(Widget, "TextBlock") then
            local Text = Try(function() return Widget:GetText():ToString() end) or ""
            if Text == "Milestones" then Title = Widget
            elseif Text:match("%a%a%a") and FirstWord == nil then FirstWord = Widget
            elseif Icon == nil and utf8.len(Text) == 1 and not Text:match("%w") then
                Icon = Widget
                local Parent = Try(function() return Widget:GetParent() end)
                if Kind(Parent, "Border") then Tile = Parent end
            end
            return
        end
        if not IsPanel(Widget) then return end                                                                   
        for i = 0, (Try(function() return Widget:GetChildrenCount() end) or 0) - 1 do
            Walk(Widget:GetChildAt(i), Depth + 1)
        end
    end
    Walk(Card, 0)
    return Title or FirstWord, Icon, Tile
end

                                                                                     

local function NewText(Like, Size, Value, Color)
    local Block = L.New("TextBlock")
    if Like then Look.CopyFont(Block, Like, Size) else L.StyleText(Block, Size, false) end
    if Color then pcall(function() Block:SetColorAndOpacity({ SpecifiedColor = Color, ColorUseRule = 0 }) end)
    elseif Like then Look.CopyColor(Block, Like) end
    if Value then Block:SetText(FText(Value)) end
    return Block
end

local function SetText(Block, Cache, Key, Value)
    if Cache[Key] ~= Value then Cache[Key] = Value pcall(function() Block:SetText(FText(Value)) end) end
end

local function SetColor(Block, Cache, Key, Color)
    if Cache[Key] ~= Color then
        Cache[Key] = Color
        pcall(function() Block:SetColorAndOpacity({ SpecifiedColor = Color, ColorUseRule = 0 }) end)
    end
end

                                                                                            
local function Button(Card, Text, ButtonKind)
    local B = { Kind = ButtonKind, Enabled = true, Shown = true, Cache = {} }
    B.Widget = Look.NewGameButton(ButtonKind, 0)
    B.Game = B.Widget ~= nil
    if not B.Game then B.Widget = L.Filled(nil, Card.P.ChipOff) end
    B.Text = NewText(Card.TitleLike, 14, Text, Card.P.Text)
    pcall(function() B.Text:SetVisibility(3) end)
    local Slot = B.Widget:SetContent(B.Text)
    pcall(function() Slot:SetPadding(L.Margin(16, 8)) Slot:SetHorizontalAlignment(2) Slot:SetVerticalAlignment(2) end)
    return B
end

local function SetButton(Card, B, Text, ButtonKind, Enabled, Shown)
    if B.Shown ~= Shown then
        B.Shown = Shown
        pcall(function() B.Widget:SetVisibility(Shown and 0 or 1) end)
    end
    if not Shown then return end
    SetText(B.Text, B.Cache, "Text", Text)
    if B.Game and B.Kind ~= ButtonKind then B.Kind = ButtonKind pcall(function() B.Widget:SetKind(ButtonKind) end) end
    if B.Enabled ~= Enabled then
        B.Enabled = Enabled
        if B.Game then pcall(function() B.Widget:SetIsEnabled(Enabled) end) end
        SetColor(B.Text, B.Cache, "Color", Enabled and Card.P.Text or Card.P.Dim)
    end
end

                                                                                             
                                                               
local function InsertAfter(Holder, Anchor, Widget)
    local After, Found = {}, false
    for i = 0, Holder:GetChildrenCount() - 1 do
        local Child = Holder:GetChildAt(i)
        if Valid(Child) then
            if Found then After[#After + 1] = { Widget = Child, Layout = Look.ReadBoxSlot(Child.Slot) } end
            if Child:GetAddress() == Anchor:GetAddress() then Found = true end
        end
    end
    for _, Entry in ipairs(After) do Holder:RemoveChild(Entry.Widget) end
    local Ok, Slot = pcall(function() return Holder:AddChild(Widget) end)
    for _, Entry in ipairs(After) do
        pcall(function() Look.ApplyBoxSlot(Holder:AddChild(Entry.Widget), Entry.Layout) end)
    end
    if not Ok then error(Slot) end
    return Slot
end

local function Build(Page, Card, Holder, Anchor)
    local TitleLike, IconLike, TileLike = HeaderParts(Card)
    local Row0 = nil
    for _, Row in ipairs(Look.List(Try(function() return Page.MilestoneRows end))) do
        if Valid(Row) then Row0 = Row break end
    end
    local MetaLike = Row0 and Try(function() return Row0.MetaText end)
    if not Kind(MetaLike, "TextBlock") then MetaLike = nil end
    local New = { P = Look.Palette(false), Cache = {}, TitleLike = TitleLike }
    local P = New.P

    local OldOuter = L.GetOuter()
    L.SetOuter(Holder:GetOuter())
    local Ok, Err = pcall(function()
        local Line = L.New("HorizontalBox")

                                                  
        local Icon = NewText(IconLike, 18, nil, IconLike == nil and P.Accent or nil)
        if IconLike and Look.CanUseGlyph() then pcall(function() Icon:SetText(FText(utf8.char(Glyph))) end) end
        local TileSize = nil
        local TileParent = TileLike and Try(function() return TileLike:GetParent() end)
        if Kind(TileParent, "SizeBox") then TileSize = Try(function() return TileParent.WidthOverride end) end
        if not TileSize or TileSize < 24 then TileSize = Try(function() return TileLike:GetDesiredSize().X end) end
        if not TileSize or TileSize < 24 then TileSize = 44 end
        local Back = L.New("Border")
        local Copied = TileLike ~= nil and pcall(function()
            Back:SetBrush(TileLike.Background)
            Back:SetBrushColor(Look.Color4(TileLike.BrushColor))
        end)
        if not Copied then Back:SetBrushColor({ R = P.Accent.R, G = P.Accent.G, B = P.Accent.B, A = 0.18 }) end
        local Inner = Back:SetContent(Icon)
        pcall(function() Inner:SetHorizontalAlignment(2) Inner:SetVerticalAlignment(2) end)
        local TileBox = L.New("SizeBox")
        TileBox:SetWidthOverride(TileSize)
        TileBox:SetHeightOverride(TileSize)
        TileBox:SetContent(Back)
        L.AddToHBox(Line, TileBox, false, L.Margin(0, 0, 14, 0))

                                      
        local Texts = L.New("VerticalBox")
        New.Title = NewText(TitleLike, 20, "Second floor", TitleLike == nil and P.Text or nil)
        New.Meta = NewText(MetaLike, 13, "", MetaLike == nil and P.Dim or nil)
        pcall(function() New.Meta:SetAutoWrapText(true) end)
        L.AddToVBox(Texts, New.Title)
        L.AddToVBox(Texts, New.Meta, L.Margin(0, 2, 0, 0))
        L.AddToHBox(Line, Texts, true)

        New.A = Button(New, "Whole room", Kinds.Primary)
        New.B = Button(New, "75%, open middle", Kinds.Secondary)
        New.C = Button(New, "Shield radiation", Kinds.Primary)
        L.AddToHBox(Line, New.A.Widget, false, L.Margin(16, 0, 0, 0))
        L.AddToHBox(Line, New.B.Widget, false, L.Margin(8, 0, 0, 0))
        L.AddToHBox(Line, New.C.Widget, false, L.Margin(8, 0, 0, 0))
        SetButton(New, New.C, "Shield radiation", Kinds.Primary, true, false)

                                                                 
        New.Root = L.New("Border", Unique("Card_"))
        local Styled = pcall(function()
            New.Root:SetBrush(Card.Background)
            New.Root:SetBrushColor(Look.Color4(Card.BrushColor))
        end)
        if not Styled then New.Root:SetBrushColor(UI.Colors.Header) end
        local Pad = Try(function() return Look.Margin4(Card.Padding) end)
        New.Root:SetPadding((Pad and Pad.Left + Pad.Top > 0) and Pad or L.Margin(20, 16))
        New.Root:SetContent(Line)
        New.Root:SetVisibility(4)                                                                    

        local Slot = InsertAfter(Holder, Anchor, New.Root)
        local Layout = Look.ReadBoxSlot(Anchor.Slot)
        Layout.Size = { SizeRule = 0, Value = 1.0 }                                                          
        local Gap = Layout.Padding and Layout.Padding.Top or 0
        Layout.Padding = { Left = Layout.Padding and Layout.Padding.Left or 0, Top = math.max(Gap, 16),
            Right = Layout.Padding and Layout.Padding.Right or 0, Bottom = 0 }
        Look.ApplyBoxSlot(Slot, Layout)
        New.Address = New.Root:GetAddress()
    end)
    L.SetOuter(OldOuter)
    if not Ok then error(Err) end
    LogLimited("look", string.format("locations: second floor card copies %s, %s, %s and %s (column %s)", Look.Describe(Card),
        Look.Describe(TitleLike), Look.Describe(TileLike), Look.Describe(MetaLike), Look.Describe(Holder)), 1)
    return New
end

                                                                                         
local function Ensure(Page)
    local Card = Try(function() return Page.MilestoneCard end)
    if not Valid(Card) then error("the page has no Milestones card") end
    local Holder, Anchor = Column(Card)
    local Mine = nil
    for i = Holder:GetChildrenCount() - 1, 0, -1 do
        local Child = Holder:GetChildAt(i)
        if Valid(Child) and string.find(Child:GetFName():ToString(), Prefix, 1, true) == 1 then
            if W and Child:GetAddress() == W.Address then Mine = Child else Child:RemoveFromParent() end
        end
    end
    if Mine == nil then
        if W then LogLimited("rebuilt", "locations: the page was rebuilt; adding the second floor card again", 3) end
        W = nil
        if Now() - State.BuildFailedAt < 5 then return end
        local Ok, New = pcall(Build, Page, Card, Holder, Anchor)
        if not Ok then
            State.BuildFailedAt = Now()
            LogLimited("build", "locations: could not add the second floor card: " .. tostring(New), 3)
            return
        end
        W = New
        Log("locations: second floor card added to the Locations page")
    end
end

                                                                                 

local function Confirming(Which) return State.Confirm == Which and Now() - State.ConfirmAt < ConfirmSeconds end

local function Render()
    local Info = Floors.Info()
    local Prices = Floors.Prices()
    local Cash = DCT.GetMoney() or 0
    State.LastInfo, State.Prices = Info, Prices
    local P = W.P
    local Meta, MetaColor
    if not Info.Fits then
        Meta = string.format("Needs a hall at least 8.5 m high: move to the Datacenter Hall first%s.",
            Info.HallHeight and string.format(" (this one is %.1f m)", Info.HallHeight / 100) or "")
        MetaColor = P.Dim
        SetButton(W, W.A, "Whole room  " .. Money(Prices.whole), Kinds.Primary, false, true)
        SetButton(W, W.B, "75%, open middle  " .. Money(Prices.gallery), Kinds.Secondary, false, true)
        SetButton(W, W.C, "", Kinds.Primary, false, false)
    elseif Info.Built then
        local Back = math.floor(((Info.Paid or 0) + (Info.Shield or 0)) / 2)
        local Shielded = (Info.Shield or 0) > 0
        Meta = string.format("Built: %s, 4.25 m up. %s%s %s", Info.ModeName or "second floor",
            Info.Upstairs == 0 and "Nothing upstairs yet." or string.format("%d machine(s) upstairs.", Info.Upstairs),
            Info.Paid > 0 and string.format(" Paid %s.", Money(Info.Paid + (Info.Shield or 0))) or "",
            Shielded and "Radiation shielded: reactors upstairs are walled in, so their radiation stays upstairs."
                or (Info.ShieldWorks and "Radiation from reactors upstairs reaches the floor below until it is shielded."
                    or "Radiation goes through the floor (shielding can't work here: see UE4SS.log)."))
        MetaColor = nil
        local Text = Confirming("remove") and (Back > 0 and ("Remove: " .. Money(Back) .. " back?") or "Remove it?") or "Remove"
        SetButton(W, W.A, Text, Kinds.Danger, Info.Upstairs == 0, true)
        SetButton(W, W.B, Floors.LightsOn() and "Lights on" or "Lights off", Kinds.Secondary, true, true)
        local ShieldText = Confirming("shield") and ("Confirm " .. Money(Info.ShieldPrice)) or ("Shield radiation  " .. Money(Info.ShieldPrice))
        SetButton(W, W.C, ShieldText, Confirming("shield") and Kinds.Success or Kinds.Primary, Cash >= Info.ShieldPrice,
            not Shielded and Info.ShieldWorks)
        if Info.Upstairs > 0 then Meta = Meta .. " Clear upstairs to remove it." end
    else
        SetButton(W, W.C, "", Kinds.Primary, false, false)
        Meta = "A floor 4.25 m up with stairs and rails. The stairs start 1.5 m in front of where you stand, climbing the way you face."
        MetaColor = nil
        local function Label(Which, Name, Price)
            if Confirming(Which) then return "Confirm " .. Money(Price) end
            return Name .. "  " .. Money(Price)
        end
        local KindA = Confirming("whole") and Kinds.Success or Kinds.Primary
        local KindB = Confirming("gallery") and Kinds.Success or Kinds.Secondary
        SetButton(W, W.A, Label("whole", "Whole room", Prices.whole), KindA, Cash >= Prices.whole, true)
        SetButton(W, W.B, Label("gallery", "75%, open middle", Prices.gallery), KindB, Cash >= Prices.gallery, true)
        if Cash < Prices.gallery then Meta = "Not enough money yet. " .. Meta end
    end
    SetText(W.Meta, W.Cache, "Meta", Meta)
    if MetaColor then SetColor(W.Meta, W.Cache, "MetaColor", MetaColor) end
end

function LC.Tick()
    if W then W.Visible = false end
    if not LC.Enabled or not DCT.InGame() then return end
    local Page = OpenPage()
    if Page == nil then
        State.Confirm = nil
        return
    end
    local Ok, Err = pcall(Ensure, Page)
    if not Ok then LogLimited("ensure", "locations: " .. tostring(Err), 3) return end
    if W == nil then return end
    W.Visible = true
    local OkRender, RenderErr = pcall(Render)
    if not OkRender then LogLimited("render", "locations: " .. tostring(RenderErr), 3) end
end

function LC.IsShown() return W ~= nil and W.Visible == true and Valid(W.Root) end

                                                                         
function LC.Click(Report)
    if not LC.IsShown() then return false end
    local Info, Prices = State.LastInfo, State.Prices
    if Info == nil or Prices == nil then return Hovered(W.Root) end
    local Which = nil
    if Hovered(W.A.Widget) and W.A.Shown then Which = Info.Built and "remove" or "whole"
    elseif Hovered(W.B.Widget) and W.B.Shown then Which = Info.Built and "lights" or "gallery"
    elseif Hovered(W.C.Widget) and W.C.Shown and Info.Built then Which = "shield" end
    if Which == nil then return Hovered(W.Root) end
    if Which == "lights" then
        Report(Floors.ToggleLights())
        pcall(Render)
        return true
    end
    local B = (Which == "gallery") and W.B or (Which == "shield" and W.C) or W.A
    if not B.Enabled then
        if not Info.Fits then Report(false, "The second floor needs the Datacenter Hall")
        elseif Which == "shield" then Report(false, "Not enough money for the shielding")
        elseif Info.Built then Report(false, string.format("%d machine(s) stand upstairs: move or remove them first", Info.Upstairs))
        else Report(false, "Not enough money for that floor") end
        return true
    end
    if not Confirming(Which) then
        State.Confirm, State.ConfirmAt = Which, Now()
        pcall(Render)
        return true
    end
    State.Confirm = nil
    local Ok, Message
    if Which == "remove" then Ok, Message = Floors.Sell()
    elseif Which == "shield" then Ok, Message = Floors.BuyShield(Info.ShieldPrice)
    else Ok, Message = Floors.Buy(Which, Prices[Which]) end
    Report(Ok, Message)
    pcall(Render)
    return true
end

                               
function LC.Destroy()
    if W and Valid(W.Root) then pcall(function() W.Root:RemoveFromParent() end) end
    W = nil
end

function LC.OnWorldChanged()
    W = nil
    Look.Reset()
    State.Page, State.Confirm, State.LastInfo, State.Prices = nil, nil, nil, nil
end

return LC
