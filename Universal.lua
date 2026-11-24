--[[
    Universal Core  (Luau, executor script)
    Features : Aimbot + FOV circle, ESP, Fly, Speed, Jump / Infinite jump
    GUI      : draggable window, tabs, toggles, sliders, scales to phone screens
    Mobile   : on-screen AIM hold button, fly up/down buttons, floating menu button
    Desktop  : RightShift = show/hide menu, hold Right Mouse = aim (when Hold mode is on),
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
local Teams            = game:GetService("Teams")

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
        HoldMode   = false,     -- false: locks on whenever a target is inside the FOV circle
        TeamCheck  = false,
        WallCheck  = false,
        ShowFOV    = true,
        IncludeNPCs = false,
        FOV        = 150,       -- radius in pixels
        Smoothness = 0.35,      -- 1 = instant snap, lower = slower
        TargetPart = "Head",
    },
    ESP = {
        Enabled    = false,
        Boxes      = true,
        Highlights = true,
        Names      = true,
        Health     = true,
        Distance   = true,
        TeamCheck  = false,
        IncludeNPCs = false,
        ShowSelf   = false,     -- debug: draw ESP on your own character to verify rendering
        MaxDistance = 2000,
    },
    Fly   = { Enabled = false, Speed = 60 },
    Speed = { Enabled = false, Value = 50 },
    Jump  = { Enabled = false, Power = 100, Infinite = false },
}

-- Live diagnostics shown on the Misc tab
local Stats = { aim = "off", candidates = 0, inFov = 0, espDrawn = 0, err = nil, errTime = 0 }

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

-- Team check only means something when the game really has several teams.
-- Games that put everybody on one team would otherwise exclude every player.
local function isTeammate(player)
    if #Teams:GetTeams() < 2 then
        return false
    end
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

-- ESP boxes and texts are drawn in the same ScreenGui as the menu, so they render
-- wherever the menu renders (no dependence on BillboardGui/Highlight parenting).
local espLayer = create("Frame", {
    Name = "ESP", Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1, BorderSizePixel = 0, Active = false,
}, gui)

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
addToggle(aimPage, "Include NPCs / dummies", Config.Aimbot, "IncludeNPCs")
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
addToggle(visPage, "Boxes", Config.ESP, "Boxes")
addToggle(visPage, "Highlight (chams)", Config.ESP, "Highlights")
addToggle(visPage, "Names", Config.ESP, "Names")
addToggle(visPage, "Health", Config.ESP, "Health")
addToggle(visPage, "Distance", Config.ESP, "Distance")
addToggle(visPage, "Team check (hide teammates)", Config.ESP, "TeamCheck")
addToggle(visPage, "Include NPCs / dummies", Config.ESP, "IncludeNPCs")
addToggle(visPage, "Show myself (test)", Config.ESP, "ShowSelf")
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
    "RightShift: show / hide menu\nHold Right Mouse: aim (Hold mode only)\nSpace or E: fly up | LeftCtrl or Q: fly down\n"
    .. "Mobile: AIM button (Hold mode only) and UP / DOWN buttons on the right.", 92)

local statusRow = newRow(miscPage, 110)
local statusLabel = create("TextLabel", {
    BackgroundTransparency = 1,
    Position               = UDim2.fromOffset(12, 4),
    Size                   = UDim2.new(1, -24, 1, -8),
    Text                   = "Status...",
    TextColor3             = Theme.Text,
    Font                   = Enum.Font.Gotham,
    TextSize               = 12,
    TextWrapped            = true,
    TextXAlignment         = Enum.TextXAlignment.Left,
    TextYAlignment         = Enum.TextYAlignment.Top,
}, statusRow)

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
-- Targets: players, plus optional NPCs / dummies
---------------------------------------------------------------------
local npcHumanoids = {}
local npcScanned   = false

local function trackHumanoid(inst)
    if inst:IsA("Humanoid") then
        npcHumanoids[inst] = true
    end
end

local function scanNpcs()
    npcScanned = true
    for _, inst in ipairs(Workspace:GetDescendants()) do
        trackHumanoid(inst)
    end
end

connect(Workspace.DescendantAdded, trackHumanoid)
connect(Workspace.DescendantRemoving, function(inst)
    npcHumanoids[inst] = nil
end)

