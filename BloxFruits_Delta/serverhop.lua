--[[
    COKEHUB // BLOX FRUITS SERVER HOP + TARGET SCAN
    Standalone Delta loader. No dependencies.

    Runtime API:
        COKEHUB_SERVER_HOP.Hop(reason)
        COKEHUB_SERVER_HOP.Scan()
        COKEHUB_SERVER_HOP.SetAuto(enabled)
        COKEHUB_SERVER_HOP.Stop()
        COKEHUB_SERVER_HOP.Destroy()
        COKEHUB_SERVER_HOP.Config
        COKEHUB_SERVER_HOP.LastReport

    PC keys:
        J hop, K scan, L auto, X stop, P hide/show panel.

    Touch buttons:
        HOP, SCAN, AUTO, STOP, CLOSE.
]]

local ServerHop = {}

local Players = game:GetService('Players')
local HttpService = game:GetService('HttpService')
local TeleportService = game:GetService('TeleportService')
local UserInputService = game:GetService('UserInputService')
local Workspace = game:GetService('Workspace')
local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild('PlayerGui')
local Env = getgenv and getgenv() or _G

local clear = table.clear or function(t)
    for key in pairs(t) do
        t[key] = nil
    end
end

local CONFIG = {
    ApiBase = 'https://games.roblox.com/v1/games',
    PlaceId = game.PlaceId,
    SortOrder = 'Asc',
    Limit = 100,
    Pages = 3,
    ServerCap = 500,
    ExcludeFull = true,
    MinPlayers = 0,
    MaxPlayers = 0,
    PingMax = 0,
    PreferLowPing = true,
    FallbackRandom = true,
    Delay = 3,
    AutoDelay = 20,
    ScanDelay = 8,
    ScanRadius = 3500,
    MaxFinds = 12,
    StopOnFind = true,
    Auto = false,
    Integrated = false,
    Targets = {
        { Name = 'Fruit', Patterns = { 'Fruit', 'Blox Fruit', 'Kitsune Fruit', 'Dragon Fruit', 'Dough Fruit', 'Leviathan', 'Spirit Fruit', 'Magma Fruit', 'Buddha Fruit', 'Shadow Fruit', 'Spin', 'Flame', 'Ice', 'Sand', 'Dark', 'Rubber', 'Bomb', 'Spring' } },
        { Name = 'Chest', Patterns = { 'Chest', 'Chest1', 'Chest2', 'Chest3', 'Chest4' } },
        { Name = 'Boss', Patterns = { 'Buggy', 'Choo Choo', 'Skeleton Commander', 'Suzaku', 'rip_indra', 'Dough King', 'Cake Prince', 'Kitsune Queen', 'Terror Machete', 'Leviathan', 'Beautiful Pirate', 'Long Ma', 'Demon Remnant', 'Jeremy Hector' } },
        { Name = 'Item', Patterns = { 'Tool', 'Microchip', 'Bone', 'Electric Wing', 'Electrical Cable', 'Radio', 'Cipher Puzzle Piece', 'Dragon Egg', 'Research Material', 'Observation', 'Race Awakening', 'Key', 'Cake Gate' } },
    },
}

local Runtime = nil

local STATE = {
    StatusText = 'idle',
    LastReport = nil,
    LastHop = -1e9,
    Hopping = false,
    Stopping = false,
    UIReady = false,
    Connections = {},
    ScreenGui = nil,
    MiniButton = nil,
    StatusLabel = nil,
    ReportLabel = nil,
    Root = nil,
}

local BLACK = Color3.fromRGB(0, 0, 0)
local DARK = Color3.fromRGB(20, 0, 0)
local DARK2 = Color3.fromRGB(50, 0, 0)
local RED = Color3.fromRGB(255, 40, 40)
local WHITE = Color3.fromRGB(255, 255, 255)
local SILVER = Color3.fromRGB(192, 192, 192)

