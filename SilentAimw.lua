-- SilentAim v4.0 | Universal Executor | Mobile + PC

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Camera = workspace.CurrentCamera
local lp = Players.LocalPlayer
local mouse = lp:GetMouse()

local cfg = {
    enabled = false,
    fov = 120,
    target_part = "Head",
    parts = {"Head", "HumanoidRootPart", "UpperTorso", "Torso", "LowerTorso", "Random"},
    show_fov = true,
    gui_hidden = false,
    prediction = 0.14,
}

local vel_cache = {}
local pos_cache = {}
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
    local best_dist, best_part = math.huge, nil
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
        end
    end
    return best_part
end

local function predicted_pos(part)
    local id = part:GetDebugId()
    local now = tick()
    local cur = part.Position
    local vel = Vector3.new(0, 0, 0)
    if pos_cache[id] and vel_cache[id] then
        local dt = now - vel_cache[id].t
        if dt > 0 and dt < 0.5 then
            vel = (cur - pos_cache[id]) / dt
        end
    end
    pos_cache[id] = cur
    vel_cache[id] = {t = now}
    local ping_ok, ping_val = pcall(function()
        return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue() / 1000
    end)
    local ping = (ping_ok and ping_val or 0.08) + 0.03
    local lead = math.clamp(cfg.prediction + ping, 0, 0.5)
    return cur + vel * lead
end

-- Method 1: mouse.Hit / mouse.UnitRay hook (PC hitscan games)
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

-- Method 2: RemoteEvent:FireServer hook — intercepts the shot packet itself.
-- On mobile, weapon scripts call a RemoteEvent passing a target position or
-- Instance as an argument. This replaces that argument with the locked target
-- before it reaches the server, covering every game that uses RemoteEvents
-- for shooting regardless of platform.
local remote_hook_active = false
pcall(function()
    local old_fire = Instance.new("RemoteEvent").FireServer
    -- hookfunction replaces the C closure globally
    local hook_ok, hookfunction_fn = pcall(function() return hookfunction end)
    if not hook_ok then return end

    hookfunction_fn(
        old_fire,
        newcclosure(function(self, ...)
            if not cfg.enabled or not spoof_pos then
                return old_fire(self, ...)
            end
            local args = {...}
            -- Walk every argument: replace any Vector3 with spoof_pos,
            -- replace any BasePart/Model that belongs to a player with the locked part.
            for i, v in ipairs(args) do
                if typeof(v) == "Vector3" then
                    args[i] = spoof_pos
                elseif typeof(v) == "Instance" then
                    if v:IsA("BasePart") or v:IsA("Model") then
                        local char_check = v:IsA("Model") and v or v.Parent
                        if char_check and Players:GetPlayerFromCharacter(char_check) then
                            -- replace with the actual locked part
                            local tp = closest_target()
                            if tp then args[i] = tp end
                        end
                    end
                elseif typeof(v) == "CFrame" then
                    args[i] = CFrame.new(spoof_pos)
                end
            end
            return old_fire(self, table.unpack(args))
        end)
    )
    remote_hook_active = true
end)

-- Method 3: camera snap per Heartbeat for games raycasting directly from Camera.
-- Snaps camera to target for one physics step, defers restore before render.
local real_cf = nil
local snap_active = false
RunService.Heartbeat:Connect(function()
    if not cfg.enabled or not spoof_pos then
        if snap_active and real_cf then
            Camera.CFrame = real_cf
            snap_active = false
        end
        return
    end
    real_cf = Camera.CFrame
    Camera.CFrame = CFrame.new(real_cf.Position, spoof_pos)
    snap_active = true
    task.defer(function()
        if snap_active and real_cf then
            Camera.CFrame = real_cf
            snap_active = false
        end
    end)
end)

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "SilentAimGui"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.DisplayOrder = 999
local ok_sg = pcall(function() ScreenGui.Parent = game:GetService("CoreGui") end)
if not ok_sg then ScreenGui.Parent = lp.PlayerGui end

local fov_draw = Drawing.new("Circle")
fov_draw.Visible = true
fov_draw.Radius = cfg.fov
fov_draw.Color = Color3.fromRGB(255, 220, 0)
fov_draw.Thickness = 1.5
fov_draw.Filled = false
fov_draw.NumSides = 64
fov_draw.Position = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)

local line_draw = Drawing.new("Line")
line_draw.Visible = false
line_draw.Color = Color3.fromRGB(255, 60, 60)
line_draw.Thickness = 1.5
line_draw.Transparency = 1

