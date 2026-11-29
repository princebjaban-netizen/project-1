local ok, err = pcall(function()

-- ============================================================
-- SECTION 1 — PLATFORM DETECTION AND CONSTANTS
-- ============================================================

local UIS        = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Players    = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local CAS        = game:GetService("ContextActionService")

local IS_MOBILE   = UIS.TouchEnabled and not UIS.KeyboardEnabled
local GUI_INSET_Y = GuiService:GetGuiInset().Y  -- raw screen Y offset (~36 mobile, ~36 desktop)
local DEFAULT_FOV = IS_MOBILE and 220 or 150

-- ============================================================
-- SECTION 2 — STATE VARIABLES
-- ============================================================

local SA_ENABLED   = false
local TARGET_PART  = "Head"
local FOV_RADIUS   = DEFAULT_FOV
local FOV_VISIBLE  = true
local LINE_VISIBLE = true
local TEAM_CHECK   = true
local WALL_CHECK   = false

local lockedTarget = nil
local camera       = workspace.CurrentCamera
local lp           = Players.LocalPlayer

-- Binary confirmed: MainEvent lives under ReplicatedStorage
-- FireServer signature: MainEvent:FireServer("CHECKER_1", Direction*200, hitPart, hitPosition)
local MainEvent = game:GetService("ReplicatedStorage"):WaitForChild("MainEvent", 10)
if not MainEvent then
    warn("[SilentAim] UNCONFIRMED: MainEvent not found under ReplicatedStorage — check decompile path")
end

-- ============================================================
-- SECTION 3 — DRAWING OBJECTS
-- ============================================================
-- Drawing lives in raw screen space. WorldToViewportPoint returns
-- viewport-space Y (includes GUI inset). Subtract GUI_INSET_Y from
-- every Drawing Y so circle and line align with actual FOV region.

local fovCircle        = Drawing.new("Circle")
fovCircle.Visible      = true
fovCircle.Radius       = FOV_RADIUS
fovCircle.Color        = Color3.fromRGB(255, 255, 255)
fovCircle.Thickness    = 1
fovCircle.Filled       = false
fovCircle.NumSides     = 64
fovCircle.Transparency = 1

local targetLine        = Drawing.new("Line")
targetLine.Visible      = false
targetLine.Color        = Color3.fromRGB(255, 50, 50)
targetLine.Thickness    = 1
targetLine.Transparency = 1

-- ============================================================
-- SECTION 4 — SCREENGUI AND GUI ELEMENTS
-- ============================================================

local screenGui              = Instance.new("ScreenGui")
screenGui.Name               = "SAMenu"
screenGui.ResetOnSpawn       = false
screenGui.IgnoreGuiInset     = true
screenGui.ZIndexBehavior     = Enum.ZIndexBehavior.Sibling
screenGui.Parent             = game:GetService("CoreGui")

local ROW_H    = IS_MOBILE and 44 or 32
local BTN_SIZE = IS_MOBILE and UDim2.new(0, 60, 0, 36) or UDim2.new(0, 46, 0, 22)
local TXT_SIZE = IS_MOBILE and 14 or 13
local BTN_TXT  = IS_MOBILE and 14 or 12

-- Main frame
local mainFrame                 = Instance.new("Frame")
mainFrame.Name                  = "MainFrame"
mainFrame.Size                  = IS_MOBILE and UDim2.new(0, 320, 0, 420) or UDim2.new(0, 280, 0, 370)
mainFrame.Position              = UDim2.new(0, 10, 0, 60)
mainFrame.BackgroundColor3      = Color3.fromRGB(15, 15, 15)
mainFrame.BorderSizePixel       = 0
mainFrame.ClipsDescendants      = true
mainFrame.Parent                = screenGui

local mfCorner                  = Instance.new("UICorner")
mfCorner.CornerRadius           = UDim.new(0, 8)
mfCorner.Parent                 = mainFrame

local mfStroke                  = Instance.new("UIStroke")
mfStroke.Color                  = Color3.fromRGB(50, 50, 50)
mfStroke.Thickness              = 1
mfStroke.Parent                 = mainFrame

-- Title bar
local TITLE_H                   = IS_MOBILE and 44 or 30
local titleBar                  = Instance.new("Frame")
titleBar.Name                   = "TitleBar"
titleBar.Size                   = UDim2.new(1, 0, 0, TITLE_H)
titleBar.Position               = UDim2.new(0, 0, 0, 0)
titleBar.BackgroundColor3       = Color3.fromRGB(25, 25, 25)
titleBar.BorderSizePixel        = 0
titleBar.Parent                 = mainFrame

local titleLabel                = Instance.new("TextLabel")
titleLabel.Text                 = IS_MOBILE and "Silent Aim  |  Tap ☰ to hide"
                                             or "Silent Aim  |  RShift to hide"
titleLabel.TextColor3           = Color3.fromRGB(220, 220, 220)
titleLabel.Font                 = Enum.Font.GothamBold
titleLabel.TextSize             = TXT_SIZE
titleLabel.Size                 = UDim2.new(1, -10, 1, 0)
titleLabel.Position             = UDim2.new(0, 10, 0, 0)
titleLabel.TextXAlignment       = Enum.TextXAlignment.Left
titleLabel.BackgroundTransparency = 1
titleLabel.Parent               = titleBar

-- Content area
local content                   = Instance.new("Frame")
content.Name                    = "Content"
content.Position                = UDim2.new(0, 0, 0, TITLE_H)
content.Size                    = UDim2.new(1, 0, 1, -TITLE_H)
content.BackgroundTransparency  = 1
content.Parent                  = mainFrame

local listLayout                = Instance.new("UIListLayout")
listLayout.Padding              = UDim.new(0, IS_MOBILE and 8 or 6)
listLayout.SortOrder            = Enum.SortOrder.LayoutOrder
listLayout.HorizontalAlignment  = Enum.HorizontalAlignment.Center
listLayout.Parent               = content

local cPad                      = Instance.new("UIPadding")
cPad.PaddingTop                 = UDim.new(0, 8)
cPad.PaddingLeft                = UDim.new(0, 8)
cPad.PaddingRight               = UDim.new(0, 8)
cPad.PaddingBottom              = UDim.new(0, 8)
cPad.Parent                     = content

-- Helper: make a row frame + label + button
local function makeRow(order, labelText)
    local row                       = Instance.new("Frame")
    row.Name                        = "Row" .. order
    row.Size                        = UDim2.new(1, -16, 0, ROW_H)
    row.BackgroundTransparency      = 1
    row.LayoutOrder                 = order
    row.Parent                      = content

    local lbl                       = Instance.new("TextLabel")
    lbl.Text                        = labelText
    lbl.Font                        = Enum.Font.GothamSemibold
    lbl.TextSize                    = TXT_SIZE
    lbl.TextColor3                  = Color3.fromRGB(200, 200, 200)
    lbl.TextXAlignment              = Enum.TextXAlignment.Left
    lbl.BackgroundTransparency      = 1
    lbl.Size                        = UDim2.new(0.6, 0, 1, 0)
    lbl.Position                    = UDim2.new(0, 0, 0, 0)
    lbl.Parent                      = row

    local btn                       = Instance.new("TextButton")
    btn.Size                        = BTN_SIZE
    btn.AnchorPoint                 = Vector2.new(1, 0.5)
    btn.Position                    = UDim2.new(1, 0, 0.5, 0)
    btn.Font                        = Enum.Font.GothamBold
    btn.TextSize                    = BTN_TXT
    btn.TextColor3                  = Color3.fromRGB(255, 255, 255)
    btn.BackgroundColor3            = Color3.fromRGB(55, 55, 55)
    btn.BorderSizePixel             = 0
    btn.AutoButtonColor             = false
    btn.Parent                      = row

    local bc                        = Instance.new("UICorner")
    bc.CornerRadius                 = UDim.new(0, 4)
    bc.Parent                       = btn

    return row, lbl, btn
end

local function setToggle(btn, state)
    btn.Text             = state and "ON" or "OFF"
    btn.BackgroundColor3 = state and Color3.fromRGB(0, 180, 80) or Color3.fromRGB(55, 55, 55)
end

-- Row 1 — Silent Aim
local _, _, saBtn = makeRow(1, "Silent Aim")
setToggle(saBtn, SA_ENABLED)
saBtn.MouseButton1Click:Connect(function()
    SA_ENABLED = not SA_ENABLED
    setToggle(saBtn, SA_ENABLED)
end)

-- Row 2 — Team Check
local _, _, teamBtn = makeRow(2, "Team Check")
setToggle(teamBtn, TEAM_CHECK)
teamBtn.MouseButton1Click:Connect(function()
    TEAM_CHECK = not TEAM_CHECK
    setToggle(teamBtn, TEAM_CHECK)
end)

-- Row 3 — Wall Check
local _, _, wallBtn = makeRow(3, "Wall Check")
setToggle(wallBtn, WALL_CHECK)
wallBtn.MouseButton1Click:Connect(function()
    WALL_CHECK = not WALL_CHECK
    setToggle(wallBtn, WALL_CHECK)
end)

-- Row 4 — Lock Part dropdown
local PARTS = {"Head", "UpperTorso", "HumanoidRootPart", "LowerTorso", "Random"}
local partIdx = 1
local _, _, partBtn = makeRow(4, "Lock Part")
partBtn.Text = PARTS[partIdx]
partBtn.TextSize = IS_MOBILE and 11 or 10  -- shorter text needs less size
partBtn.MouseButton1Click:Connect(function()
    partIdx = (partIdx % #PARTS) + 1
    TARGET_PART = PARTS[partIdx]
    partBtn.Text = TARGET_PART
end)

-- Row 5 — FOV slider
local fovRow                        = Instance.new("Frame")
fovRow.Name                         = "RowFOV"
fovRow.Size                         = UDim2.new(1, -16, 0, ROW_H)
fovRow.BackgroundTransparency       = 1
fovRow.LayoutOrder                  = 5
fovRow.Parent                       = content

local fovLabel                      = Instance.new("TextLabel")
fovLabel.Text                       = "FOV: " .. FOV_RADIUS
fovLabel.Font                       = Enum.Font.GothamSemibold
fovLabel.TextSize                   = TXT_SIZE
fovLabel.TextColor3                 = Color3.fromRGB(200, 200, 200)
fovLabel.TextXAlignment             = Enum.TextXAlignment.Left
fovLabel.BackgroundTransparency     = 1
fovLabel.Size                       = UDim2.new(0.38, 0, 1, 0)
fovLabel.Position                   = UDim2.new(0, 0, 0, 0)
fovLabel.Parent                     = fovRow

local TRACK_W                       = IS_MOBILE and 180 or 160
local TRACK_H                       = IS_MOBILE and 10 or 6
local HANDLE_SZ                     = IS_MOBILE and 20 or 12

local sliderTrack                   = Instance.new("Frame")
sliderTrack.Name                    = "Track"
sliderTrack.Size                    = UDim2.new(0, TRACK_W, 0, TRACK_H)
sliderTrack.AnchorPoint             = Vector2.new(1, 0.5)
sliderTrack.Position                = UDim2.new(1, 0, 0.5, 0)
sliderTrack.BackgroundColor3        = Color3.fromRGB(55, 55, 55)
sliderTrack.BorderSizePixel         = 0
sliderTrack.Parent                  = fovRow

local stc                           = Instance.new("UICorner")
stc.CornerRadius                    = UDim.new(0, 3)
stc.Parent                          = sliderTrack

local sliderFill                    = Instance.new("Frame")
sliderFill.Name                     = "Fill"
sliderFill.Size                     = UDim2.new((FOV_RADIUS - 50) / 450, 0, 1, 0)
sliderFill.BackgroundColor3         = Color3.fromRGB(0, 180, 80)
sliderFill.BorderSizePixel          = 0
sliderFill.Parent                   = sliderTrack

local sfc                           = Instance.new("UICorner")
sfc.CornerRadius                    = UDim.new(0, 3)
sfc.Parent                          = sliderFill

local sliderHandle                  = Instance.new("Frame")
sliderHandle.Name                   = "Handle"
sliderHandle.Size                   = UDim2.new(0, HANDLE_SZ, 0, HANDLE_SZ)
sliderHandle.AnchorPoint            = Vector2.new(0.5, 0.5)
sliderHandle.Position               = UDim2.new((FOV_RADIUS - 50) / 450, 0, 0.5, 0)
sliderHandle.BackgroundColor3       = Color3.fromRGB(255, 255, 255)
sliderHandle.BorderSizePixel        = 0
sliderHandle.Parent                 = sliderTrack

local shc                           = Instance.new("UICorner")
shc.CornerRadius                    = UDim.new(0, 6)
shc.Parent                          = sliderHandle

local sliderDragging = false

local function updateSlider(inputX)
    local ratio = math.clamp(
        (inputX - sliderTrack.AbsolutePosition.X) / sliderTrack.AbsoluteSize.X, 0, 1)
    FOV_RADIUS             = math.floor(50 + ratio * 450)
    sliderFill.Size        = UDim2.new(ratio, 0, 1, 0)
    sliderHandle.Position  = UDim2.new(ratio, 0, 0.5, 0)
    fovLabel.Text          = "FOV: " .. FOV_RADIUS
end

sliderTrack.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        sliderDragging = true
        updateSlider(input.Position.X)
    end
end)

UIS.InputChanged:Connect(function(input)
    if sliderDragging and (
        input.UserInputType == Enum.UserInputType.MouseMovement or
        input.UserInputType == Enum.UserInputType.Touch) then
        updateSlider(input.Position.X)
    end
end)

UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        sliderDragging = false
    end
end)

