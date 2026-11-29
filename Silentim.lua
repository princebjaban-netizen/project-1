-- DaHood Cheat v9.0 | Mobile + PC

local Players       = game:GetService("Players")
local RunService    = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService  = game:GetService("TweenService")
local Camera        = workspace.CurrentCamera
local lp            = Players.LocalPlayer
local mouse         = lp:GetMouse()

-- ── CONFIG ───────────────────────────────────────────────────────────────────
local cfg = {
    aim_enabled      = false,
    aim_prediction   = 0.14,
    aim_team_check   = false,
    aim_visible_check= false,
    aim_dead_check   = true,
    aim_smoothing    = 0,
    aim_fov          = 120,
    aim_bone         = "Head",
    aim_bones        = {"Head","UpperTorso","HumanoidRootPart","LowerTorso","Torso","Random"},

    esp_enabled      = false,
    esp_visible_check= false,
    esp_max_dist     = 1000,
    esp_box          = true,
    esp_box_style    = "Corner",
    esp_box_styles   = {"Corner","Full","Filled"},
    esp_box_color    = Color3.fromRGB(255,80,80),
    esp_fill_color   = Color3.fromRGB(255,80,80),
    esp_fill_opacity = 0.2,
    esp_names        = true,
    esp_name_color   = Color3.fromRGB(255,255,255),
    esp_healthbar    = true,
    esp_distance     = true,
    esp_tracers      = false,
    esp_tracer_color = Color3.fromRGB(255,80,80),
    esp_chams        = false,
    esp_chams_color  = Color3.fromRGB(255,60,60),

    fly              = false, fly_speed  = 50,
    speed            = false, walk_speed = 32,
    jump             = false, jump_power = 100,
    noclip           = false,

    locked_target    = nil,
}

-- ── HELPERS ──────────────────────────────────────────────────────────────────
local vel_cache, pos_cache = {}, {}
local spoof_pos = nil

local function screen_pos(part)
    local ok, pos = pcall(function()
        return Camera:WorldToViewportPoint(part.Position)
    end)
    if ok then return Vector2.new(pos.X, pos.Y), pos.Z end
    return nil, nil
end

local function same_team(p)
    local ok, r = pcall(function() return lp.Team and p.Team == lp.Team end)
    return ok and r
end

local function is_visible(part)
    local origin = Camera.CFrame.Position
    local dir    = part.Position - origin
    local rp     = RaycastParams.new()
    rp.FilterDescendantsInstances = {lp.Character or Instance.new("Folder")}
    rp.FilterType = Enum.RaycastFilterType.Exclude
    local ray = workspace:Raycast(origin, dir, rp)
    if not ray then return true end
    local ancestor = ray.Instance
    while ancestor do
        if ancestor == part.Parent then return true end
        ancestor = ancestor.Parent
    end
    return false
end

local function pick_part(char, name)
    if name == "Random" then
        local pool = {}
        for _, n in ipairs({"Head","HumanoidRootPart","UpperTorso","Torso","LowerTorso"}) do
            if char:FindFirstChild(n) then table.insert(pool, char[n]) end
        end
        return #pool > 0 and pool[math.random(1,#pool)] or nil
    end
    return char:FindFirstChild(name)
end

local function closest_target()
    local vp     = Camera.ViewportSize
    local center = Vector2.new(vp.X/2, vp.Y/2)
    local best_d, best_part, best_p = math.huge, nil, nil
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
        local d = (sp - center).Magnitude
        if d < best_d and d <= cfg.aim_fov then
            best_d = d; best_part = part; best_p = p
        end
    end
    cfg.locked_target = best_p
    return best_part
end

local function predicted_pos(part)
    local id  = part:GetDebugId()
    local now = tick()
    local cur = part.Position
    local vel = Vector3.zero
    if pos_cache[id] and vel_cache[id] then
        local dt = now - vel_cache[id].t
        if dt > 0 and dt < 0.5 then vel = (cur - pos_cache[id]) / dt end
    end
    pos_cache[id] = cur; vel_cache[id] = {t = now}
    local ok, pv = pcall(function()
        return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()/1000
    end)
    local lead = math.clamp(cfg.aim_prediction + (ok and pv or 0.08) + 0.03, 0, 0.5)
    return cur + vel * lead
end

-- ── DA HOOD HOOKS ─────────────────────────────────────────────────────────────
-- Hook 1: mouse metamethod
pcall(function()
    local mt  = getrawmetatable(mouse)
    local old = mt.__index
    setreadonly(mt, false)
    mt.__index = newcclosure(function(self, key)
        if cfg.aim_enabled and spoof_pos then
            if key == "Hit"     then return CFrame.new(spoof_pos) end
            if key == "UnitRay" then
                local o = Camera.CFrame.Position
                return Ray.new(o,(spoof_pos-o).Unit)
            end
        end
        return old(self, key)
    end)
    setreadonly(mt, true)
end)

-- Hook 2: RemoteFunction MOUSEPOS invoke
task.spawn(function()
    local RS = game:GetService("ReplicatedStorage")
    local folder = RS:WaitForChild("RemoteFunction",10)
    if not folder then return end
    local rf = folder:WaitForChild("RemoteFunction",10)
    if not rf then return end
    local old_cb = rf.OnClientInvoke
    rf.OnClientInvoke = function(subject,...)
        if subject=="MOUSEPOS" and cfg.aim_enabled and spoof_pos then return spoof_pos end
        if old_cb then return old_cb(subject,...) end
        return mouse.Hit.p
    end
end)

