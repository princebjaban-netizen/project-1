-- SilentAim v6.0 | Da Hood | Mobile + PC

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Camera = workspace.CurrentCamera
local lp = Players.LocalPlayer
local mouse = lp:GetMouse()

local cfg = {
    enabled = false,
    fov = 120,
    target_part = "Head",
    parts = {"Head","HumanoidRootPart","UpperTorso","Torso","LowerTorso","Random"},
    show_fov = true,
    show_line = true,
    prediction = 0.14,
    fov_color = Color3.fromRGB(255, 220, 0),
    line_color = Color3.fromRGB(255, 60, 60),
    locked_target = nil,
    panel_open = false,
    visible_check = true,   -- skip target if LOS is blocked
    dead_check = true,      -- skip target if dead (Humanoid.Health==0 OR BodyEffects.Died==true)
}

local vel_cache, pos_cache = {}, {}
local spoof_pos = nil

-- Roblox top bar is ~36px; Drawing layer origin matches raw screen, not IgnoreGuiInset viewport.
-- Subtract inset so FOV circle lands on true screen center.
local INSET_Y = 36

local function screen_pos(part)
    local ok, pos = pcall(function() return Camera:WorldToViewportPoint(part.Position) end)
    if ok then return Vector2.new(pos.X, pos.Y), pos.Z end
    return nil, nil
end

