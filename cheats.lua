-- ══════════════════════════════════════════════════════════════════
--  CheatMenu v3 | Silent Aim | Joystick Fly | Mobile + PC
-- ══════════════════════════════════════════════════════════════════
if _G.CheatLoaded then pcall(_G.CheatCleanup) end
_G.CheatLoaded = true

-- ─────────────────────────── Services ────────────────────────────
local Players      = game:GetService("Players")
local RunService   = game:GetService("RunService")
local UIS          = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Lighting     = game:GetService("Lighting")

local LP     = Players.LocalPlayer
local Camera = workspace.CurrentCamera

-- ─────────────────────────── Connection pool ─────────────────────
local _conns = {}
local function track(c) table.insert(_conns, c) return c end
local function disconnectAll()
    for _, c in ipairs(_conns) do pcall(function() c:Disconnect() end) end
    _conns = {}
end

-- ─────────────────────────── Flags ───────────────────────────────
local flags = {
    silentAim    = false,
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
    smoothness  = 10,
    fovRadius   = 150,
    flySpeed    = 80,
    hackSpeed   = 30,
    jumpPower   = 100,
    killRadius  = 20,
}

local HIT_PARTS   = {"Head", "Torso", "Random"}
local hitPartIdx  = 1  -- 1=Head, 2=Torso, 3=Random

-- ─────────────────────────── Lighting backup ─────────────────────
local origBright = Lighting.Brightness
local origClock  = Lighting.ClockTime

-- ─────────────────────────── Character refs ──────────────────────
local character, humanoid, hrp

local function refreshChar(char)
    character = char
    pcall(function()
        humanoid = char:WaitForChild("Humanoid", 5)
        hrp      = char:WaitForChild("HumanoidRootPart", 5)
    end)
    if flags.speed then pcall(function() humanoid.WalkSpeed = sliders.hackSpeed end) end
    if flags.jump  then pcall(function() humanoid.JumpPower  = sliders.jumpPower  end) end
end

refreshChar(LP.Character or LP.CharacterAdded:Wait())
track(LP.CharacterAdded:Connect(refreshChar))

-- ─────────────────────────── Drawing FOV circle ──────────────────
local fovCircle = nil
pcall(function()
    if Drawing then
        fovCircle           = Drawing.new("Circle")
        fovCircle.Visible   = false
        fovCircle.Radius    = sliders.fovRadius
        fovCircle.Color     = Color3.fromRGB(220, 60, 90)
        fovCircle.Thickness = 1.5
        fovCircle.Filled    = false
        fovCircle.Position  = Vector2.new(Camera.ViewportSize.X/2, Camera.ViewportSize.Y/2)
    end
end)

-- ─────────────────────────── Silent Aim state ────────────────────
local silentTarget = nil   -- Vector3, updated each Heartbeat
local realCF       = nil   -- Camera CFrame before silent aim deflect
local saFallback   = false -- true if CFrame set is blocked

-- Test if we can set Camera.CFrame
pcall(function()
    local test = Camera.CFrame
    Camera.CFrame = test
end)
-- If executor blocks it we'll know when RenderStepped fires

-- ─────────────────────────── Fly internals ───────────────────────
local bodyVel, bodyGyro
local joystickFrame = nil
local jsActive      = false
local jsDir         = Vector2.zero   -- normalized XZ from joystick thumb
local jsRising      = false
local jsSinking     = false

local function removeJoystick()
    if joystickFrame then joystickFrame:Destroy() joystickFrame = nil end
    jsDir    = Vector2.zero
    jsRising = false
    jsSinking= false
end

local function enableFly()
    if not hrp then return end
    pcall(function()
        bodyVel          = Instance.new("BodyVelocity")
        bodyVel.MaxForce = Vector3.new(1e5,1e5,1e5)
        bodyVel.Velocity = Vector3.zero
        bodyVel.Parent   = hrp

        bodyGyro           = Instance.new("BodyGyro")
        bodyGyro.MaxTorque = Vector3.new(1e5,1e5,1e5)
        bodyGyro.D         = 100
        bodyGyro.CFrame    = hrp.CFrame
        bodyGyro.Parent    = hrp
    end)
end

local function disableFly()
    pcall(function()
        if bodyVel  then bodyVel:Destroy()  bodyVel  = nil end
        if bodyGyro then bodyGyro:Destroy() bodyGyro = nil end
        if hrp then hrp.AssemblyLinearVelocity = Vector3.zero end
    end)
    removeJoystick()
end

-- ─────────────────────────── ESP / Chams ─────────────────────────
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

-- ─────────────────────────── Auto-collect names ──────────────────
local collectNames = {coin=true,gem=true,drop=true,item=true,crystal=true,cash=true}

-- ═════════════════════════════════════════════════════════════════
--  GUI CONSTANTS
-- ═════════════════════════════════════════════════════════════════
local C = {
    bg      = Color3.fromRGB(14,  14,  26),
    panel   = Color3.fromRGB(22,  22,  30),
    card    = Color3.fromRGB(28,  28,  50),
    cardHov = Color3.fromRGB(34,  30,  58),
    accent  = Color3.fromRGB(220, 60,  90),
    accentD = Color3.fromRGB(160, 40,  65),
    text    = Color3.fromRGB(220, 220, 240),
    sub     = Color3.fromRGB(120, 120, 155),
    track   = Color3.fromRGB(38,  38,  62),
    sep     = Color3.fromRGB(50,  50,  80),
    green   = Color3.fromRGB(50,  200, 100),
    white   = Color3.new(1,1,1),
}

local WIN_W  = 360
local WIN_H  = 500
local TITLE_H= 40
local TAB_H  = 36

-- ─────────────────────────── ScreenGui ───────────────────────────
local SG = Instance.new("ScreenGui")
SG.Name           = "CheatMenu"
SG.ResetOnSpawn   = false
SG.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
SG.IgnoreGuiInset = true
local _sgOk = pcall(function() SG.Parent = game:GetService("CoreGui") end)
if not _sgOk then SG.Parent = LP:WaitForChild("PlayerGui") end

-- ─────────────────────────── Helpers ─────────────────────────────
local function mkCorner(p, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r or 8)
    c.Parent = p
end
local function mkStroke(p, col, thick, trans)
    local s = Instance.new("UIStroke")
    s.Color        = col or C.sep
    s.Thickness    = thick or 1
    s.Transparency = trans or 0
    s.Parent       = p
