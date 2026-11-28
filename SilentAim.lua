-- SilentAim v1.0 | Universal Executor | Mobile + PC

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Camera = workspace.CurrentCamera

local lp = Players.LocalPlayer
local mouse = lp:GetMouse()

local cfg = {
    enabled = false,
    fov = 120,
    smoothness = 0,
    target_part = "Head",
    parts = {"Head", "HumanoidRootPart", "UpperTorso", "LowerTorso", "Random"},
    show_fov = true,
    gui_hidden = false,
}

local current_target = nil
local current_target_part = nil

local function get_parts_list()
    return cfg.parts
end

local function screen_pos(part)
    local ok, pos = pcall(function()
        return Camera:WorldToViewportPoint(part.Position)
    end)
    if ok then return Vector2.new(pos.X, pos.Y), pos.Z end
    return nil, nil
end

local function in_fov(part)
    local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
    local sp, depth = screen_pos(part)
    if not sp or depth <= 0 then return false end
    return (sp - center).Magnitude <= cfg.fov
end

local function pick_part(char, part_name)
    if part_name == "Random" then
        local valid = {}
        for _, p in ipairs({"Head", "HumanoidRootPart", "UpperTorso", "LowerTorso"}) do
            if char:FindFirstChild(p) then table.insert(valid, p) end
        end
        if #valid == 0 then return nil end
        return char[valid[math.random(1, #valid)]]
    end
    return char:FindFirstChild(part_name)
end

local function closest_target()
    local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
    local best_dist = math.huge
    local best_player = nil
    local best_part = nil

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
            best_player = p
            best_part = part
        end
    end

    return best_player, best_part
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "SilentAimGui"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.DisplayOrder = 999

local ok_sg = pcall(function()
    ScreenGui.Parent = game:GetService("CoreGui")
end)
if not ok_sg then
    ScreenGui.Parent = lp.PlayerGui
end

local fov_draw = Drawing.new("Circle")
fov_draw.Visible = true
fov_draw.Radius = cfg.fov
fov_draw.Color = Color3.fromRGB(255, 255, 0)
fov_draw.Thickness = 1.5
fov_draw.Filled = false
fov_draw.NumSides = 64
fov_draw.Position = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)

local line_draw = Drawing.new("Line")
line_draw.Visible = false
line_draw.Color = Color3.fromRGB(255, 80, 80)
line_draw.Thickness = 1.5
line_draw.Transparency = 0.8

local MainFrame = Instance.new("Frame")
MainFrame.Size = UDim2.new(0, 280, 0, 340)
MainFrame.Position = UDim2.new(0, 80, 0, 80)
MainFrame.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Name = "MainFrame"
MainFrame.Parent = ScreenGui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 8)
corner.Parent = MainFrame

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(80, 80, 180)
stroke.Thickness = 1.2
stroke.Parent = MainFrame

local TitleBar = Instance.new("Frame")
TitleBar.Size = UDim2.new(1, 0, 0, 36)
TitleBar.BackgroundColor3 = Color3.fromRGB(28, 28, 44)
TitleBar.BorderSizePixel = 0
TitleBar.Name = "TitleBar"
TitleBar.Parent = MainFrame

local tc = Instance.new("UICorner")
tc.CornerRadius = UDim.new(0, 8)
tc.Parent = TitleBar

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Size = UDim2.new(1, -10, 1, 0)
TitleLabel.Position = UDim2.new(0, 10, 0, 0)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Text = "⬡ Silent Aim"
TitleLabel.TextColor3 = Color3.fromRGB(200, 200, 255)
TitleLabel.TextSize = 15
TitleLabel.Font = Enum.Font.GothamBold
TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
TitleLabel.Parent = TitleBar

local Content = Instance.new("Frame")
Content.Size = UDim2.new(1, -16, 1, -44)
Content.Position = UDim2.new(0, 8, 0, 40)
Content.BackgroundTransparency = 1
Content.Parent = MainFrame

local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Vertical
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0, 6)
layout.Parent = Content

