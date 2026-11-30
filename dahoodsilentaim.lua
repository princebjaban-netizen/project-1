--[[
    Da Hood Silent Aim v2
    FOV circle: ScreenGui Frame-based, always screen-center — fixes mobile offset
    Silent aim: writes BodyEffects.MousePos.Value (confirmed from RemoteFunction.lua)
    GUI: draggable config panel with Hide/Show toggle
]]

-- ══════════════════════════════════════════════
--  CONFIG (also editable via GUI)
-- ══════════════════════════════════════════════
local CFG = {
    FOV_RADIUS         = 90,
    HIT_CHANCE         = 85,
    TARGET_PRIORITY    = "crosshair", -- "crosshair" | "distance" | "health"
    WALL_CHECK         = true,
    TRACER_ENABLED     = true,
    SILENT_AIM_ENABLED = true,
    PREDICTION_ENABLED = true,
    PREDICTION_FACTOR  = 0.15,
    RECOIL_COMP        = true,
    HITBOX             = "head",      -- "head" | "HumanoidRootPart"
}

-- ══════════════════════════════════════════════
--  SERVICES
-- ══════════════════════════════════════════════
local Players         = game:GetService("Players")
local RunService      = game:GetService("RunService")
local UserInputService= game:GetService("UserInputService")
local TweenService    = game:GetService("TweenService")
local Camera          = workspace.CurrentCamera
local LP              = Players.LocalPlayer
local IS_MOBILE       = UserInputService.TouchEnabled

if IS_MOBILE then
    _G.MobileShiftLock = true
    _G.MobleAimingIn   = false
end

-- ══════════════════════════════════════════════
--  SCREEN GUI ROOT
-- ══════════════════════════════════════════════
local screenGui = Instance.new("ScreenGui")
screenGui.Name              = "SA_Gui"
screenGui.ResetOnSpawn      = false
screenGui.IgnoreGuiInset    = true   -- critical: removes topbar offset on mobile
screenGui.DisplayOrder      = 999
screenGui.ZIndexBehavior    = Enum.ZIndexBehavior.Sibling
screenGui.Parent            = LP:WaitForChild("PlayerGui")

-- ══════════════════════════════════════════════
--  FOV CIRCLE  (Frame ring, always screen-center)
-- ══════════════════════════════════════════════
-- We simulate a circle with a UICorner + border frame
local fovHolder = Instance.new("Frame")
fovHolder.Name            = "FOVHolder"
fovHolder.AnchorPoint     = Vector2.new(0.5, 0.5)
fovHolder.BackgroundColor3= Color3.fromRGB(255,255,255)
fovHolder.BackgroundTransparency = 1
fovHolder.BorderSizePixel = 0
-- size is set in RenderStepped to 2*FOV_RADIUS
fovHolder.Size            = UDim2.new(0, CFG.FOV_RADIUS*2, 0, CFG.FOV_RADIUS*2)
-- anchor to exact screen center via Position in RenderStepped
fovHolder.Position        = UDim2.new(0.5, 0, 0.5, 0)
fovHolder.Parent          = screenGui

local fovRing = Instance.new("Frame")
fovRing.Name              = "Ring"
fovRing.AnchorPoint       = Vector2.new(0.5, 0.5)
fovRing.Position          = UDim2.new(0.5, 0, 0.5, 0)
fovRing.Size              = UDim2.new(1, 0, 1, 0)
fovRing.BackgroundTransparency = 1
fovRing.BorderSizePixel   = 0
fovRing.Parent            = fovHolder

-- stroke acts as the circle border
local fovStroke = Instance.new("UIStroke")
fovStroke.Color           = Color3.fromRGB(255,255,255)
fovStroke.Thickness       = 1.5
fovStroke.Transparency    = 0
fovStroke.Parent          = fovRing

local fovCorner = Instance.new("UICorner")
fovCorner.CornerRadius    = UDim.new(1, 0)  -- makes it a circle
fovCorner.Parent          = fovRing