-- Hook 3: BodyEffects.MousePos.Value direct write
local function hook_mp(char)
    local be = char:WaitForChild("BodyEffects",10); if not be then return end
    local mp = be:WaitForChild("MousePos",10);      if not mp then return end
    RunService.RenderStepped:Connect(function()
        if cfg.aim_enabled and spoof_pos then mp.Value = spoof_pos end
    end)
end
task.spawn(function()
    hook_mp(lp.Character or lp.CharacterAdded:Wait())
    lp.CharacterAdded:Connect(hook_mp)
end)

-- ── UTILS LOGIC ──────────────────────────────────────────────────────────────
local fly_bp, fly_bg
local function start_fly()
    local char = lp.Character; if not char then return end
    local root = char:FindFirstChild("HumanoidRootPart"); if not root then return end
    fly_bp = Instance.new("BodyPosition")
    fly_bp.MaxForce = Vector3.new(1e5,1e5,1e5); fly_bp.Position = root.Position; fly_bp.Parent = root
    fly_bg = Instance.new("BodyGyro")
    fly_bg.MaxTorque = Vector3.new(1e5,1e5,1e5); fly_bg.CFrame = Camera.CFrame; fly_bg.Parent = root
end
local function stop_fly()
    if fly_bp then fly_bp:Destroy(); fly_bp=nil end
    if fly_bg then fly_bg:Destroy(); fly_bg=nil end
end
RunService.RenderStepped:Connect(function()
    if not cfg.fly or not fly_bp or not fly_bg then return end
    local char = lp.Character; if not char then return end
    local root = char:FindFirstChild("HumanoidRootPart"); if not root then return end
    local spd = cfg.fly_speed; local mv = Vector3.zero
    if UserInputService:IsKeyDown(Enum.KeyCode.W)          then mv += Camera.CFrame.LookVector*spd  end
    if UserInputService:IsKeyDown(Enum.KeyCode.S)          then mv -= Camera.CFrame.LookVector*spd  end
    if UserInputService:IsKeyDown(Enum.KeyCode.A)          then mv -= Camera.CFrame.RightVector*spd end
    if UserInputService:IsKeyDown(Enum.KeyCode.D)          then mv += Camera.CFrame.RightVector*spd end
    if UserInputService:IsKeyDown(Enum.KeyCode.Space)      then mv += Vector3.new(0,spd,0)          end
    if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)  then mv -= Vector3.new(0,spd,0)          end
    fly_bp.Position = root.Position + mv*0.05; fly_bg.CFrame = Camera.CFrame
end)
local function apply_speed(char)
    local h = char and char:FindFirstChildOfClass("Humanoid")
    if h then h.WalkSpeed = cfg.speed and cfg.walk_speed or 16 end
end
local function apply_jump(char)
    local h = char and char:FindFirstChildOfClass("Humanoid")
    if h then h.JumpPower = cfg.jump and cfg.jump_power or 50 end
end
RunService.Stepped:Connect(function()
    if not cfg.noclip then return end
    local char = lp.Character; if not char then return end
    for _,p in ipairs(char:GetDescendants()) do
        if p:IsA("BasePart") then p.CanCollide = false end
    end
end)
lp.CharacterAdded:Connect(function(char)
    task.wait(0.5); apply_speed(char); apply_jump(char)
    if cfg.fly then start_fly() end
end)

-- ── CHAMS: material swap ──────────────────────────────────────────────────────
local chams_originals = {}
local function apply_chams(p, on)
    local char = p.Character; if not char then return end
    if on then
        chams_originals[p] = chams_originals[p] or {}
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") then
                chams_originals[p][part] = {mat=part.Material, col=part.Color}
                part.Material = Enum.Material.Neon
                part.Color = cfg.esp_chams_color
            end
        end
    else
        if chams_originals[p] then
            for part, orig in pairs(chams_originals[p]) do
                pcall(function() part.Material=orig.mat; part.Color=orig.col end)
            end
            chams_originals[p] = nil
        end
    end
end

-- ── ESP DRAWINGS ─────────────────────────────────────────────────────────────
local esp_pool = {}
local function get_esp(p)
    if esp_pool[p] then return esp_pool[p] end
    local function L(t,s) local d=Drawing.new(t); for k,v in pairs(s) do d[k]=v end; return d end
    local t = {
        box      = L("Square",{Visible=false,Filled=false,Thickness=1.2,Transparency=1,Color=cfg.esp_box_color}),
        fill     = L("Square",{Visible=false,Filled=true, Thickness=0, Transparency=cfg.esp_fill_opacity,Color=cfg.esp_fill_color}),
        name     = L("Text",  {Visible=false,Size=13,Font=Drawing.Fonts.UI,Center=true,Outline=true,Color=cfg.esp_name_color}),
        hp_bg    = L("Square",{Visible=false,Filled=true, Thickness=0, Transparency=1,Color=Color3.fromRGB(30,30,30)}),
        hp_bar   = L("Square",{Visible=false,Filled=true, Thickness=0, Transparency=1}),
        dist_lbl = L("Text",  {Visible=false,Size=11,Font=Drawing.Fonts.UI,Center=true,Outline=true,Color=Color3.fromRGB(220,220,220)}),
        tracer   = L("Line",  {Visible=false,Thickness=1,Transparency=1,Color=cfg.esp_tracer_color}),
        corners  = {},
    }
    for i=1,8 do
        t.corners[i] = L("Line",{Visible=false,Thickness=1.5,Transparency=1,Color=cfg.esp_box_color})
    end
    esp_pool[p] = t
    return t
