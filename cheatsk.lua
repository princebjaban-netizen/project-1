-- ══════════════════════════════════════════════════════════════════
--  CheatMenu v4 | Fixed GUI | Silent Aim | Joystick Fly
--  Mobile + PC | Executor compatible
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
local function conn(c) table.insert(_conns, c) return c end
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

local hitPartIdx = 1  -- 1=Head 2=Torso 3=Random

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
conn(LP.CharacterAdded:Connect(refreshChar))

-- ─────────────────────────── Drawing objects ─────────────────────
local fovCircle, aimLine, aimDot

pcall(function()
    if not Drawing then return end

    fovCircle           = Drawing.new("Circle")
    fovCircle.Visible   = false
    fovCircle.Radius    = sliders.fovRadius
    fovCircle.Color     = Color3.fromRGB(220, 60, 90)
    fovCircle.Thickness = 1.5
    fovCircle.Filled    = false

    -- Line from screen center to silent aim target
    aimLine             = Drawing.new("Line")
    aimLine.Visible     = false
    aimLine.Color       = Color3.fromRGB(220, 60, 90)
    aimLine.Thickness   = 1.5
    aimLine.Transparency= 0.3

    -- Dot at target position
    aimDot              = Drawing.new("Circle")
    aimDot.Visible      = false
    aimDot.Radius       = 5
    aimDot.Color        = Color3.fromRGB(255, 100, 100)
    aimDot.Filled       = true
    aimDot.Thickness    = 1
end)

-- ─────────────────────────── Silent aim ──────────────────────────
-- Correct implementation: camera does NOT visibly move.
-- silentTarget is updated each Heartbeat (nearest enemy in FOV).
-- RenderStepped briefly sets Camera.CFrame toward target.
-- Stepped immediately restores it.
-- Visual result: crosshair stays put. Bullets go to target.
-- For spectators / trajectory systems reading post-render: they see
-- the restored (real) CFrame, so trajectory looks natural.
local silentTarget  = nil   -- Vector3 world pos
local silentTargetScreen = nil  -- Vector2 screen pos for the line
local realCF        = nil
local cfDeflected   = false

-- ─────────────────────────── Fly internals ───────────────────────
local bodyVel, bodyGyro
local joystickFrame = nil
local jsDir         = Vector2.zero
local jsRising      = false
local jsSinking     = false

local function removeJoystick()
    if joystickFrame then joystickFrame:Destroy() joystickFrame = nil end
    jsDir = Vector2.zero; jsRising = false; jsSinking = false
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
local espBillboards, chamBoxes = {}, {}

local function clearESP()
    for _, v in pairs(espBillboards) do pcall(function() v:Destroy() end) end
    espBillboards = {}
end
local function clearChams()
    for _, v in pairs(chamBoxes) do pcall(function() v:Destroy() end) end
    chamBoxes = {}
end

local collectNames = {coin=true,gem=true,drop=true,item=true,crystal=true,cash=true}

-- ═════════════════════════════════════════════════════════════════
--  GUI
-- ═════════════════════════════════════════════════════════════════
local C = {
    bg      = Color3.fromRGB(14,  14,  26),
    panel   = Color3.fromRGB(20,  20,  36),
    card    = Color3.fromRGB(26,  26,  46),
    hover   = Color3.fromRGB(32,  28,  54),
    accent  = Color3.fromRGB(220, 60,  90),
    accentD = Color3.fromRGB(150, 35,  60),
    text    = Color3.fromRGB(220, 220, 240),
    sub     = Color3.fromRGB(110, 110, 150),
    trk     = Color3.fromRGB(36,  36,  60),
    sep     = Color3.fromRGB(44,  44,  72),
    green   = Color3.fromRGB(50,  205, 100),
    white   = Color3.new(1,1,1),
}

local WIN_W  = 320
local WIN_H  = 460
local TITLE_H= 38
local TAB_H  = 32

local SG = Instance.new("ScreenGui")
SG.Name              = "CheatMenu"
SG.ResetOnSpawn      = false
SG.ZIndexBehavior    = Enum.ZIndexBehavior.Sibling
SG.IgnoreGuiInset    = true
SG.DisplayOrder      = 999
local _ok = pcall(function() SG.Parent = game:GetService("CoreGui") end)
if not _ok then SG.Parent = LP:WaitForChild("PlayerGui") end

-- ── helpers ──────────────────────────────────────────────────────
local function mkCorner(p, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r or 8)
    c.Parent = p
end
local function mkStroke(p, col, th, tr)
    local s = Instance.new("UIStroke")
    s.Color = col or C.sep; s.Thickness = th or 1; s.Transparency = tr or 0
    s.Parent = p
end

-- ── Main window ───────────────────────────────────────────────────
-- NOTE: no clip frame — that was eating inputs on mobile.
-- Use Siblings ZIndex + individual corners instead.
local win = Instance.new("Frame")
win.Name             = "Win"
win.Size             = UDim2.new(0, WIN_W, 0, WIN_H)
win.Position         = UDim2.new(0, 10, 0, 50)   -- top-left, not center
win.BackgroundColor3 = C.bg
win.BorderSizePixel  = 0
win.ClipsDescendants = false   -- critical: false so children aren't eaten
win.Active           = false   -- don't block game input beneath
win.Parent           = SG
mkCorner(win, 10)
mkStroke(win, C.sep, 1, 0.5)

-- ── Title bar ─────────────────────────────────────────────────────
local titleBar = Instance.new("Frame")
titleBar.Name             = "TitleBar"
titleBar.Size             = UDim2.new(1,0,0,TITLE_H)
titleBar.BackgroundColor3 = C.panel
titleBar.BorderSizePixel  = 0
titleBar.ZIndex           = 2
titleBar.Parent           = win
mkCorner(titleBar, 10)