local function pick_part(char, name)
    if name == "Random" then
        local pool = {}
        for _, n in ipairs({"Head","HumanoidRootPart","UpperTorso","Torso","LowerTorso"}) do
            if char:FindFirstChild(n) then table.insert(pool, char[n]) end
        end
        if #pool == 0 then return nil end
        return pool[math.random(1, #pool)]
    end
    return char:FindFirstChild(name)
end

-- Dead check: Humanoid.Health==0 OR Da Hood's BodyEffects.Died BoolValue
local function is_dead(char, hum)
    if hum.Health <= 0 then return true end
    local be = char:FindFirstChild("BodyEffects")
    if be then
        local died = be:FindFirstChild("Died")
        if died and died.Value then return true end
    end
    return false
end

-- Visible check: raycast camera → part; any hit outside the target character = occluded.
-- Uses FindPartOnRayWithIgnoreList to skip lp's character and the camera itself.
local RAY_IGNORE_PARAMS = RaycastParams.new()
RAY_IGNORE_PARAMS.FilterType = Enum.RaycastFilterType.Exclude
local function is_visible(part, target_char)
    local origin = Camera.CFrame.Position
    local direction = part.Position - origin
    local dist = direction.Magnitude
    if dist < 0.1 then return true end

    -- Exclude local player's character so our own parts don't block the ray
    local lp_char = lp.Character
    local exclude = {target_char}
    if lp_char then table.insert(exclude, lp_char) end
    RAY_IGNORE_PARAMS.FilterDescendantsInstances = exclude
    RAY_IGNORE_PARAMS.FilterType = Enum.RaycastFilterType.Exclude

    local result = workspace:Raycast(origin, direction.Unit * dist, RAY_IGNORE_PARAMS)
    -- If nothing hit, or what was hit is inside the target character → visible
    if not result then return true end
    return result.Instance and result.Instance:IsDescendantOf(target_char)
end

local function closest_target()
    -- FOV measured from raw screen center (Drawing coords), accounting for inset
    local vp = Camera.ViewportSize
    local vpx = vp.X > 0 and vp.X or 800
    local vpy = vp.Y > 0 and vp.Y or 600
    local center = Vector2.new(vpx / 2, vpy / 2 + INSET_Y / 2)
    local best_dist, best_part, best_player = math.huge, nil, nil
    for _, p in ipairs(Players:GetPlayers()) do
        if p == lp then continue end
        local char = p.Character
        if not char then continue end
        local hum = char:FindFirstChildOfClass("Humanoid")
        if not hum then continue end
        if cfg.dead_check and is_dead(char, hum) then continue end
        local part = pick_part(char, cfg.target_part)
        if not part then continue end
        local sp, depth = screen_pos(part)
        if not sp or depth <= 0 then continue end
        local dist = (sp - center).Magnitude
        if dist <= cfg.fov then
            if cfg.visible_check and not is_visible(part, char) then continue end
        end
        if dist < best_dist and dist <= cfg.fov then
            best_dist = dist
            best_part = part
            best_player = p
        end
    end
    cfg.locked_target = best_player
    return best_part
end

local function predicted_pos(part)
    local id = part:GetDebugId()
    local now = tick()
    local cur = part.Position
    local vel = Vector3.new(0,0,0)
    if pos_cache[id] and vel_cache[id] then
        local dt = now - vel_cache[id].t
        if dt > 0 and dt < 0.5 then vel = (cur - pos_cache[id]) / dt end
    end
    pos_cache[id] = cur
    vel_cache[id] = {t = now}
    local ping_ok, ping_val = pcall(function()
        return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue() / 1000
    end)
    local ping = (ping_ok and ping_val or 0.08) + 0.03
    return cur + vel * math.clamp(cfg.prediction + ping, 0, 0.5)
end

-- Hook 1: mouse.Hit metamethod
pcall(function()
    local mt = getrawmetatable(mouse)
    local old = mt.__index
    setreadonly(mt, false)
    mt.__index = newcclosure(function(self, key)
        if cfg.enabled and spoof_pos then
            if key == "Hit" then return CFrame.new(spoof_pos) end
            if key == "UnitRay" then
                local o = Camera.CFrame.Position
                return Ray.new(o, (spoof_pos - o).Unit)
            end
        end
        return old(self, key)
    end)
    setreadonly(mt, true)
end)

-- Hook 2: RemoteFunction MOUSEPOS
task.spawn(function()
    local RS = game:GetService("ReplicatedStorage")
    local rf_folder = RS:WaitForChild("RemoteFunction", 10)
    if not rf_folder then return end
    local rf = rf_folder:WaitForChild("RemoteFunction", 10)
    if not rf then return end
    local old_cb = rf.OnClientInvoke
    rf.OnClientInvoke = function(subject, ...)
        if subject == "MOUSEPOS" and cfg.enabled and spoof_pos then return spoof_pos end
        if old_cb then return old_cb(subject, ...) end
        return mouse.Hit.p
    end
end)

-- Hook 3: BodyEffects.MousePos.Value direct write
local function hook_mousepos(char)
    local be = char:WaitForChild("BodyEffects", 10)
    if not be then return end
    local mp = be:WaitForChild("MousePos", 10)
    if not mp then return end
    RunService.RenderStepped:Connect(function()
        if cfg.enabled and spoof_pos then mp.Value = spoof_pos end
    end)
end
task.spawn(function()
    hook_mousepos(lp.Character or lp.CharacterAdded:Wait())
    lp.CharacterAdded:Connect(hook_mousepos)
end)

-- Drawing
local fov_draw = Drawing.new("Circle")
fov_draw.Visible = true
fov_draw.Radius = cfg.fov
fov_draw.Color = cfg.fov_color
fov_draw.Thickness = 1.5
fov_draw.Filled = false
fov_draw.NumSides = 64

local line_draw = Drawing.new("Line")
line_draw.Visible = false
line_draw.Color = cfg.line_color
line_draw.Thickness = 1.5
line_draw.Transparency = 1

local dot_draw = Drawing.new("Circle")
dot_draw.Visible = false
dot_draw.Radius = 4
dot_draw.Color = cfg.line_color
dot_draw.Filled = true
dot_draw.Transparency = 1
dot_draw.Thickness = 1
dot_draw.NumSides = 16

local target_box = Drawing.new("Square")
target_box.Visible = false
target_box.Color = Color3.fromRGB(255, 80, 80)
target_box.Thickness = 1.2
target_box.Filled = false
target_box.Transparency = 1

-- ============================================================
--  MOVEMENT BACKEND  (fly / speed / jump)
-- ============================================================
local mov = {
    fly_enabled   = false,
    fly_speed     = 60,
    speed_enabled = false,
    walk_speed    = 50,
    jump_enabled  = false,
    jump_power    = 80,
}

-- BodyVelocity + BodyGyro for fly
local fly_bv, fly_bg = nil, nil

local function stop_fly()
    if fly_bv and fly_bv.Parent then fly_bv:Destroy() end
    if fly_bg and fly_bg.Parent then fly_bg:Destroy() end
    fly_bv, fly_bg = nil, nil
    local char = lp.Character
    if char then
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum then hum.PlatformStand = false end
    end
end

local function start_fly()
    local char = lp.Character
    if not char then return end
    local root = char:FindFirstChild("HumanoidRootPart")
    local hum  = char:FindFirstChildOfClass("Humanoid")
    if not root or not hum then return end
    hum.PlatformStand = true

    fly_bv = Instance.new("BodyVelocity")
    fly_bv.Velocity = Vector3.zero
    fly_bv.MaxForce = Vector3.new(1e5,1e5,1e5)
    fly_bv.Parent = root

    fly_bg = Instance.new("BodyGyro")
    fly_bg.MaxTorque = Vector3.new(1e5,1e5,1e5)
    fly_bg.D = 100
    fly_bg.Parent = root
end

RunService.RenderStepped:Connect(function()
    if mov.fly_enabled then
        local char = lp.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if root and fly_bv and fly_bv.Parent then
            local cf = Camera.CFrame
            local mv = Vector3.zero
            if UserInputService:IsKeyDown(Enum.KeyCode.W) or UserInputService:IsKeyDown(Enum.KeyCode.Up) then
                mv = mv + cf.LookVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.Down) then
                mv = mv - cf.LookVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.A) then mv = mv - cf.RightVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) then mv = mv + cf.RightVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.Space) then mv = mv + Vector3.yAxis end
            if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then mv = mv - Vector3.yAxis end
            fly_bv.Velocity = mv.Magnitude > 0 and mv.Unit * mov.fly_speed or Vector3.zero
            fly_bg.CFrame   = cf
        end
    end
end)

local function apply_speed()
    local char = lp.Character
    if not char then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    hum.WalkSpeed = mov.speed_enabled and mov.walk_speed or 16
end

local function apply_jump()
    local char = lp.Character
    if not char then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    hum.JumpPower = mov.jump_enabled and mov.jump_power or 50
end

lp.CharacterAdded:Connect(function(char)
    char:WaitForChild("Humanoid", 10)
    task.wait(0.5)
    apply_speed()
    apply_jump()
    if mov.fly_enabled then start_fly() end
end)

-- ============================================================
--  GUI
-- ============================================================
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "SilentAimGui"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.DisplayOrder = 999
local ok_sg = pcall(function() ScreenGui.Parent = game:GetService("CoreGui") end)
if not ok_sg then ScreenGui.Parent = lp.PlayerGui end

