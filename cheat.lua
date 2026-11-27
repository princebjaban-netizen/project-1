-- cs2cheat.lua | Mobile + PC | Executor compatible
-- Re-execution guard
if _G.CheatLoaded then
    pcall(_G.CheatCleanup)
end
_G.CheatLoaded = true

-- ─────────────────────────── Services ────────────────────────────
local Players        = game:GetService("Players")
local RunService     = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService   = game:GetService("TweenService")
local Lighting       = game:GetService("Lighting")

local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

-- ─────────────────────────── State ───────────────────────────────
local connections = {}
local character, humanoid, hrp

local flags = {
    aimbot       = false,
    teamCheck    = true,
    visibleCheck = false,
    prediction   = false,
    fly          = false,
    speed        = false,
    jump         = false,
    noclip       = false,
    infiniteJump = false,
    esp          = false,
    chams        = false,
    fullbright   = false,
    autoCollect  = false,
    spinbot      = false,
    killAura     = false,
    antiAfk      = false,
}

local sliders = {
    smoothness  = 5,
    fovRadius   = 150,
    walkSpeed   = 16,
    jumpPower   = 50,
    killRadius  = 20,
}

local origLighting = { Brightness = Lighting.Brightness, ClockTime = Lighting.ClockTime }

-- Drawing FOV circle
local fovCircle = nil
if type(Drawing) == "table" or typeof(Drawing) == "table" then
    pcall(function()
        fovCircle = Drawing.new("Circle")
        fovCircle.Visible   = false
        fovCircle.Radius    = sliders.fovRadius
        fovCircle.Color     = Color3.fromRGB(255, 255, 255)
        fovCircle.Thickness = 1.5
        fovCircle.Filled    = false
        fovCircle.Position  = Vector2.new(Camera.ViewportSize.X/2, Camera.ViewportSize.Y/2)
    end)
end

-- ─────────────────────────── Character ref ───────────────────────
local function refreshCharacter(char)
    character = char
    pcall(function()
        humanoid = char:WaitForChild("Humanoid", 5)
        hrp      = char:WaitForChild("HumanoidRootPart", 5)
    end)
    -- Reapply persistent states
    if flags.speed   then pcall(function() humanoid.WalkSpeed = sliders.walkSpeed end) end
    if flags.jump    then pcall(function() humanoid.JumpPower  = sliders.jumpPower  end) end
end

refreshCharacter(LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait())
local charConn = LocalPlayer.CharacterAdded:Connect(refreshCharacter)
table.insert(connections, charConn)

-- ─────────────────────────── GUI Build ───────────────────────────
local screenGui
pcall(function()
    screenGui = Instance.new("ScreenGui")
    screenGui.Name           = "CheatGui"
    screenGui.ResetOnSpawn   = false
    screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    local ok = pcall(function() screenGui.Parent = game:GetService("CoreGui") end)
    if not ok then screenGui.Parent = LocalPlayer:WaitForChild("PlayerGui") end
end)

local DARK    = Color3.fromRGB(26,  26,  46)
local DARKER  = Color3.fromRGB(15,  15,  30)
local ACCENT  = Color3.fromRGB(233, 69,  96)
local TEXT    = Color3.fromRGB(220, 220, 240)
local SUBTEXT = Color3.fromRGB(140, 140, 170)
local TRACK   = Color3.fromRGB(40,  40,  65)
local THUMB   = Color3.fromRGB(233, 69,  96)

-- Main window
local mainFrame = Instance.new("Frame")
mainFrame.Name              = "Main"
mainFrame.Size              = UDim2.new(0, 340, 0, 480)
mainFrame.Position          = UDim2.new(0.5, -170, 0.5, -240)
mainFrame.BackgroundColor3  = DARK
mainFrame.BorderSizePixel   = 0
mainFrame.ClipsDescendants  = true
mainFrame.Parent            = screenGui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 8)
corner.Parent = mainFrame

-- Drop shadow (fake via inner stroke)
local stroke = Instance.new("UIStroke")
stroke.Color     = ACCENT
stroke.Thickness = 1
stroke.Transparency = 0.6
stroke.Parent = mainFrame

-- Title bar
local titleBar = Instance.new("Frame")
titleBar.Name             = "TitleBar"
titleBar.Size             = UDim2.new(1, 0, 0, 36)
titleBar.BackgroundColor3 = DARKER
titleBar.BorderSizePixel  = 0
titleBar.Parent           = mainFrame