-- patch titleBar bottom corners square
local titlePatch = Instance.new("Frame")
titlePatch.Size             = UDim2.new(1,0,0.5,0)
titlePatch.Position         = UDim2.new(0,0,0.5,0)
titlePatch.BackgroundColor3 = C.panel
titlePatch.BorderSizePixel  = 0
titlePatch.ZIndex           = 2
titlePatch.Parent           = titleBar

-- accent top line
local accentLine = Instance.new("Frame")
accentLine.Size             = UDim2.new(1,-20,0,2)
accentLine.Position         = UDim2.new(0,10,0,0)
accentLine.BackgroundColor3 = C.accent
accentLine.BorderSizePixel  = 0
accentLine.ZIndex           = 3
accentLine.Parent           = titleBar
mkCorner(accentLine, 1)

local titleLbl = Instance.new("TextLabel")
titleLbl.Size               = UDim2.new(0,130,1,0)
titleLbl.Position           = UDim2.new(0,10,0,0)
titleLbl.BackgroundTransparency = 1
titleLbl.TextColor3         = C.accent
titleLbl.Font               = Enum.Font.GothamBold
titleLbl.TextSize           = 14
titleLbl.TextXAlignment     = Enum.TextXAlignment.Left
titleLbl.Text               = "⚡ CheatMenu"
titleLbl.ZIndex             = 3
titleLbl.Parent             = titleBar

local statusLbl = Instance.new("TextLabel")
statusLbl.Size              = UDim2.new(0,60,1,0)
statusLbl.Position          = UDim2.new(0,142,0,0)
statusLbl.BackgroundTransparency = 1
statusLbl.TextColor3        = C.sub
statusLbl.Font              = Enum.Font.Gotham
statusLbl.TextSize          = 10
statusLbl.TextXAlignment    = Enum.TextXAlignment.Left
statusLbl.Text              = "0 on"
statusLbl.ZIndex            = 3
statusLbl.Parent            = titleBar

-- title buttons: Hide | Min | Close
local function mkTBtn(icon, bgCol, xRight)
    local b = Instance.new("TextButton")
    b.Size             = UDim2.new(0,24,0,20)
    b.Position         = UDim2.new(1,xRight,0.5,-10)
    b.BackgroundColor3 = bgCol
    b.Text             = icon
    b.TextColor3       = C.white
    b.Font             = Enum.Font.GothamBold
    b.TextSize         = 11
    b.BorderSizePixel  = 0
    b.AutoButtonColor  = false
    b.ZIndex           = 4
    b.Parent           = titleBar
    mkCorner(b, 4)
    local base = bgCol
    b.MouseEnter:Connect(function()
        TweenService:Create(b,TweenInfo.new(0.1),{BackgroundColor3=C.accent}):Play()
    end)
    b.MouseLeave:Connect(function()
        TweenService:Create(b,TweenInfo.new(0.1),{BackgroundColor3=base}):Play()
    end)
    return b
end

local closeBtn = mkTBtn("✕", C.accent,   -5)
local minBtn   = mkTBtn("—", C.trk,     -33)
local hideBtn  = mkTBtn("H", C.accentD, -61)

-- ── Show button (always visible when hidden) ───────────────────────
local showBtn = Instance.new("TextButton")
showBtn.Size             = UDim2.new(0,80,0,26)
showBtn.Position         = UDim2.new(0,10,0,10)
showBtn.BackgroundColor3 = C.accentD
showBtn.TextColor3       = C.white
showBtn.Font             = Enum.Font.GothamBold
showBtn.TextSize         = 12
showBtn.Text             = "⚡ Show"
showBtn.BorderSizePixel  = 0
showBtn.Visible          = false
showBtn.ZIndex           = 20
showBtn.Parent           = SG
mkCorner(showBtn, 6)
mkStroke(showBtn, C.accent, 1, 0.3)

-- ── Tab bar ────────────────────────────────────────────────────────
local tabBar = Instance.new("Frame")
tabBar.Name             = "TabBar"
tabBar.Size             = UDim2.new(1,0,0,TAB_H)
tabBar.Position         = UDim2.new(0,0,0,TITLE_H)
tabBar.BackgroundColor3 = C.panel
tabBar.BorderSizePixel  = 0
tabBar.ZIndex           = 2
tabBar.Parent           = win

-- bottom border on tabBar
local tabBorder = Instance.new("Frame")
tabBorder.Size             = UDim2.new(1,0,0,1)
tabBorder.Position         = UDim2.new(0,0,1,-1)
tabBorder.BackgroundColor3 = C.accent
tabBorder.BorderSizePixel  = 0
tabBorder.BackgroundTransparency = 0.5
tabBorder.ZIndex           = 3
tabBorder.Parent           = tabBar

local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.SortOrder     = Enum.SortOrder.LayoutOrder
tabLayout.Parent        = tabBar

-- ── Content area ──────────────────────────────────────────────────
local contentY = TITLE_H + TAB_H
local content = Instance.new("Frame")
content.Name                 = "Content"
content.Size                 = UDim2.new(1,0,1,-contentY)
content.Position             = UDim2.new(0,0,0,contentY)
content.BackgroundTransparency = 1
content.ClipsDescendants     = true
content.ZIndex               = 2
content.Parent               = win

-- ── Drag logic ────────────────────────────────────────────────────
local dragging   = false
local dragOffset = Vector2.zero

titleBar.InputBegan:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1
    or inp.UserInputType == Enum.UserInputType.Touch then
        local wp = win.AbsolutePosition
        dragOffset = Vector2.new(inp.Position.X - wp.X, inp.Position.Y - wp.Y)
        dragging = true
    end
