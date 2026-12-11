--[[
    =====================================================================
      JamHub King UI  -  Premium Black Glassmorphism  (Mobile First)
      LocalScript for Roblox / Delta Executor (Android)
    =====================================================================
      Style    : black smoke-glass cards, thin specular edges, neon-green
                 accent, glowing toggles, floating pill dock.
      Includes : animated loader, open/close/minimize/expand, drag,
                 floating icon, tabs, toggles, sliders, dropdown, chips,
                 input, buttons, notifications, status indicators.
      API      : getgenv().JamHubKing  (Open, Close, Toggle, Notify, Unload)
      PC key   : RightShift toggles the window.
    =====================================================================
]]

-- ======================================================================
-- PART 1/7 : CORE  (first part - no dependencies)
--   Services, config, settings + persistence, utilities, Janitor, theme and
--   accent system, instance factory (create), tween helpers, UI state tables.
--   PROVIDES TO : every later part.   ASSEMBLY ORDER : 1 > 2 > 3 > 4 > 5 > 6 > 7
-- ======================================================================

-- ======================================================================
-- 1. SERVICES
-- ======================================================================
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local TextService = game:GetService("TextService")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")
local StatsService = game:GetService("Stats")
local Workspace = game:GetService("Workspace")

if not game:IsLoaded() then
    game.Loaded:Wait()
end

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end

local ENV = (type(getgenv) == "function" and getgenv()) or _G

-- Re-execution: unload the previous instance first
if type(ENV.JamHubKing) == "table" and type(ENV.JamHubKing.Unload) == "function" then
    pcall(ENV.JamHubKing.Unload)
end

-- ======================================================================
-- 2. CONFIG & SETTINGS
-- ======================================================================
local CONFIG = {
    GuiName = "JamHubKingUI_Delta",
    BlurName = "JamHubKingBlur",
    Title = "JamHub King",
    Version = "1.0.0",
    ToggleKey = Enum.KeyCode.RightShift,
    SaveFile = "JamHubKing_Settings.json",
}

local WIN = { W = 560, H = 330, HEADER = 58, RADIUS = 26 }

local DEFAULT_SETTINGS = {
    Accent = "Neon",
    BlurEnabled = true,
    BlurSize = 14,
    GlassOpacity = 74,
    UIScale = 100,
    AnimSpeed = "Normal",
    Ambient = true,
    Reflection = true,
    Toasts = true,
    ToastTime = 4,
}

local Settings = {}
for k, v in pairs(DEFAULT_SETTINGS) do
    Settings[k] = v
end

local ACCENTS = {
    Neon = Color3.fromRGB(118, 255, 76),
    Aqua = Color3.fromRGB(64, 224, 255),
    Violet = Color3.fromRGB(178, 128, 255),
    Amber = Color3.fromRGB(255, 192, 64),
}
local ACCENT_ORDER = { "Neon", "Aqua", "Violet", "Amber" }
local SPEEDS = { Relaxed = 0.75, Normal = 1, Fast = 1.6 }

-- ======================================================================
-- 3. UTILITIES
-- ======================================================================
local function clamp(v, lo, hi)
    if v < lo then
        return lo
    elseif v > hi then
        return hi
    end
    return v
end

local function lerp(a, b, t)
    return a + (b - a) * t
end

local function roundTo(v, step)
    if not step or step <= 0 then
        return v
    end
    return math.floor(v / step + 0.5) * step
end

local function indexOf(list, value)
    for i, v in ipairs(list) do
        if v == value then
            return i
        end
    end
    return nil
end

local function fmtNum(v, decimals)
    return string.format("%." .. tostring(decimals or 0) .. "f", v)
end

local function safeCall(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    local ok, res = pcall(fn, ...)
    if not ok then
        warn("[JamHubKing] " .. tostring(res))
        return nil
    end
    return res
end

local alive = true

-- Janitor: keeps every global connection so Unload can clean up
local Janitor = { items = {} }

function Janitor.add(item)
    Janitor.items[#Janitor.items + 1] = item
    return item
end

function Janitor.connect(signal, fn)
    local conn = signal:Connect(fn)
    Janitor.items[#Janitor.items + 1] = conn
    return conn
end

function Janitor.cleanup()
    for i = #Janitor.items, 1, -1 do
        local it = Janitor.items[i]
        pcall(function()
            local t = typeof(it)
            if t == "function" then
                it()
            elseif t == "Instance" then
                it:Destroy()
            else
                it:Disconnect()
            end
        end)
    end
    Janitor.items = {}
end

-- ======================================================================
-- 4. PERSISTENCE (optional - only if the executor exposes file APIs)
-- ======================================================================
local Persist = {}
local canFS = type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"
local saveToken = 0

function Persist.load()
    if not canFS then
        return
    end
    local ok, raw = pcall(function()
        if isfile(CONFIG.SaveFile) then
            return readfile(CONFIG.SaveFile)
        end
        return nil
    end)
    if not ok or type(raw) ~= "string" then
        return
    end
    local ok2, data = pcall(function()
        return HttpService:JSONDecode(raw)
    end)
    if not ok2 or type(data) ~= "table" then
        return
    end
    for key, default in pairs(DEFAULT_SETTINGS) do
        local v = data[key]
        if v ~= nil and type(v) == type(default) then
            Settings[key] = v
        end
    end
    if not ACCENTS[Settings.Accent] then
        Settings.Accent = "Neon"
    end
    if not SPEEDS[Settings.AnimSpeed] then
        Settings.AnimSpeed = "Normal"
    end
    Settings.BlurSize = clamp(Settings.BlurSize, 0, 30)
    Settings.GlassOpacity = clamp(Settings.GlassOpacity, 35, 96)
    Settings.UIScale = clamp(Settings.UIScale, 70, 130)
    Settings.ToastTime = clamp(Settings.ToastTime, 2, 10)
end

function Persist.save()
    if not canFS then
        return
    end
    saveToken = saveToken + 1
    local token = saveToken
    task.delay(0.8, function()
        if token ~= saveToken then
            return
        end
        pcall(function()
            writefile(CONFIG.SaveFile, HttpService:JSONEncode(Settings))
        end)
    end)
end

Persist.load()

-- ======================================================================
-- 5. FONTS, THEME, ACCENT SYSTEM
-- ======================================================================
local function pickFont(name, fallback)
    local ok, f = pcall(function()
        return Enum.Font[name]
    end)
    if ok and f then
        return f
    end
    return fallback
end

local FONT = {
    Regular = pickFont("Gotham", Enum.Font.SourceSans),
    Medium = pickFont("GothamSemibold", Enum.Font.SourceSansBold),
    Bold = pickFont("GothamBold", Enum.Font.SourceSansBold),
    Black = pickFont("GothamBlack", Enum.Font.SourceSansBold),
}

local Theme = {
    White = Color3.fromRGB(255, 255, 255),
    Black = Color3.fromRGB(0, 0, 0),
    Base = Color3.fromRGB(8, 10, 9),
    Glass = Color3.fromRGB(22, 24, 23),
    Text = Color3.fromRGB(255, 255, 255),
    SubText = Color3.fromRGB(142, 147, 145),
    DimText = Color3.fromRGB(104, 108, 106),
    Warn = Color3.fromRGB(255, 196, 70),
    Danger = Color3.fromRGB(255, 86, 86),
    Info = Color3.fromRGB(96, 192, 255),
    Off = Color3.fromRGB(34, 36, 36),
    KnobOff = Color3.fromRGB(96, 100, 99),
}

local Accent = { color = ACCENTS[Settings.Accent], binds = {}, token = 0 }

-- fn(color) is called now and on every accent change
function Accent.bind(fn)
    Accent.binds[#Accent.binds + 1] = fn
    fn(Accent.color)
    return fn
end

-- Paint a property with the accent (optionally transformed)
function Accent.paint(inst, prop, transform)
    return Accent.bind(function(c)
        inst[prop] = transform and transform(c) or c
    end)
end

local function applyAccent(c)
    Accent.color = c
    for _, fn in ipairs(Accent.binds) do
        pcall(fn, c)
    end
end

function Accent.set(target, instant)
    if instant then
        Accent.token = Accent.token + 1
        applyAccent(target)
        return
    end
    local from = Accent.color
    local t0 = os.clock()
    Accent.token = Accent.token + 1
    local token = Accent.token
    local conn
    conn = RunService.RenderStepped:Connect(function()
        if token ~= Accent.token or not alive then
            conn:Disconnect()
            return
        end
        local a = clamp((os.clock() - t0) / 0.45, 0, 1)
        a = a * a * (3 - 2 * a)
        applyAccent(from:Lerp(target, a))
        if a >= 1 then
            conn:Disconnect()
        end
    end)
end

local function darken(c, a)
    return c:Lerp(Color3.new(0, 0, 0), a)
end

local function lighten(c, a)
    return c:Lerp(Color3.new(1, 1, 1), a)
end

-- ======================================================================
-- 6. INSTANCE FACTORY
-- ======================================================================
local DEFAULTS = {
    Frame = { BackgroundTransparency = 1, BorderSizePixel = 0 },
    CanvasGroup = { BackgroundTransparency = 1, BorderSizePixel = 0 },
    ScrollingFrame = {
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 2,
        ScrollBarImageTransparency = 0.5,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
    },
    TextLabel = {
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Font = FONT.Regular,
        TextColor3 = Theme.Text,
        TextSize = 13,
        Text = "",
    },
    TextButton = {
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Selectable = false,
        Font = FONT.Regular,
        TextColor3 = Theme.Text,
        TextSize = 13,
        Text = "",
    },
    TextBox = {
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Font = FONT.Regular,
        TextColor3 = Theme.Text,
        TextSize = 13,
        Text = "",
        ClearTextOnFocus = false,
    },
    ImageLabel = { BackgroundTransparency = 1, BorderSizePixel = 0 },
}

local function create(className, props)
    local inst = Instance.new(className)
    local defaults = DEFAULTS[className]
    if defaults then
        for k, v in pairs(defaults) do
            inst[k] = v
        end
    end
    local parent
    if props then
        for k, v in pairs(props) do
            if k == "Parent" then
                parent = v
            else
                inst[k] = v
            end
        end
    end
    if parent then
        inst.Parent = parent
    end
    return inst
end

-- ======================================================================
-- 7. ANIMATION HELPERS
-- ======================================================================
local Anim = { speed = SPEEDS[Settings.AnimSpeed] or 1 }
local EASE = Enum.EasingStyle
local DIR = Enum.EasingDirection

local function tween(obj, duration, goal, style, direction, delay)
    local info = TweenInfo.new(
        math.max(0.01, (duration or 0.25) / Anim.speed),
        style or EASE.Quint,
        direction or DIR.Out,
        0,
        false,
        (delay or 0) / Anim.speed
    )
    local tw = TweenService:Create(obj, info, goal)
    tw:Play()
    return tw
end

-- animate when `animate` is true, otherwise assign instantly
local function setOrTween(obj, goal, animate, duration, style, direction)
    if animate then
        return tween(obj, duration or 0.25, goal, style, direction)
    end
    for k, v in pairs(goal) do
        obj[k] = v
    end
    return nil
end

-- Ambient: every infinite (looping) tween is registered here so it can be
-- paused when the window is hidden / minimized (battery friendly)
local Ambient = { tweens = {}, running = false }

local function loop(obj, duration, goal, style, reverses)
    local info = TweenInfo.new(duration, style or EASE.Linear, DIR.InOut, -1, reverses or false, 0)
    local tw = TweenService:Create(obj, info, goal)
    Ambient.tweens[#Ambient.tweens + 1] = tw
    if Ambient.running then
        tw:Play()
    end
    return tw
end

-- Forward declarations
local UI = {
    open = false,
    ready = false,
    minimized = false,
    expanded = false,
    token = 0,
    tab = "Home",
}
local Notifier = {}
local Features = {}

local function uiScaleValue()
    if UI.shell and UI.shell.Scale then
        return math.max(UI.shell.Scale.Scale, 0.1)
    end
    return 1
end

-- ======================================================================
-- PART 2/7 : GLASS KIT
--   Visual primitives for the black smoke-glass look: translucent panels,
--   specular edges, layered shadow, neon glow, ripple, press feedback and
--   drag tracking.
--   CONNECTS AFTER : PART 1 (uses create, tween, setOrTween, loop, Theme,
--                    Accent, Settings, Ambient, Janitor, EASE, DIR, Anim,
--                    clamp, safeCall, UserInputService)
--   PROVIDES TO    : PART 3 (Icons/Widgets), PART 4 (Notifier/Loader/
--                    FloatIcon), PART 5 (Window), PART 6 (Pages)
--   NEW NAMES      : WHITE, Z, seq, cseq, Glass, Interact, Scroll
--                    (+ Accent.unbind, Ambient.start/stop/drop/clear)
-- ======================================================================

-- ----------------------------------------------------------------------
-- 2.1 Extensions of PART 1 objects (new functions only)
-- ----------------------------------------------------------------------
function Accent.unbind(fn)
    for i = #Accent.binds, 1, -1 do
        if Accent.binds[i] == fn then
            table.remove(Accent.binds, i)
        end
    end
end

function Ambient.start()
    if Ambient.running then
        return
    end
    Ambient.running = true
    for _, tw in ipairs(Ambient.tweens) do
        tw:Play()
    end
end

function Ambient.stop()
    if not Ambient.running then
        return
    end
    Ambient.running = false
    for _, tw in ipairs(Ambient.tweens) do
        tw:Pause()
    end
end

function Ambient.drop(tw)
    for i = #Ambient.tweens, 1, -1 do
        if Ambient.tweens[i] == tw then
            table.remove(Ambient.tweens, i)
        end
    end
    pcall(function()
        tw:Cancel()
    end)
end

function Ambient.clear()
    for _, tw in ipairs(Ambient.tweens) do
        pcall(function()
            tw:Cancel()
        end)
    end
    Ambient.tweens = {}
    Ambient.running = false
end

-- ----------------------------------------------------------------------
-- 2.2 Constants and sequence helpers
-- ----------------------------------------------------------------------
local WHITE = Color3.new(1, 1, 1)

-- ZIndex ladder (ZIndexBehavior = Sibling, so values only order siblings)
local Z = { Back = 1, Tint = 2, Content = 4, Over = 8, Ripple = 60, Pop = 100 }

-- {{time, value}, ...} -> NumberSequence
local function seq(list)
    local pts = {}
    for i, p in ipairs(list) do
        pts[i] = NumberSequenceKeypoint.new(p[1], p[2])
    end
    return NumberSequence.new(pts)
end

-- {{time, Color3}, ...} -> ColorSequence
local function cseq(list)
    local pts = {}
    for i, p in ipairs(list) do
        pts[i] = ColorSequenceKeypoint.new(p[1], p[2])
    end
    return ColorSequence.new(pts)
end

-- ----------------------------------------------------------------------
-- 2.3 Glass: panels, edges, sheen, shadow, glow
-- ----------------------------------------------------------------------
local Glass = {
    registry = {},
    -- smoke glass fill (lighter top-left, almost black bottom-right)
    SMOKE = cseq({
        { 0, Color3.fromRGB(62, 68, 65) },
        { 0.5, Color3.fromRGB(24, 26, 25) },
        { 1, Color3.fromRGB(9, 10, 10) },
    }),
    -- window body fill (darker than cards)
    BODY = cseq({
        { 0, Color3.fromRGB(36, 40, 38) },
        { 0.55, Color3.fromRGB(12, 13, 13) },
        { 1, Color3.fromRGB(5, 6, 6) },
    }),
    -- specular edge: bright at the two opposite corners like the reference
    EDGE = seq({ { 0, 0.1 }, { 0.22, 0.74 }, { 0.5, 0.9 }, { 0.78, 0.74 }, { 1, 0.1 } }),
    EDGE_SOFT = seq({ { 0, 0.4 }, { 0.5, 0.9 }, { 1, 0.4 } }),
}

-- Fill transparency derived from the GlassOpacity setting
function Glass.alpha(extra)
    local opacity = clamp(Settings.GlassOpacity, 0, 100) / 100
    return clamp((1 - opacity) + (extra or 0), 0, 1)
end

function Glass.register(inst, extra)
    Glass.registry[#Glass.registry + 1] = { inst = inst, extra = extra or 0 }
end

-- Re-apply the opacity setting to every registered panel
function Glass.refresh(animate)
    for i = #Glass.registry, 1, -1 do
        local rec = Glass.registry[i]
        if rec.inst.Parent == nil then
            table.remove(Glass.registry, i)
        else
            setOrTween(rec.inst, { BackgroundTransparency = Glass.alpha(rec.extra) }, animate, 0.25)
        end
    end
end

function Glass.corner(inst, radius)
    return create("UICorner", { CornerRadius = UDim.new(0, radius), Parent = inst })
end

function Glass.pill(inst)
    return create("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = inst })
end

-- Thin specular border (UIStroke + gradient). Returns stroke, gradient.
function Glass.edge(inst, opts)
    opts = opts or {}
    local stroke = create("UIStroke", {
        Name = opts.Name or "Edge",
        Color = opts.Color or WHITE,
        Thickness = opts.Thickness or 1,
        Transparency = opts.Transparency or 0,
        LineJoinMode = Enum.LineJoinMode.Round,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = inst,
    })
    local grad = create("UIGradient", {
        Rotation = opts.Rotation or 40,
        Transparency = opts.Sequence or Glass.EDGE,
        Parent = stroke,
    })
    return stroke, grad
end

-- Thin highlight line along the top edge (glass reflection)
function Glass.spec(inst, inset, strength)
    local line = create("Frame", {
        Name = "Spec",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 1),
        Size = UDim2.new(1, -(inset or 28) * 2, 0, 1),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 0,
        ZIndex = Z.Tint,
        Parent = inst,
    })
    create("UIGradient", {
        Transparency = seq({ { 0, 1 }, { 0.5, strength or 0.55 }, { 1, 1 } }),
        Parent = line,
    })
    return line
end

-- Diagonal smoke sheen. The frame color must be white: gradient colors
-- are multiplied with BackgroundColor3.
function Glass.sheen(inst, rotation, colors)
    return create("UIGradient", {
        Name = "Sheen",
        Rotation = rotation or 35,
        Color = colors or Glass.SMOKE,
        Parent = inst,
    })
end

-- Translucent smoke-glass panel. Returns frame, stroke.
-- opts: Parent-less (parent is arg 1), Name, Size, Position, AnchorPoint,
--       LayoutOrder, ZIndex, Radius, Alpha (offset), Clip, Visible,
--       Sheen (ColorSequence), SheenRotation, Spec (false to skip),
--       Static (true = not affected by the GlassOpacity setting)
function Glass.panel(parent, opts)
    opts = opts or {}
    local radius = opts.Radius or 18
    local extra = opts.Alpha or 0.2
    local f = create("Frame", {
        Name = opts.Name or "Panel",
        AnchorPoint = opts.AnchorPoint or Vector2.new(0, 0),
        Position = opts.Position or UDim2.new(0, 0, 0, 0),
        Size = opts.Size or UDim2.new(1, 0, 0, 60),
        LayoutOrder = opts.LayoutOrder or 0,
        ZIndex = opts.ZIndex or Z.Back,
        ClipsDescendants = opts.Clip or false,
        Visible = opts.Visible ~= false,
        BackgroundColor3 = WHITE,
        BackgroundTransparency = Glass.alpha(extra),
        Parent = parent,
    })
    Glass.corner(f, radius)
    Glass.sheen(f, opts.SheenRotation or 35, opts.Sheen)
    local stroke = Glass.edge(f, { Thickness = opts.Thickness or 1 })
    if opts.Spec ~= false and radius >= 12 then
        Glass.spec(f, radius + 8, 0.5)
    end
    if not opts.Static then
        Glass.register(f, extra)
    end
    return f, stroke
end

-- Layered soft drop shadow (parent should not clip). Returns holder.
function Glass.shadow(parent, opts)
    opts = opts or {}
    local layers = opts.Layers or 4
    local spread = opts.Spread or 22
    local strength = opts.Strength or 0.55
    local radius = opts.Radius or 26
    local holder = create("Frame", {
        Name = "Shadow",
        Position = opts.Position or UDim2.new(0, 0, 0, 0),
        Size = opts.Size or UDim2.new(1, 0, 1, 0),
        ZIndex = opts.ZIndex or Z.Back,
        Parent = parent,
    })
    for i = 1, layers do
        local grow = spread * i / layers
        local layer = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, 0, 0.5, spread * 0.22),
            Size = UDim2.new(1, grow * 2, 1, grow * 2),
            BackgroundColor3 = Theme.Black,
            BackgroundTransparency = 1 - strength * (layers + 1 - i) / (layers * 2.4),
            ZIndex = holder.ZIndex,
            Parent = holder,
        })
        Glass.corner(layer, radius + grow)
    end
    return holder
end

-- Neon glow made of stacked translucent rounded layers.
-- Returns { Frame, Layers, Level, Set(level, animate) }
function Glass.glow(parent, opts)
    opts = opts or {}
    local count = opts.Layers or 4
    local holder = create("Frame", {
        Name = "Glow",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = opts.Position or UDim2.new(0.5, 0, 0.5, 0),
        Size = opts.Size or UDim2.new(1, 0, 1, 0),
        ZIndex = opts.ZIndex or Z.Back,
        Parent = parent,
    })
    local obj = { Frame = holder, Layers = {}, Level = 0 }
    for i = 1, count do
        local grow = (opts.Spread or 14) * i / count
        local layer = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, 0, 0.5, 0),
            Size = UDim2.new(1, grow * 2, 1, grow * 2),
            BackgroundColor3 = opts.Color or Accent.color,
            BackgroundTransparency = 1,
            ZIndex = holder.ZIndex,
            Parent = holder,
        })
        create("UICorner", { CornerRadius = UDim.new(opts.Round or 0.5, 0), Parent = layer })
        if not opts.Color then
            Accent.paint(layer, "BackgroundColor3")
        end
        obj.Layers[i] = { frame = layer, base = (opts.Strength or 0.2) * (1 - (i - 1) / count) }
    end
    function obj.Set(level, animate)
        obj.Level = level
        for _, L in ipairs(obj.Layers) do
            setOrTween(L.frame, { BackgroundTransparency = 1 - L.base * level }, animate, 0.35)
        end
    end
    obj.Set(opts.Level or 1, false)
    return obj