end
local function mkPad(p, t, r, b, l)
    local pad = Instance.new("UIPadding")
    pad.PaddingTop    = UDim.new(0, t or 0)
    pad.PaddingRight  = UDim.new(0, r or 0)
    pad.PaddingBottom = UDim.new(0, b or 0)
    pad.PaddingLeft   = UDim.new(0, l or 0)
    pad.Parent = p
end

-- ─────────────────────────── Main window ─────────────────────────
local win = Instance.new("Frame")
win.Name             = "Win"
win.Size             = UDim2.new(0, WIN_W, 0, WIN_H)
win.Position         = UDim2.new(0.5,-WIN_W/2, 0.5,-WIN_H/2)
win.BackgroundColor3 = C.bg
win.BorderSizePixel  = 0
win.Parent           = SG
mkCorner(win, 10)
mkStroke(win, C.sep, 1, 0.4)

-- Shadow
local shadow = Instance.new("ImageLabel")
shadow.AnchorPoint        = Vector2.new(0.5,0.5)
shadow.BackgroundTransparency = 1
shadow.Position           = UDim2.new(0.5,0, 0.5,8)
shadow.Size               = UDim2.new(1,40, 1,40)
shadow.ZIndex             = win.ZIndex - 1
shadow.Image              = "rbxassetid://6014261993"
shadow.ImageColor3        = Color3.new(0,0,0)
shadow.ImageTransparency  = 0.45
shadow.ScaleType          = Enum.ScaleType.Slice
shadow.SliceCenter        = Rect.new(49,49,450,450)
shadow.Parent             = win

-- Clip (rounded corners clip content)
local clip = Instance.new("Frame")
clip.Size                 = UDim2.new(1,0,1,0)
clip.BackgroundTransparency = 1
clip.ClipsDescendants     = true
clip.Parent               = win
mkCorner(clip, 10)

-- ─────────────────────────── Title bar ───────────────────────────
local titleBar = Instance.new("Frame")
titleBar.Size             = UDim2.new(1,0,0,TITLE_H)
titleBar.BackgroundColor3 = C.panel
titleBar.BorderSizePixel  = 0
titleBar.Parent           = clip

-- Top accent line
local accentLine = Instance.new("Frame")
accentLine.Size             = UDim2.new(1,0,0,2)
accentLine.BackgroundColor3 = C.accent
accentLine.BorderSizePixel  = 0
accentLine.Parent           = titleBar

-- Logo / title
local titleLbl = Instance.new("TextLabel")
titleLbl.Size               = UDim2.new(0,160,1,0)
titleLbl.Position           = UDim2.new(0,10,0,0)
titleLbl.BackgroundTransparency = 1
titleLbl.TextColor3         = C.accent
titleLbl.Font               = Enum.Font.GothamBold
titleLbl.TextSize           = 15
titleLbl.TextXAlignment     = Enum.TextXAlignment.Left
titleLbl.Text               = "⚡ CheatMenu"
titleLbl.Parent             = titleBar

local statusLbl = Instance.new("TextLabel")
statusLbl.Size              = UDim2.new(0,80,1,0)
statusLbl.Position          = UDim2.new(0,170,0,0)
statusLbl.BackgroundTransparency = 1
statusLbl.TextColor3        = C.sub
statusLbl.Font              = Enum.Font.Gotham
statusLbl.TextSize          = 11
statusLbl.TextXAlignment    = Enum.TextXAlignment.Left
statusLbl.Text              = "0 active"
statusLbl.Parent            = titleBar

-- Title buttons
local function mkTitleBtn(icon, bg, xOff)
    local b = Instance.new("TextButton")
    b.Size             = UDim2.new(0,26,0,22)
    b.Position         = UDim2.new(1,xOff,0.5,-11)
    b.BackgroundColor3 = bg
    b.Text             = icon
    b.TextColor3       = C.white
    b.Font             = Enum.Font.GothamBold
    b.TextSize         = 12
    b.BorderSizePixel  = 0
    b.AutoButtonColor  = false
    b.Parent           = titleBar
    mkCorner(b, 4)
    local base = bg
    b.MouseEnter:Connect(function()
        TweenService:Create(b,TweenInfo.new(0.1),{BackgroundColor3=C.accent}):Play()
    end)
    b.MouseLeave:Connect(function()
        TweenService:Create(b,TweenInfo.new(0.1),{BackgroundColor3=base}):Play()
    end)
    return b
end

local closeBtn = mkTitleBtn("✕", C.accent,  -6)
local minBtn   = mkTitleBtn("—", C.track,  -36)
local hideBtn  = mkTitleBtn("H", C.accentD,-66)

-- ─────────────────────────── Tab bar ─────────────────────────────
local tabBar = Instance.new("Frame")
tabBar.Size             = UDim2.new(1,0,0,TAB_H)
tabBar.Position         = UDim2.new(0,0,0,TITLE_H)
tabBar.BackgroundColor3 = C.panel
tabBar.BorderSizePixel  = 0
tabBar.Parent           = clip

local tabDivider = Instance.new("Frame")
tabDivider.Size             = UDim2.new(1,0,0,1)
tabDivider.Position         = UDim2.new(0,0,1,-1)
tabDivider.BackgroundColor3 = C.accent
tabDivider.BackgroundTransparency = 0.6
tabDivider.BorderSizePixel  = 0
tabDivider.Parent           = tabBar

local tabListLayout = Instance.new("UIListLayout")
tabListLayout.FillDirection = Enum.FillDirection.Horizontal
tabListLayout.SortOrder     = Enum.SortOrder.LayoutOrder
tabListLayout.Parent        = tabBar

-- ─────────────────────────── Content ─────────────────────────────
local contentY = TITLE_H + TAB_H
local content = Instance.new("Frame")
content.Size                 = UDim2.new(1,0,1,-contentY)
content.Position             = UDim2.new(0,0,0,contentY)
content.BackgroundTransparency = 1
content.ClipsDescendants     = true
content.Parent               = clip

-- ─────────────────────────── Dragging ────────────────────────────
local dragging   = false
local dragOffset = Vector2.zero

local function beginDrag(pos)
    local wp = win.AbsolutePosition
    dragOffset = Vector2.new(pos.X - wp.X, pos.Y - wp.Y)
    dragging   = true
