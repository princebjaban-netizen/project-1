-- Roblox Mobile/PC Exploit Script
-- Re-execution guard
if _G.CheatLoaded then
    pcall(_G.CheatCleanup)
end
_G.CheatLoaded = true

------------------------------------------------------------------ services
local ok, Players     = pcall(game.GetService, game, "Players")
local LP              = ok and Players.LocalPlayer
local ok2, RS         = pcall(game.GetService, game, "RunService")
local ok3, UIS        = pcall(game.GetService, game, "UserInputService")
local ok4, TweenSvc   = pcall(game.GetService, game, "TweenService")
local ok5, Lighting   = pcall(game.GetService, game, "Lighting")
local ok6, VU         = pcall(game.GetService, game, "VirtualUser")
local Camera          = workspace.CurrentCamera

if not (ok and ok2 and ok3 and ok4 and ok5) then return end
RS = ok2 and RS; UIS = ok3 and UIS; TweenSvc = ok4 and TweenSvc
Lighting = ok5 and Lighting; VU = ok6 and VU

------------------------------------------------------------------ state
local connections     = {}
local flags = {
    silentAim = false, standardAim = false, teamCheck = false,
    visCheck  = false, prediction  = false,
    fly       = false, speedHack   = false, jumpHack  = false,
    noclip    = false, infiniteJump= false,
    esp       = false, chams       = false, fullbright= false,
    autoCollect=false, spinbot     = false, killAura  = false, antiAfk = false,
}
local sliders = {
    fov=150, smooth=10, flySpeed=80, speed=30, jump=100, auraRadius=20,
    hitPart="Head",
}

local character, humanoid, hrp
local origLightBrightness, origClockTime
local espObjects  = {}   -- [player] = {billboard, label, dist}
local chamObjects = {}   -- [player] = SelectionBox
local flyBody     = {vel=nil, gyro=nil}
local flyJoystick = {}   -- gui parts
local joystickInput= nil
local joystickDelta= Vector2.new(0,0)
local riseHeld, sinkHeld = false, false
local silentTarget = nil
local realCF       = nil
local infiniteJumpConn = nil
local antiAfkConn  = nil
local drawCircle   = nil
local hasDrawing   = type(Drawing) == "table" or type(Drawing) == "userdata"
local isMobile     = UIS.TouchEnabled and not UIS.KeyboardEnabled

------------------------------------------------------------------ helpers
local function conn(signal, fn)
    local c = signal:Connect(fn)
    table.insert(connections, c)
    return c
end

local function getChar()
    return LP and LP.Character
end

local function refreshChar()
    local c = getChar()
    if not c then character=nil; humanoid=nil; hrp=nil; return end
    character = c
    humanoid  = c:FindFirstChildOfClass("Humanoid")
    hrp       = c:FindFirstChild("HumanoidRootPart")
end