end

-- Accent-tinted glass wash (selected pills, active states)
function Glass.tint(parent, radius, transparency)
    local f = create("Frame", {
        Name = "Tint",
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = Accent.color,
        BackgroundTransparency = transparency or 0.8,
        ZIndex = Z.Tint,
        Parent = parent,
    })
    Glass.corner(f, radius)
    create("UIGradient", { Rotation = 90, Transparency = seq({ { 0, 0 }, { 1, 0.6 } }), Parent = f })
    Accent.paint(f, "BackgroundColor3")
    return f
end

-- White wash used as hover / press feedback
function Glass.overlay(parent, radius)
    local f = create("Frame", {
        Name = "Press",
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 1,
        ZIndex = Z.Tint,
        Parent = parent,
    })
    Glass.corner(f, radius)
    return f
end

-- ----------------------------------------------------------------------
-- 2.4 Interact: ripple, hover/press feedback, drag tracking
-- ----------------------------------------------------------------------
local Interact = { active = {} }

-- Ripple clipped to the rounded host shape (CanvasGroup + UICorner)
function Interact.ripple(host, radius, input, color)
    if not host or not host.Parent then
        return
    end
    local px = 0.5
    local width = host.AbsoluteSize.X
    if input and width > 0 then
        px = clamp((input.Position.X - host.AbsolutePosition.X) / width, 0, 1)
    end
    local layer = create("CanvasGroup", {
        Name = "Ripple",
        Size = UDim2.new(1, 0, 1, 0),
        ZIndex = Z.Ripple,
        Parent = host,
    })
    Glass.corner(layer, radius or 16)
    local dot = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(px, 0, 0.5, 0),
        Size = UDim2.new(0, 0, 0, 0),
        SizeConstraint = Enum.SizeConstraint.RelativeXX,
        BackgroundColor3 = color or WHITE,
        BackgroundTransparency = 0.8,
        ZIndex = Z.Ripple,
        Parent = layer,
    })
    Glass.pill(dot)
    tween(dot, 0.6, { Size = UDim2.new(1.7, 0, 1.7, 0), BackgroundTransparency = 1 }, EASE.Quad, DIR.Out)
    task.delay(0.75 / Anim.speed, function()
        layer:Destroy()
    end)
end

-- Hover / press / click wiring for a hit button.
-- opts: Overlay (Frame for tint), Scale (UIScale to squash), PressScale,
--       Ripple (default true), RippleHost, Radius, RippleColor,
--       OnClick(input), OnState(state)
function Interact.bind(btn, opts)
    opts = opts or {}
    local state = { hover = false, down = false }

    local function apply()
        if opts.Overlay then
            local t = 1
            if state.down then
                t = 0.86
            elseif state.hover then
                t = 0.93
            end
            tween(opts.Overlay, 0.18, { BackgroundTransparency = t })
        end
        if opts.Scale then
            local s = state.down and (opts.PressScale or 0.94) or 1
            tween(opts.Scale, state.down and 0.1 or 0.34, { Scale = s }, state.down and EASE.Quad or EASE.Back)
        end
        if opts.OnState then
            safeCall(opts.OnState, state)
        end
    end

    local function isPress(input)
        local t = input.UserInputType
        return t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch
    end

    btn.MouseEnter:Connect(function()
        state.hover = true
        apply()
    end)
    btn.MouseLeave:Connect(function()
        state.hover = false
        state.down = false
        apply()
    end)
    btn.InputBegan:Connect(function(input)
        if isPress(input) then
            state.down = true
            apply()
        end
    end)
    btn.InputEnded:Connect(function(input)
        if isPress(input) then
            state.down = false
            if input.UserInputType == Enum.UserInputType.Touch then
                state.hover = false
            end
            apply()
        end
    end)
    btn.Activated:Connect(function(input)
        if opts.Ripple ~= false then
            Interact.ripple(opts.RippleHost or btn, opts.Radius, input, opts.RippleColor)
        end
        if opts.OnClick then
            safeCall(opts.OnClick, input)
        end
    end)
    return state
end

-- Follow one touch / mouse drag until it ends. Returns the finish function.
function Interact.track(startInput, onMove, onEnd)
    local conns = {}
    local done = false
    local isMouse = startInput.UserInputType == Enum.UserInputType.MouseButton1

    local function finish(inp)
        if done then
            return
        end
        done = true
        for _, c in ipairs(conns) do
            c:Disconnect()
        end
        Interact.active[conns] = nil
        if onEnd then
            safeCall(onEnd, inp)
        end
    end

    conns[1] = UserInputService.InputChanged:Connect(function(inp)
        if inp == startInput or (isMouse and inp.UserInputType == Enum.UserInputType.MouseMovement) then
            safeCall(onMove, inp)
        end
    end)
    conns[2] = UserInputService.InputEnded:Connect(function(inp)
        if inp == startInput or (isMouse and inp.UserInputType == Enum.UserInputType.MouseButton1) then
            finish(inp)
        end
    end)
    Interact.active[conns] = finish
    return finish
end

function Interact.cancelAll()
    for _, finish in pairs(Interact.active) do
        finish(nil)
    end
end

Janitor.add(Interact.cancelAll)

-- ----------------------------------------------------------------------
-- 2.5 Scroll: stop a ScrollingFrame from stealing slider / strip drags
-- ----------------------------------------------------------------------
local Scroll = {}

function Scroll.lock(from, locked)
    local sf = from and from:FindFirstAncestorWhichIsA("ScrollingFrame")
    if sf then
        sf.ScrollingEnabled = not locked
    end
end

-- ======================================================================
-- PART 3/7 : ICONS & WIDGETS
--   Vector icons drawn with Frames (no external assets) and every control
--   used by the pages: status dot, toggle, toggle card, slider, button,
--   dropdown, input, chips, picker strip, stat tile, info row, note.
--   CONNECTS AFTER : PART 2 (Glass, Interact, Scroll, Z, WHITE, seq, cseq)
--   PROVIDES TO    : PART 4 (Loader/FloatIcon/Notifier use Icons+Widgets),
--                    PART 5 (header/sidebar use Icons),
--                    PART 6 (pages use Widgets)
--   NEW NAMES      : Icons, Widgets
-- ======================================================================

-- ----------------------------------------------------------------------
-- 3.1 Icons (filled shapes + outline rings, coordinates are 0..1 of the
--     square icon frame so every icon scales cleanly)
-- ----------------------------------------------------------------------
local Icons = { SHAPES = {} }

local function iconFill(ic, cx, cy, w, h, round, rot)
    local f = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(cx, 0, cy, 0),
        Size = UDim2.new(w, 0, h, 0),
        Rotation = rot or 0,
        BackgroundColor3 = ic.color,
        BackgroundTransparency = 0,
        ZIndex = ic.z,
        Parent = ic.Frame,
    })
    if round then
        create("UICorner", { CornerRadius = UDim.new(round, 0), Parent = f })
    end
    ic.parts[#ic.parts + 1] = f
    return f
end

local function iconRing(ic, cx, cy, w, h, round, thick, rot)
    local f = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(cx, 0, cy, 0),
        Size = UDim2.new(w, 0, h, 0),
        Rotation = rot or 0,
        BackgroundTransparency = 1,
        ZIndex = ic.z,
        Parent = ic.Frame,
    })
    if round then
        create("UICorner", { CornerRadius = UDim.new(round, 0), Parent = f })
    end
    local s = create("UIStroke", {
        Color = ic.color,
        Thickness = thick or 1.6,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = f,
    })
    ic.strokes[#ic.strokes + 1] = s
    return f
end

-- ring with a dark fill (slider knobs)
local function iconKnob(ic, cx, cy, d)
    local f = iconRing(ic, cx, cy, d, d, 0.5, 1.6)
    f.BackgroundColor3 = Color3.fromRGB(16, 17, 17)
    f.BackgroundTransparency = 0
    f.ZIndex = ic.z + 1
    return f
end

local SHAPES = Icons.SHAPES

SHAPES.home = function(ic)
    iconFill(ic, 0.5, 0.36, 0.42, 0.42, 0.18, 45)
    iconFill(ic, 0.5, 0.64, 0.58, 0.5, 0.14)
end

SHAPES.eye = function(ic)
    iconRing(ic, 0.5, 0.5, 0.92, 0.54, 0.5, 1.6)
    iconFill(ic, 0.5, 0.5, 0.26, 0.26, 0.5)
end

SHAPES.grid = function(ic)
    for _, p in ipairs({ { 0.27, 0.27 }, { 0.73, 0.27 }, { 0.27, 0.73 }, { 0.73, 0.73 } }) do
        iconFill(ic, p[1], p[2], 0.3, 0.3, 0.5)
    end
end

SHAPES.sliders = function(ic)
    for _, r in ipairs({ { 0.22, 0.66 }, { 0.5, 0.32 }, { 0.78, 0.72 } }) do
        iconFill(ic, 0.5, r[1], 0.84, 0.08, 0.5)
        iconKnob(ic, r[2], r[1], 0.26)
    end
end

SHAPES.doc = function(ic)
    iconRing(ic, 0.5, 0.5, 0.8, 0.8, 0.26, 1.6)
    iconFill(ic, 0.5, 0.36, 0.44, 0.07, 0.5)
    iconFill(ic, 0.5, 0.52, 0.44, 0.07, 0.5)
    iconFill(ic, 0.39, 0.68, 0.22, 0.07, 0.5)
end

SHAPES.bell = function(ic)
    iconFill(ic, 0.5, 0.36, 0.46, 0.46, 0.5)
    iconFill(ic, 0.5, 0.52, 0.46, 0.3, 0)
    iconFill(ic, 0.5, 0.68, 0.74, 0.14, 0.5)
    iconFill(ic, 0.5, 0.86, 0.2, 0.12, 0.5)
end

SHAPES.minus = function(ic)
    iconFill(ic, 0.5, 0.5, 0.62, 0.1, 0.5)
end

SHAPES.plus = function(ic)
    iconFill(ic, 0.5, 0.5, 0.62, 0.1, 0.5)
    iconFill(ic, 0.5, 0.5, 0.1, 0.62, 0.5)
end

SHAPES.close = function(ic)
    iconFill(ic, 0.5, 0.5, 0.74, 0.1, 0.5, 45)
    iconFill(ic, 0.5, 0.5, 0.74, 0.1, 0.5, -45)
end

SHAPES.expand = function(ic)
    iconRing(ic, 0.5, 0.5, 0.62, 0.62, 0.22, 1.6)
end

SHAPES.restore = function(ic)
    iconRing(ic, 0.58, 0.42, 0.5, 0.5, 0.2, 1.6)
    iconRing(ic, 0.42, 0.58, 0.5, 0.5, 0.2, 1.6)
end

SHAPES.chevron = function(ic)
    iconFill(ic, 0.34, 0.5, 0.46, 0.1, 0.5, 40)
    iconFill(ic, 0.66, 0.5, 0.46, 0.1, 0.5, -40)
end

SHAPES.search = function(ic)
    iconRing(ic, 0.44, 0.44, 0.56, 0.56, 0.5, 1.8)
    iconFill(ic, 0.78, 0.78, 0.3, 0.1, 0.5, 45)
end

SHAPES.check = function(ic)
    iconFill(ic, 0.34, 0.58, 0.3, 0.1, 0.5, 45)
    iconFill(ic, 0.6, 0.5, 0.62, 0.1, 0.5, -50)
end

SHAPES.lock = function(ic)
    iconFill(ic, 0.5, 0.66, 0.58, 0.44, 0.2)
    iconRing(ic, 0.5, 0.34, 0.36, 0.4, 0.5, 1.8)
end

SHAPES.spark = function(ic)
    iconFill(ic, 0.5, 0.5, 0.84, 0.09, 0.5)
    iconFill(ic, 0.5, 0.5, 0.09, 0.84, 0.5)
    iconFill(ic, 0.5, 0.5, 0.5, 0.07, 0.5, 45)
    iconFill(ic, 0.5, 0.5, 0.5, 0.07, 0.5, -45)
end

SHAPES.crown = function(ic)
    iconFill(ic, 0.5, 0.58, 0.56, 0.3, 0.12)
    iconFill(ic, 0.26, 0.4, 0.2, 0.2, 0.14, 45)
    iconFill(ic, 0.5, 0.32, 0.24, 0.24, 0.14, 45)
    iconFill(ic, 0.74, 0.4, 0.2, 0.2, 0.14, 45)
    iconFill(ic, 0.5, 0.76, 0.6, 0.08, 0.5)
end

-- brand logo: accent ring with the crown inside
SHAPES.logo = function(ic)
    iconRing(ic, 0.5, 0.5, 0.94, 0.94, 0.5, 1.4)
    local inner = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.52, 0),
        Size = UDim2.new(0.58, 0, 0.58, 0),
        ZIndex = ic.z,
        Parent = ic.Frame,
    })
    SHAPES.crown({ Frame = inner, color = ic.color, z = ic.z, parts = ic.parts, strokes = ic.strokes })
end

-- Icons.new(name, parent, opts) -> { Frame, SetColor(c, animate) }
-- opts: Size, Color, Accent (follow the accent), Position, AnchorPoint,
--       ZIndex, LayoutOrder
function Icons.new(name, parent, opts)
    opts = opts or {}
    local size = opts.Size or 18
    local ic = {
        color = opts.Color or WHITE,
        z = opts.ZIndex or Z.Content,
        parts = {},
        strokes = {},
    }
    ic.Frame = create("Frame", {
        Name = "Icon_" .. name,
        AnchorPoint = opts.AnchorPoint or Vector2.new(0.5, 0.5),
        Position = opts.Position or UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.fromOffset(size, size),
        LayoutOrder = opts.LayoutOrder or 0,
        ZIndex = ic.z,
        Parent = parent,
    })
    local build = SHAPES[name]
    if build then
        build(ic)
    end
    function ic.SetColor(c, animate)
        ic.color = c
        for _, p in ipairs(ic.parts) do
            setOrTween(p, { BackgroundColor3 = c }, animate, 0.25)
        end
        for _, s in ipairs(ic.strokes) do
            setOrTween(s, { Color = c }, animate, 0.25)
        end
    end
    if opts.Accent then
        Accent.bind(function(c)
            ic.SetColor(c, false)
        end)
    end
    return ic
end

-- ----------------------------------------------------------------------
-- 3.2 Widgets: shared helpers, layout pieces, status dot
-- ----------------------------------------------------------------------
local Widgets = {
    STATUS = {
        ok = Color3.fromRGB(88, 235, 108),
        warn = Theme.Warn,
        bad = Theme.Danger,
        idle = Theme.KnobOff,
        info = Theme.Info,
    },
}

function Widgets.label(parent, props)
    props.Parent = parent
    props.ZIndex = props.ZIndex or Z.Content
    props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
    props.TextYAlignment = props.TextYAlignment or Enum.TextYAlignment.Center
    return create("TextLabel", props)
end

function Widgets.measure(text, size, font)
    local ok, v = pcall(function()
        return TextService:GetTextSize(text, size, font, Vector2.new(600, 40))
    end)
    if ok and v then
        return v.X
    end
    return #text * size * 0.58
end

local function isPress(input)
    local t = input.UserInputType
    return t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch
end

-- horizontal row that hosts 2-3 half / third width cards
function Widgets.Row(parent, height, order)
    local row = create("Frame", {
        Name = "Row",
        Size = UDim2.new(1, 0, 0, height),
        LayoutOrder = order or 0,
        Parent = parent,
    })
    create("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 10),
        VerticalAlignment = Enum.VerticalAlignment.Top,
        Parent = row,
    })
    return row
end

function Widgets.SectionTitle(opts)
    local f = create("Frame", {
        Name = "Section",
        Size = UDim2.new(1, 0, 0, 22),
        LayoutOrder = opts.LayoutOrder or 0,
        Parent = opts.Parent,
    })
    local bar = create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 4, 0.5, 0),
        Size = UDim2.new(0, 3, 0, 12),
        BackgroundColor3 = Accent.color,
        BackgroundTransparency = 0,
        ZIndex = Z.Content,
        Parent = f,
    })
    Glass.pill(bar)
    Accent.paint(bar, "BackgroundColor3")
    Widgets.label(f, {
        Position = UDim2.new(0, 14, 0, 0),
        Size = UDim2.new(1, -14, 1, 0),
        Text = string.upper(opts.Text),
        Font = FONT.Bold,
        TextSize = 11,
        TextColor3 = Theme.SubText,
    })
    return f
end

-- Status indicator: dot + pulsing ring. kind: ok | warn | bad | idle | info
function Widgets.StatusDot(opts)
    local size = opts.Size or 10
    local holder = create("Frame", {
        Name = "StatusDot",
        AnchorPoint = opts.AnchorPoint or Vector2.new(0, 0),
        Position = opts.Position or UDim2.new(0, 0, 0, 0),
        Size = UDim2.fromOffset(size * 2.4, size * 2.4),
        LayoutOrder = opts.LayoutOrder or 0,
        ZIndex = Z.Content,
        Parent = opts.Parent,
    })
    local ring = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.fromOffset(size, size),
        BackgroundColor3 = Widgets.STATUS.ok,
        BackgroundTransparency = 0.55,
        ZIndex = Z.Content,
        Parent = holder,
    })
    Glass.pill(ring)
    local dot = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.fromOffset(size, size),
        BackgroundColor3 = Widgets.STATUS.ok,
        BackgroundTransparency = 0,
        ZIndex = Z.Content + 1,
        Parent = holder,
    })
    Glass.pill(dot)
    loop(ring, 1.7, {
        Size = UDim2.fromOffset(size * 2.3, size * 2.3),
        BackgroundTransparency = 1,
    }, EASE.Quad, false)

    local obj = { Frame = holder, Kind = opts.Kind or "ok" }
    function obj.Set(kind, animate)
        obj.Kind = kind
        local c = Widgets.STATUS[kind] or Widgets.STATUS.idle
        setOrTween(dot, { BackgroundColor3 = c }, animate, 0.25)
        setOrTween(ring, { BackgroundColor3 = c }, animate, 0.25)
    end
    obj.Set(obj.Kind, false)
    return obj
