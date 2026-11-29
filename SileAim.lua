-- DaHood Cheat | v8.0 | Mobile + PC

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Camera = workspace.CurrentCamera
local lp = Players.LocalPlayer
local mouse = lp:GetMouse()

local cfg = {
    -- Aimbot
    aim_enabled = false,
    aim_prediction = 0.14,
    aim_team_check = false,
    aim_visible_check = false,
    aim_dead_check = true,
    aim_smoothing = 0,
    aim_fov = 120,
    aim_bone = "Head",
    aim_bones = {"Head","UpperTorso","HumanoidRootPart","LowerTorso","Torso","Random"},
    -- ESP
    esp_enabled = false,
    esp_visible_check = false,
    esp_max_dist = 1000,
    esp_box = true,
    esp_box_style = "Corner",
    esp_box_styles = {"Corner","Full","Filled","3D"},
    esp_box_color = Color3.fromRGB(255,80,80),
    esp_fill_color = Color3.fromRGB(255,80,80),
    esp_fill_opacity = 0.2,
    esp_names = true,
    esp_name_color = Color3.fromRGB(255,255,255),
    esp_healthbar = true,
    esp_distance = true,
    esp_tracers = false,
    esp_tracer_color = Color3.fromRGB(255,80,80),
    esp_chams = false,
    esp_chams_color = Color3.fromRGB(255,80,80),
    esp_chams_opacity = 0.5,
    -- Utils
    fly = false, fly_speed = 50,
    speed = false, walk_speed = 32,
    jump = false, jump_power = 100,
    noclip = false,
    -- Internal
    locked_target = nil,
}

local vel_cache, pos_cache = {}, {}
local spoof_pos = nil

-- Team check helper
local function same_team(p)
    local ok, res = pcall(function()
        return lp.Team and p.Team and lp.Team == p.Team
    end)
    return ok and res
end

-- Visibility raycast: checks if a part has clear line of sight from camera
local function is_visible(part)
    local origin = Camera.CFrame.Position
    local dir = (part.Position - origin)
    local dist = dir.Magnitude
    local ray = workspace:Raycast(origin, dir.Unit * dist, RaycastParams.new())
    if not ray then return true end
    local hit = ray.Instance
    if not hit then return true end
    local char = lp.Character
    -- visible if the ray hit something inside the target's character tree
    local target_char = part.Parent
    local p = hit
    while p do
        if p == target_char then return true end
        p = p.Parent
    end
    return false
