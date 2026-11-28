-- SilentAim v5.0 | Da Hood | Mobile + PC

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
    parts = {"Head", "HumanoidRootPart", "UpperTorso", "Torso", "LowerTorso", "Random"},
    show_fov = true,
    show_line = true,
    gui_hidden = false,
    prediction = 0.14,
    fov_color = Color3.fromRGB(255, 220, 0),
    line_color = Color3.fromRGB(255, 60, 60),
    locked_target = nil,
}

local vel_cache, pos_cache = {}, {}
local spoof_pos = nil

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

local function closest_target()
    local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
    local best_dist, best_part, best_player = math.huge, nil, nil
    for _, p in ipairs(Players:GetPlayers()) do
        if p == lp then continue end
        local char = p.Character
        if not char then continue end
        local hum = char:FindFirstChildOfClass("Humanoid")
        if not hum or hum.Health <= 0 then continue end
        local part = pick_part(char, cfg.target_part)
        if not part then continue end
        local sp, depth = screen_pos(part)
        if not sp or depth <= 0 then continue end
        local dist = (sp - center).Magnitude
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
    local vel = Vector3.new(0, 0, 0)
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

-- Hook 2: RemoteFunction MOUSEPOS invoke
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

-- GUI
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "SilentAimGui"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.DisplayOrder = 999
local ok_sg = pcall(function() ScreenGui.Parent = game:GetService("CoreGui") end)
if not ok_sg then ScreenGui.Parent = lp.PlayerGui end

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
dot_draw.Thickness = 1
dot_draw.NumSides = 16

local target_box = Drawing.new("Square")
target_box.Visible = false
target_box.Color = Color3.fromRGB(255, 80, 80)
target_box.Thickness = 1.2
target_box.Filled = false
target_box.Transparency = 1

-- Main GUI frame
local MainFrame = Instance.new("Frame")
MainFrame.Size = UDim2.new(0, 300, 0, 420)
MainFrame.Position = UDim2.new(0, 80, 0, 100)
MainFrame.BackgroundColor3 = Color3.fromRGB(12, 12, 18)
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Parent = ScreenGui
Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0, 10)
local ms = Instance.new("UIStroke", MainFrame)
ms.Color = Color3.fromRGB(60, 60, 160)
ms.Thickness = 1

-- Gradient on main frame
local grad = Instance.new("UIGradient")
grad.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromRGB(20, 20, 32)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(12, 12, 18)),
})
grad.Rotation = 135
grad.Parent = MainFrame

-- Title bar
local TitleBtn = Instance.new("TextButton")
TitleBtn.Size = UDim2.new(1, 0, 0, 44)
TitleBtn.BackgroundColor3 = Color3.fromRGB(20, 20, 36)
TitleBtn.BorderSizePixel = 0
TitleBtn.Text = ""
TitleBtn.AutoButtonColor = false
TitleBtn.Parent = MainFrame
Instance.new("UICorner", TitleBtn).CornerRadius = UDim.new(0, 10)

local TitleGrad = Instance.new("UIGradient")
TitleGrad.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromRGB(80, 60, 200)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(30, 20, 80)),
})
TitleGrad.Rotation = 90
TitleGrad.Parent = TitleBtn

local TitleIcon = Instance.new("TextLabel")
TitleIcon.Size = UDim2.new(0, 30, 1, 0)
TitleIcon.Position = UDim2.new(0, 10, 0, 0)
TitleIcon.BackgroundTransparency = 1
TitleIcon.Text = "🎯"
TitleIcon.TextSize = 18
TitleIcon.Font = Enum.Font.GothamBold
TitleIcon.Parent = TitleBtn

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Size = UDim2.new(1, -50, 1, 0)
TitleLabel.Position = UDim2.new(0, 44, 0, 0)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Text = "SILENT AIM"
TitleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
TitleLabel.TextSize = 14
TitleLabel.Font = Enum.Font.GothamBold
TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
TitleLabel.Parent = TitleBtn