end

-- ----------------------------------------------------------------------
-- 3.3 Toggle switch (glass pill, glowing knob, running light)
-- ----------------------------------------------------------------------
function Widgets.Toggle(opts)
    local W, H, K, M = 60, 30, 22, 4
    local z = opts.ZIndex or Z.Content
    local state = opts.Default == true
    local runId = 0

    local holder = create("Frame", {
        Name = "Toggle",
        AnchorPoint = opts.AnchorPoint or Vector2.new(1, 0.5),
        Position = opts.Position or UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(W, H),
        LayoutOrder = opts.LayoutOrder or 0,
        ZIndex = z,
        Parent = opts.Parent,
    })
    local glow = Glass.glow(holder, { Layers = 3, Spread = 9, Strength = 0.22, Level = 0, ZIndex = z })
    local track = create("Frame", {
        Name = "Track",
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 0.3,
        ClipsDescendants = true,
        ZIndex = z + 1,
        Parent = holder,
    })
    Glass.pill(track)
    create("UIGradient", {
        Rotation = 90,
        Color = cseq({ { 0, Color3.fromRGB(52, 56, 54) }, { 1, Color3.fromRGB(14, 15, 15) } }),
        Parent = track,
    })
    local stroke = Glass.edge(track, { Thickness = 1 })
    local streak = create("Frame", {
        Name = "Streak",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(-0.4, 0, 0.5, 0),
        Size = UDim2.new(0.5, 0, 1.6, 0),
        Rotation = 20,
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 1,
        ZIndex = z + 2,
        Parent = track,
    })
    create("UIGradient", { Transparency = seq({ { 0, 1 }, { 0.5, 0.2 }, { 1, 1 } }), Parent = streak })
    Accent.paint(streak, "BackgroundColor3", function(c)
        return lighten(c, 0.45)
    end)
    local tint = create("Frame", {
        Name = "Tint",
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = Accent.color,
        BackgroundTransparency = 1,
        ZIndex = z + 2,
        Parent = holder,
    })
    Glass.pill(tint)
    Accent.paint(tint, "BackgroundColor3")

    local kh = create("Frame", {
        Name = "KnobHolder",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0, M + K / 2, 0.5, 0),
        Size = UDim2.fromOffset(K, K),
        ZIndex = z + 3,
        Parent = holder,
    })
    local knobGlow = Glass.glow(kh, { Layers = 3, Spread = 8, Strength = 0.4, Level = 0, ZIndex = z + 3 })
    local knob = create("Frame", {
        Name = "Knob",
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = Theme.KnobOff,
        BackgroundTransparency = 0,
        ZIndex = z + 4,
        Parent = kh,
    })
    Glass.pill(knob)
    local bead = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.34, 0, 0.32, 0),
        Size = UDim2.new(0.34, 0, 0.34, 0),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 0.62,
        ZIndex = z + 5,
        Parent = knob,
    })
    Glass.pill(bead)

    local function render(animate)
        local onX = W - M - K / 2
        local x = state and onX or (M + K / 2)
        setOrTween(kh, { Position = UDim2.new(0, x, 0.5, 0) }, animate, 0.4, EASE.Back)
        setOrTween(knob, { BackgroundColor3 = state and Accent.color or Theme.KnobOff }, animate, 0.25)
        setOrTween(tint, { BackgroundTransparency = state and 0.78 or 1 }, animate, 0.3)
        setOrTween(stroke, { Color = state and Accent.color or WHITE }, animate, 0.3)
        knobGlow.Set(state and 1 or 0, animate)
        glow.Set(state and 0.6 or 0, animate)
    end

    local function sweep()
        runId = runId + 1
        local id = runId
        local fromX = state and -0.4 or 1.4
        local toX = state and 1.4 or -0.4
        streak.Position = UDim2.new(fromX, 0, 0.5, 0)
        streak.BackgroundTransparency = 0.05
        local tw = tween(streak, 0.5, { Position = UDim2.new(toX, 0, 0.5, 0) }, EASE.Quad, DIR.Out)
        tw.Completed:Connect(function()
            if id == runId then
                streak.BackgroundTransparency = 1
            end
        end)
    end

    Accent.bind(function(c)
        if state then
            knob.BackgroundColor3 = c
            stroke.Color = c
        end
    end)

    local obj = { Frame = holder }
    function obj.Get()
        return state
    end
    function obj.Set(v, silent)
        v = v and true or false
        if v == state then
            return
        end
        state = v
        render(true)
        sweep()
        if not silent then
            safeCall(opts.Callback, state)
        end
    end
    function obj.Toggle()
        obj.Set(not state)
    end
    function obj.SetInstant(v)
        state = v and true or false
        render(false)
    end

    render(false)
    if not opts.Passive then
        local hit = create("TextButton", {
            Name = "Hit",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, 0, 0.5, 0),
            Size = UDim2.new(1, 16, 1, 12),
            ZIndex = z + 6,
            Parent = holder,
        })
        Interact.bind(hit, {
            Ripple = false,
            OnClick = function()
                obj.Toggle()
            end,
        })
    end
    return obj
end