end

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
        return pool[math.random(1,#pool)]
    end
    return char:FindFirstChild(name)
end

local function closest_target()
    local vp = Camera.ViewportSize
    local center = Vector2.new(vp.X/2, vp.Y/2)
    local best_dist, best_part, best_player = math.huge, nil, nil
    for _, p in ipairs(Players:GetPlayers()) do
        if p == lp then continue end
        if cfg.aim_team_check and same_team(p) then continue end
        local char = p.Character
        if not char then continue end
        local hum = char:FindFirstChildOfClass("Humanoid")
        if not hum then continue end
        if cfg.aim_dead_check and hum.Health <= 0 then continue end
        local part = pick_part(char, cfg.aim_bone)
        if not part then continue end
        if cfg.aim_visible_check and not is_visible(part) then continue end
        local sp, depth = screen_pos(part)
        if not sp or depth <= 0 then continue end
        local dist = (sp - center).Magnitude
        if dist < best_dist and dist <= cfg.aim_fov then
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
    return cur + vel * math.clamp(cfg.aim_prediction + ping, 0, 0.5)
end

-- Hook 1: mouse.Hit metamethod
pcall(function()
    local mt = getrawmetatable(mouse)
    local old = mt.__index
    setreadonly(mt, false)
    mt.__index = newcclosure(function(self, key)
        if cfg.aim_enabled and spoof_pos then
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
        if subject == "MOUSEPOS" and cfg.aim_enabled and spoof_pos then return spoof_pos end
        if old_cb then return old_cb(subject, ...) end
        return mouse.Hit.p
    end
end)

-- Hook 3: BodyEffects.MousePos.Value
local function hook_mousepos(char)
    local be = char:WaitForChild("BodyEffects", 10)
    if not be then return end
    local mp = be:WaitForChild("MousePos", 10)
    if not mp then return end
    RunService.RenderStepped:Connect(function()
        if cfg.aim_enabled and spoof_pos then mp.Value = spoof_pos end
    end)
end
task.spawn(function()
    hook_mousepos(lp.Character or lp.CharacterAdded:Wait())
    lp.CharacterAdded:Connect(hook_mousepos)
end)

-- Fly
local fly_bp, fly_bg
local function start_fly()
    local char = lp.Character
    if not char then return end
    local root = char:FindFirstChild("HumanoidRootPart")
    if not root then return end
    fly_bp = Instance.new("BodyPosition")
    fly_bp.MaxForce = Vector3.new(1e5,1e5,1e5)
    fly_bp.Position = root.Position
    fly_bp.Parent = root
    fly_bg = Instance.new("BodyGyro")
    fly_bg.MaxTorque = Vector3.new(1e5,1e5,1e5)
    fly_bg.CFrame = Camera.CFrame
    fly_bg.Parent = root
end
local function stop_fly()
    if fly_bp then fly_bp:Destroy(); fly_bp = nil end
    if fly_bg then fly_bg:Destroy(); fly_bg = nil end
end
RunService.RenderStepped:Connect(function()
    if not cfg.fly then return end
    local char = lp.Character
    if not char or not fly_bp or not fly_bg then return end
    local root = char:FindFirstChild("HumanoidRootPart")
    if not root then return end
    local spd = cfg.fly_speed
    local mv = Vector3.new(0,0,0)
    if UserInputService:IsKeyDown(Enum.KeyCode.W) or UserInputService:IsKeyDown(Enum.KeyCode.Up) then mv = mv + Camera.CFrame.LookVector * spd end
    if UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.Down) then mv = mv - Camera.CFrame.LookVector * spd end
    if UserInputService:IsKeyDown(Enum.KeyCode.A) then mv = mv - Camera.CFrame.RightVector * spd end
    if UserInputService:IsKeyDown(Enum.KeyCode.D) then mv = mv + Camera.CFrame.RightVector * spd end
    if UserInputService:IsKeyDown(Enum.KeyCode.Space) then mv = mv + Vector3.new(0,spd,0) end
    if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then mv = mv - Vector3.new(0,spd,0) end
    fly_bp.Position = root.Position + mv * 0.05
    fly_bg.CFrame = Camera.CFrame
end)

local function apply_speed(char)
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if hum then hum.WalkSpeed = cfg.speed and cfg.walk_speed or 16 end
end
local function apply_jump(char)
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if hum then hum.JumpPower = cfg.jump and cfg.jump_power or 50 end
end
RunService.Stepped:Connect(function()
    if not cfg.noclip then return end
    local char = lp.Character
    if not char then return end
    for _, p in ipairs(char:GetDescendants()) do
        if p:IsA("BasePart") then p.CanCollide = false end
    end
end)
lp.CharacterAdded:Connect(function(char)
    task.wait(0.5)
    apply_speed(char); apply_jump(char)
    if cfg.fly then start_fly() end
end)

-- ESP drawing objects per player
local esp_objects = {}
local function get_esp(p)
    if not esp_objects[p] then
        local t = {}
        t.box = Drawing.new("Square")
        t.box.Visible = false; t.box.Filled = false
        t.box.Thickness = 1.2; t.box.Transparency = 1

        t.box_fill = Drawing.new("Square")
        t.box_fill.Visible = false; t.box_fill.Filled = true
        t.box_fill.Thickness = 0; t.box_fill.Transparency = cfg.esp_fill_opacity

        t.name = Drawing.new("Text")
        t.name.Visible = false; t.name.Size = 13
        t.name.Font = Drawing.Fonts.UI; t.name.Center = true
        t.name.Outline = true

        t.hp_bg = Drawing.new("Square")
        t.hp_bg.Visible = false; t.hp_bg.Filled = true
        t.hp_bg.Color = Color3.fromRGB(30,30,30); t.hp_bg.Transparency = 1
        t.hp_bg.Thickness = 0

        t.hp_bar = Drawing.new("Square")
        t.hp_bar.Visible = false; t.hp_bar.Filled = true
        t.hp_bar.Transparency = 1; t.hp_bar.Thickness = 0

        t.dist = Drawing.new("Text")
        t.dist.Visible = false; t.dist.Size = 11
        t.dist.Font = Drawing.Fonts.UI; t.dist.Center = true
        t.dist.Outline = true; t.dist.Color = Color3.fromRGB(220,220,220)

        t.tracer = Drawing.new("Line")
        t.tracer.Visible = false; t.tracer.Thickness = 1
        t.tracer.Transparency = 1

        -- Chams: highlight parts by swapping material or using SelectionBox
        t.sel_box = Instance.new("SelectionBox")
        t.sel_box.LineThickness = 0.04
        t.sel_box.SurfaceTransparency = 1 - cfg.esp_chams_opacity
        t.sel_box.SurfaceColor3 = cfg.esp_chams_color
        t.sel_box.Color3 = cfg.esp_chams_color
        t.sel_box.Visible = false
        t.sel_box.Parent = workspace

        esp_objects[p] = t
    end
    return esp_objects[p]
end

local function clear_esp(p)
    local t = esp_objects[p]
    if not t then return end
    for _, v in pairs(t) do
        pcall(function()
            if typeof(v) == "Instance" then v:Destroy()
            else v.Visible = false end
        end)
    end
    esp_objects[p] = nil
end

Players.PlayerRemoving:Connect(clear_esp)

-- Box corner drawing helper
local function draw_corners(t, x, y, w, h, color, thickness)
    local clen = math.min(w, h) * 0.25
    -- uses the box drawing object in corner mode by drawing 8 lines via 4 corner quads
    -- simplified: redraw as 4 L-shapes using Line drawings cached on t
    if not t.corners then
        t.corners = {}
        for i = 1, 8 do
            local l = Drawing.new("Line")
            l.Thickness = thickness; l.Transparency = 1
            l.Color = color; l.Visible = false
            t.corners[i] = l
        end
    end
    local lines = t.corners
    local function seg(i, ax, ay, bx, by)
        lines[i].From = Vector2.new(ax, ay)
        lines[i].To = Vector2.new(bx, by)
        lines[i].Color = color
        lines[i].Visible = true
    end
    -- TL
    seg(1, x, y, x+clen, y)
    seg(2, x, y, x, y+clen)
    -- TR
    seg(3, x+w, y, x+w-clen, y)
    seg(4, x+w, y, x+w, y+clen)
    -- BL
    seg(5, x, y+h, x+clen, y+h)
    seg(6, x, y+h, x, y+h-clen)
    -- BR
    seg(7, x+w, y+h, x+w-clen, y+h)
    seg(8, x+w, y+h, x+w, y+h-clen)
end

local function hide_corners(t)
    if t.corners then
        for _, l in ipairs(t.corners) do l.Visible = false end
    end
end

-- GUI
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "DaHoodCheat"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.DisplayOrder = 999
local ok_sg = pcall(function() ScreenGui.Parent = game:GetService("CoreGui") end)
if not ok_sg then ScreenGui.Parent = lp.PlayerGui end

local WIN_W, WIN_H = 290, 420
local MainFrame = Instance.new("Frame")
MainFrame.Size = UDim2.new(0,WIN_W,0,WIN_H)
MainFrame.Position = UDim2.new(0,60,0,80)
MainFrame.BackgroundColor3 = Color3.fromRGB(13,13,20)
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.ClipsDescendants = true
MainFrame.Parent = ScreenGui
Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0,12)
local win_stroke = Instance.new("UIStroke", MainFrame)
win_stroke.Color = Color3.fromRGB(55,45,140); win_stroke.Thickness = 1

-- Title bar
local TitleBar = Instance.new("Frame")
TitleBar.Size = UDim2.new(1,0,0,42)
TitleBar.BackgroundColor3 = Color3.fromRGB(18,16,34)
TitleBar.BorderSizePixel = 0; TitleBar.ZIndex = 2
TitleBar.Parent = MainFrame
Instance.new("UICorner", TitleBar).CornerRadius = UDim.new(0,12)
local tg = Instance.new("UIGradient", TitleBar)
tg.Color = ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(90,60,220)),ColorSequenceKeypoint.new(1,Color3.fromRGB(30,20,80))})
tg.Rotation = 90