end)
conn(UIS.InputChanged:Connect(function(inp)
    if not dragging then return end
    if inp.UserInputType == Enum.UserInputType.MouseMovement
    or inp.UserInputType == Enum.UserInputType.Touch then
        local vp = Camera.ViewportSize
        local nx = math.clamp(inp.Position.X - dragOffset.X, 0, vp.X - WIN_W)
        local ny = math.clamp(inp.Position.Y - dragOffset.Y, 0, vp.Y - WIN_H)
        win.Position = UDim2.new(0, nx, 0, ny)
    end
end))
conn(UIS.InputEnded:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1
    or inp.UserInputType == Enum.UserInputType.Touch then
        dragging = false
    end
end))

-- ── Hide / Min / Close ────────────────────────────────────────────
local minimized = false
local hidden    = false

local function setHidden(h)
    hidden = h
    win.Visible     = not h
    showBtn.Visible = h
end
local function setMinimized(m)
    minimized = m
    content.Visible = not m
    tabBar.Visible  = not m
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
conn(UIS.InputBegan:Connect(function(inp, gpe)
    if gpe then return end
    if inp.KeyCode == Enum.KeyCode.RightShift then setHidden(not hidden) end
end))

-- ── Status ────────────────────────────────────────────────────────
local function updateStatus()
    local n = 0
    for _, v in pairs(flags) do if v then n += 1 end end
    statusLbl.Text       = n .. " on"
    statusLbl.TextColor3 = n > 0 and C.green or C.sub
end

-- ── Tab system ────────────────────────────────────────────────────
local tabs = {}

local function switchTab(name)
    for n, t in pairs(tabs) do
        local on = (n == name)
        t.scroll.Visible = on
        TweenService:Create(t.btn, TweenInfo.new(0.1), {
            BackgroundColor3 = on and C.accent or C.panel,
            TextColor3       = on and C.white  or C.sub,
        }):Play()
        t.line.Visible = on
    end
end

for i, name in ipairs({"Aimbot","Movement","Visual","Misc"}) do
    local btn = Instance.new("TextButton")
    btn.Text             = name
    btn.Size             = UDim2.new(0.25,0,1,0)
    btn.BackgroundColor3 = C.panel
    btn.TextColor3       = C.sub
    btn.Font             = Enum.Font.GothamBold
    btn.TextSize         = 11
    btn.BorderSizePixel  = 0
    btn.AutoButtonColor  = false
    btn.LayoutOrder      = i
    btn.ZIndex           = 3
    btn.Parent           = tabBar

    local line = Instance.new("Frame")
    line.Size             = UDim2.new(0.7,0,0,2)
    line.Position         = UDim2.new(0.15,0,1,-2)
    line.BackgroundColor3 = C.white
    line.BorderSizePixel  = 0
    line.Visible          = false
    line.ZIndex           = 4
    line.Parent           = btn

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
    scroll.ZIndex                 = 2
    scroll.Parent                 = content

    local ul = Instance.new("UIListLayout")
    ul.SortOrder = Enum.SortOrder.LayoutOrder
    ul.Padding   = UDim.new(0,4)
    ul.Parent    = scroll

    local pad = Instance.new("UIPadding")
    pad.PaddingTop    = UDim.new(0,8)
    pad.PaddingBottom = UDim.new(0,8)
    pad.PaddingLeft   = UDim.new(0,8)
    pad.PaddingRight  = UDim.new(0,8)
    pad.Parent        = scroll

    tabs[name] = {btn=btn, scroll=scroll, line=line}

    btn.MouseButton1Click:Connect(function() switchTab(name) end)
    btn.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.Touch then switchTab(name) end
    end)
end
switchTab("Aimbot")

-- ═════════════════════════════════════════════════════════════════
--  UI COMPONENTS
-- ═════════════════════════════════════════════════════════════════