local function getEnemies()
    local list = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p == LP then continue end
        if flags.teamCheck and p.Team == LP.Team then continue end
        local c = p.Character
        if not c then continue end
        local h = c:FindFirstChildOfClass("Humanoid")
        if not h or h.Health <= 0 then continue end
        list[#list+1] = p
    end
    return list
end

local function getTargetPart(char)
    local hp = sliders.hitPart
    if hp == "Random" then
        local parts = {"Head","UpperTorso","Torso"}
        hp = parts[math.random(1,3)]
    end
    return char:FindFirstChild(hp) or char:FindFirstChild("HumanoidRootPart")
end

local function isVisible(target)
    if not hrp then return false end
    local origin = Camera.CFrame.Position
    local dir    = (target.Position - origin)
    local rp     = RaycastParams.new()
    rp.FilterDescendantsInstances = {character}
    rp.FilterType = Enum.RaycastFilterType.Exclude
    local result = workspace:Raycast(origin, dir, rp)
    return result == nil or result.Instance:IsDescendantOf(target.Parent)
end

local function nearestEnemy()
    local best, bestDist, bestPart = nil, math.huge, nil
    local sw = Camera.ViewportSize
    local center = Vector2.new(sw.X/2, sw.Y/2)
    for _, p in ipairs(getEnemies()) do
        local c = p.Character
        local part = getTargetPart(c)
        if not part then continue end
        local ok_, sp, vis = pcall(Camera.WorldToScreenPoint, Camera, part.Position)
        if not ok_ or not vis then continue end
        local sp2 = Vector2.new(sp.X, sp.Y)
        local d2d = (sp2 - center).Magnitude
        if d2d > sliders.fov then continue end
        if flags.visCheck and not isVisible(part) then continue end
        local d3 = (Camera.CFrame.Position - part.Position).Magnitude
        if d3 < bestDist then
            best=p; bestDist=d3; bestPart=part
        end
    end
    return best, bestPart
end

local function lerpCF(a, b, t)
    return a:Lerp(b, t)
end

------------------------------------------------------------------ color palette
local C = {
    bg     = Color3.fromHex("0e0e1a"),
    panel  = Color3.fromHex("16161e"),
    card   = Color3.fromHex("1c1c32"),
    accent = Color3.fromHex("dc3c5a"),
    text   = Color3.fromHex("dcdcf0"),
    subtle = Color3.fromHex("78789b"),
    white  = Color3.new(1,1,1),
    green  = Color3.fromRGB(80,220,100),
}

------------------------------------------------------------------ GUI scaffold
local SG
do
    local cg_ok, CoreGui = pcall(game.GetService, game, "CoreGui")
    if cg_ok then
        SG = Instance.new("ScreenGui")
        SG.Name = "CheatSG"
        SG.ResetOnSpawn = false
        SG.IgnoreGuiInset = true
        local ok_ = pcall(function() SG.Parent = CoreGui end)
        if not ok_ then SG.Parent = LP:FindFirstChild("PlayerGui") or LP:WaitForChild("PlayerGui", 5) end
    else
        SG = Instance.new("ScreenGui")
        SG.Name = "CheatSG"
        SG.ResetOnSpawn = false
        SG.IgnoreGuiInset = true
        SG.Parent = LP:FindFirstChild("PlayerGui") or LP:WaitForChild("PlayerGui", 5)
    end
end

local function mkFrame(props)
    local f = Instance.new("Frame")
    for k,v in pairs(props) do f[k] = v end
    return f
end
local function mkLabel(props)
    local l = Instance.new("TextLabel")
    l.BackgroundTransparency = 1
    l.Font = Enum.Font.GothamBold
    for k,v in pairs(props) do l[k] = v end
    return l
end
local function mkBtn(props)
    local b = Instance.new("TextButton")
    b.Font = Enum.Font.GothamBold
    for k,v in pairs(props) do b[k] = v end
    return b
end

-- Shadow
local shadow = Instance.new("ImageLabel")
shadow.Name = "Shadow"
shadow.AnchorPoint = Vector2.new(0.5, 0.5)
shadow.BackgroundTransparency = 1
shadow.Image = "rbxassetid://6014261993"
shadow.ImageColor3 = Color3.new(0,0,0)
shadow.ImageTransparency = 0.5
shadow.ScaleType = Enum.ScaleType.Slice
shadow.SliceCenter = Rect.new(49,49,450,450)
shadow.SliceScale = 1
shadow.ZIndex = 0
shadow.Parent = SG

-- Main window
local WIN = mkFrame({
    Name="Win", Size=UDim2.new(0,420,0,500),
    Position=UDim2.new(0.5,-210,0.5,-250),
    BackgroundColor3=C.bg, BorderSizePixel=0, ZIndex=1
})
WIN.Parent = SG
Instance.new("UICorner",WIN).CornerRadius = UDim.new(0,10)

shadow.Size  = UDim2.new(0,460,0,540)
shadow.Position = UDim2.new(0, WIN.AbsolutePosition.X+210, 0, WIN.AbsolutePosition.Y+250)

-- Title bar
local TitleBar = mkFrame({
    Name="TitleBar", Size=UDim2.new(1,0,0,36),
    BackgroundColor3=C.panel, BorderSizePixel=0, ZIndex=2
})
TitleBar.Parent = WIN
Instance.new("UICorner",TitleBar).CornerRadius = UDim.new(0,10)
local TitleFix = mkFrame({Size=UDim2.new(1,0,0,10),Position=UDim2.new(0,0,1,-10),BackgroundColor3=C.panel,BorderSizePixel=0,ZIndex=2})
TitleFix.Parent = TitleBar

local TitleLabel = mkLabel({
    Text="⚡ CheatMenu", Size=UDim2.new(1,-120,1,0),
    Position=UDim2.new(0,12,0,0), TextColor3=C.text, TextXAlignment=Enum.TextXAlignment.Left,
    FontSize=Enum.FontSize.Size14, ZIndex=3, BackgroundTransparency=1
})
TitleLabel.Parent = TitleBar

local StatusLabel = mkLabel({
    Name="Status", Text="● 0 active", Size=UDim2.new(0,80,1,0),
    Position=UDim2.new(1,-196,0,0), TextColor3=C.subtle,
    FontSize=Enum.FontSize.Size12, ZIndex=3, BackgroundTransparency=1,
    TextXAlignment=Enum.TextXAlignment.Left
})
StatusLabel.Parent = TitleBar

local function makeWinBtn(text, xOff)
    local b = mkBtn({
        Text=text, Size=UDim2.new(0,30,0,24),
        Position=UDim2.new(1,xOff,0,6),
        BackgroundColor3=C.card, TextColor3=C.text,
        BorderSizePixel=0, FontSize=Enum.FontSize.Size12, ZIndex=3
    })
    Instance.new("UICorner",b).CornerRadius = UDim.new(0,6)
    b.Parent = TitleBar
    return b
end
local BtnHide  = makeWinBtn("H",    -100)
local BtnMin   = makeWinBtn("—",    -66)
local BtnClose = makeWinBtn("✕",    -32)
BtnClose.TextColor3 = C.accent

-- Show button (always visible)
local ShowBtn = mkBtn({
    Text="⚡ Show", Size=UDim2.new(0,80,0,30),
    Position=UDim2.new(0,8,0,8),
    BackgroundColor3=C.accent, TextColor3=C.white,
    BorderSizePixel=0, Visible=false, ZIndex=100,
    FontSize=Enum.FontSize.Size12
})
ShowBtn.Parent = SG
Instance.new("UICorner",ShowBtn).CornerRadius = UDim.new(0,8)

-- Content frame
local Content = mkFrame({
    Name="Content", Size=UDim2.new(1,0,1,-36),
    Position=UDim2.new(0,0,0,36),
    BackgroundTransparency=1, BorderSizePixel=0, ZIndex=1
})
Content.Parent = WIN

local minimized = false

-- Tab bar
local TabBar = mkFrame({
    Name="TabBar", Size=UDim2.new(1,0,0,32),
    BackgroundColor3=C.panel, BorderSizePixel=0, ZIndex=2
})
TabBar.Parent = Content
local TabList = Instance.new("UIListLayout")
TabList.FillDirection = Enum.FillDirection.Horizontal
TabList.SortOrder = Enum.SortOrder.LayoutOrder
TabList.Parent = TabBar

local tabNames = {"Aimbot","Movement","Visual","Misc"}
local tabBtns  = {}
local tabFrames= {}
local activeTab= "Aimbot"

for i, name in ipairs(tabNames) do
    local b = mkBtn({
        Text=name, Size=UDim2.new(0.25,0,1,0),
        BackgroundColor3=C.panel, TextColor3=C.subtle,
        BorderSizePixel=0, LayoutOrder=i,
        FontSize=Enum.FontSize.Size12, ZIndex=3
    })
    b.Parent = TabBar
    tabBtns[name] = b

    local sf = Instance.new("ScrollingFrame")
    sf.Name = name.."Tab"
    sf.Size = UDim2.new(1,0,1,-32)
    sf.Position = UDim2.new(0,0,0,32)
    sf.BackgroundTransparency = 1
    sf.BorderSizePixel = 0
    sf.ScrollBarThickness = 3
    sf.AutomaticCanvasSize = Enum.AutomaticSize.Y
    sf.CanvasSize = UDim2.new(0,0,0,0)
    sf.Visible = (name == "Aimbot")
    sf.ZIndex = 2
    sf.Parent = Content

    local ul = Instance.new("UIListLayout")
    ul.SortOrder = Enum.SortOrder.LayoutOrder
    ul.Padding = UDim.new(0,4)
    ul.Parent = sf

    local up = Instance.new("UIPadding")
    up.PaddingLeft  = UDim.new(0,8)
    up.PaddingRight = UDim.new(0,8)
    up.PaddingTop   = UDim.new(0,6)
    up.Parent = sf

    tabFrames[name] = sf
end

local function switchTab(name)
    activeTab = name
    for n, sf in pairs(tabFrames) do sf.Visible = (n==name) end
    for n, b  in pairs(tabBtns) do
        b.TextColor3 = (n==name) and C.accent or C.subtle
        b.BackgroundColor3 = (n==name) and C.card or C.panel
    end
end

for n, b in pairs(tabBtns) do
    b.MouseButton1Click:Connect(function() switchTab(n) end)
    b.TouchTap:Connect(function() switchTab(n) end)
end

------------------------------------------------------------------ section separator
local function makeSep(parent, label, order)
    local row = mkFrame({
        Size=UDim2.new(1,-16,0,20), BackgroundTransparency=1,
        LayoutOrder=order or 0
    })
    row.Parent = parent
    local line = mkFrame({Size=UDim2.new(1,0,0,1),Position=UDim2.new(0,0,0.5,0),BackgroundColor3=C.subtle,BorderSizePixel=0})
    line.Parent = row
    local lbl = mkLabel({Text=" "..label.." ",Size=UDim2.new(0,0,1,0),AutomaticSize=Enum.AutomaticSize.X,
        Position=UDim2.new(0.5,0,0,0),AnchorPoint=Vector2.new(0.5,0),
        TextColor3=C.subtle,BackgroundColor3=C.bg,FontSize=Enum.FontSize.Size11})
    lbl.Parent = row
    return row
end

------------------------------------------------------------------ active feature counter
local function updateStatus()
    local n = 0
    for _,v in pairs(flags) do if v then n=n+1 end end
    StatusLabel.Text = "● "..n.." active"
    StatusLabel.TextColor3 = (n>0) and C.green or C.subtle
end

------------------------------------------------------------------ toggle factory
local function makeToggle(parent, label, flagKey, order, onChange)
    local card = mkFrame({
        Size=UDim2.new(1,-16,0,42), BackgroundColor3=C.card,
        BorderSizePixel=0, LayoutOrder=order
    })
    card.Parent = parent
    Instance.new("UICorner",card).CornerRadius = UDim.new(0,8)

    local lbl = mkLabel({
        Text=label, Size=UDim2.new(1,-60,1,0), Position=UDim2.new(0,12,0,0),
        TextColor3=C.text, TextXAlignment=Enum.TextXAlignment.Left,
        FontSize=Enum.FontSize.Size13, BackgroundTransparency=1
    })
    lbl.Parent = card

    -- pill track
    local track = mkFrame({
        Size=UDim2.new(0,44,0,22), Position=UDim2.new(1,-54,0.5,-11),
        BackgroundColor3=C.panel, BorderSizePixel=0
    })
    track.Parent = card
    Instance.new("UICorner",track).CornerRadius = UDim.new(1,0)

    local dot = mkFrame({
        Size=UDim2.new(0,16,0,16), Position=UDim2.new(0,3,0.5,-8),
        BackgroundColor3=C.subtle, BorderSizePixel=0
    })
    dot.Parent = track
    Instance.new("UICorner",dot).CornerRadius = UDim.new(1,0)

    local icon = mkLabel({
        Text="○", Size=UDim2.new(0,20,0,20), Position=UDim2.new(0,-24,0.5,-10),
        TextColor3=C.subtle, BackgroundTransparency=1, FontSize=Enum.FontSize.Size14
    })
    icon.Parent = track

    -- overlay hitbox
    local hit = mkBtn({
        Text="", Size=UDim2.new(1,0,1,0), Position=UDim2.new(0,0,0,0),
        BackgroundTransparency=1, BorderSizePixel=0, ZIndex=5
    })
    hit.Parent = card

    local function refresh()
        local on = flags[flagKey]
        TweenSvc:Create(dot, TweenInfo.new(0.15), {
            Position = on and UDim2.new(1,-19,0.5,-8) or UDim2.new(0,3,0.5,-8),
            BackgroundColor3 = on and C.accent or C.subtle
        }):Play()
        TweenSvc:Create(track, TweenInfo.new(0.15), {
            BackgroundColor3 = on and Color3.fromHex("2a1a22") or C.panel
        }):Play()
        icon.Text  = on and "●" or "○"
        icon.TextColor3 = on and C.accent or C.subtle
    end

    local function toggle()
        flags[flagKey] = not flags[flagKey]
        refresh()
        updateStatus()
        if onChange then onChange(flags[flagKey]) end
    end

    hit.MouseButton1Click:Connect(toggle)
    hit.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.Touch then toggle() end
    end)

    -- hover tint (PC only)
    if not isMobile then
        hit.MouseEnter:Connect(function()
            TweenSvc:Create(card,TweenInfo.new(0.1),{BackgroundColor3=Color3.fromHex("23233e")}):Play()
        end)
        hit.MouseLeave:Connect(function()
            TweenSvc:Create(card,TweenInfo.new(0.1),{BackgroundColor3=C.card}):Play()
        end)
    end

    return card