local titleCorner = Instance.new("UICorner")
titleCorner.CornerRadius = UDim.new(0, 8)
titleCorner.Parent = titleBar

-- fix bottom corners of title bar
local titlePatch = Instance.new("Frame")
titlePatch.Size             = UDim2.new(1, 0, 0, 8)
titlePatch.Position         = UDim2.new(0, 0, 1, -8)
titlePatch.BackgroundColor3 = DARKER
titlePatch.BorderSizePixel  = 0
titlePatch.Parent           = titleBar

local titleLabel = Instance.new("TextLabel")
titleLabel.Text              = "⚡ CheatMenu"
titleLabel.Size              = UDim2.new(1, -80, 1, 0)
titleLabel.Position          = UDim2.new(0, 10, 0, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.TextColor3        = ACCENT
titleLabel.Font              = Enum.Font.GothamBold
titleLabel.TextSize          = 15
titleLabel.TextXAlignment    = Enum.TextXAlignment.Left
titleLabel.Parent            = titleBar

-- Minimize button
local minimized = false
local contentFrame -- defined later
local minBtn = Instance.new("TextButton")
minBtn.Text              = "—"
minBtn.Size              = UDim2.new(0, 28, 0, 22)
minBtn.Position          = UDim2.new(1, -62, 0.5, -11)
minBtn.BackgroundColor3  = TRACK
minBtn.TextColor3        = TEXT
minBtn.Font              = Enum.Font.GothamBold
minBtn.TextSize          = 14
minBtn.BorderSizePixel   = 0
minBtn.Parent            = titleBar
Instance.new("UICorner", minBtn).CornerRadius = UDim.new(0, 4)

-- Close button
local closeBtn = Instance.new("TextButton")
closeBtn.Text             = "✕"
closeBtn.Size             = UDim2.new(0, 28, 0, 22)
closeBtn.Position         = UDim2.new(1, -32, 0.5, -11)
closeBtn.BackgroundColor3 = ACCENT
closeBtn.TextColor3       = Color3.new(1,1,1)
closeBtn.Font             = Enum.Font.GothamBold
closeBtn.TextSize         = 14
closeBtn.BorderSizePixel  = 0
closeBtn.Parent           = titleBar
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 4)

-- Tab bar
local tabBar = Instance.new("Frame")
tabBar.Name             = "TabBar"
tabBar.Size             = UDim2.new(1, 0, 0, 34)
tabBar.Position         = UDim2.new(0, 0, 0, 36)
tabBar.BackgroundColor3 = DARKER
tabBar.BorderSizePixel  = 0
tabBar.Parent           = mainFrame

local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.SortOrder     = Enum.SortOrder.LayoutOrder
tabLayout.Parent        = tabBar

-- Content area
contentFrame = Instance.new("Frame")
contentFrame.Name             = "Content"
contentFrame.Size             = UDim2.new(1, 0, 1, -70)
contentFrame.Position         = UDim2.new(0, 0, 0, 70)
contentFrame.BackgroundTransparency = 1
contentFrame.ClipsDescendants = true
contentFrame.Parent           = mainFrame

-- ─────────────────────────── Dragging ────────────────────────────
local dragging, dragStart, startPos = false, nil, nil

local function onDragBegan(inputPos)
    dragging  = true
    dragStart = inputPos
    startPos  = mainFrame.Position
end
local function onDragMoved(inputPos)
    if not dragging then return end
    local delta = inputPos - dragStart
    mainFrame.Position = UDim2.new(
        startPos.X.Scale, startPos.X.Offset + delta.X,
        startPos.Y.Scale, startPos.Y.Offset + delta.Y
    )
end
local function onDragEnded() dragging = false end

titleBar.InputBegan:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1 or
       inp.UserInputType == Enum.UserInputType.Touch then
        onDragBegan(Vector2.new(inp.Position.X, inp.Position.Y))
    end
end)
titleBar.InputEnded:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1 or
       inp.UserInputType == Enum.UserInputType.Touch then
        onDragEnded()
    end
end)
local uiMoveConn = UserInputService.InputChanged:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseMovement or
       inp.UserInputType == Enum.UserInputType.Touch then
        onDragMoved(Vector2.new(inp.Position.X, inp.Position.Y))
    end
end)
table.insert(connections, uiMoveConn)