-- Row 6 — FOV Circle toggle
local _, _, fovVisBtn = makeRow(6, "FOV Circle")
setToggle(fovVisBtn, FOV_VISIBLE)
fovVisBtn.MouseButton1Click:Connect(function()
    FOV_VISIBLE = not FOV_VISIBLE
    setToggle(fovVisBtn, FOV_VISIBLE)
end)

-- Row 7 — Target Line toggle
local _, _, lineBtn = makeRow(7, "Target Line")
setToggle(lineBtn, LINE_VISIBLE)
lineBtn.MouseButton1Click:Connect(function()
    LINE_VISIBLE = not LINE_VISIBLE
    setToggle(lineBtn, LINE_VISIBLE)
end)

-- ============================================================
-- SECTION 5 — DRAG LOGIC (TOUCH + MOUSE)
-- ============================================================

local dragging   = false
local dragStart  = nil
local frameStart = nil

titleBar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        dragging   = true
        dragStart  = input.Position
        frameStart = mainFrame.Position
    end
end)

UIS.InputChanged:Connect(function(input)
    if dragging and (
        input.UserInputType == Enum.UserInputType.MouseMovement or
        input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        mainFrame.Position = UDim2.new(
            frameStart.X.Scale,
            frameStart.X.Offset + delta.X,
            frameStart.Y.Scale,
            frameStart.Y.Offset + delta.Y
        )
    end
end)

UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        dragging = false
    end
end)