local function Sleep(seconds)
    if task and type(task.wait) == 'function' then
        task.wait(seconds)
    elseif type(wait) == 'function' then
        wait(seconds)
    end
end

local function Spawn(fn)
    if task and type(task.spawn) == 'function' then
        return task.spawn(fn)
    end
    if type(spawn) == 'function' then
        return spawn(fn)
    end
    fn()
    return nil
end

local function Connect(signal, fn)
    local ok, connection = pcall(function()
        return signal:Connect(fn)
    end)
    if ok and connection then
        table.insert(STATE.Connections, connection)
    end
    return connection
end

local function New(className, props, parent)
    local instance = Instance.new(className)
    for key, value in pairs(props or {}) do
        pcall(function()
            instance[key] = value
        end)
    end
    if parent then
        instance.Parent = parent
    end
    return instance
end

local function Corner(parent, radius)
    New('UICorner', { CornerRadius = UDim.new(0, radius or 8) }, parent)
end

local function Stroke(parent, color, thickness, transparency)
    return New('UIStroke', {
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Color = color,
        Thickness = thickness or 1,
        Transparency = transparency or 0,
    }, parent)
end

local function ParentGui(gui)
    pcall(function()
        if syn and type(syn.protect_gui) == 'function' then
            syn.protect_gui(gui)
        end
        if type(protect_gui) == 'function' then
            protect_gui(gui)
        end
    end)

    local parented = false
    pcall(function()
        if type(gethui) == 'function' then
            local hidden = gethui()
            if hidden then
                gui.Parent = hidden
                parented = true
            end
        end
    end)
    if not parented then
        gui.Parent = PlayerGui
    end
end

local function SetStatus(text)
    STATE.StatusText = tostring(text)
    if STATE.StatusLabel then
        pcall(function()
            STATE.StatusLabel.Text = STATE.StatusText
        end)
    end
    return true
end

local function Notify(text)
    local line = '[COKEHUB//HOP] ' .. tostring(text)
    print(line)
    SetStatus(tostring(text))
    return true
end

local function FetchBody(url)
    local options = {
        Url = url,
        Method = 'GET',
        Headers = {
            ['User-Agent'] = 'Roblox',
            ['Accept'] = 'application/json',
        },
    }

    local function fromRequest(fn)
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

    if syn and type(syn.request) == 'function' then
        local body = fromRequest(syn.request)
        if body then return body end
    end
    if type(request) == 'function' then
        local body = fromRequest(request)
        if body then return body end
    end
    if type(http_request) == 'function' then
        local body = fromRequest(http_request)
        if body then return body end
    end
    if type(HttpGetAsync) == 'function' then
        local body = fromRequest(HttpGetAsync)
        if body then return body end
    end
    if type(HttpGet) == 'function' then
        local ok, body = pcall(function()
            return HttpGet(url)
        end)
        if ok and type(body) == 'string' then
            return body
        end
    end
    local ok, body = pcall(function()
        return HttpService:GetAsync(url)
    end)
    if ok and type(body) == 'string' then
        return body
    end
    return nil
end

local function UrlEncode(value)
    if type(HttpService.UrlEncode) == 'function' then
        local ok, encoded = pcall(function()
            return HttpService:UrlEncode(tostring(value))
        end)
        if ok and type(encoded) == 'string' then
            return encoded
        end
    end
    return tostring(value):gsub(' ', '%%20')
end

local function BuildUrl(cursor)
    local placeId = tostring(CONFIG.PlaceId or game.PlaceId)
    local query = {
        'sortOrder=' .. UrlEncode(CONFIG.SortOrder),
        'limit=' .. tostring(CONFIG.Limit),
    }
    if CONFIG.ExcludeFull then
        table.insert(query, 'excludeFullGames=true')
    end
    if type(cursor) == 'string' and cursor ~= '' then
        table.insert(query, 'cursor=' .. UrlEncode(cursor))
    end
    return CONFIG.ApiBase .. '/' .. placeId .. '/servers/Public?' .. table.concat(query, '&')