end
local function moveDrag(pos)
    if not dragging then return end
    local vp = Camera.ViewportSize
    local nx = math.clamp(pos.X - dragOffset.X, 0, vp.X - WIN_W)
    local ny = math.clamp(pos.Y - dragOffset.Y, 0, vp.Y - WIN_H)
    win.Position = UDim2.new(0, nx, 0, ny)
end

titleBar.InputBegan:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1
    or inp.UserInputType == Enum.UserInputType.Touch then
        beginDrag(Vector2.new(inp.Position.X, inp.Position.Y))
    end
end)
track(UIS.InputChanged:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseMovement
    or inp.UserInputType == Enum.UserInputType.Touch then
        moveDrag(Vector2.new(inp.Position.X, inp.Position.Y))
    end
end))
track(UIS.InputEnded:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1
    or inp.UserInputType == Enum.UserInputType.Touch then
        dragging = false
    end
end))

-- ─────────────────────────── Hide / Min / Close ──────────────────
local minimized = false
local hidden    = false

local showBtn = Instance.new("TextButton")
showBtn.Size             = UDim2.new(0,86,0,30)
showBtn.Position         = UDim2.new(0,10,0,10)
showBtn.BackgroundColor3 = C.accentD
showBtn.TextColor3       = C.white
showBtn.Font             = Enum.Font.GothamBold
showBtn.TextSize         = 13
showBtn.Text             = "⚡ Show"
showBtn.BorderSizePixel  = 0
showBtn.Visible          = false
showBtn.Parent           = SG
mkCorner(showBtn, 6)
mkStroke(showBtn, C.accent, 1, 0.3)

local function setHidden(h)
    hidden = h
    win.Visible     = not h
    showBtn.Visible = h
end
local function setMinimized(m)
    minimized = m
    content.Visible  = not m
    tabBar.Visible   = not m
    win.Size = UDim2.new(0, WIN_W, 0, m and TITLE_H or WIN_H)
    minBtn.Text = m and "□" or "—"
end

minBtn.MouseButton1Click:Connect(function() setMinimized(not minimized) end)
minBtn.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.Touch then setMinimized(not minimized) end
end)
hideBtn.MouseButton1Click:Connect(function() setHidden(true) end)
hideBtn.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.Touch then setHidden(true) end
end)
showBtn.MouseButton1Click:Connect(function() setHidden(false) end)
showBtn.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.Touch then setHidden(false) end
end)
closeBtn.MouseButton1Click:Connect(function() pcall(_G.CheatCleanup) end)
closeBtn.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.Touch then pcall(_G.CheatCleanup) end
end)

track(UIS.InputBegan:Connect(function(inp, gpe)
    if gpe then return end
    if inp.KeyCode == Enum.KeyCode.RightShift then setHidden(not hidden) end
end))

-- ─────────────────────────── Status counter ──────────────────────
local function updateStatus()
    local n = 0
    for _, v in pairs(flags) do if v then n += 1 end end
    statusLbl.Text       = n .. " active"
    statusLbl.TextColor3 = n > 0 and C.green or C.sub
end

-- ─────────────────────────── Tabs ────────────────────────────────
local tabs = {}

local function switchTab(name)
    for n, t in pairs(tabs) do
        local on = (n == name)
        t.scroll.Visible = on
        TweenService:Create(t.btn, TweenInfo.new(0.12), {
            BackgroundColor3 = on and C.accent or C.panel,
            TextColor3       = on and C.white  or C.sub,
        }):Play()
        if t.bar then t.bar.Visible = on end
    end
end

for i, name in ipairs({"Aimbot","Movement","Visual","Misc"}) do
    local btn = Instance.new("TextButton")
    btn.Text             = name
    btn.Size             = UDim2.new(0.25,0,1,0)
    btn.BackgroundColor3 = C.panel
    btn.TextColor3       = C.sub
    btn.Font             = Enum.Font.GothamBold
    btn.TextSize         = 12
    btn.BorderSizePixel  = 0
    btn.AutoButtonColor  = false
    btn.LayoutOrder      = i
    btn.Parent           = tabBar

    -- active underline bar
    local bar = Instance.new("Frame")
    bar.Size             = UDim2.new(1,0,0,2)
    bar.Position         = UDim2.new(0,0,1,-2)
    bar.BackgroundColor3 = C.white
    bar.BorderSizePixel  = 0
    bar.Visible          = false
    bar.Parent           = btn

    local scroll = Instance.new("ScrollingFrame")
    scroll.Name                   = name
    scroll.Size                   = UDim2.new(1,0,1,0)
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel        = 0
    scroll.ScrollBarThickness     = 3
    scroll.ScrollBarImageColor3   = C.accent
    scroll.CanvasSize             = UDim2.new(0,0,0,0)
    scroll.AutomaticCanvasSize    = Enum.AutomaticSize.Y
    scroll.Visible                = false
    scroll.Parent                 = content

    local layout = Instance.new("UIListLayout")
    layout.SortOrder   = Enum.SortOrder.LayoutOrder
    layout.Padding     = UDim.new(0,5)
    layout.Parent      = scroll
    mkPad(scroll, 10, 10, 10, 10)

    tabs[name] = {btn=btn, scroll=scroll, bar=bar}

    btn.MouseButton1Click:Connect(function() switchTab(name) end)
    btn.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.Touch then switchTab(name) end
    end)
end
switchTab("Aimbot")

-- ═════════════════════════════════════════════════════════════════
--  REUSABLE UI COMPONENTS
-- ═════════════════════════════════════════════════════════════════

