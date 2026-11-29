--[[
    COKEHUB // BLOX FRUITS — UI MODULE
    Black/silver Exe panel with a real HOP page and target list.

    Core calls:
        local ui = UI.Build(Config, callbacks, Platform, Data)
        ui.Refresh(); ui.SetStatus(text); ui.SetScanReport(report)
        ui.Toggle(); ui.SetVisible(visible); ui.Destroy(); ui.Summary()

    Callbacks:
        OnToggle(key, value)
        OnChange(key, value)
        OnAction(name)
]]

local UI = {}
local clear = table.clear or function(target)
    for key in pairs(target) do
        target[key] = nil
    end
end

local Players = game:GetService('Players')
local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild('PlayerGui')
local TweenService = game:GetService('TweenService')
local UserInputService = game:GetService('UserInputService')

local GUI_NAME = 'CokehubBloxFruitsPanel'
local ONLY_IMAGE_ID = 'rbxassetid://90221964912586'
local UI_SCALE = 0.72

local State = {
    Built = false,
    Config = nil,
    Callbacks = {},
    Platform = {},
    Theme = nil,
    TogglePainters = {},
    CyclePainters = {},
    Pages = {},
    TabButtons = {},
    Connections = {},
    VisionTargets = {},
    VisionMode = false,
    ReportRows = {},
    ScreenGui = nil,
    Root = nil,
    MiniButton = nil,
    StatusLabel = nil,
    TargetSummary = nil,
    ReportRowsFrame = nil,
    LastReport = nil,
    Counts = { tabs = 0, toggles = 0, cycles = 0, steppers = 0, actions = 0 },
}

local PALETTES = {
    Anime = {
        Background = Color3.fromRGB(18, 0, 0),
        Panel = Color3.fromRGB(10, 10, 10),
        PanelHi = Color3.fromRGB(38, 38, 38),
        Accent = Color3.fromRGB(255, 255, 255),
        AccentAlt = Color3.fromRGB(255, 55, 55),
        Text = Color3.fromRGB(255, 255, 255),
        Dim = Color3.fromRGB(160, 160, 160),
        Stroke = Color3.fromRGB(105, 105, 105),
    },
    Dark = {
        Background = Color3.fromRGB(8, 10, 14),
        Panel = Color3.fromRGB(6, 7, 9),
        PanelHi = Color3.fromRGB(30, 34, 40),
        Accent = Color3.fromRGB(230, 236, 244),
        AccentAlt = Color3.fromRGB(70, 145, 255),
        Text = Color3.fromRGB(244, 247, 252),
        Dim = Color3.fromRGB(132, 142, 156),
        Stroke = Color3.fromRGB(78, 86, 98),
    },
    Sakura = {
        Background = Color3.fromRGB(24, 8, 20),
        Panel = Color3.fromRGB(12, 6, 12),
        PanelHi = Color3.fromRGB(50, 24, 44),
        Accent = Color3.fromRGB(255, 232, 244),
        AccentAlt = Color3.fromRGB(255, 118, 188),
        Text = Color3.fromRGB(255, 244, 250),
        Dim = Color3.fromRGB(178, 145, 166),
        Stroke = Color3.fromRGB(102, 66, 90),
    },
    Emerald = {
        Background = Color3.fromRGB(4, 20, 15),
        Panel = Color3.fromRGB(4, 10, 8),
        PanelHi = Color3.fromRGB(16, 46, 36),
        Accent = Color3.fromRGB(230, 255, 244),
        AccentAlt = Color3.fromRGB(70, 240, 168),
        Text = Color3.fromRGB(240, 255, 248),
        Dim = Color3.fromRGB(128, 176, 154),
        Stroke = Color3.fromRGB(58, 104, 84),
    },
}

local FRUIT_NAMES = {
    'Blox Fruit', 'Kitsune Fruit', 'Dragon Fruit', 'Dough Fruit',
    'Spirit Fruit', 'Magma Fruit', 'Buddha Fruit', 'Shadow Fruit',
    'Leviathan', 'Spin Fruit', 'Flame Fruit', 'Ice Fruit', 'Sand Fruit',
    'Dark Fruit', 'Rubber Fruit', 'Bomb Fruit', 'Spring Fruit',
}

local ITEM_NAMES = {
    'Chest', 'Blox Fruit Tool', 'Microchip', 'Bone', 'Electric Wing',
    'Electrical Cable', 'Radio', 'Cipher Puzzle Piece', 'Dragon Egg',
    'Cake Gate', 'Observation', 'Race Awakening', 'Research Material',
}

local function Connect(signal, fn)
    if not signal then
        return nil
    end
    local ok, connection = pcall(function()
        return signal:Connect(fn)
    end)
    if ok and connection then
        table.insert(State.Connections, connection)
    end
    return connection
end