-- Card with title, status line (icon + text) and a toggle at the right
-- opts: Parent, Title, OnText, OffText, Icon, Size, Height, Default,
--       Callback, LayoutOrder
function Widgets.ToggleCard(opts)
    local card = Glass.panel(opts.Parent, {
        Name = opts.Title,
        Size = opts.Size or UDim2.new(1, 0, 0, opts.Height or 66),
        LayoutOrder = opts.LayoutOrder,
        Radius = 20,
    })
    local overlay = Glass.overlay(card, 20)
    local wash = Glass.tint(card, 20, 1)
    Widgets.label(card, {
        Name = "Title",
        Position = UDim2.new(0, 16, 0, 12),
        Size = UDim2.new(1, -96, 0, 20),
        Text = opts.Title,
        Font = FONT.Bold,
        TextSize = 15,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    local subX = opts.Icon and 36 or 16
    local subIcon = nil
    if opts.Icon then
        subIcon = Icons.new(opts.Icon, card, {
            Size = 14,
            Color = Theme.SubText,
            Position = UDim2.new(0, 23, 0, 45),
        })
    end
    local sub = Widgets.label(card, {
        Name = "Status",
        Position = UDim2.new(0, subX, 0, 36),
        Size = UDim2.new(1, -(subX + 14), 0, 18),
        Text = opts.OffText or "Off",
        TextSize = 12,
        TextColor3 = Theme.SubText,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })

    local toggle
    local function refresh(animate)
        local on = toggle.Get()
        sub.Text = on and (opts.OnText or "On") or (opts.OffText or "Off")
        setOrTween(sub, { TextColor3 = on and lighten(Accent.color, 0.25) or Theme.SubText }, animate, 0.25)
        if subIcon then
            subIcon.SetColor(on and Accent.color or Theme.SubText, animate)
        end
        setOrTween(wash, { BackgroundTransparency = on and 0.9 or 1 }, animate, 0.35)
    end

    toggle = Widgets.Toggle({
        Parent = card,
        Passive = true,
        Default = opts.Default,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0, 26),
        Callback = function(v)
            refresh(true)
            safeCall(opts.Callback, v)
        end,
    })
    refresh(false)
    Accent.bind(function()
        refresh(false)
    end)

    local hit = create("TextButton", {
        Name = "Hit",
        Size = UDim2.new(1, 0, 1, 0),
        ZIndex = Z.Over,
        Parent = card,
    })
    Interact.bind(hit, {
        Overlay = overlay,
        Radius = 20,
        RippleHost = card,
        OnClick = function()
            toggle.Toggle()
        end,
    })

    local obj = { Frame = card, Toggle = toggle }
    function obj.Get()
        return toggle.Get()
    end
    function obj.Set(v, silent)
        toggle.Set(v, silent)
        refresh(true)
    end
    return obj
end

-- ----------------------------------------------------------------------
-- 3.4 Slider card (touch drag, tap to jump, scroll lock while dragging)
-- opts: Parent, Title, Min, Max, Step, Default, Decimals, Suffix, Callback,
--       Size, Height, LayoutOrder
-- ----------------------------------------------------------------------
function Widgets.Slider(opts)
    local min = opts.Min or 0
    local max = opts.Max or 100
    local step = opts.Step or 1
    local decimals = opts.Decimals or 0
    local suffix = opts.Suffix or ""
    local value = clamp(opts.Default or min, min, max)

    local card = Glass.panel(opts.Parent, {
        Name = opts.Title,
        Size = opts.Size or UDim2.new(1, 0, 0, opts.Height or 72),
        LayoutOrder = opts.LayoutOrder,
        Radius = 20,
    })
    Widgets.label(card, {
        Name = "Title",
        Position = UDim2.new(0, 16, 0, 11),
        Size = UDim2.new(1, -120, 0, 20),
        Text = opts.Title,
        Font = FONT.Bold,
        TextSize = 14,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    local valueLabel = Widgets.label(card, {
        Name = "Value",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -16, 0, 11),
        Size = UDim2.new(0, 96, 0, 20),
        Font = FONT.Bold,
        TextSize = 14,
        TextXAlignment = Enum.TextXAlignment.Right,
    })
    Accent.paint(valueLabel, "TextColor3")

    local track = create("Frame", {
        Name = "Track",
        Position = UDim2.new(0, 16, 0, 49),
        Size = UDim2.new(1, -32, 0, 6),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 0.5,
        ZIndex = Z.Content,
        Parent = card,
    })
    Glass.pill(track)
    create("UIGradient", {
        Rotation = 90,
        Color = cseq({ { 0, Color3.fromRGB(58, 62, 60) }, { 1, Color3.fromRGB(12, 13, 13) } }),
        Parent = track,
    })
    Glass.edge(track, { Sequence = Glass.EDGE_SOFT })
    local fill = create("Frame", {
        Name = "Fill",
        Size = UDim2.new(0, 0, 1, 0),
        BackgroundColor3 = Accent.color,
        BackgroundTransparency = 0,
        ZIndex = Z.Content + 1,
        Parent = track,
    })
    Glass.pill(fill)
    Accent.paint(fill, "BackgroundColor3")
    create("UIGradient", { Transparency = seq({ { 0, 0.5 }, { 1, 0 } }), Parent = fill })

    local kh = create("Frame", {
        Name = "KnobHolder",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.fromOffset(18, 18),
        ZIndex = Z.Content + 2,
        Parent = track,
    })
    local knobScale = create("UIScale", { Scale = 1, Parent = kh })
    local knobGlow = Glass.glow(kh, { Layers = 3, Spread = 8, Strength = 0.35, Level = 0.35, ZIndex = Z.Content + 2 })
    local knob = create("Frame", {
        Name = "Knob",
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 0,
        ZIndex = Z.Content + 3,
        Parent = kh,
    })
    Glass.pill(knob)
    local ring = create("UIStroke", {
        Color = Accent.color,
        Thickness = 2,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = knob,
    })
    Accent.paint(ring, "Color")

    local function fmt(v)
        return string.format("%." .. tostring(decimals) .. "f", v) .. suffix
    end

    local function render(animate)
        local a = 0
        if max > min then
            a = (value - min) / (max - min)
        end
        setOrTween(fill, { Size = UDim2.new(a, 0, 1, 0) }, animate, 0.15, EASE.Quad)
        setOrTween(kh, { Position = UDim2.new(a, 0, 0.5, 0) }, animate, 0.15, EASE.Quad)
        valueLabel.Text = fmt(value)
    end

    local function commit(v, silent, animate)
        v = min + roundTo(clamp(v, min, max) - min, step)
        v = clamp(tonumber(string.format("%." .. tostring(decimals + 2) .. "f", v)) or v, min, max)
        if v == value then
            return
        end
        value = v
        render(animate)
        if not silent then
            safeCall(opts.Callback, value)
        end
    end

    local hit = create("TextButton", {
        Name = "Hit",
        Position = UDim2.new(0, 6, 0, 34),
        Size = UDim2.new(1, -12, 0, 34),
        ZIndex = Z.Over,
        Parent = card,
    })
    local function fromInput(input)
        local w = math.max(track.AbsoluteSize.X, 1)
        local a = clamp((input.Position.X - track.AbsolutePosition.X) / w, 0, 1)
        commit(lerp(min, max, a), false, false)
    end
    hit.InputBegan:Connect(function(input)
        if not isPress(input) then
            return
        end
        Scroll.lock(card, true)
        tween(knobScale, 0.18, { Scale = 1.25 }, EASE.Back)
        knobGlow.Set(1, true)
        fromInput(input)
        Interact.track(input, fromInput, function()
            Scroll.lock(card, false)
            tween(knobScale, 0.26, { Scale = 1 }, EASE.Back)
            knobGlow.Set(0.35, true)
        end)
    end)

    render(false)
    local obj = { Frame = card }
    function obj.Get()
        return value
    end
    function obj.Set(v, silent)
        commit(v, silent, true)
    end
    return obj
end

-- ----------------------------------------------------------------------
-- 3.5 Action button (primary | ghost | danger)
-- opts: Parent, Text, Icon, Style, Height, Size, Callback, LayoutOrder
-- ----------------------------------------------------------------------
Widgets.NEON_EDGE = seq({ { 0, 0.05 }, { 0.5, 0.5 }, { 1, 0.05 } })

function Widgets.Button(opts)
    local style = opts.Style or "primary"
    local h = opts.Height or 40
    local f, stroke = Glass.panel(opts.Parent, {
        Name = opts.Text,
        Size = opts.Size or UDim2.new(1, 0, 0, h),
        LayoutOrder = opts.LayoutOrder,
        Radius = h / 2,
        Alpha = 0.16,
        Spec = false,
    })
    local overlay = Glass.overlay(f, h / 2)
    local grad = stroke:FindFirstChildOfClass("UIGradient")
    if style == "primary" then
        Glass.tint(f, h / 2, 0.72)
        grad.Transparency = Widgets.NEON_EDGE
        Accent.paint(stroke, "Color")
    elseif style == "danger" then
        local t = create("Frame", {
            Name = "Tint",
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundColor3 = Theme.Danger,
            BackgroundTransparency = 0.78,
            ZIndex = Z.Tint,
            Parent = f,
        })
        Glass.pill(t)
        grad.Transparency = Widgets.NEON_EDGE
        stroke.Color = Theme.Danger
    end

    local row = create("Frame", {
        Name = "Content",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        ZIndex = Z.Content,
        Parent = f,
    })
    create("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 8),
        HorizontalAlignment = Enum.HorizontalAlignment.Center,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        Parent = row,
    })
    if opts.Icon then
        Icons.new(opts.Icon, row, {
            Size = 16,
            LayoutOrder = 1,
            Color = style == "danger" and Theme.Danger or WHITE,
            Accent = style == "primary",
        })
    end
    local lbl = create("TextLabel", {
        Name = "Label",
        LayoutOrder = 2,
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        Text = opts.Text,
        Font = FONT.Bold,
        TextSize = 14,
        TextColor3 = WHITE,
        ZIndex = Z.Content,
        Parent = row,
    })

    local hit = create("TextButton", {
        Name = "Hit",
        Size = UDim2.new(1, 0, 1, 0),
        ZIndex = Z.Over,
        Parent = f,
    })
    Interact.bind(hit, {
        Overlay = overlay,
        Radius = h / 2,
        RippleHost = f,
        OnClick = function()
            safeCall(opts.Callback)
        end,
    })

    local obj = { Frame = f }
    function obj.SetText(t)
        lbl.Text = t
    end
    return obj
end

-- ----------------------------------------------------------------------
-- 3.6 Dropdown (expands in flow, so the page layout re-flows smoothly)
-- opts: Parent, Title, Options (list of strings), Default, Callback,
--       LayoutOrder
-- ----------------------------------------------------------------------
function Widgets.Dropdown(opts)
    local rowH, itemH = 50, 36
    local options = opts.Options
    local current = opts.Default or options[1]
    local open = false
    local setOpen

    local card = Glass.panel(opts.Parent, {
        Name = opts.Title,
        Size = UDim2.new(1, 0, 0, rowH),
        LayoutOrder = opts.LayoutOrder,
        Radius = 20,
        Clip = true,
    })
    local overlay = Glass.overlay(card, 20)
    Widgets.label(card, {
        Name = "Title",
        Position = UDim2.new(0, 16, 0, 0),
        Size = UDim2.new(0.5, -16, 0, rowH),
        Text = opts.Title,
        Font = FONT.Bold,
        TextSize = 14,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    local valueLabel = Widgets.label(card, {
        Name = "Value",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -42, 0, 0),
        Size = UDim2.new(0.5, -50, 0, rowH),
        Font = FONT.Medium,
        TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    Accent.paint(valueLabel, "TextColor3")
    local chev = Icons.new("chevron", card, {
        Size = 14,
        Color = Theme.SubText,
        Position = UDim2.new(1, -24, 0, rowH / 2),
    })

    local list = create("Frame", {
        Name = "List",
        Position = UDim2.new(0, 8, 0, rowH),
        Size = UDim2.new(1, -16, 0, #options * itemH),
        ZIndex = Z.Content,
        Parent = card,
    })
    create("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 0),
        Parent = list,
    })

    local items = {}
    local function paint(animate)
        valueLabel.Text = current
        for name, it in pairs(items) do
            local sel = name == current
            setOrTween(it.dot, { BackgroundTransparency = sel and 0 or 1 }, animate, 0.2)
            setOrTween(it.lbl, { TextColor3 = sel and WHITE or Theme.SubText }, animate, 0.2)
        end
    end

    local function choose(name, silent)
        local changed = name ~= current
        current = name
        paint(true)
        setOpen(false)
        if changed and not silent then
            safeCall(opts.Callback, current)
        end
    end

    for i, name in ipairs(options) do
        local item = create("TextButton", {
            Name = name,
            Size = UDim2.new(1, 0, 0, itemH),
            LayoutOrder = i,
            ZIndex = Z.Content,
            Parent = list,
        })
        local ov = Glass.overlay(item, 12)
        local dot = create("Frame", {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 12, 0.5, 0),
            Size = UDim2.fromOffset(8, 8),
            BackgroundColor3 = Accent.color,
            BackgroundTransparency = 1,
            ZIndex = Z.Content + 1,
            Parent = item,
        })
        Glass.pill(dot)
        Accent.paint(dot, "BackgroundColor3")
        local lbl = Widgets.label(item, {
            Position = UDim2.new(0, 30, 0, 0),
            Size = UDim2.new(1, -40, 1, 0),
            Text = name,
            Font = FONT.Medium,
            TextSize = 13,
            TextColor3 = Theme.SubText,
        })
        items[name] = { dot = dot, lbl = lbl }
        Interact.bind(item, {
            Overlay = ov,
            Radius = 12,
            OnClick = function()
                choose(name, false)
            end,
        })
    end

    setOpen = function(v)
        open = v
        local h = v and (rowH + #options * itemH + 10) or rowH
        tween(card, 0.38, { Size = UDim2.new(1, 0, 0, h) }, EASE.Quint)
        tween(chev.Frame, 0.3, { Rotation = v and 180 or 0 }, EASE.Quad)
    end

    local head = create("TextButton", {
        Name = "Head",
        Size = UDim2.new(1, 0, 0, rowH),
        ZIndex = Z.Over,
        Parent = card,
    })
    Interact.bind(head, {
        Overlay = overlay,
        Radius = 20,
        RippleHost = card,
        OnClick = function()
            setOpen(not open)
        end,
    })

    paint(false)
    local obj = { Frame = card }
    function obj.Get()
        return current
    end
    function obj.Set(name, silent)
        if items[name] then
            choose(name, silent)
        end
    end
    function obj.Close()
        setOpen(false)
    end
    return obj
end

-- ----------------------------------------------------------------------
-- 3.7 Input field
-- opts: Parent, Title, Placeholder, Default, MaxLength, Callback(text, enter)
-- ----------------------------------------------------------------------
function Widgets.Input(opts)
    local card = Glass.panel(opts.Parent, {
        Name = opts.Title,
        Size = UDim2.new(1, 0, 0, opts.Height or 80),
        LayoutOrder = opts.LayoutOrder,
        Radius = 20,
    })
    Widgets.label(card, {
        Name = "Title",
        Position = UDim2.new(0, 16, 0, 10),
        Size = UDim2.new(1, -32, 0, 20),
        Text = opts.Title,
        Font = FONT.Bold,
        TextSize = 14,
    })
    local field, fstroke = Glass.panel(card, {
        Name = "Field",
        Position = UDim2.new(0, 14, 0, 40),
        Size = UDim2.new(1, -28, 0, 30),
        Radius = 15,
        Alpha = 0.3,
        Spec = false,
        ZIndex = Z.Content,
    })
    local glow = Glass.glow(field, { Layers = 3, Spread = 7, Strength = 0.18, Level = 0, ZIndex = Z.Back })
    local box = create("TextBox", {
        Name = "Box",
        Position = UDim2.new(0, 12, 0, 0),
        Size = UDim2.new(1, -24, 1, 0),
        Text = opts.Default or "",
        PlaceholderText = opts.Placeholder or "Type here...",
        PlaceholderColor3 = Theme.DimText,
        Font = FONT.Medium,
        TextSize = 13,
        TextColor3 = WHITE,
        TextXAlignment = Enum.TextXAlignment.Left,
        ClearTextOnFocus = false,
        ZIndex = Z.Content + 1,
        Parent = field,
    })
    local last = box.Text
    box.Focused:Connect(function()
        tween(fstroke, 0.2, { Color = Accent.color })
        glow.Set(1, true)
    end)
    box.FocusLost:Connect(function(enter)
        tween(fstroke, 0.25, { Color = WHITE })
        glow.Set(0, true)
        local txt = box.Text
        if txt ~= last or enter then
            last = txt
            safeCall(opts.Callback, txt, enter)
        end
    end)
    if opts.MaxLength then
        box:GetPropertyChangedSignal("Text"):Connect(function()
            if #box.Text > opts.MaxLength then
                box.Text = string.sub(box.Text, 1, opts.MaxLength)
            end
        end)
    end

    local obj = { Frame = card, Box = box }
    function obj.Get()
        return box.Text
    end
    function obj.Set(text)
        box.Text = text
        last = text
    end
    return obj
end

-- ----------------------------------------------------------------------
-- 3.8 Chips (accent picker). Options: list of { Name, Color }
-- opts: Parent, Title, Options, Default, Callback, LayoutOrder
-- ----------------------------------------------------------------------
function Widgets.Chips(opts)
    local current = opts.Default
    local card = Glass.panel(opts.Parent, {
        Name = opts.Title,
        Size = UDim2.new(1, 0, 0, 84),
        LayoutOrder = opts.LayoutOrder,
        Radius = 20,
    })
    Widgets.label(card, {
        Name = "Title",
        Position = UDim2.new(0, 16, 0, 10),
        Size = UDim2.new(1, -32, 0, 20),
        Text = opts.Title,
        Font = FONT.Bold,
        TextSize = 14,
    })
    local row = create("Frame", {
        Name = "Chips",
        Position = UDim2.new(0, 14, 0, 40),
        Size = UDim2.new(1, -28, 0, 32),
        ZIndex = Z.Content,
        Parent = card,
    })
    create("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 8),
        VerticalAlignment = Enum.VerticalAlignment.Center,
        Parent = row,
    })

    local chips = {}
    local function paint(animate)
        for name, c in pairs(chips) do
            local sel = name == current
            setOrTween(c.ring, { Transparency = sel and 0.05 or 1 }, animate, 0.25)
            setOrTween(c.lbl, { TextColor3 = sel and WHITE or Theme.SubText }, animate, 0.25)
            c.glow.Set(sel and 1 or 0, animate)
        end
    end
    local function choose(name, silent)
        if name == current then
            return
        end
        current = name
        paint(true)
        if not silent then
            safeCall(opts.Callback, name)
        end
    end

    for i, o in ipairs(opts.Options) do
        local w = Widgets.measure(o.Name, 12, FONT.Medium) + 44
        local chip = create("TextButton", {
            Name = o.Name,
            Size = UDim2.new(0, w, 1, 0),
            LayoutOrder = i,
            BackgroundColor3 = WHITE,
            BackgroundTransparency = 0.5,
            ZIndex = Z.Content,
            Parent = row,
        })
        Glass.pill(chip)
        create("UIGradient", {
            Rotation = 90,
            Color = cseq({ { 0, Color3.fromRGB(50, 54, 52) }, { 1, Color3.fromRGB(16, 17, 17) } }),
            Parent = chip,
        })
        Glass.edge(chip, { Sequence = Glass.EDGE_SOFT })
        local overlay = Glass.overlay(chip, 16)
        local chipGlow = Glass.glow(chip, {
            Layers = 3,
            Spread = 7,
            Strength = 0.2,
            Level = 0,
            Color = o.Color,
            ZIndex = Z.Back,
        })
        local ringFrame = create("Frame", {
            Name = "Ring",
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 1,
            ZIndex = Z.Content + 2,
            Parent = chip,
        })
        Glass.pill(ringFrame)
        local ring = create("UIStroke", {
            Color = o.Color,
            Thickness = 1.5,
            Transparency = 1,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
            Parent = ringFrame,
        })
        local dot = create("Frame", {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 12, 0.5, 0),
            Size = UDim2.fromOffset(10, 10),
            BackgroundColor3 = o.Color,
            BackgroundTransparency = 0,
            ZIndex = Z.Content + 1,
            Parent = chip,
        })
        Glass.pill(dot)
        local lbl = Widgets.label(chip, {
            Position = UDim2.new(0, 28, 0, 0),
            Size = UDim2.new(1, -34, 1, 0),
            Text = o.Name,
            Font = FONT.Medium,
            TextSize = 12,
            TextColor3 = Theme.SubText,
            ZIndex = Z.Content + 1,
        })
        chips[o.Name] = { ring = ring, lbl = lbl, glow = chipGlow }
        Interact.bind(chip, {
            Overlay = overlay,
            Radius = 16,
            OnClick = function()
                choose(o.Name, false)
            end,
        })
    end
    paint(false)

    local obj = { Frame = card }
    function obj.Get()
        return current
    end
    function obj.Set(name, silent)
        if chips[name] then
            choose(name, silent)
        end
    end
    return obj
end

-- ----------------------------------------------------------------------
-- 3.9 Picker strip (the reference's temperature selector): the selected
--     value is large and white inside a frosted band, neighbours fade out.
--     Swipe to change, or tap a neighbour.
-- opts: Parent, Title, Subtitle, Items, Default, Format, Slot, Callback,
--       Toggle (bool), ToggleDefault, OnToggle, LayoutOrder, Height
-- ----------------------------------------------------------------------
function Widgets.Strip(opts)
    local items = opts.Items
    local slot = opts.Slot or 58
    local index = 1
    for i, v in ipairs(items) do
        if v == opts.Default then
            index = i
        end
    end
    local function fmt(v)
        if opts.Format then
            return opts.Format(v)
        end
        return tostring(v)
    end

    local card = Glass.panel(opts.Parent, {
        Name = opts.Title,
        Size = UDim2.new(1, 0, 0, opts.Height or 112),
        LayoutOrder = opts.LayoutOrder,
        Radius = 22,
    })
    local wash = Glass.tint(card, 22, 1)
    Widgets.label(card, {
        Name = "Title",
        Position = UDim2.new(0, 18, 0, 12),
        Size = UDim2.new(1, -110, 0, 20),
        Text = opts.Title,
        Font = FONT.Bold,
        TextSize = 15,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    Widgets.label(card, {
        Name = "Subtitle",
        Position = UDim2.new(0, 18, 0, 34),
        Size = UDim2.new(1, -110, 0, 16),
        Text = opts.Subtitle or "",
        TextSize = 12,
        TextColor3 = Theme.DimText,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    local toggle = nil
    if opts.Toggle then
        toggle = Widgets.Toggle({
            Parent = card,
            Default = opts.ToggleDefault,
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -14, 0, 28),
            Callback = function(v)
                setOrTween(wash, { BackgroundTransparency = v and 0.9 or 1 }, true, 0.35)
                safeCall(opts.OnToggle, v)
            end,
        })
        if opts.ToggleDefault then
            wash.BackgroundTransparency = 0.9
        end
    end

    local area = create("Frame", {
        Name = "Strip",
        Position = UDim2.new(0, 0, 0, 62),
        Size = UDim2.new(1, 0, 0, 42),
        ClipsDescendants = true,
        ZIndex = Z.Content,
        Parent = card,
    })
    local band = create("Frame", {
        Name = "Band",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.fromOffset(slot + 18, 38),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 0.86,
        ZIndex = Z.Tint,
        Parent = area,
    })
    Glass.corner(band, 14)
    create("UIGradient", {
        Rotation = 90,
        Transparency = seq({ { 0, 0.1 }, { 1, 0.6 } }),
        Parent = band,
    })
    Glass.edge(band, { Sequence = Glass.EDGE_SOFT })

    local labels = {}
    local function place(i, animate)
        local d = i - index
        local ad = math.abs(d)
        local size = 15
        local alpha = 0.62
        if d == 0 then
            size = 26
            alpha = 0
        elseif ad == 1 then
            size = 16
            alpha = 0.3
        elseif ad > 2 then
            alpha = 1
        end
        setOrTween(labels[i], {
            Position = UDim2.new(0.5, d * slot, 0.5, 0),
            TextSize = size,
            TextTransparency = alpha,
        }, animate, 0.34, EASE.Quint)
    end
    for i, v in ipairs(items) do
        labels[i] = create("TextLabel", {
            Name = "Item" .. tostring(i),
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, (i - index) * slot, 0.5, 0),
            Size = UDim2.fromOffset(slot, 36),
            Text = fmt(v),
            Font = FONT.Medium,
            TextSize = 15,
            TextColor3 = WHITE,
            TextTransparency = 1,
            ZIndex = Z.Content + 1,
            Parent = area,
        })
        place(i, false)
    end

    local function choose(i, silent)
        i = clamp(i, 1, #items)
        if i == index then
            return
        end
        index = i
        for k = 1, #items do
            place(k, true)
        end
        if not silent then
            safeCall(opts.Callback, items[index], index)
        end
    end

    local hit = create("TextButton", {
        Name = "Hit",
        Size = UDim2.new(1, 0, 1, 0),
        ZIndex = Z.Over,
        Parent = area,
    })
    hit.InputBegan:Connect(function(input)
        if not isPress(input) then
            return
        end
        local startX = input.Position.X
        local startIndex = index
        local moved = false
        Scroll.lock(card, true)
        Interact.track(input, function(inp)
            local dx = inp.Position.X - startX
            if math.abs(dx) > 8 then
                moved = true
            end
            if moved then
                local px = slot * uiScaleValue()
                choose(startIndex - math.floor(dx / px + 0.5), false)
            end
        end, function()
            Scroll.lock(card, false)
            if not moved then
                local cx = area.AbsolutePosition.X + area.AbsoluteSize.X / 2
                local px = slot * uiScaleValue()
                choose(startIndex + math.floor((startX - cx) / px + 0.5), false)
            end
        end)
    end)

    local obj = { Frame = card, Toggle = toggle }
    function obj.Get()
        return items[index]
    end
    function obj.Set(value, silent)
        for i, v in ipairs(items) do
            if v == value then
                choose(i, silent)
            end
        end
    end
    return obj
end

-- ----------------------------------------------------------------------
-- 3.10 Read-only blocks: stat tile, info row, note
-- ----------------------------------------------------------------------
function Widgets.StatTile(opts)
    local card = Glass.panel(opts.Parent, {
        Name = opts.Title,
        Size = opts.Size or UDim2.new(1 / 3, -7, 1, 0),
        LayoutOrder = opts.LayoutOrder or 0,
        Radius = 18,
    })
    Widgets.label(card, {
        Position = UDim2.new(0, 14, 0, 9),
        Size = UDim2.new(1, -40, 0, 14),
        Text = string.upper(opts.Title),
        Font = FONT.Bold,
        TextSize = 10,
        TextColor3 = Theme.SubText,
    })
    local dot = Widgets.StatusDot({
        Parent = card,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -8, 0, 4),
        Size = 6,
        Kind = "idle",
    })
    local value = Widgets.label(card, {
        Position = UDim2.new(0, 14, 0, 25),
        Size = UDim2.new(1, -20, 0, 28),
        Text = "--",
        Font = FONT.Bold,
        TextSize = 24,
    })
    Widgets.label(card, {
        Position = UDim2.new(0, 14, 0, 53),
        Size = UDim2.new(1, -20, 0, 14),
        Text = opts.Unit or "",
        TextSize = 11,
        TextColor3 = Theme.DimText,
    })
    local obj = { Frame = card }
    function obj.Set(text, kind)
        value.Text = text
        dot.Set(kind or "ok", true)
    end
    return obj
end

function Widgets.InfoRow(opts)
    local card = Glass.panel(opts.Parent, {
        Name = opts.Title,
        Size = UDim2.new(1, 0, 0, opts.Height or 42),
        LayoutOrder = opts.LayoutOrder,
        Radius = 16,
        Alpha = 0.28,
        Spec = false,
    })
    local dot = nil
    local x = 16
    if opts.Kind then
        dot = Widgets.StatusDot({
            Parent = card,
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 10, 0.5, 0),
            Size = 7,
            Kind = opts.Kind,
        })
        x = 34
    end
    Widgets.label(card, {
        Position = UDim2.new(0, x, 0, 0),
        Size = UDim2.new(0.45, -x, 1, 0),
        Text = opts.Title,
        TextSize = 13,
        TextColor3 = Theme.SubText,
    })
    local value = Widgets.label(card, {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -16, 0, 0),
        Size = UDim2.new(0.55, -16, 1, 0),
        Text = opts.Value or "",
        Font = FONT.Medium,
        TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    local obj = { Frame = card }
    function obj.Set(text, kind)
        value.Text = text
        if dot and kind then
            dot.Set(kind, true)
        end
    end
    return obj
end

function Widgets.Note(opts)
    local card = Glass.panel(opts.Parent, {
        Name = "Note",
        Size = UDim2.new(1, 0, 0, 0),
        LayoutOrder = opts.LayoutOrder,
        Radius = 16,
        Alpha = 0.3,
        Spec = false,
    })
    card.AutomaticSize = Enum.AutomaticSize.Y
    create("UIPadding", {
        PaddingTop = UDim.new(0, 12),
        PaddingBottom = UDim.new(0, 12),
        PaddingLeft = UDim.new(0, 16),
        PaddingRight = UDim.new(0, 16),
        Parent = card,
    })
    local lbl = Widgets.label(card, {
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Text = opts.Text,
        TextWrapped = true,
        TextSize = 12,
        TextColor3 = Theme.SubText,
        LineHeight = 1.15,
        TextYAlignment = Enum.TextYAlignment.Top,
    })
    return { Frame = card, Label = lbl }
end

-- ======================================================================
-- PART 4/7 : NOTIFIER, LOADER, FLOATING ICON
--   Toast notifications + history + notification-center panel, the
--   animated loading screen and the draggable floating open button.
--   CONNECTS AFTER : PART 3 (Icons, Widgets) and PART 2 (Glass, Interact)
--   PROVIDES TO    : PART 5 (Window mounts Loader + bell panel, hooks
--                    FloatIcon.onTap), PART 6 (Notifier.push), PART 7 (boot)
--   NEW NAMES      : Loader, FloatIcon, UI.viewport
--                    (Notifier / UI were declared in PART 1 and are only
--                    extended here)
-- ======================================================================

-- ----------------------------------------------------------------------
-- 4.0 Shared viewport helper (used by FloatIcon and the Window)
-- ----------------------------------------------------------------------
function UI.viewport()
    local gui = UI.shell and UI.shell.Gui
    if gui then
        local v = gui.AbsoluteSize
        if v.X > 100 and v.Y > 100 then
            return v
        end
    end
    local cam = Workspace.CurrentCamera
    if cam and cam.ViewportSize.X > 100 then
        return cam.ViewportSize
    end
    return Vector2.new(820, 400)
end

-- ----------------------------------------------------------------------
-- 4.1 Notifier: toasts + history + listeners
-- ----------------------------------------------------------------------
Notifier.history = {}
Notifier.active = {}
Notifier.listeners = {}
Notifier.unread = 0
Notifier.counter = 0
Notifier.panelOpen = false
Notifier.TOAST_H = 66
Notifier.MAX_TOASTS = 4
Notifier.DOT = { success = "ok", warn = "warn", error = "bad", info = "info" }

function Notifier.color(kind)
    if kind == "success" then
        return Accent.color
    elseif kind == "warn" then
        return Theme.Warn
    elseif kind == "error" then
        return Theme.Danger
    end
    return Theme.Info
end

-- fn(unreadCount) is called whenever history / unread changes
function Notifier.onChange(fn)
    Notifier.listeners[#Notifier.listeners + 1] = fn
end

function Notifier.emit()
    for _, fn in ipairs(Notifier.listeners) do
        safeCall(fn, Notifier.unread)
    end
end

function Notifier.markRead()
    Notifier.unread = 0
    Notifier.emit()
end

function Notifier.clear()
    Notifier.history = {}
    Notifier.unread = 0
    Notifier.emit()
end

function Notifier.init(gui)
    Notifier.holder = create("Frame", {
        Name = "Toasts",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -14, 0, 14),
        Size = UDim2.new(0, 286, 1, -28),
        ZIndex = Z.Pop,
        Parent = gui,
    })
    create("UIListLayout", {
        FillDirection = Enum.FillDirection.Vertical,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 8),
        HorizontalAlignment = Enum.HorizontalAlignment.Right,
        VerticalAlignment = Enum.VerticalAlignment.Top,
        Parent = Notifier.holder,
    })
end

-- slide out, then collapse the slot so the toasts below glide up
function Notifier.dismiss(item)
    if item.dead then
        return
    end
    item.dead = true
    local idx = indexOf(Notifier.active, item)
    if idx then
        table.remove(Notifier.active, idx)
    end
    if not item.wrap or not item.wrap.Parent then
        return
    end
    tween(item.card, 0.3, { Position = UDim2.new(1, 330, 0, 0), GroupTransparency = 1 }, EASE.Quad, DIR.In)
    task.delay(0.28 / Anim.speed, function()
        if item.wrap and item.wrap.Parent then
            tween(item.wrap, 0.22, { Size = UDim2.new(1, 0, 0, 0) }, EASE.Quad, DIR.Out)
            task.delay(0.3 / Anim.speed, function()
                if item.wrap then
                    item.wrap:Destroy()
                end
            end)
        end
    end)
end

function Notifier.show(item)
    local H = Notifier.TOAST_H
    local color = Notifier.color(item.kind)
    local wrap = create("Frame", {
        Name = "ToastWrap",
        Size = UDim2.new(1, 0, 0, 0),
        LayoutOrder = item.id,
        Parent = Notifier.holder,
    })
    local card = create("CanvasGroup", {
        Name = "Toast",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, 330, 0, 0),
        Size = UDim2.new(1, 0, 0, H),
        GroupTransparency = 1,
        Parent = wrap,
    })
    local panel = Glass.panel(card, { Size = UDim2.new(1, 0, 1, 0), Radius = 18, Alpha = 0.06, Static = true })

    local bar = create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 12, 0.5, -2),
        Size = UDim2.new(0, 4, 1, -34),
        BackgroundColor3 = color,
        BackgroundTransparency = 0,
        ZIndex = Z.Content,
        Parent = panel,
    })
    Glass.pill(bar)
    Glass.glow(bar, { Color = color, Layers = 3, Spread = 8, Strength = 0.3, Level = 1, ZIndex = Z.Tint })

    Widgets.label(panel, {
        Position = UDim2.new(0, 28, 0, 9),
        Size = UDim2.new(1, -62, 0, 18),
        Text = item.title,
        Font = FONT.Bold,
        TextSize = 13,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    Widgets.label(panel, {
        Position = UDim2.new(0, 28, 0, 27),
        Size = UDim2.new(1, -62, 0, 28),
        Text = item.text,
        TextSize = 12,
        TextColor3 = Theme.SubText,
        TextWrapped = true,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    local dot = create("Frame", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -14, 0, 14),
        Size = UDim2.fromOffset(8, 8),
        BackgroundColor3 = color,
        BackgroundTransparency = 0,
        ZIndex = Z.Content,
        Parent = panel,
    })
    Glass.pill(dot)

    local track = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -7),
        Size = UDim2.new(1, -28, 0, 2),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 0.9,
        ZIndex = Z.Content,
        Parent = panel,
    })
    Glass.pill(track)
    local fill = create("Frame", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = color,
        BackgroundTransparency = 0,
        ZIndex = Z.Content + 1,
        Parent = track,
    })
    Glass.pill(fill)

    local hit = create("TextButton", { Size = UDim2.new(1, 0, 1, 0), ZIndex = Z.Over, Parent = panel })
    hit.Activated:Connect(function()
        Notifier.dismiss(item)
    end)

    item.wrap, item.card = wrap, card
    Notifier.active[#Notifier.active + 1] = item
    while #Notifier.active > Notifier.MAX_TOASTS do
        Notifier.dismiss(Notifier.active[1])
    end

    tween(wrap, 0.3, { Size = UDim2.new(1, 0, 0, H) }, EASE.Quint)
    tween(card, 0.55, { Position = UDim2.new(1, 0, 0, 0) }, EASE.Back, DIR.Out, 0.05)
    tween(card, 0.3, { GroupTransparency = 0 }, EASE.Quad, DIR.Out, 0.05)
    -- the countdown bar uses real seconds (not scaled by the animation speed)
    TweenService:Create(fill, TweenInfo.new(item.duration, Enum.EasingStyle.Linear), {
        Size = UDim2.new(0, 0, 1, 0),
    }):Play()
    task.delay(item.duration, function()
        Notifier.dismiss(item)
    end)
end

-- Kind: info | success | warn | error.  Returns the history item.
function Notifier.push(opts)
    opts = opts or {}
    Notifier.counter = Notifier.counter + 1
    local item = {
        id = Notifier.counter,
        title = tostring(opts.Title or "Notice"),
        text = tostring(opts.Text or ""),
        kind = opts.Kind or "info",
        duration = opts.Duration or Settings.ToastTime,
        time = os.date("%H:%M:%S"),
    }
    table.insert(Notifier.history, 1, item)
    if #Notifier.history > 30 then
        table.remove(Notifier.history)
    end
    if not Notifier.panelOpen then
        Notifier.unread = Notifier.unread + 1
    end
    Notifier.emit()
    if Settings.Toasts and Notifier.holder and alive and not opts.Silent then
        Notifier.show(item)
    end
    return item
end

function Notifier.notify(title, text, kind, duration)
    return Notifier.push({ Title = title, Text = text, Kind = kind, Duration = duration })
end

-- ----------------------------------------------------------------------
-- 4.2 Notification center (opened by the bell in the header)
-- ----------------------------------------------------------------------
function Notifier.refreshPanel()
    local p = Notifier.panel
    if not p then
        return
    end
    for _, ch in ipairs(p.List:GetChildren()) do
        if ch:IsA("Frame") then
            ch:Destroy()
        end
    end
    p.Empty.Visible = #Notifier.history == 0
    for i, item in ipairs(Notifier.history) do
        local row = create("Frame", {
            Name = "Item",
            Size = UDim2.new(1, 0, 0, 50),
            BackgroundColor3 = WHITE,
            BackgroundTransparency = 0.94,
            LayoutOrder = i,
            ZIndex = Z.Content,
            Parent = p.List,
        })
        Glass.corner(row, 12)
        local dot = create("Frame", {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 12, 0.5, 0),
            Size = UDim2.fromOffset(8, 8),
            BackgroundColor3 = Notifier.color(item.kind),
            BackgroundTransparency = 0,
            ZIndex = Z.Content,
            Parent = row,
        })
        Glass.pill(dot)
        Widgets.label(row, {
            Position = UDim2.new(0, 28, 0, 6),
            Size = UDim2.new(1, -92, 0, 18),
            Text = item.title,
            Font = FONT.Bold,
            TextSize = 12,
            TextTruncate = Enum.TextTruncate.AtEnd,
        })
        Widgets.label(row, {
            Position = UDim2.new(0, 28, 0, 24),
            Size = UDim2.new(1, -40, 0, 20),
            Text = item.text,
            TextSize = 11,
            TextColor3 = Theme.SubText,
            TextTruncate = Enum.TextTruncate.AtEnd,
        })
        Widgets.label(row, {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -10, 0, 7),
            Size = UDim2.new(0, 56, 0, 16),
            Text = item.time,
            TextSize = 10,
            TextColor3 = Theme.DimText,
            TextXAlignment = Enum.TextXAlignment.Right,
        })
    end