local function make_label(text, parent, order)
    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(1, 0, 0, 16)
    l.BackgroundTransparency = 1
    l.Text = text
    l.TextColor3 = Color3.fromRGB(160, 160, 200)
    l.TextSize = 12
    l.Font = Enum.Font.Gotham
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.LayoutOrder = order
    l.Parent = parent
    return l
end

local function make_toggle(label_text, state, callback, order)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 28)
    row.BackgroundTransparency = 1
    row.LayoutOrder = order
    row.Parent = Content

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0.7, 0, 1, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = label_text
    lbl.TextColor3 = Color3.fromRGB(220, 220, 255)
    lbl.TextSize = 13
    lbl.Font = Enum.Font.Gotham
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 46, 0, 22)
    btn.Position = UDim2.new(1, -46, 0.5, -11)
    btn.BackgroundColor3 = state and Color3.fromRGB(80, 200, 120) or Color3.fromRGB(80, 80, 80)
    btn.Text = state and "ON" or "OFF"
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.TextSize = 11
    btn.Font = Enum.Font.GothamBold
    btn.BorderSizePixel = 0
    btn.Parent = row

    local bc = Instance.new("UICorner")
    bc.CornerRadius = UDim.new(0, 11)
    bc.Parent = btn

    local active = state
    btn.MouseButton1Click:Connect(function()
        active = not active
        btn.BackgroundColor3 = active and Color3.fromRGB(80, 200, 120) or Color3.fromRGB(80, 80, 80)
        btn.Text = active and "ON" or "OFF"
        callback(active)
    end)

    return btn
end

local function make_slider(label_text, min_v, max_v, default_v, callback, order)
    local container = Instance.new("Frame")
    container.Size = UDim2.new(1, 0, 0, 44)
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
    track.Size = UDim2.new(1, 0, 0, 10)
    track.Position = UDim2.new(0, 0, 0, 20)
    track.BackgroundColor3 = Color3.fromRGB(50, 50, 70)
    track.BorderSizePixel = 0
    track.Parent = container

    local tc2 = Instance.new("UICorner")
    tc2.CornerRadius = UDim.new(0, 5)
    tc2.Parent = track

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new((default_v - min_v) / (max_v - min_v), 0, 1, 0)
    fill.BackgroundColor3 = Color3.fromRGB(100, 100, 220)
    fill.BorderSizePixel = 0
    fill.Parent = track

    local fc = Instance.new("UICorner")
    fc.CornerRadius = UDim.new(0, 5)
    fc.Parent = fill

    local knob = Instance.new("TextButton")
    knob.Size = UDim2.new(0, 16, 0, 16)
    knob.AnchorPoint = Vector2.new(0.5, 0.5)
    knob.Position = UDim2.new((default_v - min_v) / (max_v - min_v), 0, 0.5, 0)
    knob.BackgroundColor3 = Color3.fromRGB(180, 180, 255)
    knob.Text = ""
    knob.BorderSizePixel = 0
    knob.Parent = track

    local kc = Instance.new("UICorner")
    kc.CornerRadius = UDim.new(0, 8)
    kc.Parent = knob

    local dragging = false

    local function update_from_x(abs_x)
        local track_abs = track.AbsolutePosition.X
        local track_w = track.AbsoluteSize.X
        local ratio = math.clamp((abs_x - track_abs) / track_w, 0, 1)
        local val = math.floor(min_v + ratio * (max_v - min_v))
        fill.Size = UDim2.new(ratio, 0, 1, 0)
        knob.Position = UDim2.new(ratio, 0, 0.5, 0)
        lbl.Text = label_text .. ": " .. tostring(val)
        callback(val)
    end

    knob.MouseButton1Down:Connect(function() dragging = true end)
    track.MouseButton1Down:Connect(function()
        dragging = true
        update_from_x(mouse.X)
    end)

    UserInputService.InputChanged:Connect(function(inp)
        if dragging and inp.UserInputType == Enum.UserInputType.MouseMovement then
            update_from_x(inp.Position.X)
        end
        if inp.UserInputType == Enum.UserInputType.Touch and dragging then
            update_from_x(inp.Position.X)
        end
    end)

    UserInputService.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)

    return container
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

    local selected = Instance.new("TextButton")
    selected.Size = UDim2.new(1, 0, 0, 28)
    selected.Position = UDim2.new(0, 0, 0, 18)
    selected.BackgroundColor3 = Color3.fromRGB(35, 35, 55)
    selected.Text = "▾  " .. default
    selected.TextColor3 = Color3.fromRGB(220, 220, 255)
    selected.TextSize = 12
    selected.Font = Enum.Font.Gotham
    selected.BorderSizePixel = 0
    selected.Parent = container

    local sc = Instance.new("UICorner")
    sc.CornerRadius = UDim.new(0, 6)
    sc.Parent = selected

    local dropdown_open = false
    local option_frames = {}

    local function close_dropdown()
        for _, f in ipairs(option_frames) do f:Destroy() end
        option_frames = {}
        dropdown_open = false
    end

    selected.MouseButton1Click:Connect(function()
        if dropdown_open then
            close_dropdown()
            return
        end
        dropdown_open = true
        for i, opt in ipairs(options) do
            local ob = Instance.new("TextButton")
            ob.Size = UDim2.new(1, 0, 0, 24)
            ob.Position = UDim2.new(0, 0, 0, 46 + (i - 1) * 26)
            ob.BackgroundColor3 = Color3.fromRGB(40, 40, 60)
            ob.Text = opt
            ob.TextColor3 = Color3.fromRGB(200, 200, 255)
            ob.TextSize = 12
            ob.Font = Enum.Font.Gotham
            ob.BorderSizePixel = 0
            ob.ZIndex = 10
            ob.Parent = container

            local oc = Instance.new("UICorner")
            oc.CornerRadius = UDim.new(0, 5)
            oc.Parent = ob

            ob.MouseButton1Click:Connect(function()
                selected.Text = "▾  " .. opt
                callback(opt)
                close_dropdown()
            end)

            table.insert(option_frames, ob)
        end
    end)

    return container