local TitleDragBtn = Instance.new("TextButton")
TitleDragBtn.Size = UDim2.new(1,0,1,0)
TitleDragBtn.BackgroundTransparency = 1; TitleDragBtn.Text = ""
TitleDragBtn.ZIndex = 3; TitleDragBtn.Parent = TitleBar

local TitleTxt = Instance.new("TextLabel")
TitleTxt.Size = UDim2.new(1,-16,1,0); TitleTxt.Position = UDim2.new(0,12,0,0)
TitleTxt.BackgroundTransparency = 1; TitleTxt.Text = "🎯  DA HOOD CHEAT"
TitleTxt.TextColor3 = Color3.fromRGB(255,255,255); TitleTxt.TextSize = 13
TitleTxt.Font = Enum.Font.GothamBold; TitleTxt.TextXAlignment = Enum.TextXAlignment.Left
TitleTxt.ZIndex = 3; TitleTxt.Parent = TitleBar

local StatusDot = Instance.new("Frame")
StatusDot.Size = UDim2.new(0,8,0,8); StatusDot.AnchorPoint = Vector2.new(1,0.5)
StatusDot.Position = UDim2.new(1,-12,0.5,0); StatusDot.BackgroundColor3 = Color3.fromRGB(80,80,80)
StatusDot.BorderSizePixel = 0; StatusDot.ZIndex = 3; StatusDot.Parent = TitleBar
Instance.new("UICorner", StatusDot).CornerRadius = UDim.new(1,0)

-- Tab bar
local TAB_H = 34
local TabBar = Instance.new("Frame")
TabBar.Size = UDim2.new(1,0,0,TAB_H); TabBar.Position = UDim2.new(0,0,0,42)
TabBar.BackgroundColor3 = Color3.fromRGB(16,15,26); TabBar.BorderSizePixel = 0
TabBar.ZIndex = 2; TabBar.Parent = MainFrame
local tab_layout = Instance.new("UIListLayout", TabBar)
tab_layout.FillDirection = Enum.FillDirection.Horizontal
tab_layout.SortOrder = Enum.SortOrder.LayoutOrder
tab_layout.VerticalAlignment = Enum.VerticalAlignment.Center

local ContentArea = Instance.new("Frame")
ContentArea.Size = UDim2.new(1,0,1,-(42+TAB_H))
ContentArea.Position = UDim2.new(0,0,0,42+TAB_H)
ContentArea.BackgroundTransparency = 1; ContentArea.ClipsDescendants = true
ContentArea.Parent = MainFrame