-- ============================================================
--  COLOURS
-- ============================================================
local C = {
    win_bg    = Color3.fromRGB(18, 17, 28),
    win_top   = Color3.fromRGB(26, 24, 40),
    border    = Color3.fromRGB(90, 70, 190),
    card_bg   = Color3.fromRGB(32, 30, 50),
    card_bdr  = Color3.fromRGB(70, 58, 120),
    tab_idle  = Color3.fromRGB(28, 26, 44),
    tab_act   = Color3.fromRGB(90, 70, 190),
    text_hi   = Color3.fromRGB(240, 238, 255),
    text_dim  = Color3.fromRGB(160, 155, 200),
    tog_on    = Color3.fromRGB(70, 210, 110),
    tog_off   = Color3.fromRGB(70, 62, 100),
    sli_fill  = Color3.fromRGB(100, 82, 230),
    sli_track = Color3.fromRGB(50, 46, 78),
    sli_knob  = Color3.fromRGB(210, 205, 255),
    dd_bg     = Color3.fromRGB(44, 40, 70),
    dot_on    = Color3.fromRGB(70, 220, 110),
    dot_off   = Color3.fromRGB(90, 85, 120),
}

-- ============================================================
--  WINDOW  (360 × 320, centred, draggable by title bar)
-- ============================================================
local WIN_W, WIN_H = 360, 320

local Win = Instance.new("Frame")
Win.Size = UDim2.new(0, WIN_W, 0, WIN_H)
Win.AnchorPoint = Vector2.new(0.5, 0.5)
Win.Position = UDim2.new(0.5, 0, 0.5, 0)
Win.BackgroundColor3 = C.win_bg
Win.BorderSizePixel = 0
Win.Active = true
Win.ZIndex = 10
Win.Parent = ScreenGui
Instance.new("UICorner", Win).CornerRadius = UDim.new(0, 12)
local ws = Instance.new("UIStroke", Win)
ws.Color = C.border; ws.Thickness = 1.5

-- Title bar (drag handle)
local TitleBar = Instance.new("Frame")
TitleBar.Size = UDim2.new(1, 0, 0, 38)
TitleBar.BackgroundColor3 = C.win_top
TitleBar.BorderSizePixel = 0
TitleBar.ZIndex = 11
TitleBar.Parent = Win
Instance.new("UICorner", TitleBar).CornerRadius = UDim.new(0, 12)
-- cover bottom corners of TitleBar so it's flush with Win body
local TitleFill = Instance.new("Frame")
TitleFill.Size = UDim2.new(1, 0, 0, 12)
TitleFill.Position = UDim2.new(0, 0, 1, -12)
TitleFill.BackgroundColor3 = C.win_top
TitleFill.BorderSizePixel = 0
TitleFill.ZIndex = 11
TitleFill.Parent = TitleBar

local TitleLbl = Instance.new("TextLabel")
TitleLbl.Size = UDim2.new(1, -80, 1, 0)
TitleLbl.Position = UDim2.new(0, 12, 0, 0)
TitleLbl.BackgroundTransparency = 1
TitleLbl.Text = "🎯  SILENT AIM"
TitleLbl.TextColor3 = C.text_hi
TitleLbl.TextSize = 14
TitleLbl.Font = Enum.Font.GothamBold
TitleLbl.TextXAlignment = Enum.TextXAlignment.Left
TitleLbl.ZIndex = 12
TitleLbl.Parent = TitleBar

-- Status dot + target label in title bar
local StatusDot = Instance.new("Frame")
StatusDot.Size = UDim2.new(0, 9, 0, 9)
StatusDot.AnchorPoint = Vector2.new(1, 0.5)
StatusDot.Position = UDim2.new(1, -44, 0.5, 0)
StatusDot.BackgroundColor3 = C.dot_off
StatusDot.BorderSizePixel = 0
StatusDot.ZIndex = 12
StatusDot.Parent = TitleBar
Instance.new("UICorner", StatusDot).CornerRadius = UDim.new(1, 0)

local TargetLabel = Instance.new("TextLabel")
TargetLabel.Size = UDim2.new(0, 130, 1, 0)
TargetLabel.AnchorPoint = Vector2.new(1, 0)
TargetLabel.Position = UDim2.new(1, -56, 0, 0)
TargetLabel.BackgroundTransparency = 1
TargetLabel.Text = "No Target"
TargetLabel.TextColor3 = C.text_dim
TargetLabel.TextSize = 10
TargetLabel.Font = Enum.Font.Gotham
TargetLabel.TextXAlignment = Enum.TextXAlignment.Right
TargetLabel.ZIndex = 12
TargetLabel.Parent = TitleBar

-- Close button
local CloseBtn = Instance.new("TextButton")
CloseBtn.Size = UDim2.new(0, 28, 0, 28)
CloseBtn.AnchorPoint = Vector2.new(1, 0.5)
CloseBtn.Position = UDim2.new(1, -6, 0.5, 0)
CloseBtn.BackgroundColor3 = Color3.fromRGB(180, 60, 60)
CloseBtn.Text = "✕"
CloseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
CloseBtn.TextSize = 13
CloseBtn.Font = Enum.Font.GothamBold
CloseBtn.BorderSizePixel = 0
CloseBtn.ZIndex = 13
CloseBtn.Parent = TitleBar
Instance.new("UICorner", CloseBtn).CornerRadius = UDim.new(0, 6)
CloseBtn.MouseButton1Click:Connect(function() Win.Visible = false end)

-- Drag logic (title bar)
local drag_active, drag_start, drag_origin = false, Vector2.new(), Vector2.new()
local drag_tid = nil
local function drag_began(i)
    local ut = i.UserInputType
    if ut == Enum.UserInputType.MouseButton1 or ut == Enum.UserInputType.Touch then
        drag_active = true
        drag_tid = (ut == Enum.UserInputType.Touch) and i or nil
        drag_start = Vector2.new(i.Position.X, i.Position.Y)
        drag_origin = Vector2.new(Win.Position.X.Offset, Win.Position.Y.Offset)
    end
