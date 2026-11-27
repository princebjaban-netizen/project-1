-- ══════════════════════════════════════════════════════════════════
--  CheatMenu | Mobile + PC | Executor compatible
--  Re-execution guard
-- ══════════════════════════════════════════════════════════════════
if _G.CheatLoaded then pcall(_G.CheatCleanup) end
_G.CheatLoaded = true

-- ─────────────────────────── Services ────────────────────────────
local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UIS              = game:GetService("UserInputService")
local TweenService     = game:GetService("TweenService")
local Lighting         = game:GetService("Lighting")

local LP     = Players.LocalPlayer
local Camera = workspace.CurrentCamera

-- ─────────────────────────── Connections pool ────────────────────
local _conns = {}
local function track(c) table.insert(_conns, c) return c end
local function disconnectAll()
    for _, c in ipairs(_conns) do pcall(function() c:Disconnect() end) end
    _conns = {}
end

-- ─────────────────────────── Flags & sliders ─────────────────────
local flags = {
    aimbot       = false,
    silentAim    = false,   -- redirect bullet hit without moving camera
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
    silentFov   = 200,  -- silent aim FOV; wider than aimbot by default
    walkSpeed   = 80,   -- fly speed; separate from WalkSpeed hack
    hackSpeed   = 30,
    jumpPower   = 100,
    killRadius  = 20,
}

-- ─────────────────────────── Lighting backup ─────────────────────
local origBright    = Lighting.Brightness
local origClock     = Lighting.ClockTime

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

-- ─────────────────────────── Drawing FOV circle ───────────────────
local fovCircle = nil
pcall(function()
    if Drawing then
        fovCircle           = Drawing.new("Circle")
        fovCircle.Visible   = false
        fovCircle.Radius    = sliders.fovRadius
        fovCircle.Color     = Color3.fromRGB(255, 255, 255)
        fovCircle.Thickness = 1.5
        fovCircle.Filled    = false
        fovCircle.Position  = Vector2.new(Camera.ViewportSize.X/2, Camera.ViewportSize.Y/2)
    end
end)

-- ─────────────────────────── Silent Aim engine ───────────────────
-- Strategy:
--   1. Every RenderStepped we find the nearest enemy within silentFov
--      and cache it as `saTarget`.
--   2. We hook Mouse via a __newindex / __index metatable so any tool
--      reading Mouse.Hit / Mouse.Target sees the spoofed values.
--   3. On tool activation (Tool.Activated) we snap HRP to face the
--      target for exactly ONE physics frame so server-side raycasts
--      originating from the character also land.  We restore on the
--      next Heartbeat before physics resolves the next tick.
--
-- This is executor-local; no remotes are touched directly.

local Mouse = LP:GetMouse()

local saTarget      = nil   -- current silent-aim lock target (BasePart or nil)
local saSnapPending = false -- true for one frame after tool fire
local saOrigCF      = nil   -- HRP CFrame before snap, restored on next Heartbeat

-- Metatable hook on Mouse so Mouse.Hit / Mouse.Target are spoofed
-- when silentAim is active and saTarget is valid.
local _mouseMT = {
    __index = function(_, k)
        if flags.silentAim and saTarget then
            if k == "Hit" then
                return CFrame.new(saTarget.Position)
            elseif k == "Target" then
                return saTarget
            end
        end
        return Mouse[k]
    end,
    __newindex = function(_, k, v)
        Mouse[k] = v
    end,
}
-- Provide a proxy table that tools use when they do `local m = player:GetMouse()`
-- and then call m.Hit.  We replace the mouse object handed to LocalScripts by
-- wrapping it; executor scripts that call GetMouse() directly still get the
-- real mouse, but tools running in the same VM context will see our proxy if
-- we swap the metatable on the real mouse object (supported by most executors).
pcall(function()
    local mt = getrawmetatable and getrawmetatable(Mouse)
    if mt then
        local oldIndex = rawget(mt, "__index")
        setreadonly(mt, false)
        rawset(mt, "__index", function(self, k)
            if self == Mouse and flags.silentAim and saTarget then
                if k == "Hit"    then return CFrame.new(saTarget.Position) end
                if k == "Target" then return saTarget end
            end
            if type(oldIndex) == "function" then return oldIndex(self, k)
            elseif type(oldIndex) == "table" then return oldIndex[k]
            end
        end)
        setreadonly(mt, true)
    end
end)

-- RenderStepped: pick saTarget (closest enemy in silentFov, same checks as aimbot)
track(RunService.RenderStepped:Connect(function()
    if not flags.silentAim then saTarget = nil return end
    pcall(function()
        local cam    = workspace.CurrentCamera
        local vpSize = cam.ViewportSize
        local center = Vector2.new(vpSize.X/2, vpSize.Y/2)
        local fov    = sliders.silentFov
        local best, bestDist = nil, math.huge
        local lpTeam = LP.Team

        for _, p in ipairs(Players:GetPlayers()) do
            if p == LP then continue end
            local char = p.Character
            if not char then continue end
            local h = char:FindFirstChildOfClass("Humanoid")
            if not h or h.Health <= 0 then continue end
            if flags.teamCheck and lpTeam and p.Team == lpTeam then continue end
            local head = char:FindFirstChild("Head")
            if not head then continue end
            local tPos = head.Position
            if flags.prediction then
                local pp = char.PrimaryPart
                tPos = tPos + (pp and pp.AssemblyLinearVelocity or Vector3.zero) * 0.1
            end
            if flags.visibleCheck then
                local origin = cam.CFrame.Position
                local rp = RaycastParams.new()
                rp.FilterType = Enum.RaycastFilterType.Exclude
                rp.FilterDescendantsInstances = {character}
                local res = workspace:Raycast(origin, (tPos - origin).Unit * 999, rp)
                if res and not char:IsAncestorOf(res.Instance) then continue end
            end
            local sp, onScreen = cam:WorldToViewportPoint(tPos)
            if not onScreen then continue end
            local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
            if d < fov and d < bestDist then
                bestDist = d
                best     = head
            end
        end
        saTarget = best
    end)
end))