end

------------------------------------------------------------------ slider factory
local function makeSlider(parent, label, key, min, max, default, order, onChange)
    sliders[key] = default
    local card = mkFrame({
        Size=UDim2.new(1,-16,0,56), BackgroundColor3=C.card,
        BorderSizePixel=0, LayoutOrder=order
    })
    card.Parent = parent
    Instance.new("UICorner",card).CornerRadius = UDim.new(0,8)

    local lbl = mkLabel({
        Text=label..": "..default, Size=UDim2.new(1,-12,0,22),
        Position=UDim2.new(0,12,0,4),
        TextColor3=C.text, TextXAlignment=Enum.TextXAlignment.Left,
        FontSize=Enum.FontSize.Size12, BackgroundTransparency=1
    })
    lbl.Parent = card

    local track = mkFrame({
        Size=UDim2.new(1,-24,0,6), Position=UDim2.new(0,12,0,34),
        BackgroundColor3=C.panel, BorderSizePixel=0
    })
    track.Parent = card
    Instance.new("UICorner",track).CornerRadius = UDim.new(1,0)

    local fill = mkFrame({
        Size=UDim2.new((default-min)/(max-min),0,1,0),
        BackgroundColor3=C.accent, BorderSizePixel=0
    })
    fill.Parent = track
    Instance.new("UICorner",fill).CornerRadius = UDim.new(1,0)

    local thumb = mkFrame({
        Size=UDim2.new(0,14,0,14),
        Position=UDim2.new((default-min)/(max-min),0,0.5,-7),
        BackgroundColor3=C.white, BorderSizePixel=0
    })
    thumb.Parent = track
    Instance.new("UICorner",thumb).CornerRadius = UDim.new(1,0)

    -- wider hitbox
    local hit = mkBtn({
        Text="", Size=UDim2.new(1,0,0,30), Position=UDim2.new(0,0,0,-12),
        BackgroundTransparency=1, BorderSizePixel=0, ZIndex=5
    })
    hit.Parent = track

    local draggingSlider = false

    local function applyX(absX)
        local tAbs = track.AbsolutePosition.X
        local tSize= track.AbsoluteSize.X
        local ratio= math.clamp((absX - tAbs) / tSize, 0, 1)
        local val  = math.floor(min + ratio*(max-min) + 0.5)
        sliders[key] = val
        fill.Size = UDim2.new(ratio,0,1,0)
        thumb.Position = UDim2.new(ratio,0,0.5,-7)
        lbl.Text = label..": "..val
        if onChange then onChange(val) end
    end

    hit.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1
        or inp.UserInputType == Enum.UserInputType.Touch then
            draggingSlider = true
            applyX(inp.Position.X)
        end
    end)

    local uiConn1 = UIS.InputChanged:Connect(function(inp)
        if not draggingSlider then return end
        if inp.UserInputType == Enum.UserInputType.MouseMovement
        or inp.UserInputType == Enum.UserInputType.Touch then
            applyX(inp.Position.X)
        end
    end)
    local uiConn2 = UIS.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1
        or inp.UserInputType == Enum.UserInputType.Touch then
            draggingSlider = false
        end
    end)
    table.insert(connections, uiConn1)
    table.insert(connections, uiConn2)

    return card