local tabs = {}
local function make_tab(name, icon, order)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1/3,0,1,0)
    btn.BackgroundColor3 = Color3.fromRGB(16,15,26); btn.BorderSizePixel = 0
    btn.Text = icon.."  "..name; btn.TextColor3 = Color3.fromRGB(100,100,140)
    btn.TextSize = 11; btn.Font = Enum.Font.GothamBold
    btn.LayoutOrder = order; btn.ZIndex = 2; btn.Parent = TabBar

    local indicator = Instance.new("Frame")
    indicator.Size = UDim2.new(0.6,0,0,2); indicator.AnchorPoint = Vector2.new(0.5,1)
    indicator.Position = UDim2.new(0.5,0,1,0); indicator.BackgroundColor3 = Color3.fromRGB(100,80,220)
    indicator.BorderSizePixel = 0; indicator.Visible = false; indicator.ZIndex = 3; indicator.Parent = btn
    Instance.new("UICorner", indicator).CornerRadius = UDim.new(0,1)

    local page = Instance.new("ScrollingFrame")
    page.Size = UDim2.new(1,0,1,0); page.BackgroundTransparency = 1
    page.BorderSizePixel = 0; page.ScrollBarThickness = 3
    page.ScrollBarImageColor3 = Color3.fromRGB(80,60,180)
    page.CanvasSize = UDim2.new(0,0,0,0); page.AutomaticCanvasSize = Enum.AutomaticSize.Y
    page.ScrollingDirection = Enum.ScrollingDirection.Y; page.Visible = false; page.Parent = ContentArea

    local pl = Instance.new("UIListLayout", page)
    pl.FillDirection = Enum.FillDirection.Vertical; pl.SortOrder = Enum.SortOrder.LayoutOrder
    pl.Padding = UDim.new(0,5)

    local pp = Instance.new("UIPadding", page)
    pp.PaddingLeft = UDim.new(0,8); pp.PaddingRight = UDim.new(0,8)
    pp.PaddingTop = UDim.new(0,8); pp.PaddingBottom = UDim.new(0,8)

    tabs[name] = {btn=btn, page=page, indicator=indicator}
    btn.MouseButton1Click:Connect(function()
        for _, t in pairs(tabs) do
            t.page.Visible=false; t.indicator.Visible=false
            t.btn.TextColor3=Color3.fromRGB(100,100,140)
            t.btn.BackgroundColor3=Color3.fromRGB(16,15,26)
        end
        page.Visible=true; indicator.Visible=true
        btn.TextColor3=Color3.fromRGB(220,210,255)
        btn.BackgroundColor3=Color3.fromRGB(22,20,38)
    end)
    return page
end

local aim_page  = make_tab("Aim",  "🎯", 1)
local esp_page  = make_tab("ESP",  "👁️", 2)
local util_page = make_tab("Utils","⚡", 3)

-- UI helpers
local function section(text, page, order)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1,0,0,16); lbl.BackgroundTransparency = 1
    lbl.Text = text; lbl.TextColor3 = Color3.fromRGB(80,70,160)
    lbl.TextSize = 10; lbl.Font = Enum.Font.GothamBold
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.LayoutOrder = order; lbl.Parent = page
end

local function make_toggle(page, label_text, state, callback, order)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1,0,0,38); row.BackgroundColor3 = Color3.fromRGB(19,18,30)
    row.BorderSizePixel = 0; row.LayoutOrder = order; row.Parent = page
    Instance.new("UICorner", row).CornerRadius = UDim.new(0,8)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0.65,0,1,0); lbl.Position = UDim2.new(0,10,0,0)
    lbl.BackgroundTransparency = 1; lbl.Text = label_text
    lbl.TextColor3 = Color3.fromRGB(210,210,230); lbl.TextSize = 12
    lbl.Font = Enum.Font.Gotham; lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row

    local track = Instance.new("Frame")
    track.Size = UDim2.new(0,44,0,22); track.AnchorPoint = Vector2.new(1,0.5)
    track.Position = UDim2.new(1,-10,0.5,0)
    track.BackgroundColor3 = state and Color3.fromRGB(80,200,120) or Color3.fromRGB(50,48,70)
    track.BorderSizePixel = 0; track.Parent = row
    Instance.new("UICorner", track).CornerRadius = UDim.new(0,11)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0,16,0,16); knob.AnchorPoint = Vector2.new(0,0.5)
    knob.Position = state and UDim2.new(1,-19,0.5,0) or UDim2.new(0,3,0.5,0)
    knob.BackgroundColor3 = Color3.fromRGB(255,255,255); knob.BorderSizePixel = 0; knob.Parent = track
    Instance.new("UICorner", knob).CornerRadius = UDim.new(0,8)

    local active = state
    local ti = TweenInfo.new(0.14, Enum.EasingStyle.Quad)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1,0,1,0); btn.BackgroundTransparency = 1; btn.Text = ""; btn.Parent = row
    btn.MouseButton1Click:Connect(function()
        active = not active
        TweenService:Create(track,ti,{BackgroundColor3=active and Color3.fromRGB(80,200,120) or Color3.fromRGB(50,48,70)}):Play()
        TweenService:Create(knob,ti,{Position=active and UDim2.new(1,-19,0.5,0) or UDim2.new(0,3,0.5,0)}):Play()
        callback(active)
    end)
end