-- HRP snap: when a tool fires, face the target for one physics step.
-- We hook every tool the character equips.
local function hookToolFire(tool)
    -- Activated fires client-side before the remote; snap here.
    tool.Activated:Connect(function()
        if not flags.silentAim or not saTarget or not hrp then return end
        pcall(function()
            saOrigCF      = hrp.CFrame
            saSnapPending = true
            hrp.CFrame    = CFrame.new(hrp.Position, saTarget.Position)
        end)
    end)
end

track(LP.CharacterAdded:Connect(function(char)
    -- hook tools already in backpack and future equips
    for _, obj in ipairs(char:GetChildren()) do
        if obj:IsA("Tool") then hookToolFire(obj) end
    end
    char.ChildAdded:Connect(function(obj)
        if obj:IsA("Tool") then hookToolFire(obj) end
    end)
end))
-- hook for existing character at load time
if LP.Character then
    for _, obj in ipairs(LP.Character:GetChildren()) do
        if obj:IsA("Tool") then hookToolFire(obj) end
    end
    LP.Character.ChildAdded:Connect(function(obj)
        if obj:IsA("Tool") then hookToolFire(obj) end
    end)
end

-- ─────────────────────────── Fly internals ───────────────────────
local bodyVel, bodyGyro
local flyKeys = { forward=false, back=false, left=false, right=false, up=false, down=false }
local dpadFrame = nil

local function removeDpad()
    if dpadFrame then dpadFrame:Destroy() dpadFrame = nil end
end

