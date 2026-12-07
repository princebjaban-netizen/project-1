-- NDS Troll Suite — client-side prank bundle for Natural Disaster Survival
-- Everything created here is local to this client: parts, trails and sounds never
-- replicate to the server or to other players. Chat lines are local BillboardGuis
-- above the target's head; real chat is stamped server-side with your own name, so
-- "saying" a line as another player is not something the client can do.
--
-- Keyboard: B bricks | M meteor | O orbit | G ghost | C chat | V shake | F fire
--           T cycle target mode | RightControl panic
-- Touch: a draggable on-screen panel is built automatically on phones/tablets.
--        PANIC button lives at the bottom of that panel.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Debris = game:GetService("Debris")
local Workspace = workspace

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
    return
end

-- Any touch-capable device gets the panel. Mobile executors sometimes report
-- KeyboardEnabled true, and a touch user without the panel has no binds at all.
local IS_TOUCH = UserInputService.TouchEnabled

local CONFIG = {
    master = true,
    targetMode = "nearest", -- "nearest" | "named" | "self"
    namedTarget = "",

    mobilePanel = true,
    forceMobilePanel = false,

    rainCap = 30,
    rainInterval = 0.14,
    rainLifetime = 6,

    meteorCap = 1,
    meteorFallSeconds = 1.5,
    meteorCleanupSeconds = 3,

    ghostCap = 1,
    ghostOffset = Vector3.new(6, 0, 0),
    ghostBobHeight = 1.2,
    ghostBobSpeed = 2.0,
    ghostFootstepInterval = 2.0,

    orbitCount = 8,
    orbitRadius = 4.0,
    orbitSpeed = 2.4,

    chatInterval = 3.0,
    chatBubbleSeconds = 2.4,

    shakeIntensity = 0.55,
    shakeDuration = 2.0,

    fireRate = 30,

    colors = {
        brick = {
            Color3.fromRGB(200, 60, 60),
            Color3.fromRGB(60, 120, 200),
            Color3.fromRGB(230, 200, 80),
            Color3.fromRGB(120, 200, 120),
            Color3.fromRGB(180, 100, 220),
        },
        orbit = Color3.fromRGB(255, 90, 40),
        ghost = Color3.fromRGB(120, 200, 255),
        meteor = Color3.fromRGB(255, 140, 30),
        flash = Color3.fromRGB(255, 255, 220),
    },

    -- Library audio is often private since Roblox's 2022 audio change; paste IDs you
    -- own here. Playback is pcall'd, so a dead ID is silent instead of an error.
    soundExplosion = "rbxassetid://1635550716",
    soundFootstep = "rbxassetid://5847435968",
}

-- 30 falling 8x8 parts plus 8 orbiting neon balls is cheap on a desktop GPU and
-- heavy on a phone; touch devices get a reduced budget.
if IS_TOUCH then
    CONFIG.rainCap = math.min(CONFIG.rainCap, 15)
    CONFIG.orbitCount = math.min(CONFIG.orbitCount, 6)
    CONFIG.fireRate = math.min(CONFIG.fireRate, 18)
end

local State = {
    features = {
        brick = false,
        meteor = false,
        orbit = false,
        ghost = false,
        chat = false,
        shake = false,
        fire = false,
    },
    registry = {},
    rainAccum = 0,
    chatAccum = 0,
    pruneAccum = 0,
    panelAccum = 0,
    orbitAngle = 0,
    meteor = nil,
    ghost = nil,
    shakeUntil = 0,
    shakeBound = false,
    lastShakeOffset = nil,
}

-- Registry ------------------------------------------------------------------

local function track(instance, tag)
    if not instance then
        return instance
    end
    table.insert(State.registry, { instance = instance, tag = tag })
    return instance
end

local function retag(instance, tag)
    for _, entry in ipairs(State.registry) do
        if entry.instance == instance then
            entry.tag = tag
            return
        end
    end
end