end

local function hide_esp(t)
    t.box.Visible=false; t.fill.Visible=false; t.name.Visible=false
    t.hp_bg.Visible=false; t.hp_bar.Visible=false; t.dist_lbl.Visible=false
    t.tracer.Visible=false
    for _,l in ipairs(t.corners) do l.Visible=false end
end

local function draw_corner_box(t, x,y,w,h,color)
    local cl = math.min(w,h)*0.25
    local segs = {
        {x,y,x+cl,y},{x,y,x,y+cl},
        {x+w,y,x+w-cl,y},{x+w,y,x+w,y+cl},
        {x,y+h,x+cl,y+h},{x,y+h,x,y+h-cl},
        {x+w,y+h,x+w-cl,y+h},{x+w,y+h,x+w,y+h-cl},
    }
    for i,s in ipairs(segs) do
        t.corners[i].From=Vector2.new(s[1],s[2])
        t.corners[i].To=Vector2.new(s[3],s[4])
        t.corners[i].Color=color
        t.corners[i].Visible=true
    end
end

Players.PlayerRemoving:Connect(function(p)
    local t = esp_pool[p]; if not t then return end
    hide_esp(t)
    t.box:Remove(); t.fill:Remove(); t.name:Remove()
    t.hp_bg:Remove(); t.hp_bar:Remove(); t.dist_lbl:Remove(); t.tracer:Remove()
    for _,l in ipairs(t.corners) do l:Remove() end
    esp_pool[p] = nil
    apply_chams(p, false)
end)

-- ── SCREENGU ─────────────────────────────────────────────────────────────────
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "DHCheat"; ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true; ScreenGui.DisplayOrder = 9999
local ok = pcall(function() ScreenGui.Parent = game:GetService("CoreGui") end)
if not ok then ScreenGui.Parent = lp:WaitForChild("PlayerGui") end

-- FOV circle — always screen center
local fov_circle = Drawing.new("Circle")
fov_circle.Visible = true; fov_circle.Radius = cfg.aim_fov
fov_circle.Color = Color3.fromRGB(255,220,0); fov_circle.Thickness = 1.5
fov_circle.Filled = false; fov_circle.NumSides = 64

-- ── GUI WINDOW ────────────────────────────────────────────────────────────────
local WIN_W, WIN_H = 290, 430
local MainFrame = Instance.new("Frame")
MainFrame.Size = UDim2.new(0,WIN_W,0,WIN_H); MainFrame.Position = UDim2.new(0,60,0,80)
MainFrame.BackgroundColor3 = Color3.fromRGB(13,13,21); MainFrame.BorderSizePixel = 0
MainFrame.Active = true; MainFrame.ClipsDescendants = true; MainFrame.Parent = ScreenGui
Instance.new("UICorner",MainFrame).CornerRadius = UDim.new(0,12)
local ws = Instance.new("UIStroke",MainFrame); ws.Color=Color3.fromRGB(55,45,140); ws.Thickness=1

-- Title
local TitleBar = Instance.new("Frame")
TitleBar.Size=UDim2.new(1,0,0,42); TitleBar.BackgroundColor3=Color3.fromRGB(18,16,34)
TitleBar.BorderSizePixel=0; TitleBar.ZIndex=5; TitleBar.Parent=MainFrame
Instance.new("UICorner",TitleBar).CornerRadius=UDim.new(0,12)
local tg=Instance.new("UIGradient",TitleBar)
tg.Color=ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(90,60,220)),ColorSequenceKeypoint.new(1,Color3.fromRGB(30,20,80))})
tg.Rotation=90

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Size=UDim2.new(1,-16,1,0); TitleLabel.Position=UDim2.new(0,12,0,0)
TitleLabel.BackgroundTransparency=1; TitleLabel.Text="🎯  DA HOOD CHEAT"
TitleLabel.TextColor3=Color3.fromRGB(255,255,255); TitleLabel.TextSize=13
TitleLabel.Font=Enum.Font.GothamBold; TitleLabel.TextXAlignment=Enum.TextXAlignment.Left
TitleLabel.ZIndex=6; TitleLabel.Parent=TitleBar

local StatusDot = Instance.new("Frame")
StatusDot.Size=UDim2.new(0,8,0,8); StatusDot.AnchorPoint=Vector2.new(1,0.5)
StatusDot.Position=UDim2.new(1,-12,0.5,0); StatusDot.BackgroundColor3=Color3.fromRGB(80,80,80)
StatusDot.BorderSizePixel=0; StatusDot.ZIndex=6; StatusDot.Parent=TitleBar
Instance.new("UICorner",StatusDot).CornerRadius=UDim.new(1,0)

-- Tab bar (3 tabs: 1/3 width each)
local TAB_H = 34
local TabBar = Instance.new("Frame")
TabBar.Size=UDim2.new(1,0,0,TAB_H); TabBar.Position=UDim2.new(0,0,0,42)
TabBar.BackgroundColor3=Color3.fromRGB(16,15,26); TabBar.BorderSizePixel=0; TabBar.ZIndex=4; TabBar.Parent=MainFrame
local tbl=Instance.new("UIListLayout",TabBar)
tbl.FillDirection=Enum.FillDirection.Horizontal; tbl.SortOrder=Enum.SortOrder.LayoutOrder
tbl.VerticalAlignment=Enum.VerticalAlignment.Center