local function enableFly()
    if not hrp then return end
    pcall(function()
        bodyVel          = Instance.new("BodyVelocity")
        bodyVel.MaxForce = Vector3.new(1e5, 1e5, 1e5)
        bodyVel.Velocity = Vector3.zero
        bodyVel.Parent   = hrp

        bodyGyro           = Instance.new("BodyGyro")
        bodyGyro.MaxTorque = Vector3.new(1e5, 1e5, 1e5)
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
    removeDpad()
    for k in pairs(flyKeys) do flyKeys[k] = false end
end

-- ─────────────────────────── ESP / Chams state ───────────────────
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
local collectNames = { coin=true, gem=true, drop=true, item=true, crystal=true, cash=true }

-- ─────────────────────────── GUI CONSTANTS ───────────────────────
local COL = {
    bg      = Color3.fromRGB(14,  14,  26),
    panel   = Color3.fromRGB(22,  22,  40),
    card    = Color3.fromRGB(28,  28,  50),
    accent  = Color3.fromRGB(220, 60,  90),
    accentD = Color3.fromRGB(160, 40,  65),
    text    = Color3.fromRGB(220, 220, 240),
    sub     = Color3.fromRGB(120, 120, 155),
    track   = Color3.fromRGB(38,  38,  62),
    sep     = Color3.fromRGB(50,  50,  80),
    green   = Color3.fromRGB(50,  200, 100),
}

-- ─────────────────────────── ScreenGui ───────────────────────────
local SG = Instance.new("ScreenGui")
SG.Name              = "CheatMenu"
SG.ResetOnSpawn      = false
SG.ZIndexBehavior    = Enum.ZIndexBehavior.Sibling
SG.IgnoreGuiInset    = true
local sgOk = pcall(function() SG.Parent = game:GetService("CoreGui") end)
if not sgOk then SG.Parent = LP:WaitForChild("PlayerGui") end

-- ─────────────────────────── Helper: round frame ─────────────────
local function corner(parent, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r or 8)
    c.Parent = parent
    return c
end
local function stroke(parent, col, thick, trans)
    local s = Instance.new("UIStroke")
    s.Color = col or COL.sep
    s.Thickness = thick or 1
    s.Transparency = trans or 0
    s.Parent = parent
    return s
end
local function newLabel(parent, text, size, color, font, xAlign)
    local l = Instance.new("TextLabel")
    l.Text = text or ""
    l.TextSize = size or 13
    l.TextColor3 = color or COL.text
    l.Font = font or Enum.Font.Gotham
    l.TextXAlignment = xAlign or Enum.TextXAlignment.Left
    l.BackgroundTransparency = 1
    l.Size = UDim2.new(1,0,1,0)
    l.Parent = parent
    return l
end

-- ─────────────────────────── Main window ─────────────────────────
local WIN_W, WIN_H = 350, 490
local TITLE_H      = 38
local TAB_H        = 36

local mainFrame = Instance.new("Frame")
mainFrame.Name             = "Window"
mainFrame.Size             = UDim2.new(0, WIN_W, 0, WIN_H)
mainFrame.Position         = UDim2.new(0.5, -WIN_W/2, 0.5, -WIN_H/2)
mainFrame.BackgroundColor3 = COL.bg
mainFrame.BorderSizePixel  = 0
mainFrame.ClipsDescendants = false
mainFrame.Parent           = SG
corner(mainFrame, 10)
stroke(mainFrame, COL.sep, 1, 0.5)

-- Shadow
local shadow = Instance.new("ImageLabel")
shadow.Name               = "Shadow"
shadow.AnchorPoint        = Vector2.new(0.5, 0.5)
shadow.BackgroundTransparency = 1
shadow.Position           = UDim2.new(0.5, 0, 0.5, 6)
shadow.Size               = UDim2.new(1, 30, 1, 30)
shadow.ZIndex             = mainFrame.ZIndex - 1
shadow.Image              = "rbxassetid://6014261993"
shadow.ImageColor3        = Color3.new(0,0,0)
shadow.ImageTransparency  = 0.5
shadow.ScaleType          = Enum.ScaleType.Slice
shadow.SliceCenter        = Rect.new(49, 49, 450, 450)
shadow.Parent             = mainFrame

-- Clip container (so rounded corners clip the content)
local clip = Instance.new("Frame")
clip.Name                 = "Clip"
clip.Size                 = UDim2.new(1,0,1,0)
clip.BackgroundTransparency = 1
clip.ClipsDescendants     = true
clip.Parent               = mainFrame
corner(clip, 10)

-- ─────────────────────────── Title bar ───────────────────────────
local titleBar = Instance.new("Frame")
titleBar.Name             = "TitleBar"
titleBar.Size             = UDim2.new(1, 0, 0, TITLE_H)
titleBar.BackgroundColor3 = COL.panel
titleBar.BorderSizePixel  = 0
titleBar.Parent           = clip

-- accent strip at top
local accentStrip = Instance.new("Frame")
accentStrip.Size             = UDim2.new(1, 0, 0, 2)
accentStrip.BackgroundColor3 = COL.accent
accentStrip.BorderSizePixel  = 0
accentStrip.Parent           = titleBar

local titleIcon = Instance.new("TextLabel")
titleIcon.Text               = "⚡"
titleIcon.Size               = UDim2.new(0, 28, 1, 0)
titleIcon.Position           = UDim2.new(0, 8, 0, 0)
titleIcon.BackgroundTransparency = 1
titleIcon.TextColor3         = COL.accent
titleIcon.Font               = Enum.Font.GothamBold
titleIcon.TextSize           = 16
titleIcon.Parent             = titleBar

local titleLbl = Instance.new("TextLabel")
titleLbl.Text               = "CheatMenu"
titleLbl.Size               = UDim2.new(0, 120, 1, 0)
titleLbl.Position           = UDim2.new(0, 36, 0, 0)
titleLbl.BackgroundTransparency = 1
titleLbl.TextColor3         = COL.text
titleLbl.Font               = Enum.Font.GothamBold
titleLbl.TextSize           = 14
titleLbl.TextXAlignment     = Enum.TextXAlignment.Left
titleLbl.Parent             = titleBar

-- Status label (shows active feature count)
local statusLbl = Instance.new("TextLabel")
statusLbl.Name              = "Status"
statusLbl.Size              = UDim2.new(0, 80, 1, 0)
statusLbl.Position          = UDim2.new(0, 160, 0, 0)
statusLbl.BackgroundTransparency = 1
statusLbl.TextColor3        = COL.sub
statusLbl.Font              = Enum.Font.Gotham
statusLbl.TextSize          = 11
statusLbl.TextXAlignment    = Enum.TextXAlignment.Left
statusLbl.Text              = "0 active"
statusLbl.Parent            = titleBar

-- Title bar buttons (right side): Hide | Min | Close
local function makeTitleBtn(icon, bgCol, xRight)
    local b = Instance.new("TextButton")
    b.Size             = UDim2.new(0, 24, 0, 20)
    b.Position         = UDim2.new(1, xRight, 0.5, -10)
    b.BackgroundColor3 = bgCol
    b.Text             = icon
    b.TextColor3       = Color3.new(1,1,1)
    b.Font             = Enum.Font.GothamBold
    b.TextSize         = 12
    b.BorderSizePixel  = 0
    b.AutoButtonColor  = false
    b.Parent           = titleBar
    corner(b, 4)
    return b
end

local closeBtn = makeTitleBtn("✕", COL.accent,   -6)
local minBtn   = makeTitleBtn("—", COL.track,    -34)
local hideBtn  = makeTitleBtn("H", COL.accentD,  -62)

-- Hover tint
for _, b in ipairs({closeBtn, minBtn, hideBtn}) do
    local baseBg = b.BackgroundColor3
    b.MouseEnter:Connect(function()
        TweenService:Create(b, TweenInfo.new(0.1), {BackgroundColor3 = COL.accent}):Play()
    end)
    b.MouseLeave:Connect(function()
        TweenService:Create(b, TweenInfo.new(0.1), {BackgroundColor3 = baseBg}):Play()
    end)
end

-- ─────────────────────────── Tab bar ─────────────────────────────
local tabBar = Instance.new("Frame")
tabBar.Name             = "TabBar"
tabBar.Size             = UDim2.new(1, 0, 0, TAB_H)
tabBar.Position         = UDim2.new(0, 0, 0, TITLE_H)
tabBar.BackgroundColor3 = COL.panel
tabBar.BorderSizePixel  = 0
tabBar.Parent           = clip

local tabDivider = Instance.new("Frame")
tabDivider.Size             = UDim2.new(1, 0, 0, 1)
tabDivider.Position         = UDim2.new(0, 0, 1, -1)
tabDivider.BackgroundColor3 = COL.accent
tabDivider.BorderSizePixel  = 0
tabDivider.BackgroundTransparency = 0.7
tabDivider.Parent           = tabBar

local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection     = Enum.FillDirection.Horizontal
tabLayout.SortOrder         = Enum.SortOrder.LayoutOrder
tabLayout.Parent            = tabBar

-- ─────────────────────────── Content area ────────────────────────
local contentY = TITLE_H + TAB_H
local contentFrame = Instance.new("Frame")
contentFrame.Name             = "Content"
contentFrame.Size             = UDim2.new(1, 0, 1, -contentY)
contentFrame.Position         = UDim2.new(0, 0, 0, contentY)
contentFrame.BackgroundTransparency = 1
contentFrame.ClipsDescendants = true
contentFrame.Parent           = clip

-- ─────────────────────────── Dragging ────────────────────────────
-- Uses UserInputService.InputEnded (not frame.InputEnded) so drag
-- doesn't cut out when finger slides off title bar on mobile.
local dragging   = false
local dragOffset = Vector2.zero   -- cursor pos relative to window top-left at drag start

local function beginDrag(inputPos)
    local wp = mainFrame.AbsolutePosition
    dragOffset = Vector2.new(inputPos.X - wp.X, inputPos.Y - wp.Y)
    dragging   = true
end
local function moveDrag(inputPos)
    if not dragging then return end
    local vp = Camera.ViewportSize
    local nx = math.clamp(inputPos.X - dragOffset.X, 0, vp.X - WIN_W)
    local ny = math.clamp(inputPos.Y - dragOffset.Y, 0, vp.Y - 60)
    mainFrame.Position = UDim2.new(0, nx, 0, ny)
end
local function endDrag() dragging = false end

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
        endDrag()
    end
end))

