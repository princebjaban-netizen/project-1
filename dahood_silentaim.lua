--[[
    Da Hood Silent Aim
    Method: writes target head position into Character.BodyEffects.MousePos (Vector3Value)
    before each shot. Server's RemoteFunction "Aim" handler reads this value directly
    for the damage ray: (MousePos.Value - shooterPos).unit
    No camera hook needed. Works on all gun types.
    Mobile: detected via UserInputService.TouchEnabled, _G flags set for GunHandler.
]]

-- ══════════════════════════════════════════════
--  CONFIG
-- ══════════════════════════════════════════════
local FOV_RADIUS        = 90        -- pixels from screen center
local HIT_CHANCE        = 85        -- 1-100; shots above this roll are skipped
local TARGET_PRIORITY   = "crosshair" -- "crosshair" | "distance" | "health"
local WALL_CHECK        = true
local TRACER_ENABLED    = true
local SILENT_AIM_ENABLED= true
local PREDICTION_ENABLED= true
local PREDICTION_FACTOR = 0.15
local RECOIL_COMP       = true
local HITBOX            = "head"    -- "head" | "HumanoidRootPart"

-- ══════════════════════════════════════════════
--  SERVICES
-- ══════════════════════════════════════════════
local Players        = game:GetService("Players")
local RunService     = game:GetService("RunService")
local UserInputService= game:GetService("UserInputService")
local Camera         = workspace.CurrentCamera

local LP             = Players.LocalPlayer
local IS_MOBILE      = UserInputService.TouchEnabled

-- Set GunHandler mobile flags so getAim() uses camera lookvector, not mouse
if IS_MOBILE then
    _G.MobileShiftLock  = true
    _G.MobleAimingIn    = false  -- set true when ADS, false for hipfire redirect
end

-- ══════════════════════════════════════════════
--  DRAWING OBJECTS
-- ══════════════════════════════════════════════
local fovCircle = Drawing.new("Circle")
fovCircle.Visible   = true
fovCircle.Thickness = 1
fovCircle.Radius    = FOV_RADIUS
fovCircle.Color     = Color3.fromRGB(255,255,255)
fovCircle.Filled    = false
fovCircle.NumSides  = 64

local tracer = Drawing.new("Line")
tracer.Visible    = false
tracer.Thickness  = 1
tracer.Color      = Color3.fromRGB(255,50,50)
tracer.Transparency= 1

local tracerLabel = Drawing.new("Text")
tracerLabel.Visible   = false
tracerLabel.Size      = 14
tracerLabel.Center    = true
tracerLabel.Outline   = true
tracerLabel.Color     = Color3.fromRGB(255,255,255)

-- ══════════════════════════════════════════════
--  TARGET SELECTION
-- ══════════════════════════════════════════════
local lockedTarget = nil

local function getScreenCenter()
    local vp = Camera.ViewportSize
    return Vector2.new(vp.X / 2, vp.Y / 2)
end

local function getHitboxPart(char)
    if HITBOX == "head" then
        return char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
    end
    return char:FindFirstChild("HumanoidRootPart")
end

local function wallCheck(origin, target)
    local dir = (target - origin)
    local params = RaycastParams.new()
    params.FilterDescendantsInstances = {LP.Character}
    params.FilterType = Enum.RaycastFilterType.Exclude
    local result = workspace:Raycast(origin, dir, params)
    if result then
        -- hit something; check if it's the target character
        local hit = result.Instance
        local targetChar = nil
        for _, p in Players:GetPlayers() do
            if p.Character and hit:IsDescendantOf(p.Character) then
                targetChar = p.Character
                break
            end
        end
        return targetChar ~= nil
    end
    return true -- no obstruction
end

local function pickTarget()
    local center    = getScreenCenter()
    local lchar     = LP.Character
    if not lchar then return nil end
    local lhrp      = lchar:FindFirstChild("HumanoidRootPart")
    if not lhrp then return nil end

    local best      = nil
    local bestScore = math.huge

    for _, p in Players:GetPlayers() do
        if p == LP then continue end
        local char = p.Character
        if not char then continue end
        local hum = char:FindFirstChildOfClass("Humanoid")
        if not hum or hum.Health <= 0 then continue end
        local hrp = char:FindFirstChild("HumanoidRootPart")
        if not hrp then continue end

        local predicted = hrp.Position
        if PREDICTION_ENABLED then
            predicted = predicted + hrp.AssemblyLinearVelocity * PREDICTION_FACTOR
        end

        local screenPos, onScreen = Camera:WorldToViewportPoint(predicted)
        if not onScreen then continue end

        local sv2 = Vector2.new(screenPos.X, screenPos.Y)
        local dist2d = (sv2 - center).Magnitude
        if dist2d > FOV_RADIUS then continue end

        if WALL_CHECK then
            if not wallCheck(Camera.CFrame.Position, predicted) then continue end
        end

        local score
        if TARGET_PRIORITY == "crosshair" then
            score = dist2d
        elseif TARGET_PRIORITY == "distance" then
            score = (hrp.Position - lhrp.Position).Magnitude
        elseif TARGET_PRIORITY == "health" then
            score = hum.Health
        end

        if score < bestScore then
            bestScore = score
            best = p
        end
    end

    return best
end