local function pruneRegistry()
    local kept = {}
    for _, entry in ipairs(State.registry) do
        if entry.instance and entry.instance.Parent ~= nil then
            table.insert(kept, entry)
        end
    end
    State.registry = kept
end

local function countTag(tag)
    local total = 0
    for _, entry in ipairs(State.registry) do
        if entry.tag == tag and entry.instance and entry.instance.Parent ~= nil then
            total += 1
        end
    end
    return total
end

local function destroyTag(tag)
    for index = #State.registry, 1, -1 do
        local entry = State.registry[index]
        if entry.tag == tag then
            table.remove(State.registry, index)
            local instance = entry.instance
            if instance then
                pcall(function()
                    instance:Destroy()
                end)
            end
        end
    end
end

-- Helpers -------------------------------------------------------------------

-- Client parts are local-only and simulated by this client. BasePart:SetNetworkOwner
-- is server-only and errors here, so it is deliberately never called; the bricks
-- still fall, collide and bounce locally.
local function makePart(properties)
    local part = Instance.new("Part")
    part.Anchored = true
    part.CanCollide = false
    part.CanQuery = false
    part.CanTouch = false
    part.CastShadow = false
    part.Material = Enum.Material.SmoothPlastic
    part.TopSurface = Enum.SurfaceType.Smooth
    part.BottomSurface = Enum.SurfaceType.Smooth
    part.Size = Vector3.new(1, 1, 1)
    for property, value in pairs(properties) do
        part[property] = value
    end
    return part
end

local function getRoot(character)
    if not character then
        return nil
    end
    local ok, root = pcall(function()
        local primary = character:FindFirstChild("HumanoidRootPart")
        if primary and primary:IsA("BasePart") then
            return primary
        end
        local fallback = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
        if fallback and fallback:IsA("BasePart") then
            return fallback
        end
        return nil
    end)
    if ok then
        return root
    end
    return nil
end

local function getHead(character)
    if not character then
        return nil
    end
    local ok, head = pcall(function()
        return character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart")
    end)
    if ok and head and head:IsA("BasePart") then
        return head
    end
    return nil
end

local function isAlive(character)
    if not character then
        return false
    end
    local ok, humanoid = pcall(function()
        return character:FindFirstChildOfClass("Humanoid")
    end)
    return ok and humanoid ~= nil and humanoid.Health > 0
end

local function findNearestPlayer()
    local localRoot = getRoot(LocalPlayer.Character)
    local best = nil
    local bestDistance = math.huge
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and isAlive(player.Character) then
            local root = getRoot(player.Character)
            if root then
                local distance = localRoot and (root.Position - localRoot.Position).Magnitude or 0
                if best == nil or distance < bestDistance then
                    best = player
                    bestDistance = distance
                end
            end
        end
    end
    return best
end

local function resolveTarget()
    if CONFIG.targetMode == "self" then
        return LocalPlayer
    end
    if CONFIG.targetMode == "named" then
        local wanted = CONFIG.namedTarget
        if wanted and wanted ~= "" then
            local player = Players:FindFirstChild(wanted)
            if player then
                return player
            end
        end
        return nil
    end
    return findNearestPlayer()
end

local function playSoundAt(position, soundId, volume)
    local anchor = makePart({
        Size = Vector3.new(1, 1, 1),
        Transparency = 1,
        CanCollide = false,
        Position = position,
    })
    anchor.Parent = Workspace
    local sound = Instance.new("Sound")
    sound.SoundId = soundId
    sound.Volume = volume or 1
    sound.Parent = anchor
    pcall(function()
        sound:Play()
    end)
    track(anchor, "sound")
    Debris:AddItem(anchor, 4)
end

-- Brick rain ----------------------------------------------------------------