-- ─────────────────────────── Tab system ──────────────────────────
local tabs = {}
local activeTab = nil

local TAB_NAMES = {"Aimbot", "Movement", "Visual", "Misc"}

local function switchTab(name)
    for n, t in pairs(tabs) do
        t.scroll.Visible = (n == name)
        t.btn.BackgroundColor3 = (n == name) and ACCENT or TRACK
        t.btn.TextColor3       = (n == name) and Color3.new(1,1,1) or SUBTEXT
    end
    activeTab = name
end

for i, name in ipairs(TAB_NAMES) do
    local btn = Instance.new("TextButton")
    btn.Text             = name
    btn.Size             = UDim2.new(0.25, 0, 1, 0)
    btn.BackgroundColor3 = TRACK
    btn.TextColor3       = SUBTEXT
    btn.Font             = Enum.Font.GothamBold
    btn.TextSize         = 12
    btn.BorderSizePixel  = 0
    btn.LayoutOrder      = i
    btn.Parent           = tabBar

    local scroll = Instance.new("ScrollingFrame")
    scroll.Name                   = name
    scroll.Size                   = UDim2.new(1, 0, 1, 0)
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel        = 0
    scroll.ScrollBarThickness     = 3
    scroll.ScrollBarImageColor3   = ACCENT
    scroll.CanvasSize             = UDim2.new(0, 0, 0, 0)
    scroll.AutomaticCanvasSize    = Enum.AutomaticSize.Y
    scroll.Visible                = false
    scroll.Parent                 = contentFrame

    local layout = Instance.new("UIListLayout")
    layout.SortOrder   = Enum.SortOrder.LayoutOrder
    layout.Padding     = UDim.new(0, 6)
    layout.Parent      = scroll

    local pad = Instance.new("UIPadding")
    pad.PaddingTop    = UDim.new(0, 8)
    pad.PaddingLeft   = UDim.new(0, 8)
    pad.PaddingRight  = UDim.new(0, 8)
    pad.PaddingBottom = UDim.new(0, 8)
    pad.Parent        = scroll

    tabs[name] = { btn = btn, scroll = scroll }

    btn.MouseButton1Click:Connect(function() switchTab(name) end)
    btn.TouchTap:Connect(function() switchTab(name) end)
end

switchTab("Aimbot")

-- Minimize / close
minBtn.MouseButton1Click:Connect(function()
    minimized = not minimized
    contentFrame.Visible = not minimized
    tabBar.Visible       = not minimized
    mainFrame.Size = minimized and UDim2.new(0,340,0,36) or UDim2.new(0,340,0,480)
    minBtn.Text = minimized and "□" or "—"
end)
closeBtn.MouseButton1Click:Connect(function() pcall(_G.CheatCleanup) end)

