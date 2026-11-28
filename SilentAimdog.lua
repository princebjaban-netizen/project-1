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

-- ScreenGui
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "SilentAimGui"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.DisplayOrder = 999
local ok_sg = pcall(function() ScreenGui.Parent = game:GetService("CoreGui") end)
if not ok_sg then ScreenGui.Parent = lp.PlayerGui end

-- PANEL: landscape compact, slides in from bottom
-- Width: full screen width. Height: 180px. Hidden below screen by default.
local PANEL_H = 190
local PANEL_SHOW_Y = UDim2.new(0, 0, 1, -PANEL_H)  -- anchored to bottom
local PANEL_HIDE_Y = UDim2.new(0, 0, 1, 0)           -- fully off screen below

local Panel = Instance.new("Frame")
Panel.AnchorPoint = Vector2.new(0, 0)
Panel.Size = UDim2.new(1, 0, 0, PANEL_H)
Panel.Position = PANEL_HIDE_Y
Panel.BackgroundColor3 = Color3.fromRGB(12, 12, 20)
Panel.BorderSizePixel = 0
Panel.Active = true
Panel.Parent = ScreenGui

local pcorner = Instance.new("UICorner", Panel)
pcorner.CornerRadius = UDim.new(0, 14)

local pstroke = Instance.new("UIStroke", Panel)
pstroke.Color = Color3.fromRGB(70, 50, 180)
pstroke.Thickness = 1

local pgrad = Instance.new("UIGradient", Panel)
pgrad.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromRGB(22, 20, 38)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(12, 12, 20)),
})
pgrad.Rotation = 90

-- Swipe handle bar at top of panel
local HandleBar = Instance.new("Frame")
HandleBar.Size = UDim2.new(1, 0, 0, 28)
HandleBar.BackgroundTransparency = 1
HandleBar.Parent = Panel

local HandlePill = Instance.new("Frame")
HandlePill.Size = UDim2.new(0, 40, 0, 4)
HandlePill.AnchorPoint = Vector2.new(0.5, 0.5)
HandlePill.Position = UDim2.new(0.5, 0, 0.5, 0)
HandlePill.BackgroundColor3 = Color3.fromRGB(100, 80, 200)
HandlePill.BorderSizePixel = 0
HandlePill.Parent = HandleBar
Instance.new("UICorner", HandlePill).CornerRadius = UDim.new(0, 2)

-- Title row inside panel
local TitleRow = Instance.new("Frame")
TitleRow.Size = UDim2.new(1, -16, 0, 28)
TitleRow.Position = UDim2.new(0, 8, 0, 28)
TitleRow.BackgroundTransparency = 1
TitleRow.Parent = Panel

local TitleIcon = Instance.new("TextLabel")
TitleIcon.Size = UDim2.new(0, 24, 1, 0)
TitleIcon.BackgroundTransparency = 1
TitleIcon.Text = "🎯"
TitleIcon.TextSize = 16
TitleIcon.Font = Enum.Font.GothamBold
TitleIcon.Parent = TitleRow

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Size = UDim2.new(0.5, 0, 1, 0)
TitleLabel.Position = UDim2.new(0, 28, 0, 0)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Text = "SILENT AIM"
TitleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
TitleLabel.TextSize = 13
TitleLabel.Font = Enum.Font.GothamBold
TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
TitleLabel.Parent = TitleRow

local StatusDot = Instance.new("Frame")
StatusDot.Size = UDim2.new(0, 8, 0, 8)
StatusDot.AnchorPoint = Vector2.new(0, 0.5)
StatusDot.Position = UDim2.new(0.5, 4, 0.5, 0)
StatusDot.BackgroundColor3 = Color3.fromRGB(80, 80, 80)
StatusDot.BorderSizePixel = 0
StatusDot.Parent = TitleRow
Instance.new("UICorner", StatusDot).CornerRadius = UDim.new(1, 0)

local TargetLabel = Instance.new("TextLabel")
TargetLabel.Size = UDim2.new(0.46, 0, 1, 0)
TargetLabel.Position = UDim2.new(0.54, 0, 0, 0)
TargetLabel.BackgroundTransparency = 1
TargetLabel.Text = "No Target"
TargetLabel.TextColor3 = Color3.fromRGB(120, 120, 150)
TargetLabel.TextSize = 11
TargetLabel.Font = Enum.Font.Gotham
TargetLabel.TextXAlignment = Enum.TextXAlignment.Right
TargetLabel.Parent = TitleRow