-- Section separator
local function mkSep(parent, text, order)
    local f = Instance.new("Frame")
    f.Size             = UDim2.new(1,0,0,24)
    f.BackgroundTransparency = 1
    f.LayoutOrder      = order
    f.Parent           = parent

    local line = Instance.new("Frame")
    line.Size             = UDim2.new(1,0,0,1)
    line.Position         = UDim2.new(0,0,0.5,0)
    line.BackgroundColor3 = C.sep
    line.BorderSizePixel  = 0
    line.Parent           = f

    local bg = Instance.new("Frame")
    bg.AnchorPoint      = Vector2.new(0.5,0.5)
    bg.Position         = UDim2.new(0.5,0,0.5,0)
    bg.Size             = UDim2.new(0, #text*7+20, 1,0)
    bg.BackgroundColor3 = C.bg
    bg.BorderSizePixel  = 0
    bg.Parent           = f

    local lbl = Instance.new("TextLabel")
    lbl.Size               = UDim2.new(1,0,1,0)
    lbl.BackgroundTransparency = 1
    lbl.TextColor3         = C.accent
    lbl.Font               = Enum.Font.GothamBold
    lbl.TextSize           = 10
    lbl.TextXAlignment     = Enum.TextXAlignment.Center
    lbl.Text               = text
    lbl.Parent             = bg
end

-- Toggle row
local function mkToggle(parent, label, flagKey, order, onToggle)
    local row = Instance.new("Frame")
    row.Size             = UDim2.new(1,0,0,42)
    row.BackgroundColor3 = C.card
    row.BorderSizePixel  = 0
    row.LayoutOrder      = order
    row.Parent           = parent
    mkCorner(row, 7)
    mkStroke(row, C.sep, 1, 0.65)

    local btn = Instance.new("TextButton")
    btn.Size             = UDim2.new(1,0,1,0)
    btn.BackgroundTransparency = 1
    btn.Text             = ""
    btn.AutoButtonColor  = false
    btn.Parent           = row

    local icon = Instance.new("TextLabel")
    icon.Size            = UDim2.new(0,22,1,0)
    icon.Position        = UDim2.new(0,10,0,0)
    icon.BackgroundTransparency = 1
    icon.TextColor3      = C.sub
    icon.Font            = Enum.Font.GothamBold
    icon.TextSize        = 14
    icon.Text            = "○"
    icon.Parent          = row

    local lbl = Instance.new("TextLabel")
    lbl.Size             = UDim2.new(0,190,1,0)
    lbl.Position         = UDim2.new(0,34,0,0)
    lbl.BackgroundTransparency = 1
    lbl.TextColor3       = C.text
    lbl.Font             = Enum.Font.Gotham
    lbl.TextSize         = 13
    lbl.TextXAlignment   = Enum.TextXAlignment.Left
    lbl.Text             = label
    lbl.Parent           = row

    local pill = Instance.new("Frame")
    pill.Size            = UDim2.new(0,46,0,24)
    pill.Position        = UDim2.new(1,-56,0.5,-12)
    pill.BackgroundColor3= C.track
    pill.BorderSizePixel = 0
    pill.Parent          = row
    mkCorner(pill, 12)

    local dot = Instance.new("Frame")
    dot.Size             = UDim2.new(0,18,0,18)
    dot.Position         = UDim2.new(0,3,0.5,-9)
    dot.BackgroundColor3 = C.sub
    dot.BorderSizePixel  = 0
    dot.Parent           = pill
    mkCorner(dot, 9)

    local function refresh()
        local on = flags[flagKey]
        icon.Text       = on and "●" or "○"
        icon.TextColor3 = on and C.accent or C.sub
        TweenService:Create(pill, TweenInfo.new(0.15), {
            BackgroundColor3 = on and C.accent or C.track
        }):Play()
        TweenService:Create(dot, TweenInfo.new(0.15), {
            Position         = on and UDim2.new(0,25,0.5,-9) or UDim2.new(0,3,0.5,-9),
            BackgroundColor3 = on and C.white or C.sub,
        }):Play()
        TweenService:Create(row, TweenInfo.new(0.1), {
            BackgroundColor3 = on and C.cardHov or C.card
        }):Play()
    end

    local function doToggle()
        flags[flagKey] = not flags[flagKey]
        refresh()
        updateStatus()
        if onToggle then pcall(onToggle, flags[flagKey]) end
    end

    btn.MouseButton1Click:Connect(doToggle)
    btn.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.Touch then doToggle() end
    end)
    btn.MouseEnter:Connect(function()
        if not flags[flagKey] then
            TweenService:Create(row,TweenInfo.new(0.1),{BackgroundColor3=C.track}):Play()
        end
    end)
    btn.MouseLeave:Connect(function()
        if not flags[flagKey] then
            TweenService:Create(row,TweenInfo.new(0.1),{BackgroundColor3=C.card}):Play()
        end
    end)

    return row, refresh
end

-- Slider
local function mkSlider(parent, label, key, sMin, sMax, default, order, onChange)
    sliders[key] = default

    local container = Instance.new("Frame")
    container.Size             = UDim2.new(1,0,0,58)
    container.BackgroundColor3 = C.card
    container.BorderSizePixel  = 0
    container.LayoutOrder      = order
    container.Parent           = parent
    mkCorner(container, 7)
    mkStroke(container, C.sep, 1, 0.65)

    local topLbl = Instance.new("TextLabel")
    topLbl.Size              = UDim2.new(0.6,0,0,24)
    topLbl.Position          = UDim2.new(0,10,0,6)
    topLbl.BackgroundTransparency = 1
    topLbl.TextColor3        = C.text
    topLbl.Font              = Enum.Font.Gotham
    topLbl.TextSize          = 12
    topLbl.TextXAlignment    = Enum.TextXAlignment.Left
    topLbl.Text              = label
    topLbl.Parent            = container

    local valLbl = Instance.new("TextLabel")
    valLbl.Size              = UDim2.new(0.35,0,0,24)
    valLbl.Position          = UDim2.new(0.63,0,0,6)
    valLbl.BackgroundTransparency = 1
    valLbl.TextColor3        = C.accent
    valLbl.Font              = Enum.Font.GothamBold
    valLbl.TextSize          = 12
    valLbl.TextXAlignment    = Enum.TextXAlignment.Right
    valLbl.Text              = tostring(default)
    valLbl.Parent            = container

    local trackFrame = Instance.new("Frame")
    trackFrame.Size             = UDim2.new(1,-20,0,6)
    trackFrame.Position         = UDim2.new(0,10,0,38)
    trackFrame.BackgroundColor3 = C.track
    trackFrame.BorderSizePixel  = 0
    trackFrame.Parent           = container
    mkCorner(trackFrame, 3)

    local fill = Instance.new("Frame")
    fill.Size             = UDim2.new((default-sMin)/(sMax-sMin),0,1,0)
    fill.BackgroundColor3 = C.accent
    fill.BorderSizePixel  = 0
    fill.Parent           = trackFrame
    mkCorner(fill, 3)

    local thumb = Instance.new("Frame")
    thumb.Size             = UDim2.new(0,14,0,14)
    thumb.Position         = UDim2.new((default-sMin)/(sMax-sMin),-7,0.5,-7)
    thumb.BackgroundColor3 = C.white
    thumb.BorderSizePixel  = 0
    thumb.ZIndex           = 4
    thumb.Parent           = trackFrame
    mkCorner(thumb, 7)

    local draggingSlider = false

    local function applyX(absX)
        local tA = trackFrame.AbsolutePosition.X
        local tW = trackFrame.AbsoluteSize.X
        local t  = math.clamp((absX-tA)/tW, 0, 1)
        local val= math.floor(sMin + t*(sMax-sMin) + 0.5)
        sliders[key]  = val
        valLbl.Text   = tostring(val)
        fill.Size     = UDim2.new(t,0,1,0)
        thumb.Position= UDim2.new(t,-7,0.5,-7)
        if onChange then pcall(onChange, val) end
    end

    -- Larger hitbox so touch is easy
    local hitbox = Instance.new("TextButton")
    hitbox.Size             = UDim2.new(1,10,0,22)
    hitbox.Position         = UDim2.new(0,-5,0.5,-11)
    hitbox.BackgroundTransparency = 1
    hitbox.Text             = ""
    hitbox.AutoButtonColor  = false
    hitbox.ZIndex           = 3
    hitbox.Parent           = trackFrame

    hitbox.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1
        or inp.UserInputType == Enum.UserInputType.Touch then
            draggingSlider = true
            applyX(inp.Position.X)
        end
    end)
    track(UIS.InputChanged:Connect(function(inp)
        if not draggingSlider then return end
        if inp.UserInputType == Enum.UserInputType.MouseMovement
        or inp.UserInputType == Enum.UserInputType.Touch then
            applyX(inp.Position.X)
        end
    end))
    track(UIS.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1
        or inp.UserInputType == Enum.UserInputType.Touch then
            draggingSlider = false
        end
    end))

    return container