-- Status dot on title
local StatusDot = Instance.new("Frame")
StatusDot.Size = UDim2.new(0, 8, 0, 8)
StatusDot.Position = UDim2.new(1, -18, 0.5, -4)
StatusDot.BackgroundColor3 = Color3.fromRGB(80, 80, 80)
StatusDot.BorderSizePixel = 0
StatusDot.Parent = TitleBtn
Instance.new("UICorner", StatusDot).CornerRadius = UDim.new(1, 0)

-- Target label below title
local TargetLabel = Instance.new("TextLabel")
TargetLabel.Size = UDim2.new(1, -16, 0, 22)
TargetLabel.Position = UDim2.new(0, 8, 0, 48)
TargetLabel.BackgroundColor3 = Color3.fromRGB(20, 20, 30)
TargetLabel.BackgroundTransparency = 0
TargetLabel.Text = "No Target"
TargetLabel.TextColor3 = Color3.fromRGB(140, 140, 160)
TargetLabel.TextSize = 11
TargetLabel.Font = Enum.Font.Gotham
TargetLabel.BorderSizePixel = 0
TargetLabel.Parent = MainFrame
Instance.new("UICorner", TargetLabel).CornerRadius = UDim.new(0, 5)

local Content = Instance.new("Frame")
Content.Size = UDim2.new(1, -16, 1, -80)
Content.Position = UDim2.new(0, 8, 0, 76)
Content.BackgroundTransparency = 1
Content.ClipsDescendants = false
Content.Parent = MainFrame
local layout = Instance.new("UIListLayout", Content)
layout.FillDirection = Enum.FillDirection.Vertical
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0, 6)

local function section_label(text, order)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, 0, 0, 16)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = Color3.fromRGB(100, 100, 160)
    lbl.TextSize = 10
    lbl.Font = Enum.Font.GothamBold
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.LayoutOrder = order
    lbl.Parent = Content
end

local function make_toggle(label_text, state, callback, order)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 36)
    row.BackgroundColor3 = Color3.fromRGB(20, 20, 30)
    row.BorderSizePixel = 0
    row.LayoutOrder = order
    row.Parent = Content
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 7)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0.65, 0, 1, 0)
    lbl.Position = UDim2.new(0, 10, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = label_text
    lbl.TextColor3 = Color3.fromRGB(220, 220, 240)
    lbl.TextSize = 13
    lbl.Font = Enum.Font.Gotham
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row

    local track = Instance.new("Frame")
    track.Size = UDim2.new(0, 46, 0, 24)
    track.Position = UDim2.new(1, -56, 0.5, -12)
    track.BackgroundColor3 = state and Color3.fromRGB(80, 200, 120) or Color3.fromRGB(50, 50, 70)
    track.BorderSizePixel = 0
    track.Parent = row
    Instance.new("UICorner", track).CornerRadius = UDim.new(0, 12)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 18, 0, 18)
    knob.Position = state and UDim2.new(1, -21, 0.5, -9) or UDim2.new(0, 3, 0.5, -9)
    knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    knob.BorderSizePixel = 0
    knob.Parent = track
    Instance.new("UICorner", knob).CornerRadius = UDim.new(0, 9)

    local active = state
    local tweenInfo = TweenInfo.new(0.15, Enum.EasingStyle.Quad)

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 1, 0)
    btn.BackgroundTransparency = 1
    btn.Text = ""
    btn.Parent = row

    btn.MouseButton1Click:Connect(function()
        active = not active
        TweenService:Create(track, tweenInfo, {BackgroundColor3 = active and Color3.fromRGB(80, 200, 120) or Color3.fromRGB(50, 50, 70)}):Play()
        TweenService:Create(knob, tweenInfo, {Position = active and UDim2.new(1, -21, 0.5, -9) or UDim2.new(0, 3, 0.5, -9)}):Play()
        callback(active)
    end)
    return btn
end