local function spawnBrick(character)
    if countTag("rain") >= CONFIG.rainCap then
        return
    end
    local root = getRoot(character)
    if not root then
        return
    end
    local palette = CONFIG.colors.brick
    local brick = makePart({
        Size = Vector3.new(8, 8, 1),
        Anchored = false,
        CanCollide = true,
        Material = Enum.Material.SmoothPlastic,
        Color = palette[math.random(1, #palette)],
        Position = root.Position + Vector3.new(
            (math.random() - 0.5) * 12,
            18,
            (math.random() - 0.5) * 12
        ),
    })
    brick.Parent = Workspace
    track(brick, "rain")
    Debris:AddItem(brick, CONFIG.rainLifetime)
end

-- Fake meteor ---------------------------------------------------------------

local function spawnMeteor(character)
    if State.meteor or countTag("meteorLive") >= CONFIG.meteorCap then
        return false
    end
    local root = getRoot(character)
    if not root then
        return false
    end

    -- Impact point is captured at spawn so the drop is a straight fall rather
    -- than a homing chase that curves after a sprinting player.
    local from = root.Position + Vector3.new(0, 90, 0)
    local to = root.Position

    local meteor = makePart({
        Shape = Enum.PartType.Ball,
        Size = Vector3.new(6, 6, 6),
        Material = Enum.Material.Neon,
        Color = CONFIG.colors.meteor,
        Anchored = true,
        CanCollide = false,
        Position = from,
    })
    meteor.Parent = Workspace

    local topAttachment = Instance.new("Attachment")
    topAttachment.Position = Vector3.new(0, 2.5, 0)
    topAttachment.Parent = meteor
    local bottomAttachment = Instance.new("Attachment")
    bottomAttachment.Position = Vector3.new(0, -2.5, 0)
    bottomAttachment.Parent = meteor

    local trail = Instance.new("Trail")
    trail.Attachment0 = topAttachment
    trail.Attachment1 = bottomAttachment
    trail.Lifetime = 0.5
    trail.Color = ColorSequence.new(CONFIG.colors.meteor, Color3.fromRGB(80, 10, 0))
    trail.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0.2),
        NumberSequenceKeypoint.new(1, 1),
    })
    trail.Parent = meteor

    track(meteor, "meteorLive")
    State.meteor = { part = meteor, from = from, to = to, elapsed = 0 }
    return true
end

local function updateMeteor(deltaTime)
    local meteorState = State.meteor
    if not meteorState then
        return
    end
    local part = meteorState.part
    if not part or not part.Parent then
        State.meteor = nil
        return
    end

    meteorState.elapsed += deltaTime
    local alpha = math.clamp(meteorState.elapsed / CONFIG.meteorFallSeconds, 0, 1)
    part.CFrame = CFrame.new(meteorState.from:Lerp(meteorState.to, alpha * alpha))

    if alpha < 1 then
        return
    end

    State.meteor = nil
    State.features.meteor = false
    retag(part, "meteorDebris")
    playSoundAt(meteorState.to, CONFIG.soundExplosion, 3)

    local flash = makePart({
        Shape = Enum.PartType.Ball,
        Size = Vector3.new(14, 14, 14),
        Material = Enum.Material.Neon,
        Color = CONFIG.colors.flash,
        Transparency = 0.35,
        Anchored = true,
        CanCollide = false,
        Position = meteorState.to,
    })
    flash.Parent = Workspace
    track(flash, "meteorDebris")

    task.delay(CONFIG.meteorCleanupSeconds, function()
        pcall(function()
            part:Destroy()
        end)
        pcall(function()
            flash:Destroy()
        end)
    end)
end

-- Orbit ---------------------------------------------------------------------

local function ensureOrbit()
    local existing = countTag("orbit")
    if existing >= CONFIG.orbitCount then
        return
    end
    local root = getRoot(LocalPlayer.Character)
    if not root then
        return
    end
    for _ = existing + 1, CONFIG.orbitCount do
        local orb = makePart({
            Shape = Enum.PartType.Ball,
            Size = Vector3.new(1.6, 1.6, 1.6),
            Material = Enum.Material.Neon,
            Color = CONFIG.colors.orbit,
            Anchored = true,
            CanCollide = false,
            Position = root.Position,
        })
        orb.Parent = Workspace
        track(orb, "orbit")
    end