-- Content: horizontal scroll frame for landscape compact layout
local ScrollFrame = Instance.new("ScrollingFrame")
ScrollFrame.Size = UDim2.new(1, -16, 1, -60)
ScrollFrame.Position = UDim2.new(0, 8, 0, 60)
ScrollFrame.BackgroundTransparency = 1
ScrollFrame.BorderSizePixel = 0
ScrollFrame.ScrollBarThickness = 0
ScrollFrame.ScrollingDirection = Enum.ScrollingDirection.X
ScrollFrame.CanvasSize = UDim2.new(0, 0, 1, 0)   -- auto-expanded by UIListLayout below
ScrollFrame.AutomaticCanvasSize = Enum.AutomaticSize.X
ScrollFrame.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
ScrollFrame.Parent = Panel

local RowLayout = Instance.new("UIListLayout", ScrollFrame)
RowLayout.FillDirection = Enum.FillDirection.Horizontal
RowLayout.SortOrder = Enum.SortOrder.LayoutOrder
RowLayout.Padding = UDim.new(0, 8)
RowLayout.VerticalAlignment = Enum.VerticalAlignment.Center

local function card(w, order)
    local f = Instance.new("Frame")
    f.Size = UDim2.new(0, w, 1, -8)
    f.BackgroundColor3 = Color3.fromRGB(20, 18, 32)
    f.BorderSizePixel = 0
    f.LayoutOrder = order
    f.Parent = ScrollFrame
    Instance.new("UICorner", f).CornerRadius = UDim.new(0, 8)
    return f
end

-- Toggle card factory
local function make_toggle_card(label_text, state, callback, order)
    local c = card(130, order)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -8, 0, 20)
    lbl.Position = UDim2.new(0, 6, 0, 8)
    lbl.BackgroundTransparency = 1
    lbl.Text = label_text
    lbl.TextColor3 = Color3.fromRGB(180, 180, 220)
    lbl.TextSize = 11
    lbl.Font = Enum.Font.Gotham
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextWrapped = true
    lbl.Parent = c

    local track = Instance.new("Frame")
    track.Size = UDim2.new(0, 46, 0, 24)
    track.AnchorPoint = Vector2.new(0.5, 1)
    track.Position = UDim2.new(0.5, 0, 1, -8)
    track.BackgroundColor3 = state and Color3.fromRGB(80,200,120) or Color3.fromRGB(50,50,70)
    track.BorderSizePixel = 0
    track.Parent = c
    Instance.new("UICorner", track).CornerRadius = UDim.new(0, 12)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 18, 0, 18)
    knob.Position = state and UDim2.new(1,-21,0.5,-9) or UDim2.new(0,3,0.5,-9)
    knob.BackgroundColor3 = Color3.fromRGB(255,255,255)
    knob.BorderSizePixel = 0
    knob.Parent = track
    Instance.new("UICorner", knob).CornerRadius = UDim.new(0, 9)

    local active = state
    local ti = TweenInfo.new(0.15, Enum.EasingStyle.Quad)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1,0,1,0)
    btn.BackgroundTransparency = 1
    btn.Text = ""
    btn.Parent = c
    btn.MouseButton1Click:Connect(function()
        active = not active
        TweenService:Create(track, ti, {BackgroundColor3 = active and Color3.fromRGB(80,200,120) or Color3.fromRGB(50,50,70)}):Play()
        TweenService:Create(knob, ti, {Position = active and UDim2.new(1,-21,0.5,-9) or UDim2.new(0,3,0.5,-9)}):Play()
        callback(active)
    end)
    return btn
end