local function make_slider(page, label_text, min_v, max_v, default_v, fmt, callback, order)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1,0,0,52); row.BackgroundColor3 = Color3.fromRGB(19,18,30)
    row.BorderSizePixel = 0; row.LayoutOrder = order; row.Parent = page
    Instance.new("UICorner", row).CornerRadius = UDim.new(0,8)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0.6,0,0,20); lbl.Position = UDim2.new(0,10,0,6)
    lbl.BackgroundTransparency = 1; lbl.Text = label_text
    lbl.TextColor3 = Color3.fromRGB(210,210,230); lbl.TextSize = 12
    lbl.Font = Enum.Font.Gotham; lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.Parent = row

    local val_lbl = Instance.new("TextLabel")
    val_lbl.Size = UDim2.new(0.38,0,0,20); val_lbl.Position = UDim2.new(0.62,-10,0,6)
    val_lbl.BackgroundTransparency = 1; val_lbl.Text = string.format(fmt, default_v)
    val_lbl.TextColor3 = Color3.fromRGB(110,100,230); val_lbl.TextSize = 12
    val_lbl.Font = Enum.Font.GothamBold; val_lbl.TextXAlignment = Enum.TextXAlignment.Right; val_lbl.Parent = row

    local track = Instance.new("Frame")
    track.Size = UDim2.new(1,-20,0,6); track.Position = UDim2.new(0,10,0,36)
    track.BackgroundColor3 = Color3.fromRGB(38,36,58); track.BorderSizePixel = 0; track.Parent = row
    Instance.new("UICorner", track).CornerRadius = UDim.new(0,3)

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new((default_v-min_v)/(max_v-min_v),0,1,0)
    fill.BackgroundColor3 = Color3.fromRGB(90,80,210); fill.BorderSizePixel = 0; fill.Parent = track
    Instance.new("UICorner", fill).CornerRadius = UDim.new(0,3)

    local knob = Instance.new("TextButton")
    knob.Size = UDim2.new(0,14,0,14); knob.AnchorPoint = Vector2.new(0.5,0.5)
    knob.Position = UDim2.new((default_v-min_v)/(max_v-min_v),0,0.5,0)
    knob.BackgroundColor3 = Color3.fromRGB(170,160,255); knob.Text = ""
    knob.BorderSizePixel = 0; knob.ZIndex = 3; knob.Parent = track
    Instance.new("UICorner", knob).CornerRadius = UDim.new(0,7)

    local sliding, slide_tid = false, nil
    local function set_x(ax)
        local ratio = math.clamp((ax-track.AbsolutePosition.X)/track.AbsoluteSize.X,0,1)
        local val = math.floor(min_v+ratio*(max_v-min_v))
        fill.Size = UDim2.new(ratio,0,1,0); knob.Position = UDim2.new(ratio,0,0.5,0)
        val_lbl.Text = string.format(fmt, val); callback(val)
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
            sliding=false;slide_tid=nil
        end
    end)
end

local function make_dropdown(page, label_text, options, default, callback, order)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1,0,0,56); row.BackgroundColor3 = Color3.fromRGB(19,18,30)
    row.BorderSizePixel = 0; row.LayoutOrder = order; row.ClipsDescendants = false; row.Parent = page
    Instance.new("UICorner", row).CornerRadius = UDim.new(0,8)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1,-10,0,18); lbl.Position = UDim2.new(0,10,0,4)
    lbl.BackgroundTransparency = 1; lbl.Text = label_text
    lbl.TextColor3 = Color3.fromRGB(120,110,180); lbl.TextSize = 10
    lbl.Font = Enum.Font.GothamBold; lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.Parent = row

    local sel = Instance.new("TextButton")
    sel.Size = UDim2.new(1,-20,0,26); sel.Position = UDim2.new(0,10,0,24)
    sel.BackgroundColor3 = Color3.fromRGB(28,26,46); sel.Text = default.."  ▾"
    sel.TextColor3 = Color3.fromRGB(200,196,255); sel.TextSize = 12
    sel.Font = Enum.Font.Gotham; sel.BorderSizePixel = 0; sel.ZIndex = 5; sel.Parent = row
    Instance.new("UICorner", sel).CornerRadius = UDim.new(0,6)

    local open = false; local opt_frames = {}
    local function close_dd()
        for _, f in ipairs(opt_frames) do f:Destroy() end
        opt_frames={}; open=false
    end
    sel.MouseButton1Click:Connect(function()
        if open then close_dd() return end
        open = true
        for i2, opt in ipairs(options) do
            local ob = Instance.new("TextButton")
            ob.Size = UDim2.new(1,-20,0,28); ob.Position = UDim2.new(0,10,0,54+(i2-1)*30)
            ob.BackgroundColor3 = Color3.fromRGB(26,24,44); ob.Text = opt
            ob.TextColor3 = Color3.fromRGB(200,196,255); ob.TextSize = 12
            ob.Font = Enum.Font.Gotham; ob.BorderSizePixel = 0; ob.ZIndex = 20; ob.Parent = row
            Instance.new("UICorner", ob).CornerRadius = UDim.new(0,6)
            ob.MouseButton1Click:Connect(function() sel.Text=opt.."  ▾"; callback(opt); close_dd() end)
            table.insert(opt_frames, ob)
        end
    end)
end

-- FOV circle drawing
local fov_draw = Drawing.new("Circle")
fov_draw.Visible = true; fov_draw.Radius = cfg.aim_fov
fov_draw.Color = Color3.fromRGB(255,220,0); fov_draw.Thickness = 1.5
fov_draw.Filled = false; fov_draw.NumSides = 64