local function Invoke(name, a, b)
    local callback = State.Callbacks[name]
    if type(callback) == 'function' then
        local ok, err = pcall(callback, a, b)
        if not ok then
            warn('[COKEHUB//UI] ' .. tostring(name) .. ': ' .. tostring(err))
        end
    end
end

local function ParentGui(gui, fallbackParent)
    pcall(function()
        if syn and type(syn.protect_gui) == 'function' then
            syn.protect_gui(gui)
        end
        if type(protect_gui) == 'function' then
            protect_gui(gui)
        end
    end)
    local ok, parented = pcall(function()
        if type(gethui) == 'function' then
            local hidden = gethui()
            if hidden then
                gui.Parent = hidden
                return true
            end
        end
        return false
    end)
    if not ok or not parented then
        gui.Parent = fallbackParent or PlayerGui
    end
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

local function Corner(instance, radius)
    New('UICorner', { CornerRadius = UDim.new(0, radius or 8) }, instance)
end

local function Stroke(instance, color, thickness, transparency)
    return New('UIStroke', {
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Color = color,
        Thickness = thickness or 1,
        Transparency = transparency or 0,
    }, instance)
end

local function AddGradient(instance, fromColor, toColor, rotation)
    pcall(function()
        New('UIGradient', {
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, fromColor),
                ColorSequenceKeypoint.new(1, toColor),
            }),
            Rotation = rotation or 0,
        }, instance)
    end)
end