end
local function drag_changed(i)
    if not drag_active then return end
    local ut = i.UserInputType
    if ut ~= Enum.UserInputType.MouseMovement and not (ut == Enum.UserInputType.Touch and i == drag_tid) then return end
    local vp = Camera.ViewportSize
    local vpx = vp.X > 0 and vp.X or 800
    local vpy = vp.Y > 0 and vp.Y or 600
    local dx = i.Position.X - drag_start.X
    local dy = i.Position.Y - drag_start.Y
    local nx = math.clamp(drag_origin.X + dx, -WIN_W/2, vpx - WIN_W/2)
    local ny = math.clamp(drag_origin.Y + dy, -WIN_H/2, vpy - WIN_H/2)
    Win.Position = UDim2.new(0, nx, 0, ny)
end
local function drag_ended(i)
    if not drag_active then return end
    local ut = i.UserInputType
    if ut == Enum.UserInputType.MouseButton1 or (ut == Enum.UserInputType.Touch and i == drag_tid) then
        drag_active = false; drag_tid = nil
    end
end
TitleBar.InputBegan:Connect(drag_began)
UserInputService.InputChanged:Connect(drag_changed)
UserInputService.InputEnded:Connect(drag_ended)

-- Reopen button (shown when window is hidden)
local ReopenBtn = Instance.new("TextButton")
ReopenBtn.Size = UDim2.new(0, 48, 0, 48)
ReopenBtn.Position = UDim2.new(0, 16, 0, 80)
ReopenBtn.BackgroundColor3 = Color3.fromRGB(55, 42, 112)
ReopenBtn.Text = "🎯"
ReopenBtn.TextSize = 20
ReopenBtn.Font = Enum.Font.GothamBold
ReopenBtn.BorderSizePixel = 0
ReopenBtn.ZIndex = 10
ReopenBtn.Visible = false
ReopenBtn.Parent = ScreenGui
Instance.new("UICorner", ReopenBtn).CornerRadius = UDim.new(1, 0)
local ros = Instance.new("UIStroke", ReopenBtn)
ros.Color = C.border; ros.Thickness = 1.5
CloseBtn.MouseButton1Click:Connect(function() ReopenBtn.Visible = true end)
ReopenBtn.MouseButton1Click:Connect(function() Win.Visible = true; ReopenBtn.Visible = false end)

-- Drag the reopen button too
local rb_drag, rb_dp, rb_moved, rb_tid = false, Vector2.new(), false, nil
ReopenBtn.InputBegan:Connect(function(i)
    local ut = i.UserInputType
    if ut == Enum.UserInputType.MouseButton1 or ut == Enum.UserInputType.Touch then
        rb_drag=true; rb_moved=false; rb_tid=(ut==Enum.UserInputType.Touch) and i or nil
        rb_dp = Vector2.new(i.Position.X - ReopenBtn.AbsolutePosition.X, i.Position.Y - ReopenBtn.AbsolutePosition.Y)
    end
end)
UserInputService.InputChanged:Connect(function(i)
    if not rb_drag then return end
    local ut = i.UserInputType
    if ut ~= Enum.UserInputType.MouseMovement and not (ut==Enum.UserInputType.Touch and i==rb_tid) then return end
    local vp = Camera.ViewportSize
    local vpx = vp.X>0 and vp.X or 800; local vpy = vp.Y>0 and vp.Y or 600
    if math.abs(i.Position.X-rb_dp.X-ReopenBtn.AbsolutePosition.X)>4
    or math.abs(i.Position.Y-rb_dp.Y-ReopenBtn.AbsolutePosition.Y)>4 then rb_moved=true end
    ReopenBtn.Position = UDim2.new(0,
        math.clamp(i.Position.X-rb_dp.X, 0, vpx-48), 0,
        math.clamp(i.Position.Y-rb_dp.Y, 0, vpy-48))
end)
UserInputService.InputEnded:Connect(function(i)
    if not rb_drag then return end
    local ut = i.UserInputType
    if ut==Enum.UserInputType.MouseButton1 or (ut==Enum.UserInputType.Touch and i==rb_tid) then
        if not rb_moved then
            Win.Visible = true; ReopenBtn.Visible = false
        end
        rb_drag=false; rb_moved=false; rb_tid=nil
    end
end)

-- ============================================================
--  TAB BAR  (3 tabs: Aim | Movement | Visuals)
-- ============================================================
local TAB_H = 34
local TabBar = Instance.new("Frame")
TabBar.Size = UDim2.new(1, -16, 0, TAB_H)
TabBar.Position = UDim2.new(0, 8, 0, 44)
TabBar.BackgroundTransparency = 1
TabBar.ZIndex = 11
TabBar.Parent = Win

local TabLayout = Instance.new("UIListLayout", TabBar)
TabLayout.FillDirection = Enum.FillDirection.Horizontal
TabLayout.SortOrder = Enum.SortOrder.LayoutOrder
TabLayout.Padding = UDim.new(0, 6)