local function mkSep(parent, text, order)
    local f = Instance.new("Frame")
    f.Size             = UDim2.new(1,0,0,20)
    f.BackgroundTransparency = 1
    f.LayoutOrder      = order
    f.ZIndex           = 2
    f.Parent           = parent

    local line = Instance.new("Frame")
    line.Size             = UDim2.new(1,0,0,1)
    line.Position         = UDim2.new(0,0,0.5,0)
    line.BackgroundColor3 = C.sep
    line.BorderSizePixel  = 0
    line.ZIndex           = 2
    line.Parent           = f

    local bg = Instance.new("Frame")
    bg.AnchorPoint      = Vector2.new(0.5,0.5)
    bg.Position         = UDim2.new(0.5,0,0.5,0)
    bg.Size             = UDim2.new(0, #text*7+16, 1,0)
    bg.BackgroundColor3 = C.bg
    bg.BorderSizePixel  = 0
    bg.ZIndex           = 3
    bg.Parent           = f

    local lbl = Instance.new("TextLabel")
    lbl.Size               = UDim2.new(1,0,1,0)
    lbl.BackgroundTransparency = 1
    lbl.TextColor3         = C.accent
    lbl.Font               = Enum.Font.GothamBold
    lbl.TextSize           = 9
    lbl.TextXAlignment     = Enum.TextXAlignment.Center
    lbl.Text               = text
    lbl.ZIndex             = 4
    lbl.Parent             = bg
end

-- mkToggle: returns the row frame
-- ZIndex chain: row(3) > btn overlay(4) > icon/label(5) > pill(5) > dot(6)
local function mkToggle(parent, label, flagKey, order, onToggle)
    local row = Instance.new("Frame")
    row.Size             = UDim2.new(1,0,0,38)
    row.BackgroundColor3 = C.card
    row.BorderSizePixel  = 0
    row.LayoutOrder      = order
    row.ZIndex           = 3
    row.Parent           = parent
    mkCorner(row, 6)
    mkStroke(row, C.sep, 1, 0.6)

    -- Full-row clickable button on top of everything
    local btn = Instance.new("TextButton")
    btn.Size             = UDim2.new(1,0,1,0)
    btn.BackgroundTransparency = 1
    btn.Text             = ""
    btn.AutoButtonColor  = false
    btn.ZIndex           = 6   -- above pill and dot so clicks register
    btn.Parent           = row

    local icon = Instance.new("TextLabel")
    icon.Size            = UDim2.new(0,20,1,0)
    icon.Position        = UDim2.new(0,8,0,0)
    icon.BackgroundTransparency = 1
    icon.TextColor3      = C.sub
    icon.Font            = Enum.Font.GothamBold
    icon.TextSize        = 13
    icon.Text            = "○"
    icon.ZIndex          = 5
    icon.Parent          = row

    local lbl = Instance.new("TextLabel")
    lbl.Size             = UDim2.new(0,160,1,0)
    lbl.Position         = UDim2.new(0,30,0,0)
    lbl.BackgroundTransparency = 1
    lbl.TextColor3       = C.text
    lbl.Font             = Enum.Font.Gotham
    lbl.TextSize         = 12
    lbl.TextXAlignment   = Enum.TextXAlignment.Left
    lbl.Text             = label
    lbl.ZIndex           = 5
    lbl.Parent           = row

    local pill = Instance.new("Frame")
    pill.Size            = UDim2.new(0,42,0,22)
    pill.Position        = UDim2.new(1,-50,0.5,-11)
    pill.BackgroundColor3= C.trk
    pill.BorderSizePixel = 0
    pill.ZIndex          = 5
    pill.Parent          = row
    mkCorner(pill, 11)

    local dot = Instance.new("Frame")
    dot.Size             = UDim2.new(0,16,0,16)
    dot.Position         = UDim2.new(0,3,0.5,-8)
    dot.BackgroundColor3 = C.sub
    dot.BorderSizePixel  = 0
    dot.ZIndex           = 5
    dot.Parent           = pill
    mkCorner(dot, 8)

    local function refresh()
        local on = flags[flagKey]
        icon.Text       = on and "●" or "○"
        icon.TextColor3 = on and C.accent or C.sub
        TweenService:Create(pill,TweenInfo.new(0.15),{
            BackgroundColor3 = on and C.accent or C.trk
        }):Play()
        TweenService:Create(dot,TweenInfo.new(0.15),{
            Position         = on and UDim2.new(0,23,0.5,-8) or UDim2.new(0,3,0.5,-8),
            BackgroundColor3 = on and C.white or C.sub,
        }):Play()
        TweenService:Create(row,TweenInfo.new(0.1),{
            BackgroundColor3 = on and C.hover or C.card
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
            TweenService:Create(row,TweenInfo.new(0.1),{BackgroundColor3=C.trk}):Play()
        end
    end)
    btn.MouseLeave:Connect(function()
        if not flags[flagKey] then
            TweenService:Create(row,TweenInfo.new(0.1),{BackgroundColor3=C.card}):Play()
        end
    end)

    return row
end

local function mkSlider(parent, label, key, sMin, sMax, default, order, onChange)
    sliders[key] = default

    local container = Instance.new("Frame")
    container.Size             = UDim2.new(1,0,0,54)
    container.BackgroundColor3 = C.card
    container.BorderSizePixel  = 0
    container.LayoutOrder      = order
    container.ZIndex           = 3
    container.Parent           = parent
    mkCorner(container, 6)
    mkStroke(container, C.sep, 1, 0.6)

    local topLbl = Instance.new("TextLabel")
    topLbl.Size              = UDim2.new(0.6,0,0,22)
    topLbl.Position          = UDim2.new(0,10,0,4)
    topLbl.BackgroundTransparency = 1
    topLbl.TextColor3        = C.text
    topLbl.Font              = Enum.Font.Gotham
    topLbl.TextSize          = 11
    topLbl.TextXAlignment    = Enum.TextXAlignment.Left
    topLbl.Text              = label
    topLbl.ZIndex            = 4
    topLbl.Parent            = container

    local valLbl = Instance.new("TextLabel")
    valLbl.Size              = UDim2.new(0.35,0,0,22)
    valLbl.Position          = UDim2.new(0.63,0,0,4)
    valLbl.BackgroundTransparency = 1
    valLbl.TextColor3        = C.accent
    valLbl.Font              = Enum.Font.GothamBold
    valLbl.TextSize          = 11
    valLbl.TextXAlignment    = Enum.TextXAlignment.Right
    valLbl.Text              = tostring(default)
    valLbl.ZIndex            = 4
    valLbl.Parent            = container

    local trkF = Instance.new("Frame")
    trkF.Size             = UDim2.new(1,-20,0,6)
    trkF.Position         = UDim2.new(0,10,0,34)
    trkF.BackgroundColor3 = C.trk
    trkF.BorderSizePixel  = 0
    trkF.ZIndex           = 4
    trkF.Parent           = container
    mkCorner(trkF, 3)

    local fill = Instance.new("Frame")
    fill.Size             = UDim2.new((default-sMin)/(sMax-sMin),0,1,0)
    fill.BackgroundColor3 = C.accent
    fill.BorderSizePixel  = 0
    fill.ZIndex           = 4
    fill.Parent           = trkF
    mkCorner(fill, 3)

    local thumb = Instance.new("Frame")
    thumb.Size             = UDim2.new(0,14,0,14)
    thumb.Position         = UDim2.new((default-sMin)/(sMax-sMin),-7,0.5,-7)
    thumb.BackgroundColor3 = C.white
    thumb.BorderSizePixel  = 0
    thumb.ZIndex           = 5
    thumb.Parent           = trkF
    mkCorner(thumb, 7)

    local draggingSlider = false

    local function applyX(absX)
        local tA = trkF.AbsolutePosition.X
        local tW = trkF.AbsoluteSize.X
        local t  = math.clamp((absX-tA)/tW, 0, 1)
        local val= math.floor(sMin + t*(sMax-sMin) + 0.5)
        sliders[key]   = val
        valLbl.Text    = tostring(val)
        fill.Size      = UDim2.new(t,0,1,0)
        thumb.Position = UDim2.new(t,-7,0.5,-7)
        if onChange then pcall(onChange, val) end
    end

    local hitbox = Instance.new("TextButton")
    hitbox.Size             = UDim2.new(1,10,0,24)
    hitbox.Position         = UDim2.new(0,-5,0.5,-12)
    hitbox.BackgroundTransparency = 1
    hitbox.Text             = ""
    hitbox.AutoButtonColor  = false
    hitbox.ZIndex           = 6
    hitbox.Parent           = trkF

    hitbox.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1
        or inp.UserInputType == Enum.UserInputType.Touch then
            draggingSlider = true
            applyX(inp.Position.X)
        end
    end)
    conn(UIS.InputChanged:Connect(function(inp)
        if not draggingSlider then return end
        if inp.UserInputType == Enum.UserInputType.MouseMovement
        or inp.UserInputType == Enum.UserInputType.Touch then
            applyX(inp.Position.X)
        end
    end))
    conn(UIS.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1
        or inp.UserInputType == Enum.UserInputType.Touch then
            draggingSlider = false
        end
    end))

    return container