end

------------------------------------------------------------------ hit part selector
local function makeHitPartSelector(parent, order)
    local card = mkFrame({
        Size=UDim2.new(1,-16,0,42), BackgroundColor3=C.card,
        BorderSizePixel=0, LayoutOrder=order
    })
    card.Parent = parent
    Instance.new("UICorner",card).CornerRadius = UDim.new(0,8)
    mkLabel({Text="Hit Part", Size=UDim2.new(0,100,1,0), Position=UDim2.new(0,12,0,0),
        TextColor3=C.text, TextXAlignment=Enum.TextXAlignment.Left,
        FontSize=Enum.FontSize.Size13, BackgroundTransparency=1, Parent=card})

    local parts = {"Head","Torso","Random"}
    local idx = 1
    local display = mkBtn({
        Text=parts[idx], Size=UDim2.new(0,100,0,28),
        Position=UDim2.new(1,-112,0.5,-14),
        BackgroundColor3=C.panel, TextColor3=C.text,
        BorderSizePixel=0, FontSize=Enum.FontSize.Size12, ZIndex=3
    })
    display.Parent = card
    Instance.new("UICorner",display).CornerRadius = UDim.new(0,6)

    local function cycle()
        idx = idx % #parts + 1
        sliders.hitPart = parts[idx]
        display.Text = parts[idx]
    end
    display.MouseButton1Click:Connect(cycle)
    display.InputBegan:Connect(function(inp)
        if inp.UserInputType==Enum.UserInputType.Touch then cycle() end
    end)