-- ============================================================
-- SECTION 6 — HIDE / SHOW TOGGLE
-- ============================================================

-- Desktop: RightShift
UIS.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.KeyCode == Enum.KeyCode.RightShift then
        mainFrame.Visible = not mainFrame.Visible
    end
end)

-- Mobile + desktop: persistent ☰ button — never hidden
local toggleBtn                 = Instance.new("TextButton")
toggleBtn.Name                  = "ToggleBtn"
toggleBtn.Size                  = UDim2.new(0, 44, 0, 44)
toggleBtn.Position              = UDim2.new(1, -54, 0, 10)
toggleBtn.AnchorPoint           = Vector2.new(0, 0)
toggleBtn.BackgroundColor3      = Color3.fromRGB(25, 25, 25)
toggleBtn.TextColor3            = Color3.fromRGB(255, 255, 255)
toggleBtn.Text                  = "☰"
toggleBtn.Font                  = Enum.Font.GothamBold
toggleBtn.TextSize              = 20
toggleBtn.ZIndex                = 10
toggleBtn.BorderSizePixel       = 0
toggleBtn.AutoButtonColor       = false
toggleBtn.Parent                = screenGui

local tbc                       = Instance.new("UICorner")
tbc.CornerRadius                = UDim.new(0, 8)
tbc.Parent                      = toggleBtn