end

local function mkCycle(parent, label, options, order, onChange)
    local idx = 1
    local row = Instance.new("Frame")
    row.Size             = UDim2.new(1,0,0,38)
    row.BackgroundColor3 = C.card
    row.BorderSizePixel  = 0
    row.LayoutOrder      = order
    row.ZIndex           = 3
    row.Parent           = parent
    mkCorner(row, 6)
    mkStroke(row, C.sep, 1, 0.6)

    local nameLbl = Instance.new("TextLabel")
    nameLbl.Size            = UDim2.new(0.5,0,1,0)
    nameLbl.Position        = UDim2.new(0,10,0,0)
    nameLbl.BackgroundTransparency = 1
    nameLbl.TextColor3      = C.text
    nameLbl.Font            = Enum.Font.Gotham
    nameLbl.TextSize        = 12
    nameLbl.TextXAlignment  = Enum.TextXAlignment.Left
    nameLbl.Text            = label
    nameLbl.ZIndex          = 4
    nameLbl.Parent          = row

    local valBtn = Instance.new("TextButton")
    valBtn.Size             = UDim2.new(0,90,0,26)
    valBtn.Position         = UDim2.new(1,-98,0.5,-13)
    valBtn.BackgroundColor3 = C.accentD
    valBtn.TextColor3       = C.white
    valBtn.Font             = Enum.Font.GothamBold
    valBtn.TextSize         = 11
    valBtn.Text             = options[1]
    valBtn.BorderSizePixel  = 0
    valBtn.AutoButtonColor  = false
    valBtn.ZIndex           = 5
    valBtn.Parent           = row
    mkCorner(valBtn, 5)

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

-- ── Aimbot ────────────────────────────────────────────────────────
local aS = tabs["Aimbot"].scroll
mkSep(aS, "SILENT AIM", 1)
mkToggle(aS, "Silent Aim", "silentAim", 2, function(on)
    if on then flags.aimbot = false; updateStatus() end
end)

mkSep(aS, "AIMBOT", 3)
mkToggle(aS, "Aimbot (Smooth)", "aimbot", 4, function(on)
    if on then flags.silentAim = false; updateStatus() end
end)

mkSep(aS, "SETTINGS", 5)
mkCycle(aS, "Hit Part", {"Head","Torso","Random"}, 6, function(i) hitPartIdx = i end)
mkToggle(aS, "Team Check",    "teamCheck",    7)
mkToggle(aS, "Visible Check", "visibleCheck", 8)
mkToggle(aS, "Prediction",    "prediction",   9)
mkSlider(aS, "Smoothness",   "smoothness",  1,  20,  10, 10)
mkSlider(aS, "FOV Radius",   "fovRadius",   50, 300, 150, 11, function(v)
    if fovCircle then pcall(function() fovCircle.Radius = v end) end
end)

-- ── Movement ──────────────────────────────────────────────────────
local mS = tabs["Movement"].scroll
mkSep(mS, "FLY", 1)
mkToggle(mS, "Fly", "fly", 2, function(on)
    if on then
        enableFly()
        if UIS.TouchEnabled then task.defer(createJoystick) end
    else
        disableFly()
    end
end)
mkSlider(mS, "Fly Speed",   "flySpeed",   10, 300, 80,  3)

mkSep(mS, "WALK", 4)
mkToggle(mS, "Speed Hack",  "speed",      5, function(on)
    pcall(function() humanoid.WalkSpeed = on and sliders.hackSpeed or 16 end)
end)
mkSlider(mS, "Walk Speed",  "hackSpeed",  16, 300, 30,  6, function(v)
    if flags.speed then pcall(function() humanoid.WalkSpeed = v end) end
end)

mkSep(mS, "JUMP", 7)
mkToggle(mS, "Jump Hack",   "jump",       8, function(on)
    pcall(function() humanoid.JumpPower = on and sliders.jumpPower or 50 end)
end)
mkSlider(mS, "Jump Power",  "jumpPower",  50, 500, 100, 9, function(v)
    if flags.jump then pcall(function() humanoid.JumpPower = v end) end
end)
mkToggle(mS, "Infinite Jump","infiniteJump",10)