-- Content area below tabs
local Content = Instance.new("ScrollingFrame")
Content.Size = UDim2.new(1, -16, 1, -(44 + TAB_H + 12))
Content.Position = UDim2.new(0, 8, 0, 44 + TAB_H + 6)
Content.BackgroundTransparency = 1
Content.BorderSizePixel = 0
Content.ScrollBarThickness = 3
Content.ScrollBarImageColor3 = C.border
Content.ScrollingDirection = Enum.ScrollingDirection.Y
Content.CanvasSize = UDim2.new(1, 0, 0, 0)
Content.AutomaticCanvasSize = Enum.AutomaticSize.Y
Content.ZIndex = 11
Content.Parent = Win

local ContentLayout = Instance.new("UIListLayout", Content)
ContentLayout.SortOrder = Enum.SortOrder.LayoutOrder
ContentLayout.Padding = UDim.new(0, 8)

-- ============================================================
--  WIDGET FACTORIES  (parent = Content)
-- ============================================================
local function make_row(label_text, order)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 52)
    row.BackgroundColor3 = C.card_bg
    row.BorderSizePixel = 0
    row.LayoutOrder = order
    row.ZIndex = 12
    row.Parent = Content
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
    local rs = Instance.new("UIStroke", row)
    rs.Color = C.card_bdr; rs.Thickness = 1

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0.6, 0, 1, 0)
    lbl.Position = UDim2.new(0, 10, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = label_text
    lbl.TextColor3 = C.text_hi
    lbl.TextSize = 13
    lbl.Font = Enum.Font.GothamBold
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.ZIndex = 13
    lbl.Parent = row
    return row
end

-- Toggle row
local function make_toggle(label_text, state, order, callback)
    local row = make_row(label_text, order)
    local track = Instance.new("Frame")
    track.Size = UDim2.new(0, 46, 0, 24)
    track.AnchorPoint = Vector2.new(1, 0.5)
    track.Position = UDim2.new(1, -10, 0.5, 0)
    track.BackgroundColor3 = state and C.tog_on or C.tog_off
    track.BorderSizePixel = 0
    track.ZIndex = 13
    track.Parent = row
    Instance.new("UICorner", track).CornerRadius = UDim.new(0, 12)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 18, 0, 18)
    knob.Position = state and UDim2.new(1,-21,0.5,-9) or UDim2.new(0,3,0.5,-9)
    knob.BackgroundColor3 = Color3.fromRGB(255,255,255)
    knob.BorderSizePixel = 0
    knob.ZIndex = 14
    knob.Parent = track
    Instance.new("UICorner", knob).CornerRadius = UDim.new(0, 9)

    local active = state
    local ti = TweenInfo.new(0.14, Enum.EasingStyle.Quad)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1,0,1,0)
    btn.BackgroundTransparency = 1
    btn.Text = ""
    btn.ZIndex = 15
    btn.Parent = row
    btn.MouseButton1Click:Connect(function()
        active = not active
        TweenService:Create(track, ti, {BackgroundColor3 = active and C.tog_on or C.tog_off}):Play()
        TweenService:Create(knob, ti, {Position = active and UDim2.new(1,-21,0.5,-9) or UDim2.new(0,3,0.5,-9)}):Play()
        callback(active)
    end)
end