local function make_slider(label_text, min_v, max_v, default_v, fmt, callback, order)
    local container = Instance.new("Frame")
    container.Size = UDim2.new(1, 0, 0, 52)
    container.BackgroundColor3 = Color3.fromRGB(20, 20, 30)
    container.BorderSizePixel = 0
    container.LayoutOrder = order
    container.Parent = Content
    Instance.new("UICorner", container).CornerRadius = UDim.new(0, 7)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0.6, 0, 0, 20)
    lbl.Position = UDim2.new(0, 10, 0, 6)
    lbl.BackgroundTransparency = 1
    lbl.Text = label_text
    lbl.TextColor3 = Color3.fromRGB(220, 220, 240)
    lbl.TextSize = 12
    lbl.Font = Enum.Font.Gotham
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = container

    local val_lbl = Instance.new("TextLabel")
    val_lbl.Size = UDim2.new(0.38, 0, 0, 20)
    val_lbl.Position = UDim2.new(0.62, 0, 0, 6)
    val_lbl.BackgroundTransparency = 1
    val_lbl.Text = string.format(fmt, default_v)
    val_lbl.TextColor3 = Color3.fromRGB(120, 120, 220)
    val_lbl.TextSize = 12
    val_lbl.Font = Enum.Font.GothamBold
    val_lbl.TextXAlignment = Enum.TextXAlignment.Right
    val_lbl.Parent = container

    local track = Instance.new("Frame")
    track.Size = UDim2.new(1, -20, 0, 6)
    track.Position = UDim2.new(0, 10, 0, 34)
    track.BackgroundColor3 = Color3.fromRGB(40, 40, 60)
    track.BorderSizePixel = 0
    track.Parent = container
    Instance.new("UICorner", track).CornerRadius = UDim.new(0, 3)

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new((default_v - min_v) / (max_v - min_v), 0, 1, 0)
    fill.BackgroundColor3 = Color3.fromRGB(80, 80, 200)
    fill.BorderSizePixel = 0
    fill.Parent = track
    Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 3)

    local knob = Instance.new("TextButton")
    knob.Size = UDim2.new(0, 14, 0, 14)
    knob.AnchorPoint = Vector2.new(0.5, 0.5)
    knob.Position = UDim2.new((default_v - min_v) / (max_v - min_v), 0, 0.5, 0)
    knob.BackgroundColor3 = Color3.fromRGB(160, 160, 255)
    knob.Text = ""
    knob.BorderSizePixel = 0
    knob.ZIndex = 3
    knob.Parent = track
    Instance.new("UICorner", knob).CornerRadius = UDim.new(0, 7)

    local sliding = false
    local slide_tid = nil
    local function set_x(ax)
        local ratio = math.clamp((ax - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
        local val = math.floor(min_v + ratio * (max_v - min_v))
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

local function make_dropdown(label_text, options, default, callback, order)
    local container = Instance.new("Frame")
    container.Size = UDim2.new(1, 0, 0, 56)
    container.BackgroundColor3 = Color3.fromRGB(20, 20, 30)
    container.BorderSizePixel = 0
    container.LayoutOrder = order
    container.ClipsDescendants = false
    container.Parent = Content
    Instance.new("UICorner", container).CornerRadius = UDim.new(0, 7)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -10, 0, 20)
    lbl.Position = UDim2.new(0, 10, 0, 4)
    lbl.BackgroundTransparency = 1
    lbl.Text = label_text
    lbl.TextColor3 = Color3.fromRGB(140, 140, 180)
    lbl.TextSize = 10
    lbl.Font = Enum.Font.GothamBold
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = container

    local sel = Instance.new("TextButton")
    sel.Size = UDim2.new(1, -20, 0, 26)
    sel.Position = UDim2.new(0, 10, 0, 24)
    sel.BackgroundColor3 = Color3.fromRGB(30, 30, 50)
    sel.Text = default .. "  ▾"
    sel.TextColor3 = Color3.fromRGB(200, 200, 255)
    sel.TextSize = 12
    sel.Font = Enum.Font.Gotham
    sel.BorderSizePixel = 0
    sel.ZIndex = 5
    sel.Parent = container
    Instance.new("UICorner", sel).CornerRadius = UDim.new(0, 6)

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
        for i, opt in ipairs(options) do
            local ob = Instance.new("TextButton")
            ob.Size = UDim2.new(1, -20, 0, 28)
            ob.Position = UDim2.new(0, 10, 0, 54 + (i-1)*30)
            ob.BackgroundColor3 = Color3.fromRGB(28, 28, 48)
            ob.Text = opt
            ob.TextColor3 = Color3.fromRGB(200, 200, 255)
            ob.TextSize = 12
            ob.Font = Enum.Font.Gotham
            ob.BorderSizePixel = 0
            ob.ZIndex = 20
            ob.Parent = container
            Instance.new("UICorner", ob).CornerRadius = UDim.new(0, 6)
            ob.MouseButton1Click:Connect(function()
                sel.Text = opt .. "  ▾"
                callback(opt)
                close_dd()
            end)
            table.insert(opt_frames, ob)
        end
    end)