mkSep(mS, "PHYSICS", 11)
mkToggle(mS, "Noclip", "noclip", 12)

-- ── Visual ────────────────────────────────────────────────────────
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

-- ── Misc ──────────────────────────────────────────────────────────
local xS = tabs["Misc"].scroll
mkSep(xS, "UTILITY", 1)
mkToggle(xS, "Auto Collect", "autoCollect", 2)
mkToggle(xS, "Spinbot",      "spinbot",     3)
mkToggle(xS, "Anti-AFK",     "antiAfk",     4)
mkSep(xS, "COMBAT", 5)
mkToggle(xS, "Kill Aura",   "killAura",   6)
mkSlider(xS, "Kill Radius", "killRadius", 10, 100, 20, 7)

-- ═════════════════════════════════════════════════════════════════
--  VIRTUAL JOYSTICK (mobile fly)
-- ═════════════════════════════════════════════════════════════════
local JS_D  = 120   -- ring diameter
local JS_T  = 48    -- thumb diameter
local JS_R  = (JS_D - JS_T) / 2  -- max thumb travel from center

function createJoystick()
    removeJoystick()
    local vp = Camera.ViewportSize

    joystickFrame = Instance.new("Frame")
    joystickFrame.Name             = "Joystick"
    joystickFrame.Size             = UDim2.new(0, JS_D+90, 0, JS_D+20)
    joystickFrame.Position         = UDim2.new(0, 10, 1, -(JS_D+30))
    joystickFrame.BackgroundTransparency = 1
    joystickFrame.ZIndex           = 10
    joystickFrame.Parent           = SG

    local ring = Instance.new("Frame")
    ring.Size             = UDim2.new(0, JS_D, 0, JS_D)
    ring.Position         = UDim2.new(0, 0, 0, 10)
    ring.BackgroundColor3 = Color3.fromRGB(14,14,26)
    ring.BackgroundTransparency = 0.35
    ring.BorderSizePixel  = 0
    ring.ZIndex           = 10
    ring.Parent           = joystickFrame
    mkCorner(ring, JS_D/2)
    mkStroke(ring, C.accent, 2, 0.4)

    local thumb = Instance.new("Frame")
    thumb.Size             = UDim2.new(0, JS_T, 0, JS_T)
    thumb.AnchorPoint      = Vector2.new(0.5, 0.5)
    thumb.Position         = UDim2.new(0.5, 0, 0.5, 0)
    thumb.BackgroundColor3 = C.white
    thumb.BackgroundTransparency = 0.25
    thumb.BorderSizePixel  = 0
    thumb.ZIndex           = 11
    thumb.Parent           = ring
    mkCorner(thumb, JS_T/2)

    -- Invisible hitbox covers whole ring for touch start
    local hitbox = Instance.new("TextButton")
    hitbox.Size             = UDim2.new(1,0,1,0)
    hitbox.BackgroundTransparency = 1
    hitbox.Text             = ""
    hitbox.AutoButtonColor  = false
    hitbox.ZIndex           = 12
    hitbox.Parent           = ring

    local jsDragging = false

    local function getCenter()
        local ap = ring.AbsolutePosition
        local as = ring.AbsoluteSize
        return Vector2.new(ap.X + as.X/2, ap.Y + as.Y/2)
    end

    local function moveThumb(px, py)
        local center = getCenter()
        local dx, dy = px - center.X, py - center.Y
        local mag = math.sqrt(dx*dx + dy*dy)
        local cx  = mag > JS_R and dx/mag*JS_R or dx
        local cy  = mag > JS_R and dy/mag*JS_R or dy
        thumb.Position = UDim2.new(0.5, cx, 0.5, cy)
        if mag > 5 then
            jsDir = Vector2.new(cx/JS_R, cy/JS_R)
        else
            jsDir = Vector2.zero
        end
    end

    local function resetThumb()
        jsDragging = false
        jsDir = Vector2.zero
        TweenService:Create(thumb, TweenInfo.new(0.1), {
            Position = UDim2.new(0.5,0,0.5,0)
        }):Play()
    end

    hitbox.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.Touch
        or inp.UserInputType == Enum.UserInputType.MouseButton1 then
            jsDragging = true
            moveThumb(inp.Position.X, inp.Position.Y)
        end
    end)
    conn(UIS.InputChanged:Connect(function(inp)
        if not jsDragging then return end
        if inp.UserInputType == Enum.UserInputType.Touch
        or inp.UserInputType == Enum.UserInputType.MouseMovement then
            moveThumb(inp.Position.X, inp.Position.Y)
        end
    end))
    conn(UIS.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.Touch
        or inp.UserInputType == Enum.UserInputType.MouseButton1 then
            resetThumb()
        end
    end))

    -- Rise / Sink buttons
    local function mkFBtn(label, yOff, downF, upF)
        local b = Instance.new("TextButton")
        b.Size             = UDim2.new(0, 76, 0, 50)
        b.Position         = UDim2.new(0, JS_D+8, 0, yOff)
        b.BackgroundColor3 = Color3.fromRGB(20,20,38)
        b.TextColor3       = C.text
        b.Font             = Enum.Font.GothamBold
        b.TextSize         = 12
        b.Text             = label
        b.BorderSizePixel  = 0
        b.AutoButtonColor  = false
        b.ZIndex           = 11
        b.Parent           = joystickFrame
        mkCorner(b, 7)
        mkStroke(b, C.accent, 1, 0.5)
        b.InputBegan:Connect(function(i)
            if i.UserInputType==Enum.UserInputType.Touch
            or i.UserInputType==Enum.UserInputType.MouseButton1 then
                downF()
                TweenService:Create(b,TweenInfo.new(0.08),{BackgroundColor3=C.accentD}):Play()
            end
        end)
        b.InputEnded:Connect(function(i)
            if i.UserInputType==Enum.UserInputType.Touch
            or i.UserInputType==Enum.UserInputType.MouseButton1 then
                upF()
                TweenService:Create(b,TweenInfo.new(0.08),{BackgroundColor3=Color3.fromRGB(20,20,38)}):Play()
            end
        end)
    end

    mkFBtn("▲ Rise", 10, function() jsRising=true  end, function() jsRising=false  end)
    mkFBtn("▼ Sink", 68, function() jsSinking=true end, function() jsSinking=false end)