-- ─────────────────────────── UI helpers ──────────────────────────
local function makeToggle(parent, label, flagKey, order, onToggle)
    local btn = Instance.new("TextButton")
    btn.Size             = UDim2.new(1, -16, 0, 38)
    btn.BackgroundColor3 = DARK
    btn.BorderSizePixel  = 0
    btn.LayoutOrder      = order
    btn.Parent           = parent
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

    local lbl = Instance.new("TextLabel")
    lbl.Size              = UDim2.new(0.7, 0, 1, 0)
    lbl.Position          = UDim2.new(0, 10, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.TextColor3        = TEXT
    lbl.Font              = Enum.Font.Gotham
    lbl.TextSize          = 13
    lbl.TextXAlignment    = Enum.TextXAlignment.Left
    lbl.Text              = label
    lbl.Parent            = btn

    local pill = Instance.new("Frame")
    pill.Size            = UDim2.new(0, 44, 0, 22)
    pill.Position        = UDim2.new(1, -54, 0.5, -11)
    pill.BackgroundColor3= TRACK
    pill.BorderSizePixel = 0
    pill.Parent          = btn
    Instance.new("UICorner", pill).CornerRadius = UDim.new(1, 0)

    local dot = Instance.new("Frame")
    dot.Size            = UDim2.new(0, 16, 0, 16)
    dot.Position        = UDim2.new(0, 3, 0.5, -8)
    dot.BackgroundColor3= SUBTEXT
    dot.BorderSizePixel = 0
    dot.Parent          = pill
    Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

    local function refresh()
        local on = flags[flagKey]
        TweenService:Create(pill, TweenInfo.new(0.15), {
            BackgroundColor3 = on and ACCENT or TRACK
        }):Play()
        TweenService:Create(dot, TweenInfo.new(0.15), {
            Position = on and UDim2.new(0, 25, 0.5, -8) or UDim2.new(0, 3, 0.5, -8),
            BackgroundColor3 = on and Color3.new(1,1,1) or SUBTEXT
        }):Play()
    end

    local function toggle()
        flags[flagKey] = not flags[flagKey]
        refresh()
        if onToggle then pcall(onToggle, flags[flagKey]) end
    end

    btn.MouseButton1Click:Connect(toggle)
    btn.TouchTap:Connect(toggle)
    return btn
end

local function makeSlider(parent, label, key, min, max, default, order, onChange)
    sliders[key] = default
    local container = Instance.new("Frame")
    container.Size             = UDim2.new(1, -16, 0, 52)
    container.BackgroundColor3 = DARK
    container.BorderSizePixel  = 0
    container.LayoutOrder      = order
    container.Parent           = parent
    Instance.new("UICorner", container).CornerRadius = UDim.new(0, 6)

    local topLabel = Instance.new("TextLabel")
    topLabel.Size              = UDim2.new(0.65, 0, 0, 20)
    topLabel.Position          = UDim2.new(0, 10, 0, 6)
    topLabel.BackgroundTransparency = 1
    topLabel.TextColor3        = TEXT
    topLabel.Font              = Enum.Font.Gotham
    topLabel.TextSize          = 12
    topLabel.TextXAlignment    = Enum.TextXAlignment.Left
    topLabel.Text              = label
    topLabel.Parent            = container

    local valLabel = Instance.new("TextLabel")
    valLabel.Size              = UDim2.new(0.3, -10, 0, 20)
    valLabel.Position          = UDim2.new(0.7, 0, 0, 6)
    valLabel.BackgroundTransparency = 1
    valLabel.TextColor3        = ACCENT
    valLabel.Font              = Enum.Font.GothamBold
    valLabel.TextSize          = 12
    valLabel.TextXAlignment    = Enum.TextXAlignment.Right
    valLabel.Text              = tostring(default)
    valLabel.Parent            = container

    local track = Instance.new("Frame")
    track.Size             = UDim2.new(1, -20, 0, 6)
    track.Position         = UDim2.new(0, 10, 0, 34)
    track.BackgroundColor3 = TRACK
    track.BorderSizePixel  = 0
    track.Parent           = container
    Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

    local fill = Instance.new("Frame")
    fill.Size             = UDim2.new((default-min)/(max-min), 0, 1, 0)
    fill.BackgroundColor3 = ACCENT
    fill.BorderSizePixel  = 0
    fill.Parent           = track
    Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

    local thumb = Instance.new("TextButton")
    thumb.Size             = UDim2.new(0, 16, 0, 16)
    thumb.Position         = UDim2.new((default-min)/(max-min), -8, 0.5, -8)
    thumb.BackgroundColor3 = THUMB
    thumb.Text             = ""
    thumb.BorderSizePixel  = 0
    thumb.ZIndex           = 5
    thumb.Parent           = track
    Instance.new("UICorner", thumb).CornerRadius = UDim.new(1, 0)

    local draggingSlider = false

    local function applyX(absX)
        local trackAbs = track.AbsolutePosition.X
        local trackW   = track.AbsoluteSize.X
        local t = math.clamp((absX - trackAbs) / trackW, 0, 1)
        local val = math.floor(min + t * (max - min) + 0.5)
        sliders[key] = val
        valLabel.Text = tostring(val)
        fill.Size = UDim2.new(t, 0, 1, 0)
        thumb.Position = UDim2.new(t, -8, 0.5, -8)
        if onChange then pcall(onChange, val) end
    end

    thumb.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or
           inp.UserInputType == Enum.UserInputType.Touch then
            draggingSlider = true
        end
    end)
    thumb.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or
           inp.UserInputType == Enum.UserInputType.Touch then
            draggingSlider = false
        end
    end)
    track.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or
           inp.UserInputType == Enum.UserInputType.Touch then
            draggingSlider = true
            applyX(inp.Position.X)
        end
    end)
    track.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or
           inp.UserInputType == Enum.UserInputType.Touch then
            draggingSlider = false
        end
    end)

    local sliderMoveConn = UserInputService.InputChanged:Connect(function(inp)
        if not draggingSlider then return end
        if inp.UserInputType == Enum.UserInputType.MouseMovement or
           inp.UserInputType == Enum.UserInputType.Touch then
            applyX(inp.Position.X)
        end
    end)
    table.insert(connections, sliderMoveConn)

    return container
