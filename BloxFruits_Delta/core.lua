--[[
    COKEHUB // BLOX FRUITS — CORE MODULE
    Game logic only. Data comes from data.lua and the panel comes from ui.lua.

    Start:
        local Core = loadstring(readfile('BloxFruits/core.lua'))()
        local runtime = Core.Start(Data, UI, Platform)

    The loader calls Start. Nothing here constructs large UI trees.
]]

local Core = {}
local unpackArgs = table.unpack or unpack

local function V3(x, y, z)
    return Vector3.new(x, y, z)
end

local function ClearTable(target)
    for key in pairs(target) do
        target[key] = nil
    end
end

local function Clamp(value, minValue, maxValue)
    if value < minValue then return minValue end
    if value > maxValue then return maxValue end
    return value
end

local function Contains(list, value)
    for _, item in ipairs(list) do
        if item == value then
            return true
        end
    end
    return false
end

local function MergeLoaded(target, source, reference)
    if type(source) ~= 'table' then
        return
    end
    for key, value in pairs(source) do
        local ref = nil
        if reference ~= nil then
            ref = reference[key]
        end
        if type(ref) == 'table' and type(value) == 'table' then
            if type(target[key]) ~= 'table' then
                target[key] = {}
            end
            MergeLoaded(target[key], value, ref)
        elseif ref ~= nil and type(value) == type(ref) then
            target[key] = value
        end
    end
end