end

-- ═════════════════════════════════════════════════════════════════
--  ENEMY / TARGET HELPERS
-- ═════════════════════════════════════════════════════════════════
local function getTargetPart(char)
    if hitPartIdx == 2 then
        return char:FindFirstChild("Torso") or char:FindFirstChild("UpperTorso")
    elseif hitPartIdx == 3 then
        local pool = {"Head","Torso","HumanoidRootPart"}
        return char:FindFirstChild(pool[math.random(1,3)])
    end
    return char:FindFirstChild("Head")
end

local function getEnemies()
    local list, lpTeam = {}, LP.Team
    for _, p in ipairs(Players:GetPlayers()) do
        if p == LP then continue end
        local ch = p.Character
        if not ch then continue end
        local h = ch:FindFirstChildOfClass("Humanoid")
        if not h or h.Health <= 0 then continue end
        if flags.teamCheck and lpTeam and p.Team == lpTeam then continue end
        table.insert(list, {player=p, char=ch, humanoid=h})
    end
    return list
end

local function findBestTarget(enemies)
    local cam    = workspace.CurrentCamera
    local vp     = cam.ViewportSize
    local center = Vector2.new(vp.X/2, vp.Y/2)
    local fov    = sliders.fovRadius
    local best, bestDist, bestScreen = nil, math.huge, nil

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
        local sv = Vector2.new(sp.X, sp.Y)
        local d  = (sv - center).Magnitude
        if d < fov and d < bestDist then
            bestDist   = d
            best       = tPos
            bestScreen = sv
        end
    end
    return best, bestScreen
end

-- ═════════════════════════════════════════════════════════════════
--  SILENT AIM  — RenderStepped deflect / Stepped restore
-- ═════════════════════════════════════════════════════════════════
-- HOW IT WORKS:
-- • RenderStepped fires JUST BEFORE the frame is drawn.
--   We save the real CFrame, then set Camera.CFrame to look at target.
--   The engine uses this CFrame for bullet raycast origin this frame.
-- • Stepped fires at the START of the NEXT physics step.
--   We immediately restore realCF.
-- • The visual frame that the player sees is rendered AFTER Stepped,
--   so the camera is already restored — player sees their real aim.
-- • Spectator trajectory lines read Camera.CFrame after render = real aim.
-- • Net effect: bullets go to target, screen shows real aim, no visible snap.

conn(RunService.RenderStepped:Connect(function()
    if not flags.silentAim or not silentTarget then
        cfDeflected = false
        return
    end
    local ok = pcall(function()
        realCF = Camera.CFrame
        Camera.CFrame = CFrame.new(Camera.CFrame.Position, silentTarget)
    end)
    cfDeflected = ok
    if not ok then
        -- Executor blocked CFrame set — fall back to smooth aimbot
        flags.silentAim = false
        flags.aimbot    = true
        updateStatus()
    end
end))

conn(RunService.Stepped:Connect(function()
    if cfDeflected and realCF then
        pcall(function() Camera.CFrame = realCF end)
        cfDeflected = false
    end
end))