local function NextOrder(page)
    local layout = page:FindFirstChildOfClass('UIListLayout')
    return layout and (#page:GetChildren() - 1) or 1
end

local function ChooseTheme(name)
    return PALETTES[name] or PALETTES.Anime
end

local function Reg(target, prop, solid, vision)
    table.insert(State.VisionTargets, { obj = target, prop = prop, solid = solid, vision = vision })
end

local function ApplyVision()
    for _, entry in ipairs(State.VisionTargets) do
        pcall(function()
            local goal = State.VisionMode and entry.vision or entry.solid
            TweenService:Create(entry.obj, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { [entry.prop] = goal }):Play()
        end)
    end
end

local function PaintChoice(button, active, theme)
    pcall(function()
        button.BackgroundColor3 = active and theme.Accent or theme.PanelHi
        button.TextColor3 = active and theme.Background or theme.Dim
    end)
end

function UI.Build(config, callbacks, platform, data)
    if State.Built then
        return UI
    end

    State.Config = config or {}
    State.Callbacks = callbacks or {}
    State.Platform = platform or {}
    State.Theme = ChooseTheme(State.Config.Theme or 'Anime')
    State.Built = true
    State.VisionTargets = {}
    State.ReportRows = {}
    State.VisionMode = false

    local theme = State.Theme
    local isMobile = State.Platform.IsMobile and true or false
    local platformTag = State.Platform.PlatformTag or tostring(State.Platform.Name or 'Unknown')
    local scale = isMobile and 0.58 or UI_SCALE

    for _, child in ipairs(PlayerGui:GetChildren()) do
        if child.Name == GUI_NAME then
            pcall(function() child:Destroy() end)
        end
    end

    local ScreenGui = New('ScreenGui', {
        Name = GUI_NAME,
        ResetOnSpawn = false,
        DisplayOrder = 10,
        IgnoreGuiInset = true,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    })
    ParentGui(ScreenGui, PlayerGui)
    State.ScreenGui = ScreenGui

    local rootWidth = 720
    local rootHeight = 500
    local sidebarWidth = 218

    local Root = New('Frame', {
        Name = 'Root',
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.new(0, rootWidth, 0, rootHeight),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        BackgroundColor3 = theme.Background,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Active = true,
        ZIndex = 1,
    }, ScreenGui)
    State.Root = Root
    Corner(Root, 22)
    Stroke(Root, theme.Accent, 1.5, 0.45)
    New('ImageLabel', {
        Name = 'BackgroundImage',
        Image = ONLY_IMAGE_ID,
        ScaleType = Enum.ScaleType.Crop,
        ImageTransparency = 0.62,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 1, 0),
        Position = UDim2.new(0, 0, 0, 0),
        ZIndex = 0,
    }, Root)
    New('UIScale', { Scale = scale }, Root)

    New('Frame', {
        Name = 'TopBar',
        Size = UDim2.new(1, 0, 0, 34),
        BackgroundColor3 = theme.Panel,
        BackgroundTransparency = 0.12,
        BorderSizePixel = 0,
        ZIndex = 8,
    }, Root)
    New('TextLabel', {
        Name = 'Title',
        Size = UDim2.new(0, 300, 1, 0),
        Position = UDim2.new(0, 14, 0, 0),
        BackgroundTransparency = 1,
        Text = 'COKEHUB // BLOX FRUITS — ' .. platformTag,
        TextColor3 = theme.Accent,
        Font = Enum.Font.GothamBlack,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 10,
    }, Root)

    local VisionButton = New('TextButton', {
        Name = 'VisionButton',
        Size = UDim2.new(0, 78, 0, 24),
        Position = UDim2.new(1, -180, 0, 5),
        BackgroundColor3 = theme.PanelHi,
        BorderSizePixel = 0,
        Text = 'VISION',
        TextColor3 = theme.Text,
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        AutoButtonColor = false,
        ZIndex = 20,
    }, Root)
    Corner(VisionButton, 12)
    local visionStroke = Stroke(VisionButton, theme.Stroke, 1, 0.35)
    Connect(VisionButton.MouseButton1Click, function()
        State.VisionMode = not State.VisionMode
        VisionButton.Text = State.VisionMode and 'SOLID' or 'VISION'
        VisionButton.TextColor3 = State.VisionMode and theme.Text or theme.Dim
        visionStroke.Color = State.VisionMode and theme.Accent or theme.Stroke
        ApplyVision()
    end)

    local CloseButton = New('TextButton', {
        Name = 'CloseButton',
        Size = UDim2.new(0, 26, 0, 24),
        Position = UDim2.new(1, -34, 0, 5),
        BackgroundColor3 = theme.PanelHi,
        BorderSizePixel = 0,
        Text = 'x',
        TextColor3 = theme.Text,
        Font = Enum.Font.GothamBold,
        TextSize = 15,
        AutoButtonColor = false,
        ZIndex = 20,
    }, Root)
    Corner(CloseButton, 12)
    Stroke(CloseButton, theme.Stroke, 1, 0.45)

    local MiniButton = New('TextButton', {
        Name = 'MiniButton',
        Size = UDim2.new(0, 112, 0, 28),
        Position = UDim2.new(1, -126, 0, 26),
        BackgroundColor3 = theme.Background,
        BorderSizePixel = 0,
        Text = 'COKEHUB',
        TextColor3 = theme.Text,
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        Visible = false,
        ZIndex = 20,
    }, ScreenGui)
    State.MiniButton = MiniButton
    Corner(MiniButton, 14)
    Stroke(MiniButton, theme.Stroke, 1.2, 0.35)

    Connect(CloseButton.MouseButton1Click, function()
        Root.Visible = false
        MiniButton.Visible = true
    end)
    Connect(MiniButton.MouseButton1Click, function()
        Root.Visible = true
        MiniButton.Visible = false
    end)

    local dragging = false
    local dragStart = nil
    local startPosition = nil

    Connect(Root.InputBegan, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPosition = Root.Position
        end
    end)
    Connect(UserInputService.InputChanged, function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            Root.Position = UDim2.new(
                startPosition.X.Scale,
                startPosition.X.Offset + delta.X,
                startPosition.Y.Scale,
                startPosition.Y.Offset + delta.Y
            )
        end
    end)
    Connect(UserInputService.InputEnded, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)

    local Sidebar = New('Frame', {
        Name = 'Sidebar',
        Size = UDim2.new(0, sidebarWidth, 1, -34),
        Position = UDim2.new(0, 0, 0, 34),
        BackgroundColor3 = theme.Background,
        BackgroundTransparency = 0,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        ZIndex = 2,
    }, Root)

    local SidebarImage = New('ImageLabel', {
        Name = 'SidebarImage',
        Image = ONLY_IMAGE_ID,
        ScaleType = Enum.ScaleType.Crop,
        ImageTransparency = 0.26,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 1, 0),
        ZIndex = 2,
    }, Sidebar)
    local SidebarScrim = New('Frame', {
        Name = 'SidebarScrim',
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = theme.Background,
        BackgroundTransparency = 0.08,
        BorderSizePixel = 0,
        ZIndex = 3,
    }, Sidebar)
    AddGradient(SidebarScrim, theme.Background, theme.Panel, 90)
    Reg(SidebarImage, 'ImageTransparency', 0.26, 0.55)
    Reg(SidebarScrim, 'BackgroundTransparency', 0.08, 0.68)

    local TabList = New('Frame', {
        Name = 'TabList',
        Size = UDim2.new(1, -24, 1, -92),
        Position = UDim2.new(0, 12, 0, 18),
        BackgroundTransparency = 1,
        ZIndex = 10,
    }, Sidebar)
    New('UIListLayout', {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 8),
        VerticalAlignment = Enum.VerticalAlignment.Center,
    }, TabList)

    local brand = New('Frame', {
        Name = 'Brand',
        Size = UDim2.new(1, -24, 0, 48),
        Position = UDim2.new(0, 12, 1, -64),
        BackgroundTransparency = 1,
        ZIndex = 10,
    }, Sidebar)
    New('TextLabel', {
        Text = 'BLOX FRUITS',
        BackgroundTransparency = 1,
        Font = Enum.Font.GothamBlack,
        TextColor3 = theme.Text,
        TextSize = 17,
        TextXAlignment = Enum.TextXAlignment.Left,
        Size = UDim2.new(1, 0, 0, 22),
        ZIndex = 11,
    }, brand)
    New('TextLabel', {
        Text = 'EXE PANEL // ' .. platformTag,
        BackgroundTransparency = 1,
        Font = Enum.Font.Gotham,
        TextColor3 = theme.Dim,
        TextSize = 9,
        TextXAlignment = Enum.TextXAlignment.Left,
        Size = UDim2.new(1, 0, 0, 16),
        Position = UDim2.new(0, 0, 0, 24),
        ZIndex = 11,
    }, brand)

    local Content = New('Frame', {
        Name = 'Content',
        Size = UDim2.new(1, -sidebarWidth, 1, -34),
        Position = UDim2.new(0, sidebarWidth, 0, 34),
        BackgroundColor3 = theme.Panel,
        BackgroundTransparency = 0.08,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        ZIndex = 4,
    }, Root)
    Reg(Content, 'BackgroundTransparency', 0.08, 0.62)

    local PageHolder = New('Frame', {
        Name = 'PageHolder',
        Size = UDim2.new(1, -26, 1, -24),
        Position = UDim2.new(0, 13, 0, 12),
        BackgroundTransparency = 1,
        ZIndex = 5,
    }, Content)

    local function AddPage(name)
        local page = New('ScrollingFrame', {
            Name = name,
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ScrollBarThickness = 2,
            ScrollBarImageColor3 = theme.Accent,
            ScrollBarImageTransparency = 0.4,
            CanvasSize = UDim2.new(0, 0, 0, 0),
            ZIndex = 6,
        }, PageHolder)
        local layout = New('UIListLayout', {
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, 8),
        }, page)
        New('UIPadding', {
            PaddingBottom = UDim.new(0, 12),
            PaddingLeft = UDim.new(0, 2),
            PaddingRight = UDim.new(0, 2),
        }, page)
        Connect(layout:GetPropertyChangedSignal('AbsoluteContentSize'), function()
            page.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 12)
        end)
        page.Visible = false
        State.Pages[name] = page
        return page
    end

    local MainPage = AddPage('Main')
    local HopPage = AddPage('Hop')
    local FarmPage = AddPage('Farm')
    local BossPage = AddPage('Boss')
    local CollectPage = AddPage('Collect')
    local VisualPage = AddPage('Visuals')
    local SettingsPage = AddPage('Settings')
    MainPage.Visible = true

    local function MakeTab(name, page, order)
        State.Counts.tabs = State.Counts.tabs + 1
        local button = New('TextButton', {
            Name = name .. 'Tab',
            Size = UDim2.new(1, 0, 0, 38),
            BackgroundColor3 = theme.PanelHi,
            BackgroundTransparency = 0.1,
            BorderSizePixel = 0,
            Text = name,
            TextColor3 = theme.Text,
            Font = Enum.Font.GothamBold,
            TextSize = 12,
            AutoButtonColor = false,
            LayoutOrder = order,
            ZIndex = 12,
        }, TabList)
        Corner(button, 11)
        local tabStroke = Stroke(button, theme.Stroke, 1, 0.55)
        Reg(button, 'BackgroundTransparency', 0.1, 0.58)
        Reg(tabStroke, 'Transparency', 0.55, 0.85)

        Connect(button.MouseButton1Click, function()
            for _, entry in ipairs(State.TabButtons) do
                entry.Button.BackgroundColor3 = theme.PanelHi
                entry.Button.TextColor3 = theme.Text
                entry.Page.Visible = false
                pcall(function()
                    entry.Button.BackgroundTransparency = State.VisionMode and 0.58 or 0.1
                    local stroke = entry.Button:FindFirstChildOfClass('UIStroke')
                    if stroke then
                        stroke.Transparency = State.VisionMode and 0.85 or 0.55
                    end
                end)
            end
            button.BackgroundColor3 = theme.Accent
            button.BackgroundTransparency = 0
            button.TextColor3 = theme.Background
            tabStroke.Color = theme.Accent
            tabStroke.Transparency = 0
            page.Visible = true
        end)

        table.insert(State.TabButtons, { Button = button, Page = page })
        return button
    end

    local mainTab = MakeTab('Main', MainPage, 1)
    mainTab.BackgroundColor3 = theme.Accent
    mainTab.BackgroundTransparency = 0
    mainTab.TextColor3 = theme.Background
    MakeTab('Hop', HopPage, 2)
    MakeTab('Farm', FarmPage, 3)
    MakeTab('Boss', BossPage, 4)
    MakeTab('Collect', CollectPage, 5)
    MakeTab('Visuals', VisualPage, 6)
    MakeTab('Settings', SettingsPage, 7)

    local function AddSection(page, title)
        local holder = New('Frame', {
            Size = UDim2.new(1, 0, 0, 28),
            BackgroundTransparency = 1,
            LayoutOrder = NextOrder(page),
            ZIndex = 7,
        }, page)
        local bar = New('Frame', {
            Size = UDim2.new(0, 3, 0, 15),
            Position = UDim2.new(0, 0, 0, 6),
            BackgroundColor3 = theme.AccentAlt,
            BorderSizePixel = 0,
            ZIndex = 8,
        }, holder)
        Corner(bar, 2)
        New('TextLabel', {
            Size = UDim2.new(1, -12, 1, 0),
            Position = UDim2.new(0, 12, 0, 0),
            BackgroundTransparency = 1,
            Text = title,
            TextColor3 = theme.Accent,
            Font = Enum.Font.GothamBold,
            TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 8,
        }, holder)
        return holder
    end

    local function AddInfo(page, text, height, color)
        return New('TextLabel', {
            Size = UDim2.new(1, 0, 0, height or 28),
            BackgroundTransparency = 1,
            Font = Enum.Font.Gotham,
            Text = text,
            TextColor3 = color or theme.Dim,
            TextSize = 10,
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left,
            LayoutOrder = NextOrder(page),
            ZIndex = 7,
        }, page)
    end

    local function MakeChoiceButton(parent, text, width, order)
        local button = New('TextButton', {
            Size = UDim2.new(0, width, 0, 26),
            BackgroundColor3 = theme.PanelHi,
            BorderSizePixel = 0,
            Text = text,
            TextColor3 = theme.Dim,
            Font = Enum.Font.GothamBold,
            TextSize = 10,
            AutoButtonColor = false,
            LayoutOrder = order or 0,
            ZIndex = 9,
        }, parent)
        Corner(button, 13)
        return button
    end

    local function AddToggle(page, label, key)
        State.Counts.toggles = State.Counts.toggles + 1
        local row = New('Frame', {
            Size = UDim2.new(1, 0, 0, 34),
            BackgroundTransparency = 1,
            LayoutOrder = NextOrder(page),
            ZIndex = 7,
        }, page)
        New('TextLabel', {
            Size = UDim2.new(0.5, 0, 1, 0),
            BackgroundTransparency = 1,
            Text = label,
            TextColor3 = theme.Text,
            Font = Enum.Font.Gotham,
            TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 8,
        }, row)
        local holder = New('Frame', {
            Size = UDim2.new(0.5, -8, 0, 28),
            Position = UDim2.new(0.5, 8, 0, 3),
            BackgroundTransparency = 1,
            ZIndex = 8,
        }, row)
        New('UIListLayout', {
            FillDirection = Enum.FillDirection.Horizontal,
            Padding = UDim.new(0, 6),
            HorizontalAlignment = Enum.HorizontalAlignment.Right,
            VerticalAlignment = Enum.VerticalAlignment.Center,
        }, holder)

        local offButton = MakeChoiceButton(holder, 'OFF', 52, 1)
        local onButton = MakeChoiceButton(holder, 'ON', 52, 2)

        local function paint()
            local active = State.Config[key] and true or false
            PaintChoice(offButton, not active, theme)
            PaintChoice(onButton, active, theme)
        end

        Connect(offButton.MouseButton1Click, function()
            State.Config[key] = false
            paint()
            Invoke('OnToggle', key, false)
        end)
        Connect(onButton.MouseButton1Click, function()
            State.Config[key] = true
            paint()
            Invoke('OnToggle', key, true)
        end)

        State.TogglePainters[key] = State.TogglePainters[key] or {}
        table.insert(State.TogglePainters[key], paint)
        paint()
        return row
    end

    local function AddCycle(page, label, key, values)
        State.Counts.cycles = State.Counts.cycles + 1
        local row = New('Frame', {
            Size = UDim2.new(1, 0, 0, 34),
            BackgroundTransparency = 1,
            LayoutOrder = NextOrder(page),
            ZIndex = 7,
        }, page)
        New('TextLabel', {
            Size = UDim2.new(0.45, 0, 1, 0),
            BackgroundTransparency = 1,
            Text = label,
            TextColor3 = theme.Text,
            Font = Enum.Font.Gotham,
            TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 8,
        }, row)

        local minus = MakeChoiceButton(row, '<', 30, 1)
        minus.Position = UDim2.new(0.5, 0, 0, 3)
        local valueButton = MakeChoiceButton(row, tostring(State.Config[key]), 170, 2)
        valueButton.Position = UDim2.new(0.5, 36, 0, 3)
        local plus = MakeChoiceButton(row, '>', 30, 3)
        plus.Position = UDim2.new(1, -30, 0, 3)

        local function currentIndex()
            for index, value in ipairs(values) do
                if value == State.Config[key] then
                    return index
                end
            end
            return 1
        end

        local function paint()
            valueButton.Text = tostring(State.Config[key])
        end

        local function shift(delta)
            local index = currentIndex() + delta
            if index < 1 then index = #values end
            if index > #values then index = 1 end
            State.Config[key] = values[index]
            paint()
            Invoke('OnChange', key, State.Config[key])
        end

        Connect(minus.MouseButton1Click, function() shift(-1) end)
        Connect(valueButton.MouseButton1Click, function() shift(1) end)
        Connect(plus.MouseButton1Click, function() shift(1) end)

        State.CyclePainters[key] = State.CyclePainters[key] or {}
        table.insert(State.CyclePainters[key], paint)
        paint()
        return row
    end

    local function AddStepper(page, label, key, minValue, maxValue, step)
        State.Counts.steppers = State.Counts.steppers + 1
        local row = New('Frame', {
            Size = UDim2.new(1, 0, 0, 34),
            BackgroundColor3 = theme.PanelHi,
            BackgroundTransparency = 0.08,
            LayoutOrder = NextOrder(page),
            ZIndex = 7,
        }, page)
        Corner(row, 8)
        New('TextLabel', {
            Size = UDim2.new(0.5, 0, 1, 0),
            BackgroundTransparency = 1,
            Text = label,
            TextColor3 = theme.Text,
            Font = Enum.Font.Gotham,
            TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 8,
        }, row)

        local minus = MakeChoiceButton(row, '-', 30, 1)
        minus.Position = UDim2.new(0.5, 0, 0, 4)
        local valueLabel = New('TextLabel', {
            Size = UDim2.new(0, 108, 0, 26),
            Position = UDim2.new(0.5, 36, 0, 4),
            BackgroundTransparency = 1,
            Text = tostring(State.Config[key]),
            TextColor3 = theme.Accent,
            Font = Enum.Font.GothamBold,
            TextSize = 10,
            ZIndex = 8,
        }, row)
        local plus = MakeChoiceButton(row, '+', 30, 3)
        plus.Position = UDim2.new(1, -30, 0, 4)

        local function paint()
            local value = State.Config[key]
            if type(value) == 'number' then
                value = math.floor(value * 100 + 0.5) / 100
            end
            valueLabel.Text = tostring(value)
        end

        local function change(delta)
            local value = tonumber(State.Config[key]) or minValue
            if value + delta < minValue then value = minValue
            elseif value + delta > maxValue then value = maxValue
            else value = value + delta end
            State.Config[key] = value
            paint()
            Invoke('OnChange', key, value)
        end

        Connect(minus.MouseButton1Click, function() change(-step) end)
        Connect(plus.MouseButton1Click, function() change(step) end)

        State.CyclePainters[key] = State.CyclePainters[key] or {}
        table.insert(State.CyclePainters[key], paint)
        paint()
        return row
    end

    local function AddButton(page, label, actionName, accent)
        State.Counts.actions = State.Counts.actions + 1
        local row = New('Frame', {
            Size = UDim2.new(1, 0, 0, 34),
            BackgroundTransparency = 1,
            LayoutOrder = NextOrder(page),
            ZIndex = 7,
        }, page)
        New('TextLabel', {
            Size = UDim2.new(0.58, 0, 1, 0),
            BackgroundTransparency = 1,
            Text = label,
            TextColor3 = accent and theme.AccentAlt or theme.Text,
            Font = Enum.Font.Gotham,
            TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 8,
        }, row)
        local runButton = MakeChoiceButton(row, 'RUN', 66, 2)
        runButton.Position = UDim2.new(1, -66, 0, 4)
        Connect(runButton.MouseButton1Click, function()
            Invoke('OnAction', actionName)
        end)
        return row
    end

    AddSection(MainPage, 'RUNTIME')
    AddToggle(MainPage, 'Master Switch', 'Master')
    AddToggle(MainPage, 'Auto Farm', 'AutoFarm')
    AddToggle(MainPage, 'Auto Quest', 'AutoQuest')
    AddToggle(MainPage, 'Fast Attack', 'FastAttack')
    AddToggle(MainPage, 'Auto Stats', 'AutoStats')
    AddToggle(MainPage, 'Boss Farm', 'AutoBoss')
    AddInfo(MainPage, 'Auto Quest va al NPC, toma la mision y luego va al mob.', 28)
    AddInfo(MainPage, 'Master ON activa el loop principal de farm y quest.', 28)
    State.StatusLabel = AddInfo(MainPage, 'Status: waiting for loop', 52, theme.Accent)
    AddButton(MainPage, 'Save Config', 'SaveConfig')
    AddButton(MainPage, 'Go Quest NPC', 'GoQuestNPC')
    AddButton(MainPage, 'Start Quest Now', 'StartQuestNow')
    AddButton(MainPage, 'Diagnostics', 'Diagnostics')
    AddButton(MainPage, 'Stop All', 'StopAll', true)

    AddSection(HopPage, 'SERVER HOP + SCAN')
    AddToggle(HopPage, 'Auto Hop', 'AutoHop')
    AddToggle(HopPage, 'Hop On Empty', 'HopOnEmpty')
    AddStepper(HopPage, 'Hop delay', 'HopDelay', 1, 120, 1)
    AddStepper(HopPage, 'Max attempts', 'MaxHopAttempts', 1, 30, 1)
    AddButton(HopPage, 'Hop Now', 'HopNow', true)
    AddButton(HopPage, 'Scan Targets', 'ScanTargets')
    AddButton(HopPage, 'RUN Hop File', 'RunHopFile', true)
    AddButton(HopPage, 'Auto Hop ON', 'AutoHopOn')
    AddButton(HopPage, 'Auto Hop OFF', 'AutoHopOff')
    AddButton(HopPage, 'Stop Hop', 'StopHop', true)

    AddSection(HopPage, 'TARGET LIST // K L X')
    State.TargetSummary = AddInfo(HopPage, 'SCAN: waiting', 42, theme.Accent)
    AddInfo(HopPage, 'FRUITS: ' .. table.concat(FRUIT_NAMES, ' | '), 56)
    local bossNames = {}
    for _, boss in ipairs((data and data.BOSS_TABLE) or {}) do
        table.insert(bossNames, boss.name)
    end
    if #bossNames == 0 then
        bossNames = { 'Buggy', 'Choo Choo', 'Cake Prince', 'Dough King' }
    end
    AddInfo(HopPage, 'BOSSES: ' .. table.concat(bossNames, ' | '), 56)
    AddInfo(HopPage, 'ITEMS: ' .. table.concat(ITEM_NAMES, ' | '), 56)
    State.ReportRowsFrame = New('Frame', {
        Size = UDim2.new(1, 0, 0, 220),
        BackgroundTransparency = 1,
        LayoutOrder = NextOrder(HopPage),
        ZIndex = 7,
    }, HopPage)
    New('UIListLayout', {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 4),
    }, State.ReportRowsFrame)
    AddInfo(State.ReportRowsFrame, 'Found targets appear here after SCAN.', 22)

    AddSection(FarmPage, 'FARMING')
    AddStepper(FarmPage, 'Loop wait', 'LoopWait', 0.05, 1, 0.01)
    AddStepper(FarmPage, 'Tween speed', 'TweenSpeed', 60, 600, 10)
    AddStepper(FarmPage, 'Max tween time', 'MaxTweenTime', 1, 20, 1)
    AddStepper(FarmPage, 'Farm distance', 'FarmDistance', 2, 40, 1)
    AddStepper(FarmPage, 'Kill radius', 'KillRadius', 10, 150, 5)
    AddStepper(FarmPage, 'Walk speed', 'WalkSpeed', 16, 200, 2)

    AddSection(BossPage, 'BOSSES')
    AddCycle(BossPage, 'Boss', 'BossName', {
        'Any Boss', 'Jeremy Hector', 'Buggy', 'Choo Choo', 'Skeleton Commander',
        'Suzaku', 'rip_indra True Form', 'Dough King', 'Cake Prince',
        'Kitsune Queen', 'Terror Machete', 'Leviathan', 'Beautiful Pirate',
        'Long Ma', 'Demon Remnant',
    })
    AddInfo(BossPage, 'Boss farm va al spawn y usa entrance cuando hace falta.', 28)
    AddButton(BossPage, 'Server Hop Now', 'HopNow', true)

    AddSection(CollectPage, 'COLLECTORS')
    AddToggle(CollectPage, 'Auto Chest', 'AutoChest')
    AddToggle(CollectPage, 'Auto Fruit', 'AutoFruit')
    AddToggle(CollectPage, 'Store Fruit Tools', 'AutoStoreFruit')
    AddToggle(CollectPage, 'Redeem Codes', 'AutoRedeemCodes')

    AddSection(VisualPage, 'VISUALS')
    AddToggle(VisualPage, 'ESP', 'ESP')
    AddToggle(VisualPage, 'Players', 'ESPPlayers')
    AddToggle(VisualPage, 'Enemies', 'ESPEnemies')
    AddToggle(VisualPage, 'Fruits', 'ESPFruits')
    AddToggle(VisualPage, 'Chests', 'ESPChests')
    AddCycle(VisualPage, 'Theme', 'Theme', { 'Anime', 'Dark', 'Sakura', 'Emerald' })

    AddSection(SettingsPage, 'QUALITY OF LIFE')
    AddToggle(SettingsPage, 'Anti AFK', 'AntiAFK')
    AddToggle(SettingsPage, 'Infinite Jump', 'InfiniteJump')
    AddToggle(SettingsPage, 'No Clip', 'NoClip')
    AddToggle(SettingsPage, 'Hotkeys', 'Hotkeys')
    AddToggle(SettingsPage, 'Auto Recover', 'AutoRecover')
    AddStepper(SettingsPage, 'Stat points per tick', 'StatPointsPerTick', 1, 50, 1)
    AddInfo(SettingsPage, 'PC: RightShift master | F farm | Q quest | E boss | T stats', 28)
    AddInfo(SettingsPage, 'PC: C chest | V fruit | H hop | K scan | L auto hop | G ESP | N noclip', 28)
    AddInfo(SettingsPage, 'PC: R entrance | P panel | X stop all', 28)
    AddInfo(SettingsPage, 'Platform: ' .. platformTag, 28)

    ApplyVision()
    return UI
