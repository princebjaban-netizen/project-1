-- Natural Disaster Survival — Mobile Cheat Pack
-- Executor: Delta (Android) — uses native Roblox GUI (no Drawing)
-- All modules configurable via GUI panel

local Players      = game:GetService("Players")
local RunService   = game:GetService("RunService")
local UIS          = game:GetService("UserInputService")

local LP = Players.LocalPlayer

-- ============================================================ CONFIG
local Cfg = {
    -- Godmode
    godmode        = false,
    godAnchor      = false,
    godHealthValue = 1e9,
    godRehook      = true,

    -- Bring parts
    bringEnabled   = false,
    bringRadius    = 60,
    bringCount     = 30,
    bringMode      = "spiral",
    bringAnchored  = true,
    bringOffsetY   = 2,

    -- Part magnet
    magnetEnabled  = false,
    magnetRadius   = 60,
    magnetForce    = 80,

    -- Fling
    flingRadius    = 100,
    flingForce     = 200,
    flingUp        = 50,

    -- Orbit
    orbitEnabled   = false,
    orbitRadius    = 8,
    orbitCount     = 20,
    orbitSpeed     = 3,

    -- Part rain
    rainCount      = 20,
    rainHeight     = 40,
    rainSpeed      = 200,
}

-- ============================================================ GODMODE
local godConn, godHooks = nil, {}