end

local function updateOrbit(deltaTime)
    local root = getRoot(LocalPlayer.Character)
    if not root then
        return
    end
    State.orbitAngle += deltaTime * CONFIG.orbitSpeed

    local orbs = {}
    for _, entry in ipairs(State.registry) do
        if entry.tag == "orbit" and entry.instance and entry.instance.Parent then
            table.insert(orbs, entry.instance)
        end
    end
    if #orbs == 0 then
        return
    end

    for index, orb in ipairs(orbs) do
        local angle = State.orbitAngle + (index / #orbs) * math.pi * 2
        local offset = Vector3.new(
            math.cos(angle) * CONFIG.orbitRadius,
            math.sin(angle * 1.3) * 0.7,
            math.sin(angle) * CONFIG.orbitRadius
        )
        orb.CFrame = CFrame.new(root.Position + offset) * CFrame.Angles(angle * 3, angle * 2, 0)
    end
end

-- Ghost ---------------------------------------------------------------------

local function spawnGhost(player)
    if State.ghost or countTag("ghost") >= CONFIG.ghostCap then
        return false
    end
    local root = getRoot(player and player.Character)
    if not root then
        return false
    end

    local ghost = makePart({
        Shape = Enum.PartType.Ball,
        Size = Vector3.new(4, 4, 4),
        Material = Enum.Material.ForceField,
        Color = CONFIG.colors.ghost,
        Transparency = 0.55,
        Anchored = true,
        CanCollide = false,
        Position = root.Position + CONFIG.ghostOffset,
    })
    ghost.Parent = Workspace

    local footstep = Instance.new("Sound")
    footstep.SoundId = CONFIG.soundFootstep
    footstep.Volume = 1
    footstep.Parent = ghost

    track(ghost, "ghost")
    State.ghost = {
        part = ghost,
        sound = footstep,
        player = player,
        elapsed = 0,
        footstepAccum = 0,
    }
    return true
end

local function updateGhost(deltaTime)
    local ghostState = State.ghost
    if not ghostState then
        return
    end
    local part = ghostState.part
    if not part or not part.Parent then
        State.ghost = nil
        return
    end

    local player = ghostState.player
    if not player or player.Parent == nil then
        destroyTag("ghost")
        State.ghost = nil
        State.features.ghost = false
        return
    end

    ghostState.elapsed += deltaTime
    local root = getRoot(player.Character)
    if root then
        local bob = math.sin(ghostState.elapsed * CONFIG.ghostBobSpeed) * CONFIG.ghostBobHeight
        part.CFrame = CFrame.new(root.Position + CONFIG.ghostOffset + Vector3.new(0, bob, 0))
    end

    ghostState.footstepAccum += deltaTime
    if ghostState.footstepAccum >= CONFIG.ghostFootstepInterval then
        ghostState.footstepAccum -= CONFIG.ghostFootstepInterval
        local sound = ghostState.sound
        if sound and sound.Parent then
            pcall(function()
                sound:Play()
            end)
        end
    end
end

-- Fake chat -----------------------------------------------------------------

local CHAT_LINES = {
    "the sky is falling",
    "who moved my bricks",
    "im not standing under that",
    "tornado again?",
    "i built this house myself",
    "run",
    "why is it always flood",
    "i can hear footsteps",
}

local function showChatBubble(player, message)
    destroyTag("chat")

    local head = getHead(player and player.Character)
    local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if not head or not playerGui then
        return
    end

    local billboard = Instance.new("BillboardGui")
    billboard.Name = "NDSTrollBubble"
    billboard.Size = UDim2.fromOffset(240, 56)
    billboard.StudsOffset = Vector3.new(0, 2.6, 0)
    billboard.AlwaysOnTop = true
    billboard.Adornee = head

    local label = Instance.new("TextLabel")
    label.Size = UDim2.fromScale(1, 1)
    label.BackgroundTransparency = 0.25
    label.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
    label.Font = Enum.Font.FredokaOne
    label.TextSize = 18
    label.TextWrapped = true
    label.TextColor3 = Color3.fromRGB(255, 255, 255)
    label.TextStrokeTransparency = 0.4
    label.Text = message

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 8)
    corner.Parent = label
    label.Parent = billboard
    billboard.Parent = playerGui

    track(billboard, "chat")
    task.delay(CONFIG.chatBubbleSeconds, function()
        pcall(function()
            billboard:Destroy()
        end)
    end)