end

-- Builds the popover inside `parent` (the window body).
-- Returns { Frame, Open, Close, Toggle, IsOpen }
function Notifier.buildPanel(parent)
    local W, H = 300, 236
    local cg = create("CanvasGroup", {
        Name = "NotificationCenter",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -14, 0, 70),
        Size = UDim2.fromOffset(W, H),
        GroupTransparency = 1,
        Visible = false,
        ZIndex = Z.Pop,
        Parent = parent,
    })
    local panel = Glass.panel(cg, { Size = UDim2.new(1, 0, 1, 0), Radius = 20, Alpha = 0.02, Static = true })
    Widgets.label(panel, {
        Position = UDim2.new(0, 16, 0, 8),
        Size = UDim2.new(1, -100, 0, 30),
        Text = "Notifications",
        Font = FONT.Bold,
        TextSize = 14,
    })

    local clear = create("TextButton", {
        Name = "Clear",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -12, 0, 11),
        Size = UDim2.fromOffset(62, 26),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 0.92,
        Text = "Clear",
        Font = FONT.Medium,
        TextSize = 12,
        TextColor3 = Theme.SubText,
        ZIndex = Z.Content,
        Parent = panel,
    })
    Glass.pill(clear)
    Glass.edge(clear, { Thickness = 1, Sequence = Glass.EDGE_SOFT })
    Interact.bind(clear, { Radius = 13, OnClick = Notifier.clear })

    local list = create("ScrollingFrame", {
        Name = "List",
        Position = UDim2.fromOffset(10, 44),
        Size = UDim2.new(1, -20, 1, -54),
        ScrollBarThickness = 2,
        ZIndex = Z.Content,
        Parent = panel,
    })
    create("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 6),
        Parent = list,
    })
    local empty = Widgets.label(panel, {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.55, 0),
        Size = UDim2.new(1, -40, 0, 24),
        Text = "No notifications yet",
        TextSize = 12,
        TextColor3 = Theme.DimText,
        TextXAlignment = Enum.TextXAlignment.Center,
    })

    local obj = { Frame = cg }
    Notifier.panel = { List = list, Empty = empty }

    function obj.IsOpen()
        return Notifier.panelOpen
    end
    function obj.Open()
        if Notifier.panelOpen then
            return
        end
        Notifier.panelOpen = true
        Notifier.refreshPanel()
        Notifier.markRead()
        cg.Visible = true
        cg.Position = UDim2.new(1, -14, 0, 58)
        tween(cg, 0.4, { Position = UDim2.new(1, -14, 0, 70) }, EASE.Quint)
        tween(cg, 0.28, { GroupTransparency = 0 }, EASE.Quad)
    end
    function obj.Close()
        if not Notifier.panelOpen then
            return
        end
        Notifier.panelOpen = false
        tween(cg, 0.2, { GroupTransparency = 1 }, EASE.Quad, DIR.In)
        task.delay(0.22 / Anim.speed, function()
            if not Notifier.panelOpen then
                cg.Visible = false
            end
        end)
    end
    function obj.Toggle()
        if Notifier.panelOpen then
            obj.Close()
        else
            obj.Open()
        end
    end

    Notifier.onChange(function()
        if Notifier.panelOpen then
            Notifier.refreshPanel()
            Notifier.unread = 0
        end
    end)
    return obj
end

-- ----------------------------------------------------------------------
-- 4.3 Loader: premium animated loading screen (mounted by the Window)
-- ----------------------------------------------------------------------
local Loader = {}

-- Returns { Frame, Set(progress 0..1, text), Finish(onDone) }
function Loader.build(parent, radius)
    local cg = create("CanvasGroup", {
        Name = "Loader",
        Size = UDim2.new(1, 0, 1, 0),
        ZIndex = Z.Pop,
        Parent = parent,
    })
    Glass.corner(cg, radius)
    local base = create("Frame", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 0.03,
        ZIndex = Z.Back,
        Parent = cg,
    })
    create("UIGradient", { Rotation = 55, Color = Glass.BODY, Parent = base })

    local center = UDim2.new(0.5, 0, 0.38, 0)
    Glass.glow(cg, {
        Position = center,
        Size = UDim2.fromOffset(90, 90),
        Layers = 6,
        Spread = 70,
        Strength = 0.13,
        Level = 1,
        ZIndex = Z.Tint,
    })

    local tweens = {}
    local function ring(diameter, thickness, seconds, goal, strength)
        local r = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = center,
            Size = UDim2.fromOffset(diameter, diameter),
            ZIndex = Z.Content,
            Parent = cg,
        })
        Glass.pill(r)
        local st = create("UIStroke", {
            Thickness = thickness,
            Color = Accent.color,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
            Parent = r,
        })
        Accent.paint(st, "Color")
        local g = create("UIGradient", {
            Transparency = seq({ { 0, 1 }, { 0.5, 1 }, { 0.8, strength }, { 0.92, 0.7 }, { 1, 1 } }),
            Parent = st,
        })
        tweens[#tweens + 1] = loop(g, seconds, goal, EASE.Linear)
    end
    ring(92, 3, 1.15, { Rotation = 360 }, 0)
    ring(70, 2, 1.9, { Rotation = -360 }, 0.35)

    Icons.new("logo", cg, { Size = 46, Position = center, Accent = true, ZIndex = Z.Content + 1 })

    Widgets.label(cg, {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0.38, 62),
        Size = UDim2.fromOffset(280, 26),
        Text = CONFIG.Title,
        Font = FONT.Black,
        TextSize = 21,
        TextXAlignment = Enum.TextXAlignment.Center,
    })
    Widgets.label(cg, {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0.38, 88),
        Size = UDim2.fromOffset(280, 16),
        Text = "PREMIUM GLASS INTERFACE",
        Font = FONT.Medium,
        TextSize = 10,
        TextColor3 = Theme.DimText,
        TextXAlignment = Enum.TextXAlignment.Center,
    })

    local trackW = 236
    local track = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0.38, 118),
        Size = UDim2.fromOffset(trackW, 6),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 0.88,
        ZIndex = Z.Content,
        Parent = cg,
    })
    Glass.pill(track)
    Glass.edge(track, { Thickness = 1, Sequence = Glass.EDGE_SOFT })
    local bar = create("Frame", {
        Size = UDim2.new(0, 0, 1, 0),
        BackgroundColor3 = Accent.color,
        BackgroundTransparency = 0,
        ZIndex = Z.Content + 1,
        Parent = track,
    })
    Glass.pill(bar)
    Accent.paint(bar, "BackgroundColor3")
    Glass.glow(bar, { Layers = 3, Spread = 9, Strength = 0.4, Level = 1, ZIndex = Z.Content })

    local status = Widgets.label(cg, {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0.38, 132),
        Size = UDim2.fromOffset(trackW, 16),
        Text = "Starting...",
        TextSize = 11,
        TextColor3 = Theme.SubText,
    })
    local pct = Widgets.label(cg, {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0.38, 132),
        Size = UDim2.fromOffset(trackW, 16),
        Text = "0%",
        Font = FONT.Bold,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Right,
    })

    local obj = { Frame = cg }
    function obj.Set(p, text)
        p = clamp(p, 0, 1)
        tween(bar, 0.45, { Size = UDim2.new(p, 0, 1, 0) }, EASE.Quint)
        pct.Text = string.format("%d%%", math.floor(p * 100 + 0.5))
        if text then
            status.Text = text
            status.TextTransparency = 0.7
            tween(status, 0.3, { TextTransparency = 0 }, EASE.Quad)
        end
    end
    function obj.Finish(onDone)
        obj.Set(1, "Ready")
        task.delay(0.6 / Anim.speed, function()
            tween(cg, 0.5, { GroupTransparency = 1 }, EASE.Quad)
            task.delay(0.55 / Anim.speed, function()
                for _, tw in ipairs(tweens) do
                    Ambient.drop(tw)
                end
                cg:Destroy()
                if onDone then
                    safeCall(onDone)
                end
            end)
        end)
    end
    return obj
end

-- ----------------------------------------------------------------------
-- 4.4 FloatIcon: draggable round button that re-opens the window
-- ----------------------------------------------------------------------
local FloatIcon = { visible = false, tweens = {}, size = 58 }

function FloatIcon.moveTo(x, y)
    local vp = UI.viewport()
    local half = FloatIcon.size / 2 + 4
    FloatIcon.root.Position = UDim2.fromOffset(clamp(x, half, vp.X - half), clamp(y, half, vp.Y - half))
end

function FloatIcon.setBadge(n)
    local b = FloatIcon.badge
    if not b then
        return
    end
    b.Visible = n > 0
    FloatIcon.badgeLabel.Text = n > 9 and "9+" or tostring(n)
end

function FloatIcon.show()
    if not FloatIcon.root then
        return
    end
    FloatIcon.visible = true
    FloatIcon.root.Visible = true
    for _, tw in ipairs(FloatIcon.tweens) do
        tw:Play()
    end
    tween(FloatIcon.scale, 0.55, { Scale = 1 }, EASE.Back)
end

function FloatIcon.hide()
    if not FloatIcon.root then
        return
    end
    FloatIcon.visible = false
    tween(FloatIcon.scale, 0.22, { Scale = 0 }, EASE.Quad, DIR.In)
    task.delay(0.26 / Anim.speed, function()
        if not FloatIcon.visible and FloatIcon.root then
            FloatIcon.root.Visible = false
            for _, tw in ipairs(FloatIcon.tweens) do
                tw:Pause()
            end
        end
    end)
end