-- ══════════════════════════════════════════════
--  TRACER  (Frame line from bottom-center to target)
-- ══════════════════════════════════════════════
local tracerFrame = Instance.new("Frame")
tracerFrame.Name              = "Tracer"
tracerFrame.AnchorPoint       = Vector2.new(0.5, 1)
tracerFrame.BackgroundColor3  = Color3.fromRGB(255,50,50)
tracerFrame.BorderSizePixel   = 0
tracerFrame.Size              = UDim2.new(0, 1, 0, 0)
tracerFrame.Position          = UDim2.new(0.5, 0, 1, 0)
tracerFrame.Visible           = false
tracerFrame.Parent            = screenGui

local tracerCorner2 = Instance.new("UICorner")
tracerCorner2.CornerRadius = UDim.new(0, 1)
tracerCorner2.Parent       = tracerFrame

local tracerLabel = Instance.new("TextLabel")
tracerLabel.Name              = "Label"
tracerLabel.AnchorPoint       = Vector2.new(0.5, 1)
tracerLabel.BackgroundTransparency = 1
tracerLabel.Size              = UDim2.new(0, 160, 0, 20)
tracerLabel.TextColor3        = Color3.fromRGB(255,255,255)
tracerLabel.TextStrokeTransparency = 0
tracerLabel.TextStrokeColor3  = Color3.fromRGB(0,0,0)
tracerLabel.TextSize          = 14
tracerLabel.Font               = Enum.Font.GothamBold
tracerLabel.Text              = ""
tracerLabel.Visible           = false
tracerLabel.Parent            = screenGui

-- helper: draw a line between two screen Vector2 points using a rotated Frame
local function updateTracerLine(from, to)
    local delta  = to - from
    local length = delta.Magnitude
    local angle  = math.atan2(delta.Y, delta.X)
    local mid    = (from + to) / 2

    tracerFrame.Size     = UDim2.new(0, length, 0, 1)
    tracerFrame.Position = UDim2.new(0, mid.X, 0, mid.Y)
    tracerFrame.Rotation = math.deg(angle)
    tracerFrame.AnchorPoint = Vector2.new(0.5, 0.5)
    tracerFrame.Visible  = true

    tracerLabel.Position = UDim2.new(0, to.X, 0, to.Y - 20)
    tracerLabel.AnchorPoint = Vector2.new(0.5, 1)
end

-- ══════════════════════════════════════════════
--  CONFIG GUI  (draggable panel)
-- ══════════════════════════════════════════════
local panel = Instance.new("Frame")
panel.Name              = "SAPanel"
panel.Size              = UDim2.new(0, 220, 0, 310)
panel.Position          = UDim2.new(0, 10, 0, 80)
panel.BackgroundColor3  = Color3.fromRGB(18, 18, 24)
panel.BorderSizePixel   = 0
panel.Active            = true
panel.Parent            = screenGui

local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 8)
panelCorner.Parent       = panel

local panelStroke = Instance.new("UIStroke")
panelStroke.Color      = Color3.fromRGB(80, 80, 120)
panelStroke.Thickness  = 1
panelStroke.Parent     = panel

-- title bar
local titleBar = Instance.new("Frame")
titleBar.Name           = "TitleBar"
titleBar.Size           = UDim2.new(1, 0, 0, 36)
titleBar.BackgroundColor3 = Color3.fromRGB(30, 30, 45)
titleBar.BorderSizePixel= 0
titleBar.Parent         = panel

local titleCorner = Instance.new("UICorner")
titleCorner.CornerRadius = UDim.new(0, 8)
titleCorner.Parent       = titleBar

-- bottom fill to square off lower corners of titlebar
local titleFill = Instance.new("Frame")
titleFill.Size              = UDim2.new(1,0,0,8)
titleFill.Position          = UDim2.new(0,0,1,-8)
titleFill.BackgroundColor3  = Color3.fromRGB(30,30,45)
titleFill.BorderSizePixel   = 0
titleFill.Parent            = titleBar