end

local function CollectServers()
    local servers = {}
    local cursor = nil
    local page = 0

    while page < CONFIG.Pages and #servers < CONFIG.ServerCap do
        page = page + 1
        local body = FetchBody(BuildUrl(cursor))
        if not body then break end

        local ok, decoded = pcall(function()
            return HttpService:JSONDecode(body)
        end)
        if not ok or type(decoded) ~= 'table' then break end

        local data = decoded.data
        if type(data) == 'table' then
            for _, server in ipairs(data) do
                if type(server) == 'table' and type(server.id) == 'string' then
                    local playing = tonumber(server.playing) or 0
                    local capacity = tonumber(server.maxPlayers) or 0
                    local ping = tonumber(server.ping) or 0
                    local capacityOk = capacity > 0 and playing < capacity
                    local minOk = playing >= CONFIG.MinPlayers
                    local maxOk = CONFIG.MaxPlayers <= 0 or playing <= CONFIG.MaxPlayers
                    local pingOk = CONFIG.PingMax <= 0 or (ping > 0 and ping <= CONFIG.PingMax)
                    if capacityOk and minOk and maxOk and pingOk then
                        table.insert(servers, server)
                        if #servers >= CONFIG.ServerCap then break end
                    end
                end
            end
        end

        local nextCursor = decoded.nextPageCursor
        if type(nextCursor) ~= 'string' or nextCursor == '' or nextCursor == cursor then
            break
        end
        cursor = nextCursor
    end

    return servers
end