end

local function makeSeparator(parent, text, order)
    local f = Instance.new("Frame")
    f.Size             = UDim2.new(1, -16, 0, 20)
    f.BackgroundTransparency = 1
    f.LayoutOrder      = order
    f.Parent           = parent
    local lbl = Instance.new("TextLabel")
    lbl.Size           = UDim2.new(1, 0, 1, 0)
    lbl.BackgroundTransparency = 1
    lbl.TextColor3     = ACCENT
    lbl.Font           = Enum.Font.GothamBold
    lbl.TextSize       = 11
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Text           = "  ▸ " .. text
    lbl.Parent         = f
end

-- ─────────────────────────── Aimbot Tab ──────────────────────────
local aS = tabs["Aimbot"].scroll
makeSeparator(aS, "AIMBOT", 1)
makeToggle(aS, "Aimbot", "aimbot", 2, function(on)
    if fovCircle then pcall(function() fovCircle.Visible = on end) end
end)
makeToggle(aS, "Team Check",    "teamCheck",    3)
makeToggle(aS, "Visible Check", "visibleCheck", 4)
makeToggle(aS, "Prediction",    "prediction",   5)
makeSlider(aS, "Smoothness",    "smoothness",  1, 20, 5,   6)
makeSlider(aS, "FOV Radius",    "fovRadius",   50,300,150, 7, function(v)
    if fovCircle then pcall(function() fovCircle.Radius = v end) end
end)

-- ─────────────────────────── Movement Tab ────────────────────────
local mS = tabs["Movement"].scroll
makeSeparator(mS, "MOVEMENT", 1)

-- Fly D-pad (mobile)
local dpadFrame = nil
local flyKeys = { forward=false, back=false, left=false, right=false, up=false, down=false }

local function removeDpad()
    if dpadFrame then dpadFrame:Destroy() dpadFrame = nil end
end
local function createDpad()
    removeDpad()
    dpadFrame = Instance.new("Frame")
    dpadFrame.Size             = UDim2.new(0, 160, 0, 160)
    dpadFrame.Position         = UDim2.new(0, 10, 1, -175)
    dpadFrame.BackgroundTransparency = 1
    dpadFrame.Parent           = screenGui

    local function dBtn(label, x, y, w, h, downFn, upFn)
        local b = Instance.new("TextButton")
        b.Text             = label
        b.Size             = UDim2.new(0, w, 0, h)
        b.Position         = UDim2.new(0, x, 0, y)
        b.BackgroundColor3 = Color3.fromRGB(40,40,65)
        b.TextColor3       = TEXT
        b.Font             = Enum.Font.GothamBold
        b.TextSize         = 14
        b.BorderSizePixel  = 0
        b.Parent           = dpadFrame
        Instance.new("UICorner", b).CornerRadius = UDim.new(0,6)
        b.InputBegan:Connect(function(i)
            if i.UserInputType==Enum.UserInputType.Touch or
               i.UserInputType==Enum.UserInputType.MouseButton1 then downFn() end
        end)
        b.InputEnded:Connect(function(i)
            if i.UserInputType==Enum.UserInputType.Touch or
               i.UserInputType==Enum.UserInputType.MouseButton1 then upFn() end
        end)
    end

    dBtn("▲",55,0,50,50,  function() flyKeys.forward=true end, function() flyKeys.forward=false end)
    dBtn("▼",55,110,50,50,function() flyKeys.back=true end,    function() flyKeys.back=false end)
    dBtn("◄",0,55,50,50,  function() flyKeys.left=true end,    function() flyKeys.left=false end)
    dBtn("►",110,55,50,50,function() flyKeys.right=true end,   function() flyKeys.right=false end)
    dBtn("↑",55,55,50,50, function() flyKeys.up=true end,      function() flyKeys.up=false end)
end

local bodyVel, bodyGyro

local function enableFly()
    if not hrp then return end
    pcall(function()
        bodyVel = Instance.new("BodyVelocity")
        bodyVel.MaxForce = Vector3.new(1e5,1e5,1e5)
        bodyVel.Velocity = Vector3.zero
        bodyVel.Parent   = hrp

        bodyGyro = Instance.new("BodyGyro")
        bodyGyro.MaxTorque = Vector3.new(1e5,1e5,1e5)
        bodyGyro.D         = 100
        bodyGyro.CFrame    = hrp.CFrame
        bodyGyro.Parent    = hrp
    end)
    if UserInputService.TouchEnabled then createDpad() end