-- Slider card factory
local function make_slider_card(label_text, min_v, max_v, default_v, fmt, callback, order)
    local c = card(170, order)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0.6, 0, 0, 18)
    lbl.Position = UDim2.new(0, 6, 0, 6)
    lbl.BackgroundTransparency = 1
    lbl.Text = label_text
    lbl.TextColor3 = Color3.fromRGB(180,180,220)
    lbl.TextSize = 11
    lbl.Font = Enum.Font.Gotham
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = c

    local val_lbl = Instance.new("TextLabel")
    val_lbl.Size = UDim2.new(0.38, 0, 0, 18)
    val_lbl.Position = UDim2.new(0.62, -6, 0, 6)
    val_lbl.BackgroundTransparency = 1
    val_lbl.Text = string.format(fmt, default_v)
    val_lbl.TextColor3 = Color3.fromRGB(100,100,220)
    val_lbl.TextSize = 11
    val_lbl.Font = Enum.Font.GothamBold
    val_lbl.TextXAlignment = Enum.TextXAlignment.Right
    val_lbl.Parent = c

    local track = Instance.new("Frame")
    track.Size = UDim2.new(1, -12, 0, 6)
    track.AnchorPoint = Vector2.new(0, 1)
    track.Position = UDim2.new(0, 6, 1, -16)
    track.BackgroundColor3 = Color3.fromRGB(40,40,60)
    track.BorderSizePixel = 0
    track.Parent = c
    Instance.new("UICorner", track).CornerRadius = UDim.new(0, 3)

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new((default_v-min_v)/(max_v-min_v), 0, 1, 0)
    fill.BackgroundColor3 = Color3.fromRGB(80,80,200)
    fill.BorderSizePixel = 0
    fill.Parent = track
    Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 3)

    local knob = Instance.new("TextButton")
    knob.Size = UDim2.new(0, 14, 0, 14)
    knob.AnchorPoint = Vector2.new(0.5, 0.5)
    knob.Position = UDim2.new((default_v-min_v)/(max_v-min_v), 0, 0.5, 0)
    knob.BackgroundColor3 = Color3.fromRGB(160,160,255)
    knob.Text = ""
    knob.BorderSizePixel = 0
    knob.ZIndex = 3
    knob.Parent = track
    Instance.new("UICorner", knob).CornerRadius = UDim.new(0, 7)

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
        if i.UserInputType == Enum.UserInputType.MouseButton1 then sliding=true;slide_tid=nil
        elseif i.UserInputType == Enum.UserInputType.Touch then sliding=true;slide_tid=i end
    end)
    track.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then sliding=true;slide_tid=nil;set_x(i.Position.X)
        elseif i.UserInputType == Enum.UserInputType.Touch then sliding=true;slide_tid=i;set_x(i.Position.X) end
    end)
    UserInputService.InputChanged:Connect(function(i)
        if not sliding then return end
        if i.UserInputType == Enum.UserInputType.MouseMovement then set_x(i.Position.X)
        elseif i.UserInputType == Enum.UserInputType.Touch and i == slide_tid then set_x(i.Position.X) end
    end)
    UserInputService.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or (i.UserInputType == Enum.UserInputType.Touch and i == slide_tid) then
            sliding=false;slide_tid=nil
        end
    end)
end

-- Dropdown card factory
local function make_dropdown_card(label_text, options, default, callback, order)
    local c = card(150, order)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1,-8,0,18)
    lbl.Position = UDim2.new(0,6,0,6)
    lbl.BackgroundTransparency = 1
    lbl.Text = label_text
    lbl.TextColor3 = Color3.fromRGB(140,140,180)
    lbl.TextSize = 10
    lbl.Font = Enum.Font.GothamBold
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = c

    local sel = Instance.new("TextButton")
    sel.Size = UDim2.new(1,-12,0,26)
    sel.AnchorPoint = Vector2.new(0,1)
    sel.Position = UDim2.new(0,6,1,-8)
    sel.BackgroundColor3 = Color3.fromRGB(30,28,50)
    sel.Text = default.."  ▾"
    sel.TextColor3 = Color3.fromRGB(200,200,255)
    sel.TextSize = 11
    sel.Font = Enum.Font.Gotham
    sel.BorderSizePixel = 0
    sel.ZIndex = 5
    sel.Parent = c
    Instance.new("UICorner", sel).CornerRadius = UDim.new(0,6)

    local open = false
    local opt_frames = {}
    local function close_dd()
        for _, f in ipairs(opt_frames) do f:Destroy() end
        opt_frames = {}
        open = false
    end
    sel.MouseButton1Click:Connect(function()
        if open then close_dd() return end
        open = true
        for i2, opt in ipairs(options) do
            local ob = Instance.new("TextButton")
            ob.Size = UDim2.new(1,-12,0,26)
            ob.Position = UDim2.new(0,6,0,28+(i2-1)*28)
            ob.BackgroundColor3 = Color3.fromRGB(28,26,48)
            ob.Text = opt
            ob.TextColor3 = Color3.fromRGB(200,200,255)
            ob.TextSize = 11
            ob.Font = Enum.Font.Gotham
            ob.BorderSizePixel = 0
            ob.ZIndex = 20
            ob.Parent = c
            Instance.new("UICorner", ob).CornerRadius = UDim.new(0,5)
            ob.MouseButton1Click:Connect(function()
                sel.Text = opt.."  ▾"
                callback(opt)
                close_dd()
            end)
            table.insert(opt_frames, ob)
        end
    end)