end

local function updateChat(deltaTime)
    State.chatAccum += deltaTime
    if State.chatAccum < CONFIG.chatInterval then
        return
    end
    State.chatAccum = 0

    local player = resolveTarget()
    if not player or not isAlive(player.Character) then
        return
    end
    showChatBubble(player, CHAT_LINES[math.random(1, #CHAT_LINES)])
end

-- Screen shake --------------------------------------------------------------

local SHAKE_BIND_NAME = "NDSTrollScreenShake"

local function stopShake()
    State.shakeUntil = 0

    -- Undo the offset before unbinding so the frame the bind dies on is not
    -- permanently shaken; the default camera script owns CFrame from then on.
    local camera = Workspace.CurrentCamera
    if camera and State.lastShakeOffset then
        pcall(function()
            camera.CFrame = camera.CFrame * State.lastShakeOffset:Inverse()
        end)
    end
    State.lastShakeOffset = nil

    if State.shakeBound then
        State.shakeBound = false
        pcall(function()
            RunService:UnbindFromRenderStep(SHAKE_BIND_NAME)
        end)
    end
end

local function startShake()
    State.shakeUntil = os.clock() + CONFIG.shakeDuration
    if State.shakeBound then
        return
    end
    State.shakeBound = true

    -- RenderPriority.Camera + 1 runs after the default camera script has written
    -- Camera.CFrame, so the offset is applied on top and never fought over.
    RunService:BindToRenderStep(SHAKE_BIND_NAME, Enum.RenderPriority.Camera.Value + 1, function()
        local camera = Workspace.CurrentCamera
        if not camera then
            return
        end

        if State.lastShakeOffset then
            camera.CFrame = camera.CFrame * State.lastShakeOffset:Inverse()
            State.lastShakeOffset = nil
        end

        local remaining = State.shakeUntil - os.clock()
        if remaining <= 0 or not State.features.shake then
            return
        end

        local fade = math.clamp(remaining / CONFIG.shakeDuration, 0, 1)
        local amplitude = CONFIG.shakeIntensity * fade
        local offset = CFrame.new(
            (math.random() - 0.5) * amplitude,
            (math.random() - 0.5) * amplitude,
            (math.random() - 0.5) * amplitude
        ) * CFrame.Angles(
            (math.random() - 0.5) * amplitude * 0.08,
            (math.random() - 0.5) * amplitude * 0.08,
            (math.random() - 0.5) * amplitude * 0.08
        )
        camera.CFrame = camera.CFrame * offset
        State.lastShakeOffset = offset
    end)
end

-- Fire trail ----------------------------------------------------------------

local function ensureFireAttachment()
    local root = getRoot(LocalPlayer.Character)
    if not root then
        return nil, nil
    end

    local existing = root:FindFirstChild("NDSTrollFireAttachment")
    if existing and existing:IsA("Attachment") then
        local existingEmitter = existing:FindFirstChild("NDSTrollFire")
        if existingEmitter and existingEmitter:IsA("ParticleEmitter") then
            return existing, existingEmitter
        end
    end

    local attachment = Instance.new("Attachment")
    attachment.Name = "NDSTrollFireAttachment"
    attachment.Position = Vector3.new(0, -2, 0)
    attachment.Parent = root

    local emitter = Instance.new("ParticleEmitter")
    emitter.Name = "NDSTrollFire"
    emitter.Texture = "rbxasset://textures/particles/fire_main.dds"
    emitter.Rate = CONFIG.fireRate
    emitter.Lifetime = NumberRange.new(0.35, 0.7)
    emitter.Speed = NumberRange.new(2, 4)
    emitter.SpreadAngle = Vector2.new(15, 15)
    emitter.Size = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 1.4),
        NumberSequenceKeypoint.new(1, 0),
    })
    emitter.Color = ColorSequence.new(Color3.fromRGB(255, 170, 40), Color3.fromRGB(140, 20, 0))
    emitter.LightEmission = 0.8
    emitter.Acceleration = Vector3.new(0, 6, 0)
    emitter.Parent = attachment

    track(attachment, "fire")
    return attachment, emitter