end

local function disableFly()
    pcall(function()
        if bodyVel then bodyVel:Destroy() bodyVel = nil end
        if bodyGyro then bodyGyro:Destroy() bodyGyro = nil end
        if hrp then hrp.AssemblyLinearVelocity = Vector3.zero end
    end)
    removeDpad()
    for k in pairs(flyKeys) do flyKeys[k] = false end
end

makeToggle(mS, "Fly",          "fly",          2, function(on) if on then enableFly() else disableFly() end end)
makeToggle(mS, "Speed Hack",   "speed",        3, function(on) pcall(function() humanoid.WalkSpeed = on and sliders.walkSpeed or 16 end) end)
makeSlider(mS, "Walk Speed",   "walkSpeed",    16,300,16, 4, function(v) if flags.speed then pcall(function() humanoid.WalkSpeed = v end) end end)
makeToggle(mS, "Jump Hack",    "jump",         5, function(on) pcall(function() humanoid.JumpPower = on and sliders.jumpPower or 50 end) end)
makeSlider(mS, "Jump Power",   "jumpPower",    50,500,50, 6, function(v) if flags.jump then pcall(function() humanoid.JumpPower = v end) end end)
makeToggle(mS, "Noclip",       "noclip",       7)
makeToggle(mS, "Infinite Jump","infiniteJump", 8, function(on)
    if on then
        local c = UserInputService.JumpRequest:Connect(function()
            pcall(function() humanoid:ChangeState(Enum.HumanoidStateType.Jumping) end)
        end)
        table.insert(connections, c)
    end
end)

-- ─────────────────────────── Visual Tab ──────────────────────────
local vS = tabs["Visual"].scroll
makeSeparator(vS, "VISUALS", 1)

local espBillboards = {}
local chamBoxes     = {}

local function clearESP()
    for _, v in pairs(espBillboards) do pcall(function() v:Destroy() end) end
    espBillboards = {}
end
local function clearChams()
    for _, v in pairs(chamBoxes) do pcall(function() v:Destroy() end) end
    chamBoxes = {}
end

makeToggle(vS, "ESP",        "esp",        2, function(on) if not on then clearESP() end end)
makeToggle(vS, "Chams",      "chams",      3, function(on) if not on then clearChams() end end)
makeToggle(vS, "Fullbright", "fullbright", 4, function(on)
    pcall(function()
        if on then
            Lighting.Brightness = 10
            Lighting.ClockTime  = 14
        else
            Lighting.Brightness = origLighting.Brightness
            Lighting.ClockTime  = origLighting.ClockTime
        end
    end)
end)

-- ─────────────────────────── Misc Tab ────────────────────────────
local xS = tabs["Misc"].scroll
makeSeparator(xS, "MISC", 1)

local collectNames = { coin=true, gem=true, drop=true, item=true, crystal=true, cash=true }

makeToggle(xS, "Auto Collect", "autoCollect", 2)
makeToggle(xS, "Spinbot",      "spinbot",     3)
makeToggle(xS, "Kill Aura",    "killAura",    4)
makeSlider(xS, "Kill Radius",  "killRadius",  10,100,20, 5)
makeToggle(xS, "Anti-AFK",     "antiAfk",     6, function(on)
    if on then
        local c = Players.LocalPlayer.Idled:Connect(function()
            pcall(function()
                local v = Instance.new("VirtualUser")
                v.Parent = game
                v:CaptureController()
                v:ClickButton2(Vector2.zero)
                v:Destroy()
            end)
        end)
        table.insert(connections, c)
    end
end)

-- ─────────────────────────── Main Heartbeat ──────────────────────
local function getEnemies()
    local list = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer then
            local char = p.Character
            if char then
                local h = char:FindFirstChild("Humanoid")
                if h and h.Health > 0 then
                    local lp_team = LocalPlayer.Team
                    if flags.teamCheck and lp_team and p.Team == lp_team then
                        -- skip teammate
                    else
                        table.insert(list, { player=p, char=char, humanoid=h })
                    end
                end
            end
        end
    end
    return list
end