-- ─────────────────────────── Tab system ──────────────────────────
local tabs      = {}
local activeTab = nil
local TAB_NAMES = {"Aimbot","Movement","Visual","Misc"}

local function switchTab(name)
    for n, t in pairs(tabs) do
        local on = (n == name)
        t.scroll.Visible = on
        TweenService:Create(t.btn, TweenInfo.new(0.12), {
            BackgroundColor3 = on and COL.accent or COL.panel,
            TextColor3       = on and Color3.new(1,1,1) or COL.sub,
        }):Play()
        if on then
            -- underline indicator
            if not t.underline then
                t.underline = Instance.new("Frame")
                t.underline.Size             = UDim2.new(1, 0, 0, 2)
                t.underline.Position         = UDim2.new(0, 0, 1, -2)
                t.underline.BackgroundColor3 = Color3.new(1,1,1)
                t.underline.BorderSizePixel  = 0
                t.underline.Parent           = t.btn
            end
            t.underline.Visible = true
        elseif t.underline then
            t.underline.Visible = false
        end
    end
    activeTab = name
end

for i, name in ipairs(TAB_NAMES) do
    local btn = Instance.new("TextButton")
    btn.Text             = name
    btn.Size             = UDim2.new(0.25, 0, 1, 0)
    btn.BackgroundColor3 = COL.panel
    btn.TextColor3       = COL.sub
    btn.Font             = Enum.Font.GothamBold
    btn.TextSize         = 12
    btn.BorderSizePixel  = 0
    btn.AutoButtonColor  = false
    btn.LayoutOrder      = i
    btn.Parent           = tabBar

    local scroll = Instance.new("ScrollingFrame")
    scroll.Name                   = name
    scroll.Size                   = UDim2.new(1, 0, 1, 0)
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel        = 0
    scroll.ScrollBarThickness     = 3
    scroll.ScrollBarImageColor3   = COL.accent
    scroll.CanvasSize             = UDim2.new(0, 0, 0, 0)
    scroll.AutomaticCanvasSize    = Enum.AutomaticSize.Y
    scroll.Visible                = false
    scroll.Parent                 = contentFrame

    local layout = Instance.new("UIListLayout")
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding   = UDim.new(0, 5)
    layout.Parent    = scroll

    local pad = Instance.new("UIPadding")
    pad.PaddingTop    = UDim.new(0, 10)
    pad.PaddingLeft   = UDim.new(0, 10)
    pad.PaddingRight  = UDim.new(0, 10)
    pad.PaddingBottom = UDim.new(0, 10)
    pad.Parent        = scroll

    tabs[name] = { btn = btn, scroll = scroll }

    -- both Click and Touch InputBegan for reliability across executors
    btn.MouseButton1Click:Connect(function() switchTab(name) end)
    btn.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.Touch then switchTab(name) end
    end)
end

switchTab("Aimbot")

-- ─────────────────────────── Status counter ──────────────────────
local function updateStatus()
    local n = 0
    for _, v in pairs(flags) do if v then n = n + 1 end end
    statusLbl.Text = n .. " active"
    statusLbl.TextColor3 = n > 0 and COL.green or COL.sub
end

-- ─────────────────────────── Minimize / Hide / Close ─────────────
local minimized = false
local hidden    = false

-- Small "show" button always visible when hidden
local showBtn = Instance.new("TextButton")
showBtn.Name             = "ShowBtn"
showBtn.Size             = UDim2.new(0, 80, 0, 28)
showBtn.Position         = UDim2.new(0, 10, 0, 10)
showBtn.BackgroundColor3 = COL.accentD
showBtn.TextColor3       = Color3.new(1,1,1)
showBtn.Font             = Enum.Font.GothamBold
showBtn.TextSize         = 12
showBtn.Text             = "⚡ Show"
showBtn.BorderSizePixel  = 0
showBtn.Visible          = false
showBtn.Parent           = SG
corner(showBtn, 6)
stroke(showBtn, COL.accent, 1, 0.3)

local function setHidden(h)
    hidden = h
    mainFrame.Visible = not h
    showBtn.Visible   = h
end
local function setMinimized(m)
    minimized = m
    contentFrame.Visible = not m
    tabBar.Visible       = not m
    mainFrame.Size = UDim2.new(0, WIN_W, 0, m and TITLE_H or WIN_H)
    minBtn.Text = m and "□" or "—"
end

minBtn.MouseButton1Click:Connect(function() setMinimized(not minimized) end)
minBtn.InputBegan:Connect(function(i) if i.UserInputType==Enum.UserInputType.Touch then setMinimized(not minimized) end end)

hideBtn.MouseButton1Click:Connect(function() setHidden(true) end)
hideBtn.InputBegan:Connect(function(i) if i.UserInputType==Enum.UserInputType.Touch then setHidden(true) end end)

showBtn.MouseButton1Click:Connect(function() setHidden(false) end)
showBtn.InputBegan:Connect(function(i) if i.UserInputType==Enum.UserInputType.Touch then setHidden(false) end end)

closeBtn.MouseButton1Click:Connect(function() pcall(_G.CheatCleanup) end)
closeBtn.InputBegan:Connect(function(i) if i.UserInputType==Enum.UserInputType.Touch then pcall(_G.CheatCleanup) end end)

-- RightShift to toggle hide on PC
track(UIS.InputBegan:Connect(function(inp, gpe)
    if gpe then return end
    if inp.KeyCode == Enum.KeyCode.RightShift then
        setHidden(not hidden)
    end
end))

-- ─────────────────────────── UI helpers ──────────────────────────