-- FloatIcon.onTap is assigned by the Window (PART 5)
function FloatIcon.build(gui)
    local S = FloatIcon.size
    local vp = UI.viewport()
    local root = create("Frame", {
        Name = "FloatIcon",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(S, vp.Y / 2),
        Size = UDim2.fromOffset(S, S),
        Visible = false,
        ZIndex = Z.Pop,
        Parent = gui,
    })
    local scale = create("UIScale", { Scale = 0, Parent = root })
    FloatIcon.root, FloatIcon.scale = root, scale

    Glass.shadow(root, { Radius = S / 2, Spread = 14, Strength = 0.7, Layers = 3, ZIndex = Z.Back })
    Glass.glow(root, { Layers = 5, Spread = 16, Strength = 0.2, Level = 1, ZIndex = Z.Back })

    local pulse = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.fromOffset(S, S),
        ZIndex = Z.Back,
        Parent = root,
    })
    Glass.pill(pulse)
    local ps = create("UIStroke", {
        Thickness = 2,
        Color = Accent.color,
        Transparency = 0.35,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = pulse,
    })
    Accent.paint(ps, "Color")

    local panel = Glass.panel(root, {
        Size = UDim2.new(1, 0, 1, 0),
        Radius = S / 2,
        Alpha = 0.0,
        Sheen = Glass.BODY,
        Static = true,
        ZIndex = Z.Tint,
    })
    Icons.new("logo", panel, { Size = 36, Accent = true, ZIndex = Z.Content })

    local neon = create("Frame", { Size = UDim2.new(1, 0, 1, 0), ZIndex = Z.Over, Parent = root })
    Glass.pill(neon)
    local ns = create("UIStroke", {
        Thickness = 1.8,
        Color = Accent.color,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = neon,
    })
    Accent.paint(ns, "Color")
    local ng = create("UIGradient", {
        Transparency = seq({ { 0, 1 }, { 0.4, 1 }, { 0.5, 0 }, { 0.6, 1 }, { 1, 1 } }),
        Parent = ns,
    })

    -- unread badge
    local badge = create("Frame", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, 2, 0, -2),
        Size = UDim2.fromOffset(20, 20),
        BackgroundColor3 = Accent.color,
        BackgroundTransparency = 0,
        Visible = false,
        ZIndex = Z.Over + 1,
        Parent = root,
    })
    Glass.pill(badge)
    Accent.paint(badge, "BackgroundColor3")
    create("UIStroke", {
        Thickness = 2,
        Color = Theme.Black,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = badge,
    })
    FloatIcon.badge = badge
    FloatIcon.badgeLabel = Widgets.label(badge, {
        Size = UDim2.new(1, 0, 1, 0),
        Text = "0",
        Font = FONT.Bold,
        TextSize = 11,
        TextColor3 = Theme.Black,
        TextXAlignment = Enum.TextXAlignment.Center,
        ZIndex = Z.Over + 2,
    })

    -- looping animations are owned by the icon (they pause while it is hidden)
    local function floatLoop(obj, seconds, goal)
        local tw = TweenService:Create(obj, TweenInfo.new(seconds, EASE.Linear, DIR.InOut, -1, false, 0), goal)
        FloatIcon.tweens[#FloatIcon.tweens + 1] = tw
    end
    floatLoop(ng, 4, { Rotation = 360 })
    floatLoop(pulse, 1.8, { Size = UDim2.fromOffset(S + 32, S + 32) })
    floatLoop(ps, 1.8, { Transparency = 1 })

    -- touch / mouse: tap opens, drag moves
    local hit = create("TextButton", { Size = UDim2.new(1, 0, 1, 0), ZIndex = Z.Over + 3, Parent = root })
    hit.InputBegan:Connect(function(input)
        if not isPress(input) then
            return
        end
        local startPointer = input.Position
        local startPos = root.Position
        local moved = false
        Interact.track(input, function(inp)
            local d = inp.Position - startPointer
            if not moved and (math.abs(d.X) + math.abs(d.Y)) > 8 then
                moved = true
                tween(scale, 0.15, { Scale = 1.1 }, EASE.Quad)
            end
            if moved then
                FloatIcon.moveTo(startPos.X.Offset + d.X, startPos.Y.Offset + d.Y)
            end
        end, function()
            tween(scale, 0.3, { Scale = 1 }, EASE.Back)
            if not moved and FloatIcon.onTap then
                safeCall(FloatIcon.onTap)
            end
        end)
    end)

    Notifier.onChange(function(unread)
        FloatIcon.setBadge(unread)
    end)
    return root
end

-- ======================================================================
-- PART 5/7 : WINDOW SHELL
--   ScreenGui, blur, smoke/neon ambient background, header (logo, title,
--   status chip, bell / minimize / expand / close), sidebar tabs with a
--   sliding glass indicator, page host, drag, open/close/minimize/expand.
--   CONNECTS AFTER : PART 4 (Loader, FloatIcon, Notifier.init/buildPanel,
--                    UI.viewport) + PART 2/3 (Glass, Interact, Icons, Widgets)
--   PROVIDES TO    : PART 6 (Window.addTab / selectTab, page.nextOrder,
--                    Window.setTitle / setStatus / setAmbient /
--                    setReflection / applyScale, Blur.refresh)
--                    PART 7 (Window.build / bind / open / close / destroy)
--   NEW NAMES      : Window, Blur
-- ======================================================================

-- ----------------------------------------------------------------------
-- 5.1 Blur (background blur while the window is open)
-- ----------------------------------------------------------------------
local Blur = { token = 0 }

function Blur.ensure()
    if Blur.obj and Blur.obj.Parent then
        return Blur.obj
    end
    local stale = Lighting:FindFirstChild(CONFIG.BlurName)
    if stale then
        stale:Destroy()
    end
    Blur.obj = create("BlurEffect", { Name = CONFIG.BlurName, Size = 0, Enabled = false, Parent = Lighting })
    return Blur.obj
end

function Blur.show()
    if not Settings.BlurEnabled or Settings.BlurSize <= 0 then
        Blur.hide()
        return
    end
    Blur.token = Blur.token + 1
    local b = Blur.ensure()
    b.Enabled = true
    tween(b, 0.55, { Size = Settings.BlurSize }, EASE.Quint)
end

function Blur.hide()
    local b = Blur.obj
    if not b or not b.Parent then
        return
    end
    Blur.token = Blur.token + 1
    local token = Blur.token
    tween(b, 0.3, { Size = 0 }, EASE.Quad)
    task.delay(0.36 / Anim.speed, function()
        if token == Blur.token and b.Parent then
            b.Enabled = false
        end
    end)
end

-- settings changed while the window is open
function Blur.refresh()
    if UI.open then
        Blur.show()
    end
end

function Blur.destroy()
    if Blur.obj then
        Blur.obj:Destroy()
        Blur.obj = nil
    end
end

-- ----------------------------------------------------------------------
-- 5.2 Window state + geometry helpers
-- ----------------------------------------------------------------------
local Window = {
    PAD = 24, -- transparent margin around the body (shadow room)
    EXPANDED = { W = 700, H = 400 },
    MIN_H = 66,
    ROW_H = 40,
    GAP = 6,
    tabs = {},
    tabByName = {},
    tabToken = 0,
    bg = { tweens = {} },
}

function Window.guiParent()
    if type(gethui) == "function" then
        local ok, res = pcall(gethui)
        if ok and typeof(res) == "Instance" then
            return res
        end
    end
    local ok, core = pcall(function()
        return game:GetService("CoreGui")
    end)
    if ok and core then
        local writable = pcall(function()
            local probe = Instance.new("Folder")
            probe.Parent = core
            probe:Destroy()
        end)
        if writable then
            return core
        end
    end
    return LocalPlayer:WaitForChild("PlayerGui")
end

-- logical (unscaled) size of the window for the current mode
function Window.logicalSize()
    if UI.expanded then
        return Window.EXPANDED.W, Window.EXPANDED.H
    end
    return WIN.W, WIN.H
end

-- scale that keeps the whole window on screen (and honours the UI Scale setting)
function Window.fit()
    local vp = UI.viewport()
    local w, h = Window.logicalSize()
    local fit = math.min((vp.X - 24) / w, (vp.Y - 24) / h)
    local want = clamp(Settings.UIScale, 70, 130) / 100
    return clamp(math.min(want, fit), 0.45, 1.6)
end

function Window.applyScale(animate)
    local shell = UI.shell
    if not shell then
        return
    end
    UI.rest = Window.fit()
    if UI.open and not UI.animating then
        setOrTween(shell.Scale, { Scale = UI.rest }, animate, 0.35, EASE.Quint)
    end
end

-- keep the window reachable: >=110px wide and the whole header on screen
function Window.moveTo(cx, cy, animate)
    local shell = UI.shell
    local vp = UI.viewport()
    local sc = shell.Scale.Scale
    local P = Window.PAD
    local halfW = shell.Root.Size.X.Offset * sc / 2
    local halfH = shell.Root.Size.Y.Offset * sc / 2
    local minX = 110 - halfW + P * sc
    local maxX = vp.X - 110 + halfW - P * sc
    local minY = halfH - P * sc
    local maxY = vp.Y - 60 + halfH - P * sc
    local x = clamp(cx, minX, math.max(minX, maxX))
    local y = clamp(cy, minY, math.max(minY, maxY))
    setOrTween(shell.Root, { Position = UDim2.fromOffset(x, y) }, animate, 0.35, EASE.Quint)
end

function Window.clamp(animate)
    local p = UI.shell.Root.Position
    Window.moveTo(p.X.Offset, p.Y.Offset, animate)
end

function Window.center()
    local vp = UI.viewport()
    Window.moveTo(math.floor(vp.X / 2), math.floor(vp.Y / 2), false)
end

-- resize while keeping the top edge fixed (the root is centre-anchored)
function Window.resize(w, h, animate)
    local shell = UI.shell
    local P = Window.PAD
    local newH = h + P * 2
    local pos = shell.Root.Position
    local dy = (newH - shell.Root.Size.Y.Offset) * 0.5 * shell.Scale.Scale
    local goal = {
        Size = UDim2.fromOffset(w + P * 2, newH),
        Position = UDim2.fromOffset(pos.X.Offset, pos.Y.Offset + dy),
    }
    setOrTween(shell.Root, goal, animate, 0.45, EASE.Quint)
end

-- ----------------------------------------------------------------------
-- 5.3 Ambient background: smoke wisps, neon curves, glow orb, reflection
-- ----------------------------------------------------------------------
local function bgLoop(obj, seconds, goal, style, reverses)
    local info = TweenInfo.new(seconds, style or EASE.Linear, DIR.InOut, -1, reverses or false, 0)
    local tw = TweenService:Create(obj, info, goal)
    Window.bg.tweens[#Window.bg.tweens + 1] = tw
    return tw
end

function Window.buildAmbient(host)
    -- soft grey smoke bands that drift slowly
    local wisps = {
        { x = 0.18, y = 0.28, w = 440, h = 150, rot = -18, dx = 70, dur = 11 },
        { x = 0.78, y = 0.80, w = 400, h = 130, rot = 14, dx = -60, dur = 14 },
        { x = 0.55, y = 0.08, w = 320, h = 100, rot = -7, dx = 45, dur = 17 },
    }
    for _, c in ipairs(wisps) do
        local f = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(c.x, 0, c.y, 0),
            Size = UDim2.fromOffset(c.w, c.h),
            Rotation = c.rot,
            BackgroundColor3 = Color3.fromRGB(196, 206, 201),
            BackgroundTransparency = 0.88,
            ZIndex = Z.Back,
            Parent = host,
        })
        Glass.pill(f)
        create("UIGradient", { Transparency = seq({ { 0, 1 }, { 0.5, 0.45 }, { 1, 1 } }), Parent = f })
        bgLoop(f, c.dur, { Position = UDim2.new(c.x, c.dx, c.y, c.dx * 0.3), Rotation = c.rot + 10 }, EASE.Sine, true)
    end

    -- neon curves: big rings whose bright arc travels around the circle
    local rings = {
        { d = 380, x = 0.9, y = 0.08, dur = 9, dir = 360 },
        { d = 280, x = 0.1, y = 0.96, dur = 12, dir = -360 },
        { d = 210, x = 0.52, y = 0.62, dur = 15, dir = 360 },
    }
    for _, c in ipairs(rings) do
        local r = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(c.x, 0, c.y, 0),
            Size = UDim2.fromOffset(c.d, c.d),
            ZIndex = Z.Back,
            Parent = host,
        })
        Glass.pill(r)
        local st = create("UIStroke", {
            Thickness = 1.4,
            Color = Accent.color,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
            Parent = r,
        })
        Accent.paint(st, "Color")
        local g = create("UIGradient", {
            Transparency = seq({ { 0, 1 }, { 0.42, 1 }, { 0.5, 0.3 }, { 0.58, 1 }, { 1, 1 } }),
            Parent = st,
        })
        bgLoop(g, c.dur, { Rotation = c.dir }, EASE.Linear, false)
    end

    -- breathing glow orb (bottom right)
    local orb = Glass.glow(host, {
        Position = UDim2.new(0.93, 0, 0.9, 0),
        Size = UDim2.fromOffset(64, 64),
        Layers = 5,
        Spread = 48,
        Strength = 0.09,
        Level = 1,
        ZIndex = Z.Back,
    })
    bgLoop(orb.Frame, 6, { Size = UDim2.fromOffset(92, 92) }, EASE.Sine, true)

    -- glass reflection band sweeping diagonally
    local sweep = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(-1.2, 0, 0.5, 0),
        Size = UDim2.new(0, 130, 1.9, 0),
        Rotation = 18,
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 0.92,
        Visible = Settings.Reflection,
        ZIndex = Z.Tint,
        Parent = host,
    })
    create("UIGradient", { Transparency = seq({ { 0, 1 }, { 0.5, 0.2 }, { 1, 1 } }), Parent = sweep })
    bgLoop(sweep, 8, { Position = UDim2.new(2.3, 0, 0.5, 0) }, EASE.Linear, false)
    Window.bg.sweep = sweep
end

-- play / pause every background loop (paused while hidden or disabled)
function Window.bgPlay(on)
    local play = on and Settings.Ambient
    for _, tw in ipairs(Window.bg.tweens) do
        if play then
            tw:Play()
        else
            tw:Pause()
        end
    end
end

function Window.setAmbient(v)
    Settings.Ambient = v
    if UI.shell then
        UI.shell.Ambient.Visible = v
    end
    Window.bgPlay(UI.open)
end

function Window.setReflection(v)
    Settings.Reflection = v
    if Window.bg.sweep then
        Window.bg.sweep.Visible = v
    end
end

-- ----------------------------------------------------------------------
-- 5.4 Header: logo, greeting, status chip, bell / minimize / expand / close
-- ----------------------------------------------------------------------
function Window.headerButton(header, iconName, offsetX, onClick)
    local holder = create("Frame", {
        Name = "Btn_" .. iconName,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, offsetX, 0.5, 0),
        Size = UDim2.fromOffset(36, 36),
        ZIndex = Z.Content,
        Parent = header,
    })
    local panel = Glass.panel(holder, {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(1, 0, 1, 0),
        Radius = 18,
        Alpha = 0.1,
        Spec = false,
    })
    local sc = create("UIScale", { Parent = panel })
    local overlay = Glass.overlay(panel, 18)
    local btn = { Holder = holder, Panel = panel, name = iconName }
    btn.Icon = Icons.new(iconName, panel, { Size = 16, ZIndex = Z.Content })
    local hit = create("TextButton", { Size = UDim2.new(1, 0, 1, 0), ZIndex = Z.Over, Parent = holder })
    Interact.bind(hit, {
        Overlay = overlay,
        Scale = sc,
        PressScale = 0.86,
        Radius = 18,
        RippleHost = panel,
        OnClick = onClick,
    })
    function btn.SetIcon(name)
        if btn.name == name then
            return
        end
        btn.name = name
        btn.Icon.Frame:Destroy()
        btn.Icon = Icons.new(name, panel, { Size = 16, ZIndex = Z.Content })
    end
    return btn
end

function Window.startDrag(input)
    local shell = UI.shell
    local startPointer = input.Position
    local startPos = shell.Root.Position
    Interact.track(input, function(inp)
        local d = inp.Position - startPointer
        Window.moveTo(startPos.X.Offset + d.X, startPos.Y.Offset + d.Y, false)
    end)
end

function Window.buildHeader(body, shell)
    local header = create("Frame", {
        Name = "Header",
        Size = UDim2.new(1, 0, 0, WIN.HEADER),
        Active = true,
        ZIndex = Z.Content,
        Parent = body,
    })
    shell.Header = header

    local badge = Glass.panel(header, {
        Name = "LogoBadge",
        Position = UDim2.fromOffset(14, 9),
        Size = UDim2.fromOffset(40, 40),
        Radius = 20,
        Alpha = 0.05,
        Spec = false,
    })
    Icons.new("logo", badge, { Size = 28, Accent = true, ZIndex = Z.Content + 1 })
    Glass.glow(badge, { Layers = 3, Spread = 10, Strength = 0.12, Level = 1, ZIndex = Z.Back })

    shell.Hello = Widgets.label(header, {
        Position = UDim2.fromOffset(64, 10),
        Size = UDim2.fromOffset(150, 14),
        Text = "Hello, " .. LocalPlayer.DisplayName,
        TextSize = 11,
        TextColor3 = Theme.SubText,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    shell.Title = Widgets.label(header, {
        Position = UDim2.fromOffset(64, 25),
        Size = UDim2.fromOffset(150, 22),
        Text = CONFIG.Title,
        Font = FONT.Bold,
        TextSize = 17,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })

    local chip = Glass.panel(header, {
        Name = "StatusChip",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -192, 0.5, 0),
        Size = UDim2.fromOffset(92, 28),
        Radius = 14,
        Alpha = 0.12,
        Spec = false,
    })
    shell.StatusDot = Widgets.StatusDot({
        Parent = chip,
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 6, 0.5, 0),
        Size = 8,
        Kind = "ok",
    })
    shell.StatusText = Widgets.label(chip, {
        Position = UDim2.new(0, 28, 0, 0),
        Size = UDim2.new(1, -34, 1, 0),
        Text = "-- FPS",
        Font = FONT.Medium,
        TextSize = 11,
    })

    shell.BtnClose = Window.headerButton(header, "close", -14, function()
        Window.close()
    end)
    shell.BtnExp = Window.headerButton(header, "expand", -58, function()
        Window.setExpanded(not UI.expanded)
    end)
    shell.BtnMin = Window.headerButton(header, "minus", -102, function()
        Window.setMinimized(not UI.minimized)
    end)
    shell.BtnBell = Window.headerButton(header, "bell", -146, function()
        if Notifier.panelObj then
            Notifier.panelObj.Toggle()
        end
    end)

    -- unread dot on the bell
    local dot = create("Frame", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -1, 0, 1),
        Size = UDim2.fromOffset(11, 11),
        BackgroundColor3 = Accent.color,
        BackgroundTransparency = 0,
        Visible = false,
        ZIndex = Z.Over + 1,
        Parent = shell.BtnBell.Holder,
    })
    Glass.pill(dot)
    Accent.paint(dot, "BackgroundColor3")
    create("UIStroke", {
        Thickness = 2,
        Color = Theme.Black,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = dot,
    })
    shell.BellDot = dot
    Notifier.onChange(function(unread)
        dot.Visible = unread > 0
    end)

    -- the header is the drag handle
    header.InputBegan:Connect(function(input)
        if isPress(input) then
            Window.startDrag(input)
        end
    end)
end

function Window.setTitle(text)
    if UI.shell and UI.shell.Title then
        UI.shell.Title.Text = text
    end
end

function Window.setStatus(text, kind)
    local shell = UI.shell
    if shell and shell.StatusText then
        shell.StatusText.Text = text
        shell.StatusDot.Set(kind or "ok", true)
    end
end

-- ----------------------------------------------------------------------
-- 5.5 Sidebar tabs + pages
-- ----------------------------------------------------------------------
function Window.buildSidebar(content, shell)
    local side = create("CanvasGroup", {
        Name = "Sidebar",
        Position = UDim2.fromOffset(12, 0),
        Size = UDim2.new(0, 118, 1, -12),
        ZIndex = Z.Content,
        Parent = content,
    })
    local card = Glass.panel(side, { Size = UDim2.new(1, 0, 1, 0), Radius = 22, Alpha = 0.14 })
    shell.Sidebar, shell.SideCard = side, card

    local ind = create("Frame", {
        Name = "Indicator",
        Position = UDim2.fromOffset(6, 8),
        Size = UDim2.new(1, -12, 0, Window.ROW_H),
        ZIndex = Z.Tint,
        Parent = card,
    })
    Glass.pill(ind)
    Glass.tint(ind, 20, 0.7)
    local st = Glass.edge(ind, { Color = Accent.color, Thickness = 1, Sequence = seq({ { 0, 0.15 }, { 0.5, 0.5 }, { 1, 0.15 } }) })
    Accent.paint(st, "Color")
    Glass.glow(ind, { Layers = 3, Spread = 9, Strength = 0.16, Level = 1, ZIndex = Z.Back })
    shell.Indicator = ind
end

function Window.buildPageHost(content, shell)
    shell.PageHost = create("Frame", {
        Name = "Pages",
        Position = UDim2.fromOffset(142, 0),
        Size = UDim2.new(1, -154, 1, -12),
        ZIndex = Z.Content,
        Parent = content,
    })
end

-- Creates the sidebar row and an empty scrolling page. Returns the page.
-- page: { Name, Frame, Scroll, nextOrder() } - PART 6 fills it with widgets.
function Window.addTab(name, iconName)
    local shell = UI.shell
    local index = #Window.tabs + 1
    local y = 8 + (index - 1) * (Window.ROW_H + Window.GAP)

    local row = create("TextButton", {
        Name = "Tab_" .. name,
        Position = UDim2.fromOffset(6, y),
        Size = UDim2.new(1, -12, 0, Window.ROW_H),
        ZIndex = Z.Content,
        Parent = shell.SideCard,
    })
    local ring = Glass.panel(row, {
        Position = UDim2.fromOffset(4, 4),
        Size = UDim2.fromOffset(32, 32),
        Radius = 16,
        Alpha = 0.18,
        Spec = false,
    })
    local icon = Icons.new(iconName, ring, { Size = 16, ZIndex = Z.Content + 1 })
    local label = Widgets.label(row, {
        Position = UDim2.fromOffset(46, 0),
        Size = UDim2.new(1, -50, 1, 0),
        Text = name,
        Font = FONT.Medium,
        TextSize = 13,
        TextColor3 = Theme.SubText,
    })
    local ov = Glass.overlay(row, 20)
    Interact.bind(row, {
        Overlay = ov,
        Radius = 20,
        OnClick = function()
            Window.selectTab(name)
        end,
    })

    local frame = create("CanvasGroup", {
        Name = "Page_" .. name,
        Size = UDim2.new(1, 0, 1, 0),
        GroupTransparency = 1,
        Visible = false,
        Parent = shell.PageHost,
    })
    local scroll = create("ScrollingFrame", {
        Name = "Scroll",
        Size = UDim2.new(1, 0, 1, 0),
        ScrollBarThickness = 3,
        Parent = frame,
    })
    Accent.paint(scroll, "ScrollBarImageColor3")
    create("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 10),
        Parent = scroll,
    })
    create("UIPadding", {
        PaddingTop = UDim.new(0, 2),
        PaddingBottom = UDim.new(0, 16),
        PaddingLeft = UDim.new(0, 2),
        PaddingRight = UDim.new(0, 8),
        Parent = scroll,
    })

    local page = {
        Name = name,
        Frame = frame,
        Scroll = scroll,
        IconObj = icon,
        Label = label,
        Y = y,
        order = 0,
    }
    function page.nextOrder()
        page.order = page.order + 1
        return page.order
    end
    Window.tabs[index] = page
    Window.tabByName[name] = page
    return page
end

function Window.selectTab(name, instant)
    local page = Window.tabByName[name]
    local shell = UI.shell
    if not page or not shell then
        return
    end
    local old = Window.tabByName[UI.tab]
    UI.tab = name
    Window.tabToken = Window.tabToken + 1
    if Notifier.panelObj then
        Notifier.panelObj.Close()
    end

    setOrTween(shell.Indicator, { Position = UDim2.fromOffset(6, page.Y) }, not instant, 0.5, EASE.Back)
    for _, p in ipairs(Window.tabs) do
        local active = p == page
        p.IconObj.SetColor(active and Accent.color or WHITE, not instant)
        setOrTween(p.Label, { TextColor3 = active and Theme.Text or Theme.SubText }, not instant, 0.25)
    end

    if old and old ~= page then
        local frame = old.Frame
        if instant then
            frame.Visible = false
        else
            tween(frame, 0.18, { GroupTransparency = 1, Position = UDim2.fromOffset(-18, 0) }, EASE.Quad, DIR.In)
            task.delay(0.2 / Anim.speed, function()
                if UI.tab ~= old.Name then
                    frame.Visible = false
                end
            end)
        end
    end

    page.Scroll.CanvasPosition = Vector2.new(0, 0)
    page.Frame.Visible = true
    if instant then
        page.Frame.Position = UDim2.fromOffset(0, 0)
        page.Frame.GroupTransparency = UI.minimized and 1 or 0
    else
        page.Frame.Position = UDim2.fromOffset(26, 0)
        page.Frame.GroupTransparency = 1
        tween(page.Frame, 0.45, { Position = UDim2.fromOffset(0, 0) }, EASE.Quint)
        tween(page.Frame, 0.32, { GroupTransparency = 0 }, EASE.Quad)
    end
end