local heartbeatConn = RunService.Heartbeat:Connect(function(dt)
    local enemies = getEnemies()

    -- ── Aimbot
    if flags.aimbot and character then
        pcall(function()
            local cam = workspace.CurrentCamera
            local vpSize = cam.ViewportSize
            local center = Vector2.new(vpSize.X/2, vpSize.Y/2)
            local best, bestDist = nil, math.huge
            local fov = sliders.fovRadius

            if fovCircle then
                pcall(function()
                    fovCircle.Position = center
                    fovCircle.Radius   = fov
                    fovCircle.Visible  = true
                end)
            end

            for _, e in ipairs(enemies) do
                local head = e.char:FindFirstChild("Head")
                if not head then continue end

                local targetPos = head.Position
                if flags.prediction then
                    local vel = e.char.PrimaryPart and e.char.PrimaryPart.AssemblyLinearVelocity or Vector3.zero
                    targetPos = targetPos + vel * 0.1
                end

                if flags.visibleCheck then
                    local ray = Ray.new(cam.CFrame.Position, (targetPos - cam.CFrame.Position).Unit * 1000)
                    local part = workspace:FindPartOnRayWithIgnoreList(ray, {character, cam})
                    if part and not e.char:IsAncestorOf(part) and part ~= head then continue end
                end

                local screenPos, onScreen = cam:WorldToViewportPoint(targetPos)
                if not onScreen then continue end
                local sp2 = Vector2.new(screenPos.X, screenPos.Y)
                local dist = (sp2 - center).Magnitude
                if dist < fov and dist < bestDist then
                    bestDist = dist
                    best = targetPos
                end
            end

            if best then
                local smooth = sliders.smoothness
                local targetCF = CFrame.new(cam.CFrame.Position, best)
                cam.CFrame = cam.CFrame:Lerp(targetCF, 1 / smooth)
            end
        end)
    else
        if fovCircle then pcall(function() fovCircle.Visible = false end) end
    end

    -- ── Fly
    if flags.fly and bodyVel and bodyGyro and hrp then
        pcall(function()
            local cam = workspace.CurrentCamera
            local cf  = cam.CFrame
            local spd = sliders.walkSpeed

            local dir = Vector3.zero
            local isMobile = UserInputService.TouchEnabled

            if isMobile then
                if flyKeys.forward then dir = dir + cf.LookVector end
                if flyKeys.back    then dir = dir - cf.LookVector end
                if flyKeys.left    then dir = dir - cf.RightVector end
                if flyKeys.right   then dir = dir + cf.RightVector end
                if flyKeys.up      then dir = dir + Vector3.new(0,1,0) end
                if flyKeys.down    then dir = dir - Vector3.new(0,1,0) end
            else
                if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir = dir + cf.LookVector  end
                if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir = dir - cf.LookVector  end
                if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir = dir - cf.RightVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir = dir + cf.RightVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.Space)      then dir = dir + Vector3.new(0,1,0) end
                if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)  then dir = dir - Vector3.new(0,1,0) end
            end

            dir = dir.Magnitude > 0 and dir.Unit * spd or Vector3.zero
            bodyVel.Velocity = dir
            bodyGyro.CFrame  = cf
        end)
    end

    -- ── Noclip
    if flags.noclip and character then
        pcall(function()
            for _, part in ipairs(character:GetDescendants()) do
                if part:IsA("BasePart") then part.CanCollide = false end
            end
        end)
    end

    -- ── ESP
    if flags.esp then
        pcall(function()
            local cam = workspace.CurrentCamera
            local existing = {}
            for _, e in ipairs(enemies) do
                local p = e.player
                local char = e.char
                local root = char:FindFirstChild("HumanoidRootPart")
                if not root then continue end

                existing[p.Name] = true
                local bb = espBillboards[p.Name]
                if not bb or not bb.Parent then
                    bb = Instance.new("BillboardGui")
                    bb.Name           = "ESP_" .. p.Name
                    bb.Size           = UDim2.new(0, 120, 0, 40)
                    bb.StudsOffset    = Vector3.new(0, 3, 0)
                    bb.AlwaysOnTop    = true
                    bb.Parent         = root

                    local nameLbl = Instance.new("TextLabel")
                    nameLbl.Name              = "NameLabel"
                    nameLbl.Size              = UDim2.new(1, 0, 0.6, 0)
                    nameLbl.BackgroundTransparency = 1
                    nameLbl.TextColor3        = Color3.fromRGB(255, 80, 80)
                    nameLbl.Font              = Enum.Font.GothamBold
                    nameLbl.TextSize          = 14
                    nameLbl.Text              = p.Name
                    nameLbl.Parent            = bb

                    local distLbl = Instance.new("TextLabel")
                    distLbl.Name              = "DistLabel"
                    distLbl.Size              = UDim2.new(1, 0, 0.4, 0)
                    distLbl.Position          = UDim2.new(0, 0, 0.6, 0)
                    distLbl.BackgroundTransparency = 1
                    distLbl.TextColor3        = Color3.fromRGB(220, 220, 220)
                    distLbl.Font              = Enum.Font.Gotham
                    distLbl.TextSize          = 11
                    distLbl.Text              = ""
                    distLbl.Parent            = bb

                    espBillboards[p.Name] = bb
                end

                -- Update distance
                if hrp then
                    local dist = math.floor((root.Position - hrp.Position).Magnitude)
                    local dl = bb:FindFirstChild("DistLabel")
                    if dl then dl.Text = dist .. " studs" end
                end
            end

            -- Remove stale
            for name, bb in pairs(espBillboards) do
                if not existing[name] then
                    pcall(function() bb:Destroy() end)
                    espBillboards[name] = nil
                end
            end
        end)
    end

    -- ── Chams
    if flags.chams then
        pcall(function()
            local existing = {}
            for _, e in ipairs(enemies) do
                local p = e.player
                existing[p.Name] = true
                if not chamBoxes[p.Name] or not chamBoxes[p.Name].Parent then
                    local box = Instance.new("SelectionBox")
                    box.Name        = "Cham_" .. p.Name
                    box.Color3      = Color3.fromRGB(255, 50, 50)
                    box.LineThickness = 0.05
                    box.SurfaceTransparency = 0.7
                    box.SurfaceColor3 = Color3.fromRGB(255, 50, 50)
                    box.Adornee     = e.char
                    box.Parent      = workspace
                    chamBoxes[p.Name] = box
                end
            end
            for name, box in pairs(chamBoxes) do
                if not existing[name] then
                    pcall(function() box:Destroy() end)
                    chamBoxes[name] = nil
                end
            end
        end)
    end

    -- ── Spinbot
    if flags.spinbot and hrp then
        pcall(function()
            hrp.CFrame = hrp.CFrame * CFrame.Angles(0, math.rad(5), 0)
        end)
    end

    -- ── Kill Aura
    if flags.killAura and hrp then
        pcall(function()
            local radius = sliders.killRadius
            for _, e in ipairs(enemies) do
                local eroot = e.char:FindFirstChild("HumanoidRootPart")
                if eroot then
                    local dist = (eroot.Position - hrp.Position).Magnitude
                    if dist <= radius then
                        pcall(function() e.humanoid:TakeDamage(math.huge) end)
                    end
                end
            end
        end)
    end

    -- ── Auto Collect
    if flags.autoCollect and hrp then
        pcall(function()
            for _, obj in ipairs(workspace:GetDescendants()) do
                if obj:IsA("BasePart") then
                    local nameLower = obj.Name:lower()
                    if collectNames[nameLower] then
                        hrp.CFrame = CFrame.new(obj.Position)
                    end
                end
            end
        end)
    end

    -- ── Speed/Jump enforce (in case server resets)
    if flags.speed and humanoid then
        pcall(function()
            if humanoid.WalkSpeed ~= sliders.walkSpeed then
                humanoid.WalkSpeed = sliders.walkSpeed
            end
        end)
    end
    if flags.jump and humanoid then
        pcall(function()
            if humanoid.JumpPower ~= sliders.jumpPower then
                humanoid.JumpPower = sliders.jumpPower
            end
        end)
    end
end)

table.insert(connections, heartbeatConn)

-- ─────────────────────────── Cleanup ─────────────────────────────
_G.CheatCleanup = function()
    _G.CheatLoaded = false
    for _, c in ipairs(connections) do
        pcall(function() c:Disconnect() end)
    end
    connections = {}
    disableFly()
    clearESP()
    clearChams()
    if fovCircle then pcall(function() fovCircle:Remove() end) end
    pcall(function() screenGui:Destroy() end)
    pcall(function()
        Lighting.Brightness = origLighting.Brightness
        Lighting.ClockTime  = origLighting.ClockTime
    end)
end