end

------------------------------------------------------------------ window drag
local dragging = false
local dragOffset = Vector2.new(0,0)

TitleBar.InputBegan:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1
    or inp.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragOffset = Vector2.new(
            inp.Position.X - WIN.AbsolutePosition.X,
            inp.Position.Y - WIN.AbsolutePosition.Y
        )
    end
end)

local uiDragMove = UIS.InputChanged:Connect(function(inp)
    if not dragging then return end
    if inp.UserInputType == Enum.UserInputType.MouseMovement
    or inp.UserInputType == Enum.UserInputType.Touch then
        local vp = Camera.ViewportSize
        local nx = math.clamp(inp.Position.X - dragOffset.X, 0, vp.X - WIN.AbsoluteSize.X)
        local ny = math.clamp(inp.Position.Y - dragOffset.Y, 0, vp.Y - WIN.AbsoluteSize.Y)
        WIN.Position = UDim2.new(0, nx, 0, ny)
        shadow.Position = UDim2.new(0, nx + WIN.AbsoluteSize.X/2, 0, ny + WIN.AbsoluteSize.Y/2)
    end
end)

local uiDragEnd = UIS.InputEnded:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1
    or inp.UserInputType == Enum.UserInputType.Touch then
        dragging = false
    end
end)

table.insert(connections, uiDragMove)
table.insert(connections, uiDragEnd)

-- hide/show/min/close
local hidden = false
BtnHide.MouseButton1Click:Connect(function()
    hidden = true
    WIN.Visible = false
    ShowBtn.Visible = true
end)
BtnHide.InputBegan:Connect(function(inp)
    if inp.UserInputType==Enum.UserInputType.Touch then
        hidden=true; WIN.Visible=false; ShowBtn.Visible=true
    end
end)

ShowBtn.MouseButton1Click:Connect(function()
    hidden=false; WIN.Visible=true; ShowBtn.Visible=false
end)
ShowBtn.InputBegan:Connect(function(inp)
    if inp.UserInputType==Enum.UserInputType.Touch then
        hidden=false; WIN.Visible=true; ShowBtn.Visible=false
    end
end)

BtnMin.MouseButton1Click:Connect(function()
    minimized = not minimized
    Content.Visible = not minimized
    WIN.Size = minimized and UDim2.new(0,420,0,36) or UDim2.new(0,420,0,500)
end)

BtnClose.MouseButton1Click:Connect(function() pcall(_G.CheatCleanup) end)

conn(UIS.InputBegan, function(inp, gpe)
    if gpe then return end
    if inp.KeyCode == Enum.KeyCode.RightShift then
        hidden = not hidden
        WIN.Visible = not hidden
        ShowBtn.Visible = hidden
    end
end)

------------------------------------------------------------------ build tabs
local AB  = tabFrames["Aimbot"]
local MOV = tabFrames["Movement"]
local VIS = tabFrames["Visual"]
local MSC = tabFrames["Misc"]

-- ======= AIMBOT TAB =======
makeSep(AB, "Aim Mode", 1)

makeToggle(AB, "Silent Aim", "silentAim", 2, function(on)
    if on then flags.standardAim = false end
end)
makeToggle(AB, "Standard Aimbot", "standardAim", 3, function(on)
    if on then flags.silentAim = false end
end)

makeSep(AB, "Options", 10)
makeToggle(AB, "Team Check",    "teamCheck",  11)
makeToggle(AB, "Visible Check", "visCheck",   12)
makeToggle(AB, "Prediction",    "prediction", 13)
makeHitPartSelector(AB, 14)

makeSep(AB, "Parameters", 20)
makeSlider(AB, "FOV Radius",  "fov",    50, 300, 150, 21)
makeSlider(AB, "Smoothness",  "smooth",  1,  20,  10, 22)

-- ======= MOVEMENT TAB =======
makeSep(MOV, "Movement", 1)