local ContentArea = Instance.new("Frame")
ContentArea.Size=UDim2.new(1,0,1,-(42+TAB_H)); ContentArea.Position=UDim2.new(0,0,0,42+TAB_H)
ContentArea.BackgroundTransparency=1; ContentArea.ClipsDescendants=true; ContentArea.ZIndex=3; ContentArea.Parent=MainFrame

local tabs={}
local function make_tab(name,icon,order)
    local btn=Instance.new("TextButton")
    btn.Size=UDim2.new(1/3,0,1,0); btn.BackgroundColor3=Color3.fromRGB(16,15,26)
    btn.BorderSizePixel=0; btn.Text=icon.."  "..name; btn.TextColor3=Color3.fromRGB(100,100,140)
    btn.TextSize=11; btn.Font=Enum.Font.GothamBold; btn.LayoutOrder=order; btn.ZIndex=5; btn.Parent=TabBar

    local ind=Instance.new("Frame")
    ind.Size=UDim2.new(0.6,0,0,2); ind.AnchorPoint=Vector2.new(0.5,1)
    ind.Position=UDim2.new(0.5,0,1,0); ind.BackgroundColor3=Color3.fromRGB(100,80,220)
    ind.BorderSizePixel=0; ind.Visible=false; ind.ZIndex=6; ind.Parent=btn
    Instance.new("UICorner",ind).CornerRadius=UDim.new(0,1)

    local page=Instance.new("ScrollingFrame")
    page.Size=UDim2.new(1,0,1,0); page.BackgroundTransparency=1; page.BorderSizePixel=0
    page.ScrollBarThickness=3; page.ScrollBarImageColor3=Color3.fromRGB(80,60,180)
    page.CanvasSize=UDim2.new(0,0,0,0); page.AutomaticCanvasSize=Enum.AutomaticSize.Y
    page.ScrollingDirection=Enum.ScrollingDirection.Y; page.Visible=false; page.ZIndex=3; page.Parent=ContentArea

    local pl=Instance.new("UIListLayout",page)
    pl.FillDirection=Enum.FillDirection.Vertical; pl.SortOrder=Enum.SortOrder.LayoutOrder; pl.Padding=UDim.new(0,5)
    local pp=Instance.new("UIPadding",page)
    pp.PaddingLeft=UDim.new(0,8); pp.PaddingRight=UDim.new(0,8); pp.PaddingTop=UDim.new(0,8); pp.PaddingBottom=UDim.new(0,8)

    tabs[name]={btn=btn,page=page,ind=ind}
    btn.MouseButton1Click:Connect(function()
        for _,t in pairs(tabs) do
            t.page.Visible=false; t.ind.Visible=false
            t.btn.TextColor3=Color3.fromRGB(100,100,140); t.btn.BackgroundColor3=Color3.fromRGB(16,15,26)
        end
        page.Visible=true; ind.Visible=true
        btn.TextColor3=Color3.fromRGB(220,210,255); btn.BackgroundColor3=Color3.fromRGB(22,20,38)
    end)
    return page
end

local aim_page  = make_tab("Aim","🎯",1)
local esp_page  = make_tab("ESP","👁️",2)
local util_page = make_tab("Utils","⚡",3)

-- ── UI COMPONENTS ─────────────────────────────────────────────────────────────
local function sec(text,page,order)
    local l=Instance.new("TextLabel")
    l.Size=UDim2.new(1,0,0,16); l.BackgroundTransparency=1; l.Text=text
    l.TextColor3=Color3.fromRGB(80,70,160); l.TextSize=10; l.Font=Enum.Font.GothamBold
    l.TextXAlignment=Enum.TextXAlignment.Left; l.LayoutOrder=order; l.ZIndex=4; l.Parent=page
end

local function toggle(page,label,state,cb,order)
    local row=Instance.new("Frame")
    row.Size=UDim2.new(1,0,0,38); row.BackgroundColor3=Color3.fromRGB(19,18,30)
    row.BorderSizePixel=0; row.LayoutOrder=order; row.ZIndex=4; row.Parent=page
    Instance.new("UICorner",row).CornerRadius=UDim.new(0,8)

    local lbl=Instance.new("TextLabel")
    lbl.Size=UDim2.new(0.65,0,1,0); lbl.Position=UDim2.new(0,10,0,0)
    lbl.BackgroundTransparency=1; lbl.Text=label; lbl.TextColor3=Color3.fromRGB(210,210,230)
    lbl.TextSize=12; lbl.Font=Enum.Font.Gotham; lbl.TextXAlignment=Enum.TextXAlignment.Left
    lbl.ZIndex=5; lbl.Parent=row

    local track=Instance.new("Frame")
    track.Size=UDim2.new(0,44,0,22); track.AnchorPoint=Vector2.new(1,0.5)
    track.Position=UDim2.new(1,-10,0.5,0)
    track.BackgroundColor3=state and Color3.fromRGB(80,200,120) or Color3.fromRGB(50,48,70)
    track.BorderSizePixel=0; track.ZIndex=5; track.Parent=row
    Instance.new("UICorner",track).CornerRadius=UDim.new(0,11)

    local knob=Instance.new("Frame")
    knob.Size=UDim2.new(0,16,0,16); knob.AnchorPoint=Vector2.new(0,0.5)
    knob.Position=state and UDim2.new(1,-19,0.5,0) or UDim2.new(0,3,0.5,0)
    knob.BackgroundColor3=Color3.fromRGB(255,255,255); knob.BorderSizePixel=0; knob.ZIndex=6; knob.Parent=track
    Instance.new("UICorner",knob).CornerRadius=UDim.new(0,8)

    local active=state
    local ti=TweenInfo.new(0.14,Enum.EasingStyle.Quad)
    local btn=Instance.new("TextButton")
    btn.Size=UDim2.new(1,0,1,0); btn.BackgroundTransparency=1; btn.Text=""
    btn.ZIndex=7; btn.Parent=row
    btn.MouseButton1Click:Connect(function()
        active=not active
        TweenService:Create(track,ti,{BackgroundColor3=active and Color3.fromRGB(80,200,120) or Color3.fromRGB(50,48,70)}):Play()
        TweenService:Create(knob,ti,{Position=active and UDim2.new(1,-19,0.5,0) or UDim2.new(0,3,0.5,0)}):Play()
        cb(active)
    end)
