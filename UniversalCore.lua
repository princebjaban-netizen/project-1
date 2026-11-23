--[[
    Universal Core  (Luau, executor script)
    Features : Aimbot + FOV circle, ESP, Fly, Speed, Jump / Infinite jump
    GUI      : draggable window, tabs, toggles, sliders, scales to phone screens
    Mobile   : on-screen AIM hold button, fly up/down buttons, floating menu button
    Desktop  : RightShift = show/hide menu, hold Right Mouse = aim,
               Space / E = fly up, LeftCtrl / Q = fly down

    Only public Roblox APIs are used. No game-specific offsets.
    Re-executing the script unloads the previous copy first.
]]

---------------------------------------------------------------------
-- Single instance guard
---------------------------------------------------------------------
local env = (type(getgenv) == "function" and getgenv()) or _G
if env.__UniversalCore and type(env.__UniversalCore.Unload) == "function" then
    pcall(env.__UniversalCore.Unload)
end

---------------------------------------------------------------------
-- Services
---------------------------------------------------------------------
local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService     = game:GetService("TweenService")
local Workspace        = game:GetService("Workspace")
local CoreGui          = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait()
    LocalPlayer = Players.LocalPlayer
end
while not Workspace.CurrentCamera do
    task.wait()
end

local IS_TOUCH = UserInputService.TouchEnabled

---------------------------------------------------------------------
-- Config (all runtime state lives here)
---------------------------------------------------------------------
local Config = {
    Aimbot = {
        Enabled    = false,
        HoldMode   = true,      -- true: aim only while RMB / AIM button is held
        TeamCheck  = true,
        WallCheck  = true,
        ShowFOV    = true,
        FOV        = 150,       -- radius in pixels
        Smoothness = 0.25,      -- 1 = instant snap, lower = slower
        TargetPart = "Head",
    },
    ESP = {
        Enabled    = false,
        Highlights = true,
        Names      = true,
        Health     = true,
        Distance   = true,
        TeamCheck  = false,
        MaxDistance = 2000,
    },
    Fly   = { Enabled = false, Speed = 60 },
    Speed = { Enabled = false, Value = 50 },
    Jump  = { Enabled = false, Power = 100, Infinite = false },
}

local TARGET_PARTS = { "Head", "UpperTorso", "HumanoidRootPart" }

local Theme = {
    Bg     = Color3.fromRGB(20, 20, 28),
    Panel  = Color3.fromRGB(32, 32, 44),
    Accent = Color3.fromRGB(110, 90, 255),
    Text   = Color3.fromRGB(235, 235, 245),
    Sub    = Color3.fromRGB(150, 150, 172),
    Off    = Color3.fromRGB(62, 62, 80),
    Enemy  = Color3.fromRGB(255, 70, 70),
}