toggleBtn.MouseButton1Click:Connect(function()
    mainFrame.Visible = not mainFrame.Visible
end)

-- ============================================================
-- SECTION 7 — HELPER FUNCTIONS
-- ============================================================

local PART_LIST = {"Head", "UpperTorso", "HumanoidRootPart", "LowerTorso"}

local function get_target_part(player)
    local char = player.Character
    if not char then return nil end
    local partName
    if TARGET_PART == "Random" then
        partName = PART_LIST[math.random(1, #PART_LIST)]
    else
        partName = TARGET_PART
    end
    local part = char:FindFirstChild(partName)
    if part then return part end
    return char:FindFirstChild("HumanoidRootPart")
end

local function wall_check(targetPart)
    local origin = camera.CFrame.Position
    local dir    = targetPart.Position - origin
    local dist   = dir.Magnitude
    if dist == 0 then return true end
    local params = RaycastParams.new()
    params.FilterDescendantsInstances = {lp.Character}
    params.FilterType = Enum.RaycastFilterType.Exclude
    local result = workspace:Raycast(origin, dir.Unit * dist, params)
    if not result then return true end
    local h = result.Instance
    while h and h ~= workspace do
        if h == targetPart.Parent then return true end
        h = h.Parent
    end
    return false
end

local function find_closest_target()
    local best_dist   = FOV_RADIUS
    local best_player = nil
    local vpSize      = camera.ViewportSize
    -- Raw screen centre in Drawing space (subtract GUI inset Y)
    local centre = Vector2.new(vpSize.X / 2, vpSize.Y / 2 - GUI_INSET_Y)

    for _, player in ipairs(Players:GetPlayers()) do
        if player == lp then continue end
        local char     = player.Character
        local humanoid = char and char:FindFirstChildOfClass("Humanoid")
        if not char or not humanoid or humanoid.Health <= 0 then continue end

        if TEAM_CHECK and not lp.Neutral and not player.Neutral then
            if lp.Team == player.Team then continue end
        end

        local part = get_target_part(player)
        if not part then continue end

        local screenPos, onScreen = camera:WorldToViewportPoint(part.Position)
        if not onScreen then continue end

        -- Correct from viewport space to raw Drawing space
        local rawV2 = Vector2.new(screenPos.X, screenPos.Y - GUI_INSET_Y)
        local dist  = (rawV2 - centre).Magnitude
        if dist > FOV_RADIUS then continue end

        if WALL_CHECK and not wall_check(part) then continue end

        if dist < best_dist then
            best_dist   = dist
            best_player = player
        end
    end

    return best_player
end

-- ============================================================
-- SECTION 7B — MOBILE TOUCH-TO-FIRE BRIDGE
-- ============================================================
-- Binary shows gun LocalScript uses mouse.Button1Down / mouse1Down.
-- mouse.Button1Down does NOT fire on Android touch-only tap.
-- The hook fires on FireServer — but that only matters if the gun
-- actually fires. The bridge below triggers the gun's fire path
-- from a touch event using firetouchinterest (Arceus X / Delta /
-- Hydrogen / Fluxus all expose this global).

if IS_MOBILE then
    CAS:BindAction("SA_MobileFire", function(_, inputState, _)
        if inputState == Enum.UserInputState.Begin then
            local char   = lp.Character
            local tool   = char and char:FindFirstChildOfClass("Tool")
            local handle = tool and tool:FindFirstChild("Handle")
            if handle then
                -- firetouchinterest: simulates a touch on the part's TouchInterest,
                -- which the gun script's fire path listens to on mobile.
                pcall(firetouchinterest, handle, lp.Character.HumanoidRootPart, 0)
            end
        end
        return Enum.ContextActionResult.Pass
    end,
    true,                      -- createTouchButton: shows button on mobile HUD
    Enum.KeyCode.ButtonR2      -- gamepad binding (ignored on touch-only devices)
    )
end

-- ============================================================
-- SECTION 8 — __NAMECALL HOOK
-- ============================================================
-- Binary confirmed: gmt.__namecall present, colon-syntax FireServer call.
-- Method A selected. Method B removed.
-- Argument layout after self is stripped by __namecall:
--   args[1] = "CHECKER_1"      (string)
--   args[2] = Direction * 200  (Vector3, unit dir scaled by 200)
--   args[3] = hitPart          (BasePart)
--   args[4] = hitPosition      (Vector3)
-- If decompile shows different order: DECOMPILE OVERRIDE — correct indices here.

local original_nc
original_nc = hookmetamethod(game, "__namecall", function(self, ...)
    local method = getnamecallmethod()

    if SA_ENABLED
        and method == "FireServer"
        and self == MainEvent
    then
        local args = {...}

        if lockedTarget then
            local ok, part = pcall(get_target_part, lockedTarget)
            if ok and part then
                local origin = camera.CFrame.Position
                local newDir = (part.Position - origin).Unit * 200
                args[2] = newDir
                args[3] = part
                args[4] = part.Position
            end
        end

        return original_nc(self, table.unpack(args))
    end

    return original_nc(self, ...)
end)

-- ============================================================
-- SECTION 9 — RENDERSTEPPED LOOP
-- ============================================================

RunService.RenderStepped:Connect(function()
    camera = workspace.CurrentCamera

    local vpSize = camera.ViewportSize
    -- Raw screen centre: subtract GUI_INSET_Y so Drawing aligns with viewport
    local centre = Vector2.new(vpSize.X / 2, vpSize.Y / 2 - GUI_INSET_Y)

    -- Update locked target cache (hook reads this, never re-runs selection itself)
    lockedTarget = find_closest_target()

    -- FOV circle
    fovCircle.Position = centre
    fovCircle.Radius   = FOV_RADIUS
    fovCircle.Visible  = FOV_VISIBLE and mainFrame.Visible

    -- Target line
    if LINE_VISIBLE and lockedTarget then
        local ok, part = pcall(get_target_part, lockedTarget)
        if ok and part then
            local screenPos, onScreen = camera:WorldToViewportPoint(part.Position)
            if onScreen then
                -- Correct Y: viewport space → raw Drawing space
                local rawTo = Vector2.new(screenPos.X, screenPos.Y - GUI_INSET_Y)
                targetLine.From    = centre
                targetLine.To      = rawTo
                targetLine.Visible = true
            else
                targetLine.Visible = false
            end
        else
            targetLine.Visible = false
        end
    else
        targetLine.Visible = false
    end
end)

-- ============================================================
-- SECTION 10 — CLEANUP
-- ============================================================

local function cleanup()
    pcall(function() fovCircle:Remove() end)
    pcall(function() targetLine:Remove() end)
    pcall(function() screenGui:Destroy() end)
    pcall(function() CAS:UnbindAction("SA_MobileFire") end)
end

game:GetService("CoreGui").DescendantRemoving:Connect(function(d)
    if d == screenGui then cleanup() end
end)

end)  -- end pcall

if not ok then
    warn("[SilentAim] " .. tostring(err))
end