local titleLabel = Instance.new("TextLabel")
titleLabel.Size              = UDim2.new(1, -50, 1, 0)
titleLabel.Position          = UDim2.new(0, 10, 0, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.TextColor3        = Color3.fromRGB(220, 220, 255)
titleLabel.TextSize          = 13
titleLabel.Font              = Enum.Font.GothamBold
titleLabel.Text              = "Silent Aim  |  Da Hood"
titleLabel.TextXAlignment    = Enum.TextXAlignment.Left
titleLabel.Parent            = titleBar

-- hide/show toggle button
local hideBtn = Instance.new("TextButton")
hideBtn.Name              = "HideBtn"
hideBtn.Size              = UDim2.new(0, 40, 0, 24)
hideBtn.Position          = UDim2.new(1, -46, 0.5, -12)
hideBtn.BackgroundColor3  = Color3.fromRGB(60, 60, 90)
hideBtn.TextColor3        = Color3.fromRGB(220, 220, 255)
hideBtn.TextSize          = 11
hideBtn.Font              = Enum.Font.GothamBold
hideBtn.Text              = "HIDE"
hideBtn.BorderSizePixel   = 0
hideBtn.Parent            = titleBar

local hideBtnCorner = Instance.new("UICorner")
hideBtnCorner.CornerRadius = UDim.new(0, 4)
hideBtnCorner.Parent       = hideBtn

-- content frame (hidden when HIDE pressed)
local content = Instance.new("Frame")
content.Name              = "Content"
content.Size              = UDim2.new(1, 0, 1, -36)
content.Position          = UDim2.new(0, 0, 0, 36)
content.BackgroundTransparency = 1
content.Parent            = panel

local contentLayout = Instance.new("UIListLayout")
contentLayout.Padding       = UDim.new(0, 6)
contentLayout.SortOrder     = Enum.SortOrder.LayoutOrder
contentLayout.Parent        = content

local contentPad = Instance.new("UIPadding")
contentPad.PaddingLeft   = UDim.new(0, 10)
contentPad.PaddingRight  = UDim.new(0, 10)
contentPad.PaddingTop    = UDim.new(0, 8)
contentPad.Parent        = content

-- ── GUI helpers ──────────────────────────────
local function makeToggle(labelText, cfgKey, order)
    local row = Instance.new("Frame")
    row.Size              = UDim2.new(1, 0, 0, 28)
    row.BackgroundTransparency = 1
    row.LayoutOrder       = order
    row.Parent            = content

    local lbl = Instance.new("TextLabel")
    lbl.Size              = UDim2.new(1, -50, 1, 0)
    lbl.BackgroundTransparency = 1
    lbl.TextColor3        = Color3.fromRGB(200, 200, 220)
    lbl.TextSize          = 12
    lbl.Font              = Enum.Font.Gotham
    lbl.Text              = labelText
    lbl.TextXAlignment    = Enum.TextXAlignment.Left
    lbl.Parent            = row

    local btn = Instance.new("TextButton")
    btn.Size              = UDim2.new(0, 44, 0, 22)
    btn.Position          = UDim2.new(1, -44, 0.5, -11)
    btn.Font              = Enum.Font.GothamBold
    btn.TextSize          = 11
    btn.BorderSizePixel   = 0
    btn.Parent            = row

    local btnCorner = Instance.new("UICorner")
    btnCorner.CornerRadius = UDim.new(0, 4)
    btnCorner.Parent       = btn

    local function refresh()
        local on = CFG[cfgKey]
        btn.Text             = on and "ON" or "OFF"
        btn.BackgroundColor3 = on and Color3.fromRGB(50,180,80) or Color3.fromRGB(180,50,50)
        btn.TextColor3       = Color3.fromRGB(255,255,255)
    end
    refresh()

    btn.MouseButton1Click:Connect(function()
        CFG[cfgKey] = not CFG[cfgKey]
        refresh()
    end)
    -- mobile tap
    btn.TouchTap:Connect(function()
        CFG[cfgKey] = not CFG[cfgKey]
        refresh()
    end)
end

local function makeSlider(labelText, cfgKey, minVal, maxVal, order)
    local row = Instance.new("Frame")
    row.Size              = UDim2.new(1, 0, 0, 44)
    row.BackgroundTransparency = 1
    row.LayoutOrder       = order
    row.Parent            = content

    local lbl = Instance.new("TextLabel")
    lbl.Size              = UDim2.new(1, 0, 0, 16)
    lbl.BackgroundTransparency = 1
    lbl.TextColor3        = Color3.fromRGB(200, 200, 220)
    lbl.TextSize          = 12
    lbl.Font              = Enum.Font.Gotham
    lbl.Text              = labelText .. ": " .. tostring(CFG[cfgKey])
    lbl.TextXAlignment    = Enum.TextXAlignment.Left
    lbl.Parent            = row

    local track = Instance.new("Frame")
    track.Size            = UDim2.new(1, 0, 0, 8)
    track.Position        = UDim2.new(0, 0, 0, 22)
    track.BackgroundColor3= Color3.fromRGB(50, 50, 70)
    track.BorderSizePixel = 0
    track.Parent          = row

    local trackCorner = Instance.new("UICorner")
    trackCorner.CornerRadius = UDim.new(1, 0)
    trackCorner.Parent       = track

    local fill = Instance.new("Frame")
    fill.BackgroundColor3 = Color3.fromRGB(80, 120, 220)
    fill.BorderSizePixel  = 0
    fill.Size             = UDim2.new((CFG[cfgKey] - minVal)/(maxVal - minVal), 0, 1, 0)
    fill.Parent           = track

    local fillCorner = Instance.new("UICorner")
    fillCorner.CornerRadius = UDim.new(1, 0)
    fillCorner.Parent       = fill

    local handle = Instance.new("Frame")
    handle.Size           = UDim2.new(0, 14, 0, 14)
    handle.AnchorPoint    = Vector2.new(0.5, 0.5)
    handle.Position       = UDim2.new(fill.Size.X.Scale, 0, 0.5, 0)
    handle.BackgroundColor3 = Color3.fromRGB(220, 220, 255)
    handle.BorderSizePixel = 0
    handle.Parent         = track

    local handleCorner = Instance.new("UICorner")
    handleCorner.CornerRadius = UDim.new(1,0)
    handleCorner.Parent       = handle

    local dragging = false

    local function setFromX(absX)
        local trackPos  = track.AbsolutePosition.X
        local trackSize = track.AbsoluteSize.X
        local t = math.clamp((absX - trackPos) / trackSize, 0, 1)
        local val
        if cfgKey == "PREDICTION_FACTOR" then
            val = math.floor(t * (maxVal - minVal) * 100 + 0.5) / 100 + minVal
        else
            val = math.floor(t * (maxVal - minVal) + 0.5) + minVal
        end
        CFG[cfgKey] = val
        fill.Size       = UDim2.new(t, 0, 1, 0)
        handle.Position = UDim2.new(t, 0, 0.5, 0)
        lbl.Text        = labelText .. ": " .. tostring(val)
    end

    track.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1
        or inp.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            setFromX(inp.Position.X)
        end
    end)
    track.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1
        or inp.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
    UserInputService.InputChanged:Connect(function(inp)
        if dragging and (inp.UserInputType == Enum.UserInputType.MouseMovement
        or inp.UserInputType == Enum.UserInputType.Touch) then
            setFromX(inp.Position.X)
        end
    end)