---------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------
local connections = {}
local function connect(signal, fn)
    local c = signal:Connect(fn)
    connections[#connections + 1] = c
    return c
end

local function randomName()
    local t = {}
    for i = 1, 12 do
        t[i] = string.char(math.random(97, 122))
    end
    return table.concat(t)
end

local function create(class, props, parent)
    local inst = Instance.new(class)
    for k, v in pairs(props) do
        inst[k] = v
    end
    if parent then
        inst.Parent = parent
    end
    return inst
end

local function corner(inst, radius)
    return create("UICorner", { CornerRadius = UDim.new(0, radius) }, inst)
end

local function getGuiParent()
    if type(gethui) == "function" then
        local ok, ui = pcall(gethui)
        if ok and typeof(ui) == "Instance" then
            return ui
        end
    end
    local ok = pcall(function()
        local probe = Instance.new("Folder")
        probe.Parent = CoreGui
        probe:Destroy()
    end)
    if ok then
        return CoreGui
    end
    return LocalPlayer:WaitForChild("PlayerGui")
end

local function getLocalParts()
    local char = LocalPlayer.Character
    if not char then
        return nil
    end
    local hum  = char:FindFirstChildOfClass("Humanoid")
    local root = char:FindFirstChild("HumanoidRootPart")
    if hum and root and hum.Health > 0 then
        return char, hum, root
    end
    return nil
end

local function isTeammate(player)
    return player.Team ~= nil and player.Team == LocalPlayer.Team
end

---------------------------------------------------------------------
-- Root GUI containers
---------------------------------------------------------------------
local guiParent = getGuiParent()

local gui = create("ScreenGui", {
    Name           = randomName(),
    ResetOnSpawn   = false,
    IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder   = 999,
})
if type(syn) == "table" and type(syn.protect_gui) == "function" then
    pcall(syn.protect_gui, gui)
end
gui.Parent = guiParent

local espFolder = create("Folder", { Name = randomName() }, guiParent)

---------------------------------------------------------------------
-- FOV circle
---------------------------------------------------------------------
local fovCircle = create("Frame", {
    Name                   = "FOV",
    AnchorPoint            = Vector2.new(0.5, 0.5),
    BackgroundTransparency = 1,
    BorderSizePixel        = 0,
    Size                   = UDim2.fromOffset(300, 300),
    Visible                = false,
}, gui)
corner(fovCircle, 9999)
create("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 1.5, Transparency = 0.15 }, fovCircle)

---------------------------------------------------------------------
-- Main window
---------------------------------------------------------------------
local WIN_W, WIN_H = 360, 310

local window = create("Frame", {
    Name             = "Window",
    Size             = UDim2.fromOffset(WIN_W, WIN_H),
    Position         = UDim2.fromOffset(40, 40),
    BackgroundColor3 = Theme.Bg,
    BorderSizePixel  = 0,
    Active           = true,
}, gui)
corner(window, 12)
create("UIStroke", { Color = Theme.Accent, Thickness = 1.5, Transparency = 0.4 }, window)
local uiScale = create("UIScale", { Scale = 1 }, window)

local titleBar = create("Frame", {
    Size             = UDim2.new(1, 0, 0, 34),
    BackgroundColor3 = Theme.Panel,
    BorderSizePixel  = 0,
}, window)
corner(titleBar, 12)
create("TextLabel", {
    BackgroundTransparency = 1,
    Position               = UDim2.fromOffset(14, 0),
    Size                   = UDim2.new(1, -60, 1, 0),
    Text                   = "UNIVERSAL CORE",
    TextColor3             = Theme.Text,
    Font                   = Enum.Font.GothamBold,
    TextSize               = 15,
    TextXAlignment         = Enum.TextXAlignment.Left,
}, titleBar)
local hideButton = create("TextButton", {
    AnchorPoint      = Vector2.new(1, 0.5),
    Position         = UDim2.new(1, -8, 0.5, 0),
    Size             = UDim2.fromOffset(30, 24),
    BackgroundColor3 = Theme.Off,
    BorderSizePixel  = 0,
    Text             = "-",
    TextColor3       = Theme.Text,
    Font             = Enum.Font.GothamBold,
    TextSize         = 18,
    AutoButtonColor  = true,
}, titleBar)
corner(hideButton, 6)

local tabBar = create("Frame", {
    Position               = UDim2.fromOffset(8, 38),
    Size                   = UDim2.new(1, -16, 0, 30),
    BackgroundTransparency = 1,
}, window)

local pageHolder = create("Frame", {
    Position               = UDim2.fromOffset(8, 72),
    Size                   = UDim2.new(1, -16, 1, -80),
    BackgroundTransparency = 1,
    ClipsDescendants       = true,
}, window)

-- Window dragging (mouse + touch)
local windowDrag = nil
local dragStart, dragStartPos
connect(titleBar.InputBegan, function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        windowDrag   = input
        dragStart    = input.Position
        dragStartPos = window.Position
    end
end)

-- Slider drag state is shared with the global input handlers below
local sliderDrag = nil -- { input = InputObject, update = function(x), page = ScrollingFrame }

connect(UserInputService.InputChanged, function(input)
    if windowDrag and (input == windowDrag or input.UserInputType == Enum.UserInputType.MouseMovement) then
        local d   = input.Position - dragStart
        local cam = Workspace.CurrentCamera
        local nx  = dragStartPos.X.Offset + d.X
        local ny  = dragStartPos.Y.Offset + d.Y
        if cam then
            local vp = cam.ViewportSize
            nx = math.clamp(nx, -WIN_W * uiScale.Scale + 60, vp.X - 60)
            ny = math.clamp(ny, 0, vp.Y - 40)
        end
        window.Position = UDim2.fromOffset(nx, ny)
    end
    if sliderDrag and (input == sliderDrag.input or input.UserInputType == Enum.UserInputType.MouseMovement) then
        sliderDrag.update(input.Position.X)
    end
end)

connect(UserInputService.InputEnded, function(input)
    if windowDrag and input.UserInputType == windowDrag.UserInputType then
        windowDrag = nil
    end
    if sliderDrag and input.UserInputType == sliderDrag.input.UserInputType then
        sliderDrag.page.ScrollingEnabled = true
        sliderDrag = nil
    end
end)

---------------------------------------------------------------------
-- Pages and components
---------------------------------------------------------------------
local pages, tabButtons, orders = {}, {}, {}

local function newPage()
    local page = create("ScrollingFrame", {
        Size                   = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel        = 0,
        ScrollBarThickness     = 4,
        ScrollBarImageColor3   = Theme.Accent,
        AutomaticCanvasSize    = Enum.AutomaticSize.Y,
        CanvasSize             = UDim2.new(),
        Visible                = false,
    }, pageHolder)
    create("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, page)
    create("UIPadding", { PaddingRight = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }, page)
    orders[page] = 0
    return page
end

local function newRow(page, height)
    orders[page] = orders[page] + 1
    local row = create("Frame", {
        Size             = UDim2.new(1, 0, 0, height),
        BackgroundColor3 = Theme.Panel,
        BorderSizePixel  = 0,
        LayoutOrder      = orders[page],
    }, page)
    corner(row, 8)
    return row
end

local function addToggle(page, label, tbl, key, onChange)
    local row = newRow(page, 36)
    create("TextLabel", {
        BackgroundTransparency = 1,
        Position               = UDim2.fromOffset(12, 0),
        Size                   = UDim2.new(1, -70, 1, 0),
        Text                   = label,
        TextColor3             = Theme.Text,
        Font                   = Enum.Font.GothamMedium,
        TextSize               = 14,
        TextXAlignment         = Enum.TextXAlignment.Left,
    }, row)
    local sw = create("TextButton", {
        AnchorPoint      = Vector2.new(1, 0.5),
        Position         = UDim2.new(1, -10, 0.5, 0),
        Size             = UDim2.fromOffset(44, 22),
        BackgroundColor3 = Theme.Off,
        BorderSizePixel  = 0,
        Text             = "",
        AutoButtonColor  = false,
    }, row)
    corner(sw, 11)
    local knob = create("Frame", {
        Size             = UDim2.fromOffset(18, 18),
        Position         = UDim2.fromOffset(2, 2),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel  = 0,
    }, sw)
    corner(knob, 9)

    local function render(animate)
        local on = tbl[key]
        local goalPos = on and UDim2.fromOffset(24, 2) or UDim2.fromOffset(2, 2)
        local goalCol = on and Theme.Accent or Theme.Off
        if animate then
            TweenService:Create(knob, TweenInfo.new(0.12), { Position = goalPos }):Play()
            TweenService:Create(sw, TweenInfo.new(0.12), { BackgroundColor3 = goalCol }):Play()
        else
            knob.Position = goalPos
            sw.BackgroundColor3 = goalCol
        end
    end
    render(false)

    sw.Activated:Connect(function()
        tbl[key] = not tbl[key]
        render(true)
        if onChange then
            onChange(tbl[key])
        end
    end)
end

local function addSlider(page, label, tbl, key, minV, maxV, step, onChange)
    local row = newRow(page, 54)
    local lbl = create("TextLabel", {
        BackgroundTransparency = 1,
        Position               = UDim2.fromOffset(12, 4),
        Size                   = UDim2.new(1, -24, 0, 18),
        Text                   = "",
        TextColor3             = Theme.Text,
        Font                   = Enum.Font.GothamMedium,
        TextSize               = 14,
        TextXAlignment         = Enum.TextXAlignment.Left,
    }, row)
    local track = create("Frame", {
        Position         = UDim2.new(0, 12, 0, 36),
        Size             = UDim2.new(1, -24, 0, 6),
        BackgroundColor3 = Theme.Off,
        BorderSizePixel  = 0,
    }, row)
    corner(track, 3)
    local fill = create("Frame", {
        Size             = UDim2.fromScale(0, 1),
        BackgroundColor3 = Theme.Accent,
        BorderSizePixel  = 0,
    }, track)
    corner(fill, 3)
    local knob = create("Frame", {
        AnchorPoint      = Vector2.new(0.5, 0.5),
        Size             = UDim2.fromOffset(16, 16),
        Position         = UDim2.fromScale(0, 0.5),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel  = 0,
    }, track)
    corner(knob, 8)

    local fmt = step < 1 and "%.2f" or "%d"
    local function render()
        local a = (tbl[key] - minV) / (maxV - minV)
        a = math.clamp(a, 0, 1)
        fill.Size = UDim2.fromScale(a, 1)
        knob.Position = UDim2.fromScale(a, 0.5)
        lbl.Text = label .. ": " .. string.format(fmt, tbl[key])
    end
    render()

    local function setFromX(x)
        local w = track.AbsoluteSize.X
        if w <= 0 then
            return
        end
        local a = math.clamp((x - track.AbsolutePosition.X) / w, 0, 1)
        local v = minV + a * (maxV - minV)
        v = math.floor(v / step + 0.5) * step
        v = math.clamp(v, minV, maxV)
        tbl[key] = v
        render()
        if onChange then
            onChange(v)
        end
    end

    -- Hit area is larger than the visible track so thumbs can grab it
    local hit = create("TextButton", {
        BackgroundTransparency = 1,
        Position               = UDim2.fromOffset(0, 22),
        Size                   = UDim2.new(1, 0, 0, 30),
        Text                   = "",
        AutoButtonColor        = false,
    }, row)
    hit.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            sliderDrag = { input = input, update = setFromX, page = page }
            page.ScrollingEnabled = false
            setFromX(input.Position.X)
        end
    end)
end

local function addButton(page, label, callback)
    orders[page] = orders[page] + 1
    local btn = create("TextButton", {
        Size             = UDim2.new(1, 0, 0, 36),
        BackgroundColor3 = Theme.Panel,
        BorderSizePixel  = 0,
        Text             = label,
        TextColor3       = Theme.Text,
        Font             = Enum.Font.GothamMedium,
        TextSize         = 14,
        LayoutOrder      = orders[page],
        AutoButtonColor  = true,
    }, page)
    corner(btn, 8)
    btn.Activated:Connect(function()
        callback(btn)
    end)
    return btn
end

local function addLabel(page, text, height)
    local row = newRow(page, height)
    create("TextLabel", {
        BackgroundTransparency = 1,
        Position               = UDim2.fromOffset(12, 4),
        Size                   = UDim2.new(1, -24, 1, -8),
        Text                   = text,
        TextColor3             = Theme.Sub,
        Font                   = Enum.Font.Gotham,
        TextSize               = 13,
        TextWrapped            = true,
        TextXAlignment         = Enum.TextXAlignment.Left,
        TextYAlignment         = Enum.TextYAlignment.Top,
    }, row)
end

local tabNames = { "Aim", "Visuals", "Move", "Misc" }
local function selectTab(index)
    for i, page in ipairs(pages) do
        page.Visible = (i == index)
        tabButtons[i].BackgroundColor3 = (i == index) and Theme.Accent or Theme.Panel
    end
end
for i, name in ipairs(tabNames) do
    pages[i] = newPage()
    local b = create("TextButton", {
        Position         = UDim2.new((i - 1) * 0.25, 2, 0, 0),
        Size             = UDim2.new(0.25, -4, 1, 0),
        BackgroundColor3 = Theme.Panel,
        BorderSizePixel  = 0,
        Text             = name,
        TextColor3       = Theme.Text,
        Font             = Enum.Font.GothamBold,
        TextSize         = 13,
        AutoButtonColor  = false,
    }, tabBar)
    corner(b, 8)
    tabButtons[i] = b
    b.Activated:Connect(function()
        selectTab(i)
    end)
end
selectTab(1)

---------------------------------------------------------------------
-- Tab: Aim
---------------------------------------------------------------------
local aimPage = pages[1]
addToggle(aimPage, "Aimbot", Config.Aimbot, "Enabled")
addToggle(aimPage, "Hold to aim (RMB / AIM button)", Config.Aimbot, "HoldMode")
addToggle(aimPage, "Team check", Config.Aimbot, "TeamCheck")
addToggle(aimPage, "Wall check", Config.Aimbot, "WallCheck")
addToggle(aimPage, "Show FOV circle", Config.Aimbot, "ShowFOV")
addSlider(aimPage, "FOV radius", Config.Aimbot, "FOV", 30, 500, 5)
addSlider(aimPage, "Smoothing (1 = instant)", Config.Aimbot, "Smoothness", 0.05, 1, 0.01)
addButton(aimPage, "Target part: " .. Config.Aimbot.TargetPart, function(btn)
    local idx = table.find(TARGET_PARTS, Config.Aimbot.TargetPart) or 0
    idx = (idx % #TARGET_PARTS) + 1
    Config.Aimbot.TargetPart = TARGET_PARTS[idx]
    btn.Text = "Target part: " .. Config.Aimbot.TargetPart
end)

---------------------------------------------------------------------
-- Tab: Visuals
---------------------------------------------------------------------
local visPage = pages[2]
addToggle(visPage, "ESP", Config.ESP, "Enabled")
addToggle(visPage, "Highlight (chams)", Config.ESP, "Highlights")
addToggle(visPage, "Names", Config.ESP, "Names")
addToggle(visPage, "Health", Config.ESP, "Health")
addToggle(visPage, "Distance", Config.ESP, "Distance")
addToggle(visPage, "Team check (hide teammates)", Config.ESP, "TeamCheck")
addSlider(visPage, "Max distance", Config.ESP, "MaxDistance", 100, 5000, 50)

---------------------------------------------------------------------
-- Tab: Move
---------------------------------------------------------------------
local movePage = pages[3]
addToggle(movePage, "Fly", Config.Fly, "Enabled")
addSlider(movePage, "Fly speed", Config.Fly, "Speed", 10, 300, 5)
addToggle(movePage, "Speed", Config.Speed, "Enabled")
addSlider(movePage, "Walk speed", Config.Speed, "Value", 16, 200, 2)
addToggle(movePage, "Jump power", Config.Jump, "Enabled")
addSlider(movePage, "Jump value", Config.Jump, "Power", 50, 300, 5)
addToggle(movePage, "Infinite jump", Config.Jump, "Infinite")

---------------------------------------------------------------------
-- Tab: Misc (Unload is wired after Unload() is defined)
---------------------------------------------------------------------
local miscPage = pages[4]
addLabel(miscPage,
    "RightShift: show / hide menu\nHold Right Mouse: aim\nSpace or E: fly up | LeftCtrl or Q: fly down\n"
    .. "Mobile: use the AIM button and the up / down buttons on the right side.", 92)

---------------------------------------------------------------------
-- Floating buttons (mobile + general)
---------------------------------------------------------------------
local openButton = create("TextButton", {
    AnchorPoint      = Vector2.new(0, 0.5),
    Position         = UDim2.new(0, 10, 0.45, 0),
    Size             = UDim2.fromOffset(46, 46),
    BackgroundColor3 = Theme.Accent,
    BorderSizePixel  = 0,
    Text             = "UC",
    TextColor3       = Color3.new(1, 1, 1),
    Font             = Enum.Font.GothamBold,
    TextSize         = 16,
}, gui)
corner(openButton, 23)

local function setMenuVisible(v)
    window.Visible = v
end
openButton.Activated:Connect(function()
    setMenuVisible(not window.Visible)
end)
hideButton.Activated:Connect(function()
    setMenuVisible(false)
end)

local aimHeldButton, aimHeldMouse = false, false
local flyUpButton, flyDownButton  = false, false
local flyUpKey, flyDownKey        = false, false

local function makeHoldButton(text, position, onChange)
    local btn = create("TextButton", {
        AnchorPoint      = Vector2.new(1, 0.5),
        Position         = position,
        Size             = UDim2.fromOffset(64, 64),
        BackgroundColor3 = Theme.Panel,
        BackgroundTransparency = 0.15,
        BorderSizePixel  = 0,
        Text             = text,
        TextColor3       = Theme.Text,
        Font             = Enum.Font.GothamBold,
        TextSize         = 16,
        AutoButtonColor  = false,
        Visible          = false,
    }, gui)
    corner(btn, 32)
    create("UIStroke", { Color = Theme.Accent, Thickness = 2 }, btn)
    local active
    btn.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.Touch
            or input.UserInputType == Enum.UserInputType.MouseButton1 then
            active = input
            btn.BackgroundColor3 = Theme.Accent
            onChange(true)
        end
    end)
    connect(UserInputService.InputEnded, function(input)
        if active and (input == active or input.UserInputType == active.UserInputType) then
            active = nil
            btn.BackgroundColor3 = Theme.Panel
            onChange(false)
        end
    end)
    return btn
end

local aimBtn  = makeHoldButton("AIM", UDim2.new(1, -24, 0.5, -76), function(v) aimHeldButton = v end)
local upBtn   = makeHoldButton("UP", UDim2.new(1, -24, 0.5, 0), function(v) flyUpButton = v end)
local downBtn = makeHoldButton("DOWN", UDim2.new(1, -24, 0.5, 76), function(v) flyDownButton = v end)

---------------------------------------------------------------------
-- Keyboard / mouse input
---------------------------------------------------------------------
connect(UserInputService.InputBegan, function(input, processed)
    if UserInputService:GetFocusedTextBox() then
        return
    end
    local kc = input.KeyCode
    if kc == Enum.KeyCode.RightShift then
        setMenuVisible(not window.Visible)
    elseif kc == Enum.KeyCode.Space or kc == Enum.KeyCode.E then
        flyUpKey = true
    elseif kc == Enum.KeyCode.LeftControl or kc == Enum.KeyCode.Q then
        flyDownKey = true
    elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
        aimHeldMouse = true
    end
end)
connect(UserInputService.InputEnded, function(input)
    local kc = input.KeyCode
    if kc == Enum.KeyCode.Space or kc == Enum.KeyCode.E then
        flyUpKey = false
    elseif kc == Enum.KeyCode.LeftControl or kc == Enum.KeyCode.Q then
        flyDownKey = false
    elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
        aimHeldMouse = false
    end
end)

---------------------------------------------------------------------
-- Aimbot
---------------------------------------------------------------------
local rayParams = RaycastParams.new()
rayParams.FilterType  = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function isVisible(cam, part, targetChar)
    local filter = { targetChar }
    if LocalPlayer.Character then
        filter[#filter + 1] = LocalPlayer.Character
    end
    rayParams.FilterDescendantsInstances = filter
    local origin = cam.CFrame.Position
    return Workspace:Raycast(origin, part.Position - origin, rayParams) == nil
end

local function getAimPart(char)
    local name = Config.Aimbot.TargetPart
    local part = char:FindFirstChild(name)
    if not part and name == "UpperTorso" then
        part = char:FindFirstChild("Torso") -- R6 rigs
    end
    if not part then
        part = char:FindFirstChild("HumanoidRootPart")
    end
    if part and part:IsA("BasePart") then
        return part
    end
    return nil
end

local function getAimCenter(cam)
    if UserInputService.MouseEnabled and UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
        return UserInputService:GetMouseLocation()
    end
    local vp = cam.ViewportSize
    return Vector2.new(vp.X / 2, vp.Y / 2)
end

local function findTarget(cam, center)
    local bestPart, bestDist = nil, Config.Aimbot.FOV
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and not (Config.Aimbot.TeamCheck and isTeammate(player)) then
            local char = player.Character
            local hum  = char and char:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 then
                local part = getAimPart(char)
                if part then
                    local v, onScreen = cam:WorldToViewportPoint(part.Position)
                    if onScreen then
                        local d = (Vector2.new(v.X, v.Y) - center).Magnitude
                        if d < bestDist and (not Config.Aimbot.WallCheck or isVisible(cam, part, char)) then
                            bestPart, bestDist = part, d
                        end
                    end
                end
            end
        end
    end
    return bestPart
end

local firstScaleDone = false
local function refreshWindowScale(cam)
    local vp = cam.ViewportSize
    local maxScale = IS_TOUCH and 1.15 or 1
    local s = math.clamp(math.min(vp.X * 0.92 / WIN_W, vp.Y * 0.92 / WIN_H), 0.55, maxScale)
    if math.abs(uiScale.Scale - s) > 0.001 then
        uiScale.Scale = s
    end
    if not firstScaleDone then
        firstScaleDone = true
        window.Position = UDim2.fromOffset(
            math.max(0, (vp.X - WIN_W * s) / 2),
            math.max(0, (vp.Y - WIN_H * s) / 2)
        )
    end
end

local AIM_BIND = "UniversalCoreAim"
RunService:BindToRenderStep(AIM_BIND, Enum.RenderPriority.Camera.Value + 1, function(dt)
    local cam = Workspace.CurrentCamera
    if not cam then
        return
    end
    refreshWindowScale(cam)

    -- on-screen buttons
    aimBtn.Visible  = IS_TOUCH and Config.Aimbot.Enabled and Config.Aimbot.HoldMode
    upBtn.Visible   = IS_TOUCH and Config.Fly.Enabled
    downBtn.Visible = IS_TOUCH and Config.Fly.Enabled

    -- FOV circle
    local center = getAimCenter(cam)
    local showFov = Config.Aimbot.Enabled and Config.Aimbot.ShowFOV
    fovCircle.Visible = showFov
    if showFov then
        local d = Config.Aimbot.FOV * 2
        fovCircle.Size = UDim2.fromOffset(d, d)
        fovCircle.Position = UDim2.fromOffset(center.X, center.Y)
    end

    -- aim
    if not Config.Aimbot.Enabled then
        return
    end
    if Config.Aimbot.HoldMode and not (aimHeldButton or aimHeldMouse) then
        return
    end
    if not getLocalParts() then
        return
    end

    local part = findTarget(cam, center)
    if not part then
        return
    end
    local goal = CFrame.lookAt(cam.CFrame.Position, part.Position)
    local s = Config.Aimbot.Smoothness
    local alpha = 1
    if s < 1 then
        alpha = math.clamp(1 - (1 - s) ^ (dt * 60), 0, 1)
    end
    cam.CFrame = cam.CFrame:Lerp(goal, alpha)
end)

---------------------------------------------------------------------
-- ESP
---------------------------------------------------------------------
local espObjects = {}

local function destroyESP(player)
    local o = espObjects[player]
    if o then
        o.Highlight:Destroy()
        o.Billboard:Destroy()
        espObjects[player] = nil
    end
end

local function buildESP(character, head)
    local hl = create("Highlight", {
        Adornee             = character,
        FillTransparency    = 0.6,
        OutlineTransparency = 0,
        DepthMode           = Enum.HighlightDepthMode.AlwaysOnTop,
    }, espFolder)
    local bb = create("BillboardGui", {
        Adornee        = head,
        AlwaysOnTop    = true,
        Size           = UDim2.fromOffset(200, 40),
        StudsOffset    = Vector3.new(0, 2.4, 0),
        LightInfluence = 0,
        ResetOnSpawn   = false,
    }, espFolder)
    local nameLabel = create("TextLabel", {
        BackgroundTransparency = 1,
        Size                   = UDim2.new(1, 0, 0.5, 0),
        Font                   = Enum.Font.GothamBold,
        TextSize               = 14,
        TextStrokeTransparency = 0.4,
        Text                   = "",
    }, bb)
    local infoLabel = create("TextLabel", {
        BackgroundTransparency = 1,
        Position               = UDim2.fromScale(0, 0.5),
        Size                   = UDim2.new(1, 0, 0.5, 0),
        Font                   = Enum.Font.GothamMedium,
        TextSize               = 12,
        TextStrokeTransparency = 0.4,
        Text                   = "",
    }, bb)
    return {
        Character = character, Head = head,
        Highlight = hl, Billboard = bb, Name = nameLabel, Info = infoLabel,
    }
end

local function updateESP()
    local cam = Workspace.CurrentCamera
    local seen = {}
    if Config.ESP.Enabled and cam then
        local camPos = cam.CFrame.Position
        for _, player in ipairs(Players:GetPlayers()) do
            if player ~= LocalPlayer and not (Config.ESP.TeamCheck and isTeammate(player)) then
                local char = player.Character
                local hum  = char and char:FindFirstChildOfClass("Humanoid")
                local root = char and char:FindFirstChild("HumanoidRootPart")
                local head = char and (char:FindFirstChild("Head") or root)
                if hum and root and head and hum.Health > 0 then
                    local dist = (root.Position - camPos).Magnitude
                    if dist <= Config.ESP.MaxDistance then
                        seen[player] = true
                        local o = espObjects[player]
                        if not o or o.Character ~= char or o.Head ~= head then
                            destroyESP(player)
                            o = buildESP(char, head)
                            espObjects[player] = o
                        end

                        local color = (player.Team and player.TeamColor.Color) or Theme.Enemy
                        o.Highlight.Enabled      = Config.ESP.Highlights
                        o.Highlight.FillColor    = color
                        o.Highlight.OutlineColor = color

                        o.Name.Visible    = Config.ESP.Names
                        o.Name.TextColor3 = color
                        o.Name.Text       = player.DisplayName

                        local parts = {}
                        if Config.ESP.Health then
                            parts[#parts + 1] = string.format("HP %d", math.floor(hum.Health + 0.5))
                        end
                        if Config.ESP.Distance then
                            parts[#parts + 1] = string.format("%d studs", math.floor(dist + 0.5))
                        end
                        o.Info.Visible    = #parts > 0
                        o.Info.TextColor3 = Theme.Text
                        o.Info.Text       = table.concat(parts, "  |  ")
                    end
                end
            end
        end
    end
    for player in pairs(espObjects) do
        if not seen[player] then
            destroyESP(player)
        end
    end
end

connect(Players.PlayerRemoving, destroyESP)

---------------------------------------------------------------------
-- Movement: fly / speed / jump
---------------------------------------------------------------------
local origSpeed = setmetatable({}, { __mode = "k" })
local origJump  = setmetatable({}, { __mode = "k" })

local function applySpeed(hum)
    if Config.Speed.Enabled then
        if origSpeed[hum] == nil then
            origSpeed[hum] = hum.WalkSpeed
        end
        hum.WalkSpeed = Config.Speed.Value
    elseif origSpeed[hum] ~= nil then
        hum.WalkSpeed = origSpeed[hum]
        origSpeed[hum] = nil
    end
end

local function applyJump(hum)
    if Config.Jump.Enabled then
        if origJump[hum] == nil then
            origJump[hum] = {
                UseJumpPower = hum.UseJumpPower,
                Value = hum.UseJumpPower and hum.JumpPower or hum.JumpHeight,
            }
        end
        if hum.UseJumpPower then
            hum.JumpPower = Config.Jump.Power
        else
            -- approximate mapping: JumpPower 50 is about JumpHeight 7.2 studs
            hum.JumpHeight = 7.2 * (Config.Jump.Power / 50) ^ 2
        end
    elseif origJump[hum] ~= nil then
        local o = origJump[hum]
        if o.UseJumpPower then
            hum.JumpPower = o.Value
        else
            hum.JumpHeight = o.Value
        end
        origJump[hum] = nil
    end
end

local flyVelocity, flyRoot
local function stopFly()
    if flyVelocity then
        flyVelocity:Destroy()
        flyVelocity = nil
    end
    flyRoot = nil
end

local function updateFly(hum, root)
    if not Config.Fly.Enabled or not root then
        stopFly()
        return
    end
    if flyRoot ~= root or not flyVelocity or flyVelocity.Parent ~= root then
        stopFly()
        flyVelocity = create("BodyVelocity", {
            MaxForce = Vector3.new(1e9, 1e9, 1e9),
            Velocity = Vector3.zero,
        }, root)
        flyRoot = root
    end

    local speed = Config.Fly.Speed
    local cam = Workspace.CurrentCamera
    -- MoveDirection is camera-relative and fed by WASD, joystick and gamepad alike
    local move = hum.MoveDirection
    local vel = move * speed

    if cam and move.Magnitude > 0.01 then
        local look = cam.CFrame.LookVector
        local flat = Vector3.new(look.X, 0, look.Z)
        if flat.Magnitude > 0.05 then
            local forward = move:Dot(flat.Unit)
            local tilt = math.clamp(look.Y / flat.Magnitude, -2, 2)
            vel = vel + Vector3.new(0, forward * tilt * speed, 0)
        end
    end

    local vertical = ((flyUpKey or flyUpButton) and 1 or 0) - ((flyDownKey or flyDownButton) and 1 or 0)
    vel = vel + Vector3.new(0, vertical * speed, 0)

    if vel.Magnitude > speed then
        vel = vel.Unit * speed
    end
    flyVelocity.Velocity = vel
end

connect(UserInputService.JumpRequest, function()
    if Config.Jump.Infinite then
        local _, hum = getLocalParts()
        if hum then
            hum:ChangeState(Enum.HumanoidStateType.Jumping)
        end
    end
end)

connect(RunService.Heartbeat, function()
    local _, hum, root = getLocalParts()
    if hum then
        applySpeed(hum)
        applyJump(hum)
    end
    updateFly(hum, root)
    updateESP()
end)

---------------------------------------------------------------------
-- Unload
---------------------------------------------------------------------
local unloaded = false
local function Unload()
    if unloaded then
        return
    end
    unloaded = true

    pcall(function() RunService:UnbindFromRenderStep(AIM_BIND) end)
    for _, c in ipairs(connections) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(connections)

    stopFly()
    for hum, v in pairs(origSpeed) do
        pcall(function() hum.WalkSpeed = v end)
    end
    for hum, o in pairs(origJump) do
        pcall(function()
            if o.UseJumpPower then
                hum.JumpPower = o.Value
            else
                hum.JumpHeight = o.Value
            end
        end)
    end
    for player in pairs(espObjects) do
        destroyESP(player)
    end
    pcall(function() espFolder:Destroy() end)
    pcall(function() gui:Destroy() end)

    if env.__UniversalCore and env.__UniversalCore.Unload == Unload then
        env.__UniversalCore = nil
    end
end

addButton(miscPage, "Unload script", function()
    Unload()
end)

env.__UniversalCore = { Unload = Unload, Config = Config }