-- ==================== AIM TAB ====================
local aim_target_row = Instance.new("Frame")
aim_target_row.Size = UDim2.new(1,0,0,30); aim_target_row.BackgroundColor3 = Color3.fromRGB(16,15,28)
aim_target_row.BorderSizePixel = 0; aim_target_row.LayoutOrder = 1; aim_target_row.Parent = aim_page
Instance.new("UICorner", aim_target_row).CornerRadius = UDim.new(0,8)
local AimTargetLabel = Instance.new("TextLabel")
AimTargetLabel.Size = UDim2.new(1,-16,1,0); AimTargetLabel.Position = UDim2.new(0,10,0,0)
AimTargetLabel.BackgroundTransparency = 1; AimTargetLabel.Text = "No Target"
AimTargetLabel.TextColor3 = Color3.fromRGB(100,100,130); AimTargetLabel.TextSize = 11
AimTargetLabel.Font = Enum.Font.Gotham; AimTargetLabel.TextXAlignment = Enum.TextXAlignment.Left
AimTargetLabel.Parent = aim_target_row

section("AIMBOT", aim_page, 2)
make_toggle(aim_page, "Enabled", cfg.aim_enabled, function(v)
    cfg.aim_enabled = v
    StatusDot.BackgroundColor3 = v and Color3.fromRGB(80,220,100) or Color3.fromRGB(80,80,80)
end, 3)
make_toggle(aim_page, "Team Check", cfg.aim_team_check, function(v) cfg.aim_team_check=v end, 4)
make_toggle(aim_page, "Visible Check", cfg.aim_visible_check, function(v) cfg.aim_visible_check=v end, 5)
make_toggle(aim_page, "Dead Check", cfg.aim_dead_check, function(v) cfg.aim_dead_check=v end, 6)
section("SETTINGS", aim_page, 7)
make_slider(aim_page, "Prediction", 0, 500, math.floor(cfg.aim_prediction*1000), "%d ms", function(v)
    cfg.aim_prediction=v/1000
end, 8)
make_slider(aim_page, "Smoothing", 0, 30, cfg.aim_smoothing, "%d", function(v)
    cfg.aim_smoothing=v
end, 9)
make_slider(aim_page, "FOV Radius", 10, 400, cfg.aim_fov, "%d px", function(v)
    cfg.aim_fov=v; fov_draw.Radius=v
end, 10)
section("BONE PRIORITY", aim_page, 11)
make_dropdown(aim_page, "Aim Bone", cfg.aim_bones, cfg.aim_bone, function(v) cfg.aim_bone=v end, 12)

-- ==================== ESP TAB ====================
section("GENERAL", esp_page, 1)
make_toggle(esp_page, "Enabled", cfg.esp_enabled, function(v) cfg.esp_enabled=v end, 2)
make_toggle(esp_page, "Visible Check", cfg.esp_visible_check, function(v) cfg.esp_visible_check=v end, 3)
make_slider(esp_page, "Max Distance", 100, 2000, cfg.esp_max_dist, "%d", function(v) cfg.esp_max_dist=v end, 4)

section("BOX", esp_page, 5)
make_toggle(esp_page, "Box", cfg.esp_box, function(v) cfg.esp_box=v end, 6)
make_dropdown(esp_page, "Box Style", cfg.esp_box_styles, cfg.esp_box_style, function(v) cfg.esp_box_style=v end, 7)

section("LABELS", esp_page, 8)
make_toggle(esp_page, "Names", cfg.esp_names, function(v) cfg.esp_names=v end, 9)
make_toggle(esp_page, "Health Bar", cfg.esp_healthbar, function(v) cfg.esp_healthbar=v end, 10)
make_toggle(esp_page, "Distance", cfg.esp_distance, function(v) cfg.esp_distance=v end, 11)

section("TRACERS", esp_page, 12)
make_toggle(esp_page, "Tracers", cfg.esp_tracers, function(v) cfg.esp_tracers=v end, 13)

section("CHAMS", esp_page, 14)
make_toggle(esp_page, "Chams", cfg.esp_chams, function(v)
    cfg.esp_chams=v
    for _, t in pairs(esp_objects) do
        if t.sel_box then t.sel_box.Visible = v end
    end
end, 15)
make_slider(esp_page, "Chams Opacity", 0, 100, math.floor(cfg.esp_chams_opacity*100), "%d%%", function(v)
    cfg.esp_chams_opacity = v/100
    for _, t in pairs(esp_objects) do
        if t.sel_box then t.sel_box.SurfaceTransparency = 1-(v/100) end
    end
end, 16)