end

-- build controls
makeToggle("Silent Aim",   "SILENT_AIM_ENABLED", 1)
makeToggle("Tracer",       "TRACER_ENABLED",      2)
makeToggle("Wall Check",   "WALL_CHECK",          3)
makeToggle("Prediction",   "PREDICTION_ENABLED",  4)
makeToggle("Recoil Comp",  "RECOIL_COMP",         5)
makeSlider("FOV Radius",   "FOV_RADIUS",          40, 200, 6)
makeSlider("Hit Chance %", "HIT_CHANCE",          10, 100, 7)
makeSlider("Predict Factor","PREDICTION_FACTOR",  0,  0.5, 8)

-- ── Hide / Show logic ─────────────────────────
local panelVisible = true
hideBtn.MouseButton1Click:Connect(function()
    panelVisible = not panelVisible
    content.Visible  = panelVisible
    hideBtn.Text     = panelVisible and "HIDE" or "SHOW"
    panel.Size       = panelVisible
        and UDim2.new(0, 220, 0, 310)
        or  UDim2.new(0, 220, 0, 36)
end)
hideBtn.TouchTap:Connect(function()
    panelVisible = not panelVisible
    content.Visible  = panelVisible
    hideBtn.Text     = panelVisible and "HIDE" or "SHOW"
    panel.Size       = panelVisible
        and UDim2.new(0, 220, 0, 310)
        or  UDim2.new(0, 220, 0, 36)
end)