end

make_toggle("Silent Aim", cfg.enabled, function(v)
    cfg.enabled = v
end, 1)

make_toggle("Show FOV Circle", cfg.show_fov, function(v)
    cfg.show_fov = v
    fov_draw.Visible = v
end, 2)

make_slider("FOV Radius", 10, 400, cfg.fov, function(v)
    cfg.fov = v
    fov_draw.Radius = v
end, 3)

make_slider("Smoothness", 0, 100, cfg.smoothness, function(v)
    cfg.smoothness = v
end, 4)

make_dropdown("Target Part", cfg.parts, cfg.target_part, function(v)
    cfg.target_part = v
end, 5)

local drag_gui = false
local drag_offset = Vector2.new()

local function connect_drag(frame, handle)
    local is_mobile = UserInputService.TouchEnabled and not UserInputService.MouseEnabled

    handle.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
            drag_gui = true
            drag_offset = Vector2.new(
                inp.Position.X - frame.AbsolutePosition.X,
                inp.Position.Y - frame.AbsolutePosition.Y
            )
        end
    end)

    UserInputService.InputChanged:Connect(function(inp)
        if drag_gui then
            if inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch then
                local vp = Camera.ViewportSize
                local nx = math.clamp(inp.Position.X - drag_offset.X, 0, vp.X - frame.AbsoluteSize.X)
                local ny = math.clamp(inp.Position.Y - drag_offset.Y, 0, vp.Y - frame.AbsoluteSize.Y)
                frame.Position = UDim2.new(0, nx, 0, ny)
            end
        end
    end)

    UserInputService.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
            drag_gui = false
        end
    end)
end

connect_drag(MainFrame, TitleBar)