-- Section header
local function makeSep(parent, text, order)
    local f = Instance.new("Frame")
    f.Size             = UDim2.new(1, 0, 0, 22)
    f.BackgroundTransparency = 1
    f.LayoutOrder      = order
    f.Parent           = parent

    local line = Instance.new("Frame")
    line.Size             = UDim2.new(1, 0, 0, 1)
    line.Position         = UDim2.new(0, 0, 0.5, 0)
    line.BackgroundColor3 = COL.sep
    line.BorderSizePixel  = 0
    line.Parent           = f

    local bg = Instance.new("Frame")
    bg.Size             = UDim2.new(0, #text*7+16, 1, 0)
    bg.BackgroundColor3 = COL.bg
    bg.BorderSizePixel  = 0
    bg.Parent           = f

    local lbl = Instance.new("TextLabel")
    lbl.Size           = UDim2.new(1, 0, 1, 0)
    lbl.BackgroundTransparency = 1
    lbl.TextColor3     = COL.accent
    lbl.Font           = Enum.Font.GothamBold
    lbl.TextSize       = 10
    lbl.TextXAlignment = Enum.TextXAlignment.Center
    lbl.Text           = text
    lbl.Parent         = bg
end

-- Toggle (pill switch)
local function makeToggle(parent, label, flagKey, order, onToggle)
    local row = Instance.new("Frame")
    row.Size             = UDim2.new(1, 0, 0, 40)
    row.BackgroundColor3 = COL.card
    row.BorderSizePixel  = 0
    row.LayoutOrder      = order
    row.Parent           = parent
    corner(row, 7)
    stroke(row, COL.sep, 1, 0.6)

    -- invisible button overlay (whole row is clickable)
    local btn = Instance.new("TextButton")
    btn.Size             = UDim2.new(1, 0, 1, 0)
    btn.BackgroundTransparency = 1
    btn.Text             = ""
    btn.AutoButtonColor  = false
    btn.Parent           = row

    local icon = Instance.new("TextLabel")
    icon.Size            = UDim2.new(0, 24, 1, 0)
    icon.Position        = UDim2.new(0, 8, 0, 0)
    icon.BackgroundTransparency = 1
    icon.TextColor3      = COL.sub
    icon.Font            = Enum.Font.GothamBold
    icon.TextSize        = 14
    icon.Text            = "○"
    icon.Parent          = row

    local lbl = Instance.new("TextLabel")
    lbl.Size             = UDim2.new(0, 180, 1, 0)
    lbl.Position         = UDim2.new(0, 34, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.TextColor3       = COL.text
    lbl.Font             = Enum.Font.Gotham
    lbl.TextSize         = 13
    lbl.TextXAlignment   = Enum.TextXAlignment.Left
    lbl.Text             = label
    lbl.Parent           = row

    local pill = Instance.new("Frame")
    pill.Size            = UDim2.new(0, 44, 0, 22)
    pill.Position        = UDim2.new(1, -54, 0.5, -11)
    pill.BackgroundColor3= COL.track
    pill.BorderSizePixel = 0
    pill.Parent          = row
    corner(pill, 11)

    local dot = Instance.new("Frame")
    dot.Size             = UDim2.new(0, 16, 0, 16)
    dot.Position         = UDim2.new(0, 3, 0.5, -8)
    dot.BackgroundColor3 = COL.sub
    dot.BorderSizePixel  = 0
    dot.Parent           = pill
    corner(dot, 8)

    local function refresh()
        local on = flags[flagKey]
        icon.Text       = on and "●" or "○"
        icon.TextColor3 = on and COL.accent or COL.sub
        TweenService:Create(pill, TweenInfo.new(0.15), {
            BackgroundColor3 = on and COL.accent or COL.track,
        }):Play()
        TweenService:Create(dot, TweenInfo.new(0.15), {
            Position         = on and UDim2.new(0,25,0.5,-8) or UDim2.new(0,3,0.5,-8),
            BackgroundColor3 = on and Color3.new(1,1,1) or COL.sub,
        }):Play()
        TweenService:Create(row, TweenInfo.new(0.1), {
            BackgroundColor3 = on and Color3.fromRGB(32,28,52) or COL.card,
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

    -- hover
    btn.MouseEnter:Connect(function()
        if not flags[flagKey] then
            TweenService:Create(row, TweenInfo.new(0.1), {BackgroundColor3 = COL.track}):Play()
        end
    end)
    btn.MouseLeave:Connect(function()
        if not flags[flagKey] then
            TweenService:Create(row, TweenInfo.new(0.1), {BackgroundColor3 = COL.card}):Play()
        end
    end)

    return row
end

-- Slider
-- Each slider carries its own dragging flag; global UIS.InputChanged
-- only moves THIS slider when draggingSlider == true.
local function makeSlider(parent, label, key, sMin, sMax, default, order, onChange)
    sliders[key] = default

    local container = Instance.new("Frame")
    container.Size             = UDim2.new(1, 0, 0, 56)
    container.BackgroundColor3 = COL.card
    container.BorderSizePixel  = 0
    container.LayoutOrder      = order
    container.Parent           = parent
    corner(container, 7)
    stroke(container, COL.sep, 1, 0.6)

    local topLabel = Instance.new("TextLabel")
    topLabel.Size              = UDim2.new(0.6, 0, 0, 22)
    topLabel.Position          = UDim2.new(0, 10, 0, 6)
    topLabel.BackgroundTransparency = 1
    topLabel.TextColor3        = COL.text
    topLabel.Font              = Enum.Font.Gotham
    topLabel.TextSize          = 12
    topLabel.TextXAlignment    = Enum.TextXAlignment.Left
    topLabel.Text              = label
    topLabel.Parent            = container

    local valLabel = Instance.new("TextLabel")
    valLabel.Size              = UDim2.new(0.35, 0, 0, 22)
    valLabel.Position          = UDim2.new(0.63, 0, 0, 6)
    valLabel.BackgroundTransparency = 1
    valLabel.TextColor3        = COL.accent
    valLabel.Font              = Enum.Font.GothamBold
    valLabel.TextSize          = 12
    valLabel.TextXAlignment    = Enum.TextXAlignment.Right
    valLabel.Text              = tostring(default)
    valLabel.Parent            = container

    local track = Instance.new("Frame")
    track.Size             = UDim2.new(1, -20, 0, 6)
    track.Position         = UDim2.new(0, 10, 0, 36)
    track.BackgroundColor3 = COL.track
    track.BorderSizePixel  = 0
    track.Parent           = container
    corner(track, 3)

    local fill = Instance.new("Frame")
    fill.Size             = UDim2.new((default-sMin)/(sMax-sMin), 0, 1, 0)
    fill.BackgroundColor3 = COL.accent
    fill.BorderSizePixel  = 0
    fill.Parent           = track
    corner(fill, 3)

    local thumb = Instance.new("Frame")
    thumb.Size             = UDim2.new(0, 14, 0, 14)
    thumb.Position         = UDim2.new((default-sMin)/(sMax-sMin), -7, 0.5, -7)
    thumb.BackgroundColor3 = Color3.new(1,1,1)
    thumb.BorderSizePixel  = 0
    thumb.ZIndex           = 4
    thumb.Parent           = track
    corner(thumb, 7)

    local draggingSlider = false

    local function applyX(absX)
        local tAbs = track.AbsolutePosition.X
        local tW   = track.AbsoluteSize.X
        local t    = math.clamp((absX - tAbs) / tW, 0, 1)
        local val  = math.floor(sMin + t*(sMax-sMin) + 0.5)
        sliders[key]  = val
        valLabel.Text = tostring(val)
        fill.Size     = UDim2.new(t, 0, 1, 0)
        thumb.Position = UDim2.new(t, -7, 0.5, -7)
        if onChange then pcall(onChange, val) end
    end

    -- Use a TextButton overlay on the track so InputBegan fires reliably
    local hitbox = Instance.new("TextButton")
    hitbox.Size             = UDim2.new(1, 10, 2, 10)
    hitbox.Position         = UDim2.new(0, -5, 0, -5)
    hitbox.BackgroundTransparency = 1
    hitbox.Text             = ""
    hitbox.AutoButtonColor  = false
    hitbox.ZIndex           = 3
    hitbox.Parent           = track

    hitbox.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1
        or inp.UserInputType == Enum.UserInputType.Touch then
            draggingSlider = true
            applyX(inp.Position.X)
        end
    end)

    -- Per-slider UIS connection so sliders don't interfere with window drag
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

-- ═════════════════════════════════════════════════════════════════
--  TAB CONTENT
-- ═════════════════════════════════════════════════════════════════

-- ─────────────────────────── Aimbot ──────────────────────────────
local aS = tabs["Aimbot"].scroll
makeSep(aS, "AIMBOT", 1)
makeToggle(aS, "Aimbot",        "aimbot",        2, function(on)
    if fovCircle then pcall(function() fovCircle.Visible = on end) end
end)
makeToggle(aS, "Team Check",    "teamCheck",    3)
makeToggle(aS, "Visible Check", "visibleCheck", 4)
makeToggle(aS, "Prediction",    "prediction",   5)
makeSep(aS, "SETTINGS", 6)
makeSlider(aS, "Smoothness",   "smoothness",  1,  20,  5,   7)
makeSlider(aS, "FOV Radius",   "fovRadius",   50, 300, 150, 8, function(v)
    if fovCircle then pcall(function() fovCircle.Radius = v end) end
end)
makeSep(aS, "SILENT AIM", 9)
makeToggle(aS, "Silent Aim",    "silentAim",   10)
makeSlider(aS, "Silent FOV",   "silentFov",   50, 500, 200, 11)

-- ─────────────────────────── Movement ────────────────────────────
local mS = tabs["Movement"].scroll
makeSep(mS, "FLY", 1)
makeToggle(mS, "Fly",           "fly",          2, function(on)
    if on then enableFly() else disableFly() end
end)
makeSlider(mS, "Fly Speed",     "walkSpeed",    10, 300, 80, 3)

makeSep(mS, "WALK", 4)
makeToggle(mS, "Speed Hack",    "speed",        5, function(on)
    pcall(function() humanoid.WalkSpeed = on and sliders.hackSpeed or 16 end)
end)
makeSlider(mS, "Walk Speed",    "hackSpeed",    16, 300, 30, 6, function(v)
    if flags.speed then pcall(function() humanoid.WalkSpeed = v end) end
end)

makeSep(mS, "JUMP", 7)
makeToggle(mS, "Jump Hack",     "jump",         8, function(on)
    pcall(function() humanoid.JumpPower = on and sliders.jumpPower or 50 end)
end)
makeSlider(mS, "Jump Power",    "jumpPower",    50, 500, 100, 9, function(v)
    if flags.jump then pcall(function() humanoid.JumpPower = v end) end
end)
makeToggle(mS, "Infinite Jump", "infiniteJump", 10)

makeSep(mS, "PHYSICS", 11)
makeToggle(mS, "Noclip",        "noclip",       12)

-- ─────────────────────────── Visual ──────────────────────────────
local vS = tabs["Visual"].scroll
makeSep(vS, "VISUALS", 1)
makeToggle(vS, "ESP",        "esp",        2, function(on) if not on then clearESP()   end end)
makeToggle(vS, "Chams",      "chams",      3, function(on) if not on then clearChams() end end)
makeToggle(vS, "Fullbright", "fullbright", 4, function(on)
    pcall(function()
        Lighting.Brightness = on and 10          or origBright
        Lighting.ClockTime  = on and 14          or origClock
    end)
end)

-- ─────────────────────────── Misc ────────────────────────────────
local xS = tabs["Misc"].scroll
makeSep(xS, "UTILITY", 1)
makeToggle(xS, "Auto Collect", "autoCollect", 2)
makeToggle(xS, "Spinbot",      "spinbot",     3)
makeToggle(xS, "Anti-AFK",     "antiAfk",     4)

makeSep(xS, "COMBAT", 5)
makeToggle(xS, "Kill Aura",    "killAura",    6)
makeSlider(xS, "Kill Radius",  "killRadius",  10, 100, 20, 7)

-- ─────────────────────────── Mobile fly D-pad ────────────────────
-- Created/destroyed with fly toggle.  Rendered in SG (not clip) so
-- it stays when GUI is minimized.
local function createDpad()
    removeDpad()
    dpadFrame = Instance.new("Frame")
    dpadFrame.Size             = UDim2.new(0, 170, 0, 170)
    dpadFrame.Position         = UDim2.new(0, 10, 1, -185)
    dpadFrame.BackgroundTransparency = 1
    dpadFrame.Parent           = SG

    local function dBtn(label, x, y, w, h, downFn, upFn)
        local b = Instance.new("TextButton")
        b.Text             = label
        b.Size             = UDim2.new(0, w, 0, h)
        b.Position         = UDim2.new(0, x, 0, y)
        b.BackgroundColor3 = Color3.fromRGB(30, 30, 55)
        b.TextColor3       = COL.text
        b.Font             = Enum.Font.GothamBold
        b.TextSize         = 16
        b.BorderSizePixel  = 0
        b.AutoButtonColor  = false
        b.Parent           = dpadFrame
        corner(b, 6)
        stroke(b, COL.accent, 1, 0.5)
        b.InputBegan:Connect(function(i)
            if i.UserInputType==Enum.UserInputType.Touch
            or i.UserInputType==Enum.UserInputType.MouseButton1 then
                downFn()
                TweenService:Create(b, TweenInfo.new(0.08), {BackgroundColor3 = COL.accentD}):Play()
            end
        end)
        b.InputEnded:Connect(function(i)
            if i.UserInputType==Enum.UserInputType.Touch
            or i.UserInputType==Enum.UserInputType.MouseButton1 then
                upFn()
                TweenService:Create(b, TweenInfo.new(0.08), {BackgroundColor3 = Color3.fromRGB(30,30,55)}):Play()
            end
        end)
    end

    dBtn("▲",60,0,  50,50, function() flyKeys.forward=true  end, function() flyKeys.forward=false end)
    dBtn("▼",60,120,50,50, function() flyKeys.back=true     end, function() flyKeys.back=false    end)
    dBtn("◄",0, 60, 50,50, function() flyKeys.left=true     end, function() flyKeys.left=false    end)
    dBtn("►",120,60,50,50, function() flyKeys.right=true    end, function() flyKeys.right=false   end)
    dBtn("↑",60,60, 50,50, function() flyKeys.up=true       end, function() flyKeys.up=false      end)
    -- rise/sink on right side
    local rise = Instance.new("TextButton")
    rise.Text             = "▲ Up"
    rise.Size             = UDim2.new(0, 50, 0, 50)
    rise.Position         = UDim2.new(0, 130, 0, 0)
    rise.BackgroundColor3 = Color3.fromRGB(30, 30, 55)
    rise.TextColor3       = COL.text
    rise.Font             = Enum.Font.Gotham
    rise.TextSize         = 11
    rise.BorderSizePixel  = 0
    rise.Parent           = dpadFrame
    corner(rise, 6)
    stroke(rise, COL.sep, 1, 0.5)
    rise.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.Touch
        or i.UserInputType == Enum.UserInputType.MouseButton1 then
            flyKeys.up = true
        end
    end)
    rise.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.Touch
        or i.UserInputType == Enum.UserInputType.MouseButton1 then
            flyKeys.up = false
        end
    end)

    local sink = Instance.new("TextButton")
    sink.Text             = "▼ Dn"
    sink.Size             = UDim2.new(0, 50, 0, 50)
    sink.Position         = UDim2.new(0, 130, 0, 60)
    sink.BackgroundColor3 = Color3.fromRGB(30, 30, 55)
    sink.TextColor3       = COL.text
    sink.Font             = Enum.Font.Gotham
    sink.TextSize         = 11
    sink.BorderSizePixel  = 0
    sink.Parent           = dpadFrame
    corner(sink, 6)
    stroke(sink, COL.sep, 1, 0.5)
    sink.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.Touch
        or i.UserInputType == Enum.UserInputType.MouseButton1 then
            flyKeys.down = true
        end
    end)
    sink.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.Touch
        or i.UserInputType == Enum.UserInputType.MouseButton1 then
            flyKeys.down = false
        end
    end)