-- ----------------------------------------------------------------------
-- 5.6 Build the whole shell
-- ----------------------------------------------------------------------
function Window.build()
    local P = Window.PAD
    local parent = Window.guiParent()
    local stale = parent:FindFirstChild(CONFIG.GuiName)
    if stale then
        stale:Destroy()
    end
    local gui = create("ScreenGui", {
        Name = CONFIG.GuiName,
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 9999,
        Parent = parent,
    })
    local shell = { Gui = gui }
    UI.shell = shell
    local vp = UI.viewport()

    local root = create("CanvasGroup", {
        Name = "Root",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(math.floor(vp.X / 2), math.floor(vp.Y / 2)),
        Size = UDim2.fromOffset(WIN.W + P * 2, WIN.H + P * 2),
        GroupTransparency = 1,
        Visible = false,
        Parent = gui,
    })
    shell.Root = root
    shell.Scale = create("UIScale", { Scale = 0.9, Parent = root })

    Glass.shadow(root, {
        Position = UDim2.fromOffset(P, P),
        Size = UDim2.new(1, -P * 2, 1, -P * 2),
        Radius = WIN.RADIUS,
        Spread = P - 4,
        Strength = 0.8,
        Layers = 4,
        ZIndex = Z.Back,
    })
    local body = Glass.panel(root, {
        Name = "Body",
        Position = UDim2.fromOffset(P, P),
        Size = UDim2.new(1, -P * 2, 1, -P * 2),
        Radius = WIN.RADIUS,
        Alpha = -0.02,
        Sheen = Glass.BODY,
        SheenRotation = 40,
        ZIndex = Z.Tint,
    })
    shell.Body = body

    -- ambient layer (clipped to the rounded body by a CanvasGroup)
    local ambient = create("CanvasGroup", {
        Name = "Ambient",
        Size = UDim2.new(1, 0, 1, 0),
        Visible = Settings.Ambient,
        ZIndex = Z.Back,
        Parent = body,
    })
    Glass.corner(ambient, WIN.RADIUS)
    shell.Ambient = ambient
    Window.buildAmbient(ambient)

    Window.buildHeader(body, shell)

    local content = create("Frame", {
        Name = "Content",
        Position = UDim2.fromOffset(0, WIN.HEADER),
        Size = UDim2.new(1, 0, 1, -WIN.HEADER),
        ClipsDescendants = true,
        ZIndex = Z.Content,
        Parent = body,
    })
    shell.Content = content
    Window.buildSidebar(content, shell)
    Window.buildPageHost(content, shell)

    -- travelling neon highlight on the window border
    local neon = create("Frame", { Name = "NeonEdge", Size = UDim2.new(1, 0, 1, 0), ZIndex = Z.Over, Parent = body })
    Glass.corner(neon, WIN.RADIUS)
    local ns = create("UIStroke", {
        Thickness = 1.5,
        Color = Accent.color,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = neon,
    })
    Accent.paint(ns, "Color")
    local ng = create("UIGradient", {
        Transparency = seq({ { 0, 1 }, { 0.38, 1 }, { 0.5, 0.05 }, { 0.62, 1 }, { 1, 1 } }),
        Parent = ns,
    })
    bgLoop(ng, 8, { Rotation = 360 }, EASE.Linear, false)

    -- active tab icon follows accent changes
    Accent.bind(function(c)
        local p = Window.tabByName[UI.tab]
        if p then
            p.IconObj.SetColor(c, false)
        end
    end)

    Notifier.init(gui)
    FloatIcon.build(gui)
    FloatIcon.onTap = function()
        Window.open()
    end
    Notifier.panelObj = Notifier.buildPanel(body)
    shell.Loader = Loader.build(body, WIN.RADIUS)

    Window.applyScale(false)
    return shell
end

-- ----------------------------------------------------------------------
-- 5.7 Open / close / minimize / expand
-- ----------------------------------------------------------------------
function Window.open(instant)
    local shell = UI.shell
    if not shell or UI.open then
        return
    end
    UI.open = true
    UI.token = UI.token + 1
    UI.animating = true
    local token = UI.token
    Window.applyScale(false)
    FloatIcon.hide()
    shell.Root.Visible = true
    local rest = UI.rest or 1
    if instant then
        shell.Scale.Scale = rest
        shell.Root.GroupTransparency = 0
        UI.animating = false
    else
        shell.Scale.Scale = rest * 0.86
        shell.Root.GroupTransparency = 1
        tween(shell.Scale, 0.55, { Scale = rest }, EASE.Back, DIR.Out)
        tween(shell.Root, 0.4, { GroupTransparency = 0 }, EASE.Quad)
        task.delay(0.6 / Anim.speed, function()
            if token == UI.token then
                UI.animating = false
            end
        end)
    end
    Blur.show()
    Ambient.start()
    Window.bgPlay(true)
end

function Window.close()
    local shell = UI.shell
    if not shell or not UI.open then
        return
    end
    UI.open = false
    UI.token = UI.token + 1
    UI.animating = true
    local token = UI.token
    if Notifier.panelObj then
        Notifier.panelObj.Close()
    end
    tween(shell.Scale, 0.3, { Scale = shell.Scale.Scale * 0.9 }, EASE.Quad, DIR.In)
    tween(shell.Root, 0.28, { GroupTransparency = 1 }, EASE.Quad, DIR.In)
    Blur.hide()
    task.delay(0.32 / Anim.speed, function()
        if token ~= UI.token then
            return
        end
        shell.Root.Visible = false
        UI.animating = false
        Ambient.stop()
        Window.bgPlay(false)
        FloatIcon.show()
    end)
end

function Window.toggle()
    if UI.open then
        Window.close()
    else
        Window.open()
    end
end

function Window.setMinimized(v)
    local shell = UI.shell
    if not shell or UI.minimized == v then
        return
    end
    UI.minimized = v
    UI.token = UI.token + 1
    local token = UI.token
    local w, h = Window.logicalSize()
    shell.BtnMin.SetIcon(v and "plus" or "minus")
    if Notifier.panelObj then
        Notifier.panelObj.Close()
    end
    local cur = Window.tabByName[UI.tab]
    if v then
        tween(shell.Sidebar, 0.16, { GroupTransparency = 1 }, EASE.Quad)
        if cur then
            tween(cur.Frame, 0.16, { GroupTransparency = 1 }, EASE.Quad)
        end
        task.delay(0.17 / Anim.speed, function()
            if token ~= UI.token or not UI.minimized then
                return
            end
            shell.Content.Visible = false
            Window.resize(w, Window.MIN_H, true)
        end)
    else
        shell.Content.Visible = true
        Window.resize(w, h, true)
        task.delay(0.3 / Anim.speed, function()
            if token ~= UI.token or UI.minimized then
                return
            end
            tween(shell.Sidebar, 0.3, { GroupTransparency = 0 }, EASE.Quad)
            if cur then
                tween(cur.Frame, 0.3, { GroupTransparency = 0 }, EASE.Quad)
            end
        end)
    end
end

function Window.setExpanded(v)
    local shell = UI.shell
    if not shell or UI.expanded == v then
        return
    end
    UI.expanded = v
    shell.BtnExp.SetIcon(v and "restore" or "expand")
    if UI.minimized then
        Window.setMinimized(false)
    else
        local w, h = Window.logicalSize()
        Window.resize(w, h, true)
    end
    Window.applyScale(true)
    -- re-clamp only after the resize tween finished: a second tween on Position
    -- would cancel the running one (and its Size goal) in TweenService
    task.delay(0.55 / Anim.speed, function()
        if UI.shell and not UI.unloading then
            Window.clamp(true)
        end
    end)
end

-- ----------------------------------------------------------------------
-- 5.8 Global bindings + teardown
-- ----------------------------------------------------------------------
function Window.onViewport()
    if UI.shell then
        Window.applyScale(true)
        Window.clamp(true)
    end
end

function Window.bind()
    local shell = UI.shell
    Janitor.connect(shell.Gui:GetPropertyChangedSignal("AbsoluteSize"), Window.onViewport)
    Janitor.connect(UserInputService.InputBegan, function(input, processed)
        if not processed and input.KeyCode == CONFIG.ToggleKey then
            Window.toggle()
        end
    end)
    Notifier.onChange(function(unread)
        FloatIcon.setBadge(unread)
    end)
end

function Window.destroy()
    for _, tw in ipairs(Window.bg.tweens) do
        pcall(function()
            tw:Cancel()
        end)
    end
    Window.bg.tweens = {}
    for _, tw in ipairs(FloatIcon.tweens) do
        pcall(function()
            tw:Cancel()
        end)
    end
    FloatIcon.tweens = {}
    Blur.destroy()
    if UI.shell and UI.shell.Gui then
        UI.shell.Gui:Destroy()
    end
    UI.shell = nil
    UI.open = false
end

-- ======================================================================
-- PART 6/7 : FEATURES + PAGE CONTENT
--   Real, client-side features (FPS / ping / memory sampler, FPS boost,
--   Anti-AFK, stats HUD, camera FOV, brightness, time of day, shadows,
--   graphics quality, rejoin, copy server info) and the five tabs:
--   Home, Visual, Utility, Settings, Info.
--   CONNECTS AFTER : PART 5 (Window.addTab / setTitle / applyScale /
--                    setAmbient / setReflection, Blur) and PART 3 (Widgets)
--   PROVIDES TO    : PART 7 (Features.startStats / cleanup, Content.buildAll)
--   NEW NAMES      : Content   (Features was declared in PART 1)
--   NOTE           : UI.unload is assigned in PART 7 (Settings page calls it)
-- ======================================================================

-- ----------------------------------------------------------------------
-- 6.1 Features: state + stats sampler
-- ----------------------------------------------------------------------
Features.stats = { fps = 60, ping = 0, mem = 0 }
Features.listeners = {}
Features.orig = {} -- original values, so every change can be undone
Features.state = { fov = 70, hud = false }
Features.DEG = "\194\176" -- UTF-8 degree sign (kept as an escape: source stays ASCII)