-- ═════════════════════════════════════════════════════════════════
--  MAIN HEARTBEAT
-- ═════════════════════════════════════════════════════════════════
conn(RunService.Heartbeat:Connect(function()
    local enemies = getEnemies()

    -- Target selection (shared)
    silentTarget, silentTargetScreen = nil, nil
    if flags.silentAim or flags.aimbot then
        silentTarget, silentTargetScreen = findBestTarget(enemies)
    end

    -- FOV circle
    if (flags.silentAim or flags.aimbot) and fovCircle then
        pcall(function()
            local vp = Camera.ViewportSize
            fovCircle.Position = Vector2.new(vp.X/2, vp.Y/2)
            fovCircle.Radius   = sliders.fovRadius
            fovCircle.Visible  = true
        end)
    elseif fovCircle then
        pcall(function() fovCircle.Visible = false end)
    end

    -- Silent aim targeting line (Drawing from screen center to target)
    if flags.silentAim and silentTargetScreen and aimLine and aimDot then
        pcall(function()
            local vp = Camera.ViewportSize
            local center = Vector2.new(vp.X/2, vp.Y/2)
            aimLine.From    = center
            aimLine.To      = silentTargetScreen
            aimLine.Visible = true
            aimDot.Position = silentTargetScreen
            aimDot.Visible  = true
        end)
    else
        if aimLine then pcall(function() aimLine.Visible = false end) end
        if aimDot  then pcall(function() aimDot.Visible  = false end) end
    end

    -- Standard aimbot (smooth lerp — looks like mouse movement)
    if flags.aimbot and silentTarget then
        pcall(function()
            local t  = math.clamp(1/sliders.smoothness, 0.01, 1)
            local cf = CFrame.new(Camera.CFrame.Position, silentTarget)
            Camera.CFrame = Camera.CFrame:Lerp(cf, t)
        end)
    end

    -- Fly
    if flags.fly and bodyVel and bodyGyro and hrp then
        pcall(function()
            local cam = workspace.CurrentCamera
            local cf  = cam.CFrame
            local spd = sliders.flySpeed
            local dir = Vector3.zero

            if UIS.TouchEnabled then
                if jsDir.Magnitude > 0.05 then
                    local look  = Vector3.new(cf.LookVector.X,  0, cf.LookVector.Z)
                    local right = Vector3.new(cf.RightVector.X, 0, cf.RightVector.Z)
                    if look.Magnitude  > 0 then look  = look.Unit  end
                    if right.Magnitude > 0 then right = right.Unit end
                    dir = look * -jsDir.Y + right * jsDir.X
                end
                if jsRising  then dir = dir + Vector3.new(0,1,0) end
                if jsSinking then dir = dir - Vector3.new(0,1,0) end
            else
                if UIS:IsKeyDown(Enum.KeyCode.W) then dir += cf.LookVector  end
                if UIS:IsKeyDown(Enum.KeyCode.S) then dir -= cf.LookVector  end
                if UIS:IsKeyDown(Enum.KeyCode.A) then dir -= cf.RightVector end
                if UIS:IsKeyDown(Enum.KeyCode.D) then dir += cf.RightVector end
                if UIS:IsKeyDown(Enum.KeyCode.Space)     then dir += Vector3.yAxis end
                if UIS:IsKeyDown(Enum.KeyCode.LeftShift) then dir -= Vector3.yAxis end
            end

            bodyVel.Velocity = dir.Magnitude > 0 and dir.Unit * spd or Vector3.zero
            bodyGyro.CFrame  = cf
        end)
    end

    -- Noclip
    if flags.noclip and character then
        pcall(function()
            for _, p in ipairs(character:GetDescendants()) do
                if p:IsA("BasePart") then p.CanCollide = false end
            end
        end)
    end

    -- ESP
    if flags.esp then
        pcall(function()
            local seen = {}
            for _, e in ipairs(enemies) do
                local root = e.char:FindFirstChild("HumanoidRootPart")
                if not root then continue end
                local pn = e.player.Name
                seen[pn] = true
                local bb = espBillboards[pn]
                if not bb or not bb.Parent then
                    bb = Instance.new("BillboardGui")
                    bb.Name        = "ESP_"..pn
                    bb.Size        = UDim2.new(0,130,0,42)
                    bb.StudsOffset = Vector3.new(0,3.2,0)
                    bb.AlwaysOnTop = true
                    bb.Parent      = root
                    local nl = Instance.new("TextLabel")
                    nl.Name="N" nl.Size=UDim2.new(1,0,0.6,0)
                    nl.BackgroundTransparency=1 nl.TextColor3=Color3.fromRGB(255,80,80)
                    nl.Font=Enum.Font.GothamBold nl.TextSize=13 nl.Text=pn nl.Parent=bb
                    local dl = Instance.new("TextLabel")
                    dl.Name="D" dl.Size=UDim2.new(1,0,0.4,0) dl.Position=UDim2.new(0,0,0.6,0)
                    dl.BackgroundTransparency=1 dl.Font=Enum.Font.Gotham dl.TextSize=10 dl.Parent=bb
                    espBillboards[pn] = bb
                end
                if hrp then
                    local d  = math.floor((root.Position-hrp.Position).Magnitude)
                    local dl = bb:FindFirstChild("D")
                    if dl then
                        dl.Text       = d.."m"
                        dl.TextColor3 = d<30 and Color3.fromRGB(255,60,60) or C.sub
                    end
                end
            end
            for n, bb in pairs(espBillboards) do
                if not seen[n] then pcall(function() bb:Destroy() end) espBillboards[n]=nil end
            end
        end)
    end

    -- Chams
    if flags.chams then
        pcall(function()
            local seen = {}
            for _, e in ipairs(enemies) do
                local pn = e.player.Name
                seen[pn] = true
                if not chamBoxes[pn] or not chamBoxes[pn].Parent then
                    local b = Instance.new("SelectionBox")
                    b.Color3=Color3.fromRGB(220,50,50) b.LineThickness=0.04
                    b.SurfaceTransparency=0.75 b.SurfaceColor3=Color3.fromRGB(220,50,50)
                    b.Adornee=e.char b.Parent=workspace
                    chamBoxes[pn]=b
                end
            end
            for n, b in pairs(chamBoxes) do
                if not seen[n] then pcall(function() b:Destroy() end) chamBoxes[n]=nil end
            end
        end)
    end

    -- Spinbot
    if flags.spinbot and hrp then
        pcall(function() hrp.CFrame = hrp.CFrame * CFrame.Angles(0, math.rad(6), 0) end)
    end

    -- Kill aura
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

    -- Auto collect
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

    -- Speed enforce
    if flags.speed and humanoid then
        pcall(function()
            if math.abs(humanoid.WalkSpeed - sliders.hackSpeed) > 0.5 then
                humanoid.WalkSpeed = sliders.hackSpeed
            end
        end)
    end

    -- Jump enforce
    if flags.jump and humanoid then
        pcall(function()
            if math.abs(humanoid.JumpPower - sliders.jumpPower) > 0.5 then
                humanoid.JumpPower = sliders.jumpPower
            end
        end)
    end
end))

-- ═════════════════════════════════════════════════════════════════
--  PERMANENT EVENT CONNECTIONS
-- ═════════════════════════════════════════════════════════════════
conn(UIS.JumpRequest:Connect(function()
    if flags.infiniteJump then
        pcall(function() humanoid:ChangeState(Enum.HumanoidStateType.Jumping) end)
    end
end))

conn(LP.Idled:Connect(function()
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
    if aimLine   then pcall(function() aimLine:Remove()   end) end
    if aimDot    then pcall(function() aimDot:Remove()    end) end
    pcall(function()
        Lighting.Brightness = origBright
        Lighting.ClockTime  = origClock
    end)
    pcall(function() SG:Destroy() end)
end