local MainFrame = Instance.new("Frame")
MainFrame.Size = UDim2.new(0, 280, 0, 380)
MainFrame.Position = UDim2.new(0, 80, 0, 100)
MainFrame.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Parent = ScreenGui
Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0, 8)
local ms = Instance.new("UIStroke", MainFrame)
ms.Color = Color3.fromRGB(80, 80, 180)
ms.Thickness = 1.2

local TitleBtn = Instance.new("TextButton")
TitleBtn.Size = UDim2.new(1, 0, 0, 36)
TitleBtn.BackgroundColor3 = Color3.fromRGB(28, 28, 44)
TitleBtn.BorderSizePixel = 0
TitleBtn.Text = ""
TitleBtn.AutoButtonColor = false
TitleBtn.Parent = MainFrame
Instance.new("UICorner", TitleBtn).CornerRadius = UDim.new(0, 8)

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Size = UDim2.new(1, -10, 1, 0)
TitleLabel.Position = UDim2.new(0, 10, 0, 0)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Text = "⬡  Silent Aim"
TitleLabel.TextColor3 = Color3.fromRGB(200, 200, 255)
TitleLabel.TextSize = 15
TitleLabel.Font = Enum.Font.GothamBold
TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
TitleLabel.Parent = TitleBtn

local Content = Instance.new("Frame")
Content.Size = UDim2.new(1, -16, 1, -44)
Content.Position = UDim2.new(0, 8, 0, 42)
Content.BackgroundTransparency = 1
Content.ClipsDescendants = false
Content.Parent = MainFrame
local layout = Instance.new("UIListLayout", Content)
layout.FillDirection = Enum.FillDirection.Vertical
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0, 7)

local function make_toggle(label_text, state, callback, order)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 30)
    row.BackgroundTransparency = 1
    row.LayoutOrder = order
    row.Parent = Content
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0.65, 0, 1, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = label_text
    lbl.TextColor3 = Color3.fromRGB(220, 220, 255)
    lbl.TextSize = 13
    lbl.Font = Enum.Font.Gotham
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 52, 0, 24)
    btn.Position = UDim2.new(1, -52, 0.5, -12)
    btn.BackgroundColor3 = state and Color3.fromRGB(80, 200, 120) or Color3.fromRGB(70, 70, 70)
    btn.Text = state and "ON" or "OFF"
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.TextSize = 11
    btn.Font = Enum.Font.GothamBold
    btn.BorderSizePixel = 0
    btn.Parent = row
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 12)
    local active = state
    btn.MouseButton1Click:Connect(function()
        active = not active
        btn.BackgroundColor3 = active and Color3.fromRGB(80, 200, 120) or Color3.fromRGB(70, 70, 70)
        btn.Text = active and "ON" or "OFF"
        callback(active)
    end)
    return btn
end

local function make_slider(label_text, min_v, max_v, default_v, callback, order)
    local container = Instance.new("Frame")
    container.Size = UDim2.new(1, 0, 0, 46)
    container.BackgroundTransparency = 1
    container.LayoutOrder = order
    container.Parent = Content
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, 0, 0, 16)
    lbl.BackgroundTransparency = 1
    lbl.Text = label_text .. ": " .. tostring(default_v)
    lbl.TextColor3 = Color3.fromRGB(220, 220, 255)
    lbl.TextSize = 12
    lbl.Font = Enum.Font.Gotham
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = container
    local track = Instance.new("Frame")
    track.Size = UDim2.new(1, 0, 0, 12)
    track.Position = UDim2.new(0, 0, 0, 22)
    track.BackgroundColor3 = Color3.fromRGB(50, 50, 70)
    track.BorderSizePixel = 0
    track.Parent = container
    Instance.new("UICorner", track).CornerRadius = UDim.new(0, 6)
    local fill = Instance.new("Frame")
    fill.Size = UDim2.new((default_v - min_v) / (max_v - min_v), 0, 1, 0)
    fill.BackgroundColor3 = Color3.fromRGB(100, 100, 220)
    fill.BorderSizePixel = 0
    fill.Parent = track
    Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 6)
    local knob = Instance.new("TextButton")
    knob.Size = UDim2.new(0, 18, 0, 18)
    knob.AnchorPoint = Vector2.new(0.5, 0.5)
    knob.Position = UDim2.new((default_v - min_v) / (max_v - min_v), 0, 0.5, 0)
    knob.BackgroundColor3 = Color3.fromRGB(180, 180, 255)
    knob.Text = ""
    knob.BorderSizePixel = 0
    knob.ZIndex = 3
    knob.Parent = track
    Instance.new("UICorner", knob).CornerRadius = UDim.new(0, 9)
    local sliding = false
    local slide_touch_id = nil
    local function set_from_x(ax)
        local ratio = math.clamp((ax - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
        local val = math.floor(min_v + ratio * (max_v - min_v))
        fill.Size = UDim2.new(ratio, 0, 1, 0)
        knob.Position = UDim2.new(ratio, 0, 0.5, 0)
        lbl.Text = label_text .. ": " .. tostring(val)
        callback(val)
    end
    knob.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 then
            sliding = true; slide_touch_id = nil
        elseif inp.UserInputType == Enum.UserInputType.Touch then
            sliding = true; slide_touch_id = inp
        end
    end)
    track.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 then
            sliding = true; slide_touch_id = nil; set_from_x(inp.Position.X)
        elseif inp.UserInputType == Enum.UserInputType.Touch then
            sliding = true; slide_touch_id = inp; set_from_x(inp.Position.X)
        end
    end)
    UserInputService.InputChanged:Connect(function(inp)
        if not sliding then return end
        if inp.UserInputType == Enum.UserInputType.MouseMovement then
            set_from_x(inp.Position.X)
        elseif inp.UserInputType == Enum.UserInputType.Touch and inp == slide_touch_id then
            set_from_x(inp.Position.X)
        end
    end)
    UserInputService.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or (inp.UserInputType == Enum.UserInputType.Touch and inp == slide_touch_id) then
            sliding = false; slide_touch_id = nil
        end
    end)