local function onFlyToggle(on)
    if not hrp then return end
    if on then
        flyBody.vel  = Instance.new("BodyVelocity")
        flyBody.vel.MaxForce = Vector3.new(1e6,1e6,1e6)
        flyBody.vel.Velocity = Vector3.zero
        flyBody.vel.Parent = hrp

        flyBody.gyro = Instance.new("BodyGyro")
        flyBody.gyro.MaxTorque = Vector3.new(1e6,1e6,1e6)
        flyBody.gyro.D = 100
        flyBody.gyro.CFrame = hrp.CFrame
        flyBody.gyro.Parent = hrp

        if isMobile then
            local outer = mkFrame({
                Name="JoyOuter", Size=UDim2.new(0,120,0,120),
                Position=UDim2.new(0,20,1,-160),
                BackgroundColor3=Color3.fromRGB(20,20,30),
                BackgroundTransparency=0.4,
                BorderSizePixel=0, ZIndex=20
            })
            outer.Parent = SG
            Instance.new("UICorner",outer).CornerRadius = UDim.new(1,0)
            local outerStroke = Instance.new("UIStroke", outer)
            outerStroke.Color = C.accent
            outerStroke.Thickness = 2

            local inner = mkFrame({
                Name="JoyInner", Size=UDim2.new(0,50,0,50),
                AnchorPoint=Vector2.new(0.5,0.5),
                Position=UDim2.new(0.5,0,0.5,0),
                BackgroundColor3=C.white,
                BorderSizePixel=0, ZIndex=21
            })
            inner.Parent = outer
            Instance.new("UICorner",inner).CornerRadius = UDim.new(1,0)

            local function mkRSBtn(label, yPos, onDown, onUp)
                local b = mkBtn({
                    Text=label, Size=UDim2.new(0,50,0,50),
                    Position=yPos, BackgroundColor3=C.card,
                    TextColor3=C.text, BorderSizePixel=0, ZIndex=20,
                    FontSize=Enum.FontSize.Size18
                })
                b.Parent = SG
                Instance.new("UICorner",b).CornerRadius = UDim.new(1,0)
                b.InputBegan:Connect(function(inp)
                    if inp.UserInputType==Enum.UserInputType.Touch then onDown() end
                end)
                b.InputEnded:Connect(function(inp)
                    if inp.UserInputType==Enum.UserInputType.Touch then onUp() end
                end)
                return b
            end

            local riseBtn = mkRSBtn("▲",UDim2.new(0,160,1,-160),
                function() riseHeld=true end, function() riseHeld=false end)
            local sinkBtn = mkRSBtn("▼",UDim2.new(0,160,1,-100),
                function() sinkHeld=true end, function() sinkHeld=false end)

            local joyRadius = 35
            outer.InputBegan:Connect(function(inp)
                if inp.UserInputType==Enum.UserInputType.Touch then
                    joystickInput = inp
                end
            end)

            local joyMoveConn = UIS.InputChanged:Connect(function(inp)
                if inp.UserInputType~=Enum.UserInputType.Touch then return end
                if joystickInput == nil then return end
                local center = outer.AbsolutePosition + outer.AbsoluteSize/2
                local delta  = Vector2.new(inp.Position.X - center.X, inp.Position.Y - center.Y)
                local len    = delta.Magnitude
                if len > joyRadius then delta = delta * (joyRadius/len) end
                joystickDelta = delta / joyRadius
                inner.Position = UDim2.new(0.5, delta.X, 0.5, delta.Y)
            end)
            local joyEndConn = UIS.InputEnded:Connect(function(inp)
                if inp.UserInputType==Enum.UserInputType.Touch then
                    joystickInput = nil
                    joystickDelta = Vector2.new(0,0)
                    inner.Position = UDim2.new(0.5,0,0.5,0)
                end
            end)
            table.insert(connections, joyMoveConn)
            table.insert(connections, joyEndConn)

            flyJoystick = {outer=outer, rise=riseBtn, sink=sinkBtn}
        end
    else
        if flyBody.vel  then flyBody.vel:Destroy();  flyBody.vel=nil  end
        if flyBody.gyro then flyBody.gyro:Destroy(); flyBody.gyro=nil end
        riseHeld=false; sinkHeld=false; joystickDelta=Vector2.new(0,0)
        for _, obj in pairs(flyJoystick) do
            if obj and obj.Parent then obj:Destroy() end
        end
        flyJoystick = {}
    end
end

makeToggle(MOV, "Fly",          "fly",       2, onFlyToggle)
makeSlider(MOV, "Fly Speed",    "flySpeed",  10, 300, 80, 3)

makeToggle(MOV, "Speed Hack",   "speedHack", 10)
makeSlider(MOV, "Walk Speed",   "speed",     16, 300, 30, 11)

makeToggle(MOV, "Jump Hack",    "jumpHack",  12)
makeSlider(MOV, "Jump Power",   "jump",      50, 500,100, 13)

makeToggle(MOV, "Noclip",       "noclip",    20)
makeToggle(MOV, "Infinite Jump","infiniteJump",21, function(on)
    if on then
        if infiniteJumpConn then return end
        infiniteJumpConn = UIS.JumpRequest:Connect(function()
            if flags.infiniteJump and humanoid then
                humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
            end
        end)
        table.insert(connections, infiniteJumpConn)
    end
end)

-- ======= VISUAL TAB =======
makeSep(VIS, "ESP", 1)

local function clearESP()
    for p, objs in pairs(espObjects) do
        if objs.billboard and objs.billboard.Parent then
            objs.billboard:Destroy()
        end
    end
    espObjects = {}
end

local function clearChams()
    for p, sb in pairs(chamObjects) do
        if sb and sb.Parent then sb:Destroy() end
    end
    chamObjects = {}
end

local function setupESP(player)
    local c = player.Character
    if not c then return end
    local root = c:FindFirstChild("HumanoidRootPart")
    if not root then return end
    if espObjects[player] then
        if espObjects[player].billboard.Parent then return end
    end

    local bb = Instance.new("BillboardGui")
    bb.Name = "CheatESP"
    bb.AlwaysOnTop = true
    bb.Size = UDim2.new(0,120,0,40)
    bb.StudsOffset = Vector3.new(0,3,0)
    bb.Parent = root

    local nameLbl = mkLabel({
        Text=player.Name, Size=UDim2.new(1,0,0.5,0),
        TextColor3=C.white, FontSize=Enum.FontSize.Size14,
        BackgroundTransparency=1
    })
    nameLbl.Parent = bb

    local distLbl = mkLabel({
        Text="", Size=UDim2.new(1,0,0.5,0), Position=UDim2.new(0,0,0.5,0),
        TextColor3=C.white, FontSize=Enum.FontSize.Size12,
        BackgroundTransparency=1
    })
    distLbl.Parent = bb

    espObjects[player] = {billboard=bb, name=nameLbl, dist=distLbl}
end