end

section_label("AIMBOT", 0)
make_toggle("Silent Aim", cfg.enabled, function(v)
    cfg.enabled = v
    StatusDot.BackgroundColor3 = v and Color3.fromRGB(80, 220, 100) or Color3.fromRGB(80, 80, 80)
end, 1)
make_toggle("Show FOV Circle", cfg.show_fov, function(v)
    cfg.show_fov = v
    fov_draw.Visible = v
end, 2)
make_toggle("Show Target Line", cfg.show_line, function(v)
    cfg.show_line = v
    if not v then line_draw.Visible = false; dot_draw.Visible = false end
end, 3)
section_label("SETTINGS", 4)
make_slider("FOV Radius", 10, 400, cfg.fov, "%d px", function(v)
    cfg.fov = v
    fov_draw.Radius = v
end, 5)
make_slider("Prediction", 0, 500, math.floor(cfg.prediction * 1000), "%d ms", function(v)
    cfg.prediction = v / 1000
end, 6)
section_label("TARGET", 7)
make_dropdown("Aim Part", cfg.parts, cfg.target_part, function(v) cfg.target_part = v end, 8)

-- Drag: main frame
local gui_drag, gui_dp, gui_tid = false, Vector2.new(), nil
TitleBtn.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 then
        gui_drag=true;gui_tid=nil
        gui_dp=Vector2.new(i.Position.X-MainFrame.AbsolutePosition.X, i.Position.Y-MainFrame.AbsolutePosition.Y)
    elseif i.UserInputType == Enum.UserInputType.Touch then
        gui_drag=true;gui_tid=i
        gui_dp=Vector2.new(i.Position.X-MainFrame.AbsolutePosition.X, i.Position.Y-MainFrame.AbsolutePosition.Y)
    end
end)
UserInputService.InputChanged:Connect(function(i)
    if not gui_drag then return end
    if i.UserInputType == Enum.UserInputType.MouseMovement or (i.UserInputType == Enum.UserInputType.Touch and i == gui_tid) then
        local vp = Camera.ViewportSize
        MainFrame.Position = UDim2.new(0, math.clamp(i.Position.X-gui_dp.X,0,vp.X-MainFrame.AbsoluteSize.X), 0, math.clamp(i.Position.Y-gui_dp.Y,0,vp.Y-MainFrame.AbsoluteSize.Y))
    end
end)
UserInputService.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or (i.UserInputType == Enum.UserInputType.Touch and i == gui_tid) then
        gui_drag=false;gui_tid=nil
    end
end)

-- Hide button (circle)
local HideBtn = Instance.new("TextButton")
HideBtn.Size = UDim2.new(0, 52, 0, 52)
HideBtn.Position = UDim2.new(0, 20, 0, 180)
HideBtn.BackgroundColor3 = Color3.fromRGB(20, 20, 40)
HideBtn.Text = "🎯"
HideBtn.TextSize = 22
HideBtn.Font = Enum.Font.GothamBold
HideBtn.BorderSizePixel = 0
HideBtn.ZIndex = 10
HideBtn.Parent = ScreenGui
Instance.new("UICorner", HideBtn).CornerRadius = UDim.new(1, 0)
local hbs = Instance.new("UIStroke", HideBtn)
hbs.Color = Color3.fromRGB(80, 60, 200)
hbs.Thickness = 1.5