local function ChooseServer(servers)
    if type(servers) ~= 'table' or #servers == 0 then
        return nil
    end

    local pool = {}
    for _, server in ipairs(servers) do
        if server.id ~= game.JobId then
            table.insert(pool, server)
        end
    end
    if #pool == 0 then
        return nil
    end

    if CONFIG.PreferLowPing then
        table.sort(pool, function(a, b)
            local pingA = tonumber(a.ping) or 999999
            local pingB = tonumber(b.ping) or 999999
            return pingA < pingB
        end)
        local topCount = math.max(1, math.floor(#pool * 0.5))
        return pool[math.random(1, topCount)]
    end

    return pool[math.random(1, #pool)]
end

local function TeleportTo(server)
    local placeId = tonumber(CONFIG.PlaceId) or game.PlaceId
    local first = pcall(function()
        TeleportService:TeleportToPlaceInstance(placeId, server.id, LocalPlayer)
    end)
    if first then
        return true
    end

    local second = pcall(function()
        TeleportService:TeleportToPlaceInstance(placeId, server.id)
    end)
    if second then
        return true
    end

    return false
end

local function Hop(reason)
    if STATE.Hopping or STATE.Stopping then
        return false
    end
    if os.clock() - STATE.LastHop < math.max(CONFIG.Delay, 0) then
        return false
    end

    STATE.LastHop = os.clock()
    STATE.Hopping = true
    Notify('Hopping: ' .. tostring(reason or 'manual request'))

    local servers = CollectServers()
    local chosen = ChooseServer(servers)
    if chosen then
        local ok = TeleportTo(chosen)
        STATE.Hopping = false
        if ok then
            Notify('Teleport sent: ' .. tostring(chosen.id))
            return true
        end
    end

    if CONFIG.FallbackRandom then
        local ok = pcall(function()
            TeleportService:Teleport(tonumber(CONFIG.PlaceId) or game.PlaceId, LocalPlayer)
        end)
        STATE.Hopping = false
        if ok then
            Notify('Random server fallback sent')
            return true
        end
    end

    STATE.Hopping = false
    Notify('Hop failed: no usable server')
    return false
end

local function RootPart()
    local character = LocalPlayer.Character
    if not character then
        return nil
    end
    return character:FindFirstChild('HumanoidRootPart') or character:FindFirstChild('Torso')
end

local function GetPosition(instance)
    local ok, cframe = pcall(function()
        return instance:GetModelCFrame()
    end)
    if ok and cframe and cframe.Position then
        return cframe.Position
    end
    if instance.CFrame and instance.CFrame.Position then
        return instance.CFrame.Position
    end
    if instance.Position then
        return instance.Position
    end
    return nil
end

local function MatchesAny(name, patterns)
    local lowered = string.lower(tostring(name or ''))
    for _, pattern in ipairs(patterns or {}) do
        if string.find(lowered, string.lower(pattern), 1, true) then
            return true
        end
    end
    return false
end

local function BuildReportText(report)
    if report.total <= 0 then
        return 'SCAN: nothing found'
    end

    local parts = {}
    for _, target in ipairs(CONFIG.Targets) do
        local count = report.counts[target.Name] or 0
        if count > 0 then
            table.insert(parts, target.Name .. ':' .. tostring(count))
        end
    end
    return 'SCAN: ' .. table.concat(parts, ' | ')
end

local function Scan()
    local report = {
        total = 0,
        counts = {},
        found = {},
        text = 'SCAN: nothing found',
    }

    local root = RootPart()
    local rootPosition = nil
    if root then
        if root.Position then
            rootPosition = root.Position
        elseif root.CFrame and root.CFrame.Position then
            rootPosition = root.CFrame.Position
        end
    end
    if not rootPosition then
        report.text = 'SCAN: no character root'
        STATE.LastReport = report
        SetStatus(report.text)
        return report
    end

    local descendants = {}
    pcall(function()
        descendants = Workspace:GetDescendants()
    end)

    for _, object in ipairs(descendants) do
        for _, target in ipairs(CONFIG.Targets) do
            if MatchesAny(object.Name, target.Patterns) then
                local position = GetPosition(object)
                if position then
                    local distance = (position - rootPosition).Magnitude
                    if distance <= CONFIG.ScanRadius then
                        table.insert(report.found, {
                            kind = target.Name,
                            name = tostring(object.Name),
                            distance = distance,
                            object = object,
                        })
                        report.counts[target.Name] = (report.counts[target.Name] or 0) + 1
                    end
                end
            end
        end
    end

    table.sort(report.found, function(a, b)
        return a.distance < b.distance
    end)

    report.total = #report.found
    if report.total > CONFIG.MaxFinds then
        local trimmed = {}
        for index = 1, CONFIG.MaxFinds do
            table.insert(trimmed, report.found[index])
        end
        report.found = trimmed
    end

    report.text = BuildReportText(report)
    STATE.LastReport = report
    Notify(report.text)

    if CONFIG.StopOnFind and report.total > 0 and CONFIG.Auto then
        CONFIG.Auto = false
        Notify('Target found. Auto hop stopped.')
    end

    return report
end

local function SetAuto(enabled)
    CONFIG.Auto = enabled and true or false
    if not CONFIG.Auto then
        Notify('Auto hop OFF')
        return false
    end

    Notify('Auto hop ON')
    Spawn(function()
        while CONFIG.Auto and not STATE.Stopping do
            Hop('auto scan')
            Sleep(CONFIG.ScanDelay)
            local report = Scan()
            if CONFIG.StopOnFind and report.total > 0 then
                CONFIG.Auto = false
                Notify('Target found. Auto hop stopped.')
                break
            end
            Sleep(CONFIG.AutoDelay)
        end
    end)
    return true
end

local function Stop()
    CONFIG.Auto = false
    STATE.Hopping = false
    Notify('Stopped')
    return true
end

local function BuildUI()
    if STATE.UIReady then
        return true
    end

    for _, child in ipairs(PlayerGui:GetChildren()) do
        if child.Name == 'CokehubServerHop' or child.Name == 'CokehubServerHopMini' then
            pcall(function()
                child:Destroy()
            end)
        end
    end

    local screenGui = New('ScreenGui', {
        Name = 'CokehubServerHop',
        ResetOnSpawn = false,
        DisplayOrder = 50,
        IgnoreGuiInset = true,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    })
    ParentGui(screenGui)
    STATE.ScreenGui = screenGui

    local root = New('Frame', {
        Name = 'Root',
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.new(0, 360, 0, 250),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        BackgroundColor3 = DARK,
        BackgroundTransparency = 0.08,
        BorderSizePixel = 0,
        Active = true,
        Draggable = true,
        ClipsDescendants = true,
        ZIndex = 1,
    }, screenGui)
    STATE.Root = root
    Corner(root, 18)
    Stroke(root, RED, 2, 0.1)
    New('ImageLabel', {
        Name = 'BackgroundImage',
        Image = 'rbxassetid://90221964912586',
        ScaleType = Enum.ScaleType.Crop,
        ImageTransparency = 0.72,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 1, 0),
        Position = UDim2.new(0, 0, 0, 0),
        ZIndex = 0,
    }, root)

    New('TextLabel', {
        Name = 'Title',
        Size = UDim2.new(1, -20, 0, 30),
        Position = UDim2.new(0, 10, 0, 8),
        BackgroundTransparency = 1,
        Text = 'COKEHUB // SERVER HOP',
        TextColor3 = WHITE,
        Font = Enum.Font.GothamBlack,
        TextSize = 15,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 5,
    }, root)

    local status = New('TextLabel', {
        Name = 'Status',
        Size = UDim2.new(1, -20, 0, 46),
        Position = UDim2.new(0, 10, 0, 42),
        BackgroundColor3 = DARK2,
        BackgroundTransparency = 0.35,
        Text = 'Status: ' .. STATE.StatusText,
        TextColor3 = SILVER,
        Font = Enum.Font.Gotham,
        TextSize = 12,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 5,
    }, root)
    Corner(status, 10)
    STATE.StatusLabel = status

    local report = New('TextLabel', {
        Name = 'Report',
        Size = UDim2.new(1, -20, 0, 52),
        Position = UDim2.new(0, 10, 0, 94),
        BackgroundTransparency = 1,
        Text = 'Targets: Fruit | Chest | Boss | Item\nKeys: J hop | K scan | L auto | X stop | P UI',
        TextColor3 = SILVER,
        Font = Enum.Font.Gotham,
        TextSize = 11,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 5,
    }, root)
    STATE.ReportLabel = report

    local function AddButton(text, x, y, action)
        local button = New('TextButton', {
            Name = text:gsub('%s+', ''),
            Size = UDim2.new(0, 76, 0, 34),
            Position = UDim2.new(0, 10 + x * 84, 0, 156 + y * 42),
            BackgroundColor3 = DARK2,
            BackgroundTransparency = 0.1,
            BorderSizePixel = 0,
            Text = text,
            TextColor3 = text == 'STOP' and RED or WHITE,
            Font = Enum.Font.GothamBold,
            TextSize = 11,
            AutoButtonColor = false,
            ZIndex = 6,
        }, root)
        Corner(button, 8)
        Stroke(button, RED, 1, 0.45)
        Connect(button.MouseButton1Click, function()
            action()
        end)
        return button
    end

    AddButton('HOP', 0, 0, function()
        Hop('button request')
    end)
    AddButton('SCAN', 1, 0, function()
        Scan()
    end)
    AddButton('AUTO', 2, 0, function()
        SetAuto(not CONFIG.Auto)
    end)
    AddButton('STOP', 3, 0, function()
        Stop()
    end)

    local close = New('TextButton', {
        Name = 'CLOSE',
        Size = UDim2.new(0, 28, 0, 28),
        Position = UDim2.new(1, -36, 0, 8),
        BackgroundColor3 = DARK2,
        BorderSizePixel = 0,
        Text = '×',
        TextColor3 = WHITE,
        Font = Enum.Font.GothamBold,
        TextSize = 18,
        AutoButtonColor = false,
        ZIndex = 7,
    }, root)
    Corner(close, 8)
    Connect(close.MouseButton1Click, function()
        root.Visible = false
        STATE.MiniButton.Visible = true
    end)

    local mini = New('TextButton', {
        Name = 'MINI',
        Size = UDim2.new(0, 116, 0, 30),
        Position = UDim2.new(1, -126, 0, 24),
        BackgroundColor3 = BLACK,
        BorderSizePixel = 0,
        Text = 'SERVER HOP',
        TextColor3 = WHITE,
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        Visible = false,
        ZIndex = 7,
    }, screenGui)
    STATE.MiniButton = mini
    Corner(mini, 10)
    Stroke(mini, RED, 1, 0.4)
    Connect(mini.MouseButton1Click, function()
        root.Visible = true
        mini.Visible = false
    end)

    STATE.UIReady = true
    SetStatus(STATE.StatusText)
    return true
end

local function DisconnectAll()
    for _, connection in ipairs(STATE.Connections) do
        pcall(function()
            connection:Disconnect()
        end)
    end
    clear(STATE.Connections)
end

local function Destroy()
    STATE.Stopping = true
    CONFIG.Auto = false
    DisconnectAll()
    if STATE.ScreenGui then
        pcall(function()
            STATE.ScreenGui:Destroy()
        end)
    end
    STATE.ScreenGui = nil
    STATE.MiniButton = nil
    STATE.StatusLabel = nil
    STATE.ReportLabel = nil
    STATE.Root = nil
    STATE.UIReady = false
    if Env.COKEHUB_SERVER_HOP == Runtime then
        Env.COKEHUB_SERVER_HOP = nil
    end
    print('[COKEHUB//HOP] destroyed')
    return true
end

Runtime = {
    Config = CONFIG,
    Hop = Hop,
    Scan = Scan,
    SetAuto = SetAuto,
    Stop = Stop,
    Destroy = Destroy,
    GetStatus = function()
        return STATE.StatusText
    end,
    GetReport = function()
        return STATE.LastReport
    end,
}

function ServerHop.Start(overrides)
    local previous = Env.COKEHUB_SERVER_HOP
    if type(previous) == 'table' and type(previous.Destroy) == 'function' then
        pcall(previous.Destroy)
    end

    if type(overrides) == 'table' then
        for key, value in pairs(overrides) do
            CONFIG[key] = value
        end
    end
    CONFIG.PlaceId = tonumber(CONFIG.PlaceId) or game.PlaceId
    CONFIG.Integrated = CONFIG.Integrated and true or false

    local coreRuntime = Env.__BloxFruitsRuntime
    if type(coreRuntime) == 'table' then
        CONFIG.Integrated = true
    end

    if not CONFIG.Integrated then
        BuildUI()

        if UserInputService and UserInputService.InputBegan then
            Connect(UserInputService.InputBegan, function(input, gameProcessed)
                if gameProcessed then return end
                local code = input and input.KeyCode
                if code == Enum.KeyCode.J then
                    Hop('hotkey J')
                elseif code == Enum.KeyCode.K then
                    Scan()
                elseif code == Enum.KeyCode.L then
                    SetAuto(not CONFIG.Auto)
                elseif code == Enum.KeyCode.X then
                    Stop()
                elseif code == Enum.KeyCode.P and STATE.ScreenGui then
                    STATE.ScreenGui.Enabled = not STATE.ScreenGui.Enabled
                end
            end)
        end
    end

    Env.COKEHUB_SERVER_HOP = Runtime
    Notify('ready | ' .. (CONFIG.Integrated and 'main panel' or 'standalone panel')
        .. ' | place ' .. tostring(CONFIG.PlaceId) .. ' | job ' .. tostring(game.JobId))
    return Runtime
end

Runtime.Start = ServerHop.Start

local previousRuntime = Env.COKEHUB_SERVER_HOP
if type(previousRuntime) == 'table' and type(previousRuntime.Destroy) == 'function' then
    pcall(previousRuntime.Destroy)
end

return ServerHop.Start()