end

-- Cycle button (for hit part selector)
local function mkCycle(parent, label, options, order, onChange)
    local idx = 1
    local row = Instance.new("Frame")
    row.Size             = UDim2.new(1,0,0,42)
    row.BackgroundColor3 = C.card
    row.BorderSizePixel  = 0
    row.LayoutOrder      = order
    row.Parent           = parent
    mkCorner(row, 7)
    mkStroke(row, C.sep, 1, 0.65)

    local nameLbl = Instance.new("TextLabel")
    nameLbl.Size            = UDim2.new(0.5,0,1,0)
    nameLbl.Position        = UDim2.new(0,10,0,0)
    nameLbl.BackgroundTransparency = 1
    nameLbl.TextColor3      = C.text
    nameLbl.Font            = Enum.Font.Gotham
    nameLbl.TextSize        = 13
    nameLbl.TextXAlignment  = Enum.TextXAlignment.Left
    nameLbl.Text            = label
    nameLbl.Parent          = row

    local valBtn = Instance.new("TextButton")
    valBtn.Size             = UDim2.new(0,100,0,28)
    valBtn.Position         = UDim2.new(1,-110,0.5,-14)
    valBtn.BackgroundColor3 = C.accentD
    valBtn.TextColor3       = C.white
    valBtn.Font             = Enum.Font.GothamBold
    valBtn.TextSize         = 12
    valBtn.Text             = options[1]
    valBtn.BorderSizePixel  = 0
    valBtn.AutoButtonColor  = false
    valBtn.Parent           = row
    mkCorner(valBtn, 6)

    local function cycle()
        idx = idx % #options + 1
        valBtn.Text = options[idx]
        if onChange then onChange(idx) end
    end

    valBtn.MouseButton1Click:Connect(cycle)
    valBtn.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.Touch then cycle() end
    end)

    return row
end

-- ═════════════════════════════════════════════════════════════════
--  TAB CONTENT
-- ═════════════════════════════════════════════════════════════════

-- ─────────────────────────── AIMBOT TAB ──────────────────────────
local aS = tabs["Aimbot"].scroll
mkSep(aS, "SILENT AIM", 1)

mkToggle(aS, "Silent Aim", "silentAim", 2, function(on)
    if on then
        flags.aimbot = false
        updateStatus()
    end
    if fovCircle then
        pcall(function() fovCircle.Visible = on or flags.aimbot end)
    end
end)

mkSep(aS, "STANDARD AIMBOT", 3)
mkToggle(aS, "Aimbot (Lerp)", "aimbot", 4, function(on)
    if on then
        flags.silentAim = false
        updateStatus()
    end
    if fovCircle then
        pcall(function() fovCircle.Visible = on or flags.silentAim end)
    end
end)

mkSep(aS, "SETTINGS", 5)
mkCycle(aS, "Hit Part", {"Head","Torso","Random"}, 6, function(i) hitPartIdx = i end)
mkToggle(aS, "Team Check",    "teamCheck",    7)
mkToggle(aS, "Visible Check", "visibleCheck", 8)
mkToggle(aS, "Prediction",    "prediction",   9)
mkSlider(aS, "Smoothness",    "smoothness",  1, 20, 10, 10)
mkSlider(aS, "FOV Radius",    "fovRadius",  50,300,150, 11, function(v)
    if fovCircle then pcall(function() fovCircle.Radius = v end) end
end)

-- ─────────────────────────── MOVEMENT TAB ────────────────────────
local mS = tabs["Movement"].scroll
mkSep(mS, "FLY", 1)
mkToggle(mS, "Fly", "fly", 2, function(on)
    if on then
        enableFly()
        if UIS.TouchEnabled then
            -- createJoystick called below after function defined
            task.defer(function() createJoystick() end)
        end
    else
        disableFly()
    end
end)
mkSlider(mS, "Fly Speed", "flySpeed", 10, 300, 80, 3)

mkSep(mS, "WALK", 4)
mkToggle(mS, "Speed Hack", "speed", 5, function(on)
    pcall(function() humanoid.WalkSpeed = on and sliders.hackSpeed or 16 end)
end)
mkSlider(mS, "Walk Speed", "hackSpeed", 16, 300, 30, 6, function(v)
    if flags.speed then pcall(function() humanoid.WalkSpeed = v end) end
end)

mkSep(mS, "JUMP", 7)
mkToggle(mS, "Jump Hack", "jump", 8, function(on)
    pcall(function() humanoid.JumpPower = on and sliders.jumpPower or 50 end)
end)
mkSlider(mS, "Jump Power", "jumpPower", 50, 500, 100, 9, function(v)
    if flags.jump then pcall(function() humanoid.JumpPower = v end) end
end)
mkToggle(mS, "Infinite Jump", "infiniteJump", 10)