end

function UI.Refresh()
    if not State.Built then return false end
    for _, painters in pairs(State.TogglePainters) do
        for _, paint in ipairs(painters) do
            pcall(paint)
        end
    end
    for _, painters in pairs(State.CyclePainters) do
        for _, paint in ipairs(painters) do
            pcall(paint)
        end
    end
    return true
end

function UI.SetStatus(text)
    if State.StatusLabel then
        pcall(function()
            State.StatusLabel.Text = tostring(text)
        end)
        return true
    end
    return false
end

function UI.SetScanReport(report)
    State.LastReport = report
    if State.TargetSummary then
        local text = type(report) == 'table' and report.text or 'SCAN: waiting'
        pcall(function()
            State.TargetSummary.Text = tostring(text)
        end)
    end
    if not State.ReportRowsFrame then
        return false
    end

    for _, row in ipairs(State.ReportRows) do
        pcall(function() row:Destroy() end)
    end
    clear(State.ReportRows)

    local found = type(report) == 'table' and report.found or nil
    if type(found) ~= 'table' or #found == 0 then
        local label = New('TextLabel', {
            Size = UDim2.new(1, 0, 0, 22),
            BackgroundTransparency = 1,
            Text = 'No live targets in range.',
            TextColor3 = State.Theme and State.Theme.Dim or Color3.new(0.6, 0.6, 0.6),
            Font = Enum.Font.Gotham,
            TextSize = 10,
            TextXAlignment = Enum.TextXAlignment.Left,
            LayoutOrder = 99,
            ZIndex = 8,
        }, State.ReportRowsFrame)
        table.insert(State.ReportRows, label)
        return true
    end

    for index, entry in ipairs(found) do
        local distance = tonumber(entry.distance) or 0
        local label = New('TextLabel', {
            Size = UDim2.new(1, 0, 0, 22),
            BackgroundTransparency = 1,
            Text = string.format('%d. [%s] %s | %d studs', index,
                tostring(entry.kind or 'Target'), tostring(entry.name or '?'), math.floor(distance)),
            TextColor3 = State.Theme and State.Theme.Text or Color3.new(1, 1, 1),
            Font = Enum.Font.Gotham,
            TextSize = 10,
            TextXAlignment = Enum.TextXAlignment.Left,
            LayoutOrder = index,
            ZIndex = 8,
        }, State.ReportRowsFrame)
        table.insert(State.ReportRows, label)
        if index >= 24 then break end
    end
    return true