local function setupChams(player)
    local c = player.Character
    if not c then return end
    if chamObjects[player] and chamObjects[player].Parent then return end

    local sb = Instance.new("SelectionBox")
    sb.Color3 = Color3.fromRGB(220,60,60)
    sb.SurfaceTransparency = 0.6
    sb.SurfaceColor3 = Color3.fromRGB(220,60,60)
    sb.Adornee = c
    sb.Parent  = SG
    chamObjects[player] = sb
end

makeToggle(VIS, "ESP",        "esp",    2, function(on)
    if not on then clearESP() end
end)
makeToggle(VIS, "Chams",      "chams",  3, function(on)
    if not on then clearChams() end
end)

makeSep(VIS, "World", 10)
makeToggle(VIS, "Fullbright", "fullbright", 11, function(on)
    if on then
        origLightBrightness = Lighting.Brightness
        origClockTime       = Lighting.ClockTime
        Lighting.Brightness = 10
        Lighting.ClockTime  = 14
    else
        if origLightBrightness then Lighting.Brightness = origLightBrightness end
        if origClockTime       then Lighting.ClockTime  = origClockTime       end
    end
end)

-- ======= MISC TAB =======
makeSep(MSC, "Utility", 1)
makeToggle(MSC, "Auto Collect",  "autoCollect",  2)
makeToggle(MSC, "Spinbot",       "spinbot",       3)

makeSep(MSC, "Combat", 10)
makeToggle(MSC, "Kill Aura",     "killAura",     11)
makeSlider(MSC, "Aura Radius",   "auraRadius",   10, 100, 20, 12)

makeSep(MSC, "Misc", 20)
makeToggle(MSC, "Anti-AFK",      "antiAfk",      21, function(on)
    if on then
        if antiAfkConn then return end
        if LP and VU then
            antiAfkConn = LP.Idled:Connect(function()
                if flags.antiAfk then
                    pcall(function() VU:ClickButton2(Vector2.new(), workspace.CurrentCamera) end)
                end
            end)
            table.insert(connections, antiAfkConn)
        end
    end
end)

-- FOV drawing circle
local function updateFOVCircle()
    if not hasDrawing then return end
    if drawCircle then
        pcall(function()
            drawCircle.Visible = flags.silentAim or flags.standardAim
            drawCircle.Radius  = sliders.fov
            local vp = Camera.ViewportSize
            drawCircle.Position = Vector2.new(vp.X/2, vp.Y/2)
        end)
    end
end

if hasDrawing then
    pcall(function()
        drawCircle = Drawing.new("Circle")
        drawCircle.Thickness = 1
        drawCircle.Color     = Color3.fromRGB(220,60,90)
        drawCircle.Filled    = false
        drawCircle.Visible   = false
        local vp = Camera.ViewportSize
        drawCircle.Position  = Vector2.new(vp.X/2, vp.Y/2)
        drawCircle.Radius    = sliders.fov
    end)
end

------------------------------------------------------------------ per-frame logic
local collectQueue = {}
local collectIdx   = 1