mkSep(mS, "PHYSICS", 11)
mkToggle(mS, "Noclip", "noclip", 12)

-- ─────────────────────────── VISUAL TAB ──────────────────────────
local vS = tabs["Visual"].scroll
mkSep(vS, "VISUALS", 1)
mkToggle(vS, "ESP",        "esp",        2, function(on) if not on then clearESP()   end end)
mkToggle(vS, "Chams",      "chams",      3, function(on) if not on then clearChams() end end)
mkToggle(vS, "Fullbright", "fullbright", 4, function(on)
    pcall(function()
        Lighting.Brightness = on and 10 or origBright
        Lighting.ClockTime  = on and 14 or origClock
    end)
end)

-- ─────────────────────────── MISC TAB ────────────────────────────
local xS = tabs["Misc"].scroll
mkSep(xS, "UTILITY", 1)
mkToggle(xS, "Auto Collect", "autoCollect", 2)
mkToggle(xS, "Spinbot",      "spinbot",     3)
mkToggle(xS, "Anti-AFK",     "antiAfk",     4)

mkSep(xS, "COMBAT", 5)
mkToggle(xS, "Kill Aura",   "killAura",   6)
mkSlider(xS, "Kill Radius", "killRadius", 10, 100, 20, 7)

-- ═════════════════════════════════════════════════════════════════
--  VIRTUAL JOYSTICK (mobile fly control)
-- ═════════════════════════════════════════════════════════════════
local JS_RING  = 120  -- outer ring diameter px
local JS_THUMB = 50   -- thumb diameter px
local JS_RADIUS= (JS_RING - JS_THUMB) / 2  -- max thumb travel

function createJoystick()
    removeJoystick()

    joystickFrame = Instance.new("Frame")
    joystickFrame.Size             = UDim2.new(0, JS_RING + 90, 0, JS_RING + 20)
    joystickFrame.Position         = UDim2.new(0, 10, 1, -(JS_RING + 30))
    joystickFrame.BackgroundTransparency = 1
    joystickFrame.Parent           = SG

    -- Outer ring
    local ring = Instance.new("Frame")
    ring.Size             = UDim2.new(0, JS_RING, 0, JS_RING)
    ring.Position         = UDim2.new(0, 0, 0, 10)
    ring.BackgroundColor3 = Color3.fromRGB(14,14,26)
    ring.BackgroundTransparency = 0.3
    ring.BorderSizePixel  = 0
    ring.Parent           = joystickFrame
    mkCorner(ring, JS_RING/2)
    mkStroke(ring, C.accent, 2, 0.3)

    -- Thumb
    local thumb = Instance.new("Frame")
    thumb.Size             = UDim2.new(0, JS_THUMB, 0, JS_THUMB)
    thumb.AnchorPoint      = Vector2.new(0.5, 0.5)
    thumb.Position         = UDim2.new(0.5, 0, 0.5, 0)
    thumb.BackgroundColor3 = C.white
    thumb.BackgroundTransparency = 0.3
    thumb.BorderSizePixel  = 0
    thumb.Parent           = ring
    mkCorner(thumb, JS_THUMB/2)

    local thumbBtn = Instance.new("TextButton")
    thumbBtn.Size             = UDim2.new(1,0,1,0)
    thumbBtn.BackgroundTransparency = 1
    thumbBtn.Text             = ""
    thumbBtn.AutoButtonColor  = false
    thumbBtn.Parent           = ring  -- hitbox covers entire ring

    -- Ring center in absolute coords
    local function getRingCenter()
        local ap = ring.AbsolutePosition
        local as = ring.AbsoluteSize
        return Vector2.new(ap.X + as.X/2, ap.Y + as.Y/2)
    end

    local jsDragging = false

    local function updateThumb(pos)
        local center = getRingCenter()
        local delta  = Vector2.new(pos.X - center.X, pos.Y - center.Y)
        local mag    = delta.Magnitude
        local clamped= mag > JS_RADIUS and delta.Unit * JS_RADIUS or delta
        -- thumb position: offset from center of ring
        thumb.Position = UDim2.new(0.5, clamped.X, 0.5, clamped.Y)
        -- normalized XZ direction (Y of screen = Z of world roughly)
        if mag > 4 then
            jsDir = Vector2.new(clamped.X, clamped.Y) / JS_RADIUS
        else
            jsDir = Vector2.zero
        end
    end

    local function resetThumb()
        jsDragging = false
        jsDir      = Vector2.zero
        TweenService:Create(thumb, TweenInfo.new(0.1), {
            Position = UDim2.new(0.5,0,0.5,0)
        }):Play()
    end

    thumbBtn.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.Touch
        or inp.UserInputType == Enum.UserInputType.MouseButton1 then
            jsDragging = true
            updateThumb(Vector2.new(inp.Position.X, inp.Position.Y))
        end
    end)

    track(UIS.InputChanged:Connect(function(inp)
        if not jsDragging then return end
        if inp.UserInputType == Enum.UserInputType.Touch
        or inp.UserInputType == Enum.UserInputType.MouseMovement then
            updateThumb(Vector2.new(inp.Position.X, inp.Position.Y))
        end
    end))

    track(UIS.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.Touch
        or inp.UserInputType == Enum.UserInputType.MouseButton1 then
            resetThumb()
        end
    end))

    -- Rise / Sink buttons to the right of ring
    local function mkFlyBtn(label, yOff, downFn, upFn)
        local b = Instance.new("TextButton")
        b.Size             = UDim2.new(0, 72, 0, 50)
        b.Position         = UDim2.new(0, JS_RING + 10, 0, yOff)
        b.BackgroundColor3 = Color3.fromRGB(22,22,40)
        b.TextColor3       = C.text
        b.Font             = Enum.Font.GothamBold
        b.TextSize         = 13
        b.Text             = label
        b.BorderSizePixel  = 0
        b.AutoButtonColor  = false
        b.Parent           = joystickFrame
        mkCorner(b, 8)
        mkStroke(b, C.accent, 1, 0.5)
        b.InputBegan:Connect(function(inp)
            if inp.UserInputType==Enum.UserInputType.Touch
            or inp.UserInputType==Enum.UserInputType.MouseButton1 then
                downFn()
                TweenService:Create(b,TweenInfo.new(0.08),{BackgroundColor3=C.accentD}):Play()
            end
        end)
        b.InputEnded:Connect(function(inp)
            if inp.UserInputType==Enum.UserInputType.Touch
            or inp.UserInputType==Enum.UserInputType.MouseButton1 then
                upFn()
                TweenService:Create(b,TweenInfo.new(0.08),{BackgroundColor3=Color3.fromRGB(22,22,40)}):Play()
            end
        end)
    end

    mkFlyBtn("▲ Rise", 10,  function() jsRising=true  end, function() jsRising=false  end)
    mkFlyBtn("▼ Sink", 68,  function() jsSinking=true end, function() jsSinking=false end)
