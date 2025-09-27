-- LOAD KAVO UI LIBRARY
local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/xHeptc/Kavo-UI-Library/main/source.lua"))()

-- CUSTOM COLORS
local colors = {
    SchemeColor = Color3.fromRGB(255, 0, 128),
    Background = Color3.fromRGB(20, 20, 20),
    Header = Color3.fromRGB(35, 35, 35),
    TextColor = Color3.fromRGB(255,255,255),
    ElementColor = Color3.fromRGB(50, 50, 50)
}

-- CREATE MAIN WINDOW
local Window = Library.CreateLib("BUZZ HUB", colors)

--------------------
-- GENERAL TAB
--------------------
local GeneralTab = Window:NewTab("General")
local GeneralSection = GeneralTab:NewSection("Player Settings")

-- WALK SPEED
GeneralSection:NewTextBox("WalkSpeed", "16-9999", function(txt)
    local value = tonumber(txt)
    if value then
        value = math.clamp(value, 16, 9999)
        local player = game.Players.LocalPlayer
        if player.Character and player.Character:FindFirstChild("Humanoid") then
            player.Character.Humanoid.WalkSpeed = value
        end
    end
end)

-- JUMP POWER
GeneralSection:NewTextBox("JumpPower", "16-9999", function(txt)
    local value = tonumber(txt)
    if value then
        value = math.clamp(value, 16, 9999)
        local player = game.Players.LocalPlayer
        if player.Character and player.Character:FindFirstChild("Humanoid") then
            player.Character.Humanoid.JumpPower = value
        end
    end
end)

-- RESET BUTTON
GeneralSection:NewButton("Reset to Default", "Resets WalkSpeed & JumpPower", function()
    local player = game.Players.LocalPlayer
    if player.Character and player.Character:FindFirstChild("Humanoid") then
        player.Character.Humanoid.WalkSpeed = 16
        player.Character.Humanoid.JumpPower = 50
    end
end)

--------------------
-- COMBAT TAB
--------------------
local CombatTab = Window:NewTab("Combat")
local CombatSection = CombatTab:NewSection("CamLock")

-- SERVICES
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

-- VARIABLES
local RETICLE_RADIUS_PX = 56
local LOCK_SMOOTHNESS = 160
local AIM_HEIGHT_OFFSET = 1.5
local ENABLE_HIGHLIGHT = true
getgenv().CamLockEnabled = false

local screenGui, panel, reticle, currentHighlight, lockConn, locked, lockedCharacter
local dragging, dragStart, startPos, currentIndex = false, nil, nil, 1

-- CREATE PANEL
local function createPanel()
    screenGui = Instance.new("ScreenGui")
    screenGui.Name = "CamLockGui"
    screenGui.ResetOnSpawn = false
    screenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")

    panel = Instance.new("Frame")
    panel.Size = UDim2.fromOffset(190,120)
    panel.Position = UDim2.new(0.02,0,0.28,0)
    panel.BackgroundColor3 = Color3.fromRGB(28,28,30)
    panel.BorderSizePixel = 0
    panel.Active = true
    panel.Parent = screenGui

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1,-36,0,28)
    title.Position = UDim2.new(0,8,0,6)
    title.BackgroundTransparency = 1
    title.Text = "CamLock"
    title.Font = Enum.Font.GothamBold
    title.TextSize = 18
    title.TextColor3 = Color3.fromRGB(240,240,240)
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = panel

    local toggleBtn = Instance.new("TextButton")
    toggleBtn.Size = UDim2.fromOffset(84,36)
    toggleBtn.Position = UDim2.new(0.5,-42,0,44)
    toggleBtn.Text = "Off"
    toggleBtn.Font = Enum.Font.GothamBold
    toggleBtn.TextSize = 16
    toggleBtn.BackgroundColor3 = Color3.fromRGB(120,120,120)
    toggleBtn.BorderSizePixel = 0
    toggleBtn.TextColor3 = Color3.fromRGB(255,255,255)
    toggleBtn.Parent = panel

    toggleBtn.MouseButton1Click:Connect(function()
        getgenv().CamLockEnabled = not getgenv().CamLockEnabled
        toggleBtn.Text = getgenv().CamLockEnabled and "On" or "Off"
        toggleBtn.BackgroundColor3 = getgenv().CamLockEnabled and Color3.fromRGB(40,160,240) or Color3.fromRGB(120,120,120)
        if getgenv().CamLockEnabled then startCamLock() else stopCamLock() end
    end)

    -- DRAGGING
    panel.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = panel.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)

    RunService.RenderStepped:Connect(function()
        if dragging and dragStart and startPos then
            local loc = UserInputService:GetMouseLocation()
            local delta = loc - dragStart
            panel.Position = UDim2.new(startPos.X.Scale,startPos.X.Offset+delta.X,startPos.Y.Scale,startPos.Y.Offset+delta.Y)
        end
    end)
end