end

local function slider(page,label,min_v,max_v,def,fmt,cb,order)
    local row=Instance.new("Frame")
    row.Size=UDim2.new(1,0,0,52); row.BackgroundColor3=Color3.fromRGB(19,18,30)
    row.BorderSizePixel=0; row.LayoutOrder=order; row.ZIndex=4; row.Parent=page
    Instance.new("UICorner",row).CornerRadius=UDim.new(0,8)

    local lbl=Instance.new("TextLabel")
    lbl.Size=UDim2.new(0.6,0,0,20); lbl.Position=UDim2.new(0,10,0,6)
    lbl.BackgroundTransparency=1; lbl.Text=label; lbl.TextColor3=Color3.fromRGB(210,210,230)
    lbl.TextSize=12; lbl.Font=Enum.Font.Gotham; lbl.TextXAlignment=Enum.TextXAlignment.Left; lbl.ZIndex=5; lbl.Parent=row

    local vlbl=Instance.new("TextLabel")
    vlbl.Size=UDim2.new(0.38,0,0,20); vlbl.Position=UDim2.new(0.62,-10,0,6)
    vlbl.BackgroundTransparency=1; vlbl.Text=string.format(fmt,def)
    vlbl.TextColor3=Color3.fromRGB(110,100,230); vlbl.TextSize=12; vlbl.Font=Enum.Font.GothamBold
    vlbl.TextXAlignment=Enum.TextXAlignment.Right; vlbl.ZIndex=5; vlbl.Parent=row

    local track=Instance.new("Frame")
    track.Size=UDim2.new(1,-20,0,6); track.Position=UDim2.new(0,10,0,36)
    track.BackgroundColor3=Color3.fromRGB(38,36,58); track.BorderSizePixel=0; track.ZIndex=5; track.Parent=row
    Instance.new("UICorner",track).CornerRadius=UDim.new(0,3)

    local fill=Instance.new("Frame")
    fill.Size=UDim2.new((def-min_v)/(max_v-min_v),0,1,0)
    fill.BackgroundColor3=Color3.fromRGB(90,80,210); fill.BorderSizePixel=0; fill.ZIndex=6; fill.Parent=track
    Instance.new("UICorner",fill).CornerRadius=UDim.new(0,3)

    local knob=Instance.new("TextButton")
    knob.Size=UDim2.new(0,14,0,14); knob.AnchorPoint=Vector2.new(0.5,0.5)
    knob.Position=UDim2.new((def-min_v)/(max_v-min_v),0,0.5,0)
    knob.BackgroundColor3=Color3.fromRGB(170,160,255); knob.Text=""; knob.BorderSizePixel=0
    knob.ZIndex=7; knob.Parent=track
    Instance.new("UICorner",knob).CornerRadius=UDim.new(0,7)

    local sliding,stid=false,nil
    local function sx(ax)
        local r=math.clamp((ax-track.AbsolutePosition.X)/track.AbsoluteSize.X,0,1)
        local v=math.floor(min_v+r*(max_v-min_v))
        fill.Size=UDim2.new(r,0,1,0); knob.Position=UDim2.new(r,0,0.5,0)
        vlbl.Text=string.format(fmt,v); cb(v)
    end
    knob.InputBegan:Connect(function(i)
        if i.UserInputType==Enum.UserInputType.MouseButton1 then sliding=true;stid=nil
        elseif i.UserInputType==Enum.UserInputType.Touch then sliding=true;stid=i end
    end)
    track.InputBegan:Connect(function(i)
        if i.UserInputType==Enum.UserInputType.MouseButton1 then sliding=true;stid=nil;sx(i.Position.X)
        elseif i.UserInputType==Enum.UserInputType.Touch then sliding=true;stid=i;sx(i.Position.X) end
    end)
    UserInputService.InputChanged:Connect(function(i)
        if not sliding then return end
        if i.UserInputType==Enum.UserInputType.MouseMovement then sx(i.Position.X)
        elseif i.UserInputType==Enum.UserInputType.Touch and i==stid then sx(i.Position.X) end
    end)
    UserInputService.InputEnded:Connect(function(i)
        if i.UserInputType==Enum.UserInputType.MouseButton1 or (i.UserInputType==Enum.UserInputType.Touch and i==stid) then
            sliding=false;stid=nil
        end
    end)
end