-- ── Drag panel ───────────────────────────────
do
    local dragStart, startPos, draggingPanel = nil, nil, false
    titleBar.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1
        or inp.UserInputType == Enum.UserInputType.Touch then
            draggingPanel = true
            dragStart  = inp.Position
            startPos   = panel.Position
        end
    end)
    titleBar.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1
        or inp.UserInputType == Enum.UserInputType.Touch then
            draggingPanel = false
        end
    end)
    UserInputService.InputChanged:Connect(function(inp)
        if draggingPanel and (inp.UserInputType == Enum.UserInputType.MouseMovement
        or inp.UserInputType == Enum.UserInputType.Touch) then
            local delta = inp.Position - dragStart
            panel.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + delta.X,
                startPos.Y.Scale, startPos.Y.Offset + delta.Y
            )
        end
    end)
end

-- ══════════════════════════════════════════════
--  TARGET ACQUISITION
-- ══════════════════════════════════════════════
local lockedTarget = nil
local prevCamCF    = Camera.CFrame

local function getHitboxPart(char)
    if CFG.HITBOX == "head" then
        return char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
    end
    return char:FindFirstChild("HumanoidRootPart")
end

local function wallCheck(origin, target)
    local params = RaycastParams.new()
    params.FilterDescendantsInstances = {LP.Character}
    params.FilterType = Enum.RaycastFilterType.Exclude
    local result = workspace:Raycast(origin, target - origin, params)
    if not result then return true end
    for _, p in Players:GetPlayers() do
        if p.Character and result.Instance:IsDescendantOf(p.Character) then
            return true
        end
    end
    return false
end

local function getScreenCenter()
    -- Use AbsoluteSize of screenGui rather than Camera.ViewportSize
    -- to stay correct across mobile safe-area offsets
    local vp = Camera.ViewportSize
    return Vector2.new(vp.X * 0.5, vp.Y * 0.5)
end

local function pickTarget()
    local lchar = LP.Character
    if not lchar then return nil end
    local lhrp  = lchar:FindFirstChild("HumanoidRootPart")
    if not lhrp then return nil end
    local center = getScreenCenter()

    local best, bestScore = nil, math.huge

    for _, p in Players:GetPlayers() do
        if p == LP then continue end
        local char = p.Character
        if not char then continue end
        local hum  = char:FindFirstChildOfClass("Humanoid")
        if not hum or hum.Health <= 0 then continue end
        local hrp  = char:FindFirstChild("HumanoidRootPart")
        if not hrp then continue end

        local predicted = hrp.Position
        if CFG.PREDICTION_ENABLED then
            predicted = predicted + hrp.AssemblyLinearVelocity * CFG.PREDICTION_FACTOR
        end

        local sp, onScreen = Camera:WorldToViewportPoint(predicted)
        if not onScreen then continue end

        local sv2   = Vector2.new(sp.X, sp.Y)
        local dist2d = (sv2 - center).Magnitude
        if dist2d > CFG.FOV_RADIUS then continue end

        if CFG.WALL_CHECK and not wallCheck(Camera.CFrame.Position, predicted) then continue end

        local score
        if CFG.TARGET_PRIORITY == "crosshair" then
            score = dist2d
        elseif CFG.TARGET_PRIORITY == "distance" then
            score = (hrp.Position - lhrp.Position).Magnitude
        else
            score = hum.Health
        end

        if score < bestScore then
            bestScore = score
            best = p
        end
    end
    return best
end