-- CREATE RETICLE
local function createReticle()
    reticle = Instance.new("Frame")
    reticle.Size = UDim2.fromOffset(RETICLE_RADIUS_PX*2,RETICLE_RADIUS_PX*2)
    reticle.AnchorPoint = Vector2.new(0.5,0.5)
    reticle.Position = UDim2.new(0.5,0,0.5,0)
    reticle.BackgroundColor3 = Color3.fromRGB(40,150,240)
    reticle.BackgroundTransparency = 0.25
    reticle.BorderSizePixel = 0
    reticle.Parent = screenGui

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(1,0)
    corner.Parent = reticle

    local outline = Instance.new("Frame")
    outline.Size = UDim2.fromScale(0.92,0.92)
    outline.AnchorPoint = Vector2.new(0.5,0.5)
    outline.Position = UDim2.fromScale(0.5,0.5)
    outline.BackgroundTransparency = 1
    outline.BorderSizePixel = 2
    outline.BorderColor3 = Color3.fromRGB(40,150,240)
    outline.Parent = reticle
end

-- HIGHLIGHT
local function setHighlight(model)
    if not ENABLE_HIGHLIGHT then return end
    if currentHighlight then currentHighlight:Destroy() end
    if model then
        local h = Instance.new("Highlight")
        h.Adornee = model
        h.Parent = screenGui
        currentHighlight = h
    end
end

local function clearHighlight()
    if currentHighlight then
        currentHighlight:Destroy()
        currentHighlight = nil
    end
end

-- WALL CHECK
local function isVisible(targetPart)
    local origin = LocalPlayer.Character.HumanoidRootPart.Position
    local direction = (targetPart.Position - origin)
    local raycastParams = RaycastParams.new()
    raycastParams.FilterDescendantsInstances = {LocalPlayer.Character}
    raycastParams.FilterType = Enum.RaycastFilterType.Blacklist
    local result = workspace:Raycast(origin,direction,raycastParams)
    if result then
        return result.Instance:IsDescendantOf(targetPart.Parent)
    else
        return true
    end
end

-- IN RETICLE CHECK
local function isModelInReticle(model)
    if not model or not model.PrimaryPart then return false end
    local targetPart = model:FindFirstChild("Head") or model.PrimaryPart
    local success, screenPos = pcall(function()
        return Camera:WorldToViewportPoint(targetPart.Position)
    end)
    if not success or screenPos.Z <= 0 then return false end
    local dx = screenPos.X - Camera.ViewportSize.X*0.5
    local dy = screenPos.Y - Camera.ViewportSize.Y*0.5
    return math.sqrt(dx*dx + dy*dy) <= RETICLE_RADIUS_PX
end

-- GET TARGETS BY 3D DISTANCE
local function getTargetsByDistance()
    local targets = {}
    local rootPos = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") and LocalPlayer.Character.HumanoidRootPart.Position
    if not rootPos then return targets end
    for _, pl in ipairs(Players:GetPlayers()) do
        if pl ~= LocalPlayer and pl.Character and pl.Character:FindFirstChild("HumanoidRootPart") then
            local targetPart = pl.Character:FindFirstChild("Head") or pl.Character.HumanoidRootPart
            if isVisible(targetPart) and isModelInReticle(pl.Character) then
                local dist = (rootPos - targetPart.Position).Magnitude
                table.insert(targets,{model = pl.Character, distance = dist})
            end
        end
    end
    table.sort(targets,function(a,b) return a.distance < b.distance end)
    return targets
end

-- AUTO TARGET NEXT
local function autoTargetNext()
    local targets = getTargetsByDistance()
    if #targets == 0 then
        locked = false
        lockedCharacter = nil
        clearHighlight()
        return
    end
    if currentIndex > #targets then currentIndex = 1 end
    lockedCharacter = targets[currentIndex].model
    locked = true
    setHighlight(lockedCharacter)
    currentIndex = currentIndex + 1
end

-- START CAMLOCK
function startCamLock()
    if not screenGui then createPanel(); createReticle() end
    locked = false
    lockedCharacter = nil
    lockConn = RunService.RenderStepped:Connect(function(dt)
        if not getgenv().CamLockEnabled then return end
        if locked and lockedCharacter and lockedCharacter.PrimaryPart then
            local targetPos = lockedCharacter:FindFirstChild("Head") and (lockedCharacter.Head.Position + Vector3.new(0,0.25,0)) or (lockedCharacter.PrimaryPart.Position + Vector3.new(0,AIM_HEIGHT_OFFSET,0))
            local camPos = Camera.CFrame.Position
            Camera.CFrame = Camera.CFrame:Lerp(CFrame.new(camPos,targetPos), math.clamp(LOCK_SMOOTHNESS*dt,0,1))
            Camera.CameraType = Enum.CameraType.Custom
            if not isVisible(lockedCharacter:FindFirstChild("Head") or lockedCharacter.PrimaryPart) then
                autoTargetNext()
            end
        else
            autoTargetNext()
        end
    end)
end

-- STOP CAMLOCK
function stopCamLock()
    locked = false
    lockedCharacter = nil
    if lockConn then lockConn:Disconnect() lockConn = nil end
    clearHighlight()
    if screenGui then
        screenGui:Destroy()
        screenGui = nil
    end
end

-- MANUAL UNLOCK / TOGGLE
UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
        if locked then stopCamLock() else autoTargetNext() end
    elseif input.UserInputType == Enum.UserInputType.Keyboard then
        if input.KeyCode == Enum.KeyCode.Q then
            getgenv().CamLockEnabled = not getgenv().CamLockEnabled
            if getgenv().CamLockEnabled then startCamLock() else stopCamLock() end
        end
    end
end)

-- CLEANUP ON RESPAWN
LocalPlayer.CharacterRemoving:Connect(function()
    stopCamLock()
end)