end

function UI.Toggle()
    if State.ScreenGui then
        State.ScreenGui.Enabled = not State.ScreenGui.Enabled
        return State.ScreenGui.Enabled
    end
    return false
end

function UI.SetVisible(visible)
    if State.ScreenGui then
        State.ScreenGui.Enabled = visible and true or false
        return true
    end
    return false
end

function UI.GetLastReport()
    return State.LastReport
end

function UI.Summary()
    local summary = {}
    for key, value in pairs(State.Counts) do
        summary[key] = value
    end
    summary.built = State.Built
    summary.platform = State.Platform.PlatformTag or State.Platform.Name or 'Unknown'
    summary.theme = State.Config and State.Config.Theme or nil
    summary.onlyImage = ONLY_IMAGE_ID
    summary.dockButtons = 0
    return summary
end

function UI.Destroy()
    for _, connection in ipairs(State.Connections) do
        pcall(function() connection:Disconnect() end)
    end
    clear(State.Connections)
    if State.ScreenGui then
        pcall(function() State.ScreenGui:Destroy() end)
    end
    State.Built = false
    State.ScreenGui = nil
    State.Root = nil
    State.MiniButton = nil
    State.StatusLabel = nil
    State.TargetSummary = nil
    State.ReportRowsFrame = nil
    State.LastReport = nil
    State.ReportRows = {}
    State.TogglePainters = {}
    State.CyclePainters = {}
    State.Pages = {}
    State.TabButtons = {}
    State.VisionTargets = {}
    State.VisionMode = false
    State.Counts = { tabs = 0, toggles = 0, cycles = 0, steppers = 0, actions = 0 }
    return true
end

return UI