local function buildEntity(char, hum, player)
    if not char:IsA("Model") then
        return nil
    end
    local root = (hum and hum.RootPart) or char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart
    if not root or not root:IsA("BasePart") then
        return nil
    end
    local head = char:FindFirstChild("Head")
    if not (head and head:IsA("BasePart")) then
        head = root
    end
    return {
        Char   = char,
        Hum    = hum,
        Root   = root,
        Head   = head,
        Player = player,
        Name   = player and player.DisplayName or char.Name,
    }
end

local function collectEntities(includeNpcs, includeSelf, teamCheck)
    local list = {}
    local localChar = LocalPlayer.Character
    for _, player in ipairs(Players:GetPlayers()) do
        local isSelf = (player == LocalPlayer)
        if (includeSelf or not isSelf) and not (teamCheck and not isSelf and isTeammate(player)) then
            local char = player.Character
            if char then
                local hum = char:FindFirstChildOfClass("Humanoid")
                if not hum or hum.Health > 0 then
                    local e = buildEntity(char, hum, player)
                    if e then
                        list[#list + 1] = e
                    end
                end
            end
        end
    end
    if includeNpcs then
        if not npcScanned then
            scanNpcs()
        end
        for hum in pairs(npcHumanoids) do
            local char = hum.Parent
            if char and char ~= localChar and hum.Health > 0
                and not Players:GetPlayerFromCharacter(char) then
                local e = buildEntity(char, hum, nil)
                if e then
                    list[#list + 1] = e
                end
            end
        end
    end
    return list
end

local function localAlive()
    local char = LocalPlayer.Character
    if not char then
        return false
    end
    local hum = char:FindFirstChildOfClass("Humanoid")
    return hum == nil or hum.Health > 0
end

---------------------------------------------------------------------
-- Aimbot
---------------------------------------------------------------------
local rayParams = RaycastParams.new()
rayParams.FilterType  = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

-- Walks the ray from the camera to the target; non-solid or near-invisible parts
-- (triggers, decorations, invisible barriers) are skipped instead of blocking.
local function isVisible(cam, part, targetChar)
    local origin = cam.CFrame.Position
    local goal   = part.Position
    local ignore = { targetChar }
    if LocalPlayer.Character then
        ignore[#ignore + 1] = LocalPlayer.Character
    end
    rayParams.FilterDescendantsInstances = ignore
    for _ = 1, 10 do
        local result = Workspace:Raycast(origin, goal - origin, rayParams)
        if not result then
            return true
        end
        local hit = result.Instance
        if hit:IsA("Terrain") or (hit.CanCollide and hit.Transparency < 0.95) then
            return false
        end
        ignore[#ignore + 1] = hit
        rayParams.FilterDescendantsInstances = ignore
    end
    return false
end

local function getAimPart(entity)
    local char = entity.Char
    local name = Config.Aimbot.TargetPart
    local part = char:FindFirstChild(name)
    if not part and name == "UpperTorso" then
        part = char:FindFirstChild("Torso") -- R6 rigs
    end
    if part and part:IsA("BasePart") then
        return part
    end
    return entity.Root
end

local function getAimCenter(cam)
    if UserInputService.MouseEnabled and UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
        return UserInputService:GetMouseLocation()
    end
    local vp = cam.ViewportSize
    return Vector2.new(vp.X / 2, vp.Y / 2)
end

-- returns bestPart, bestEntity, candidateCount, inFovCount
local function findTarget(cam, center)
    local a = Config.Aimbot
    local bestPart, bestEntity, bestDist = nil, nil, math.huge
    local candidates, inFov = 0, 0
    for _, e in ipairs(collectEntities(a.IncludeNPCs, false, a.TeamCheck)) do
        candidates = candidates + 1
        local part = getAimPart(e)
        local v, onScreen = cam:WorldToViewportPoint(part.Position)
        if onScreen then
            local d = (Vector2.new(v.X, v.Y) - center).Magnitude
            if d <= a.FOV then
                inFov = inFov + 1
                if d < bestDist and (not a.WallCheck or isVisible(cam, part, e.Char)) then
                    bestPart, bestEntity, bestDist = part, e, d
                end
            end
        end
    end
    return bestPart, bestEntity, candidates, inFov
end

local function runAimbot(cam, dt, center)
    local a = Config.Aimbot
    if not a.Enabled then
        Stats.aim = "off"
        return
    end
    if a.HoldMode and not (aimHeldButton or aimHeldMouse) then
        Stats.aim = "waiting (hold RMB / AIM button)"
        return
    end
    if not localAlive() then
        Stats.aim = "you are dead"
        return
    end

    local part, entity, candidates, inFov = findTarget(cam, center)
    Stats.candidates, Stats.inFov = candidates, inFov
    if not part then
        Stats.aim = "no target in FOV"
        return
    end
    local camPos = cam.CFrame.Position
    if (part.Position - camPos).Magnitude < 0.05 then
        return
    end
    Stats.aim = "locked: " .. entity.Name

    local goal  = CFrame.lookAt(camPos, part.Position)
    local s     = Config.Aimbot.Smoothness
    local alpha = 1
    if s < 1 then
        alpha = math.clamp(1 - (1 - s) ^ (dt * 60), 0, 1)
    end
    cam.CFrame = cam.CFrame:Lerp(goal, alpha)
end

---------------------------------------------------------------------
-- Window scale, floating buttons, FOV circle
---------------------------------------------------------------------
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

local function updateUi(cam, center)
    refreshWindowScale(cam)
    aimBtn.Visible  = IS_TOUCH and Config.Aimbot.Enabled and Config.Aimbot.HoldMode
    upBtn.Visible   = IS_TOUCH and Config.Fly.Enabled
    downBtn.Visible = IS_TOUCH and Config.Fly.Enabled

    local showFov = Config.Aimbot.Enabled and Config.Aimbot.ShowFOV
    fovCircle.Visible = showFov
    if showFov then
        local d = Config.Aimbot.FOV * 2
        fovCircle.Size = UDim2.fromOffset(d, d)
        fovCircle.Position = UDim2.fromOffset(center.X, center.Y)
    end
end

---------------------------------------------------------------------
-- ESP (2D boxes drawn in our own ScreenGui, optional Highlight chams)
---------------------------------------------------------------------
local espWidgets = {} -- [character] = widget

local function newWidget()
    local box = create("Frame", {
        BackgroundTransparency = 1,
        BorderSizePixel        = 0,
        Visible                = false,
    }, espLayer)
    local stroke = create("UIStroke", { Color = Theme.Enemy, Thickness = 1.5 }, box)
    local nameLabel = create("TextLabel", {
        BackgroundTransparency = 1,
        AnchorPoint            = Vector2.new(0.5, 1),
        Position               = UDim2.new(0.5, 0, 0, -2),
        Size                   = UDim2.fromOffset(160, 14),
        Font                   = Enum.Font.GothamBold,
        TextSize               = 13,
        TextStrokeTransparency = 0.3,
        Text                   = "",
    }, box)
    local infoLabel = create("TextLabel", {
        BackgroundTransparency = 1,
        AnchorPoint            = Vector2.new(0.5, 0),
        Position               = UDim2.new(0.5, 0, 1, 2),
        Size                   = UDim2.fromOffset(160, 14),
        Font                   = Enum.Font.GothamMedium,
        TextSize               = 12,
        TextColor3             = Theme.Text,
        TextStrokeTransparency = 0.3,
        Text                   = "",
    }, box)
    local hpBg = create("Frame", {
        AnchorPoint            = Vector2.new(1, 0),
        Position               = UDim2.new(0, -3, 0, 0),
        Size                   = UDim2.new(0, 3, 1, 0),
        BackgroundColor3       = Color3.new(0, 0, 0),
        BackgroundTransparency = 0.4,
        BorderSizePixel        = 0,
    }, box)
    local hpFill = create("Frame", {
        AnchorPoint      = Vector2.new(0, 1),
        Position         = UDim2.fromScale(0, 1),
        Size             = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(0, 1, 0),
        BorderSizePixel  = 0,
    }, hpBg)
    return {
        Box = box, Stroke = stroke, Name = nameLabel, Info = infoLabel,
        HpBg = hpBg, HpFill = hpFill, Highlight = nil,
    }
end

local function destroyWidget(w)
    if w.Highlight then
        w.Highlight:Destroy()
        w.Highlight = nil
    end
    w.Box:Destroy()
end

local function clearESP()
    for char, w in pairs(espWidgets) do
        pcall(destroyWidget, w)
        espWidgets[char] = nil
    end
end

local function updateESP(cam)
    local cfg   = Config.ESP
    local seen  = {}
    local drawn = 0

    if cfg.Enabled then
        local camPos = cam.CFrame.Position
        for _, e in ipairs(collectEntities(cfg.IncludeNPCs, cfg.ShowSelf, cfg.TeamCheck)) do
            local char = e.Char
            local dist = (e.Root.Position - camPos).Magnitude
            if dist <= cfg.MaxDistance then
                seen[char] = true
                local w = espWidgets[char]
                if not w then
                    w = newWidget()
                    espWidgets[char] = w
                end
                local color = (e.Player and e.Player.Team and e.Player.TeamColor.Color) or Theme.Enemy

                if cfg.Highlights then
                    if not w.Highlight then
                        w.Highlight = create("Highlight", {
                            Adornee             = char,
                            FillTransparency    = 0.6,
                            OutlineTransparency = 0,
                            DepthMode           = Enum.HighlightDepthMode.AlwaysOnTop,
                        }, espFolder)
                    end
                    w.Highlight.FillColor    = color
                    w.Highlight.OutlineColor = color
                elseif w.Highlight then
                    w.Highlight:Destroy()
                    w.Highlight = nil
                end

                local shown = false
                local cf, size = char:GetBoundingBox()
                if size.Y > 0 then
                    local half = Vector3.new(0, size.Y / 2, 0)
                    local top  = cam:WorldToViewportPoint(cf.Position + half)
                    local bot  = cam:WorldToViewportPoint(cf.Position - half)
                    if top.Z > 0 and bot.Z > 0 then
                        local h = math.abs(bot.Y - top.Y)
                        if h >= 2 and h < 5000 then
                            shown = true
                            local width = h * 0.6
                            local cx = (top.X + bot.X) / 2
                            w.Box.Position = UDim2.fromOffset(cx - width / 2, math.min(top.Y, bot.Y))
                            w.Box.Size     = UDim2.fromOffset(width, h)
                        end
                    end
                end
                w.Box.Visible = shown

                if shown then
                    drawn = drawn + 1
                    w.Stroke.Enabled    = cfg.Boxes
                    w.Stroke.Color      = color
                    w.Name.Visible      = cfg.Names
                    w.Name.TextColor3   = color
                    w.Name.Text         = e.Name

                    local parts = {}
                    local hum = e.Hum
                    if cfg.Health and hum then
                        parts[#parts + 1] = string.format("HP %d", math.floor(hum.Health + 0.5))
                    end
                    if cfg.Distance then
                        parts[#parts + 1] = string.format("%d studs", math.floor(dist + 0.5))
                    end
                    w.Info.Visible = #parts > 0
                    w.Info.Text    = table.concat(parts, "  |  ")

                    if cfg.Health and hum and hum.MaxHealth > 0 then
                        local frac = math.clamp(hum.Health / hum.MaxHealth, 0, 1)
                        w.HpBg.Visible = true
                        w.HpFill.Size = UDim2.fromScale(1, frac)
                        w.HpFill.BackgroundColor3 = Color3.new(1 - frac, frac, 0)
                    else
                        w.HpBg.Visible = false
                    end
                end
            end
        end
    end

    for char, w in pairs(espWidgets) do
        if not seen[char] then
            destroyWidget(w)
            espWidgets[char] = nil
        end
    end
    Stats.espDrawn = drawn
end

---------------------------------------------------------------------
-- Frame loop (runs after the game's own camera, so aim and ESP use the final camera)
---------------------------------------------------------------------
local function safeRun(name, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        Stats.err, Stats.errTime = name .. ": " .. tostring(err), os.clock()
    end
end

local lastStatus = 0
local function updateStatus()
    local now = os.clock()
    if now - lastStatus < 0.25 then
        return
    end
    lastStatus = now
    local text = string.format(
        "Other players in server: %d\nAimbot: %s\nAim candidates: %d, inside FOV: %d\nESP boxes on screen: %d",
        #Players:GetPlayers() - 1, Stats.aim, Stats.candidates, Stats.inFov, Stats.espDrawn)
    if Stats.err and now - Stats.errTime < 10 then
        text = text .. "\nERROR " .. Stats.err
    end
    statusLabel.Text = text
end

local AIM_BIND = "UniversalCoreAim"
pcall(function() RunService:UnbindFromRenderStep(AIM_BIND) end)
RunService:BindToRenderStep(AIM_BIND, Enum.RenderPriority.Last.Value, function(dt)
    local cam = Workspace.CurrentCamera
    if not cam then
        return
    end
    local center = getAimCenter(cam)
    safeRun("ui", updateUi, cam, center)
    safeRun("aim", runAimbot, cam, dt, center)
    safeRun("esp", updateESP, cam)
    safeRun("status", updateStatus)
end)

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
        pcall(applySpeed, hum)
        pcall(applyJump, hum)
    end
    local ok, err = pcall(updateFly, hum, root)
    if not ok then
        Stats.err, Stats.errTime = "fly: " .. tostring(err), os.clock()
    end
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
    clearESP()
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