end

-- Build controls
make_toggle_card("Silent Aim", cfg.enabled, function(v)
    cfg.enabled = v
    StatusDot.BackgroundColor3 = v and Color3.fromRGB(80,220,100) or Color3.fromRGB(80,80,80)
end, 1)
make_toggle_card("FOV Circle", cfg.show_fov, function(v)
    cfg.show_fov = v
    fov_draw.Visible = v
end, 2)
make_toggle_card("Target Line", cfg.show_line, function(v)
    cfg.show_line = v
    if not v then line_draw.Visible=false;dot_draw.Visible=false end
end, 3)
make_slider_card("FOV Radius", 10, 400, cfg.fov, "%d px", function(v)
    cfg.fov = v
    fov_draw.Radius = v
end, 4)
make_slider_card("Prediction", 0, 500, math.floor(cfg.prediction*1000), "%d ms", function(v)
    cfg.prediction = v/1000
end, 5)
make_dropdown_card("Aim Part", cfg.parts, cfg.target_part, function(v) cfg.target_part=v end, 6)
make_toggle_card("Visible Check", cfg.visible_check, function(v)
    cfg.visible_check = v
end, 7)
make_toggle_card("Dead Check", cfg.dead_check, function(v)
    cfg.dead_check = v
end, 8)

-- Panel slide tween
local slide_ti = TweenInfo.new(0.28, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
local function open_panel()
    cfg.panel_open = true
    TweenService:Create(Panel, slide_ti, {Position = PANEL_SHOW_Y}):Play()
end
local function close_panel()
    cfg.panel_open = false
    TweenService:Create(Panel, slide_ti, {Position = PANEL_HIDE_Y}):Play()
end

-- HideBtn: circle button, draggable, tap = toggle panel
local HideBtn = Instance.new("TextButton")
HideBtn.Size = UDim2.new(0, 52, 0, 52)
HideBtn.Position = UDim2.new(0, 20, 0, 80)   -- resolved after viewport ready; Y=80 clears topbar
HideBtn.BackgroundColor3 = Color3.fromRGB(20, 18, 40)
HideBtn.Text = "🎯"
HideBtn.TextSize = 22
HideBtn.Font = Enum.Font.GothamBold
HideBtn.BorderSizePixel = 0
HideBtn.ZIndex = 10
HideBtn.Parent = ScreenGui
Instance.new("UICorner", HideBtn).CornerRadius = UDim.new(1, 0)
local hbs = Instance.new("UIStroke", HideBtn)
hbs.Color = Color3.fromRGB(80,60,200)
hbs.Thickness = 1.5

local hb_drag, hb_dp, hb_moved, hb_tid = false, Vector2.new(), false, nil
local hb_swipe_start = nil

HideBtn.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 then
        hb_drag=true;hb_moved=false;hb_tid=nil
        hb_dp=Vector2.new(i.Position.X-HideBtn.AbsolutePosition.X, i.Position.Y-HideBtn.AbsolutePosition.Y)
    elseif i.UserInputType == Enum.UserInputType.Touch then
        hb_drag=true;hb_moved=false;hb_tid=i
        hb_dp=Vector2.new(i.Position.X-HideBtn.AbsolutePosition.X, i.Position.Y-HideBtn.AbsolutePosition.Y)
        hb_swipe_start = Vector2.new(i.Position.X, i.Position.Y)
    end
end)
UserInputService.InputChanged:Connect(function(i)
    if not hb_drag then return end
    if i.UserInputType == Enum.UserInputType.MouseMovement or (i.UserInputType == Enum.UserInputType.Touch and i == hb_tid) then
        local dx = i.Position.X - hb_dp.X - HideBtn.AbsolutePosition.X
        local dy = i.Position.Y - hb_dp.Y - HideBtn.AbsolutePosition.Y
        if math.abs(dx) > 6 or math.abs(dy) > 6 then hb_moved = true end
        local vp = Camera.ViewportSize
        local vpx = vp.X > 0 and vp.X or 800
        local vpy = vp.Y > 0 and vp.Y or 600
        HideBtn.Position = UDim2.new(0, math.clamp(i.Position.X-hb_dp.X,0,vpx-HideBtn.AbsoluteSize.X), 0, math.clamp(i.Position.Y-hb_dp.Y,0,vpy-HideBtn.AbsoluteSize.Y))
    end
end)
UserInputService.InputEnded:Connect(function(i)
    if not hb_drag then return end
    if i.UserInputType == Enum.UserInputType.MouseButton1 or (i.UserInputType == Enum.UserInputType.Touch and i == hb_tid) then
        hb_drag = false
        if not hb_moved then
            if cfg.panel_open then close_panel() else open_panel() end
            TweenService:Create(HideBtn, TweenInfo.new(0.15), {
                BackgroundColor3 = cfg.panel_open and Color3.fromRGB(60,20,120) or Color3.fromRGB(20,18,40)
            }):Play()
        end
        hb_moved=false;hb_tid=nil;hb_swipe_start=nil
    end
end)