local function dropdown(page,label,options,def,cb,order)
    local row=Instance.new("Frame")
    row.Size=UDim2.new(1,0,0,56); row.BackgroundColor3=Color3.fromRGB(19,18,30)
    row.BorderSizePixel=0; row.LayoutOrder=order; row.ClipsDescendants=false
    row.ZIndex=4; row.Parent=page
    Instance.new("UICorner",row).CornerRadius=UDim.new(0,8)

    local lbl=Instance.new("TextLabel")
    lbl.Size=UDim2.new(1,-10,0,18); lbl.Position=UDim2.new(0,10,0,4)
    lbl.BackgroundTransparency=1; lbl.Text=label; lbl.TextColor3=Color3.fromRGB(120,110,180)
    lbl.TextSize=10; lbl.Font=Enum.Font.GothamBold; lbl.TextXAlignment=Enum.TextXAlignment.Left
    lbl.ZIndex=5; lbl.Parent=row

    local sel=Instance.new("TextButton")
    sel.Size=UDim2.new(1,-20,0,26); sel.Position=UDim2.new(0,10,0,24)
    sel.BackgroundColor3=Color3.fromRGB(28,26,46); sel.Text=def.."  ▾"
    sel.TextColor3=Color3.fromRGB(200,196,255); sel.TextSize=12; sel.Font=Enum.Font.Gotham
    sel.BorderSizePixel=0; sel.ZIndex=8; sel.Parent=row
    Instance.new("UICorner",sel).CornerRadius=UDim.new(0,6)

    local open=false; local opts={}
    local function close()
        for _,f in ipairs(opts) do f:Destroy() end; opts={}; open=false
    end
    sel.MouseButton1Click:Connect(function()
        if open then close() return end; open=true
        for i2,opt in ipairs(options) do
            local ob=Instance.new("TextButton")
            ob.Size=UDim2.new(1,-20,0,28); ob.Position=UDim2.new(0,10,0,54+(i2-1)*30)
            ob.BackgroundColor3=Color3.fromRGB(26,24,44); ob.Text=opt
            ob.TextColor3=Color3.fromRGB(200,196,255); ob.TextSize=12; ob.Font=Enum.Font.Gotham
            ob.BorderSizePixel=0; ob.ZIndex=20; ob.Parent=row
            Instance.new("UICorner",ob).CornerRadius=UDim.new(0,6)
            ob.MouseButton1Click:Connect(function() sel.Text=opt.."  ▾"; cb(opt); close() end)
            table.insert(opts,ob)
        end
    end)
end

-- ── BUILD AIM TAB ─────────────────────────────────────────────────────────────
local aim_tgt=Instance.new("Frame")
aim_tgt.Size=UDim2.new(1,0,0,30); aim_tgt.BackgroundColor3=Color3.fromRGB(16,15,28)
aim_tgt.BorderSizePixel=0; aim_tgt.LayoutOrder=1; aim_tgt.ZIndex=4; aim_tgt.Parent=aim_page
Instance.new("UICorner",aim_tgt).CornerRadius=UDim.new(0,8)
local AimTgtLbl=Instance.new("TextLabel")
AimTgtLbl.Size=UDim2.new(1,-16,1,0); AimTgtLbl.Position=UDim2.new(0,10,0,0)
AimTgtLbl.BackgroundTransparency=1; AimTgtLbl.Text="No Target"
AimTgtLbl.TextColor3=Color3.fromRGB(100,100,130); AimTgtLbl.TextSize=11
AimTgtLbl.Font=Enum.Font.Gotham; AimTgtLbl.TextXAlignment=Enum.TextXAlignment.Left
AimTgtLbl.ZIndex=5; AimTgtLbl.Parent=aim_tgt

sec("AIMBOT",aim_page,2)
toggle(aim_page,"Enabled",cfg.aim_enabled,function(v)
    cfg.aim_enabled=v
    StatusDot.BackgroundColor3=v and Color3.fromRGB(80,220,100) or Color3.fromRGB(80,80,80)
end,3)
toggle(aim_page,"Team Check",cfg.aim_team_check,function(v) cfg.aim_team_check=v end,4)
toggle(aim_page,"Visible Check",cfg.aim_visible_check,function(v) cfg.aim_visible_check=v end,5)
toggle(aim_page,"Dead Check",cfg.aim_dead_check,function(v) cfg.aim_dead_check=v end,6)
sec("SETTINGS",aim_page,7)
slider(aim_page,"Prediction",0,500,math.floor(cfg.aim_prediction*1000),"%d ms",function(v) cfg.aim_prediction=v/1000 end,8)
slider(aim_page,"Smoothing",0,30,cfg.aim_smoothing,"%d",function(v) cfg.aim_smoothing=v end,9)
slider(aim_page,"FOV Radius",10,400,cfg.aim_fov,"%d px",function(v) cfg.aim_fov=v; fov_circle.Radius=v end,10)
sec("BONE PRIORITY",aim_page,11)
dropdown(aim_page,"Aim Bone",cfg.aim_bones,cfg.aim_bone,function(v) cfg.aim_bone=v end,12)

-- ── BUILD ESP TAB ─────────────────────────────────────────────────────────────
sec("GENERAL",esp_page,1)
toggle(esp_page,"Enabled",cfg.esp_enabled,function(v) cfg.esp_enabled=v end,2)
toggle(esp_page,"Visible Check",cfg.esp_visible_check,function(v) cfg.esp_visible_check=v end,3)
slider(esp_page,"Max Distance",100,2000,cfg.esp_max_dist,"%d",function(v) cfg.esp_max_dist=v end,4)
sec("BOX",esp_page,5)
toggle(esp_page,"Box",cfg.esp_box,function(v) cfg.esp_box=v end,6)
dropdown(esp_page,"Box Style",cfg.esp_box_styles,cfg.esp_box_style,function(v) cfg.esp_box_style=v end,7)
sec("LABELS",esp_page,8)
toggle(esp_page,"Names",cfg.esp_names,function(v) cfg.esp_names=v end,9)
toggle(esp_page,"Health Bar",cfg.esp_healthbar,function(v) cfg.esp_healthbar=v end,10)
toggle(esp_page,"Distance",cfg.esp_distance,function(v) cfg.esp_distance=v end,11)
sec("TRACERS",esp_page,12)
toggle(esp_page,"Tracers",cfg.esp_tracers,function(v) cfg.esp_tracers=v end,13)
sec("CHAMS",esp_page,14)
toggle(esp_page,"Chams",cfg.esp_chams,function(v)
    cfg.esp_chams=v
    for _,p in ipairs(Players:GetPlayers()) do
        if p~=lp then apply_chams(p,v) end
    end
end,15)
slider(esp_page,"Chams Opacity",0,100,math.floor(cfg.esp_chams_opacity*100 or 50),"%d%%",function(v)
    cfg.esp_chams_opacity=v/100
end,16)