end

local function make_dropdown(label_text, options, default, callback, order)
    local container = Instance.new("Frame")
    container.Size = UDim2.new(1, 0, 0, 52)
    container.BackgroundTransparency = 1
    container.LayoutOrder = order
    container.ClipsDescendants = false
    container.Parent = Content
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, 0, 0, 16)
    lbl.BackgroundTransparency = 1
    lbl.Text = label_text
    lbl.TextColor3 = Color3.fromRGB(220, 220, 255)
    lbl.TextSize = 12
    lbl.Font = Enum.Font.Gotham
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = container
    local sel = Instance.new("TextButton")
    sel.Size = UDim2.new(1, 0, 0, 28)
    sel.Position = UDim2.new(0, 0, 0, 18)
    sel.BackgroundColor3 = Color3.fromRGB(35, 35, 55)
    sel.Text = "▾  " .. default
    sel.TextColor3 = Color3.fromRGB(220, 220, 255)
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
            ob.Size = UDim2.new(1, 0, 0, 26)
            ob.Position = UDim2.new(0, 0, 0, 48 + (i-1)*28)
            ob.BackgroundColor3 = Color3.fromRGB(40, 40, 62)
            ob.Text = opt
            ob.TextColor3 = Color3.fromRGB(200, 200, 255)
            ob.TextSize = 12
            ob.Font = Enum.Font.Gotham
            ob.BorderSizePixel = 0
            ob.ZIndex = 10
            ob.Parent = container
            Instance.new("UICorner", ob).CornerRadius = UDim.new(0, 5)
            ob.MouseButton1Click:Connect(function()
                sel.Text = "▾  " .. opt
                callback(opt)
                close_dd()
            end)
            table.insert(opt_frames, ob)
        end
    end)
end

make_toggle("Silent Aim", cfg.enabled, function(v) cfg.enabled = v end, 1)
make_toggle("Show FOV Circle", cfg.show_fov, function(v)
    cfg.show_fov = v
    fov_draw.Visible = v
end, 2)
make_slider("FOV Radius", 10, 400, cfg.fov, function(v)
    cfg.fov = v
    fov_draw.Radius = v
end, 3)
make_slider("Prediction (ms)", 0, 500, math.floor(cfg.prediction * 1000), function(v)
    cfg.prediction = v / 1000
end, 4)
make_dropdown("Target Part", cfg.parts, cfg.target_part, function(v) cfg.target_part = v end, 5)

local gui_dragging = false
local gui_drag_pos = Vector2.new()
local gui_drag_touch_id = nil

TitleBtn.InputBegan:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1 then
        gui_dragging = true
        gui_drag_touch_id = nil
        gui_drag_pos = Vector2.new(inp.Position.X - MainFrame.AbsolutePosition.X, inp.Position.Y - MainFrame.AbsolutePosition.Y)
    elseif inp.UserInputType == Enum.UserInputType.Touch then
        gui_dragging = true
        gui_drag_touch_id = inp
        gui_drag_pos = Vector2.new(inp.Position.X - MainFrame.AbsolutePosition.X, inp.Position.Y - MainFrame.AbsolutePosition.Y)
    end
end)