function Core.Start(data, ui, platform, overrides)
    if type(data) ~= 'table' then
        error('Core.Start needs data.lua')
    end
    if type(ui) ~= 'table' then
        error('Core.Start needs ui.lua')
    end

    local Env = (getgenv and getgenv()) or _G
    if Env.__BloxFruitsCleanup then
        pcall(Env.__BloxFruitsCleanup)
    end

    local Players            = game:GetService('Players')
    local LocalPlayer        = Players.LocalPlayer
    local PlayerGui          = LocalPlayer:WaitForChild('PlayerGui')
    local ReplicatedStorage  = game:GetService('ReplicatedStorage')
    local Workspace          = game:GetService('Workspace')
    local RunService         = game:GetService('RunService')
    local UserInputService   = game:GetService('UserInputService')
    local TweenService       = game:GetService('TweenService')
    local HttpService        = game:GetService('HttpService')
    local TeleportService    = game:GetService('TeleportService')
    local StarterGui         = game:GetService('StarterGui')
    local VirtualInputManager = game:GetService('VirtualInputManager')
    local VirtualUser        = game:GetService('VirtualUser')

    local RawPlatform = platform and platform.RawPlatform or tostring(UserInputService:GetPlatform())
    local IsIOS = RawPlatform:find('IOS') ~= nil or RawPlatform:find('iOS') ~= nil
    local IsAndroid = RawPlatform:find('Android') ~= nil
    if platform and platform.IsIOS then IsIOS = true end
    if platform and platform.IsAndroid then IsAndroid = true end
    if Env.IsIOS or Env.isios or Env.DeltaIOS then IsIOS = true end
    if Env.IsAndroid or Env.isandroid or Env.DeltaAndroid then IsAndroid = true end
    local IsMobile = IsIOS or IsAndroid or (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
    local PlatformName = IsIOS and 'iOS' or (IsAndroid and 'Android' or 'PC')

    local function DetectExecutor()
        if type(identifyexecutor) == 'function' then
            local ok, name = pcall(identifyexecutor)
            if ok and type(name) == 'string' and name ~= '' then
                return name
            end
        end
        if Env.delta or Env.Delta or Env.deltaexecutor then
            return 'Delta'
        end
        return IsMobile and 'Mobile Executor' or 'PC Executor'
    end

    local ExecutorName = DetectExecutor()
    local PlatformTag = ExecutorName .. ' // ' .. PlatformName
    local GUI_NAME = 'CokehubBloxFruitsPanel'
    local CONFIG_FILE = 'cokehub_bloxfruits_config.json'

    local Connections = {}
    local Highlights = {}
    local StatusLabelText = 'Status: booting'
    local CurrentTween = nil
    local TravelCarrier = nil
    local TravelCarrierConnection = nil
    local TravelActive = false
    local Stopping = false
    local Hopping = false
    local Busy = false
    local LastEnemySeen = os.clock()
    local LastHop = 0
    local LastNotify = 0
    local HopAttempts = 0
    local ActiveQuestKey = nil
    local QuestStage = 'npc'
    local QuestDiagnostic = ''
    local LastQuestAction = 'boot'
    local LastQuestActionAt = os.clock()
    local LastQuestRequest = -1e9
    local LastAbandonRequest = -1e9
    local LastStartRequest = -1e9
    local LastScanPush = 0
    local SubmergedTraveling = false
    local SubmergedTraveled = false
    local UIHandle = nil

    local function Connect(signal, fn)
        local ok, conn = pcall(function()
            return signal:Connect(fn)
        end)
        if ok and conn then
            table.insert(Connections, conn)
        end
        return conn
    end

    local function DisconnectAll()
        for _, conn in ipairs(Connections) do
            pcall(function() conn:Disconnect() end)
        end
        ClearTable(Connections)
    end

    local function SetQuestAction(text)
        local detail = tostring(text)
        if QuestDiagnostic ~= '' then
            detail = QuestDiagnostic .. ' | ' .. detail
        end
        LastQuestAction = detail
        LastQuestActionAt = os.clock()
    end

    local function Notify(text)
        local now = os.clock()
        if now - LastNotify < 0.12 then
            return
        end
        LastNotify = now
        print('[COKEHUB//BF] ' .. tostring(text))
        pcall(function()
            StarterGui:SetCore('SendNotification', {
                Title = 'COKEHUB // BLOX FRUITS',
                Text = tostring(text),
                Duration = 3,
            })
        end)
    end

    local DefaultConfig = {
        Master = true,
        AutoFarm = true,
        AutoQuest = true,
        AutoStats = false,
        AutoBoss = false,
        AutoChest = false,
        AutoFruit = false,
        AutoStoreFruit = true,
        AutoRedeemCodes = true,
        AutoHop = false,
        HopOnEmpty = true,
        AutoRecover = true,
        AntiAFK = true,
        InfiniteJump = false,
        NoClip = false,
        Hotkeys = true,
        FastAttack = true,
        AttackDistance = 65,
        FastAttackCooldown = 0.01,
        FastAttackDelay = 0,
        ESP = false,
        ESPPlayers = true,
        ESPEnemies = true,
        ESPFruits = true,
        ESPChests = true,
        WeaponType = 'Melee',
        SelectedMonster = 'Auto',
        BossName = 'Any Boss',
        StatPriority = { 'Melee', 'Defense', 'Devil Fruit', 'Sword', 'Gun' },
        StatPointsPerTick = 3,
        TweenSpeed = 220,
        MaxTweenTime = 7,
        LoopWait = 0.12,
        FarmDistance = 7,
        KillRadius = 45,
        WalkSpeed = 16,
        JumpPower = 50,
        TravelCarrier = true,
        CartoonTeleport = false,
        HopDelay = 10,
        MaxHopAttempts = 8,
        Theme = 'Anime',
    }

    local Config = {}
    for key, value in pairs(DefaultConfig) do
        Config[key] = value
    end
    if type(overrides) == 'table' then
        MergeLoaded(Config, overrides, DefaultConfig)
    end

    local function ConfigPayload()
        local flat = {}
        for key, value in pairs(Config) do
            flat[key] = value
        end
        return flat
    end

    local function EncodeConfig()
        local ok, encoded = pcall(function()
            return HttpService:JSONEncode(ConfigPayload())
        end)
        if ok and type(encoded) == 'string' then
            return encoded
        end
        return nil
    end

    local function SaveConfig()
        local encoded = EncodeConfig()
        if not encoded then
            return false
        end
        if type(writefile) == 'function' then
            local ok = pcall(writefile, CONFIG_FILE, encoded)
            if ok then
                return true
            end
        end
        Env.__BloxFruitsConfigMemory = encoded
        return true
    end

    local function LoadConfig()
        local body = nil
        if type(readfile) == 'function' then
            local ok, fileBody = pcall(readfile, CONFIG_FILE)
            if ok and type(fileBody) == 'string' then
                body = fileBody
            end
        end
        if not body and type(Env.__BloxFruitsConfigMemory) == 'string' then
            body = Env.__BloxFruitsConfigMemory
        end
        if not body then
            return false
        end
        local ok, decoded = pcall(function()
            return HttpService:JSONDecode(body)
        end)
        if ok and type(decoded) == 'table' then
            MergeLoaded(Config, decoded, DefaultConfig)
            return true
        end
        return false
    end

    LoadConfig()

    local function ApplyBootDefaults()
        if not overrides or overrides.Master == nil then Config.Master = true end
        if not overrides or overrides.AutoFarm == nil then Config.AutoFarm = true end
        if not overrides or overrides.AutoQuest == nil then Config.AutoQuest = true end
    end

    ApplyBootDefaults()

    local QUEST_TABLE = data.QUEST_TABLE or {}
    local BOSS_TABLE = data.BOSS_TABLE or {}
    local ENTRANCES = data.ENTRANCES or {}
    local REDEEM_CODES = data.REDEEM_CODES or {}

    local RemotesFolder = ReplicatedStorage:FindFirstChild('Remotes')
    local CommF_ = RemotesFolder and RemotesFolder:FindFirstChild('CommF_')
    local StatsRemote = RemotesFolder and RemotesFolder:FindFirstChild('Stats')

    local function FindRemoteByName(name)
        local remotes = ReplicatedStorage:FindFirstChild('Remotes')
        local direct = remotes and remotes:FindFirstChild(name)
            or ReplicatedStorage:FindFirstChild(name)
        if direct then
            return direct
        end
        local ok, descendants = pcall(function()
            return ReplicatedStorage:GetDescendants()
        end)
        if not ok or not descendants then
            return nil
        end
        local scanned = 0
        for _, instance in ipairs(descendants) do
            scanned = scanned + 1
            if scanned > 320 then
                break
            end
            if instance.Name == name then
                return instance
            end
        end
        return nil
    end

    local function RefreshRemotes()
        RemotesFolder = ReplicatedStorage:FindFirstChild('Remotes')
        CommF_ = FindRemoteByName('CommF_')
        StatsRemote = FindRemoteByName('Stats')
        if CommF_ and RemotesFolder and CommF_.Parent ~= RemotesFolder then
            RemotesFolder = CommF_.Parent
        end
        return CommF_ ~= nil
    end

    local function Comm(method, ...)
        if not RefreshRemotes() then
            return false, 'CommF_ is not available'
        end
        local args = { ... }
        local ok, result = pcall(function()
            return CommF_:InvokeServer(method, unpackArgs(args, 1, #args))
        end)
        if not ok then
            return false, result
        end
        return true, result
    end

    local function Character()
        return LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait()
    end

    local function RootPart()
        local char = LocalPlayer.Character
        if not char then return nil end
        return char:FindFirstChild('HumanoidRootPart')
    end

    local function Humanoid()
        local char = LocalPlayer.Character
        if not char then return nil end
        return char:FindFirstChildOfClass('Humanoid')
    end

    local function CharacterAlive()
        local root = RootPart()
        local hum = Humanoid()
        return root ~= nil and hum ~= nil and hum.Health > 0
    end

    local function DistanceTo(position)
        local root = RootPart()
        if not root or not position then
            return math.huge
        end
        return (root.Position - position).Magnitude
    end

    local function GetDataValue(name, fallback)
        local dataFolder = LocalPlayer:FindFirstChild('Data')
        local value = dataFolder and dataFolder:FindFirstChild(name)
        if value and value.Value ~= nil then
            return value.Value
        end
        return fallback or 0
    end

    local function GetLevel()
        return tonumber(GetDataValue('Level', 0)) or 0
    end

    local function GetBeli()
        return tonumber(GetDataValue('Beli', 0)) or 0
    end

    local function GetFragments()
        return tonumber(GetDataValue('Fragments', 0)) or 0
    end

    local function GetStatPoints()
        return tonumber(GetDataValue('StatPoint', 0)) or 0
    end

    local SEA_BY_PLACE = {
        [2753915549] = 1,
        [85211729168715] = 1,
        [4442272183] = 2,
        [79091703265657] = 2,
        [7449423635] = 3,
        [100117331123089] = 3,
    }

    local function GetSea()
        local fromPlace = SEA_BY_PLACE[game.PlaceId]
        if fromPlace then
            return fromPlace
        end
        local ok, result = pcall(function()
            local world = Workspace:FindFirstChild('_WorldOrigin')
            local locations = world and world:FindFirstChild('Locations')
            if not locations then
                return nil
            end
            if locations:FindFirstChild('Shells Town') or locations:FindFirstChild('Jungle')
                or locations:FindFirstChild('Middle Town') or locations:FindFirstChild('Pirate Village')
                or locations:FindFirstChild('Marine Fortress') or locations:FindFirstChild('Skylands') then
                return 1
            end
            if locations:FindFirstChild('Kingdom of Rose') or locations:FindFirstChild('Green Zone')
                or locations:FindFirstChild('Snow Mountain') or locations:FindFirstChild('Hotel') then
                return 2
            end
            if locations:FindFirstChild('Pirate Port') or locations:FindFirstChild('Mansion')
                or locations:FindFirstChild('Tiki Island') or locations:FindFirstChild('Cake Kingdom') then
                return 3
            end
            return nil
        end)
        if ok and result then
            return result
        end
        local level = GetLevel()
        if level <= 700 then return 1 end
        if level <= 1500 then return 2 end
        return 3
    end

    local function GetTeamName()
        local team = LocalPlayer:FindFirstChild('Team')
        if not team then
            return 'pirates'
        end
        local value = team.Value
        if value and type(value) == 'userdata' then
            local ok, name = pcall(function() return value.Name end)
            if ok and type(name) == 'string' and name ~= '' then
                return string.lower(name)
            end
        end
        if value ~= nil and tostring(value) ~= '' then
            return string.lower(tostring(value))
        end
        return string.lower(tostring(team.Name))
    end

    local function TeamMatches(quest)
        if not quest.team then
            return true
        end
        local team = GetTeamName()
        if string.find(team, 'marine', 1, true) then
            return quest.team == 'Marines'
        end
        return quest.team == 'Pirates'
    end

    local function FindQuest(level, sea)
        local fallback = nil
        for _, entry in ipairs(QUEST_TABLE) do
            if entry.s == sea and TeamMatches(entry) then
                fallback = fallback or entry
                if level <= entry.m then
                    return entry
                end
            end
        end
        return fallback or QUEST_TABLE[#QUEST_TABLE]
    end

    local function FindChildByNames(instance, names)
        if not instance then
            return nil
        end
        for _, name in ipairs(names) do
            local child = instance:FindFirstChild(name)
            if child then
                return child
            end
        end
        return nil
    end

    local function FindDescendantByNames(instance, names, limit)
        if not instance then
            return nil
        end
        local cap = limit or 180
        local scanned = 0
        local stack = { instance }
        while #stack > 0 and scanned < cap do
            local current = table.remove(stack)
            for _, name in ipairs(names) do
                if current.Name == name then
                    return current
                end
            end
            local ok, children = pcall(function() return current:GetChildren() end)
            if ok and children then
                for _, child in ipairs(children) do
                    scanned = scanned + 1
                    if scanned > cap then break end
                    table.insert(stack, child)
                end
            end
        end
        return nil
    end

    local function QuestGui()
        local playerGui = LocalPlayer:FindFirstChild('PlayerGui')
        if not playerGui then
            return nil, 'PlayerGui missing'
        end
        local main = playerGui:FindFirstChild('Main')
        local candidates = {
            { main and main:FindFirstChild('Quest'), 'Main.Quest' },
            { playerGui:FindFirstChild('Quest'), 'PlayerGui.Quest' },
            { playerGui:FindFirstChild('QuestGui'), 'PlayerGui.QuestGui' },
            { main and main:FindFirstChild('QuestGui'), 'Main.QuestGui' },
        }
        for _, entry in ipairs(candidates) do
            if entry[1] then
                return entry[1], entry[2]
            end
        end
        local found = FindDescendantByNames(main or playerGui, { 'Quest', 'QuestGui' }, 220)
        if found then
            return found, 'descendant:' .. tostring(found.Name)
        end
        return nil, 'quest GUI not found'
    end

    local function QuestState(questGui)
        local visible = false
        local title = ''
        local source = 'none'
        if not questGui then
            return visible, title, source
        end
        pcall(function()
            if questGui.Visible ~= nil then
                visible = questGui.Visible == true
            elseif questGui.Enabled ~= nil then
                visible = questGui.Enabled == true
            end
        end)
        local container = FindChildByNames(questGui, { 'Container' })
        if container then
            pcall(function()
                if container.Visible == false then
                    visible = false
                end
            end)
        end
        local questTitle = FindChildByNames(container or questGui, { 'QuestTitle' })
        local titleLabel = FindChildByNames(questTitle or container or questGui, { 'Title', 'TextLabel' })
        if not titleLabel or titleLabel.Text == nil then
            titleLabel = FindDescendantByNames(questTitle or container or questGui, { 'Title' }, 60)
        end
        if titleLabel then
            pcall(function()
                title = tostring(titleLabel.Text or '')
                source = titleLabel.GetFullName and tostring(titleLabel:GetFullName()) or 'title'
            end)
        end
        return visible, title, source
    end

    local function QuestMatches(quest, title)
        if not quest or type(title) ~= 'string' or title == '' then
            return false
        end
        local normalizedTitle = title:gsub('%s*%b()%s*', ' '):gsub('%s+', ' ')
        local candidates = { quest.mon, quest.n, quest.m }
        for _, name in ipairs(candidates) do
            if type(name) == 'string' and name ~= '' then
                local wanted = name:gsub('%s*%[Lv%.%s*%d+%]%s*$', '')
                if string.find(normalizedTitle, wanted, 1, true) then
                    return true
                end
                if wanted:sub(-1) == 's' and string.find(normalizedTitle, wanted:sub(1, -2), 1, true) then
                    return true
                end
            end
        end
        return false
    end

    local SUBMERGED_NPC_POSITION = V3(-16269.1016, 29.5177539, 1372.3204)
    local SUBMERGED_ISLAND_X = 11520.8017578125
    local SUBMERGED_ISLAND_Z = 9829.513671875

    local function IsInSubmerged()
        local root = RootPart()
        if not root then
            return false
        end
        local dx = root.Position.X - SUBMERGED_ISLAND_X
        local dz = root.Position.Z - SUBMERGED_ISLAND_Z
        return math.sqrt(dx * dx + dz * dz) < 2000
    end

    local function SubmarineRemote()
        local candidates = {
            ReplicatedStorage:FindFirstChild('Remotes'),
            ReplicatedStorage:FindFirstChild('Modules'),
        }
        for _, folder in ipairs(candidates) do
            if folder then
                local direct = folder:FindFirstChild('RFSubmarineWorkerSpeak')
                if direct then
                    return direct
                end
                local net = folder:FindFirstChild('Net')
                if net then
                    local nested = net:FindFirstChild('RFSubmarineWorkerSpeak')
                    if nested then
                        return nested
                    end
                end
            end
        end
        return nil
    end

    local function InstancePosition(instance)
        if not instance then
            return nil
        end
        if instance:IsA('BasePart') then
            return instance.Position
        end
        local part = instance:FindFirstChild('HumanoidRootPart')
            or instance:FindFirstChildOfClass('BasePart')
            or (type(instance.GetModelCFrame) == 'function' and select(2, pcall(function()
                return instance:GetModelCFrame()
            end)) or nil)
        if part and part.Position then
            return part.Position
        end
        if part and part.Position == nil and part.CFrame then
            return part.CFrame.Position
        end
        return nil
    end

    local function QuestNpcPosition(quest)
        local fallback = quest and quest.npc or nil
        local npcs = Workspace:FindFirstChild('NPCs')
        if not npcs or not fallback then
            return fallback
        end
        local best = nil
        local bestDistance = math.huge
        local scanned = 0
        for _, npc in ipairs(npcs:GetChildren()) do
            scanned = scanned + 1
            if scanned > 500 then
                break
            end
            local position = InstancePosition(npc)
            if position then
                local distance = (position - fallback).Magnitude
                local nameMatch = quest and quest.n and string.find(npc.Name, quest.n, 1, true) ~= nil
                if nameMatch then
                    return position
                end
                if distance < bestDistance and distance < 120 then
                    bestDistance = distance
                    best = position
                end
            end
        end
        return best or fallback
    end

    local function DeactivateTravelCarrier()
        TravelActive = false
        local root = RootPart()
        if TravelCarrier and root and TravelCarrier.Parent then
            pcall(function() TravelCarrier.CFrame = root.CFrame end)
        end
    end

    local function StopTween()
        if CurrentTween then
            pcall(function() CurrentTween:Cancel() end)
            CurrentTween = nil
        end
        DeactivateTravelCarrier()
    end

    local function DestroyTravelCarrier()
        DeactivateTravelCarrier()
        if TravelCarrierConnection then
            pcall(function() TravelCarrierConnection:Disconnect() end)
            TravelCarrierConnection = nil
        end
        if TravelCarrier then
            pcall(function() TravelCarrier:Destroy() end)
            TravelCarrier = nil
        end
    end

    local function EnsureTravelCarrier()
        if Config.TravelCarrier == false then
            return nil
        end
        if TravelCarrier and TravelCarrier.Parent then
            return TravelCarrier
        end
        local ok, part = pcall(function()
            local carrier = Instance.new('Part')
            carrier.Name = 'COKEHUB_BF_TRAVEL'
            carrier.Size = Vector3.new(1, 1, 1)
            carrier.Anchored = true
            carrier.CanCollide = false
            carrier.CanTouch = false
            carrier.Transparency = 1
            carrier.CFrame = CFrame.new(0, 0, 0)
            carrier.Parent = Workspace
            return carrier
        end)
        if not ok or not part then
            SetQuestAction('Travel carrier blocked: ' .. tostring(part))
            return nil
        end
        TravelCarrier = part
        if not TravelCarrierConnection then
            TravelCarrierConnection = Connect(RunService.Heartbeat, function()
                local root = RootPart()
                if not root or not TravelCarrier or not TravelCarrier.Parent then
                    return
                end
                if not TravelActive then
                    if (root.Position - TravelCarrier.Position).Magnitude > 400 then
                        pcall(function() TravelCarrier.CFrame = root.CFrame end)
                    end
                    return
                end
                pcall(function()
                    root.Anchored = false
                    if root.AssemblyLinearVelocity then
                        root.AssemblyLinearVelocity = V3(0, 0, 0)
                    end
                    root.CFrame = TravelCarrier.CFrame
                end)
            end)
        end
        return TravelCarrier
    end

    local function RequestEntranceNear(position)
        if not RefreshRemotes() or not position then
            return false
        end
        local best = nil
        local bestDistance = math.huge
        for _, entrance in ipairs(ENTRANCES) do
            local distance = (entrance - position).Magnitude
            if distance < bestDistance then
                bestDistance = distance
                best = entrance
            end
        end
        if not best then
            return false
        end
        local ok = Comm('requestEntrance', best)
        return ok
    end

    local function TweenToCF(targetCF, offsetY)
        if Stopping or not CharacterAlive() or not targetCF then
            return false
        end
        StopTween()
        local offset = offsetY or 3
        local goalPosition = targetCF.Position + Vector3.new(0, offset, 0)
        local lookAt = Vector3.new(targetCF.Position.X, goalPosition.Y, targetCF.Position.Z)
        local goal = CFrame.new(goalPosition, lookAt)
        local root = RootPart()
        local distance = (root.Position - goalPosition).Magnitude
        SetQuestAction(string.format('Tween %.1f carrier=%s', distance, Config.TravelCarrier and 'on' or 'off'))
        if Config.CartoonTeleport then
            pcall(function()
                root.Anchored = false
                root.CFrame = goal
            end)
            return true
        end
        local carrier = EnsureTravelCarrier()
        if carrier then
            pcall(function() carrier.CFrame = root.CFrame end)
            TravelActive = true
        end
        local duration = Clamp(distance / math.max(Config.TweenSpeed, 1), 0.12, math.max(Config.MaxTweenTime, 0.2))
        local info = TweenInfo.new(duration, Enum.EasingStyle.Linear, Enum.EasingDirection.Out)
        local target = carrier or root
        local ok, tween = pcall(function()
            return TweenService:Create(target, info, { CFrame = goal })
        end)
        if not ok or not tween then
            DeactivateTravelCarrier()
            return false
        end
        CurrentTween = tween
        pcall(function()
            tween.Completed:Once(function()
                if CurrentTween == tween then
                    CurrentTween = nil
                    DeactivateTravelCarrier()
                end
            end)
        end)
        pcall(function() tween:Play() end)
        return true
    end

    local function TweenToPosition(position, offsetY)
        if not position then
            return false
        end
        return TweenToCF(CFrame.new(position), offsetY)
    end

    local function SafeTeleport(position, offsetY)
        if not CharacterAlive() or not position then
            return false
        end
        StopTween()
        local root = RootPart()
        local offset = offsetY or 3
        local goal = CFrame.new(position + Vector3.new(0, offset, 0))
        local carrier = EnsureTravelCarrier()
        if carrier then
            pcall(function() carrier.CFrame = goal end)
        end
        local ok = pcall(function()
            root.Anchored = false
            root.CFrame = goal
        end)
        return ok
    end

    local function SmartGoTo(position, offsetY)
        if not position then
            return false
        end
        if DistanceTo(position) > 650 then
            return SafeTeleport(position, offsetY)
        end
        return TweenToPosition(position, offsetY)
    end

    local function GoToExact(position, tolerance, offsetY)
        if not position then
            return false
        end
        local limit = tolerance or 5
        for _ = 1, 40 do
            if not CharacterAlive() then
                return false
            end
            local distance = DistanceTo(position)
            SetQuestAction(string.format('GoTo dist %.1f limit %.1f', distance, limit))
            if distance <= limit then
                StopTween()
                return true
            end
            if distance > 650 then
                SafeTeleport(position, offsetY)
            else
                TweenToPosition(position, offsetY)
            end
            task.wait(0.1)
        end
        if DistanceTo(position) <= limit then
            StopTween()
            return true
        end
        return false
    end

    local function EnsureSubmerged(level, sea)
        if level < 2600 or sea ~= 3 or SubmergedTraveled or SubmergedTraveling or IsInSubmerged() then
            return false
        end
        SubmergedTraveling = true
        if GoToExact(SUBMERGED_NPC_POSITION, 5, 2) then
            task.wait(0.5)
            if DistanceTo(SUBMERGED_NPC_POSITION) <= 5 then
                local remote = SubmarineRemote()
                if remote then
                    pcall(function()
                        remote:InvokeServer('TravelToSubmergedIsland')
                    end)
                end
            end
            for _ = 1, 100 do
                if IsInSubmerged() then
                    break
                end
                task.wait(0.1)
            end
            if IsInSubmerged() then
                SubmergedTraveled = true
                Notify('Submerged island reached')
            end
        end
        SubmergedTraveling = false
        return SubmergedTraveled
    end

    local ALLOWED_TOOL_TIPS = {
        ['Melee'] = true,
        ['Sword'] = true,
        ['Gun'] = true,
        ['Blox Fruit'] = true,
        [''] = true,
    }

    local function ToolTipOf(tool)
        if not tool then
            return ''
        end
        local tip = tostring(tool.ToolTip or '')
        if tip == '' then
            local char = LocalPlayer.Character
            local equipped = char and char:FindFirstChild('EquippedWeapon')
            local value = equipped and equipped.Value
            if value and value.ToolTip then
                tip = tostring(value.ToolTip)
            end
        end
        return tip
    end

    local function EquipWeapon()
        if not CharacterAlive() then
            return false
        end
        local desired = Config.WeaponType
        local char = LocalPlayer.Character
        local backpack = LocalPlayer:FindFirstChild('Backpack')
        local current = char:FindFirstChildOfClass('Tool')

        if current then
            local currentTip = ToolTipOf(current)
            if currentTip == desired or ALLOWED_TOOL_TIPS[currentTip] then
                return true
            end
        end

        local function pick(container)
            if not container then
                return nil
            end
            local fallback = nil
            for _, tool in ipairs(container:GetChildren()) do
                if tool:IsA('Tool') then
                    local tip = ToolTipOf(tool)
                    if tip == desired then
                        return tool
                    end
                    if not fallback and ALLOWED_TOOL_TIPS[tip] then
                        fallback = tool
                    end
                end
            end
            return fallback
        end

        local tool = pick(backpack) or pick(char)
        if not tool then
            return false
        end
        local hum = Humanoid()
        local ok = pcall(function() hum:EquipTool(tool) end)
        if not ok then
            return false
        end
        return char:FindFirstChildOfClass('Tool') ~= nil
    end

    local Combat = {
        RegisterAttack = nil,
        RegisterHit = nil,
        ShootGun = nil,
        Debounce = 0,
        Combo = 0,
        ComboDebounce = 0,
        ShootDebounce = 0,
        LastHitCount = 0,
    }

    local function Now()
        if type(tick) == 'function' then
            return tick()
        end
        return os.clock()
    end

    local function RefreshCombatRemotes()
        local modules = ReplicatedStorage:FindFirstChild('Modules')
        if not modules then
            pcall(function()
                modules = ReplicatedStorage:WaitForChild('Modules', 1)
            end)
        end
        local net = modules and modules:FindFirstChild('Net')
        if not net and modules then
            pcall(function()
                net = modules:WaitForChild('Net', 1)
            end)
        end
        if not net then
            net = FindDescendantByNames(ReplicatedStorage, { 'Net' }, 240)
        end
        if not net then
            return false
        end
        local function remote(name)
            local found = net:FindFirstChild(name)
            if not found then
                pcall(function()
                    found = net:WaitForChild(name, 1)
                end)
            end
            if not found then
                found = FindDescendantByNames(ReplicatedStorage, { name }, 320)
            end
            return found
        end
        Combat.RegisterAttack = remote('RE/RegisterAttack') or Combat.RegisterAttack
        Combat.RegisterHit = remote('RE/RegisterHit') or Combat.RegisterHit
        Combat.ShootGun = remote('RE/ShootGunEvent') or Combat.ShootGun
        return Combat.RegisterAttack ~= nil and Combat.RegisterHit ~= nil
    end

    local function ClickBurst(count)
        if not VirtualInputManager then
            return
        end
        for _ = 1, (count or 2) do
            pcall(function()
                VirtualInputManager:SendMouseButtonEvent(0, 0, 0, true, game, 1)
                VirtualInputManager:SendMouseButtonEvent(0, 0, 0, false, game, 1)
            end)
            task.wait(0.035)
        end
    end

    local function AttackBurst()
        EquipWeapon()
        ClickBurst(2)
    end

    local function NormalizeCombatName(name)
        local raw = tostring(name or '')
        return raw:gsub('%s*%[Lv%.%s*%d+%]%s*$', '')
    end

    local function CollectHits(distance, allowPlayers, preferredName)
        local root = RootPart()
        if not root then
            return nil, {}
        end
        local primary = nil
        local hits = {}
        local wanted = NormalizeCombatName(preferredName)
        local folders = { Workspace:FindFirstChild('Enemies') }
        if allowPlayers then
            table.insert(folders, Workspace:FindFirstChild('Characters'))
        end
        local scanLimit = 0
        for _, folder in ipairs(folders) do
            if folder then
                for _, enemy in ipairs(folder:GetChildren()) do
                    scanLimit = scanLimit + 1
                    if scanLimit > 500 then
                        break
                    end
                    if enemy ~= LocalPlayer.Character
                        and (wanted == '' or NormalizeCombatName(enemy.Name) == wanted) then
                        local humanoid = enemy:FindFirstChildOfClass('Humanoid')
                            or enemy:FindFirstChild('Humanoid')
                        local part = enemy:FindFirstChild('HumanoidRootPart')
                            or enemy:FindFirstChildOfClass('BasePart')
                        if humanoid and humanoid.Health > 0 and part and part.Position then
                            local targetDistance = (part.Position - root.Position).Magnitude
                            if targetDistance <= distance then
                                if not primary then
                                    primary = enemy:FindFirstChild('Head') or part
                                end
                                table.insert(hits, { enemy, part })
                            end
                        end
                    end
                end
            end
            if scanLimit > 500 then
                break
            end
        end
        Combat.LastHitCount = #hits
        return primary, hits
    end

    local function DirectionFromRoot(position)
        local root = RootPart()
        if not root or not position then
            return Vector3.new(0, 0, -1)
        end
        local delta = position - root.Position
        local magnitude = delta.Magnitude
        if magnitude <= 0.001 then
            return Vector3.new(0, 0, -1)
        end
        return delta * (1 / magnitude)
    end

    local function CombatBlocked(tip)
        local char = LocalPlayer.Character
        if not char then
            return true
        end
        local humanoid = Humanoid()
        if humanoid and humanoid.Sit and tip ~= 'Gun' then
            return true
        end
        local stun = char:FindFirstChild('Stun')
        if stun and tonumber(stun.Value or 0) > 0 then
            return true
        end
        local busy = char:FindFirstChild('Busy')
        if busy and (busy.Value == true or tonumber(busy.Value or 0) > 0) then
            return true
        end
        return false
    end

    local function FireBladeAttack(primary, hits)
        RefreshCombatRemotes()
        if not Combat.RegisterAttack or not Combat.RegisterHit then
            ClickBurst(2)
            return false
        end
        if not primary or #hits == 0 then
            return false
        end
        local delay = tonumber(Config.FastAttackDelay) or 0
        pcall(function()
            Combat.RegisterAttack:FireServer(delay)
        end)
        local args = { [1] = primary, [2] = {} }
        for index, hit in ipairs(hits) do
            args[2][index] = { hit[1], hit[2] }
        end
        pcall(function()
            Combat.RegisterHit:FireServer(unpackArgs(args, 1, 2))
        end)
        return true
    end

    local function FireGunAttack(tool, primary, hits)
        if not primary then
            return false
        end
        pcall(function()
            tool:SetAttribute('LocalTotalShots', (tool:GetAttribute('LocalTotalShots') or 0) + 1)
        end)
        RefreshCombatRemotes()
        if Combat.ShootGun then
            local shots = 0
            for _, hit in ipairs(hits) do
                local part = hit[2]
                if part and shots < 4 then
                    pcall(function()
                        Combat.ShootGun:FireServer(part.Position, { [1] = part })
                    end)
                    shots = shots + 1
                end
            end
            if shots == 0 then
                pcall(function()
                    Combat.ShootGun:FireServer(primary.Position, { [1] = primary })
                end)
            end
        end
        local remoteEvent = tool:FindFirstChild('RemoteEvent')
        if remoteEvent then
            pcall(function()
                remoteEvent:FireServer('TAP', primary.Position)
            end)
        end
        ClickBurst(1)
        return Combat.ShootGun ~= nil or remoteEvent ~= nil
    end

    local function AutoClick(preferredName)
        if not CharacterAlive() or not Config.FastAttack then
            return
        end
        if not EquipWeapon() then
            return
        end
        local char = LocalPlayer.Character
        local tool = char:FindFirstChildOfClass('Tool')
        if not tool then
            return
        end
        local tip = ToolTipOf(tool)
        if CombatBlocked(tip) then
            return
        end
        local now = Now()
        if now - Combat.Debounce < math.max(Config.FastAttackCooldown or 0, 0) then
            return
        end
        local distance = math.max(tonumber(Config.AttackDistance) or 65, 1)
        local primary, hits = CollectHits(distance, preferredName == nil, preferredName)
        if not primary or #hits == 0 then
            return
        end

        if tip == 'Blox Fruit' then
            local leftClick = tool:FindFirstChild('LeftClickRemote')
            if leftClick then
                Combat.Combo = (now - Combat.ComboDebounce) <= 0.3 and Combat.Combo or 0
                Combat.Combo = Combat.Combo >= 4 and 1 or Combat.Combo + 1
                Combat.ComboDebounce = now
                pcall(function()
                    leftClick:FireServer(DirectionFromRoot(primary.Position), Combat.Combo)
                end)
                Combat.Debounce = now
                return
            end
            FireBladeAttack(primary, hits)
            Combat.Debounce = now
            ClickBurst(1)
            return
        end

        if tip == 'Gun' then
            if FireGunAttack(tool, primary, hits) then
                Combat.Debounce = now
            end
            return
        end

        if tip == 'Melee' or tip == 'Sword' or tip == '' then
            if FireBladeAttack(primary, hits) then
                Combat.Debounce = now
                ClickBurst(1)
            end
        end
    end

    local function ClearNoClip()
        if not CharacterAlive() then
            return
        end
        for _, part in ipairs(LocalPlayer.Character:GetDescendants()) do
            if part:IsA('BasePart') then
                pcall(function() part.CanCollide = true end)
            end
        end
    end

    local function ApplyNoClip()
        if not CharacterAlive() then
            return
        end
        for _, part in ipairs(LocalPlayer.Character:GetDescendants()) do
            if part:IsA('BasePart') then
                pcall(function() part.CanCollide = false end)
            end
        end
    end

    local function GetInstanceCFrame(instance)
        if not instance then
            return nil
        end
        if instance:IsA('Model') then
            local ok, cf = pcall(function() return instance:GetModelCFrame() end)
            if ok then
                return cf
            end
        end
        if instance:IsA('BasePart') then
            return instance.CFrame
        end
        local child = instance:FindFirstChildOfClass('BasePart')
        return child and child.CFrame or nil
    end

    local function FindEnemy(namePart)
        local folder = Workspace:FindFirstChild('Enemies')
        if not folder then
            return nil
        end
        local root = RootPart()
        local origin = root and root.Position or Vector3.new(0, 0, 0)
        local best = nil
        local bestDistance = math.huge
        local scanned = 0
        for _, enemy in ipairs(folder:GetChildren()) do
            scanned = scanned + 1
            if scanned > 400 then
                break
            end
            local humanoid = enemy:FindFirstChildOfClass('Humanoid')
            local match = namePart == nil or namePart == '' or string.find(enemy.Name, namePart, 1, true) ~= nil
            if humanoid and humanoid.Health > 0 and match then
                local cf = GetInstanceCFrame(enemy)
                if cf then
                    local distance = (cf.Position - origin).Magnitude
                    if distance < bestDistance then
                        bestDistance = distance
                        best = enemy
                    end
                end
            end
        end
        return best
    end

    local function IsWantedBoss(name)
        local wanted = Config.BossName
        if wanted == 'Any Boss' then
            if string.find(name, 'Boss', 1, true) then
                return true
            end
            for _, boss in ipairs(BOSS_TABLE) do
                if string.find(name, boss.name, 1, true) then
                    return true
                end
            end
            return false
        end
        return string.find(name, wanted, 1, true) ~= nil
    end

    local function FindBoss()
        local folder = Workspace:FindFirstChild('Enemies')
        if not folder then
            return nil
        end
        local root = RootPart()
        local origin = root and root.Position or Vector3.new(0, 0, 0)
        local best = nil
        local bestDistance = math.huge
        local scanned = 0
        for _, enemy in ipairs(folder:GetChildren()) do
            scanned = scanned + 1
            if scanned > 400 then
                break
            end
            local humanoid = enemy:FindFirstChildOfClass('Humanoid')
            if humanoid and humanoid.Health > 0 and IsWantedBoss(enemy.Name) then
                local cf = GetInstanceCFrame(enemy)
                if cf then
                    local distance = (cf.Position - origin).Magnitude
                    if distance < bestDistance then
                        bestDistance = distance
                        best = enemy
                    end
                end
            end
        end
        return best
    end

    local function NearestBossPosition()
        local root = RootPart()
        local origin = root and root.Position or Vector3.new(0, 0, 0)
        local best = nil
        local bestDistance = math.huge
        for _, boss in ipairs(BOSS_TABLE) do
            if Config.BossName == 'Any Boss' or string.find(boss.name, Config.BossName, 1, true) then
                local distance = (boss.pos - origin).Magnitude
                if distance < bestDistance then
                    bestDistance = distance
                    best = boss.pos
                end
            end
        end
        return best
    end

    local function FindPickup(kind)
        local root = RootPart()
        local origin = root and root.Position or Vector3.new(0, 0, 0)
        local best = nil
        local bestDistance = math.huge
        local scanned = 0
        for _, instance in ipairs(Workspace:GetDescendants()) do
            scanned = scanned + 1
            if scanned > 900 then
                break
            end
            local isMatch = false
            if kind == 'Chest' then
                isMatch = string.find(instance.Name, 'Chest', 1, true) ~= nil
                    and (instance:IsA('Model') or instance:IsA('BasePart'))
            else
                local char = LocalPlayer.Character
                isMatch = string.find(instance.Name, 'Fruit', 1, true) ~= nil
                    and (instance:IsA('Model') or instance:IsA('BasePart'))
                    and not (char and instance:IsDescendantOf(char))
            end
            if isMatch then
                local cf = GetInstanceCFrame(instance)
                if cf then
                    local distance = (cf.Position - origin).Magnitude
                    if distance < bestDistance then
                        bestDistance = distance
                        best = instance
                    end
                end
            end
        end
        return best
    end

    local function TouchPickup(instance)
        local root = RootPart()
        if not root or not instance then
            return
        end
        local parts = {}
        if instance:IsA('BasePart') then
            table.insert(parts, instance)
        else
            for _, child in ipairs(instance:GetDescendants()) do
                if child:IsA('BasePart') then
                    table.insert(parts, child)
                end
            end
        end
        for _, part in ipairs(parts) do
            pcall(function()
                if firetouchinterest then
                    firetouchinterest(root, part, 0)
                    task.wait(0.03)
                    firetouchinterest(root, part, 1)
                end
            end)
        end
    end

    local function HttpGet(url)
        local function fromRequest(fn, options)
            local ok, response = pcall(function()
                return fn(options)
            end)
            if not ok then
                return nil
            end
            if type(response) == 'string' then
                return response
            end
            if type(response) == 'table' then
                if type(response.Body) == 'string' then
                    return response.Body
                end
                if type(response.body) == 'string' then
                    return response.body
                end
            end
            return nil
        end

        local options = { Url = url, Method = 'GET', Headers = { ['User-Agent'] = 'Roblox' } }
        if syn and type(syn.request) == 'function' then
            local body = fromRequest(syn.request, options)
            if body then return body end
        end
        if type(request) == 'function' then
            local body = fromRequest(request, options)
            if body then return body end
        end
        if type(http_request) == 'function' then
            local body = fromRequest(http_request, options)
            if body then return body end
        end
        if type(HttpGetAsync) == 'function' then
            local body = fromRequest(HttpGetAsync, options)
            if body then return body end
        end
        local ok, body = pcall(function()
            return HttpService:GetAsync(url)
        end)
        if ok and type(body) == 'string' then
            return body
        end
        return nil
    end

    local function HopServer(reason)
        if Hopping or Stopping then
            return false
        end
        if os.clock() - LastHop < math.max(Config.HopDelay, 1) then
            return false
        end
        LastHop = os.clock()
        Hopping = true
        StopTween()
        Notify('Server hopping: ' .. tostring(reason or 'objective not found'))

        local placeId = game.PlaceId
        local jobId = game.JobId
        local body = HttpGet('https://games.roblox.com/v1/games/' .. tostring(placeId) .. '/servers/Public?sortOrder=Asc&limit=100')
        if type(body) == 'string' then
            local okDecode, decoded = pcall(function()
                return HttpService:JSONDecode(body)
            end)
            if okDecode and type(decoded) == 'table' and type(decoded.data) == 'table' then
                local candidates = {}
                for _, server in ipairs(decoded.data) do
                    if type(server) == 'table' and server.id and server.id ~= jobId then
                        local playing = tonumber(server.playing) or 0
                        local capacity = tonumber(server.maxPlayers) or 0
                        if capacity > 0 and playing < capacity then
                            table.insert(candidates, server)
                        end
                    end
                end
                if #candidates > 0 then
                    local chosen = candidates[math.random(1, #candidates)]
                    local okTeleport = pcall(function()
                        TeleportService:TeleportToPlaceInstance(placeId, chosen.id, LocalPlayer)
                    end)
                    if okTeleport then
                        Hopping = false
                        HopAttempts = 0
                        return true
                    end
                end
            end
        end
        pcall(function()
            TeleportService:Teleport(placeId, LocalPlayer)
        end)
        Hopping = false
        HopAttempts = 0
        return true
    end

    local function GetHopRuntime()
        local hop = Env.COKEHUB_SERVER_HOP
        if type(hop) == 'table' then
            return hop
        end
        return nil
    end

    local function RequestHop(reason)
        local hop = GetHopRuntime()
        if hop and type(hop.Hop) == 'function' then
            local ok, result = pcall(hop.Hop, reason)
            if ok then
                return result
            end
            return false
        end
        return HopServer(reason)
    end

    local function ScanTargets()
        local hop = GetHopRuntime()
        local report = nil
        if hop and type(hop.Scan) == 'function' then
            local ok, result = pcall(hop.Scan)
            if ok and type(result) == 'table' then
                report = result
            end
        end
        if not report then
            report = {
                total = 0,
                counts = {},
                found = {},
                text = 'SCAN: hop runtime not ready',
            }
        end
        if UIHandle and type(UIHandle.SetScanReport) == 'function' then
            pcall(UIHandle.SetScanReport, report)
        end
        return report
    end

    local function SetHopAuto(enabled)
        Config.AutoHop = enabled and true or false
        local hop = GetHopRuntime()
        if hop and type(hop.SetAuto) == 'function' then
            local ok, result = pcall(hop.SetAuto, Config.AutoHop)
            if ok then
                return result
            end
        end
        return Config.AutoHop
    end

    local function StopHop()
        Config.AutoHop = false
        local hop = GetHopRuntime()
        if hop and type(hop.Stop) == 'function' then
            pcall(hop.Stop)
        end
        return true
    end

    local function MaybeHop(reason)
        if not Config.AutoHop then
            return false
        end
        if HopAttempts >= math.floor(Config.MaxHopAttempts) then
            return false
        end
        if os.clock() - LastHop < math.max(Config.HopDelay, 1) then
            return false
        end
        HopAttempts = HopAttempts + 1
        return RequestHop(reason)
    end

    local function StoreFruitTools()
        if not Config.AutoStoreFruit or not CommF_ then
            return
        end
        local backpack = LocalPlayer:FindFirstChild('Backpack')
        if not backpack then
            return
        end
        for _, tool in ipairs(backpack:GetChildren()) do
            if tool:IsA('Tool') and tool.ToolTip == 'Blox Fruit' then
                pcall(function()
                    CommF_:InvokeServer('StoreFruit', tool.Name, tool)
                end)
                task.wait(0.15)
            end
        end
    end

    local function QuestKey(quest)
        if not quest then
            return ''
        end
        return tostring(quest.q) .. ':' .. tostring(quest.step) .. ':'
            .. tostring(quest.mon or quest.n) .. ':' .. tostring(quest.team or '')
    end

    local function QuestConfirmed(quest)
        if not quest then
            return false, '', false
        end
        local gui = QuestGui()
        local visible, title = QuestState(gui)
        return visible == true and QuestMatches(quest, title), title, visible
    end

    local function AbandonQuestNow()
        if not RefreshRemotes() then
            SetQuestAction('AbandonQuest blocked: CommF_ missing')
            return false
        end
        if os.clock() - LastAbandonRequest < 0.2 then
            return true
        end
        LastAbandonRequest = os.clock()
        SetQuestAction('AbandonQuest')
        local ok, result = Comm('AbandonQuest')
        if ok then
            ActiveQuestKey = nil
            QuestStage = 'npc'
            SetQuestAction('AbandonQuest ok')
        else
            SetQuestAction('AbandonQuest failed: ' .. tostring(result))
        end
        return ok
    end

    local function StartQuestNow(quest)
        quest = quest or FindQuest(GetLevel(), GetSea())
        if not quest or not RefreshRemotes() then
            SetQuestAction('StartQuest blocked: CommF_ missing')
            return false
        end
        if os.clock() - LastStartRequest < 0.1 then
            return true
        end
        LastStartRequest = os.clock()

        local npcPosition = QuestNpcPosition(quest)
        if npcPosition and DistanceTo(npcPosition) > 8 then
            SetQuestAction('StartQuest travel NPC ' .. tostring(quest.n or quest.mon))
            if not GoToExact(npcPosition, 8, 2) then
                SetQuestAction('StartQuest NPC travel timeout')
            end
        end
        task.wait(0.1)

        SetQuestAction('StartQuest ' .. tostring(quest.q) .. ':' .. tostring(quest.step))
        local ok, result = Comm('StartQuest', quest.q, quest.step)
        if not ok then
            SetQuestAction('StartQuest failed: ' .. tostring(result))
            return false
        end
        ActiveQuestKey = QuestKey(quest)
        QuestStage = 'mob'
        LastQuestRequest = os.clock()

        task.wait(0.35)
        local confirmed, title, visible = QuestConfirmed(quest)
        if not confirmed then
            SetQuestAction(string.format('Quest recheck visible=%s title=%s', tostring(visible), tostring(title)))
            if npcPosition and DistanceTo(npcPosition) > 8 then
                GoToExact(npcPosition, 8, 2)
            end
            task.wait(0.2)
            local retryOk, retryResult = Comm('StartQuest', quest.q, quest.step)
            if retryOk then
                ok = true
                result = retryResult
            end
            task.wait(0.35)
            confirmed = QuestConfirmed(quest)
        end

        if confirmed then
            SetQuestAction('Quest confirmed ' .. tostring(quest.q) .. ':' .. tostring(quest.step))
            Notify('Quest accepted: ' .. tostring(quest.mon or quest.n))
        else
            SetQuestAction('Quest started but GUI unconfirmed')
        end
        return ok
    end

    local function AcceptQuest(quest)
        return StartQuestNow(quest)
    end

    local function GoQuestNPC(quest)
        quest = quest or FindQuest(GetLevel(), GetSea())
        local npcPosition = QuestNpcPosition(quest)
        if not npcPosition then
            SetQuestAction('NPC position missing')
            return false
        end
        ActiveQuestKey = QuestKey(quest)
        QuestStage = 'npc'
        SetQuestAction('Travel NPC ' .. tostring(quest.n or quest.mon))
        local arrived = GoToExact(npcPosition, 8, 2)
        SetQuestAction(arrived and 'Arrived NPC' or 'NPC travel timeout')
        return arrived
    end

    local function GoQuestMob(quest)
        quest = quest or FindQuest(GetLevel(), GetSea())
        if not quest or not quest.mob then
            return false
        end
        return GoToExact(quest.mob, 8, math.max(Config.FarmDistance, 5))
    end

    local function NormalizeMobName(name)
        local raw = tostring(name or '')
        return (raw:gsub('%s*%[Lv%.%s*%d+%]%s*$', ''))
    end

    local function FindEnemyExact(name)
        local wanted = NormalizeMobName(name)
        if wanted == '' then
            return nil
        end
        local folder = Workspace:FindFirstChild('Enemies')
        if not folder then
            return nil
        end
        local root = RootPart()
        local origin = root and root.Position or V3(0, 0, 0)
        local best = nil
        local bestDistance = math.huge
        local scanned = 0
        for _, enemy in ipairs(folder:GetChildren()) do
            scanned = scanned + 1
            if scanned > 400 then
                break
            end
            local humanoid = enemy:FindFirstChildOfClass('Humanoid')
                or enemy:FindFirstChild('Humanoid')
            if humanoid and humanoid.Health > 0 and NormalizeMobName(enemy.Name) == wanted then
                local cf = GetInstanceCFrame(enemy)
                if cf then
                    local distance = (cf.Position - origin).Magnitude
                    if distance < bestDistance then
                        bestDistance = distance
                        best = enemy
                    end
                end
            end
        end
        return best
    end

    local function BringMobsNear(position, targetName, limit)
        if not position then
            return
        end
        local folder = Workspace:FindFirstChild('Enemies')
        if not folder then
            return
        end
        local wanted = NormalizeMobName(targetName)
        local moved = 0
        local cap = limit or 5
        for _, enemy in ipairs(folder:GetChildren()) do
            if moved >= cap then
                break
            end
            if NormalizeMobName(enemy.Name) == wanted then
                local humanoid = enemy:FindFirstChildOfClass('Humanoid')
                    or enemy:FindFirstChild('Humanoid')
                local part = enemy:FindFirstChild('HumanoidRootPart')
                    or enemy:FindFirstChildOfClass('BasePart')
                if humanoid and humanoid.Health > 0 and part and part.Position then
                    if (part.Position - position).Magnitude <= 300 then
                        pcall(function()
                            part.CFrame = CFrame.new(position)
                            humanoid.WalkSpeed = 0
                            humanoid.JumpPower = 0
                            if part.AssemblyLinearVelocity then
                                part.AssemblyLinearVelocity = V3(0, 0, 0)
                            end
                        end)
                        moved = moved + 1
                    end
                end
            end
        end
    end

    local function AttackTarget(enemy)
        local cf = GetInstanceCFrame(enemy)
        if not cf then
            return false
        end
        local height = math.max(Config.FarmDistance, 5)
        local attackPosition = cf.Position + V3(0, height, 0)
        if DistanceTo(attackPosition) > 8 then
            if DistanceTo(attackPosition) > 650 then
                SafeTeleport(attackPosition, 0)
            else
                TweenToCF(CFrame.new(attackPosition), 0)
            end
        end
        BringMobsNear(cf.Position, enemy.Name, 5)
        EquipWeapon()
        AutoClick(enemy.Name)
        return true
    end

    local function FarmTick()
        if Busy or Stopping or not CharacterAlive() then
            return
        end
        Busy = true
        local level = GetLevel()
        local sea = GetSea()
        local quest = FindQuest(level, sea)
        local key = QuestKey(quest)
        local selectedMonster = Config.SelectedMonster
        local autoSelected = selectedMonster == 'Auto' or selectedMonster == '' or selectedMonster == nil
        local wantsQuest = autoSelected and (Config.AutoQuest or Config.AutoFarm)

        if key ~= ActiveQuestKey then
            ActiveQuestKey = key
            QuestStage = 'npc'
            LastQuestRequest = -1e9
            LastAbandonRequest = -1e9
            LastStartRequest = -1e9
        end

        if Config.AutoFarm or Config.AutoQuest then
            EnsureSubmerged(level, sea)
        end

        local questGui, questGuiPath = QuestGui()
        local questVisible, questTitle, questTitlePath = QuestState(questGui)
        QuestDiagnostic = string.format(
            'Lv%d S%d %s | quest=%s:%s | npcD=%s | gui=%s | titleSrc=%s | title=%s',
            level, sea, tostring(GetTeamName()),
            tostring(quest and quest.q or '?'), tostring(quest and quest.step or '?'),
            string.format('%.1f', DistanceTo(QuestNpcPosition(quest))),
            tostring(questGuiPath), tostring(questTitlePath), tostring(questTitle)
        )
        SetQuestAction('tick')
        local questActive = questVisible == true and QuestMatches(quest, questTitle)
        local titleMismatch = questVisible == true and type(questTitle) == 'string' and questTitle ~= ''
            and quest ~= nil and not QuestMatches(quest, questTitle)
        if titleMismatch then
            AbandonQuestNow()
            questActive = false
            task.wait(0.2)
        end

        if wantsQuest and quest and not questActive then
            GoQuestNPC(quest)
            task.wait(0.1)
            StartQuestNow(quest)
            Busy = false
            return
        end

        local targetName = autoSelected and (quest and (quest.mon or quest.n) or '') or selectedMonster
        local enemy = FindEnemyExact(targetName)
        if enemy then
            LastEnemySeen = os.clock()
            AttackTarget(enemy)
        elseif quest and (Config.AutoFarm or Config.AutoQuest) then
            if GoQuestMob(quest) then
                task.wait(0.12)
                EquipWeapon()
                AutoClick(targetName)
            end
            if Config.HopOnEmpty and os.clock() - LastEnemySeen > 12 then
                MaybeHop('farm target missing')
            end
        end
        Busy = false
    end

    local function BossTick()
        if Busy or Stopping or not CharacterAlive() then
            return
        end
        Busy = true
        local boss = FindBoss()
        if boss then
            LastEnemySeen = os.clock()
            local cf = GetInstanceCFrame(boss)
            if cf then
                local attackPosition = cf.Position + V3(0, math.max(Config.FarmDistance, 6), 0)
                if DistanceTo(attackPosition) > 650 then
                    SafeTeleport(attackPosition, 0)
                else
                    TweenToCF(CFrame.new(attackPosition), 0)
                end
                task.wait(0.12)
                EquipWeapon()
                AutoClick()
            end
        else
            local position = NearestBossPosition()
            if position then
                SmartGoTo(position, math.max(Config.FarmDistance, 6))
            end
            if Config.HopOnEmpty and os.clock() - LastEnemySeen > 8 then
                MaybeHop('boss not spawned')
            end
        end
        Busy = false
    end

    local function ChestTick()
        if Busy or Stopping or not CharacterAlive() then
            return
        end
        Busy = true
        local chest = FindPickup('Chest')
        if chest then
            local cf = GetInstanceCFrame(chest)
            if cf then
                TweenToCF(cf, 2)
                task.wait(0.12)
                TouchPickup(chest)
            end
        elseif Config.HopOnEmpty then
            MaybeHop('no chest')
        end
        Busy = false
    end

    local function FruitTick()
        if Busy or Stopping or not CharacterAlive() then
            return
        end
        Busy = true
        local fruit = FindPickup('Fruit')
        if fruit then
            local cf = GetInstanceCFrame(fruit)
            if cf then
                TweenToCF(cf, 2)
                task.wait(0.12)
                TouchPickup(fruit)
            end
        end
        StoreFruitTools()
        Busy = false
    end

    local STAT_MAP = {
        Melee = 'Melee',
        Defense = 'Defense',
        ['Devil Fruit'] = 'Devil Fruit',
        Sword = 'Sword',
        Gun = 'Gun',
    }

    local function NextStat()
        local order = Config.StatPriority
        if type(order) ~= 'table' or #order == 0 then
            order = DefaultConfig.StatPriority
        end
        for _, stat in ipairs(order) do
            if STAT_MAP[stat] then
                return STAT_MAP[stat]
            end
        end
        return 'Melee'
    end

    local function StatTick()
        if Stopping or not Config.AutoStats then
            return
        end
        local points = GetStatPoints()
        if points <= 0 then
            return
        end
        local amount = Clamp(math.floor(Config.StatPointsPerTick), 1, 50)
        for _ = 1, math.min(points, amount) do
            local stat = NextStat()
            local ok = Comm('Stat', stat, 1)
            if not ok and StatsRemote then
                pcall(function()
                    StatsRemote:InvokeServer('AddStat', stat)
                end)
            end
            task.wait(0.06)
        end
    end

    local function RedeemCodesTick()
        if not Config.AutoRedeemCodes or not CommF_ then
            return
        end
        for _, code in ipairs(REDEEM_CODES) do
            if Stopping then
                return
            end
            pcall(function()
                CommF_:InvokeServer('RedeemCode', code)
            end)
            task.wait(0.35)
        end
        Config.AutoRedeemCodes = false
        pcall(SaveConfig)
        Notify('Codes redeemed')
    end

    local function ClearHighlights()
        for _, highlight in pairs(Highlights) do
            pcall(function() highlight:Destroy() end)
        end
        ClearTable(Highlights)
    end

    local function ApplyHighlight(instance, color)
        if not instance or instance:FindFirstChild('CokehubHighlight') then
            return
        end
        local highlight = Instance.new('Highlight')
        highlight.Name = 'CokehubHighlight'
        highlight.FillColor = color
        highlight.OutlineColor = Color3.new(1, 1, 1)
        highlight.FillTransparency = 0.55
        highlight.OutlineTransparency = 0.15
        highlight.Adornee = instance
        highlight.Parent = instance
        Highlights[instance] = highlight
    end

    local function ESPLoop()
        while not Stopping do
            task.wait(1)
            if not Config.ESP then
                ClearHighlights()
            else
                if Config.ESPPlayers then
                    for _, player in ipairs(Players:GetPlayers()) do
                        if player ~= LocalPlayer and player.Character then
                            ApplyHighlight(player.Character, Color3.fromRGB(0, 180, 255))
                        end
                    end
                end
                if Config.ESPEnemies then
                    local enemies = Workspace:FindFirstChild('Enemies')
                    if enemies then
                        for _, enemy in ipairs(enemies:GetChildren()) do
                            ApplyHighlight(enemy, Color3.fromRGB(255, 80, 80))
                        end
                    end
                end
                if Config.ESPFruits then
                    for _, instance in ipairs(Workspace:GetDescendants()) do
                        if string.find(instance.Name, 'Fruit', 1, true) and (instance:IsA('BasePart') or instance:IsA('Model')) then
                            ApplyHighlight(instance, Color3.fromRGB(255, 210, 60))
                        end
                    end
                end
                if Config.ESPChests then
                    for _, instance in ipairs(Workspace:GetDescendants()) do
                        if string.find(instance.Name, 'Chest', 1, true) and (instance:IsA('BasePart') or instance:IsA('Model')) then
                            ApplyHighlight(instance, Color3.fromRGB(120, 255, 140))
                        end
                    end
                end
                for instance, highlight in pairs(Highlights) do
                    if not instance.Parent then
                        pcall(function() highlight:Destroy() end)
                        Highlights[instance] = nil
                    end
                end
            end
        end
    end

    local function ApplyCharacterSettings()
        if not CharacterAlive() then
            return
        end
        local hum = Humanoid()
        pcall(function()
            hum.WalkSpeed = Config.WalkSpeed
            hum.JumpPower = Config.JumpPower
        end)
        if Config.NoClip then
            ApplyNoClip()
        end
    end

    local function StopAll()
        Stopping = true
        StopTween()
        DestroyTravelCarrier()
        ClearHighlights()
        ClearNoClip()
        pcall(StopHop)
        Notify('Runtime stopped')
    end

    local function FormatPosition(position)
        if not position then
            return 'nil'
        end
        return string.format('%.1f, %.1f, %.1f', position.X, position.Y, position.Z)
    end

    local function CountLivingEnemies(name)
        local folder = Workspace:FindFirstChild('Enemies')
        if not folder then
            return 0
        end
        local count = 0
        local scanned = 0
        for _, enemy in ipairs(folder:GetChildren()) do
            scanned = scanned + 1
            if scanned > 400 then
                break
            end
            local humanoid = enemy:FindFirstChildOfClass('Humanoid')
                or enemy:FindFirstChild('Humanoid')
            if humanoid and humanoid.Health > 0 then
                if not name or NormalizeMobName(enemy.Name) == NormalizeMobName(name) then
                    count = count + 1
                end
            end
        end
        return count
    end

    local function BuildDiagnostics()
        RefreshRemotes()
        RefreshCombatRemotes()
        local level = GetLevel()
        local sea = GetSea()
        local quest = FindQuest(level, sea)
        local npcPosition = QuestNpcPosition(quest)
        local gui, guiPath = QuestGui()
        local visible, title, titlePath = QuestState(gui)
        return {
            placeId = tostring(game.PlaceId),
            level = level,
            sea = sea,
            team = tostring(GetTeamName()),
            master = Config.Master == true,
            autoFarm = Config.AutoFarm == true,
            autoQuest = Config.AutoQuest == true,
            fastAttack = Config.FastAttack == true,
            selectedMonster = tostring(Config.SelectedMonster),
            questActive = QuestConfirmed(quest),
            tool = ToolTipOf(LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass('Tool')),
            hitCount = Combat.LastHitCount,
            questRows = #QUEST_TABLE,
            quest = quest and string.format('%s/%s %s [%d-%d]',
                tostring(quest.q), tostring(quest.step), tostring(quest.mon or quest.n),
                tonumber(quest.s) or 0, tonumber(quest.m) or 0) or 'nil',
            npc = tostring(quest and quest.n or quest and quest.mon or '?'),
            npcPosition = FormatPosition(npcPosition),
            npcDistance = string.format('%.1f', DistanceTo(npcPosition)),
            mobPosition = quest and FormatPosition(quest.mob) or 'nil',
            mobDistance = string.format('%.1f', DistanceTo(quest and quest.mob or nil)),
            questGui = tostring(guiPath),
            questVisible = visible == true,
            questTitlePath = tostring(titlePath),
            questTitle = tostring(title),
            commF = CommF_ and tostring(CommF_:GetFullName()) or 'missing',
            registerAttack = Combat.RegisterAttack and 'yes' or 'no',
            registerHit = Combat.RegisterHit and 'yes' or 'no',
            shootGun = Combat.ShootGun and 'yes' or 'no',
            travelCarrier = TravelCarrier and TravelCarrier.Parent and FormatPosition(TravelCarrier.Position) or 'missing',
            travelActive = TravelActive == true,
            enemiesAlive = CountLivingEnemies(),
            questEnemiesAlive = quest and CountLivingEnemies(quest.mon or quest.n) or 0,
            lastQuestAction = LastQuestAction,
        }
    end

    local function FormatDiagnostics(report)
        return table.concat({
            '[COKEHUB//BF] DIAGNOSTICS',
            'place=' .. report.placeId .. ' sea=' .. tostring(report.sea) .. ' level=' .. tostring(report.level) .. ' team=' .. report.team,
            'flags master=' .. tostring(report.master) .. ' farm=' .. tostring(report.autoFarm) .. ' quest=' .. tostring(report.autoQuest) .. ' fast=' .. tostring(report.fastAttack),
            'selected=' .. report.selectedMonster .. ' questRows=' .. tostring(report.questRows) .. ' quest=' .. report.quest,
            'npc=' .. report.npc .. ' npcPos=' .. report.npcPosition .. ' npcDist=' .. report.npcDistance,
            'mobPos=' .. report.mobPosition .. ' mobDist=' .. report.mobDistance .. ' enemies=' .. tostring(report.enemiesAlive) .. ' questEnemies=' .. tostring(report.questEnemiesAlive),
            'gui=' .. report.questGui .. ' visible=' .. tostring(report.questVisible) .. ' active=' .. tostring(report.questActive) .. ' titlePath=' .. report.questTitlePath .. ' title=' .. report.questTitle,
            'tool=' .. report.tool .. ' hits=' .. tostring(report.hitCount) .. ' commF=' .. report.commF .. ' registerAttack=' .. report.registerAttack .. ' registerHit=' .. report.registerHit .. ' shootGun=' .. report.shootGun,
            'carrier=' .. report.travelCarrier .. ' active=' .. tostring(report.travelActive),
            'last=' .. report.lastQuestAction,
        }, '\n')
    end

    local function RunDiagnostics()
        local report = BuildDiagnostics()
        local text = FormatDiagnostics(report)
        print(text)
        Notify('Diagnostics printed to console')
        if UIHandle and UIHandle.SetStatus then
            pcall(UIHandle.SetStatus, 'DIAG | ' .. report.quest .. ' | NPC ' .. report.npcDistance .. 'm | ' .. report.lastQuestAction)
        end
        return report, text
    end

    local function SetMaster(state)
        Config.Master = state and true or false
        if UIHandle and UIHandle.Refresh then
            pcall(UIHandle.Refresh)
        end
        pcall(SaveConfig)
        Notify('Master ' .. (Config.Master and 'ON' or 'OFF'))
    end

    local function ToggleFlag(key, label)
        Config[key] = not Config[key]
        if UIHandle and UIHandle.Refresh then
            pcall(UIHandle.Refresh)
        end
        pcall(SaveConfig)
        if key == 'NoClip' then
            if Config.NoClip then ApplyNoClip() else ClearNoClip() end
        end
        Notify(label .. ' ' .. (Config[key] and 'ON' or 'OFF'))
    end

    local Callbacks = {}
    Callbacks.OnToggle = function(key, value)
        pcall(SaveConfig)
        if key == 'NoClip' then
            if value then ApplyNoClip() else ClearNoClip() end
        elseif key == 'AutoHop' then
            pcall(SetHopAuto, value)
        end
        Notify(tostring(key) .. ' ' .. (value and 'ON' or 'OFF'))
    end
    Callbacks.OnChange = function(key, value)
        pcall(SaveConfig)
        if key == 'Theme' then
            Notify('Theme ' .. tostring(value) .. ' applies fully after relaunch')
        end
    end
    Callbacks.OnAction = function(name)
        if name == 'SaveConfig' then
            local ok = SaveConfig()
            Notify(ok and 'Config saved' or 'Config save blocked')
        elseif name == 'StopAll' then
            StopAll()
        elseif name == 'ServerHop' or name == 'HopNow' then
            RequestHop('ui request')
        elseif name == 'ScanTargets' then
            ScanTargets()
        elseif name == 'RunHopFile' then
            if type(_G.COKEHUB_SERVER_HOP) ~= 'table' then
                Notify('Hop runtime is not loaded')
            else
                RequestHop('run hop file')
                Notify('Hop file running')
            end
        elseif name == 'AutoHopOn' then
            SetHopAuto(true)
        elseif name == 'AutoHopOff' or name == 'StopHop' then
            StopHop()
        elseif name == 'GoQuestNPC' then
            local quest = FindQuest(GetLevel(), GetSea())
            if quest and quest.npc then
                GoQuestNPC(quest)
                Notify('Going to NPC: ' .. tostring(quest.n))
            else
                Notify('Quest NPC unavailable')
            end
        elseif name == 'StartQuestNow' then
            if not StartQuestNow() then
                Notify('Quest start unavailable')
            end
        elseif name == 'Diagnostics' then
            RunDiagnostics()
        elseif name == 'ToggleMaster' then
            SetMaster(not Config.Master)
        elseif name == 'ToggleFarm' then
            ToggleFlag('AutoFarm', 'Auto Farm')
        elseif name == 'ToggleQuest' then
            ToggleFlag('AutoQuest', 'Auto Quest')
        elseif name == 'ToggleBoss' then
            ToggleFlag('AutoBoss', 'Boss Farm')
        elseif name == 'ToggleStats' then
            ToggleFlag('AutoStats', 'Auto Stats')
        elseif name == 'ToggleChest' then
            ToggleFlag('AutoChest', 'Auto Chest')
        elseif name == 'ToggleFruit' then
            ToggleFlag('AutoFruit', 'Auto Fruit')
        elseif name == 'ToggleESP' then
            ToggleFlag('ESP', 'ESP')
        elseif name == 'ToggleUI' then
            if UIHandle and UIHandle.Toggle then
                pcall(UIHandle.Toggle)
            end
        elseif name == 'RequestEntrance' then
            local root = RootPart()
            if root then
                local ok = RequestEntranceNear(root.Position)
                Notify(ok and 'Entrance requested' or 'Entrance unavailable')
            end
        end
    end

    UIHandle = ui.Build(Config, Callbacks, {
        IsMobile = IsMobile,
        IsIOS = IsIOS,
        IsAndroid = IsAndroid,
        RawPlatform = RawPlatform,
        PlatformName = PlatformName,
        PlatformTag = PlatformTag,
        Executor = ExecutorName,
    }, data)

    if not IsMobile and Config.Hotkeys then
        local HOTKEYS = {
            [Enum.KeyCode.RightShift] = function() SetMaster(not Config.Master) end,
            [Enum.KeyCode.F] = function() ToggleFlag('AutoFarm', 'Auto Farm') end,
            [Enum.KeyCode.Q] = function() ToggleFlag('AutoQuest', 'Auto Quest') end,
            [Enum.KeyCode.E] = function() ToggleFlag('AutoBoss', 'Boss Farm') end,
            [Enum.KeyCode.T] = function() ToggleFlag('AutoStats', 'Auto Stats') end,
            [Enum.KeyCode.C] = function() ToggleFlag('AutoChest', 'Auto Chest') end,
            [Enum.KeyCode.V] = function() ToggleFlag('AutoFruit', 'Auto Fruit') end,
            [Enum.KeyCode.G] = function() ToggleFlag('ESP', 'ESP') end,
            [Enum.KeyCode.N] = function() ToggleFlag('NoClip', 'No Clip') end,
            [Enum.KeyCode.B] = function() ToggleFlag('FastAttack', 'Fast Attack') end,
            [Enum.KeyCode.H] = function() RequestHop('hotkey H') end,
            [Enum.KeyCode.K] = function() ScanTargets() end,
            [Enum.KeyCode.L] = function() SetHopAuto(not Config.AutoHop) end,
            [Enum.KeyCode.P] = function()
                if UIHandle and UIHandle.Toggle then
                    pcall(UIHandle.Toggle)
                end
            end,
            [Enum.KeyCode.R] = function()
                local root = RootPart()
                if root then
                    local ok = RequestEntranceNear(root.Position)
                    Notify(ok and 'Entrance requested' or 'Entrance unavailable')
                end
            end,
            [Enum.KeyCode.X] = StopAll,
        }

        Connect(UserInputService.InputBegan, function(input, gameProcessed)
            if gameProcessed or not Config.Hotkeys then
                return
            end
            local action = HOTKEYS[input.KeyCode]
            if action then
                pcall(action)
            end
        end)

        Connect(UserInputService.JumpRequest, function()
            if Config.InfiniteJump and CharacterAlive() then
                local hum = Humanoid()
                pcall(function()
                    hum:ChangeState(Enum.HumanoidStateType.Jumping)
                end)
            end
        end)
    end

    local function MainLoop()
        local taskIndex = 0
        while not Stopping do
            local waitTime = math.max(Config.LoopWait, 0.05)
            task.wait(waitTime)
            if Config.Master and CharacterAlive() then
                ApplyCharacterSettings()
                if Config.FastAttack then
                    pcall(AutoClick)
                end
                if Config.AutoRecover then
                    local hum = Humanoid()
                    if hum and hum.Health <= 0 then
                        pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)
                    end
                end

                local active = {}
                if Config.AutoBoss then
                    table.insert(active, 'boss')
                elseif Config.AutoFarm or Config.AutoQuest then
                    table.insert(active, 'farm')
                end
                if Config.AutoChest then
                    table.insert(active, 'chest')
                end
                if Config.AutoFruit then
                    table.insert(active, 'fruit')
                end

                if #active > 0 then
                    taskIndex = (taskIndex % #active) + 1
                    local selected = active[taskIndex]
                    if selected == 'boss' then
                        BossTick()
                    elseif selected == 'farm' then
                        FarmTick()
                    elseif selected == 'chest' then
                        ChestTick()
                    elseif selected == 'fruit' then
                        FruitTick()
                    end
                end
            end
        end
    end

    local function StatsLoop()
        while not Stopping do
            task.wait(0.5)
            pcall(StatTick)
        end
    end

    local function RedeemLoop()
        task.wait(2)
        pcall(RedeemCodesTick)
    end

    local function AntiAFKLoop()
        while not Stopping do
            task.wait(45)
            if Config.AntiAFK then
                pcall(function()
                    VirtualUser:CaptureController()
                    VirtualUser:ClickButton2(Vector2.new(0, 0))
                end)
            end
        end
    end

    local function StatusLoop()
        while not Stopping do
            task.wait(0.3)
            local taskName = 'Idle'
            if Config.Master then
                if Config.AutoBoss then taskName = 'Boss'
                elseif Config.AutoFarm then taskName = 'Farm'
                elseif Config.AutoQuest then taskName = 'Quest'
                elseif Config.AutoChest then taskName = 'Chest'
                elseif Config.AutoFruit then taskName = 'Fruit' end
            end
            StatusLabelText = string.format(
                'Status: %s | Lv %d | Beli %d | Frag %d | Sea %d | Job %s | %s',
                taskName,
                GetLevel(),
                GetBeli(),
                GetFragments(),
                GetSea(),
                tostring(game.JobId):sub(1, 8),
                tostring(LastQuestAction):sub(-72)
            )
            if UIHandle and UIHandle.SetStatus then
                pcall(UIHandle.SetStatus, StatusLabelText)
            end
            if os.clock() - LastScanPush > 1 then
                LastScanPush = os.clock()
                local hop = GetHopRuntime()
                if hop and type(hop.GetReport) == 'function' then
                    local ok, report = pcall(hop.GetReport)
                    if ok and type(report) == 'table' and UIHandle and UIHandle.SetScanReport then
                        pcall(UIHandle.SetScanReport, report)
                    end
                end
            end
        end
    end

    Connect(LocalPlayer.CharacterAdded, function()
        task.wait(0.5)
        ApplyCharacterSettings()
    end)
    Connect(Players.PlayerRemoving, function(player)
        if player == LocalPlayer then
            pcall(SaveConfig)
        end
    end)

    local Runtime = {
        Config = Config,
        Platform = PlatformTag,
        Executor = ExecutorName,
        UI = UIHandle,
        Save = SaveConfig,
        Load = LoadConfig,
        Hop = RequestHop,
        Scan = ScanTargets,
        SetAutoHop = SetHopAuto,
        StopHop = StopHop,
        GoQuestNPC = function()
            local quest = FindQuest(GetLevel(), GetSea())
            return GoQuestNPC(quest)
        end,
        StartQuest = function()
            return StartQuestNow()
        end,
        Diagnostics = function()
            return RunDiagnostics()
        end,
        GetStatus = function() return StatusLabelText end,
        RefreshUI = function()
            if UIHandle and UIHandle.Refresh then
                return UIHandle.Refresh()
            end
            return false
        end,
        UISummary = function()
            if UIHandle and UIHandle.Summary then
                return UIHandle.Summary()
            end
            return nil
        end,
        Stop = StopAll,
    }

    Env.__BloxFruitsRuntime = Runtime
    Env.__BloxFruitsCleanup = function()
        Stopping = true
        StopTween()
        DestroyTravelCarrier()
        DisconnectAll()
        ClearHighlights()
        ClearNoClip()
        if UIHandle and UIHandle.Destroy then
            pcall(UIHandle.Destroy)
        end
        Env.__BloxFruitsRuntime = nil
        Env.__BloxFruitsCleanup = nil
    end

    ApplyCharacterSettings()
    task.spawn(MainLoop)
    task.spawn(StatsLoop)
    task.spawn(RedeemLoop)
    task.spawn(AntiAFKLoop)
    task.spawn(ESPLoop)
    task.spawn(StatusLoop)

    Notify('Core loaded. Platform: ' .. PlatformTag)
    print('[COKEHUB//BF] core ready at ' .. tostring(os.date()))

    return Runtime
end

return Core