-- Swipe up anywhere on screen bottom 60px to open, swipe down to close
local swipe_start = nil
local swipe_tid = nil
UserInputService.InputBegan:Connect(function(i, gpe)
    if gpe then return end
    if i.UserInputType ~= Enum.UserInputType.Touch then return end
    local vp = Camera.ViewportSize
    local vpy = vp.Y > 0 and vp.Y or 600
    if i.Position.Y > vpy - 60 then
        swipe_start = Vector2.new(i.Position.X, i.Position.Y)
        swipe_tid = i
    end
end)
UserInputService.InputEnded:Connect(function(i)
    if i ~= swipe_tid then return end
    if swipe_start then
        local dy = swipe_start.Y - i.Position.Y
        if dy > 40 and not cfg.panel_open then open_panel()
        elseif dy < -40 and cfg.panel_open then close_panel() end
    end
    swipe_start = nil
    swipe_tid = nil
end)

-- Swipe handle bar: drag up/down to open/close
local handle_swipe_start = nil
local handle_swipe_tid = nil
HandleBar.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
        handle_swipe_start = Vector2.new(i.Position.X, i.Position.Y)
        handle_swipe_tid = i
    end
end)
HandleBar.InputEnded:Connect(function(i)
    if i ~= handle_swipe_tid and i.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
    if handle_swipe_start then
        local dy = handle_swipe_start.Y - i.Position.Y
        if dy < -30 then close_panel()
        elseif dy > 30 then open_panel() end
    end
    handle_swipe_start = nil
    handle_swipe_tid = nil
end)

-- RenderStepped
RunService.RenderStepped:Connect(function()
    local vp = Camera.ViewportSize
    local vpx = vp.X > 0 and vp.X or 800
    local vpy = vp.Y > 0 and vp.Y or 600
    -- FOV circle always at true screen center (Drawing coords = raw screen pixels)
    local draw_center = Vector2.new(vpx / 2, vpy / 2)
    fov_draw.Position = draw_center

    local target_part = closest_target()

    if cfg.enabled and target_part then
        spoof_pos = predicted_pos(target_part)
    else
        spoof_pos = nil
    end

    if cfg.locked_target then
        TargetLabel.Text = "🔒 " .. cfg.locked_target.DisplayName
        TargetLabel.TextColor3 = Color3.fromRGB(80,220,100)
    else
        TargetLabel.Text = "No Target"
        TargetLabel.TextColor3 = Color3.fromRGB(120,120,150)
    end

    if cfg.show_fov then
        fov_draw.Color = target_part and Color3.fromRGB(255,80,80) or cfg.fov_color
    end

    if target_part and cfg.show_line then
        local sp = screen_pos(target_part)
        if sp then
            line_draw.Visible = true
            line_draw.From = draw_center
            line_draw.To = sp
            dot_draw.Visible = true
            dot_draw.Position = sp
        else
            line_draw.Visible = false
            dot_draw.Visible = false
        end
    else
        line_draw.Visible = false
        dot_draw.Visible = false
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
                target_box.Size = Vector2.new(w,h)
            else
                target_box.Visible = false
            end
        end
    else
        target_box.Visible = false
    end
end)