end

-- patch enableFly to show dpad on mobile
local _origEnable = enableFly
enableFly = function()
    _origEnable()
    if UIS.TouchEnabled then createDpad() end
end

-- ════════════════════════════════════════════════════════════════
--  Infinite jump & Anti-AFK — single connection each, toggled
-- ════════════════════════════════════════════════════════════════
local ijConn, afkConn

track(UIS.JumpRequest:Connect(function()
    if not flags.infiniteJump then return end
    pcall(function() humanoid:ChangeState(Enum.HumanoidStateType.Jumping) end)
end))

track(LP.Idled:Connect(function()
    if not flags.antiAfk then return end
    pcall(function()
        local vu = Instance.new("VirtualUser")
        vu.Parent = game
        vu:CaptureController()
        vu:ClickButton2(Vector2.zero)
        vu:Destroy()
    end)
end))

-- ════════════════════════════════════════════════════════════════
--  Enemy helper
-- ════════════════════════════════════════════════════════════════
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
        table.insert(list, { player=p, char=char, humanoid=h })
    end
    return list
end

-- ════════════════════════════════════════════════════════════════
--  SINGLE HEARTBEAT
-- ════════════════════════════════════════════════════════════════
track(RunService.Heartbeat:Connect(function(dt)
    -- ── Silent Aim HRP restore ──────────────────────────────────
    -- Must happen first so we don't leave the character snapped
    if saSnapPending and saOrigCF and hrp then
        pcall(function() hrp.CFrame = saOrigCF end)
        saSnapPending = false
        saOrigCF      = nil
    end

    local enemies = getEnemies()

    -- ── Aimbot ─────────────────────────────────────────────────
    if flags.aimbot then
        pcall(function()
            local cam    = workspace.CurrentCamera
            local vpSize = cam.ViewportSize
            local center = Vector2.new(vpSize.X/2, vpSize.Y/2)
            local fov    = sliders.fovRadius
            if fovCircle then
                pcall(function()
                    fovCircle.Position = center
                    fovCircle.Radius   = fov
                    fovCircle.Visible  = true
                end)
            end

            local best, bestDist = nil, math.huge
            for _, e in ipairs(enemies) do
                local head = e.char:FindFirstChild("Head")
                if not head then continue end
                local tPos = head.Position
                if flags.prediction then
                    local pp = e.char.PrimaryPart
                    tPos = tPos + (pp and pp.AssemblyLinearVelocity or Vector3.zero) * 0.1
                end
                if flags.visibleCheck then
                    local origin = cam.CFrame.Position
                    local dir    = (tPos - origin).Unit * 999
                    local ray    = RaycastParams.new()
                    ray.FilterType = Enum.RaycastFilterType.Exclude
                    ray.FilterDescendantsInstances = {character}
                    local res = workspace:Raycast(origin, dir, ray)
                    if res and not e.char:IsAncestorOf(res.Instance) then continue end
                end
                local sp, onScreen = cam:WorldToViewportPoint(tPos)
                if not onScreen then continue end
                local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                if d < fov and d < bestDist then bestDist = d best = tPos end
            end

            if best then
                local t  = math.clamp(1 / sliders.smoothness, 0.01, 1)
                local cf = CFrame.new(cam.CFrame.Position, best)
                cam.CFrame = cam.CFrame:Lerp(cf, t)
            end
        end)
    else
        if fovCircle then pcall(function() fovCircle.Visible = false end) end
    end

    -- ── Fly ────────────────────────────────────────────────────
    if flags.fly and bodyVel and bodyGyro and hrp then
        pcall(function()
            local cam = workspace.CurrentCamera
            local cf  = cam.CFrame
            local spd = sliders.walkSpeed
            local dir = Vector3.zero
            if UIS.TouchEnabled then
                if flyKeys.forward then dir += cf.LookVector  end
                if flyKeys.back    then dir -= cf.LookVector  end
                if flyKeys.left    then dir -= cf.RightVector end
                if flyKeys.right   then dir += cf.RightVector end
                if flyKeys.up      then dir += Vector3.yAxis  end
                if flyKeys.down    then dir -= Vector3.yAxis  end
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

    -- ── Noclip ─────────────────────────────────────────────────
    if flags.noclip and character then
        pcall(function()
            for _, p in ipairs(character:GetDescendants()) do
                if p:IsA("BasePart") then p.CanCollide = false end
            end
        end)
    end

    -- ── ESP ────────────────────────────────────────────────────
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
                    bb.Size         = UDim2.new(0, 130, 0, 44)
                    bb.StudsOffset  = Vector3.new(0, 3.5, 0)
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
                    dl.TextColor3        = COL.sub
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
                        dl.Text = d.."m"
                        dl.TextColor3 = d < 30 and Color3.fromRGB(255,80,80) or COL.sub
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

    -- ── Chams ──────────────────────────────────────────────────
    if flags.chams then
        pcall(function()
            local seen = {}
            for _, e in ipairs(enemies) do
                local pName = e.player.Name
                seen[pName] = true
                if not chamBoxes[pName] or not chamBoxes[pName].Parent then
                    local box = Instance.new("SelectionBox")
                    box.Name              = "Cham_"..pName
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

    -- ── Spinbot ────────────────────────────────────────────────
    if flags.spinbot and hrp then
        pcall(function()
            hrp.CFrame = hrp.CFrame * CFrame.Angles(0, math.rad(6), 0)
        end)
    end

    -- ── Kill Aura ──────────────────────────────────────────────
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

    -- ── Auto Collect ───────────────────────────────────────────
    if flags.autoCollect and hrp then
        pcall(function()
            for _, obj in ipairs(workspace:GetDescendants()) do
                if obj:IsA("BasePart") and collectNames[obj.Name:lower()] then
                    hrp.CFrame = CFrame.new(obj.Position)
                    break  -- one per frame; prevents teleport jitter
                end
            end
        end)
    end

    -- ── Speed enforce ──────────────────────────────────────────
    if flags.speed and humanoid then
        pcall(function()
            if math.abs(humanoid.WalkSpeed - sliders.hackSpeed) > 0.5 then
                humanoid.WalkSpeed = sliders.hackSpeed
            end
        end)
    end
    -- ── Jump enforce ───────────────────────────────────────────
    if flags.jump and humanoid then
        pcall(function()
            if math.abs(humanoid.JumpPower - sliders.jumpPower) > 0.5 then
                humanoid.JumpPower = sliders.jumpPower
            end
        end)
    end
end))

-- ════════════════════════════════════════════════════════════════
--  Cleanup
-- ════════════════════════════════════════════════════════════════
_G.CheatCleanup = function()
    _G.CheatLoaded = false
    -- restore HRP if we're mid-snap when cleanup fires
    if saSnapPending and saOrigCF and hrp then
        pcall(function() hrp.CFrame = saOrigCF end)
    end
    saTarget      = nil
    saSnapPending = false
    saOrigCF      = nil
    disconnectAll()
    disableFly()
    clearESP()
    clearChams()
    if fovCircle then pcall(function() fovCircle:Remove() end) end
    pcall(function() SG:Destroy() end)
    pcall(function()
        Lighting.Brightness = origBright
        Lighting.ClockTime  = origClock
    end)
end