-- Slider row
local function make_slider(label_text, min_v, max_v, default_v, fmt, order, callback)
    local row = make_row(label_text, order)
    row.Size = UDim2.new(1, 0, 0, 62)

    local val_lbl = Instance.new("TextLabel")
    val_lbl.Size = UDim2.new(0.38, 0, 0, 20)
    val_lbl.AnchorPoint = Vector2.new(1, 0)
    val_lbl.Position = UDim2.new(1, -10, 0, 6)
    val_lbl.BackgroundTransparency = 1
    val_lbl.Text = string.format(fmt, default_v)
    val_lbl.TextColor3 = C.sli_fill
    val_lbl.TextSize = 13
    val_lbl.Font = Enum.Font.GothamBold
    val_lbl.TextXAlignment = Enum.TextXAlignment.Right
    val_lbl.ZIndex = 13
    val_lbl.Parent = row

    local track = Instance.new("Frame")
    track.Size = UDim2.new(1, -20, 0, 8)
    track.Position = UDim2.new(0, 10, 1, -20)
    track.BackgroundColor3 = C.sli_track
    track.BorderSizePixel = 0
    track.ZIndex = 13
    track.Parent = row
    Instance.new("UICorner", track).CornerRadius = UDim.new(0, 4)

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new((default_v-min_v)/(max_v-min_v), 0, 1, 0)
    fill.BackgroundColor3 = C.sli_fill
    fill.BorderSizePixel = 0
    fill.ZIndex = 14
    fill.Parent = track
    Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 4)

    local knob = Instance.new("TextButton")
    knob.Size = UDim2.new(0, 16, 0, 16)
    knob.AnchorPoint = Vector2.new(0.5, 0.5)
    knob.Position = UDim2.new((default_v-min_v)/(max_v-min_v), 0, 0.5, 0)
    knob.BackgroundColor3 = C.sli_knob
    knob.Text = ""; knob.BorderSizePixel = 0
    knob.ZIndex = 15
    knob.Parent = track
    Instance.new("UICorner", knob).CornerRadius = UDim.new(0, 8)

    local sliding, slide_tid = false, nil
    local function set_x(ax)
        local ratio = math.clamp((ax - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
        local val = math.floor(min_v + ratio*(max_v-min_v))
        fill.Size = UDim2.new(ratio, 0, 1, 0)
        knob.Position = UDim2.new(ratio, 0, 0.5, 0)
        val_lbl.Text = string.format(fmt, val)
        callback(val)
    end
    knob.InputBegan:Connect(function(i)
        if i.UserInputType==Enum.UserInputType.MouseButton1 then sliding=true;slide_tid=nil
        elseif i.UserInputType==Enum.UserInputType.Touch then sliding=true;slide_tid=i end
    end)
    track.InputBegan:Connect(function(i)
        if i.UserInputType==Enum.UserInputType.MouseButton1 then sliding=true;slide_tid=nil;set_x(i.Position.X)
        elseif i.UserInputType==Enum.UserInputType.Touch then sliding=true;slide_tid=i;set_x(i.Position.X) end
    end)
    UserInputService.InputChanged:Connect(function(i)
        if not sliding then return end
        if i.UserInputType==Enum.UserInputType.MouseMovement then set_x(i.Position.X)
        elseif i.UserInputType==Enum.UserInputType.Touch and i==slide_tid then set_x(i.Position.X) end
    end)
    UserInputService.InputEnded:Connect(function(i)
        if i.UserInputType==Enum.UserInputType.MouseButton1 or (i.UserInputType==Enum.UserInputType.Touch and i==slide_tid) then
            sliding=false; slide_tid=nil
        end
    end)
end

-- Dropdown row
local function make_dropdown(label_text, options, default, order, callback)
    local row = make_row(label_text, order)
    row.Size = UDim2.new(1, 0, 0, 52)
    row.ClipsDescendants = false

    local sel = Instance.new("TextButton")
    sel.Size = UDim2.new(0, 130, 0, 28)
    sel.AnchorPoint = Vector2.new(1, 0.5)
    sel.Position = UDim2.new(1, -10, 0.5, 0)
    sel.BackgroundColor3 = C.dd_bg
    sel.Text = default.." ▾"
    sel.TextColor3 = C.text_hi
    sel.TextSize = 12
    sel.Font = Enum.Font.Gotham
    sel.BorderSizePixel = 0
    sel.ZIndex = 16
    sel.Parent = row
    Instance.new("UICorner", sel).CornerRadius = UDim.new(0, 6)

    local dd_open = false
    local opt_frames = {}
    local function close_dd()
        for _, f in ipairs(opt_frames) do f:Destroy() end
        opt_frames = {}; dd_open = false
    end
    sel.MouseButton1Click:Connect(function()
        if dd_open then close_dd() return end
        dd_open = true
        for idx, opt in ipairs(options) do
            local ob = Instance.new("TextButton")
            ob.Size = UDim2.new(1, 0, 0, 28)
            ob.Position = UDim2.new(0, 0, 1, (idx-1)*30)
            ob.BackgroundColor3 = C.dd_bg
            ob.Text = opt
            ob.TextColor3 = C.text_hi
            ob.TextSize = 12
            ob.Font = Enum.Font.Gotham
            ob.BorderSizePixel = 0
            ob.ZIndex = 20
            ob.Parent = sel
            Instance.new("UICorner", ob).CornerRadius = UDim.new(0, 6)
            ob.MouseButton1Click:Connect(function()
                sel.Text = opt.." ▾"
                callback(opt)
                close_dd()
            end)
            table.insert(opt_frames, ob)
        end
    end)
end

-- ============================================================
--  TAB SYSTEM
-- ============================================================
local tab_pages = {}   -- name → {frame, btn}
local active_tab = nil

local function make_tab(name, label, layout_order)
    -- tab button
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 100, 1, 0)
    btn.BackgroundColor3 = C.tab_idle
    btn.Text = label
    btn.TextColor3 = C.text_dim
    btn.TextSize = 12
    btn.Font = Enum.Font.GothamBold
    btn.BorderSizePixel = 0
    btn.LayoutOrder = layout_order
    btn.ZIndex = 12
    btn.Parent = TabBar
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)

    tab_pages[name] = {btn = btn}

    btn.MouseButton1Click:Connect(function()
        -- deactivate all
        for n, t in pairs(tab_pages) do
            t.btn.BackgroundColor3 = C.tab_idle
            t.btn.TextColor3 = C.text_dim
            if t.frame then t.frame.Visible = false end
        end
        -- activate this
        btn.BackgroundColor3 = C.tab_act
        btn.TextColor3 = C.text_hi
        active_tab = name
        -- show correct content
        if tab_pages[name].frame then tab_pages[name].frame.Visible = true end
    end)
end

make_tab("aim",      "🎯 Aim",      1)
make_tab("movement", "🏃 Movement", 2)
make_tab("visuals",  "👁 Visuals",  3)