-- ==================== UTILS TAB ====================
section("MOVEMENT", util_page, 1)
make_toggle(util_page, "Fly Hack", cfg.fly, function(v)
    cfg.fly=v
    if v then start_fly() else stop_fly() end
end, 2)
make_slider(util_page, "Fly Speed", 10, 200, cfg.fly_speed, "%d", function(v) cfg.fly_speed=v end, 3)
make_toggle(util_page, "Speed Hack", cfg.speed, function(v)
    cfg.speed=v; apply_speed(lp.Character)
end, 4)
make_slider(util_page, "Walk Speed", 16, 300, cfg.walk_speed, "%d", function(v)
    cfg.walk_speed=v; if cfg.speed then apply_speed(lp.Character) end
end, 5)
make_toggle(util_page, "Jump Hack", cfg.jump, function(v)
    cfg.jump=v; apply_jump(lp.Character)
end, 6)
make_slider(util_page, "Jump Power", 50, 500, cfg.jump_power, "%d", function(v)
    cfg.jump_power=v; if cfg.jump then apply_jump(lp.Character) end
end, 7)
section("PHYSICS", util_page, 8)
make_toggle(util_page, "Noclip", cfg.noclip, function(v)
    cfg.noclip=v
    if not v then
        local char=lp.Character
        if char then for _, p in ipairs(char:GetDescendants()) do if p:IsA("BasePart") then p.CanCollide=true end end end
    end
end, 9)

-- Activate first tab
tabs["Aim"].btn.MouseButton1Click:Fire()

-- Window drag (touch-id locked)
local gui_drag, gui_dp, gui_tid = false, Vector2.new(), nil
TitleDragBtn.InputBegan:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 then
        gui_drag=true;gui_tid=nil
        gui_dp=Vector2.new(i.Position.X-MainFrame.AbsolutePosition.X, i.Position.Y-MainFrame.AbsolutePosition.Y)
    elseif i.UserInputType==Enum.UserInputType.Touch then
        gui_drag=true;gui_tid=i
        gui_dp=Vector2.new(i.Position.X-MainFrame.AbsolutePosition.X, i.Position.Y-MainFrame.AbsolutePosition.Y)
    end
end)
UserInputService.InputChanged:Connect(function(i)
    if not gui_drag then return end
    if i.UserInputType==Enum.UserInputType.MouseMovement or (i.UserInputType==Enum.UserInputType.Touch and i==gui_tid) then
        local vp=Camera.ViewportSize
        MainFrame.Position=UDim2.new(0,math.clamp(i.Position.X-gui_dp.X,0,vp.X-MainFrame.AbsoluteSize.X),0,math.clamp(i.Position.Y-gui_dp.Y,0,vp.Y-MainFrame.AbsoluteSize.Y))
    end
end)
UserInputService.InputEnded:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 or (i.UserInputType==Enum.UserInputType.Touch and i==gui_tid) then
        gui_drag=false;gui_tid=nil
    end
end)

-- Hide button
local HideBtn = Instance.new("TextButton")
HideBtn.Size = UDim2.new(0,50,0,50); HideBtn.Position = UDim2.new(0,14,0.5,-25)
HideBtn.BackgroundColor3 = Color3.fromRGB(18,16,38); HideBtn.Text = "🎯"
HideBtn.TextSize = 20; HideBtn.Font = Enum.Font.GothamBold
HideBtn.BorderSizePixel = 0; HideBtn.ZIndex = 10; HideBtn.Parent = ScreenGui
Instance.new("UICorner", HideBtn).CornerRadius = UDim.new(1,0)
local hbst = Instance.new("UIStroke", HideBtn)
hbst.Color = Color3.fromRGB(90,60,220); hbst.Thickness = 1.5

local hb_drag, hb_dp, hb_moved, hb_tid = false, Vector2.new(), false, nil
local gui_visible = true

HideBtn.InputBegan:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 then
        hb_drag=true;hb_moved=false;hb_tid=nil
        hb_dp=Vector2.new(i.Position.X-HideBtn.AbsolutePosition.X, i.Position.Y-HideBtn.AbsolutePosition.Y)
    elseif i.UserInputType==Enum.UserInputType.Touch then
        hb_drag=true;hb_moved=false;hb_tid=i
        hb_dp=Vector2.new(i.Position.X-HideBtn.AbsolutePosition.X, i.Position.Y-HideBtn.AbsolutePosition.Y)
    end
end)
UserInputService.InputChanged:Connect(function(i)
    if not hb_drag then return end
    if i.UserInputType==Enum.UserInputType.MouseMovement or (i.UserInputType==Enum.UserInputType.Touch and i==hb_tid) then
        local dx=i.Position.X-hb_dp.X-HideBtn.AbsolutePosition.X
        local dy=i.Position.Y-hb_dp.Y-HideBtn.AbsolutePosition.Y
        if math.abs(dx)>5 or math.abs(dy)>5 then hb_moved=true end
        local vp=Camera.ViewportSize
        HideBtn.Position=UDim2.new(0,math.clamp(i.Position.X-hb_dp.X,0,vp.X-HideBtn.AbsoluteSize.X),0,math.clamp(i.Position.Y-hb_dp.Y,0,vp.Y-HideBtn.AbsoluteSize.Y))
    end
end)
UserInputService.InputEnded:Connect(function(i)
    if not hb_drag then return end
    if i.UserInputType==Enum.UserInputType.MouseButton1 or (i.UserInputType==Enum.UserInputType.Touch and i==hb_tid) then
        hb_drag=false
        if not hb_moved then
            gui_visible=not gui_visible; MainFrame.Visible=gui_visible
            TweenService:Create(HideBtn,TweenInfo.new(0.15),{BackgroundColor3=gui_visible and Color3.fromRGB(18,16,38) or Color3.fromRGB(55,20,110)}):Play()
        end
        hb_moved=false;hb_tid=nil
    end
end)