local function applyGodmode()
    local c = LP.Character
    local hum = c and c:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    hum.MaxHealth = Cfg.godHealthValue
    hum.Health    = Cfg.godHealthValue
    if godConn then godConn:Disconnect() end
    godConn = hum:GetPropertyChangedSignal("Health"):Connect(function()
        if Cfg.godmode then hum.Health = Cfg.godHealthValue end
    end)
    for _, p in ipairs(c:GetDescendants()) do
        if p:IsA("BasePart") then
            local conn = p.Touched:Connect(function(hit)
                if not Cfg.godmode then return end
                local h = hit.Parent and hit.Parent:FindFirstChildOfClass("Humanoid")
                if h then h.Health = Cfg.godHealthValue end
            end)
            godHooks[#godHooks + 1] = conn
        end
    end
end

local function clearGodmode()
    if godConn then godConn:Disconnect(); godConn = nil end
    for _, c in ipairs(godHooks) do c:Disconnect() end
    godHooks = {}
    local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
    if hum then hum.MaxHealth = 100; hum.Health = 100 end
end

local function applyAnchor()
    local c = LP.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    if hrp then hrp.Anchored = true; hrp.CanCollide = false end
end

local function clearAnchor()
    local c = LP.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    if hrp then hrp.Anchored = false end
end

LP.CharacterAdded:Connect(function()
    task.wait(0.5)
    if not Cfg.godRehook then return end
    if Cfg.godmode then applyGodmode() end
    if Cfg.godAnchor then applyAnchor() end
end)

-- ============================================================ BRING PARTS
local function collectParts(maxCount, radius)
    local c = LP.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    if not hrp then return {} end
    local out = {}
    for _, p in ipairs(workspace:GetDescendants()) do
        if p:IsA("BasePart") and not p:IsDescendantOf(c) then
            if (p.Position - hrp.Position).Magnitude <= radius then
                out[#out + 1] = p
                if #out >= maxCount then break end
            end
        end
    end
    return out
end

local function bringParts()
    local c = LP.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    local parts = collectParts(Cfg.bringCount, Cfg.bringRadius)
    if #parts == 0 then return end
    for i, p in ipairs(parts) do
        if Cfg.bringMode == "spiral" then
            local a = (i / #parts) * math.pi * 2
            local r = 5 + (i / #parts) * 3
            p.CFrame = hrp.CFrame * CFrame.new(
                math.cos(a) * r, Cfg.bringOffsetY + i * 0.1, math.sin(a) * r)
        elseif Cfg.bringMode == "ring" then
            local a = (i / #parts) * math.pi * 2
            p.CFrame = hrp.CFrame * CFrame.new(
                math.cos(a) * 8, Cfg.bringOffsetY, math.sin(a) * 8)
        elseif Cfg.bringMode == "stack" then
            p.CFrame = hrp.CFrame * CFrame.new(
                (i % 3) * 2 - 2, Cfg.bringOffsetY + i * 1.2,
                math.floor(i / 3) * 2 - 2)
        end
        if Cfg.bringAnchored then p.Anchored = true end
    end
end

-- ============================================================ MAGNET
RunService.Heartbeat:Connect(function()
    if not Cfg.magnetEnabled then return end
    local c = LP.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    for _, p in ipairs(workspace:GetDescendants()) do
        if p:IsA("BasePart") and not p:IsDescendantOf(c) then
            local d = (p.Position - hrp.Position).Magnitude
            if d <= Cfg.magnetRadius and d > 0.5 then
                p.Anchored = false
                p.Velocity = (hrp.Position - p.Position).Unit * Cfg.magnetForce
            end
        end
    end
end)

-- ============================================================ FLING
local function flingAll()
    local c = LP.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr == LP then continue end
        local t = plr.Character
        local thrp = t and t:FindFirstChild("HumanoidRootPart")
        if not thrp then continue end
        for _, obj in ipairs(workspace:GetDescendants()) do
            if obj:IsA("BasePart") and not obj:IsDescendantOf(t) then
                if (obj.Position - hrp.Position).Magnitude < Cfg.flingRadius then
                    obj.Anchored = false
                    obj.Velocity = ((thrp.Position - obj.Position).Unit * Cfg.flingForce)
                                 + Vector3.new(0, Cfg.flingUp, 0)
                end
            end
        end
    end
end

-- ============================================================ ORBIT
local orbitParts = {}
local orbitT = 0

local function refreshOrbit()
    orbitParts = {}
    local c = LP.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    for _, p in ipairs(workspace:GetDescendants()) do
        if p:IsA("BasePart") and not p:IsDescendantOf(c) then
            if (p.Position - hrp.Position).Magnitude < Cfg.bringRadius then
                orbitParts[#orbitParts + 1] = p
                if #orbitParts >= Cfg.orbitCount then break end
            end
        end
    end
end

RunService.Heartbeat:Connect(function(dt)
    if not Cfg.orbitEnabled then return end
    if #orbitParts == 0 then refreshOrbit() end
    local c = LP.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    orbitT = orbitT + dt * Cfg.orbitSpeed
    for i, p in ipairs(orbitParts) do
        if p and p.Parent then
            local a = orbitT + (i / #orbitParts) * math.pi * 2
            p.CFrame = CFrame.new(
                hrp.Position + Vector3.new(
                    math.cos(a) * Cfg.orbitRadius,
                    3 + math.sin(orbitT + i) * 2,
                    math.sin(a) * Cfg.orbitRadius))
            p.CanCollide = false
            p.Anchored   = true
        end
    end
end)

-- ============================================================ PART RAIN
local function rainOn(name)
    local target = Players:FindFirstChild(name)
    local c = target and target.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    local src = nil
    for _, p in ipairs(workspace:GetDescendants()) do
        if p:IsA("BasePart") and not p:IsDescendantOf(c) then src = p; break end
    end
    if not src then return end
    for i = 1, Cfg.rainCount do
        local clone = src:Clone()
        clone.Anchored   = false
        clone.CanCollide = true
        clone.Position = hrp.Position + Vector3.new(
            math.random(-10, 10), Cfg.rainHeight + i, math.random(-10, 10))
        clone.Parent   = workspace
        clone.Velocity = Vector3.new(0, -Cfg.rainSpeed, 0)
        task.delay(4, function() if clone and clone.Parent then clone:Destroy() end end)
    end
end

-- ============================================================ GUI
local function new(cls, props, parent)
    local i = Instance.new(cls)
    for k, v in pairs(props) do i[k] = v end
    i.Parent = parent
    return i
end

local parentGui = game:GetService("CoreGui")
local gui = new("ScreenGui", {
    Name = "NDSCheats",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, parentGui)

local panel = new("Frame", {
    Size = UDim2.new(0, 300, 0, 420),
    Position = UDim2.new(0, 20, 0, 60),
    BackgroundColor3 = Color3.fromRGB(20, 20, 25),
    BorderSizePixel = 0,
    Active = true,
}, gui)
new("UICorner", { CornerRadius = UDim.new(0, 8) }, panel)
new("UIStroke", { Color = Color3.fromRGB(80, 80, 120), Thickness = 1 }, panel)

local title = new("TextLabel", {
    Size = UDim2.new(1, 0, 0, 36),
    BackgroundColor3 = Color3.fromRGB(40, 40, 60),
    Text = "  NDS Cheats — Drag Me",
    TextColor3 = Color3.fromRGB(220, 220, 255),
    TextSize = 16,
    Font = Enum.Font.GothamBold,
    TextXAlignment = Enum.TextXAlignment.Left,
    BorderSizePixel = 0,
}, panel)
new("UICorner", { CornerRadius = UDim.new(0, 8) }, title)

-- drag (mobile)
local dragging, dragInput, dragStart, startPos = false, nil, nil, nil
title.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos  = panel.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
            end
        end)
    end
end)
title.InputChanged:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseMovement
    or input.UserInputType == Enum.UserInputType.Touch then
        dragInput = input
    end
end)
UIS.InputChanged:Connect(function(input)
    if input == dragInput and dragging then
        local delta = input.Position - dragStart
        panel.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + delta.X,
            startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)

local scroll = new("ScrollingFrame", {
    Size = UDim2.new(1, -10, 1, -46),
    Position = UDim2.new(0, 5, 0, 42),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 6,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, panel)
new("UIListLayout", {
    Padding = UDim.new(0, 6),
    SortOrder = Enum.SortOrder.LayoutOrder,
}, scroll)

local function section(name)
    local f = new("Frame", {
        Size = UDim2.new(1, 0, 0, 28),
        BackgroundColor3 = Color3.fromRGB(35, 35, 50),
        BorderSizePixel = 0,
    }, scroll)
    new("UICorner", { CornerRadius = UDim.new(0, 4) }, f)
    new("TextLabel", {
        Size = UDim2.new(1, -10, 1, 0),
        Position = UDim2.new(0, 8, 0, 0),
        BackgroundTransparency = 1,
        Text = name,
        TextColor3 = Color3.fromRGB(150, 200, 255),
        TextSize = 13,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, f)
end

local function toggle(label, key, cb)
    local btn = new("TextButton", {
        Size = UDim2.new(1, 0, 0, 32),
        BackgroundColor3 = Color3.fromRGB(45, 45, 60),
        Text = "  " .. label .. ": OFF",
        TextColor3 = Color3.fromRGB(220, 220, 220),
        TextSize = 13,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
        AutoButtonColor = true,
        BorderSizePixel = 0,
    }, scroll)
    new("UICorner", { CornerRadius = UDim.new(0, 4) }, btn)
    btn.MouseButton1Click:Connect(function()
        Cfg[key] = not Cfg[key]
        btn.Text = "  " .. label .. ": " .. (Cfg[key] and "ON" or "OFF")
        btn.BackgroundColor3 = Cfg[key]
            and Color3.fromRGB(60, 120, 60) or Color3.fromRGB(45, 45, 60)
        if cb then cb(Cfg[key]) end
    end)
end

local function button(label, cb)
    local btn = new("TextButton", {
        Size = UDim2.new(1, 0, 0, 32),
        BackgroundColor3 = Color3.fromRGB(70, 70, 100),
        Text = "  " .. label,
        TextColor3 = Color3.fromRGB(230, 230, 255),
        TextSize = 13,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
        BorderSizePixel = 0,
    }, scroll)
    new("UICorner", { CornerRadius = UDim.new(0, 4) }, btn)
    btn.MouseButton1Click:Connect(cb)
end

local function number(label, key, minV, maxV, step, cb)
    local row = new("Frame", {
        Size = UDim2.new(1, 0, 0, 54),
        BackgroundColor3 = Color3.fromRGB(35, 35, 50),
        BorderSizePixel = 0,
    }, scroll)
    new("UICorner", { CornerRadius = UDim.new(0, 4) }, row)
    local lbl = new("TextLabel", {
        Size = UDim2.new(1, -80, 0, 24),
        Position = UDim2.new(0, 8, 0, 2),
        BackgroundTransparency = 1,
        Text = label .. ": " .. tostring(Cfg[key]),
        TextColor3 = Color3.fromRGB(220, 220, 220),
        TextSize = 12,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, row)
    local minus = new("TextButton", {
        Size = UDim2.new(0, 28, 0, 24),
        Position = UDim2.new(1, -64, 0, 2),
        BackgroundColor3 = Color3.fromRGB(70, 70, 100),
        Text = "-",
        TextColor3 = Color3.fromRGB(255, 255, 255),
        TextSize = 16,
        Font = Enum.Font.GothamBold,
        BorderSizePixel = 0,
    }, row)
    new("UICorner", { CornerRadius = UDim.new(0, 4) }, minus)
    local plus = new("TextButton", {
        Size = UDim2.new(0, 28, 0, 24),
        Position = UDim2.new(1, -32, 0, 2),
        BackgroundColor3 = Color3.fromRGB(70, 70, 100),
        Text = "+",
        TextColor3 = Color3.fromRGB(255, 255, 255),
        TextSize = 16,
        Font = Enum.Font.GothamBold,
        BorderSizePixel = 0,
    }, row)
    new("UICorner", { CornerRadius = UDim.new(0, 4) }, plus)
    local bar = new("Frame", {
        Size = UDim2.new(1, -16, 0, 14),
        Position = UDim2.new(0, 8, 0, 32),
        BackgroundColor3 = Color3.fromRGB(60, 60, 80),
        BorderSizePixel = 0,
    }, row)
    new("UICorner", { CornerRadius = UDim.new(0, 3) }, bar)
    local fill = new("Frame", {
        Size = UDim2.new((Cfg[key] - minV) / (maxV - minV), 0, 1, 0),
        BackgroundColor3 = Color3.fromRGB(100, 150, 255),
        BorderSizePixel = 0,
    }, bar)
    new("UICorner", { CornerRadius = UDim.new(0, 3) }, fill)
    local function refresh()
        Cfg[key] = math.clamp(Cfg[key], minV, maxV)
        lbl.Text = label .. ": " .. tostring(Cfg[key])
        fill.Size = UDim2.new((Cfg[key] - minV) / (maxV - minV), 0, 1, 0)
        if cb then cb(Cfg[key]) end
    end
    minus.MouseButton1Click:Connect(function() Cfg[key] = Cfg[key] - step; refresh() end)
    plus.MouseButton1Click:Connect(function() Cfg[key] = Cfg[key] + step; refresh() end)
end

-- ============================================================ BUILD
section("GODMODE")
toggle("Godmode", "godmode", function(v)
    if v then applyGodmode() else clearGodmode() end
end)
toggle("Anchor (frozen)", "godAnchor", function(v)
    if v then applyAnchor() else clearAnchor() end
end)

section("BRING PARTS")
button("Bring Now", bringParts)
toggle("Continuous Bring", "bringEnabled", function(v)
    if v then refreshOrbit() end
end)
number("Radius (studs)", "bringRadius", 20, 200, 10, function(v)
    Cfg.bringRadius = v
    if Cfg.bringEnabled then refreshOrbit() end
end)
number("Count", "bringCount", 10, 100, 5)
button("Cycle Mode", function()
    local order = { "spiral", "ring", "stack" }
    for i, m in ipairs(order) do
        if Cfg.bringMode == m then
            Cfg.bringMode = order[(i % #order) + 1]; break
        end
    end
end)
toggle("Anchor Parts", "bringAnchored")

section("PART MAGNET")
toggle("Magnet", "magnetEnabled")
number("Radius", "magnetRadius", 20, 200, 10)
number("Force", "magnetForce", 20, 300, 10)

section("FLING")
button("Fling Parts At Players", flingAll)
number("Radius", "flingRadius", 20, 300, 10)
number("Force", "flingForce", 50, 500, 25)
number("Up Force", "flingUp", 0, 200, 10)

section("ORBIT")
toggle("Orbit Parts", "orbitEnabled", function(v)
    if v then refreshOrbit() end
end)
number("Radius", "orbitRadius", 4, 30, 1)
number("Count", "orbitCount", 5, 50, 5, function() refreshOrbit() end)
number("Speed", "orbitSpeed", 1, 10, 1)

section("PART RAIN")
number("Count", "rainCount", 5, 100, 5)
number("Height", "rainHeight", 10, 100, 5)
number("Speed", "rainSpeed", 50, 500, 25)
button("Rain on typed name", function()
    local box = new("TextBox", {
        Size = UDim2.new(0, 200, 0, 32),
        Position = UDim2.new(0.5, -100, 0.5, -16),
        BackgroundColor3 = Color3.fromRGB(30, 30, 40),
        Text = "",
        PlaceholderText = "player name",
        TextColor3 = Color3.fromRGB(255, 255, 255),
        TextSize = 14,
        Font = Enum.Font.Gotham,
        ClearTextOnFocus = false,
    }, panel)
    new("UICorner", { CornerRadius = UDim.new(0, 4) }, box)
    box.FocusLost:Connect(function()
        if box.Text ~= "" then rainOn(box.Text) end
        box:Destroy()
    end)
end)

section("QUICK TOGGLES")
button("All Trolls OFF", function()
    Cfg.magnetEnabled = false
    Cfg.orbitEnabled  = false
    Cfg.bringEnabled  = false
end)
button("All Trolls ON", function()
    Cfg.magnetEnabled = true
    Cfg.orbitEnabled  = true
end)

-- continuous bring loop
RunService.Heartbeat:Connect(function()
    if Cfg.bringEnabled then
        if not Cfg._lastBring or tick() - Cfg._lastBring > 2 then
            Cfg._lastBring = tick()
            bringParts()
        end
    end
end)

print("[NDS Cheats] loaded — Delta/Android ready")