end

local function updateFire()
    local root = getRoot(LocalPlayer.Character)
    if not root then
        return
    end
    local attachment, emitter = ensureFireAttachment()
    if not attachment or not emitter then
        return
    end

    local velocity = root.AssemblyLinearVelocity
    if velocity.Magnitude > 1.5 then
        attachment.Position = -velocity.Unit * 2.2
    else
        attachment.Position = Vector3.new(0, -2, 0)
    end
end

-- Toggles -------------------------------------------------------------------

local refreshPanel -- assigned once the touch panel exists
local panic -- assigned after the touch panel so its button can call it

local function stopFeature(name)
    if name == "brick" then
        destroyTag("rain")
    elseif name == "meteor" then
        destroyTag("meteorLive")
        destroyTag("meteorDebris")
        State.meteor = nil
    elseif name == "orbit" then
        destroyTag("orbit")
    elseif name == "ghost" then
        destroyTag("ghost")
        State.ghost = nil
    elseif name == "chat" then
        destroyTag("chat")
        State.chatAccum = 0
    elseif name == "shake" then
        stopShake()
    elseif name == "fire" then
        destroyTag("fire")
    end
end

local function toggleFeature(name)
    if not CONFIG.master then
        return
    end

    local enabled = not State.features[name]
    State.features[name] = enabled

    if not enabled then
        stopFeature(name)
        if refreshPanel then
            refreshPanel()
        end
        return
    end

    if name == "meteor" then
        local player = resolveTarget()
        if not (player and spawnMeteor(player.Character)) then
            State.features.meteor = false
        end
    elseif name == "ghost" then
        local player = resolveTarget()
        if not (player and spawnGhost(player)) then
            State.features.ghost = false
        end
    elseif name == "orbit" then
        ensureOrbit()
    elseif name == "shake" then
        startShake()
    end

    if refreshPanel then
        refreshPanel()
    end
end

-- Touch panel ---------------------------------------------------------------

local Panel = { frame = nil, buttons = {} }

local PANEL_ORDER = { "brick", "meteor", "orbit", "ghost", "chat", "shake", "fire" }
local PANEL_LABELS = {
    brick = "Bricks",
    meteor = "Meteor",
    orbit = "Orbit",
    ghost = "Ghost",
    chat = "Chat",
    shake = "Shake",
    fire = "Fire",
}