-- RenderStepped
RunService.RenderStepped:Connect(function()
    local vp = Camera.ViewportSize
    local center = Vector2.new(vp.X/2, vp.Y/2)
    fov_draw.Position = center

    -- Aimbot
    local target_part = closest_target()
    if cfg.aim_enabled and target_part then
        spoof_pos = predicted_pos(target_part)
    else
        spoof_pos = nil
    end

    if cfg.locked_target then
        AimTargetLabel.Text = "🔒  "..cfg.locked_target.DisplayName
        AimTargetLabel.TextColor3 = Color3.fromRGB(80,220,100)
    else
        AimTargetLabel.Text = "No Target"
        AimTargetLabel.TextColor3 = Color3.fromRGB(100,100,130)
    end

    fov_draw.Color = (target_part) and Color3.fromRGB(255,80,80) or Color3.fromRGB(255,220,0)

    -- ESP
    for _, p in ipairs(Players:GetPlayers()) do
        if p == lp then continue end
        local t = get_esp(p)
        local char = p.Character
        local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
        local hum = char and char:FindFirstChildOfClass("Humanoid")

        local function hide_all()
            t.box.Visible=false; t.box_fill.Visible=false; t.name.Visible=false
            t.hp_bg.Visible=false; t.hp_bar.Visible=false; t.dist.Visible=false
            t.tracer.Visible=false; t.sel_box.Visible=false; hide_corners(t)
        end

        if not cfg.esp_enabled or not root or not hum then hide_all() continue end

        local sp, depth = screen_pos(root)
        if not sp or depth <= 0 then hide_all() continue end

        local world_dist = (root.Position - Camera.CFrame.Position).Magnitude
        if world_dist > cfg.esp_max_dist then hide_all() continue end

        if cfg.esp_visible_check and not is_visible(root) then hide_all() continue end

        local scale = 1/depth * 1800
        local bw = scale * 2.2
        local bh = scale * 5.5
        local bx = sp.X - bw/2
        local by = sp.Y - bh/2

        -- Box
        if cfg.esp_box then
            local style = cfg.esp_box_style
            if style == "Full" then
                t.box.Visible=true; t.box.Position=Vector2.new(bx,by)
                t.box.Size=Vector2.new(bw,bh); t.box.Color=cfg.esp_box_color
                t.box_fill.Visible=false; hide_corners(t)
            elseif style == "Filled" then
                t.box.Visible=true; t.box.Position=Vector2.new(bx,by)
                t.box.Size=Vector2.new(bw,bh); t.box.Color=cfg.esp_box_color
                t.box_fill.Visible=true; t.box_fill.Position=Vector2.new(bx,by)
                t.box_fill.Size=Vector2.new(bw,bh); t.box_fill.Color=cfg.esp_fill_color
                t.box_fill.Transparency=cfg.esp_fill_opacity; hide_corners(t)
            elseif style == "Corner" then
                t.box.Visible=false; t.box_fill.Visible=false
                draw_corners(t, bx, by, bw, bh, cfg.esp_box_color, 1.5)
            else
                t.box.Visible=false; t.box_fill.Visible=false; hide_corners(t)
            end
        else
            t.box.Visible=false; t.box_fill.Visible=false; hide_corners(t)
        end

        -- Name
        if cfg.esp_names then
            t.name.Visible=true
            t.name.Text=p.DisplayName
            t.name.Color=cfg.esp_name_color
            t.name.Position=Vector2.new(sp.X, by-16)
        else
            t.name.Visible=false
        end

        -- Health bar
        if cfg.esp_healthbar and hum then
            local hp_ratio = math.clamp(hum.Health/hum.MaxHealth, 0, 1)
            local bar_h = bh * hp_ratio
            local bar_x = bx - 6
            t.hp_bg.Visible=true; t.hp_bg.Position=Vector2.new(bar_x, by)
            t.hp_bg.Size=Vector2.new(4, bh)
            t.hp_bar.Visible=true; t.hp_bar.Position=Vector2.new(bar_x, by+bh-bar_h)
            t.hp_bar.Size=Vector2.new(4, bar_h)
            t.hp_bar.Color=Color3.fromRGB(math.floor(255*(1-hp_ratio)), math.floor(255*hp_ratio), 50)
        else
            t.hp_bg.Visible=false; t.hp_bar.Visible=false
        end

        -- Distance
        if cfg.esp_distance then
            t.dist.Visible=true
            t.dist.Text=string.format("%.0fm", world_dist)
            t.dist.Position=Vector2.new(sp.X, by+bh+2)
        else
            t.dist.Visible=false
        end

        -- Tracers
        if cfg.esp_tracers then
            t.tracer.Visible=true
            t.tracer.From=Vector2.new(vp.X/2, vp.Y)
            t.tracer.To=Vector2.new(sp.X, by+bh)
            t.tracer.Color=cfg.esp_tracer_color
        else
            t.tracer.Visible=false
        end

        -- Chams via SelectionBox
        if cfg.esp_chams and char then
            t.sel_box.Visible=true; t.sel_box.Adornee=char
            t.sel_box.Color3=cfg.esp_chams_color
            t.sel_box.SurfaceTransparency=1-cfg.esp_chams_opacity
        else
            t.sel_box.Visible=false
        end
    end
end)