end

-- ═════════════════════════════════════════════════════════════════
--  ENEMY HELPER
-- ═════════════════════════════════════════════════════════════════
local function getTargetPart(char)
    if hitPartIdx == 3 then
        local parts = {"Head","Torso","HumanoidRootPart"}
        return char:FindFirstChild(parts[math.random(1,#parts)])
    elseif hitPartIdx == 2 then
        return char:FindFirstChild("Torso") or char:FindFirstChild("UpperTorso")
    else
        return char:FindFirstChild("Head")
    end
end

local function getEnemies()
    local list = {}
    local lpTeam = LP.Team
    for _, p in ipairs(Players:GetPlayers()) do
        if p == LP then continue end
        local char = p.Character
        if not char then continue end
        local h = char:FindFirstChildOfClass("Humanoid")
        if not h or h.Health <= 0 then continue end
        if flags.teamCheck and lpTeam and p.Team == lpTeam then continue end
        table.insert(list, {player=p, char=char, humanoid=h})
    end
    return list
end

local function findBestTarget(enemies)
    local cam    = workspace.CurrentCamera
    local vp     = cam.ViewportSize
    local center = Vector2.new(vp.X/2, vp.Y/2)
    local fov    = sliders.fovRadius
    local best, bestDist = nil, math.huge

    for _, e in ipairs(enemies) do
        local part = getTargetPart(e.char)
        if not part then continue end
        local tPos = part.Position

        if flags.prediction then
            local pp = e.char.PrimaryPart
            tPos = tPos + (pp and pp.AssemblyLinearVelocity or Vector3.zero) * 0.1
        end

        if flags.visibleCheck then
            local origin = cam.CFrame.Position
            local rp = RaycastParams.new()
            rp.FilterType = Enum.RaycastFilterType.Exclude
            rp.FilterDescendantsInstances = {character}
            local res = workspace:Raycast(origin, (tPos-origin).Unit*999, rp)
            if res and not e.char:IsAncestorOf(res.Instance) then continue end
        end

        local sp, onScreen = cam:WorldToViewportPoint(tPos)
        if not onScreen then continue end
        local d = (Vector2.new(sp.X,sp.Y)-center).Magnitude
        if d < fov and d < bestDist then
            bestDist = d
            best     = tPos
        end
    end
    return best
end

-- ═════════════════════════════════════════════════════════════════
--  SILENT AIM — RenderStepped / Stepped pair
-- ═════════════════════════════════════════════════════════════════
-- RenderStepped: deflect camera toward target just before render
-- Stepped:       restore immediately after physics reads it
-- Net: physics bullet registers on target; visual camera never moves;
-- spectator trajectory lines (read post-render) see real CFrame.

local cfDeflected = false

track(RunService.RenderStepped:Connect(function()
    if not flags.silentAim or not silentTarget then
        cfDeflected = false
        return
    end
    pcall(function()
        realCF = Camera.CFrame
        Camera.CFrame = CFrame.new(Camera.CFrame.Position, silentTarget)
        cfDeflected = true
    end)
    if not cfDeflected then
        -- executor blocked CFrame set; activate fallback
        saFallback = true
        flags.silentAim = false
        flags.aimbot    = true
        updateStatus()
    end
end))

track(RunService.Stepped:Connect(function()
    if cfDeflected and realCF then
        pcall(function()
            Camera.CFrame = realCF
        end)
        cfDeflected = false
    end
end))

-- ═════════════════════════════════════════════════════════════════
--  MAIN HEARTBEAT
-- ═════════════════════════════════════════════════════════════════
track(RunService.Heartbeat:Connect(function(dt)
    local enemies = getEnemies()

    -- ── Target selection (shared by silent aim + aimbot) ─────────
    silentTarget = nil
    if flags.silentAim or flags.aimbot then
        silentTarget = findBestTarget(enemies)
    end

    -- Update FOV circle position
    if (flags.silentAim or flags.aimbot) and fovCircle then
        pcall(function()
            local vp = Camera.ViewportSize
            fovCircle.Position = Vector2.new(vp.X/2, vp.Y/2)
            fovCircle.Radius   = sliders.fovRadius
            fovCircle.Visible  = true
        end)
    else
        if fovCircle then pcall(function() fovCircle.Visible = false end) end
    end

    -- ── Standard Aimbot (lerp) ────────────────────────────────────
    if flags.aimbot and silentTarget then
        pcall(function()
            local t  = math.clamp(1/sliders.smoothness, 0.01, 1)
            local cf = CFrame.new(Camera.CFrame.Position, silentTarget)
            Camera.CFrame = Camera.CFrame:Lerp(cf, t)
        end)
    end

    -- ── Fly ───────────────────────────────────────────────────────
    if flags.fly and bodyVel and bodyGyro and hrp then
        pcall(function()
            local cam = workspace.CurrentCamera
            local cf  = cam.CFrame
            local spd = sliders.flySpeed
            local dir = Vector3.zero

            if UIS.TouchEnabled then
                -- Joystick: jsDir is XZ in screen space → camera-relative world
                if jsDir.Magnitude > 0.05 then
                    local look  = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z).Unit
                    local right = Vector3.new(cf.RightVector.X, 0, cf.RightVector.Z).Unit
                    dir = (look * -jsDir.Y + right * jsDir.X)
                    if dir.Magnitude > 0 then dir = dir.Unit end
                end
                if jsRising  then dir = dir + Vector3.new(0,1,0) end
                if jsSinking then dir = dir - Vector3.new(0,1,0) end
                if dir.Magnitude > 0 then dir = dir.Unit end
            else
                if UIS:IsKeyDown(Enum.KeyCode.W) then dir += cf.LookVector  end
                if UIS:IsKeyDown(Enum.KeyCode.S) then dir -= cf.LookVector  end
                if UIS:IsKeyDown(Enum.KeyCode.A) then dir -= cf.RightVector end
                if UIS:IsKeyDown(Enum.KeyCode.D) then dir += cf.RightVector end
                if UIS:IsKeyDown(Enum.KeyCode.Space)     then dir += Vector3.yAxis end
                if UIS:IsKeyDown(Enum.KeyCode.LeftShift) then dir -= Vector3.yAxis end
                if dir.Magnitude > 0 then dir = dir.Unit end
            end

            bodyVel.Velocity = dir * spd
            bodyGyro.CFrame  = cf
        end)
    end

    -- ── Noclip ────────────────────────────────────────────────────
    if flags.noclip and character then
        pcall(function()
            for _, p in ipairs(character:GetDescendants()) do
                if p:IsA("BasePart") then p.CanCollide = false end
            end
        end)
    end

    -- ── ESP ───────────────────────────────────────────────────────
    if flags.esp then
        pcall(function()
            local seen = {}
            for _, e in ipairs(enemies) do
                local root = e.char:FindFirstChild("HumanoidRootPart")
                if not root then continue end
                local pName = e.player.Name
                seen[pName] = true
                local bb = espBillboards[pName]
                if not bb or not bb.Parent then
                    bb = Instance.new("BillboardGui")
                    bb.Name         = "ESP_"..pName
                    bb.Size         = UDim2.new(0,140,0,46)
                    bb.StudsOffset  = Vector3.new(0,3.5,0)
                    bb.AlwaysOnTop  = true
                    bb.Parent       = root
                    local nl = Instance.new("TextLabel")
                    nl.Name              = "N"
                    nl.Size              = UDim2.new(1,0,0.6,0)
                    nl.BackgroundTransparency = 1
                    nl.TextColor3        = Color3.fromRGB(255,80,80)
                    nl.Font              = Enum.Font.GothamBold
                    nl.TextSize          = 14
                    nl.Text              = pName
                    nl.Parent            = bb
                    local dl = Instance.new("TextLabel")
                    dl.Name              = "D"
                    dl.Size              = UDim2.new(1,0,0.4,0)
                    dl.Position          = UDim2.new(0,0,0.6,0)
                    dl.BackgroundTransparency = 1
                    dl.Font              = Enum.Font.Gotham
                    dl.TextSize          = 11
                    dl.Text              = ""
                    dl.Parent            = bb
                    espBillboards[pName] = bb
                end
                if hrp then
                    local d = math.floor((root.Position-hrp.Position).Magnitude)
                    local dl = bb:FindFirstChild("D")
                    if dl then
                        dl.Text       = d.."m"
                        dl.TextColor3 = d<30 and Color3.fromRGB(255,80,80) or C.sub
                    end
                end
            end
            for name, bb in pairs(espBillboards) do
                if not seen[name] then
                    pcall(function() bb:Destroy() end)
                    espBillboards[name] = nil
                end
            end
        end)
    end

    -- ── Chams ─────────────────────────────────────────────────────
    if flags.chams then
        pcall(function()
            local seen = {}
            for _, e in ipairs(enemies) do
                local pName = e.player.Name
                seen[pName] = true
                if not chamBoxes[pName] or not chamBoxes[pName].Parent then
                    local box = Instance.new("SelectionBox")
                    box.Color3            = Color3.fromRGB(220,50,50)
                    box.LineThickness     = 0.04
                    box.SurfaceTransparency = 0.75
                    box.SurfaceColor3     = Color3.fromRGB(220,50,50)
                    box.Adornee           = e.char
                    box.Parent            = workspace
                    chamBoxes[pName]      = box
                end
            end
            for name, box in pairs(chamBoxes) do
                if not seen[name] then
                    pcall(function() box:Destroy() end)
                    chamBoxes[name] = nil
                end
            end
        end)
    end

    -- ── Spinbot ───────────────────────────────────────────────────
    if flags.spinbot and hrp then
        pcall(function()
            hrp.CFrame = hrp.CFrame * CFrame.Angles(0, math.rad(6), 0)
        end)
    end

    -- ── Kill Aura ─────────────────────────────────────────────────
    if flags.killAura and hrp then
        pcall(function()
            local r = sliders.killRadius
            for _, e in ipairs(enemies) do
                local er = e.char:FindFirstChild("HumanoidRootPart")
                if er and (er.Position-hrp.Position).Magnitude <= r then
                    pcall(function() e.humanoid:TakeDamage(math.huge) end)
                end
            end
        end)
    end

    -- ── Auto Collect ──────────────────────────────────────────────
    if flags.autoCollect and hrp then
        pcall(function()
            for _, obj in ipairs(workspace:GetDescendants()) do
                if obj:IsA("BasePart") and collectNames[obj.Name:lower()] then
                    hrp.CFrame = CFrame.new(obj.Position)
                    break
                end
            end
        end)
    end

    -- ── Speed enforce ─────────────────────────────────────────────
    if flags.speed and humanoid then
        pcall(function()
            if math.abs(humanoid.WalkSpeed - sliders.hackSpeed) > 0.5 then
                humanoid.WalkSpeed = sliders.hackSpeed
            end
        end)
    end

    -- ── Jump enforce ──────────────────────────────────────────────
    if flags.jump and humanoid then
        pcall(function()
            if math.abs(humanoid.JumpPower - sliders.jumpPower) > 0.5 then
                humanoid.JumpPower = sliders.jumpPower
            end
        end)
    end
end))

-- ═════════════════════════════════════════════════════════════════
--  SINGLE PERMANENT EVENT CONNECTIONS
-- ═════════════════════════════════════════════════════════════════
track(UIS.JumpRequest:Connect(function()
    if flags.infiniteJump then
        pcall(function() humanoid:ChangeState(Enum.HumanoidStateType.Jumping) end)
    end
end))

track(LP.Idled:Connect(function()
    if flags.antiAfk then
        pcall(function()
            local vu = Instance.new("VirtualUser")
            vu.Parent = game
            vu:CaptureController()
            vu:ClickButton2(Vector2.zero)
            vu:Destroy()
        end)
    end
end))

-- ═════════════════════════════════════════════════════════════════
--  CLEANUP
-- ═════════════════════════════════════════════════════════════════
_G.CheatCleanup = function()
    _G.CheatLoaded = false
    disconnectAll()
    disableFly()
    clearESP()
    clearChams()
    if fovCircle then pcall(function() fovCircle:Remove() end) end
    pcall(function()
        Lighting.Brightness = origBright
        Lighting.ClockTime  = origClock
    end)
    pcall(function() SG:Destroy() end)
end
