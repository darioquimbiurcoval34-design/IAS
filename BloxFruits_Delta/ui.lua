--[[
    COKEHUB // BLOX FRUITS — UI MODULE
    Exe-style black/silver panel adapted to the Blox Fruits core.
    Sidebar art and root backdrop are rbxassetid images from the supplied files.

    Core calls:
        local ui = UI.Build(Config, callbacks, Platform, Data)
        ui.Refresh(); ui.SetStatus(text); ui.Toggle(); ui.Destroy(); ui.Summary()

    Callbacks:
        OnToggle(key, value)
        OnChange(key, value)
        OnAction(name)
]]

local UI = {}
local Players = game:GetService('Players')
local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild('PlayerGui')
local TweenService = game:GetService('TweenService')
local UserInputService = game:GetService('UserInputService')

local GUI_NAME = 'CokehubBloxFruitsPanel'
local DOCK_NAME = GUI_NAME .. 'Dock'
local MAIN_BACKGROUND_ID = 'rbxassetid://90221964912586'
local SIDEBAR_ART_IDS = {
    'rbxassetid://105212530001055',
    'rbxassetid://119441900157648',
}
local LOGO_IMAGE_ID = 'rbxasset://e108b292ebba4c47d7bac2a9aef23afa/hookduels_logo.png'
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
    ScreenGui = nil,
    DockGui = nil,
    Root = nil,
    MiniButton = nil,
    StatusLabel = nil,
    Counts = { tabs = 0, toggles = 0, cycles = 0, steppers = 0, actions = 0, dockButtons = 0 },
}

local PALETTES = {
    Anime = {
        Background = Color3.fromRGB(20, 0, 0),
        Panel = Color3.fromRGB(12, 12, 12),
        PanelHi = Color3.fromRGB(40, 40, 40),
        Accent = Color3.fromRGB(255, 255, 255),
        AccentAlt = Color3.fromRGB(255, 50, 50),
        Text = Color3.fromRGB(255, 255, 255),
        Dim = Color3.fromRGB(150, 150, 150),
        Stroke = Color3.fromRGB(90, 90, 90),
    },
    Dark = {
        Background = Color3.fromRGB(12, 14, 18),
        Panel = Color3.fromRGB(8, 9, 12),
        PanelHi = Color3.fromRGB(34, 38, 46),
        Accent = Color3.fromRGB(225, 232, 240),
        AccentAlt = Color3.fromRGB(80, 150, 255),
        Text = Color3.fromRGB(245, 248, 252),
        Dim = Color3.fromRGB(130, 140, 155),
        Stroke = Color3.fromRGB(80, 88, 100),
    },
    Sakura = {
        Background = Color3.fromRGB(28, 10, 24),
        Panel = Color3.fromRGB(14, 8, 14),
        PanelHi = Color3.fromRGB(58, 28, 50),
        Accent = Color3.fromRGB(255, 235, 245),
        AccentAlt = Color3.fromRGB(255, 120, 190),
        Text = Color3.fromRGB(255, 246, 251),
        Dim = Color3.fromRGB(190, 150, 175),
        Stroke = Color3.fromRGB(110, 70, 95),
    },
    Emerald = {
        Background = Color3.fromRGB(5, 24, 18),
        Panel = Color3.fromRGB(6, 14, 11),
        PanelHi = Color3.fromRGB(18, 52, 40),
        Accent = Color3.fromRGB(232, 255, 244),
        AccentAlt = Color3.fromRGB(70, 240, 170),
        Text = Color3.fromRGB(242, 255, 248),
        Dim = Color3.fromRGB(130, 180, 158),
        Stroke = Color3.fromRGB(60, 110, 88),
    },
}