-- ══════════════════════════════════════════════
--  SILENT AIM CORE
--  Writes target head world pos into BodyEffects.MousePos.Value
--  Server RemoteFunction "Aim" reads this for damage direction
-- ══════════════════════════════════════════════
local prevCamCF = Camera.CFrame

local function redirectShot()
    if not SILENT_AIM_ENABLED then return end
    if not lockedTarget then return end
    if math.random(1, 100) > HIT_CHANCE then return end

    local char = LP.Character
    if not char then return end
    local be = char:FindFirstChild("BodyEffects")
    if not be then return end
    local mousePosVal = be:FindFirstChild("MousePos")
    if not mousePosVal then return end

    local targetChar = lockedTarget.Character
    if not targetChar then return end
    local part = getHitboxPart(targetChar)
    if not part then return end

    local aimPos = part.Position
    if PREDICTION_ENABLED then
        local hrp = targetChar:FindFirstChild("HumanoidRootPart")
        if hrp then
            aimPos = aimPos + hrp.AssemblyLinearVelocity * PREDICTION_FACTOR
        end
    end

    -- recoil compensation: offset aim by negative camera delta
    if RECOIL_COMP then
        local camDelta = Camera.CFrame:ToObjectSpace(prevCamCF)
        local rx, ry, _ = camDelta:ToEulerAnglesXYZ()
        local compensate = Vector3.new(-rx, -ry, 0) * 5
        aimPos = aimPos + compensate
    end

    -- Write the redirected aim position; server computes direction from this
    mousePosVal.Value = aimPos
end

-- ══════════════════════════════════════════════
--  HOOK TOOL ACTIVATION (fire trigger)
-- ══════════════════════════════════════════════
local function hookTool(tool)
    tool.Activated:Connect(function()
        redirectShot()
    end)
end

local function hookCharacterTools(char)
    -- existing tools
    for _, tool in char:GetChildren() do
        if tool:IsA("Tool") then
            hookTool(tool)
        end
    end
    -- future equipped tools
    char.ChildAdded:Connect(function(child)
        if child:IsA("Tool") then
            hookTool(child)
        end
    end)
end

local function onCharacterAdded(char)
    char:WaitForChild("HumanoidRootPart", 10)
    hookCharacterTools(char)
end

if LP.Character then
    task.spawn(onCharacterAdded, LP.Character)
end
LP.CharacterAdded:Connect(onCharacterAdded)

-- Mobile: also hook tap via ContextActionService as fallback
if IS_MOBILE then
    local CAS = game:GetService("ContextActionService")
    CAS:BindAction("SA_MobileFire", function(_, state)
        if state == Enum.UserInputState.Begin then
            redirectShot()
        end
        return Enum.ContextActionResult.Pass  -- don't swallow the input
    end, false, Enum.UserInputType.Touch)
end

-- ══════════════════════════════════════════════
--  RENDER LOOP: target acquisition + drawings
-- ══════════════════════════════════════════════
RunService.RenderStepped:Connect(function()
    prevCamCF = Camera.CFrame

    local center = getScreenCenter()
    fovCircle.Position = center

    -- validate locked target
    if lockedTarget then
        local c = lockedTarget.Character
        local hum = c and c:FindFirstChildOfClass("Humanoid")
        if not c or not hum or hum.Health <= 0 then
            lockedTarget = nil
        else
            -- check still in FOV
            local hrp = c:FindFirstChild("HumanoidRootPart")
            if hrp then
                local sp, onScreen = Camera:WorldToViewportPoint(hrp.Position)
                local dist2d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                if not onScreen or dist2d > FOV_RADIUS then
                    lockedTarget = nil
                end
            end
        end
    end

    -- re-pick if no lock
    if not lockedTarget then
        lockedTarget = pickTarget()
    end

    -- tracer
    if TRACER_ENABLED and lockedTarget then
        local char = lockedTarget.Character
        local hrp  = char and char:FindFirstChild("HumanoidRootPart")
        local hum  = char and char:FindFirstChildOfClass("Humanoid")
        if hrp then
            local sp, onScreen = Camera:WorldToViewportPoint(hrp.Position)
            if onScreen then
                local vp = Camera.ViewportSize
                local bottom = Vector2.new(vp.X / 2, vp.Y)
                local targetSP = Vector2.new(sp.X, sp.Y)

                tracer.Visible = true
                tracer.From    = bottom
                tracer.To      = targetSP
                tracer.Color   = Color3.fromRGB(255, 50, 50)

                local hp = hum and math.floor(hum.Health) or 0
                tracerLabel.Visible  = true
                tracerLabel.Position = targetSP + Vector2.new(0, -18)
                tracerLabel.Text     = lockedTarget.Name .. " [" .. hp .. "]"
            else
                tracer.Visible     = false
                tracerLabel.Visible= false
            end
        end
    else
        tracer.Visible      = false
        tracerLabel.Visible = false
        if TRACER_ENABLED and not lockedTarget then
            -- no target: draw grey idle tracer to screen center
            local vp = Camera.ViewportSize
            tracer.Visible = true
            tracer.From    = Vector2.new(vp.X / 2, vp.Y)
            tracer.To      = center
            tracer.Color   = Color3.fromRGB(120, 120, 120)
        end
    end
end)