local function createMobilePanel()
    if not CONFIG.mobilePanel or not (IS_TOUCH or CONFIG.forceMobilePanel) then
        return
    end
    if Panel.frame and Panel.frame.Parent then
        return
    end

    local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if not playerGui then
        task.delay(1, createMobilePanel)
        return
    end

    local screenGui = Instance.new("ScreenGui")
    screenGui.Name = "NDSTrollGui"
    screenGui.ResetOnSpawn = false
    screenGui.IgnoreGuiInset = true
    screenGui.DisplayOrder = 100
    screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    screenGui.Parent = playerGui

    local frame = Instance.new("Frame")
    frame.Name = "NDSTrollPanel"
    frame.Size = UDim2.fromOffset(132, 356)
    frame.Position = UDim2.new(0, 10, 0.5, -178)
    frame.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
    frame.BackgroundTransparency = 0.2
    frame.BorderSizePixel = 0
    frame.Active = true
    frame.ClipsDescendants = true

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 10)
    corner.Parent = frame

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 4)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Parent = frame

    local padding = Instance.new("UIPadding")
    padding.PaddingTop = UDim.new(0, 6)
    padding.PaddingLeft = UDim.new(0, 6)
    padding.PaddingRight = UDim.new(0, 6)
    padding.PaddingBottom = UDim.new(0, 6)
    padding.Parent = frame

    local function makeButton(text, order)
        local button = Instance.new("TextButton")
        button.Size = UDim2.new(1, 0, 0, 31)
        button.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
        button.BorderSizePixel = 0
        button.Font = Enum.Font.GothamBold
        button.TextSize = 15
        button.TextColor3 = Color3.fromRGB(235, 235, 240)
        button.Text = text
        button.LayoutOrder = order
        local buttonCorner = Instance.new("UICorner")
        buttonCorner.CornerRadius = UDim.new(0, 6)
        buttonCorner.Parent = button
        button.Parent = frame
        return button
    end

    Panel.buttons = {}
    for index, name in ipairs(PANEL_ORDER) do
        local button = makeButton(PANEL_LABELS[name], index)
        button.Activated:Connect(function()
            pcall(toggleFeature, name)
        end)
        Panel.buttons[name] = button
    end

    local targetButton = makeButton("TGT: " .. CONFIG.targetMode, #PANEL_ORDER + 1)
    targetButton.Activated:Connect(function()
        pcall(function()
            if CONFIG.targetMode == "nearest" then
                CONFIG.targetMode = "named"
            elseif CONFIG.targetMode == "named" then
                CONFIG.targetMode = "self"
            else
                CONFIG.targetMode = "nearest"
            end
            if refreshPanel then
                refreshPanel()
            end
        end)
    end)
    Panel.targetButton = targetButton

    local panicButton = makeButton("PANIC", #PANEL_ORDER + 2)
    panicButton.BackgroundColor3 = Color3.fromRGB(150, 35, 35)
    panicButton.Activated:Connect(function()
        pcall(panic)
    end)
    Panel.panicButton = panicButton

    -- Drag by the panel background; buttons still receive taps.
    local dragging = false
    local dragStart = nil
    local dragOrigin = nil
    frame.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.Touch
            or input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = true
            dragStart = input.Position
            dragOrigin = frame.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragging = false
                end
            end)
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if not dragging or not dragStart or not dragOrigin then
            return
        end
        if input.UserInputType ~= Enum.UserInputType.Touch
            and input.UserInputType ~= Enum.UserInputType.MouseMovement then
            return
        end
        local delta = input.Position - dragStart
        frame.Position = UDim2.new(
            dragOrigin.X.Scale,
            dragOrigin.X.Offset + delta.X,
            dragOrigin.Y.Scale,
            dragOrigin.Y.Offset + delta.Y
        )
    end)

    -- A Frame parented straight to PlayerGui never renders; ScreenGui is the
    -- LayerCollector that actually draws it.
    frame.Parent = screenGui
    Panel.frame = frame
    track(screenGui, "gui")

    refreshPanel = function()
        for name, button in pairs(Panel.buttons) do
            if button and button.Parent then
                if State.features[name] then
                    button.BackgroundColor3 = Color3.fromRGB(190, 60, 60)
                else
                    button.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
                end
            end
        end
        if Panel.targetButton and Panel.targetButton.Parent then
            Panel.targetButton.Text = "TGT: " .. CONFIG.targetMode
        end
    end

    refreshPanel()
end

-- Panic ---------------------------------------------------------------------

panic = function()
    CONFIG.master = false
    for name in pairs(State.features) do
        State.features[name] = false
    end
    State.rainAccum = 0
    State.chatAccum = 0
    State.shakeUntil = 0

    stopShake()

    for index = #State.registry, 1, -1 do
        local entry = State.registry[index]
        State.registry[index] = nil
        local instance = entry.instance
        if instance then
            pcall(function()
                instance:Destroy()
            end)
        end
    end
    State.registry = {}
    Panel.frame = nil
    Panel.buttons = {}

    State.meteor = nil
    State.ghost = nil
    State.orbitAngle = 0

    local camera = Workspace.CurrentCamera
    local character = LocalPlayer.Character
    if camera and character then
        local humanoid = character:FindFirstChildOfClass("Humanoid")
        if humanoid then
            pcall(function()
                camera.CameraSubject = humanoid
            end)
        end
    end