-- ── BUILD UTILS TAB ───────────────────────────────────────────────────────────
sec("MOVEMENT",util_page,1)
toggle(util_page,"Fly Hack",cfg.fly,function(v) cfg.fly=v; if v then start_fly() else stop_fly() end end,2)
slider(util_page,"Fly Speed",10,200,cfg.fly_speed,"%d",function(v) cfg.fly_speed=v end,3)
toggle(util_page,"Speed Hack",cfg.speed,function(v) cfg.speed=v; apply_speed(lp.Character) end,4)
slider(util_page,"Walk Speed",16,300,cfg.walk_speed,"%d",function(v) cfg.walk_speed=v; if cfg.speed then apply_speed(lp.Character) end end,5)
toggle(util_page,"Jump Hack",cfg.jump,function(v) cfg.jump=v; apply_jump(lp.Character) end,6)
slider(util_page,"Jump Power",50,500,cfg.jump_power,"%d",function(v) cfg.jump_power=v; if cfg.jump then apply_jump(lp.Character) end end,7)
sec("PHYSICS",util_page,8)
toggle(util_page,"Noclip",cfg.noclip,function(v)
    cfg.noclip=v
    if not v then
        local c=lp.Character; if c then for _,p in ipairs(c:GetDescendants()) do if p:IsA("BasePart") then p.CanCollide=true end end end
    end
end,9)

-- Activate Aim tab on start
tabs["Aim"].btn.MouseButton1Click:Fire()

-- ── WINDOW DRAG (touch-id locked) ─────────────────────────────────────────────
local gd,gdp,gtid=false,Vector2.zero,nil
TitleBar.InputBegan:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 then
        gd=true;gtid=nil; gdp=Vector2.new(i.Position.X-MainFrame.AbsolutePosition.X,i.Position.Y-MainFrame.AbsolutePosition.Y)
    elseif i.UserInputType==Enum.UserInputType.Touch then
        gd=true;gtid=i; gdp=Vector2.new(i.Position.X-MainFrame.AbsolutePosition.X,i.Position.Y-MainFrame.AbsolutePosition.Y)
    end
end)
UserInputService.InputChanged:Connect(function(i)
    if not gd then return end
    if i.UserInputType==Enum.UserInputType.MouseMovement or (i.UserInputType==Enum.UserInputType.Touch and i==gtid) then
        local vp=Camera.ViewportSize
        MainFrame.Position=UDim2.new(0,math.clamp(i.Position.X-gdp.X,0,vp.X-WIN_W),0,math.clamp(i.Position.Y-gdp.Y,0,vp.Y-WIN_H))
    end
end)
UserInputService.InputEnded:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 or (i.UserInputType==Enum.UserInputType.Touch and i==gtid) then
        gd=false;gtid=nil
    end
end)

-- ── HIDE BUTTON (fixed position top-left safe zone) ───────────────────────────
local HideBtn=Instance.new("TextButton")
HideBtn.Size=UDim2.new(0,48,0,48)
HideBtn.Position=UDim2.new(0,8,0,90)   -- fixed px: left edge, below Roblox top bar
HideBtn.BackgroundColor3=Color3.fromRGB(18,16,38)
HideBtn.Text="🎯"; HideBtn.TextSize=20; HideBtn.Font=Enum.Font.GothamBold
HideBtn.BorderSizePixel=0; HideBtn.ZIndex=100; HideBtn.Parent=ScreenGui
Instance.new("UICorner",HideBtn).CornerRadius=UDim.new(1,0)
local hbstr=Instance.new("UIStroke",HideBtn); hbstr.Color=Color3.fromRGB(90,60,220); hbstr.Thickness=1.5

local hbd,hbdp,hbmov,hbtid=false,Vector2.zero,false,nil
local gui_vis=true

HideBtn.InputBegan:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 then
        hbd=true;hbmov=false;hbtid=nil
        hbdp=Vector2.new(i.Position.X-HideBtn.AbsolutePosition.X,i.Position.Y-HideBtn.AbsolutePosition.Y)
    elseif i.UserInputType==Enum.UserInputType.Touch then
        hbd=true;hbmov=false;hbtid=i
        hbdp=Vector2.new(i.Position.X-HideBtn.AbsolutePosition.X,i.Position.Y-HideBtn.AbsolutePosition.Y)
    end