-- ══════════════════════════════════════════════
--  SILENT AIM CORE
-- ══════════════════════════════════════════════
local function redirectShot()
    if not CFG.SILENT_AIM_ENABLED then return end
    if not lockedTarget then return end
    if math.random(1, 100) > CFG.HIT_CHANCE then return end

    local char = LP.Character
    if not char then return end
    local be   = char:FindFirstChild("BodyEffects")
    if not be  then return end
    local mpv  = be:FindFirstChild("MousePos")
    if not mpv then return end

    local tc   = lockedTarget.Character
    if not tc  then return end
    local part = getHitboxPart(tc)
    if not part then return end

    local aimPos = part.Position
    if CFG.PREDICTION_ENABLED then
        local hrp = tc:FindFirstChild("HumanoidRootPart")
        if hrp then
            aimPos = aimPos + hrp.AssemblyLinearVelocity * CFG.PREDICTION_FACTOR
        end
    end

    if CFG.RECOIL_COMP then
        local delta = Camera.CFrame:ToObjectSpace(prevCamCF)
        local rx, ry, _ = delta:ToEulerAnglesXYZ()
        aimPos = aimPos + Vector3.new(-rx, -ry, 0) * 5
    end

    mpv.Value = aimPos
end

-- ══════════════════════════════════════════════
--  HOOK TOOLS
-- ══════════════════════════════════════════════
local function hookTool(tool)
    tool.Activated:Connect(redirectShot)
end

local function hookCharacter(char)
    char:WaitForChild("HumanoidRootPart", 10)
    for _, t in char:GetChildren() do
        if t:IsA("Tool") then hookTool(t) end
    end
    char.ChildAdded:Connect(function(c)
        if c:IsA("Tool") then hookTool(c) end
    end)
end

if LP.Character then task.spawn(hookCharacter, LP.Character) end
LP.CharacterAdded:Connect(hookCharacter)

if IS_MOBILE then
    local CAS = game:GetService("ContextActionService")
    CAS:BindAction("SA_Tap", function(_, state)
        if state == Enum.UserInputState.Begin then redirectShot() end
        return Enum.ContextActionResult.Pass
    end, false, Enum.UserInputType.Touch)
end

-- ══════════════════════════════════════════════
--  RENDER LOOP
-- ══════════════════════════════════════════════
RunService.RenderStepped:Connect(function()
    prevCamCF = Camera.CFrame

    -- FOV circle size (radius may change via slider)
    fovHolder.Size = UDim2.new(0, CFG.FOV_RADIUS * 2, 0, CFG.FOV_RADIUS * 2)
    -- Position stays at UDim2(0.5,0, 0.5,0) which is true screen center
    -- because IgnoreGuiInset=true removes the topbar shift

    -- validate lock
    if lockedTarget then
        local c   = lockedTarget.Character
        local hum = c and c:FindFirstChildOfClass("Humanoid")
        if not c or not hum or hum.Health <= 0 then
            lockedTarget = nil
        else
            local hrp = c:FindFirstChild("HumanoidRootPart")
            if hrp then
                local sp, onScreen = Camera:WorldToViewportPoint(hrp.Position)
                local center = getScreenCenter()
                if not onScreen or (Vector2.new(sp.X,sp.Y)-center).Magnitude > CFG.FOV_RADIUS then
                    lockedTarget = nil
                end
            end
        end
    end

    if not lockedTarget then lockedTarget = pickTarget() end

    -- tracer
    if CFG.TRACER_ENABLED and lockedTarget then
        local c   = lockedTarget.Character
        local hrp = c and c:FindFirstChild("HumanoidRootPart")
        local hum = c and c:FindFirstChildOfClass("Humanoid")
        if hrp then
            local sp, onScreen = Camera:WorldToViewportPoint(hrp.Position)
            if onScreen then
                local vp     = Camera.ViewportSize
                local bottom = Vector2.new(vp.X * 0.5, vp.Y)
                local tgt    = Vector2.new(sp.X, sp.Y)
                updateTracerLine(bottom, tgt)
                tracerFrame.BackgroundColor3 = Color3.fromRGB(255,50,50)
                local hp = hum and math.floor(hum.Health) or 0
                tracerLabel.Text    = lockedTarget.Name .. "  [" .. hp .. " HP]"
                tracerLabel.Visible = true
                return
            end
        end
    end

    -- no target or tracer off
    tracerFrame.Visible  = false
    tracerLabel.Visible  = false
end)