function Features.onStats(fn)
    Features.listeners[#Features.listeners + 1] = fn
end

function Features.fpsKind(fps)
    if fps >= 50 then
        return "ok"
    elseif fps >= 30 then
        return "warn"
    end
    return "bad"
end

function Features.pingKind(ms)
    if ms <= 120 then
        return "ok"
    elseif ms <= 250 then
        return "warn"
    end
    return "bad"
end

function Features.startStats()
    local frames, acc = 0, 0
    Janitor.connect(RunService.Heartbeat, function(dt)
        frames = frames + 1
        acc = acc + dt
        if acc < 0.5 then
            return
        end
        local s = Features.stats
        s.fps = math.floor(frames / acc + 0.5)
        frames, acc = 0, 0
        local okPing, ping = pcall(function()
            return LocalPlayer:GetNetworkPing() * 1000
        end)
        s.ping = okPing and math.floor(ping + 0.5) or 0
        local okMem, mem = pcall(function()
            return StatsService:GetTotalMemoryUsageMb()
        end)
        s.mem = okMem and math.floor(mem + 0.5) or 0
        for _, fn in ipairs(Features.listeners) do
            safeCall(fn, s)
        end
    end)
end

-- ----------------------------------------------------------------------
-- 6.2 Features: performance + utility
-- ----------------------------------------------------------------------
function Features.fpsBoost(on)
    local o = Features.orig
    if on then
        if o.boost then
            return
        end
        local rec = { shadows = Lighting.GlobalShadows, post = {} }
        local okQ, q = pcall(function()
            return settings().Rendering.QualityLevel
        end)
        if okQ then
            rec.quality = q
        end
        o.boost = rec
        if o.shadows == nil then
            o.shadows = Lighting.GlobalShadows -- true original, restored by resetVisuals()
        end
        Lighting.GlobalShadows = false
        pcall(function()
            settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
        end)
        for _, ch in ipairs(Lighting:GetChildren()) do
            if ch:IsA("PostEffect") and ch.Name ~= CONFIG.BlurName then
                rec.post[#rec.post + 1] = { inst = ch, enabled = ch.Enabled }
                ch.Enabled = false
            end
        end
    else
        local rec = o.boost
        if not rec then
            return
        end
        o.boost = nil
        Lighting.GlobalShadows = rec.shadows
        if rec.quality ~= nil then
            pcall(function()
                settings().Rendering.QualityLevel = rec.quality
            end)
        end
        for _, p in ipairs(rec.post) do
            if p.inst.Parent then
                p.inst.Enabled = p.enabled
            end
        end
    end
end

function Features.antiAfk(on)
    if on then
        if Features.afkConn then
            return true
        end
        local ok, vu = pcall(function()
            return game:GetService("VirtualUser")
        end)
        if not ok or not vu then
            return false
        end
        Features.afkConn = LocalPlayer.Idled:Connect(function()
            pcall(function()
                vu:CaptureController()
                vu:ClickButton2(Vector2.new(0, 0))
            end)
        end)
        return true
    end
    if Features.afkConn then
        Features.afkConn:Disconnect()
        Features.afkConn = nil
    end
    return true
end

function Features.setHud(on)
    Features.state.hud = on
    if on and not Features.hud then
        local gui = UI.shell.Gui
        local f = Glass.panel(gui, {
            Name = "StatsHud",
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.new(0.5, 0, 0, 10),
            Size = UDim2.fromOffset(196, 28),
            Radius = 14,
            Alpha = 0.04,
            Static = true,
            Spec = false,
            ZIndex = Z.Pop,
        })
        local lbl = Widgets.label(f, {
            Size = UDim2.new(1, 0, 1, 0),
            Text = "FPS --   PING --",
            Font = FONT.Medium,
            TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Center,
        })
        Features.hud = { Frame = f, Label = lbl }
    end
    if Features.hud then
        Features.hud.Frame.Visible = on
    end
end

Features.onStats(function(s)
    if Features.state.hud and Features.hud then
        Features.hud.Label.Text = string.format("FPS %d   PING %dms   MEM %dMB", s.fps, s.ping, s.mem)
    end
end)

function Features.setFov(on, value)
    local st = Features.state
    if value then
        st.fov = value
    end
    local cam = Workspace.CurrentCamera
    if on then
        if cam and Features.orig.fov == nil then
            Features.orig.fov = cam.FieldOfView
        end
        if not Features.fovConn then
            Features.fovConn = RunService.RenderStepped:Connect(function()
                local c = Workspace.CurrentCamera
                if c then
                    c.FieldOfView = st.fov
                end
            end)
        end
    else
        if Features.fovConn then
            Features.fovConn:Disconnect()
            Features.fovConn = nil
        end
        if cam and Features.orig.fov ~= nil then
            cam.FieldOfView = Features.orig.fov
        end
        Features.orig.fov = nil
    end
end

function Features.setBrightness(v)
    if Features.orig.brightness == nil then
        Features.orig.brightness = Lighting.Brightness
    end
    Lighting.Brightness = v
end

function Features.setClock(v)
    if Features.orig.clock == nil then
        Features.orig.clock = Lighting.ClockTime
    end
    Lighting.ClockTime = v
end

function Features.setShadows(on)
    if Features.orig.shadows == nil then
        Features.orig.shadows = Lighting.GlobalShadows
    end
    Lighting.GlobalShadows = on
end

function Features.resetVisuals()
    local o = Features.orig
    if o.brightness ~= nil then
        Lighting.Brightness = o.brightness
        o.brightness = nil
    end
    if o.clock ~= nil then
        Lighting.ClockTime = o.clock
        o.clock = nil
    end
    if o.shadows ~= nil then
        Lighting.GlobalShadows = o.shadows
        o.shadows = nil
    end
end

Features.QUALITY = {
    Automatic = "Automatic",
    ["Low (1)"] = "Level01",
    ["Medium (5)"] = "Level05",
    ["High (10)"] = "Level10",
    ["Ultra (15)"] = "Level15",
}
Features.QUALITY_ORDER = { "Automatic", "Low (1)", "Medium (5)", "High (10)", "Ultra (15)" }

function Features.setQuality(label)
    local key = Features.QUALITY[label]
    if not key then
        return false
    end
    local ok = pcall(function()
        settings().Rendering.QualityLevel = Enum.QualityLevel[key]
    end)
    return ok
end

function Features.rejoin()
    return pcall(function()
        if #Players:GetPlayers() <= 1 then
            TeleportService:Teleport(game.PlaceId, LocalPlayer)
        else
            TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
        end
    end)
end

function Features.serverInfo()
    return string.format(
        "PlaceId: %s | JobId: %s | Players: %d/%d",
        tostring(game.PlaceId),
        tostring(game.JobId),
        #Players:GetPlayers(),
        Players.MaxPlayers
    )
end

function Features.clipboard(text)
    local fn = setclipboard or toclipboard
    if type(fn) ~= "function" then
        return false
    end
    return (pcall(fn, text))
end

-- put every changed game setting back (used by Unload)
function Features.cleanup()
    Features.fpsBoost(false)
    Features.antiAfk(false)
    Features.setFov(false)
    Features.resetVisuals()
end

-- ----------------------------------------------------------------------
-- 6.3 Content: shared helpers
-- ----------------------------------------------------------------------
local Content = { refs = {}, t0 = os.clock() }

function Content.toast(title, text, kind)
    Notifier.push({ Title = title, Text = text, Kind = kind or "info" })
end

function Content.save()
    Persist.save()
end

function Content.onOff(title, on, detail)
    Content.toast(title, (on and "Enabled" or "Disabled") .. (detail and (" - " .. detail) or ""), on and "success" or "info")
end

function Content.formatUptime(seconds)
    local s = math.floor(seconds)
    return string.format("%02d:%02d:%02d", math.floor(s / 3600), math.floor((s % 3600) / 60), s % 60)
end

-- ----------------------------------------------------------------------
-- 6.4 Home: profile, live stats, quick controls, camera FOV strip
-- ----------------------------------------------------------------------
function Content.home(page)
    local P = page.Scroll
    local card = Glass.panel(P, {
        Name = "Profile",
        Size = UDim2.new(1, 0, 0, 76),
        LayoutOrder = page.nextOrder(),
        Radius = 22,
    })
    local avatar = Glass.panel(card, {
        Position = UDim2.fromOffset(14, 14),
        Size = UDim2.fromOffset(48, 48),
        Radius = 24,
        Alpha = 0.04,
        Spec = false,
    })
    local letter = Widgets.label(avatar, {
        Size = UDim2.new(1, 0, 1, 0),
        Text = string.upper(string.sub(LocalPlayer.DisplayName, 1, 1)),
        Font = FONT.Bold,
        TextSize = 20,
        TextXAlignment = Enum.TextXAlignment.Center,
    })
    local photo = create("ImageLabel", { Size = UDim2.new(1, 0, 1, 0), ZIndex = Z.Content + 1, Parent = avatar })
    Glass.pill(photo)
    task.spawn(function()
        local ok, url = pcall(function()
            return Players:GetUserThumbnailAsync(
                LocalPlayer.UserId,
                Enum.ThumbnailType.HeadShot,
                Enum.ThumbnailSize.Size100x100
            )
        end)
        if ok and url and photo.Parent then
            photo.Image = url
            letter.Visible = false
        end
    end)
    Widgets.label(card, {
        Position = UDim2.fromOffset(74, 16),
        Size = UDim2.new(1, -190, 0, 14),
        Text = "Hello,",
        TextSize = 11,
        TextColor3 = Theme.SubText,
    })
    Widgets.label(card, {
        Position = UDim2.fromOffset(74, 31),
        Size = UDim2.new(1, -190, 0, 24),
        Text = LocalPlayer.DisplayName,
        Font = FONT.Bold,
        TextSize = 18,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    Widgets.label(card, {
        Position = UDim2.fromOffset(74, 54),
        Size = UDim2.new(1, -190, 0, 14),
        Text = "@" .. LocalPlayer.Name,
        TextSize = 10,
        TextColor3 = Theme.DimText,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    local online = Widgets.StatusDot({
        Parent = card,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -92, 0, 14),
        Size = 8,
        Kind = "ok",
    })
    Widgets.label(card, {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -16, 0, 14),
        Size = UDim2.fromOffset(72, 22),
        Text = "Connected",
        Font = FONT.Medium,
        TextSize = 11,
        TextColor3 = Theme.SubText,
    })
    Content.refs.online = online

    Widgets.SectionTitle({ Parent = P, Text = "Live status", LayoutOrder = page.nextOrder() })
    local stats = Widgets.Row(P, 72, page.nextOrder())
    local fpsTile = Widgets.StatTile({ Parent = stats, Title = "FPS", Unit = "fps", LayoutOrder = 1 })
    local pingTile = Widgets.StatTile({ Parent = stats, Title = "Ping", Unit = "ms", LayoutOrder = 2 })
    local memTile = Widgets.StatTile({ Parent = stats, Title = "Memory", Unit = "MB", LayoutOrder = 3 })
    Features.onStats(function(s)
        fpsTile.Set(tostring(s.fps), Features.fpsKind(s.fps))
        pingTile.Set(tostring(s.ping), Features.pingKind(s.ping))
        memTile.Set(tostring(s.mem), "info")
    end)

    Widgets.SectionTitle({ Parent = P, Text = "Quick controls", LayoutOrder = page.nextOrder() })
    local quick = Widgets.Row(P, 70, page.nextOrder())
    Content.refs.boost = Widgets.ToggleCard({
        Parent = quick,
        Title = "FPS Boost",
        OnText = "Boosted",
        OffText = "Standard",
        Icon = "spark",
        Size = UDim2.new(0.5, -5, 1, 0),
        LayoutOrder = 1,
        Callback = function(v)
            Features.fpsBoost(v)
            Content.onOff("FPS Boost", v, v and "shadows and effects reduced" or "settings restored")
        end,
    })
    Content.refs.afk = Widgets.ToggleCard({
        Parent = quick,
        Title = "Anti-AFK",
        OnText = "Protected",
        OffText = "Disabled",
        Icon = "lock",
        Size = UDim2.new(0.5, -5, 1, 0),
        LayoutOrder = 2,
        Callback = function(v)
            local ok = Features.antiAfk(v)
            if v and not ok then
                Content.refs.afk.Set(false, true)
                Content.toast("Anti-AFK", "VirtualUser is not available here", "error")
                return
            end
            Content.onOff("Anti-AFK", v)
        end,
    })

    Content.refs.fov = Widgets.Strip({
        Parent = P,
        Title = "Camera FOV",
        Subtitle = "Custom field of view",
        Items = { 50, 60, 70, 80, 90, 100, 110, 120 },
        Default = Features.state.fov,
        Format = function(v)
            return tostring(v) .. Features.DEG
        end,
        Toggle = true,
        ToggleDefault = false,
        Height = 122,
        LayoutOrder = page.nextOrder(),
        OnToggle = function(on)
            Features.setFov(on)
            Content.onOff("Camera FOV", on, on and (tostring(Features.state.fov) .. Features.DEG) or nil)
        end,
        Callback = function(v)
            Features.state.fov = v
        end,
    })
end

-- ----------------------------------------------------------------------
-- 6.5 Visual: lighting + graphics
-- ----------------------------------------------------------------------
function Content.visual(page)
    local P = page.Scroll
    Widgets.SectionTitle({ Parent = P, Text = "Lighting", LayoutOrder = page.nextOrder() })
    Content.refs.brightness = Widgets.Slider({
        Parent = P,
        Title = "Brightness",
        Min = 0,
        Max = 5,
        Step = 0.1,
        Decimals = 1,
        Default = clamp(Lighting.Brightness, 0, 5),
        LayoutOrder = page.nextOrder(),
        Callback = function(v)
            Features.setBrightness(v)
        end,
    })
    Content.refs.clock = Widgets.Slider({
        Parent = P,
        Title = "Time of Day",
        Min = 0,
        Max = 24,
        Step = 0.5,
        Decimals = 1,
        Suffix = "h",
        Default = clamp(Lighting.ClockTime, 0, 24),
        LayoutOrder = page.nextOrder(),
        Callback = function(v)
            Features.setClock(v)
        end,
    })
    Content.refs.shadows = Widgets.ToggleCard({
        Parent = P,
        Title = "Shadows",
        OnText = "Dynamic shadows on",
        OffText = "Shadows off",
        Icon = "eye",
        Default = Lighting.GlobalShadows,
        LayoutOrder = page.nextOrder(),
        Callback = function(v)
            Features.setShadows(v)
        end,
    })

    Widgets.SectionTitle({ Parent = P, Text = "Graphics", LayoutOrder = page.nextOrder() })
    Content.refs.quality = Widgets.Dropdown({
        Parent = P,
        Title = "Graphics Quality",
        Options = Features.QUALITY_ORDER,
        Default = "Automatic",
        LayoutOrder = page.nextOrder(),
        Callback = function(name)
            if Features.setQuality(name) then
                Content.toast("Graphics", "Quality set to " .. name, "success")
            else
                Content.toast("Graphics", "Quality level could not be changed", "error")
            end
        end,
    })
    Widgets.Button({
        Parent = P,
        Text = "Reset visuals",
        Icon = "restore",
        Style = "ghost",
        LayoutOrder = page.nextOrder(),
        Callback = function()
            Features.resetVisuals()
            Content.refs.brightness.Set(clamp(Lighting.Brightness, 0, 5), true)
            Content.refs.clock.Set(clamp(Lighting.ClockTime, 0, 24), true)
            Content.refs.shadows.Set(Lighting.GlobalShadows, true)
            Content.toast("Visuals", "Lighting restored to the game defaults", "success")
        end,
    })
end

-- ----------------------------------------------------------------------
-- 6.6 Utility: server tools, HUD, title input, notification test
-- ----------------------------------------------------------------------
function Content.utility(page)
    local P = page.Scroll
    Widgets.SectionTitle({ Parent = P, Text = "Server", LayoutOrder = page.nextOrder() })
    local players = Widgets.InfoRow({
        Parent = P,
        Title = "Players",
        Value = "--",
        Kind = "ok",
        LayoutOrder = page.nextOrder(),
    })
    Features.onStats(function()
        players.Set(string.format("%d / %d", #Players:GetPlayers(), Players.MaxPlayers), "ok")
    end)
    Widgets.Button({
        Parent = P,
        Text = "Rejoin server",
        Icon = "restore",
        Style = "primary",
        LayoutOrder = page.nextOrder(),
        Callback = function()
            Content.toast("Rejoin", "Teleporting back to this server...", "info")
            local ok = Features.rejoin()
            if not ok then
                Content.toast("Rejoin", "Teleport request failed", "error")
            end
        end,
    })
    Widgets.Button({
        Parent = P,
        Text = "Copy server info",
        Icon = "doc",
        Style = "ghost",
        LayoutOrder = page.nextOrder(),
        Callback = function()
            if Features.clipboard(Features.serverInfo()) then
                Content.toast("Clipboard", "Server info copied", "success")
            else
                Content.toast("Clipboard", "This executor has no clipboard function", "warn")
            end
        end,
    })

    Widgets.SectionTitle({ Parent = P, Text = "Interface", LayoutOrder = page.nextOrder() })
    Content.refs.hud = Widgets.ToggleCard({
        Parent = P,
        Title = "Stats HUD",
        OnText = "Showing FPS / ping / memory",
        OffText = "Hidden",
        Icon = "spark",
        LayoutOrder = page.nextOrder(),
        Callback = function(v)
            Features.setHud(v)
            Content.onOff("Stats HUD", v)
        end,
    })
    Content.refs.title = Widgets.Input({
        Parent = P,
        Title = "Window title",
        Placeholder = CONFIG.Title,
        Default = CONFIG.Title,
        MaxLength = 18,
        LayoutOrder = page.nextOrder(),
        Callback = function(text)
            local t = string.gsub(text or "", "^%s+", "")
            t = string.gsub(t, "%s+$", "")
            if t == "" then
                t = CONFIG.Title
                Content.refs.title.Set(t)
            end
            Window.setTitle(t)
        end,
    })
    local kinds = { "info", "success", "warn", "error" }
    local nextKind = 0
    Widgets.Button({
        Parent = P,
        Text = "Send test notification",
        Icon = "bell",
        Style = "ghost",
        LayoutOrder = page.nextOrder(),
        Callback = function()
            nextKind = nextKind % #kinds + 1
            local k = kinds[nextKind]
            Content.toast("Test " .. k, "This is a " .. k .. " notification from " .. CONFIG.Title, k)
        end,
    })
end

-- ----------------------------------------------------------------------
-- 6.7 Settings: theme, glass, effects, performance, reset / unload
-- ----------------------------------------------------------------------
function Content.settings(page)
    local P = page.Scroll
    local R = Content.refs
    Widgets.SectionTitle({ Parent = P, Text = "Theme", LayoutOrder = page.nextOrder() })
    local options = {}
    for i, name in ipairs(ACCENT_ORDER) do
        options[i] = { Name = name, Color = ACCENTS[name] }
    end
    R.accent = Widgets.Chips({
        Parent = P,
        Title = "Accent colour",
        Options = options,
        Default = Settings.Accent,
        LayoutOrder = page.nextOrder(),
        Callback = function(name)
            if not ACCENTS[name] then
                return
            end
            Settings.Accent = name
            Accent.set(ACCENTS[name])
            Content.save()
        end,
    })
    R.opacity = Widgets.Slider({
        Parent = P,
        Title = "Glass opacity",
        Min = 35,
        Max = 96,
        Step = 1,
        Suffix = "%",
        Default = Settings.GlassOpacity,
        LayoutOrder = page.nextOrder(),
        Callback = function(v)
            Settings.GlassOpacity = v
            Glass.refresh(false)
            Content.save()
        end,
    })
    R.scale = Widgets.Slider({
        Parent = P,
        Title = "UI scale",
        Min = 70,
        Max = 130,
        Step = 5,
        Suffix = "%",
        Default = Settings.UIScale,
        LayoutOrder = page.nextOrder(),
        Callback = function(v)
            Settings.UIScale = v
            Window.applyScale(true)
            Window.clamp(true)
            Content.save()
        end,
    })
    R.speed = Widgets.Strip({
        Parent = P,
        Title = "Animation speed",
        Subtitle = "Swipe or tap to choose",
        Items = { "Relaxed", "Normal", "Fast" },
        Default = Settings.AnimSpeed,
        Slot = 92,
        Height = 112,
        LayoutOrder = page.nextOrder(),
        Callback = function(v)
            if not SPEEDS[v] then
                return
            end
            Settings.AnimSpeed = v
            Anim.speed = SPEEDS[v]
            Content.save()
        end,
    })

    Widgets.SectionTitle({ Parent = P, Text = "Effects", LayoutOrder = page.nextOrder() })
    local fx = Widgets.Row(P, 70, page.nextOrder())
    R.ambient = Widgets.ToggleCard({
        Parent = fx,
        Title = "Ambient FX",
        OnText = "Smoke + neon",
        OffText = "Off",
        Icon = "spark",
        Default = Settings.Ambient,
        Size = UDim2.new(0.5, -5, 1, 0),
        LayoutOrder = 1,
        Callback = function(v)
            Window.setAmbient(v)
            Content.save()
        end,
    })
    R.reflection = Widgets.ToggleCard({
        Parent = fx,
        Title = "Reflection",
        OnText = "Glass sweep",
        OffText = "Off",
        Icon = "eye",
        Default = Settings.Reflection,
        Size = UDim2.new(0.5, -5, 1, 0),
        LayoutOrder = 2,
        Callback = function(v)
            Window.setReflection(v)
            Content.save()
        end,
    })
    local blurRow = Widgets.Row(P, 70, page.nextOrder())
    R.blur = Widgets.ToggleCard({
        Parent = blurRow,
        Title = "Blur",
        OnText = "Background blur",
        OffText = "Off",
        Icon = "eye",
        Default = Settings.BlurEnabled,
        Size = UDim2.new(0.5, -5, 1, 0),
        LayoutOrder = 1,
        Callback = function(v)
            Settings.BlurEnabled = v
            Blur.refresh()
            if not v then
                Blur.hide()
            end
            Content.save()
        end,
    })
    R.toasts = Widgets.ToggleCard({
        Parent = blurRow,
        Title = "Toasts",
        OnText = "Pop-up alerts",
        OffText = "History only",
        Icon = "bell",
        Default = Settings.Toasts,
        Size = UDim2.new(0.5, -5, 1, 0),
        LayoutOrder = 2,
        Callback = function(v)
            Settings.Toasts = v
            Content.save()
        end,
    })
    R.blurSize = Widgets.Slider({
        Parent = P,
        Title = "Blur strength",
        Min = 0,
        Max = 30,
        Step = 1,
        Default = Settings.BlurSize,
        LayoutOrder = page.nextOrder(),
        Callback = function(v)
            Settings.BlurSize = v
            Blur.refresh()
            Content.save()
        end,
    })
    R.toastTime = Widgets.Slider({
        Parent = P,
        Title = "Toast duration",
        Min = 2,
        Max = 10,
        Step = 1,
        Suffix = "s",
        Default = Settings.ToastTime,
        LayoutOrder = page.nextOrder(),
        Callback = function(v)
            Settings.ToastTime = v
            Content.save()
        end,
    })

    Widgets.SectionTitle({ Parent = P, Text = "Maintenance", LayoutOrder = page.nextOrder() })
    Widgets.Button({
        Parent = P,
        Text = "Reset settings",
        Icon = "restore",
        Style = "ghost",
        LayoutOrder = page.nextOrder(),
        Callback = function()
            local d = DEFAULT_SETTINGS
            R.accent.Set(d.Accent)
            R.opacity.Set(d.GlassOpacity)
            R.scale.Set(d.UIScale)
            R.speed.Set(d.AnimSpeed)
            R.ambient.Set(d.Ambient)
            R.reflection.Set(d.Reflection)
            R.blur.Set(d.BlurEnabled)
            R.toasts.Set(d.Toasts)
            R.blurSize.Set(d.BlurSize)
            R.toastTime.Set(d.ToastTime)
            Content.toast("Settings", "Defaults restored", "success")
        end,
    })
    Widgets.Button({
        Parent = P,
        Text = "Unload " .. CONFIG.Title,
        Icon = "close",
        Style = "danger",
        LayoutOrder = page.nextOrder(),
        Callback = function()
            if UI.unload then
                UI.unload(true)
            end
        end,
    })
end

-- ----------------------------------------------------------------------
-- 6.8 Info: environment capabilities with status dots
-- ----------------------------------------------------------------------
function Content.info(page)
    local P = page.Scroll
    local function executorName()
        if type(identifyexecutor) ~= "function" then
            return "Unknown", "idle"
        end
        local ok, name = pcall(identifyexecutor)
        if ok and name then
            return tostring(name), "ok"
        end
        return "Unknown", "idle"
    end
    Widgets.SectionTitle({ Parent = P, Text = "Environment", LayoutOrder = page.nextOrder() })
    local exName, exKind = executorName()
    local function row(title, value, kind)
        return Widgets.InfoRow({
            Parent = P,
            Title = title,
            Value = value,
            Kind = kind,
            LayoutOrder = page.nextOrder(),
        })
    end
    row("Executor", exName, exKind)
    row("Version", CONFIG.Version, "info")
    row("Secure GUI", type(gethui) == "function" and "gethui" or "CoreGui / PlayerGui", type(gethui) == "function" and "ok" or "warn")
    row("File saving", canFS and "Available" or "Not available", canFS and "ok" or "warn")
    row("Clipboard", (type(setclipboard) == "function" or type(toclipboard) == "function") and "Available" or "Not available",
        (type(setclipboard) == "function" or type(toclipboard) == "function") and "ok" or "warn")
    row("Input", UserInputService.TouchEnabled and "Touch" or "Keyboard / mouse", "info")
    row("Place ID", tostring(game.PlaceId), "info")
    local uptime = row("Uptime", "00:00:00", "ok")
    Features.onStats(function()
        uptime.Set(Content.formatUptime(os.clock() - Content.t0), "ok")
    end)

    Widgets.Note({
        Parent = P,
        LayoutOrder = page.nextOrder(),
        Text = CONFIG.Title
            .. " - premium black glass interface. Drag the header to move the window, use the header buttons to "
            .. "minimize, expand or close it, and tap the floating crown to open it again. On PC press RightShift.",
    })
end

-- ----------------------------------------------------------------------
-- 6.9 Build every tab, reporting progress to the loader
-- ----------------------------------------------------------------------
function Content.buildAll(progress)
    local steps = {
        { "Home", "home", Content.home, "Building dashboard" },
        { "Visual", "eye", Content.visual, "Tuning visuals" },
        { "Utility", "grid", Content.utility, "Loading utilities" },
        { "Settings", "sliders", Content.settings, "Applying settings" },
        { "Info", "doc", Content.info, "Collecting information" },
    }
    for i, s in ipairs(steps) do
        local page = Window.addTab(s[1], s[2])
        s[3](page)
        progress(i / #steps, s[4])
        task.wait(0.14)
    end
end

-- ======================================================================
-- PART 7/7 : BOOT, PUBLIC API, UNLOAD   (last part)
--   Starts the interface: builds the window, runs the loading screen
--   while every tab is built, then exposes getgenv().JamHubKing.
--   CONNECTS AFTER : PART 6 (Content.buildAll, Features.*) and
--                    PART 5 (Window.*), PART 4 (Loader via shell.Loader)
--   NEW NAMES      : API   (UI.unload / UI.boot / UI.api are fields of UI)
-- ======================================================================

-- ----------------------------------------------------------------------
-- 7.1 Unload: restore every game setting, disconnect, destroy the GUI
-- ----------------------------------------------------------------------
function UI.unload(animated)
    if UI.unloading then
        return
    end
    UI.unloading = true
    local function finish()
        alive = false
        UI.token = UI.token + 1
        safeCall(Features.cleanup)
        Interact.cancelAll()
        Janitor.cleanup()
        Ambient.clear()
        Window.destroy()
        if ENV.JamHubKing == UI.api then
            ENV.JamHubKing = nil
        end
    end
    if animated and UI.shell and UI.open then
        Window.close()
        task.delay(0.3 / Anim.speed, finish)
    else
        finish()
    end
end

-- ----------------------------------------------------------------------
-- 7.2 Boot sequence (runs in its own thread, yields while loading)
-- ----------------------------------------------------------------------
function UI.boot()
    local shell = Window.build()
    Window.bind()
    Features.startStats()
    Features.onStats(function(s)
        Window.setStatus(string.format("%d FPS", s.fps), Features.fpsKind(s.fps))
    end)

    Window.open()
    local loader = shell.Loader
    loader.Set(0.06, "Initializing glass engine")
    task.wait(0.4)
    Content.buildAll(function(p, text)
        loader.Set(0.1 + p * 0.8, text)
    end)
    Window.selectTab(UI.tab, true)
    loader.Set(0.96, "Finalizing")
    task.wait(0.3)

    -- the first page glides in while the loader fades away
    local first = Window.tabByName[UI.tab]
    if first then
        first.Frame.Position = UDim2.fromOffset(28, 0)
        tween(first.Frame, 0.7, { Position = UDim2.fromOffset(0, 0) }, EASE.Quint)
    end
    loader.Finish(function()
        UI.ready = true
        Notifier.push({
            Title = CONFIG.Title,
            Text = "Welcome, " .. LocalPlayer.DisplayName,
            Kind = "success",
        })
    end)
end

-- ----------------------------------------------------------------------
-- 7.3 Public API:  getgenv().JamHubKing
-- ----------------------------------------------------------------------
local API = { Version = CONFIG.Version }

function API.Open()
    Window.open()
end

function API.Close()
    Window.close()
end

function API.Toggle()
    Window.toggle()
end

function API.IsOpen()
    return UI.open
end

-- kind: "info" | "success" | "warn" | "error"
function API.Notify(title, text, kind, duration)
    return Notifier.notify(title, text, kind, duration)
end

function API.Unload()
    UI.unload(false)
end

UI.api = API
ENV.JamHubKing = API

task.spawn(function()
    local ok, err = pcall(UI.boot)
    if not ok then
        warn("[JamHubKing] failed to start: " .. tostring(err))
        pcall(UI.unload, false)
    end
end)