end)
UserInputService.InputChanged:Connect(function(i)
    if not hbd then return end
    if i.UserInputType==Enum.UserInputType.MouseMovement or (i.UserInputType==Enum.UserInputType.Touch and i==hbtid) then
        if math.abs(i.Position.X-hbdp.X-HideBtn.AbsolutePosition.X)>5 or math.abs(i.Position.Y-hbdp.Y-HideBtn.AbsolutePosition.Y)>5 then hbmov=true end
        local vp=Camera.ViewportSize
        HideBtn.Position=UDim2.new(0,math.clamp(i.Position.X-hbdp.X,0,vp.X-48),0,math.clamp(i.Position.Y-hbdp.Y,0,vp.Y-48))
    end
end)
UserInputService.InputEnded:Connect(function(i)
    if not hbd then return end
    if i.UserInputType==Enum.UserInputType.MouseButton1 or (i.UserInputType==Enum.UserInputType.Touch and i==hbtid) then
        hbd=false
        if not hbmov then
            gui_vis=not gui_vis; MainFrame.Visible=gui_vis
            TweenService:Create(HideBtn,TweenInfo.new(0.15),{BackgroundColor3=gui_vis and Color3.fromRGB(18,16,38) or Color3.fromRGB(55,20,110)}):Play()
        end
        hbmov=false;hbtid=nil
    end
end)

-- ── RENDER LOOP ───────────────────────────────────────────────────────────────
RunService.RenderStepped:Connect(function()
    -- FOV circle: read raw ViewportSize every frame, no inset adjustment needed
    -- Drawing API uses same coordinate space as ViewportSize on Roblox mobile
    local vp = Camera.ViewportSize
    local cx, cy = vp.X/2, vp.Y/2
    fov_circle.Position = Vector2.new(cx, cy)

    -- Aimbot
    local tp = closest_target()
    spoof_pos = (cfg.aim_enabled and tp) and predicted_pos(tp) or nil

    if cfg.locked_target then
        AimTgtLbl.Text = "🔒  "..cfg.locked_target.DisplayName
        AimTgtLbl.TextColor3 = Color3.fromRGB(80,220,100)
    else
        AimTgtLbl.Text = "No Target"
        AimTgtLbl.TextColor3 = Color3.fromRGB(100,100,130)
    end
    fov_circle.Color = tp and Color3.fromRGB(255,80,80) or Color3.fromRGB(255,220,0)

    -- ESP
    for _, p in ipairs(Players:GetPlayers()) do
        if p == lp then continue end
        local t = get_esp(p)
        local char = p.Character
        local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
        local hum  = char and char:FindFirstChildOfClass("Humanoid")

        if not cfg.esp_enabled or not root or not hum then
            hide_esp(t); apply_chams(p,false); continue
        end

        local sp, depth = screen_pos(root)
        if not sp or depth <= 0 then hide_esp(t); apply_chams(p,false); continue end

        local wdist = (root.Position - Camera.CFrame.Position).Magnitude
        if wdist > cfg.esp_max_dist then hide_esp(t); apply_chams(p,false); continue end

        if cfg.esp_visible_check and not is_visible(root) then hide_esp(t); apply_chams(p,false); continue end

        local sc = 1/depth*1800
        local bw,bh = sc*2.2, sc*5.5
        local bx,by = sp.X-bw/2, sp.Y-bh/2

        -- Box
        for _,l in ipairs(t.corners) do l.Visible=false end
        t.box.Visible=false; t.fill.Visible=false
        if cfg.esp_box then
            local sty = cfg.esp_box_style
            if sty=="Full" then
                t.box.Visible=true; t.box.Position=Vector2.new(bx,by)
                t.box.Size=Vector2.new(bw,bh); t.box.Color=cfg.esp_box_color
            elseif sty=="Filled" then
                t.box.Visible=true; t.box.Position=Vector2.new(bx,by)
                t.box.Size=Vector2.new(bw,bh); t.box.Color=cfg.esp_box_color
                t.fill.Visible=true; t.fill.Position=Vector2.new(bx,by)
                t.fill.Size=Vector2.new(bw,bh); t.fill.Color=cfg.esp_fill_color
                t.fill.Transparency=cfg.esp_fill_opacity
            elseif sty=="Corner" then
                draw_corner_box(t,bx,by,bw,bh,cfg.esp_box_color)
            end
        end

        -- Name
        t.name.Visible=cfg.esp_names
        if cfg.esp_names then
            t.name.Text=p.DisplayName; t.name.Color=cfg.esp_name_color
            t.name.Position=Vector2.new(sp.X,by-15)
        end

        -- Health bar
        if cfg.esp_healthbar then
            local ratio=math.clamp(hum.Health/math.max(hum.MaxHealth,1),0,1)
            local barh=bh*ratio
            t.hp_bg.Visible=true; t.hp_bg.Position=Vector2.new(bx-6,by); t.hp_bg.Size=Vector2.new(4,bh)
            t.hp_bar.Visible=true; t.hp_bar.Position=Vector2.new(bx-6,by+bh-barh); t.hp_bar.Size=Vector2.new(4,barh)
            t.hp_bar.Color=Color3.fromRGB(math.floor(255*(1-ratio)),math.floor(255*ratio),50)
        else
            t.hp_bg.Visible=false; t.hp_bar.Visible=false
        end

        -- Distance
        t.dist_lbl.Visible=cfg.esp_distance
        if cfg.esp_distance then
            t.dist_lbl.Text=string.format("%.0fm",wdist)
            t.dist_lbl.Position=Vector2.new(sp.X,by+bh+2)
        end

        -- Tracers
        t.tracer.Visible=cfg.esp_tracers
        if cfg.esp_tracers then
            t.tracer.From=Vector2.new(vp.X/2,vp.Y)
            t.tracer.To=Vector2.new(sp.X,by+bh)
            t.tracer.Color=cfg.esp_tracer_color
        end

        -- Chams
        apply_chams(p, cfg.esp_chams)
    end
end)