local hb_drag, hb_dp, hb_moved, hb_tid = false, Vector2.new(), false, nil
HideBtn.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 then
        hb_drag=true;hb_moved=false;hb_tid=nil
        hb_dp=Vector2.new(i.Position.X-HideBtn.AbsolutePosition.X, i.Position.Y-HideBtn.AbsolutePosition.Y)
    elseif i.UserInputType == Enum.UserInputType.Touch then
        hb_drag=true;hb_moved=false;hb_tid=i
        hb_dp=Vector2.new(i.Position.X-HideBtn.AbsolutePosition.X, i.Position.Y-HideBtn.AbsolutePosition.Y)
    end
end)
UserInputService.InputChanged:Connect(function(i)
    if not hb_drag then return end
    if i.UserInputType == Enum.UserInputType.MouseMovement or (i.UserInputType == Enum.UserInputType.Touch and i == hb_tid) then
        if math.abs(i.Position.X-hb_dp.X-HideBtn.AbsolutePosition.X)>4 or math.abs(i.Position.Y-hb_dp.Y-HideBtn.AbsolutePosition.Y)>4 then hb_moved=true end
        local vp = Camera.ViewportSize
        HideBtn.Position = UDim2.new(0, math.clamp(i.Position.X-hb_dp.X,0,vp.X-HideBtn.AbsoluteSize.X), 0, math.clamp(i.Position.Y-hb_dp.Y,0,vp.Y-HideBtn.AbsoluteSize.Y))
    end
end)
UserInputService.InputEnded:Connect(function(i)
    if not hb_drag then return end
    if i.UserInputType == Enum.UserInputType.MouseButton1 or (i.UserInputType == Enum.UserInputType.Touch and i == hb_tid) then
        hb_drag=false
        if not hb_moved then
            cfg.gui_hidden = not cfg.gui_hidden
            MainFrame.Visible = not cfg.gui_hidden
            TweenService:Create(HideBtn, TweenInfo.new(0.15), {
                BackgroundColor3 = cfg.gui_hidden and Color3.fromRGB(60, 20, 120) or Color3.fromRGB(20, 20, 40)
            }):Play()
        end
        hb_moved=false;hb_tid=nil
    end
end)

-- RenderStepped loop
RunService.RenderStepped:Connect(function()
    local vp = Camera.ViewportSize
    local center = Vector2.new(vp.X / 2, vp.Y / 2)
    fov_draw.Position = center

    local target_part = closest_target()

    if cfg.enabled and target_part then
        spoof_pos = predicted_pos(target_part)
    else
        spoof_pos = nil
    end

    -- Target label
    if cfg.locked_target then
        TargetLabel.Text = "🔒 " .. cfg.locked_target.DisplayName
        TargetLabel.TextColor3 = Color3.fromRGB(80, 220, 100)
    else
        TargetLabel.Text = "No Target"
        TargetLabel.TextColor3 = Color3.fromRGB(140, 140, 160)
    end

    -- FOV circle color: red when locked, yellow when idle
    if cfg.show_fov then
        fov_draw.Color = target_part and Color3.fromRGB(255, 80, 80) or cfg.fov_color
    end

    -- Line + dot to target
    if target_part and cfg.show_line then
        local sp = screen_pos(target_part)
        if sp then
            line_draw.Visible = true
            line_draw.From = center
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

    -- ESP box around locked target
    if target_part and cfg.enabled then
        local char = target_part.Parent
        local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
        if root then
            local sp2, depth = screen_pos(root)
            if sp2 and depth > 0 then
                local scale = 1 / depth * 1800
                local w, h = scale * 2.2, scale * 5.5
                target_box.Visible = true
                target_box.Position = Vector2.new(sp2.X - w/2, sp2.Y - h/2)
                target_box.Size = Vector2.new(w, h)
            else
                target_box.Visible = false
            end
        end
    else
        target_box.Visible = false
    end
end)