end

-- Heartbeat ----------------------------------------------------------------

local function updateFeatures(deltaTime)
    if not CONFIG.master then
        return
    end

    if State.features.brick then
        State.rainAccum += deltaTime
        if State.rainAccum >= CONFIG.rainInterval then
            State.rainAccum = 0
            local player = resolveTarget()
            if player then
                spawnBrick(player.Character)
            end
        end
    end

    if State.features.meteor then
        if not State.meteor then
            local player = resolveTarget()
            if player then
                spawnMeteor(player.Character)
            end
        end
        updateMeteor(deltaTime)
    end

    if State.features.orbit then
        ensureOrbit()
        updateOrbit(deltaTime)
    end

    if State.features.ghost then
        if not State.ghost then
            local player = resolveTarget()
            if player then
                spawnGhost(player)
            end
        end
        updateGhost(deltaTime)
    end

    if State.features.chat then
        updateChat(deltaTime)
    end

    if State.features.shake and os.clock() >= State.shakeUntil then
        State.features.shake = false
        stopShake()
        if refreshPanel then
            refreshPanel()
        end
    end

    if State.features.fire then
        updateFire()
    end

    State.panelAccum += deltaTime
    if State.panelAccum >= 0.25 then
        State.panelAccum = 0
        if refreshPanel then
            refreshPanel()
        end
    end

    State.pruneAccum += deltaTime
    if State.pruneAccum >= 5 then
        State.pruneAccum = 0
        pruneRegistry()
    end
end

RunService.Heartbeat:Connect(function(deltaTime)
    -- One guard around the frame body: a map despawn or a mid-flight character
    -- removal must never take the whole script down with it.
    pcall(updateFeatures, deltaTime)
end)

-- Respawn -------------------------------------------------------------------

local function onCharacterAdded()
    State.rainAccum = 0
    State.chatAccum = 0
    if State.features.fire then
        -- The old attachment died with the old rig; drop the stale reference so
        -- ensureFireAttachment builds a fresh one on the next frame.
        destroyTag("fire")
    end
end

LocalPlayer.CharacterAdded:Connect(function()
    pcall(onCharacterAdded)
end)

-- Input ---------------------------------------------------------------------

local KEY_BINDINGS = {
    [Enum.KeyCode.B] = "brick",
    [Enum.KeyCode.M] = "meteor",
    [Enum.KeyCode.O] = "orbit",
    [Enum.KeyCode.G] = "ghost",
    [Enum.KeyCode.C] = "chat",
    [Enum.KeyCode.V] = "shake",
    [Enum.KeyCode.F] = "fire",
}

local function cycleTargetMode()
    if CONFIG.targetMode == "nearest" then
        CONFIG.targetMode = "named"
    elseif CONFIG.targetMode == "named" then
        CONFIG.targetMode = "self"
    else
        CONFIG.targetMode = "nearest"
    end
    if refreshPanel then
        refreshPanel()
    end
end

UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then
        return
    end
    pcall(function()
        if input.KeyCode == Enum.KeyCode.RightControl then
            panic()
            return
        end
        if input.KeyCode == Enum.KeyCode.T then
            cycleTargetMode()
            return
        end
        local feature = KEY_BINDINGS[input.KeyCode]
        if feature then
            toggleFeature(feature)
        end
    end)
end)

-- Start ---------------------------------------------------------------------

print(string.format("[NDS Troll] loaded | touch=%s | panel=%s",
    tostring(IS_TOUCH), tostring(IS_TOUCH or CONFIG.forceMobilePanel)))

if IS_TOUCH or CONFIG.forceMobilePanel then
    task.spawn(function()
        pcall(createMobilePanel)
    end)
end