local HideBtn = Instance.new("TextButton")
HideBtn.Size = UDim2.new(0, 44, 0, 44)
HideBtn.Position = UDim2.new(0, 10, 0.5, 0)
HideBtn.BackgroundColor3 = Color3.fromRGB(28, 28, 50)
HideBtn.Text = "⬡"
HideBtn.TextColor3 = Color3.fromRGB(180, 180, 255)
HideBtn.TextSize = 20
HideBtn.Font = Enum.Font.GothamBold
HideBtn.BorderSizePixel = 0
HideBtn.Name = "HideBtn"
HideBtn.Parent = ScreenGui

local hbc = Instance.new("UICorner")
hbc.CornerRadius = UDim.new(1, 0)
hbc.Parent = HideBtn

local hbstroke = Instance.new("UIStroke")
hbstroke.Color = Color3.fromRGB(80, 80, 180)
hbstroke.Thickness = 1.2
hbstroke.Parent = HideBtn

local hide_drag = false
local hide_offset = Vector2.new()

HideBtn.InputBegan:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
        hide_drag = true
        hide_offset = Vector2.new(
            inp.Position.X - HideBtn.AbsolutePosition.X,
            inp.Position.Y - HideBtn.AbsolutePosition.Y
        )
    end
end)

UserInputService.InputChanged:Connect(function(inp)
    if hide_drag then
        if inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch then
            local vp = Camera.ViewportSize
            local nx = math.clamp(inp.Position.X - hide_offset.X, 0, vp.X - HideBtn.AbsoluteSize.X)
            local ny = math.clamp(inp.Position.Y - hide_offset.Y, 0, vp.Y - HideBtn.AbsoluteSize.Y)
            HideBtn.Position = UDim2.new(0, nx, 0, ny)
        end
    end
end)

UserInputService.InputEnded:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
        if not hide_drag then return end
        local moved = (Vector2.new(HideBtn.AbsolutePosition.X, HideBtn.AbsolutePosition.Y) - Vector2.new(
            HideBtn.AbsolutePosition.X - (inp.Position.X - hide_offset.X - HideBtn.AbsolutePosition.X),
            HideBtn.AbsolutePosition.Y - (inp.Position.Y - hide_offset.Y - HideBtn.AbsolutePosition.Y)
        )).Magnitude
        hide_drag = false
    end
end)

HideBtn.MouseButton1Click:Connect(function()
    cfg.gui_hidden = not cfg.gui_hidden
    MainFrame.Visible = not cfg.gui_hidden
    HideBtn.Text = cfg.gui_hidden and "⬡" or "⬡"
    HideBtn.BackgroundColor3 = cfg.gui_hidden and Color3.fromRGB(50, 28, 80) or Color3.fromRGB(28, 28, 50)
end)

local function apply_silent(target_part)
    if not target_part then return end
    local ok, cframe = pcall(function()
        return CFrame.new(Camera.CFrame.Position, target_part.Position)
    end)
    if not ok then return end

    if cfg.smoothness <= 0 then
        Camera.CFrame = cframe
    else
        local factor = 1 - (cfg.smoothness / 100)
        Camera.CFrame = Camera.CFrame:Lerp(cframe, factor)
    end
end

RunService.RenderStepped:Connect(function()
    local vp = Camera.ViewportSize
    local center = Vector2.new(vp.X / 2, vp.Y / 2)
    fov_draw.Position = center

    local target_player, target_part = closest_target()
    current_target = target_player
    current_target_part = target_part

    if target_part then
        local sp = screen_pos(target_part)
        if sp then
            line_draw.Visible = cfg.show_fov
            line_draw.From = center
            line_draw.To = sp
        else
            line_draw.Visible = false
        end
    else
        line_draw.Visible = false
    end

    if not cfg.enabled then return end
    if not target_part then return end

    local firing = false
    if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
        firing = true
    end
    if UserInputService.TouchEnabled then
        local touches = UserInputService:GetTouchingParts()
        if touches and #touches > 0 then firing = true end
    end

    if firing then
        apply_silent(target_part)
    end
end)