-- Each tab gets a Frame inside Content that acts as its page
-- (Content itself is always visible; pages swap visibility)
local function tab_page(name)
    local f = Instance.new("Frame")
    f.Size = UDim2.new(1, 0, 0, 0)
    f.AutomaticSize = Enum.AutomaticSize.Y
    f.BackgroundTransparency = 1
    f.BorderSizePixel = 0
    f.Visible = false
    f.LayoutOrder = 1
    f.Parent = Content
    local fl = Instance.new("UIListLayout", f)
    fl.SortOrder = Enum.SortOrder.LayoutOrder
    fl.Padding = UDim.new(0, 8)
    tab_pages[name].frame = f
    -- factory helpers that target this page
    local n = 0
    local function tog(lbl, state, cb) n=n+1
        local row = make_row(lbl, n)
        row.Parent = f
        -- clone toggle internals (reuse make_toggle logic inline)
        local track = Instance.new("Frame")
        track.Size = UDim2.new(0,46,0,24)
        track.AnchorPoint = Vector2.new(1,0.5)
        track.Position = UDim2.new(1,-10,0.5,0)
        track.BackgroundColor3 = state and C.tog_on or C.tog_off
        track.BorderSizePixel = 0; track.ZIndex = 13; track.Parent = row
        Instance.new("UICorner", track).CornerRadius = UDim.new(0,12)
        local knob = Instance.new("Frame")
        knob.Size = UDim2.new(0,18,0,18)
        knob.Position = state and UDim2.new(1,-21,0.5,-9) or UDim2.new(0,3,0.5,-9)
        knob.BackgroundColor3 = Color3.fromRGB(255,255,255)
        knob.BorderSizePixel = 0; knob.ZIndex = 14; knob.Parent = track
        Instance.new("UICorner", knob).CornerRadius = UDim.new(0,9)
        local active = state
        local ti = TweenInfo.new(0.14, Enum.EasingStyle.Quad)
        local btn2 = Instance.new("TextButton")
        btn2.Size = UDim2.new(1,0,1,0); btn2.BackgroundTransparency = 1
        btn2.Text = ""; btn2.ZIndex = 15; btn2.Parent = row
        btn2.MouseButton1Click:Connect(function()
            active = not active
            TweenService:Create(track, ti, {BackgroundColor3 = active and C.tog_on or C.tog_off}):Play()
            TweenService:Create(knob,  ti, {Position = active and UDim2.new(1,-21,0.5,-9) or UDim2.new(0,3,0.5,-9)}):Play()
            cb(active)
        end)
    end
    local function sli(lbl, mn, mx, def, fmt, cb) n=n+1
        local row = make_row(lbl, n)
        row.Size = UDim2.new(1,0,0,62); row.Parent = f
        local vl = Instance.new("TextLabel")
        vl.Size = UDim2.new(0.38,0,0,20); vl.AnchorPoint = Vector2.new(1,0)
        vl.Position = UDim2.new(1,-10,0,6); vl.BackgroundTransparency = 1
        vl.Text = string.format(fmt,def); vl.TextColor3 = C.sli_fill
        vl.TextSize = 13; vl.Font = Enum.Font.GothamBold
        vl.TextXAlignment = Enum.TextXAlignment.Right; vl.ZIndex = 13; vl.Parent = row
        local track = Instance.new("Frame")
        track.Size = UDim2.new(1,-20,0,8); track.Position = UDim2.new(0,10,1,-20)
        track.BackgroundColor3 = C.sli_track; track.BorderSizePixel = 0
        track.ZIndex = 13; track.Parent = row
        Instance.new("UICorner", track).CornerRadius = UDim.new(0,4)
        local fill = Instance.new("Frame")
        fill.Size = UDim2.new((def-mn)/(mx-mn),0,1,0)
        fill.BackgroundColor3 = C.sli_fill; fill.BorderSizePixel = 0
        fill.ZIndex = 14; fill.Parent = track
        Instance.new("UICorner", fill).CornerRadius = UDim.new(0,4)
        local knob = Instance.new("TextButton")
        knob.Size = UDim2.new(0,16,0,16); knob.AnchorPoint = Vector2.new(0.5,0.5)
        knob.Position = UDim2.new((def-mn)/(mx-mn),0,0.5,0)
        knob.BackgroundColor3 = C.sli_knob; knob.Text = ""; knob.BorderSizePixel = 0
        knob.ZIndex = 15; knob.Parent = track
        Instance.new("UICorner", knob).CornerRadius = UDim.new(0,8)
        local sliding, slide_tid2 = false, nil
        local function set_x(ax)
            local ratio = math.clamp((ax-track.AbsolutePosition.X)/track.AbsoluteSize.X,0,1)
            local val = math.floor(mn+ratio*(mx-mn))
            fill.Size = UDim2.new(ratio,0,1,0); knob.Position = UDim2.new(ratio,0,0.5,0)
            vl.Text = string.format(fmt,val); cb(val)
        end
        knob.InputBegan:Connect(function(i)
            if i.UserInputType==Enum.UserInputType.MouseButton1 then sliding=true;slide_tid2=nil
            elseif i.UserInputType==Enum.UserInputType.Touch then sliding=true;slide_tid2=i end
        end)
        track.InputBegan:Connect(function(i)
            if i.UserInputType==Enum.UserInputType.MouseButton1 then sliding=true;slide_tid2=nil;set_x(i.Position.X)
            elseif i.UserInputType==Enum.UserInputType.Touch then sliding=true;slide_tid2=i;set_x(i.Position.X) end
        end)
        UserInputService.InputChanged:Connect(function(i)
            if not sliding then return end
            if i.UserInputType==Enum.UserInputType.MouseMovement then set_x(i.Position.X)
            elseif i.UserInputType==Enum.UserInputType.Touch and i==slide_tid2 then set_x(i.Position.X) end
        end)
        UserInputService.InputEnded:Connect(function(i)
            if i.UserInputType==Enum.UserInputType.MouseButton1 or (i.UserInputType==Enum.UserInputType.Touch and i==slide_tid2) then
                sliding=false; slide_tid2=nil end
        end)
    end
    local function dd(lbl, opts, def, cb) n=n+1
        local row = make_row(lbl, n); row.Parent = f; row.ClipsDescendants = false
        local sel = Instance.new("TextButton")
        sel.Size = UDim2.new(0,130,0,28); sel.AnchorPoint = Vector2.new(1,0.5)
        sel.Position = UDim2.new(1,-10,0.5,0); sel.BackgroundColor3 = C.dd_bg
        sel.Text = def.." ▾"; sel.TextColor3 = C.text_hi
        sel.TextSize = 12; sel.Font = Enum.Font.Gotham
        sel.BorderSizePixel = 0; sel.ZIndex = 16; sel.Parent = row
        Instance.new("UICorner", sel).CornerRadius = UDim.new(0,6)
        local dd_open2, opt_f2 = false, {}
        local function close2()
            for _,fx in ipairs(opt_f2) do fx:Destroy() end opt_f2={}; dd_open2=false
        end
        sel.MouseButton1Click:Connect(function()
            if dd_open2 then close2() return end; dd_open2=true
            for idx, opt in ipairs(opts) do
                local ob = Instance.new("TextButton")
                ob.Size = UDim2.new(1,0,0,28); ob.Position = UDim2.new(0,0,1,(idx-1)*30)
                ob.BackgroundColor3 = C.dd_bg; ob.Text = opt; ob.TextColor3 = C.text_hi
                ob.TextSize = 12; ob.Font = Enum.Font.Gotham; ob.BorderSizePixel = 0
                ob.ZIndex = 20; ob.Parent = sel
                Instance.new("UICorner", ob).CornerRadius = UDim.new(0,6)
                ob.MouseButton1Click:Connect(function() sel.Text=opt.." ▾"; cb(opt); close2() end)
                table.insert(opt_f2, ob)
            end
        end)
    end
    return tog, sli, dd