local function Connect(signal, fn)
    local ok, conn = pcall(function()
        return signal:Connect(fn)
    end)
    if ok and conn then
        table.insert(State.Connections, conn)
    end
    return conn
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
    State.VisionMode = false

    local theme = State.Theme
    local isMobile = State.Platform.IsMobile and true or false
    local platformTag = State.Platform.PlatformTag or tostring(State.Platform.Name or 'Unknown')
    local scale = isMobile and 0.58 or UI_SCALE

    for _, child in ipairs(PlayerGui:GetChildren()) do
        if child.Name == GUI_NAME or child.Name == DOCK_NAME then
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
    local sidebarWidth = 240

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
    Corner(Root, 24)
    Stroke(Root, theme.Accent, 1.5, 0.5)
    New('UIScale', { Scale = scale }, Root)

    local Backdrop = New('ImageLabel', {
        Name = 'Backdrop',
        Image = MAIN_BACKGROUND_ID,
        ScaleType = Enum.ScaleType.Crop,
        ImageTransparency = 0.82,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 1, 0),
        ZIndex = 0,
    }, Root)

    local RootScrim = New('Frame', {
        Name = 'RootScrim',
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = theme.Background,
        BackgroundTransparency = 0.35,
        BorderSizePixel = 0,
        ZIndex = 1,
    }, Root)
    Reg(RootScrim, 'BackgroundTransparency', 0.35, 0.72)
    Reg(Backdrop, 'ImageTransparency', 0.82, 0.55)

    local dragging = false
    local dragStart = nil
    local startPosition = nil

    Connect(Root.InputBegan, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPosition = Root.Position
        end
    end)
    Connect(UserInputService.InputChanged, function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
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
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)

    local Sidebar = New('Frame', {
        Name = 'Sidebar',
        Size = UDim2.new(0, sidebarWidth, 1, 0),
        Position = UDim2.new(0, 0, 0, 0),
        BackgroundColor3 = theme.Background,
        BackgroundTransparency = 0,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        ZIndex = 2,
    }, Root)

    local SidebarArt = New('ImageLabel', {
        Name = 'SidebarArt',
        Image = SIDEBAR_ART_IDS[math.random(1, #SIDEBAR_ART_IDS)],
        ScaleType = Enum.ScaleType.Crop,
        ImageTransparency = 0.38,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 1, 0),
        ZIndex = 2,
    }, Sidebar)

    local SidebarScrim = New('Frame', {
        Name = 'SidebarScrim',
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = theme.Background,
        BackgroundTransparency = 0.05,
        BorderSizePixel = 0,
        ZIndex = 3,
    }, Sidebar)
    AddGradient(SidebarScrim, theme.Background, theme.Panel, 90)
    Reg(SidebarScrim, 'BackgroundTransparency', 0.05, 0.6)
    Reg(SidebarArt, 'ImageTransparency', 0.38, 0.25)

    local TabList = New('Frame', {
        Name = 'TabList',
        Size = UDim2.new(1, -30, 0, 330),
        Position = UDim2.new(0, 15, 0, 42),
        BackgroundTransparency = 1,
        ZIndex = 10,
    }, Sidebar)
    local tabLayout = New('UIListLayout', {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 12),
        VerticalAlignment = Enum.VerticalAlignment.Center,
    }, TabList)

    local BrandBox = New('Frame', {
        Name = 'BrandBox',
        Size = UDim2.new(1, -30, 0, 58),
        Position = UDim2.new(0, 15, 1, -74),
        BackgroundTransparency = 1,
        ZIndex = 10,
    }, Sidebar)
    local BrandLogo = New('ImageLabel', {
        Name = 'BrandLogo',
        Image = LOGO_IMAGE_ID,
        BackgroundTransparency = 1,
        ScaleType = Enum.ScaleType.Crop,
        ImageTransparency = 0.12,
        Size = UDim2.new(0, 44, 0, 44),
        Position = UDim2.new(0, -4, 0, 7),
        ZIndex = 11,
    }, BrandBox)
    Corner(BrandLogo, 8)
    New('TextLabel', {
        Text = 'BLOX FRUITS',
        BackgroundTransparency = 1,
        Font = Enum.Font.GothamBold,
        TextColor3 = theme.Text,
        TextSize = 18,
        TextXAlignment = Enum.TextXAlignment.Left,
        Size = UDim2.new(1, -48, 0, 22),
        Position = UDim2.new(0, 48, 0, 0),
        ZIndex = 11,
    }, BrandBox)
    New('TextLabel', {
        Text = 'COKEHUB // ' .. platformTag,
        BackgroundTransparency = 1,
        Font = Enum.Font.Gotham,
        TextColor3 = theme.Dim,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Left,
        Size = UDim2.new(1, -48, 0, 16),
        Position = UDim2.new(0, 48, 0, 22),
        ZIndex = 11,
    }, BrandBox)
    local brandLine = New('Frame', {
        Size = UDim2.new(0.55, 0, 0, 2),
        Position = UDim2.new(0, 0, 1, -4),
        BackgroundColor3 = theme.Accent,
        BorderSizePixel = 0,
        ZIndex = 11,
    }, BrandBox)
    Corner(brandLine, 2)

    local Content = New('Frame', {
        Name = 'Content',
        Size = UDim2.new(1, -sidebarWidth, 1, 0),
        Position = UDim2.new(0, sidebarWidth, 0, 0),
        BackgroundColor3 = theme.Panel,
        BackgroundTransparency = 0.12,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        ZIndex = 4,
    }, Root)
    Reg(Content, 'BackgroundTransparency', 0.12, 0.55)

    local PageHolder = New('Frame', {
        Name = 'PageHolder',
        Size = UDim2.new(1, -32, 1, -32),
        Position = UDim2.new(0, 16, 0, 16),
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
            AutomaticSize = Enum.AutomaticSize.Y,
            ZIndex = 6,
        }, PageHolder)
        New('UIListLayout', {
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, 8),
        }, page)
        page.Visible = false
        State.Pages[name] = page
        return page
    end

    local MainPage = AddPage('Main')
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
            Size = UDim2.new(1, 0, 0, 40),
            BackgroundColor3 = theme.PanelHi,
            BackgroundTransparency = 0.1,
            BorderSizePixel = 0,
            Text = name,
            TextColor3 = theme.Text,
            Font = Enum.Font.GothamBold,
            TextSize = 13,
            AutoButtonColor = false,
            LayoutOrder = order,
            ZIndex = 12,
        }, TabList)
        Corner(button, 12)
        local tabStroke = Stroke(button, theme.Stroke, 1, 0.6)
        Reg(button, 'BackgroundTransparency', 0.1, 0.55)
        Reg(tabStroke, 'Transparency', 0.6, 0.85)

        Connect(button.MouseButton1Click, function()
            for _, entry in ipairs(State.TabButtons) do
                entry.Button.BackgroundColor3 = theme.PanelHi
                entry.Button.TextColor3 = theme.Text
                entry.Page.Visible = false
                pcall(function()
                    entry.Button.BackgroundTransparency = State.VisionMode and 0.55 or 0.1
                    local stroke = entry.Button:FindFirstChildOfClass('UIStroke')
                    if stroke then stroke.Transparency = State.VisionMode and 0.85 or 0.6 end
                end)
            end
            button.BackgroundColor3 = theme.Accent
            button.BackgroundTransparency = 0
            button.TextColor3 = theme.Background
            pcall(function()
                tabStroke.Color = theme.Accent
                tabStroke.Transparency = 0
            end)
            page.Visible = true
        end)

        table.insert(State.TabButtons, { Button = button, Page = page })
        return button
    end

    local mainTab = MakeTab('Main', MainPage, 1)
    mainTab.BackgroundColor3 = theme.Accent
    mainTab.BackgroundTransparency = 0
    mainTab.TextColor3 = theme.Background
    MakeTab('Farm', FarmPage, 2)
    MakeTab('Boss', BossPage, 3)
    MakeTab('Collect', CollectPage, 4)
    MakeTab('Visuals', VisualPage, 5)
    MakeTab('Settings', SettingsPage, 6)

    local function AddSection(page, title)
        State.Counts.tabs = State.Counts.tabs + 0
        local holder = New('Frame', {
            Size = UDim2.new(1, 0, 0, 30),
            BackgroundTransparency = 1,
            LayoutOrder = NextOrder(page),
            ZIndex = 7,
        }, page)
        local bar = New('Frame', {
            Size = UDim2.new(0, 3, 0, 16),
            Position = UDim2.new(0, 0, 0, 7),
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
            TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 8,
        }, holder)
        return holder
    end

    local function AddInfo(page, text, height)
        local label = New('TextLabel', {
            Size = UDim2.new(1, 0, 0, height or 28),
            BackgroundTransparency = 1,
            Font = Enum.Font.Gotham,
            Text = text,
            TextColor3 = theme.Dim,
            TextSize = 11,
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left,
            LayoutOrder = NextOrder(page),
            ZIndex = 7,
        }, page)
        return label
    end

    local function AddDivider(page)
        local divider = New('Frame', {
            Size = UDim2.new(1, 0, 0, 2),
            BackgroundColor3 = theme.Accent,
            BackgroundTransparency = 0.4,
            BorderSizePixel = 0,
            LayoutOrder = NextOrder(page),
            ZIndex = 7,
        }, page)
        Corner(divider, 2)
        return divider
    end

    local function MakeChoiceButton(parent, text, width, order)
        local button = New('TextButton', {
            Size = UDim2.new(0, width, 0, 26),
            BackgroundColor3 = theme.PanelHi,
            BorderSizePixel = 0,
            Text = text,
            TextColor3 = theme.Dim,
            Font = Enum.Font.GothamBold,
            TextSize = 11,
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
            Size = UDim2.new(1, 0, 0, 36),
            BackgroundTransparency = 1,
            LayoutOrder = NextOrder(page),
            ZIndex = 7,
        }, page)
        New('TextLabel', {
            Size = UDim2.new(0.52, 0, 1, 0),
            BackgroundTransparency = 1,
            Text = label,
            TextColor3 = theme.Text,
            Font = Enum.Font.Gotham,
            TextSize = 13,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 8,
        }, row)
        local holder = New('Frame', {
            Size = UDim2.new(0.48, -8, 0, 30),
            Position = UDim2.new(0.52, 8, 0, 3),
            BackgroundTransparency = 1,
            ZIndex = 8,
        }, row)
        New('UIListLayout', {
            FillDirection = Enum.FillDirection.Horizontal,
            Padding = UDim.new(0, 6),
            HorizontalAlignment = Enum.HorizontalAlignment.Right,
            VerticalAlignment = Enum.VerticalAlignment.Center,
        }, holder)

        local offButton = MakeChoiceButton(holder, 'OFF', 56, 1)
        local onButton = MakeChoiceButton(holder, 'ON', 56, 2)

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
            Size = UDim2.new(1, 0, 0, 36),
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
            TextSize = 13,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 8,
        }, row)

        local minus = MakeChoiceButton(row, '‹', 34, 1)
        minus.Position = UDim2.new(0.52, 0, 0, 3)
        local valueButton = MakeChoiceButton(row, tostring(State.Config[key]), 176, 2)
        valueButton.Position = UDim2.new(0.52, 40, 0, 3)
        local plus = MakeChoiceButton(row, '›', 34, 3)
        plus.Position = UDim2.new(1, -34, 0, 3)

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
            Size = UDim2.new(1, 0, 0, 36),
            BackgroundColor3 = theme.PanelHi,
            BackgroundTransparency = 0.08,
            LayoutOrder = NextOrder(page),
            ZIndex = 7,
        }, page)
        Corner(row, 8)

        New('TextLabel', {
            Size = UDim2.new(0.52, 0, 1, 0),
            BackgroundTransparency = 1,
            Text = label,
            TextColor3 = theme.Text,
            Font = Enum.Font.Gotham,
            TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 8,
        }, row)

        local minus = MakeChoiceButton(row, '-', 34, 1)
        minus.Position = UDim2.new(0.52, 0, 0, 5)
        local valueLabel = New('TextLabel', {
            Size = UDim2.new(0, 100, 0, 26),
            Position = UDim2.new(0.52, 40, 0, 5),
            BackgroundTransparency = 1,
            Text = label,
            TextColor3 = theme.Accent,
            Font = Enum.Font.GothamBold,
            TextSize = 11,
            ZIndex = 8,
        }, row)
        local plus = MakeChoiceButton(row, '+', 34, 3)
        plus.Position = UDim2.new(1, -34, 0, 5)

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

    local function AddAction(page, label, actionName, accent)
        State.Counts.actions = State.Counts.actions + 1
        local row = New('Frame', {
            Size = UDim2.new(1, 0, 0, 36),
            BackgroundTransparency = 1,
            LayoutOrder = NextOrder(page),
            ZIndex = 7,
        }, page)
        New('TextLabel', {
            Size = UDim2.new(0.6, 0, 1, 0),
            BackgroundTransparency = 1,
            Text = label,
            TextColor3 = accent and theme.AccentAlt or theme.Text,
            Font = Enum.Font.Gotham,
            TextSize = 13,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 8,
        }, row)
        local runButton = MakeChoiceButton(row, 'RUN', 70, 2)
        runButton.Position = UDim2.new(1, -70, 0, 5)
        Connect(runButton.MouseButton1Click, function()
            Invoke('OnAction', actionName)
        end)
        return row
    end

    AddSection(MainPage, 'RUNTIME')
    AddToggle(MainPage, 'Master Switch', 'Master')
    AddToggle(MainPage, 'Auto Farm', 'AutoFarm')
    AddToggle(MainPage, 'Auto Quest', 'AutoQuest')
    AddToggle(MainPage, 'Auto Stats', 'AutoStats')
    AddToggle(MainPage, 'Boss Farm', 'AutoBoss')
    AddInfo(MainPage, 'Master must be ON. Auto Boss overrides normal level farming.', 30)
    AddCycle(MainPage, 'Weapon', 'WeaponType', { 'Melee', 'Sword', 'Blox Fruit', 'Gun' })
    AddCycle(MainPage, 'Monster', 'SelectedMonster', {
        'Auto', 'Bandit', 'Monkey', 'Gorilla', 'Pirate', 'Brute', 'Raider',
        'Swan Pirate', 'Marine Lieutenant', 'Pirate Millionaire',
    })
    State.StatusLabel = AddInfo(MainPage, 'Status: waiting for loop', 54)
    AddAction(MainPage, 'Save Config', 'SaveConfig')
    AddAction(MainPage, 'Stop All', 'StopAll', true)

    AddSection(FarmPage, 'FARMING')
    AddStepper(FarmPage, 'Loop wait', 'LoopWait', 0.05, 1, 0.01)
    AddStepper(FarmPage, 'Tween speed', 'TweenSpeed', 60, 600, 10)
    AddStepper(FarmPage, 'Max tween time', 'MaxTweenTime', 1, 20, 1)
    AddStepper(FarmPage, 'Farm distance', 'FarmDistance', 2, 40, 1)
    AddStepper(FarmPage, 'Kill radius', 'KillRadius', 10, 150, 5)
    AddStepper(FarmPage, 'Walk speed', 'WalkSpeed', 16, 200, 2)
    AddInfo(FarmPage, 'Large distance jumps use requestEntrance before tweening.', 30)

    AddSection(BossPage, 'BOSSES')
    AddToggle(BossPage, 'Auto Hop', 'AutoHop')
    AddToggle(BossPage, 'Hop on Empty', 'HopOnEmpty')
    AddCycle(BossPage, 'Boss', 'BossName', {
        'Any Boss', 'Jeremy Hector', 'Buggy', 'Choo Choo', 'Skeleton Commander',
        'Suzaku', 'rip_indra True Form', 'Dough King', 'Cake Prince',
        'Kitsune Queen', 'Terror Machete', 'Leviathan', 'Beautiful Pirate',
        'Long Ma', 'Demon Remnant',
    })
    AddStepper(BossPage, 'Hop delay', 'HopDelay', 3, 120, 1)
    AddStepper(BossPage, 'Max attempts', 'MaxHopAttempts', 1, 30, 1)
    AddAction(BossPage, 'Server Hop Now', 'ServerHop', true)

    AddSection(CollectPage, 'COLLECTORS')
    AddToggle(CollectPage, 'Auto Chest', 'AutoChest')
    AddToggle(CollectPage, 'Auto Fruit', 'AutoFruit')
    AddToggle(CollectPage, 'Store Fruit Tools', 'AutoStoreFruit')
    AddToggle(CollectPage, 'Redeem Codes', 'AutoRedeemCodes')
    AddInfo(CollectPage, 'Chest and fruit pickup uses touch events when available.', 30)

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
    AddInfo(SettingsPage, 'RightShift: master | F: farm | Q: quest | E: boss | T: stats', 30)
    AddInfo(SettingsPage, 'C: chest | V: fruit | H: hop | P: UI | G: ESP | N: noclip', 30)
    AddInfo(SettingsPage, 'R: entrance | X: stop all', 30)
    AddInfo(SettingsPage, 'Platform: ' .. platformTag .. ' | Mode: ' .. (isMobile and 'Touch dock' or 'Keyboard'), 30)

    local VisionButton = New('TextButton', {
        Name = 'VisionButton',
        Size = UDim2.new(0, 80, 0, 26),
        Position = UDim2.new(1, -190, 0, 14),
        BackgroundColor3 = theme.PanelHi,
        BorderSizePixel = 0,
        Text = 'VISION',
        TextColor3 = theme.Text,
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        AutoButtonColor = false,
        ZIndex = 20,
    }, Root)
    Corner(VisionButton, 13)
    local visionStroke = Stroke(VisionButton, theme.Stroke, 1, 0.3)
    Reg(VisionButton, 'BackgroundTransparency', 0, 0.6)
    Connect(VisionButton.MouseButton1Click, function()
        State.VisionMode = not State.VisionMode
        VisionButton.Text = State.VisionMode and 'SOLID' or 'VISION'
        VisionButton.TextColor3 = State.VisionMode and theme.Text or theme.Dim
        visionStroke.Color = State.VisionMode and theme.Accent or theme.Stroke
        ApplyVision()
    end)

    local CloseButton = New('TextButton', {
        Name = 'CloseButton',
        Size = UDim2.new(0, 26, 0, 26),
        Position = UDim2.new(1, -34, 0, 14),
        BackgroundColor3 = theme.PanelHi,
        BorderSizePixel = 0,
        Text = '×',
        TextColor3 = theme.Text,
        Font = Enum.Font.GothamBold,
        TextSize = 18,
        AutoButtonColor = false,
        ZIndex = 20,
    }, Root)
    Corner(CloseButton, 13)
    Stroke(CloseButton, theme.Stroke, 1, 0.4)
    Reg(CloseButton, 'BackgroundTransparency', 0, 0.6)

    local MiniButton = New('TextButton', {
        Name = 'MiniButton',
        Size = UDim2.new(0, 110, 0, 28),
        Position = UDim2.new(1, -130, 0, 26),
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
    Stroke(MiniButton, theme.Stroke, 1.2, 0.3)

    Connect(CloseButton.MouseButton1Click, function()
        Root.Visible = false
        MiniButton.Visible = true
    end)
    Connect(MiniButton.MouseButton1Click, function()
        Root.Visible = true
        MiniButton.Visible = false
    end)

    if isMobile then
        local DockGui = New('ScreenGui', {
            Name = DOCK_NAME,
            ResetOnSpawn = false,
            DisplayOrder = 11,
            IgnoreGuiInset = true,
            ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        })
        ParentGui(DockGui, PlayerGui)
        State.DockGui = DockGui

        local Dock = New('Frame', {
            Size = UDim2.new(0, 342, 0, 154),
            Position = UDim2.new(0.5, -171, 1, -164),
            BackgroundColor3 = theme.Background,
            BackgroundTransparency = 0.08,
            BorderSizePixel = 0,
        }, DockGui)
        Corner(Dock, 14)
        Stroke(Dock, theme.AccentAlt, 2, 0.15)

        New('TextLabel', {
            Size = UDim2.new(1, -16, 0, 20),
            Position = UDim2.new(0, 8, 0, 4),
            BackgroundTransparency = 1,
            Font = Enum.Font.GothamBold,
            Text = 'TOUCH DECK // ' .. platformTag,
            TextColor3 = theme.Accent,
            TextSize = 10,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, Dock)

        local function AddDockButton(text, x, y, actionName, accent)
            State.Counts.dockButtons = State.Counts.dockButtons + 1
            local button = New('TextButton', {
                Name = actionName .. 'DockButton',
                Size = UDim2.new(0, 76, 0, 34),
                Position = UDim2.new(0, 9 + x * 82, 0, 28 + y * 40),
                BackgroundColor3 = theme.PanelHi,
                BackgroundTransparency = 0.1,
                BorderSizePixel = 0,
                Text = text,
                TextColor3 = accent and theme.AccentAlt or theme.Text,
                Font = Enum.Font.GothamBold,
                TextSize = 10,
                AutoButtonColor = false,
            }, Dock)
            Corner(button, 8)
            Connect(button.MouseButton1Click, function()
                Invoke('OnAction', actionName)
            end)
            return button
        end

        AddDockButton('MASTER', 0, 0, 'ToggleMaster', true)
        AddDockButton('FARM', 1, 0, 'ToggleFarm')
        AddDockButton('QUEST', 2, 0, 'ToggleQuest')
        AddDockButton('BOSS', 3, 0, 'ToggleBoss')
        AddDockButton('STATS', 0, 1, 'ToggleStats')
        AddDockButton('CHEST', 1, 1, 'ToggleChest')
        AddDockButton('FRUIT', 2, 1, 'ToggleFruit')
        AddDockButton('HOP', 3, 1, 'ServerHop', true)
        AddDockButton('UI', 0, 2, 'ToggleUI')
        AddDockButton('ESP', 1, 2, 'ToggleESP')
        AddDockButton('ENTRANCE', 2, 2, 'RequestEntrance')
        AddDockButton('STOP', 3, 2, 'StopAll', true)
    end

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
        State.StatusLabel.Text = tostring(text)
        return true
    end
    return false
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

function UI.Summary()
    local summary = {}
    for key, value in pairs(State.Counts) do
        summary[key] = value
    end
    summary.built = State.Built
    summary.platform = State.Platform.PlatformTag or State.Platform.Name or 'Unknown'
    summary.theme = State.Config and State.Config.Theme or nil
    return summary
end

function UI.Destroy()
    for _, conn in ipairs(State.Connections) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(State.Connections)
    if State.ScreenGui then
        pcall(function() State.ScreenGui:Destroy() end)
    end
    if State.DockGui then
        pcall(function() State.DockGui:Destroy() end)
    end
    State.Built = false
    State.ScreenGui = nil
    State.DockGui = nil
    State.Root = nil
    State.MiniButton = nil
    State.StatusLabel = nil
    State.TogglePainters = {}
    State.CyclePainters = {}
    State.Pages = {}
    State.TabButtons = {}
    State.VisionTargets = {}
    State.VisionMode = false
    State.Counts = { tabs = 0, toggles = 0, cycles = 0, steppers = 0, actions = 0, dockButtons = 0 }
end

return UI