local heartbeat = RS.Heartbeat:Connect(function(dt)
    if not character then return end

    -- silentTarget update
    if flags.silentAim or flags.standardAim then
        local _, part = nearestEnemy()
        silentTarget = part
    else
        silentTarget = nil
    end

    updateFOVCircle()

    -- standard aimbot lerp
    if flags.standardAim and silentTarget and humanoid and humanoid.Health > 0 then
        local targetCF = CFrame.new(Camera.CFrame.Position, silentTarget.Position)
        local smooth   = math.clamp(sliders.smooth, 1, 20) * 10
        Camera.CFrame  = lerpCF(Camera.CFrame, targetCF, dt * smooth)
    end

    -- fly
    if flags.fly and flyBody.vel and flyBody.gyro then
        local cf   = Camera.CFrame
        local look = cf.LookVector
        local right= cf.RightVector
        local spd  = sliders.flySpeed
        local vel  = Vector3.zero

        if isMobile then
            local fwd  = Vector3.new(look.X, 0, look.Z).Unit
            local rgt  = Vector3.new(right.X, 0, right.Z).Unit
            local jd   = joystickDelta
            vel = (fwd * -jd.Y + rgt * jd.X) * spd
            if riseHeld then vel = vel + Vector3.new(0, spd*0.5, 0) end
            if sinkHeld then vel = vel - Vector3.new(0, spd*0.5, 0) end
        else
            local fwd  = Vector3.new(look.X, 0, look.Z).Unit
            local rgt  = Vector3.new(right.X, 0, right.Z).Unit
            if UIS:IsKeyDown(Enum.KeyCode.W) then vel = vel + fwd  * spd end
            if UIS:IsKeyDown(Enum.KeyCode.S) then vel = vel - fwd  * spd end
            if UIS:IsKeyDown(Enum.KeyCode.A) then vel = vel - rgt  * spd end
            if UIS:IsKeyDown(Enum.KeyCode.D) then vel = vel + rgt  * spd end
            if UIS:IsKeyDown(Enum.KeyCode.Space)     then vel = vel + Vector3.new(0, spd, 0) end
            if UIS:IsKeyDown(Enum.KeyCode.LeftShift) then vel = vel - Vector3.new(0, spd, 0) end
        end

        flyBody.vel.Velocity = vel
        flyBody.gyro.CFrame  = cf
    end

    -- speed hack
    if flags.speedHack and humanoid then
        humanoid.WalkSpeed = sliders.speed
    end

    -- jump hack
    if flags.jumpHack and humanoid then
        humanoid.JumpPower = sliders.jump
    end

    -- noclip
    if flags.noclip and character then
        for _, part in ipairs(character:GetDescendants()) do
            if part:IsA("BasePart") then
                part.CanCollide = false
            end
        end
    end

    -- ESP update
    if flags.esp then
        for _, p in ipairs(Players:GetPlayers()) do
            if p == LP then continue end
            local c = p.Character
            if c and c:FindFirstChild("HumanoidRootPart") then
                if not espObjects[p] or not espObjects[p].billboard.Parent then
                    setupESP(p)
                end
                local obj = espObjects[p]
                if obj then
                    local dist = math.floor((Camera.CFrame.Position - c.HumanoidRootPart.Position).Magnitude)
                    obj.dist.Text = dist.." studs"
                    obj.dist.TextColor3 = (dist < 30) and Color3.fromRGB(255,60,60) or C.white
                end
            end
        end
    end

    -- Chams update
    if flags.chams then
        for _, p in ipairs(Players:GetPlayers()) do
            if p == LP then continue end
            if p.Character then
                if not chamObjects[p] or not chamObjects[p].Parent then
                    setupChams(p)
                end
            end
        end
    end

    -- Auto Collect
    if flags.autoCollect and hrp then
        if #collectQueue == 0 then
            collectQueue = {}
            for _, obj in ipairs(workspace:GetDescendants()) do
                if obj:IsA("BasePart") then
                    local n = obj.Name:lower()
                    if n:find("coin") or n:find("gem") or n:find("drop")
                    or n:find("item") or n:find("crystal") or n:find("cash") then
                        collectQueue[#collectQueue+1] = obj
                    end
                end
            end
            collectIdx = 1
        end
        if collectIdx <= #collectQueue then
            local part = collectQueue[collectIdx]
            if part and part.Parent then
                hrp.CFrame = CFrame.new(part.Position)
            end
            collectIdx = collectIdx + 1
        end
    end

    -- Spinbot
    if flags.spinbot and hrp then
        hrp.CFrame = hrp.CFrame * CFrame.Angles(0, math.rad(6), 0)
    end

    -- Kill Aura
    if flags.killAura and hrp then
        for _, p in ipairs(getEnemies()) do
            local c = p.Character
            if c then
                local root = c:FindFirstChild("HumanoidRootPart")
                local h    = c:FindFirstChildOfClass("Humanoid")
                if root and h then
                    local dist = (hrp.Position - root.Position).Magnitude
                    if dist <= sliders.auraRadius then
                        pcall(function() h:TakeDamage(math.huge) end)
                    end
                end
            end
        end
    end
end)

table.insert(connections, heartbeat)

------------------------------------------------------------------ silent aim RenderStepped / Stepped
local renderConn = RS.RenderStepped:Connect(function()
    if not flags.silentAim or not silentTarget then return end
    realCF = Camera.CFrame
    pcall(function()
        Camera.CFrame = CFrame.new(Camera.CFrame.Position, silentTarget.Position)
    end)
end)

local steppedConn = RS.Stepped:Connect(function()
    if not flags.silentAim or not realCF then return end
    pcall(function()
        Camera.CFrame = realCF
    end)
    realCF = nil
end)

table.insert(connections, renderConn)
table.insert(connections, steppedConn)

------------------------------------------------------------------ character refresh
refreshChar()
local charConn = conn(LP.CharacterAdded, function(c)
    task.wait(0.1)
    refreshChar()
    if flags.fly then
        onFlyToggle(false)
        task.wait(0.05)
        onFlyToggle(true)
    end
    if flags.chams then clearChams() end
    if flags.esp   then clearESP()   end
end)

conn(Players.PlayerRemoving, function(p)
    if espObjects[p] then
        if espObjects[p].billboard and espObjects[p].billboard.Parent then
            espObjects[p].billboard:Destroy()
        end
        espObjects[p] = nil
    end
    if chamObjects[p] then
        if chamObjects[p].Parent then chamObjects[p]:Destroy() end
        chamObjects[p] = nil
    end
end)

for _, p in ipairs(Players:GetPlayers()) do
    if p ~= LP then
        conn(p.CharacterRemoving, function()
            if espObjects[p] then
                if espObjects[p].billboard and espObjects[p].billboard.Parent then
                    espObjects[p].billboard:Destroy()
                end
                espObjects[p] = nil
            end
            if chamObjects[p] then
                if chamObjects[p].Parent then chamObjects[p]:Destroy() end
                chamObjects[p] = nil
            end
        end)
    end
end

------------------------------------------------------------------ cleanup
_G.CheatCleanup = function()
    for _, c in ipairs(connections) do
        pcall(function() c:Disconnect() end)
    end
    connections = {}

    if flyBody.vel  then pcall(function() flyBody.vel:Destroy()  end); flyBody.vel=nil  end
    if flyBody.gyro then pcall(function() flyBody.gyro:Destroy() end); flyBody.gyro=nil end
    for _, obj in pairs(flyJoystick) do
        pcall(function() if obj.Parent then obj:Destroy() end end)
    end
    flyJoystick = {}

    clearESP()
    clearChams()

    if origLightBrightness then pcall(function() Lighting.Brightness = origLightBrightness end) end
    if origClockTime       then pcall(function() Lighting.ClockTime  = origClockTime       end) end

    if drawCircle then pcall(function() drawCircle:Remove() end) end
    if realCF     then pcall(function() Camera.CFrame = realCF end) end

    pcall(function() SG:Destroy() end)

    _G.CheatLoaded = false
end

switchTab("Aimbot")
updateStatus()