end

-- ============================================================
--  BUILD TAB: AIM
-- ============================================================
local aim_tog, aim_sli, aim_dd = tab_page("aim")

aim_tog("Silent Aim", cfg.enabled, function(v)
    cfg.enabled = v
    StatusDot.BackgroundColor3 = v and C.dot_on or C.dot_off
end)
aim_sli("FOV Radius", 10, 400, cfg.fov, "%d px", function(v)
    cfg.fov = v; fov_draw.Radius = v
end)
aim_sli("Prediction", 0, 500, math.floor(cfg.prediction*1000), "%d ms", function(v)
    cfg.prediction = v/1000
end)
aim_dd("Aim Part", cfg.parts, cfg.target_part, function(v) cfg.target_part = v end)
aim_tog("Dead Check", cfg.dead_check, function(v) cfg.dead_check = v end)
aim_tog("Visible Check", cfg.visible_check, function(v) cfg.visible_check = v end)

-- ============================================================
--  BUILD TAB: MOVEMENT
-- ============================================================
local mov_tog, mov_sli = tab_page("movement")

mov_tog("Fly", mov.fly_enabled, function(v)
    mov.fly_enabled = v
    if v then start_fly() else stop_fly() end
end)
mov_sli("Fly Speed", 10, 200, mov.fly_speed, "%d", function(v)
    mov.fly_speed = v
end)
mov_tog("Speed Boost", mov.speed_enabled, function(v)
    mov.speed_enabled = v; apply_speed()
end)
mov_sli("Walk Speed", 16, 300, mov.walk_speed, "%d", function(v)
    mov.walk_speed = v; apply_speed()
end)
mov_tog("Jump Boost", mov.jump_enabled, function(v)
    mov.jump_enabled = v; apply_jump()
end)
mov_sli("Jump Power", 50, 300, mov.jump_power, "%d", function(v)
    mov.jump_power = v; apply_jump()
end)

-- ============================================================
--  BUILD TAB: VISUALS
-- ============================================================
local vis_tog = tab_page("visuals")

vis_tog("FOV Circle", cfg.show_fov, function(v)
    cfg.show_fov = v; fov_draw.Visible = v
end)
vis_tog("Target Line", cfg.show_line, function(v)
    cfg.show_line = v
    if not v then line_draw.Visible=false; dot_draw.Visible=false end
end)

-- ============================================================
--  ACTIVATE DEFAULT TAB
-- ============================================================
tab_pages["aim"].btn.MouseButton1Click:Fire()

-- ============================================================
--  RENDER LOOP
-- ============================================================
RunService.RenderStepped:Connect(function()
    local vp = Camera.ViewportSize
    local vpx = vp.X > 0 and vp.X or 800
    local vpy = vp.Y > 0 and vp.Y or 600
    local draw_center = Vector2.new(vpx/2, vpy/2)
    fov_draw.Position = draw_center

    local target_part = closest_target()

    if cfg.enabled and target_part then
        spoof_pos = predicted_pos(target_part)
    else
        spoof_pos = nil
    end

    if cfg.locked_target then
        TargetLabel.Text = "🔒 "..cfg.locked_target.DisplayName
        TargetLabel.TextColor3 = C.dot_on
    else
        TargetLabel.Text = "No Target"
        TargetLabel.TextColor3 = C.text_dim
    end

    if cfg.show_fov then
        fov_draw.Color = target_part and Color3.fromRGB(255,80,80) or cfg.fov_color
    end

    if target_part and cfg.show_line then
        local sp = screen_pos(target_part)
        if sp then
            line_draw.Visible = true; line_draw.From = draw_center; line_draw.To = sp
            dot_draw.Visible = true;  dot_draw.Position = sp
        else
            line_draw.Visible = false; dot_draw.Visible = false
        end
    else
        line_draw.Visible = false; dot_draw.Visible = false
    end

    if target_part and cfg.enabled then
        local char = target_part.Parent
        local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
        if root then
            local sp2, depth = screen_pos(root)
            if sp2 and depth > 0 then
                local scale = 1/depth*1800
                local w, h = scale*2.2, scale*5.5
                target_box.Visible = true
                target_box.Position = Vector2.new(sp2.X-w/2, sp2.Y-h/2)
                target_box.Size = Vector2.new(w, h)
            else
                target_box.Visible = false
            end
        end
    else
        target_box.Visible = false
    end
end)