UserInputService.InputChanged:Connect(function(inp)
    if not gui_dragging then return end
    if inp.UserInputType == Enum.UserInputType.MouseMovement then
        local vp = Camera.ViewportSize
        MainFrame.Position = UDim2.new(0, math.clamp(inp.Position.X - gui_drag_pos.X, 0, vp.X - MainFrame.AbsoluteSize.X), 0, math.clamp(inp.Position.Y - gui_drag_pos.Y, 0, vp.Y - MainFrame.AbsoluteSize.Y))
    elseif inp.UserInputType == Enum.UserInputType.Touch and inp == gui_drag_touch_id then
        local vp = Camera.ViewportSize
        MainFrame.Position = UDim2.new(0, math.clamp(inp.Position.X - gui_drag_pos.X, 0, vp.X - MainFrame.AbsoluteSize.X), 0, math.clamp(inp.Position.Y - gui_drag_pos.Y, 0, vp.Y - MainFrame.AbsoluteSize.Y))
    end
end)

UserInputService.InputEnded:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1 or (inp.UserInputType == Enum.UserInputType.Touch and inp == gui_drag_touch_id) then
        gui_dragging = false
        gui_drag_touch_id = nil
    end
end)

local HideBtn = Instance.new("TextButton")
HideBtn.Size = UDim2.new(0, 48, 0, 48)
HideBtn.Position = UDim2.new(0, 16, 0, 160)
HideBtn.BackgroundColor3 = Color3.fromRGB(28, 28, 50)
HideBtn.Text = "👁"
HideBtn.TextColor3 = Color3.fromRGB(180, 180, 255)
HideBtn.TextSize = 20
HideBtn.Font = Enum.Font.GothamBold
HideBtn.BorderSizePixel = 0
HideBtn.ZIndex = 10
HideBtn.Parent = ScreenGui
Instance.new("UICorner", HideBtn).CornerRadius = UDim.new(1, 0)
local hbs = Instance.new("UIStroke", HideBtn)
hbs.Color = Color3.fromRGB(100, 100, 220)
hbs.Thickness = 1.5

local hb_dragging = false
local hb_drag_pos = Vector2.new()
local hb_moved = false
local hb_touch_id = nil

HideBtn.InputBegan:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1 then
        hb_dragging = true; hb_moved = false; hb_touch_id = nil
        hb_drag_pos = Vector2.new(inp.Position.X - HideBtn.AbsolutePosition.X, inp.Position.Y - HideBtn.AbsolutePosition.Y)
    elseif inp.UserInputType == Enum.UserInputType.Touch then
        hb_dragging = true; hb_moved = false; hb_touch_id = inp
        hb_drag_pos = Vector2.new(inp.Position.X - HideBtn.AbsolutePosition.X, inp.Position.Y - HideBtn.AbsolutePosition.Y)
    end
end)

UserInputService.InputChanged:Connect(function(inp)
    if not hb_dragging then return end
    if inp.UserInputType == Enum.UserInputType.MouseMovement or (inp.UserInputType == Enum.UserInputType.Touch and inp == hb_touch_id) then
        local dx = inp.Position.X - hb_drag_pos.X - HideBtn.AbsolutePosition.X
        local dy = inp.Position.Y - hb_drag_pos.Y - HideBtn.AbsolutePosition.Y
        if math.abs(dx) > 4 or math.abs(dy) > 4 then hb_moved = true end
        local vp = Camera.ViewportSize
        HideBtn.Position = UDim2.new(0, math.clamp(inp.Position.X - hb_drag_pos.X, 0, vp.X - HideBtn.AbsoluteSize.X), 0, math.clamp(inp.Position.Y - hb_drag_pos.Y, 0, vp.Y - HideBtn.AbsoluteSize.Y))
    end
end)

UserInputService.InputEnded:Connect(function(inp)
    if not hb_dragging then return end
    if inp.UserInputType == Enum.UserInputType.MouseButton1 or (inp.UserInputType == Enum.UserInputType.Touch and inp == hb_touch_id) then
        hb_dragging = false
        if not hb_moved then
            cfg.gui_hidden = not cfg.gui_hidden
            MainFrame.Visible = not cfg.gui_hidden
            HideBtn.BackgroundColor3 = cfg.gui_hidden and Color3.fromRGB(60, 30, 90) or Color3.fromRGB(28, 28, 50)
        end
        hb_moved = false; hb_touch_id = nil
    end
end)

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
    if target_part and cfg.show_fov then
        local sp = screen_pos(target_part)
        if sp then
            line_draw.Visible = true
            line_draw.From = center
            line_draw.To = sp
        else
            line_draw.Visible = false
        end
    else
        line_draw.Visible = false
    end
end)
