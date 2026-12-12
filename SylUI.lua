--[[
    AuraUI v1.0.0 - Luxury White Roblox UI Library
    Bundled single-file distribution (mobile-aware build).
    Usage:
        local Library = loadstring(...)()
        local Window = Library:CreateWindow({ Title = "AuraUI", Theme = "Luxury White" })
        -- Force a layout: CreateWindow({ Mobile = true }) or { Mobile = false }
    The main window always opens centered on the screen.
--]]

local __AuraModules = {}
local __AuraCache = {}

local function __require(id)
    if __AuraCache[id] ~= nil then
        return __AuraCache[id]
    end
    local loader = __AuraModules[id]
    if type(loader) ~= "function" then
        error("[AuraUI] Missing module: " .. tostring(id))
    end
    local result = loader()
    __AuraCache[id] = result
    return result
end

__AuraModules["Core.Animator"] = function()
    --[[
        AuraUI - Animator
        Smooth TweenService helpers, easing presets, and micro-interaction effects
        for luxury hover, click, and transition animations.
    ]]

    local Services = __require("Core.Services")
    local TweenService = Services.TweenService

    local Animator = {}

    Animator.Presets = {
        Fast = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
        Smooth = TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
        Snappy = TweenInfo.new(0.18, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
        Gentle = TweenInfo.new(0.35, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
        Spring = TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
        WindowOpen = TweenInfo.new(0.36, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
        WindowClose = TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
    }

    local activeTweens = setmetatable({}, { __mode = "k" })

    function Animator.Cancel(instance)
        local map = activeTweens[instance]
        if map then
            for _, tween in pairs(map) do
                pcall(function()
                    tween:Cancel()
                end)
            end
            activeTweens[instance] = nil
        end
    end

    function Animator.Tween(instance, props, tweenInfo, onComplete)
        if not instance or not instance.Parent then
            return nil
        end
        if not TweenService then
            for prop, val in pairs(props) do
                pcall(function()
                    instance[prop] = val
                end)
            end
            if onComplete then
                onComplete()
            end
            return nil
        end

        local info = tweenInfo or Animator.Presets.Smooth
        if type(info) == "string" then
            info = Animator.Presets[info] or Animator.Presets.Smooth
        end

        activeTweens[instance] = activeTweens[instance] or {}
        -- Cancel conflicting tweens for the same properties if a previous tween is tracked
        local tween = TweenService:Create(instance, info, props)
        local key = tostring(tween)
        activeTweens[instance][key] = tween

        tween.Completed:Connect(function(playbackState)
            if activeTweens[instance] then
                activeTweens[instance][key] = nil
            end
            if onComplete and playbackState == Enum.PlaybackState.Completed then
                onComplete()
            end
        end)

        tween:Play()
        return tween
    end

    function Animator.Ripple(parent, x, y, color, transparency)
        if not parent or not parent.Parent then
            return
        end

        local absPos = parent.AbsolutePosition
        local absSize = parent.AbsoluteSize
        local localX = (x and (x - absPos.X)) or (absSize.X * 0.5)
        local localY = (y and (y - absPos.Y)) or (absSize.Y * 0.5)

        local maxRadius = math.max(absSize.X, absSize.Y) * 1.65

        local ripple = Instance.new("Frame")
        ripple.Name = "AuraRipple"
        ripple.AnchorPoint = Vector2.new(0.5, 0.5)
        ripple.Position = UDim2.fromOffset(localX, localY)
        ripple.Size = UDim2.fromOffset(0, 0)
        ripple.BackgroundColor3 = color or Color3.fromRGB(139, 92, 246)
        ripple.BackgroundTransparency = transparency or 0.78
        ripple.BorderSizePixel = 0
        ripple.ZIndex = parent.ZIndex + 3
        ripple.Parent = parent

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(1, 0)
        corner.Parent = ripple

        Animator.Tween(
            ripple,
            {
                Size = UDim2.fromOffset(maxRadius, maxRadius),
                BackgroundTransparency = 1,
            },
            TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            function()
                if ripple and ripple.Parent then
                    ripple:Destroy()
                end
            end
        )
    end

    return Animator

end

__AuraModules["Core.Config"] = function()
    --[[
        AuraUI - Configuration System
        Handles serialization, saving, loading, deleting, listing, and JSON export/import
        of component flags, theme selection, and remembered window position.
        Supports both filesystem-capable environments and pure Roblox Studio in-memory fallback.
    ]]

    local Services = __require("Core.Services")
    local HttpService = Services.HttpService

    local Config = {}
    Config.__index = Config

    local function hasFileSystem()
        return type(writefile) == "function"
            and type(readfile) == "function"
            and type(isfile) == "function"
    end

    local function ensureFolder(path)
        if type(isfolder) ~= "function" or type(makefolder) ~= "function" then
            return
        end
        local parts = string.split(path, "/")
        local current = ""
        for _, part in ipairs(parts) do
            if #part > 0 then
                current = current == "" and part or (current .. "/" .. part)
                local ok, exists = pcall(isfolder, current)
                if ok and not exists then
                    pcall(makefolder, current)
                end
            end
        end
    end

    local function serializeValue(val)
        local t = typeof and typeof(val) or type(val)
        if t == "Color3" then
            return {
                __type = "Color3",
                R = math.floor(val.R * 255 + 0.5),
                G = math.floor(val.G * 255 + 0.5),
                B = math.floor(val.B * 255 + 0.5),
            }
        elseif t == "EnumItem" then
            return {
                __type = "EnumItem",
                Enum = tostring(val.EnumType),
                Name = val.Name,
            }
        elseif t == "UDim2" then
            return {
                __type = "UDim2",
                XS = val.X.Scale,
                XO = val.X.Offset,
                YS = val.Y.Scale,
                YO = val.Y.Offset,
            }
        elseif type(val) == "table" then
            local out = {}
            for k, v in pairs(val) do
                out[k] = serializeValue(v)
            end
            return out
        end
        return val
    end

    local function deserializeValue(val)
        if type(val) == "table" then
            if val.__type == "Color3" then
                return Color3.fromRGB(val.R or 255, val.G or 255, val.B or 255)
            elseif val.__type == "EnumItem" then
                if val.Enum == "KeyCode" and Enum.KeyCode[val.Name] then
                    return Enum.KeyCode[val.Name]
                elseif val.Enum == "UserInputType" and Enum.UserInputType[val.Name] then
                    return Enum.UserInputType[val.Name]
                end
                return nil
            elseif val.__type == "UDim2" then
                return UDim2.new(val.XS or 0, val.XO or 0, val.YS or 0, val.YO or 0)
            end
            local out = {}
            for k, v in pairs(val) do
                out[k] = deserializeValue(v)
            end
            return out
        end
        return val
    end

    function Config.new(folderPath)
        local self = setmetatable({
            Folder = folderPath or "AuraUI/Configs",
            Flags = {},       -- flagName -> component handle ({ Get, Set })
            MemoryStore = {}, -- configName -> json string fallback
            StateFile = "__auraui_state.json",
        }, Config)

        if hasFileSystem() then
            ensureFolder(self.Folder)
        end

        return self
    end

    function Config:SetFolder(folderPath)
        self.Folder = folderPath or "AuraUI/Configs"
        if hasFileSystem() then
            ensureFolder(self.Folder)
        end
    end

    function Config:RegisterFlag(flag, component)
        if type(flag) == "string" and #flag > 0 and component then
            self.Flags[flag] = component
        end
    end

    function Config:UnregisterFlag(flag)
        if type(flag) == "string" then
            self.Flags[flag] = nil
        end
    end

    function Config:GetFlags()
        local snapshot = {}
        for flag, component in pairs(self.Flags) do
            if type(component.Get) == "function" then
                local ok, val = pcall(component.Get, component)
                if ok then
                    snapshot[flag] = val
                end
            end
        end
        return snapshot
    end

    function Config:Export(meta)
        local payload = {
            __version = 1,
            __meta = meta and serializeValue(meta) or {},
            flags = {},
        }
        for flag, component in pairs(self.Flags) do
            if type(component.Get) == "function" then
                local ok, val = pcall(component.Get, component)
                if ok then
                    payload.flags[flag] = serializeValue(val)
                end
            end
        end
        if HttpService then
            local ok, encoded = pcall(function()
                return HttpService:JSONEncode(payload)
            end)
            if ok then
                return encoded
            end
        end
        return nil
    end

    function Config:Import(jsonString)
        if type(jsonString) ~= "string" or #jsonString == 0 or not HttpService then
            return false, "Invalid JSON payload"
        end
        local ok, decoded = pcall(function()
            return HttpService:JSONDecode(jsonString)
        end)
        if not ok or type(decoded) ~= "table" then
            return false, "Failed to parse JSON configuration"
        end

        local flagsData = decoded.flags or decoded
        for flag, rawVal in pairs(flagsData) do
            local component = self.Flags[flag]
            if component and type(component.Set) == "function" then
                local val = deserializeValue(rawVal)
                pcall(component.Set, component, val)
            end
        end

        local meta = decoded.__meta and deserializeValue(decoded.__meta) or {}
        return true, meta
    end

    function Config:_getPath(name)
        local clean = tostring(name):gsub("[^%w%-%_ ]", "")
        if #clean == 0 then
            clean = "Default"
        end
        return self.Folder .. "/" .. clean .. ".json", clean
    end

    function Config:Save(name, meta)
        local json = self:Export(meta)
        if not json then
            return false, "JSON encoding unavailable"
        end
        local path, cleanName = self:_getPath(name)
        self.MemoryStore[cleanName] = json

        if hasFileSystem() then
            ensureFolder(self.Folder)
            local ok, err = pcall(writefile, path, json)
            if not ok then
                return false, tostring(err)
            end
        end
        return true, cleanName
    end

    function Config:Load(name)
        local path, cleanName = self:_getPath(name)
        local json = nil

        if hasFileSystem() then
            local okExists, exists = pcall(isfile, path)
            if okExists and exists then
                local okRead, content = pcall(readfile, path)
                if okRead and type(content) == "string" then
                    json = content
                end
            end
        end

        if not json then
            json = self.MemoryStore[cleanName]
        end

        if not json then
            return false, "Config not found: " .. cleanName
        end

        return self:Import(json)
    end

    function Config:Delete(name)
        local path, cleanName = self:_getPath(name)
        self.MemoryStore[cleanName] = nil
        if hasFileSystem() and type(delfile) == "function" then
            local okExists, exists = pcall(isfile, path)
            if okExists and exists then
                pcall(delfile, path)
            end
        end
        return true
    end

    function Config:List()
        local names = {}
        local seen = {}

        if hasFileSystem() and type(listfiles) == "function" then
            ensureFolder(self.Folder)
            local ok, files = pcall(listfiles, self.Folder)
            if ok and type(files) == "table" then
                for _, filePath in ipairs(files) do
                    local fileName = tostring(filePath):match("([^/\\]+)%.json$")
                    if fileName and fileName ~= "__auraui_state" and not seen[fileName] then
                        seen[fileName] = true
                        table.insert(names, fileName)
                    end
                end
            end
        end

        for memName in pairs(self.MemoryStore) do
            if not seen[memName] then
                seen[memName] = true
                table.insert(names, memName)
            end
        end

        table.sort(names)
        return names
    end

    -- Persist lightweight UI state (e.g. window position, theme)
    function Config:SaveState(stateTable)
        if not HttpService then
            return false
        end
        local serialized = serializeValue(stateTable)
        local ok, json = pcall(function()
            return HttpService:JSONEncode(serialized)
        end)
        if not ok then
            return false
        end
        self._cachedState = json
        if hasFileSystem() then
            ensureFolder(self.Folder)
            pcall(writefile, self.Folder .. "/" .. self.StateFile, json)
        end
        return true
    end

    function Config:LoadState()
        local json = self._cachedState
        if not json and hasFileSystem() then
            local path = self.Folder .. "/" .. self.StateFile
            local okExists, exists = pcall(isfile, path)
            if okExists and exists then
                local okRead, content = pcall(readfile, path)
                if okRead then
                    json = content
                end
            end
        end
        if not json or not HttpService then
            return nil
        end
        local ok, decoded = pcall(function()
            return HttpService:JSONDecode(json)
        end)
        if ok and type(decoded) == "table" then
            return deserializeValue(decoded)
        end
        return nil
    end

    function Config:Destroy()
        self.Flags = {}
        self.MemoryStore = {}
    end

    return Config

end

__AuraModules["Core.Icons"] = function()
    --[[
        AuraUI - Minimalist Icon System
        Provides zero-dependency vector/procedural chrome & outline navigation icons
        (always sharp at any DPI) plus semantic accent colors and custom rbxassetid:// support.
    ]]

    local Icons = {}

    -- Subtle individual accent colors for sidebar navigation icons (Reference Image 2)
    Icons.Accents = {
        Blue = Color3.fromRGB(35, 35, 35),
        Green = Color3.fromRGB(35, 35, 35),
        Purple = Color3.fromRGB(35, 35, 35),
        Orange = Color3.fromRGB(35, 35, 35),
    }

    -- Clean minimalist Unicode/geometric glyphs fallback
    Icons.Glyphs = {
        home = "⌂",
        settings = "⚙",
        sliders = "☰",
        palette = "◈",
        shield = "❖",
        zap = "✦",
        user = "○",
        folder = "▤",
        bell = "◔",
        keyboard = "⌨",
        layers = "◫",
        terminal = ">_",
        sparkles = "✧",
        star = "☆",
        info = "i",
        check = "✓",
        ["check-circle"] = "✓",
        warning = "!",
        ["alert-triangle"] = "▲",
        error = "✕",
        ["x-circle"] = "✕",
        save = "◆",
        trash = "⌫",
        copy = "❐",
        refresh = "↻",
        lock = "⚿",
        unlock = "◈",
        compass = "◎",
        code = "</>",
        cpu = "▣",
        database = "▤",
        globe = "◉",
        heart = "♡",
        list = "≡",
        grid = "⊞",
        eye = "◉",
        search = "⌕",
        ["plus"] = "+",
        ["minus"] = "−",
        ["edit"] = "✎",
        ["play"] = "▷",
        ["music"] = "♪",
        ["award"] = "✦",
        ["flame"] = "◆",
        ["target"] = "◎",
    }

    local function makeStrokeFrame(parent, size, pos, color, rotation, zIndex)
        local f = Instance.new("Frame")
        f.AnchorPoint = Vector2.new(0.5, 0.5)
        f.Size = size
        f.Position = pos
        f.BackgroundColor3 = color
        f.BorderSizePixel = 0
        f.Rotation = rotation or 0
        if zIndex then f.ZIndex = zIndex end
        f.Parent = parent
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(1, 0)
        c.Parent = f
        return f
    end

    local function makeOutlineBox(parent, size, pos, color, radius, thickness, rotation, zIndex)
        local f = Instance.new("Frame")
        f.AnchorPoint = Vector2.new(0.5, 0.5)
        f.Size = size
        f.Position = pos
        f.BackgroundTransparency = 1
        f.BorderSizePixel = 0
        f.Rotation = rotation or 0
        if zIndex then f.ZIndex = zIndex end
        f.Parent = parent

        local c = Instance.new("UICorner")
        c.CornerRadius = typeof(radius) == "UDim" and radius or UDim.new(0, radius or 3)
        c.Parent = f

        local s = Instance.new("UIStroke")
        s.Thickness = thickness or 1.5
        s.Color = color
        s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        s.Parent = f

        return f, s
    end

    -- Resolves a subtle individual accent color from icon name & tab name
    function Icons.GetAccentColor(iconInput, tabName, explicitColor)
        if typeof and typeof(explicitColor) == "Color3" then
            return explicitColor
        end

        local iconKey = type(iconInput) == "string" and string.lower(iconInput) or ""
        local nameKey = type(tabName) == "string" and string.lower(tabName) or ""
        local combined = iconKey .. " " .. nameKey

        -- Account-related -> Green
        if string.find(combined, "account", 1, true)
            or string.find(combined, "user", 1, true)
            or string.find(combined, "profile", 1, true)
            or string.find(combined, "auth", 1, true)
            or string.find(combined, "shield", 1, true)
            or string.find(combined, "security", 1, true)
            or string.find(combined, "lock", 1, true)
        then
            return Icons.Accents.Green
        end

        -- Update / Settings / Customization-related -> Purple
        if string.find(combined, "update", 1, true)
            or string.find(combined, "log", 1, true)
            or string.find(combined, "changelog", 1, true)
            or string.find(combined, "file", 1, true)
            or string.find(combined, "setting", 1, true)
            or string.find(combined, "config", 1, true)
            or string.find(combined, "palette", 1, true)
            or string.find(combined, "theme", 1, true)
            or string.find(combined, "appearance", 1, true)
            or string.find(combined, "bell", 1, true)
        then
            return Icons.Accents.Purple
        end

        -- History / Scripts / Inputs-related -> Orange
        if string.find(combined, "history", 1, true)
            or string.find(combined, "recent", 1, true)
            or string.find(combined, "clock", 1, true)
            or string.find(combined, "script", 1, true)
            or string.find(combined, "input", 1, true)
            or string.find(combined, "slider", 1, true)
            or string.find(combined, "terminal", 1, true)
            or string.find(combined, "code", 1, true)
            or string.find(combined, "folder", 1, true)
            or string.find(combined, "keyboard", 1, true)
            or string.find(combined, "zap", 1, true)
        then
            return Icons.Accents.Orange
        end

        -- General navigation -> Blue
        return Icons.Accents.Blue
    end

    -- Renders crisp procedural icons for window chrome & controls
    function Icons.CreateProcedural(name, parent, color, sizePx)
        sizePx = sizePx or 14
        color = color or Color3.fromRGB(98, 95, 122)

        local holder = Instance.new("Frame")
        holder.Name = "Icon_" .. tostring(name)
        holder.BackgroundTransparency = 1
        holder.Size = UDim2.fromOffset(sizePx, sizePx)
        holder.AnchorPoint = Vector2.new(0.5, 0.5)
        holder.Position = UDim2.fromScale(0.5, 0.5)
        holder.Parent = parent

        local parts = {}

        if name == "close" or name == "x" then
            table.insert(parts, makeStrokeFrame(holder, UDim2.fromOffset(sizePx, 1.8), UDim2.fromScale(0.5, 0.5), color, 45))
            table.insert(parts, makeStrokeFrame(holder, UDim2.fromOffset(sizePx, 1.8), UDim2.fromScale(0.5, 0.5), color, -45))
        elseif name == "minimize" or name == "minus" then
            table.insert(parts, makeStrokeFrame(holder, UDim2.fromOffset(sizePx - 2, 1.8), UDim2.fromScale(0.5, 0.5), color, 0))
        elseif name == "maximize" then
            local _, stroke = makeOutlineBox(holder, UDim2.fromOffset(sizePx - 3, sizePx - 3), UDim2.fromScale(0.5, 0.5), color, 2, 1.6)
            table.insert(parts, stroke)
        elseif name == "search" then
            local _, rs = makeOutlineBox(
                holder,
                UDim2.fromOffset(math.floor(sizePx * 0.62), math.floor(sizePx * 0.62)),
                UDim2.fromScale(0.42, 0.42),
                color,
                UDim.new(1, 0),
                1.6
            )
            table.insert(parts, rs)
            table.insert(parts, makeStrokeFrame(holder, UDim2.fromOffset(math.floor(sizePx * 0.4), 1.7), UDim2.fromScale(0.76, 0.76), color, 45))
        elseif name == "chevron-down" then
            table.insert(parts, makeStrokeFrame(holder, UDim2.fromOffset(math.floor(sizePx * 0.52), 1.8), UDim2.fromScale(0.36, 0.52), color, 40))
            table.insert(parts, makeStrokeFrame(holder, UDim2.fromOffset(math.floor(sizePx * 0.52), 1.8), UDim2.fromScale(0.64, 0.52), color, -40))
        elseif name == "check" then
            table.insert(parts, makeStrokeFrame(holder, UDim2.fromOffset(math.floor(sizePx * 0.42), 2), UDim2.fromScale(0.32, 0.62), color, 45))
            table.insert(parts, makeStrokeFrame(holder, UDim2.fromOffset(math.floor(sizePx * 0.72), 2), UDim2.fromScale(0.62, 0.48), color, -45))
        elseif name == "logo" then
            local outer = Instance.new("Frame")
            outer.AnchorPoint = Vector2.new(0.5, 0.5)
            outer.Position = UDim2.fromScale(0.5, 0.5)
            outer.Size = UDim2.fromOffset(math.floor(sizePx * 0.72), math.floor(sizePx * 0.72))
            outer.Rotation = 45
            outer.BackgroundColor3 = color
            outer.BorderSizePixel = 0
            outer.Parent = holder
            local oc = Instance.new("UICorner")
            oc.CornerRadius = UDim.new(0, 4)
            oc.Parent = outer

            local inner = Instance.new("Frame")
            inner.AnchorPoint = Vector2.new(0.5, 0.5)
            inner.Position = UDim2.fromScale(0.5, 0.5)
            inner.Size = UDim2.fromOffset(math.floor(sizePx * 0.34), math.floor(sizePx * 0.34))
            inner.Rotation = 45
            inner.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
            inner.BackgroundTransparency = 0.15
            inner.BorderSizePixel = 0
            inner.Parent = holder
            local ic = Instance.new("UICorner")
            ic.CornerRadius = UDim.new(0, 2)
            ic.Parent = inner

            table.insert(parts, outer)
        end

        return holder, parts
    end

    -- Renders minimalist 16px outline vector icons for sidebar navigation items
    function Icons.CreateOutline(iconInput, parent, color, sizePx, zIndex)
        sizePx = sizePx or 16
        color = color or Icons.Accents.Blue

        if type(iconInput) == "string" and (string.find(iconInput, "rbxassetid://", 1, true) or string.find(iconInput, "http", 1, true)) then
            local img = Instance.new("ImageLabel")
            img.Name = "Icon"
            img.BackgroundTransparency = 1
            img.Size = UDim2.fromOffset(sizePx, sizePx)
            img.AnchorPoint = Vector2.new(0.5, 0.5)
            img.Position = UDim2.fromScale(0.5, 0.5)
            img.Image = iconInput
            img.ImageColor3 = color
            img.ScaleType = Enum.ScaleType.Fit
            if zIndex then img.ZIndex = zIndex end
            img.Parent = parent
            return img
        end

        local key = type(iconInput) == "string" and string.lower(iconInput) or "layers"
        local holder = Instance.new("Frame")
        holder.Name = "OutlineIcon_" .. key
        holder.BackgroundTransparency = 1
        holder.Size = UDim2.fromOffset(sizePx, sizePx)
        holder.AnchorPoint = Vector2.new(0.5, 0.5)
        holder.Position = UDim2.fromScale(0.5, 0.5)
        if zIndex then holder.ZIndex = zIndex end
        holder.Parent = parent

        local strokeW = 1.45

        if key == "home" then
            -- Minimalist house outline: pitched roof + open base + doorway
            makeStrokeFrame(holder, UDim2.fromOffset(8, strokeW), UDim2.fromScale(0.32, 0.28), color, -36, zIndex)
            makeStrokeFrame(holder, UDim2.fromOffset(8, strokeW), UDim2.fromScale(0.68, 0.28), color, 36, zIndex)
            makeStrokeFrame(holder, UDim2.fromOffset(strokeW, 7), UDim2.fromScale(0.20, 0.63), color, 0, zIndex)
            makeStrokeFrame(holder, UDim2.fromOffset(strokeW, 7), UDim2.fromScale(0.80, 0.63), color, 0, zIndex)
            makeStrokeFrame(holder, UDim2.fromOffset(10, strokeW), UDim2.fromScale(0.50, 0.85), color, 0, zIndex)
            makeOutlineBox(holder, UDim2.fromOffset(4, 5), UDim2.fromScale(0.50, 0.72), color, 1, 1.3, 0, zIndex)

        elseif key == "layers" or key == "overview" or key == "grid" then
            -- Stacked outline layers (matching Reference Image 2 Overview icon)
            makeOutlineBox(holder, UDim2.fromOffset(9, 6), UDim2.fromScale(0.5, 0.28), color, 2, strokeW, 0, zIndex)
            makeStrokeFrame(holder, UDim2.fromOffset(6, strokeW), UDim2.fromScale(0.34, 0.59), color, 24, zIndex)
            makeStrokeFrame(holder, UDim2.fromOffset(6, strokeW), UDim2.fromScale(0.66, 0.59), color, -24, zIndex)
            makeStrokeFrame(holder, UDim2.fromOffset(6, strokeW), UDim2.fromScale(0.34, 0.80), color, 24, zIndex)
            makeStrokeFrame(holder, UDim2.fromOffset(6, strokeW), UDim2.fromScale(0.66, 0.80), color, -24, zIndex)

        elseif key == "user" or key == "account" or key == "profile" then
            -- Head circle + curved shoulder arc (matching Reference Image 2 Account icon)
            makeOutlineBox(holder, UDim2.fromOffset(6, 6), UDim2.fromScale(0.5, 0.29), color, UDim.new(1, 0), strokeW, 0, zIndex)
            local shoulderClip = Instance.new("Frame")
            shoulderClip.BackgroundTransparency = 1
            shoulderClip.ClipsDescendants = true
            shoulderClip.AnchorPoint = Vector2.new(0.5, 0)
            shoulderClip.Position = UDim2.fromScale(0.5, 0.55)
            shoulderClip.Size = UDim2.fromOffset(14, 7)
            if zIndex then shoulderClip.ZIndex = zIndex end
            shoulderClip.Parent = holder
            makeOutlineBox(shoulderClip, UDim2.fromOffset(11, 10), UDim2.new(0.5, 0, 0, 5), color, UDim.new(1, 0), strokeW, 0, zIndex)

        elseif key == "file" or key == "file-text" or key == "update" or key == "log" then
            -- Document outline with 2 clean lines (matching Reference Image 2 Update Log icon)
            makeOutlineBox(holder, UDim2.fromOffset(11, 13), UDim2.fromScale(0.5, 0.5), color, 2, strokeW, 0, zIndex)
            makeStrokeFrame(holder, UDim2.fromOffset(5, 1.3), UDim2.fromScale(0.5, 0.38), color, 0, zIndex)
            makeStrokeFrame(holder, UDim2.fromOffset(5, 1.3), UDim2.fromScale(0.5, 0.58), color, 0, zIndex)

        elseif key == "clock" or key == "history" or key == "recent" then
            -- Clock ring + hands (matching Reference Image 2 Recent Scripts icon)
            makeOutlineBox(holder, UDim2.fromOffset(13, 13), UDim2.fromScale(0.5, 0.5), color, UDim.new(1, 0), strokeW, 0, zIndex)
            makeStrokeFrame(holder, UDim2.fromOffset(strokeW, 4), UDim2.fromScale(0.5, 0.39), color, 0, zIndex)
            makeStrokeFrame(holder, UDim2.fromOffset(3.5, strokeW), UDim2.fromScale(0.59, 0.53), color, 22, zIndex)

        elseif key == "sliders" or key == "inputs" then
            -- Three minimalist horizontal lines with hollow outline knobs
            makeStrokeFrame(holder, UDim2.fromOffset(13, 1.3), UDim2.fromScale(0.5, 0.24), color, 0, zIndex)
            makeStrokeFrame(holder, UDim2.fromOffset(13, 1.3), UDim2.fromScale(0.5, 0.52), color, 0, zIndex)
            makeStrokeFrame(holder, UDim2.fromOffset(13, 1.3), UDim2.fromScale(0.5, 0.80), color, 0, zIndex)
            makeOutlineBox(holder, UDim2.fromOffset(4, 4), UDim2.fromScale(0.32, 0.24), color, UDim.new(1, 0), 1.3, 0, zIndex)
            makeOutlineBox(holder, UDim2.fromOffset(4, 4), UDim2.fromScale(0.68, 0.52), color, UDim.new(1, 0), 1.3, 0, zIndex)
            makeOutlineBox(holder, UDim2.fromOffset(4, 4), UDim2.fromScale(0.42, 0.80), color, UDim.new(1, 0), 1.3, 0, zIndex)

        elseif key == "settings" or key == "gear" then
            -- Minimalist outline gear ring + inner circle + 4 cardinal ticks
            makeOutlineBox(holder, UDim2.fromOffset(11, 11), UDim2.fromScale(0.5, 0.5), color, UDim.new(1, 0), strokeW, 0, zIndex)
            makeOutlineBox(holder, UDim2.fromOffset(4, 4), UDim2.fromScale(0.5, 0.5), color, UDim.new(1, 0), 1.3, 0, zIndex)
            makeStrokeFrame(holder, UDim2.fromOffset(1.8, 3), UDim2.fromScale(0.5, 0.10), color, 0, zIndex)
            makeStrokeFrame(holder, UDim2.fromOffset(1.8, 3), UDim2.fromScale(0.5, 0.90), color, 0, zIndex)
            makeStrokeFrame(holder, UDim2.fromOffset(3, 1.8), UDim2.fromScale(0.10, 0.5), color, 0, zIndex)
            makeStrokeFrame(holder, UDim2.fromOffset(3, 1.8), UDim2.fromScale(0.90, 0.5), color, 0, zIndex)

        elseif key == "terminal" or key == "code" then
            -- Rounded terminal outline with subtle prompt mark
            makeOutlineBox(holder, UDim2.fromOffset(13, 11), UDim2.fromScale(0.5, 0.5), color, 3, strokeW, 0, zIndex)
            makeStrokeFrame(holder, UDim2.fromOffset(3.5, 1.3), UDim2.fromScale(0.32, 0.44), color, 38, zIndex)
            makeStrokeFrame(holder, UDim2.fromOffset(3.5, 1.3), UDim2.fromScale(0.32, 0.58), color, -38, zIndex)
            makeStrokeFrame(holder, UDim2.fromOffset(4, 1.3), UDim2.fromScale(0.64, 0.60), color, 0, zIndex)

        elseif key == "shield" or key == "lock" then
            -- Clean outline security emblem
            makeOutlineBox(holder, UDim2.fromOffset(11, 12), UDim2.fromScale(0.5, 0.5), color, 4, strokeW, 0, zIndex)
            makeOutlineBox(holder, UDim2.fromOffset(4, 4), UDim2.fromScale(0.5, 0.5), color, UDim.new(1, 0), 1.3, 0, zIndex)

        elseif key == "folder" then
            -- Clean outline folder tab + body
            makeOutlineBox(holder, UDim2.fromOffset(6, 4), UDim2.fromScale(0.31, 0.25), color, 1, 1.3, 0, zIndex)
            makeOutlineBox(holder, UDim2.fromOffset(13, 10), UDim2.fromScale(0.5, 0.58), color, 2, strokeW, 0, zIndex)

        elseif key == "palette" or key == "sparkles" or key == "star" then
            -- Minimalist outline diamond prism
            makeOutlineBox(holder, UDim2.fromOffset(9, 9), UDim2.fromScale(0.5, 0.5), color, 2, strokeW, 45, zIndex)
            makeStrokeFrame(holder, UDim2.fromOffset(2.5, 2.5), UDim2.fromScale(0.5, 0.5), color, 0, zIndex)

        else
            -- Clean rounded outline glyph fallback for custom icon keys
            local glyph = Icons.Glyphs[key]
            if not glyph then
                if type(iconInput) == "string" and #iconInput > 0 and #iconInput <= 4 then
                    glyph = iconInput
                else
                    makeOutlineBox(holder, UDim2.fromOffset(10, 10), UDim2.fromScale(0.5, 0.5), color, 3, strokeW, 0, zIndex)
                    return holder
                end
            end
            local lbl = Instance.new("TextLabel")
            lbl.Name = "Glyph"
            lbl.BackgroundTransparency = 1
            lbl.Size = UDim2.fromScale(1, 1)
            lbl.Font = Enum.Font.GothamMedium
            lbl.Text = glyph
            lbl.TextColor3 = color
            lbl.TextSize = math.max(12, sizePx - 1)
            if zIndex then lbl.ZIndex = zIndex end
            lbl.Parent = holder
        end

        return holder
    end

    -- Creates either an ImageLabel (for rbxassetid://) or a crisp glyph TextLabel (for notifications/labels)
    function Icons.Create(iconInput, parent, color, sizePx, zIndex)
        sizePx = sizePx or 16
        color = color or Color3.fromRGB(98, 95, 122)

        if type(iconInput) == "string" and (string.find(iconInput, "rbxassetid://", 1, true) or string.find(iconInput, "http", 1, true)) then
            local img = Instance.new("ImageLabel")
            img.Name = "Icon"
            img.BackgroundTransparency = 1
            img.Size = UDim2.fromOffset(sizePx, sizePx)
            img.AnchorPoint = Vector2.new(0.5, 0.5)
            img.Position = UDim2.fromScale(0.5, 0.5)
            img.Image = iconInput
            img.ImageColor3 = color
            img.ScaleType = Enum.ScaleType.Fit
            if zIndex then
                img.ZIndex = zIndex
            end
            img.Parent = parent
            return img, "ImageColor3"
        end

        local key = type(iconInput) == "string" and string.lower(iconInput) or "sparkles"
        local glyph = Icons.Glyphs[key]
        if not glyph then
            if type(iconInput) == "string" and #iconInput > 0 and #iconInput <= 4 then
                glyph = iconInput
            else
                glyph = Icons.Glyphs.sparkles
            end
        end

        local lbl = Instance.new("TextLabel")
        lbl.Name = "Icon"
        lbl.BackgroundTransparency = 1
        lbl.Size = UDim2.fromOffset(sizePx + 4, sizePx + 4)
        lbl.AnchorPoint = Vector2.new(0.5, 0.5)
        lbl.Position = UDim2.fromScale(0.5, 0.5)
        lbl.Font = Enum.Font.GothamBold
        lbl.Text = glyph
        lbl.TextColor3 = color
        lbl.TextSize = math.max(11, sizePx - 1)
        lbl.TextXAlignment = Enum.TextXAlignment.Center
        lbl.TextYAlignment = Enum.TextYAlignment.Center
        if zIndex then
            lbl.ZIndex = zIndex
        end
        lbl.Parent = parent

        return lbl, "TextColor3"
    end

    return Icons

end

__AuraModules["Core.KeybindManager"] = function()
    --[[
        AuraUI - Keybind Manager
        Centralized input processing for UI visibility toggle, Ctrl+F search shortcut,
        and all registered Keybind components (Toggle, Hold, Always modes).
    ]]

    local Services = __require("Core.Services")
    local UserInputService = Services.UserInputService

    local KeybindManager = {}
    KeybindManager.__index = KeybindManager

    local DISPLAY_ALIASES = {
        LeftShift = "LShift",
        RightShift = "RShift",
        LeftControl = "LCtrl",
        RightControl = "RCtrl",
        LeftAlt = "LAlt",
        RightAlt = "RAlt",
        Return = "Enter",
        Backspace = "Bksp",
        Escape = "Esc",
        Space = "Space",
        Delete = "Del",
        Insert = "Ins",
        PageUp = "PgUp",
        PageDown = "PgDn",
        MouseButton1 = "M1",
        MouseButton2 = "M2",
        MouseButton3 = "M3",
    }

    KeybindManager.BlacklistedKeys = {
        [Enum.KeyCode.Unknown] = true,
    }

    function KeybindManager.FormatKey(key)
        if not key then
            return "None"
        end
        if typeof and typeof(key) == "EnumItem" then
            return DISPLAY_ALIASES[key.Name] or key.Name
        end
        return tostring(key)
    end

    local function isSameKey(input, targetKey)
        if not targetKey then
            return false
        end
        if targetKey.EnumType == Enum.KeyCode then
            return input.KeyCode == targetKey
        elseif targetKey.EnumType == Enum.UserInputType then
            return input.UserInputType == targetKey
        end
        return false
    end

    function KeybindManager.new(errorHandler)
        local self = setmetatable({
            _binds = {},       -- id -> bindEntry
            _nextId = 0,
            _toggleKey = Enum.KeyCode.RightShift,
            _onToggleUI = nil,
            _onSearchShortcut = nil,
            _isCapturing = false,
            _errorHandler = errorHandler,
            _connections = {},
        }, KeybindManager)

        self:_initListeners()
        return self
    end

    function KeybindManager:_initListeners()
        if not UserInputService then
            return
        end

        local beganConn = UserInputService.InputBegan:Connect(function(input, gameProcessed)
            if self._isCapturing then
                return
            end

            -- Ctrl + F search shortcut (works even when gameProcessed is false, skip if typing in another TextBox)
            local focusedTextBox = UserInputService:GetFocusedTextBox()
            if input.KeyCode == Enum.KeyCode.F then
                local ctrlDown = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
                    or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
                if ctrlDown and not focusedTextBox and self._onSearchShortcut then
                    Services.SafeCall(self._onSearchShortcut, self._errorHandler)
                    return
                end
            end

            if focusedTextBox then
                return
            end

            -- UI visibility toggle key
            if self._toggleKey and isSameKey(input, self._toggleKey) then
                if self._onToggleUI then
                    Services.SafeCall(self._onToggleUI, self._errorHandler)
                end
            end

            -- Registered component keybinds
            for _, entry in pairs(self._binds) do
                if not entry.Disabled and entry.Key and (not gameProcessed or entry.AllowGameProcessed) then
                    if isSameKey(input, entry.Key) then
                        if entry.Mode == "Toggle" then
                            entry.Active = not entry.Active
                            if entry.OnChanged then
                                Services.SafeCall(entry.OnChanged, self._errorHandler, entry.Active, entry.Key)
                            end
                        elseif entry.Mode == "Hold" then
                            if not entry.Active then
                                entry.Active = true
                                if entry.OnChanged then
                                    Services.SafeCall(entry.OnChanged, self._errorHandler, true, entry.Key)
                                end
                            end
                        elseif entry.Mode == "Always" then
                            if entry.OnChanged then
                                Services.SafeCall(entry.OnChanged, self._errorHandler, true, entry.Key)
                            end
                        end
                    end
                end
            end
        end)

        local endedConn = UserInputService.InputEnded:Connect(function(input)
            for _, entry in pairs(self._binds) do
                if not entry.Disabled and entry.Key and entry.Mode == "Hold" and entry.Active then
                    if isSameKey(input, entry.Key) then
                        entry.Active = false
                        if entry.OnChanged then
                            Services.SafeCall(entry.OnChanged, self._errorHandler, false, entry.Key)
                        end
                    end
                end
            end
        end)

        table.insert(self._connections, beganConn)
        table.insert(self._connections, endedConn)
    end

    function KeybindManager:SetCapturing(capturing)
        self._isCapturing = capturing == true
    end

    function KeybindManager:SetToggleKey(keyCode)
        self._toggleKey = keyCode
    end

    function KeybindManager:GetToggleKey()
        return self._toggleKey
    end

    function KeybindManager:OnToggleUI(fn)
        self._onToggleUI = fn
    end

    function KeybindManager:OnSearchShortcut(fn)
        self._onSearchShortcut = fn
    end

    function KeybindManager:Register(opts)
        self._nextId = self._nextId + 1
        local id = self._nextId
        local entry = {
            Id = id,
            Key = opts.Key,
            Mode = opts.Mode or "Toggle",
            Active = opts.Active == true,
            Disabled = opts.Disabled == true,
            AllowGameProcessed = opts.AllowGameProcessed == true,
            OnChanged = opts.OnChanged,
        }
        self._binds[id] = entry
        return id, entry
    end

    function KeybindManager:Update(id, props)
        local entry = self._binds[id]
        if not entry then
            return
        end
        for k, v in pairs(props) do
            entry[k] = v
        end
    end

    function KeybindManager:Unregister(id)
        if id then
            self._binds[id] = nil
        end
    end

    function KeybindManager:Destroy()
        for _, conn in ipairs(self._connections) do
            if conn and conn.Connected then
                pcall(function()
                    conn:Disconnect()
                end)
            end
        end
        self._connections = {}
        self._binds = {}
        self._onToggleUI = nil
        self._onSearchShortcut = nil
    end

    return KeybindManager

end

__AuraModules["Core.Services"] = function()
    --[[
        AuraUI - Core Services & Environment Utilities
        Provides safe access to Roblox services, GUI container mounting,
        and cross-environment compatibility helpers.
    ]]

    local Services = {}

    local function safeService(name)
        local ok, svc = pcall(function()
            return game:GetService(name)
        end)
        if ok and svc then
            if type(cloneref) == "function" then
                local cOk, cloned = pcall(cloneref, svc)
                if cOk and cloned then
                    return cloned
                end
            end
            return svc
        end
        return nil
    end

    Services.Players = safeService("Players")
    Services.TweenService = safeService("TweenService")
    Services.UserInputService = safeService("UserInputService")
    Services.RunService = safeService("RunService")
    Services.HttpService = safeService("HttpService")
    Services.CoreGui = safeService("CoreGui")
    Services.TextService = safeService("TextService")
    Services.Workspace = safeService("Workspace")
    Services.Lighting = safeService("Lighting")

    function Services.GetLocalPlayer()
        if Services.Players then
            return Services.Players.LocalPlayer
        end
        return nil
    end

    function Services.GetGuiParent()
        -- Priority: gethui() -> CoreGui -> PlayerGui
        if type(gethui) == "function" then
            local ok, hui = pcall(gethui)
            if ok and typeof(hui) == "Instance" then
                return hui
            end
        end

        if Services.CoreGui then
            local ok = pcall(function()
                local probe = Instance.new("Folder")
                probe.Parent = Services.CoreGui
                probe:Destroy()
            end)
            if ok then
                return Services.CoreGui
            end
        end

        local lp = Services.GetLocalPlayer()
        if lp then
            local playerGui = lp:FindFirstChildOfClass("PlayerGui") or lp:WaitForChild("PlayerGui", 5)
            if playerGui then
                return playerGui
            end
        end

        return Services.CoreGui
    end

    function Services.ProtectGui(gui)
        if type(syn) == "table" and type(syn.protect_gui) == "function" then
            pcall(syn.protect_gui, gui)
        elseif type(protectgui) == "function" then
            pcall(protectgui, gui)
        end
    end

    function Services.Spawn(fn, ...)
        local args = { ... }
        if task and task.spawn then
            return task.spawn(function()
                fn(table.unpack(args))
            end)
        else
            return coroutine.wrap(function()
                fn(table.unpack(args))
            end)()
        end
    end

    function Services.Delay(seconds, fn, ...)
        local args = { ... }
        if task and task.delay then
            return task.delay(seconds, function()
                fn(table.unpack(args))
            end)
        else
            return delay(seconds, function()
                fn(table.unpack(args))
            end)
        end
    end

    function Services.Wait(seconds)
        if task and task.wait then
            return task.wait(seconds)
        end
        return wait(seconds)
    end

    function Services.SafeCall(fn, errorHandler, ...)
        if type(fn) ~= "function" then
            return true
        end
        local ok, result = pcall(fn, ...)
        if not ok then
            if type(errorHandler) == "function" then
                pcall(errorHandler, tostring(result))
            else
                warn("[AuraUI] Callback Error: " .. tostring(result))
            end
            return false, result
        end
        return true, result
    end

    function Services.GenerateUID()
        if Services.HttpService then
            local ok, guid = pcall(function()
                return Services.HttpService:GenerateGUID(false)
            end)
            if ok and guid then
                return guid
            end
        end
        return string.format("AURA_%d_%d", math.floor(os.clock() * 10000), math.random(10000, 99999))
    end

    -- Touch device without a physical keyboard
    function Services.IsMobile()
        local uis = Services.UserInputService
        if not uis then
            return false
        end
        return uis.TouchEnabled and not uis.KeyboardEnabled
    end

    function Services.GetViewport()
        local cam = Services.Workspace and Services.Workspace.CurrentCamera
        return (cam and cam.ViewportSize) or Vector2.new(1920, 1080)
    end

    return Services

end

__AuraModules["Core.Signals"] = function()
    --[[
        AuraUI - Signals & Callback Registry
        Lightweight signal implementation plus connection janitor
        for clean resource disposal and multi-listener callback support.
    ]]

    local Services = __require("Core.Services")

    local Signals = {}

    -- Connection wrapper
    local Connection = {}
    Connection.__index = Connection

    function Connection.new(signal, fn)
        return setmetatable({
            _signal = signal,
            _fn = fn,
            Connected = true,
        }, Connection)
    end

    function Connection:Disconnect()
        if not self.Connected then
            return
        end
        self.Connected = false
        if self._signal and self._signal._listeners then
            for i, conn in ipairs(self._signal._listeners) do
                if conn == self then
                    table.remove(self._signal._listeners, i)
                    break
                end
            end
        end
        self._signal = nil
        self._fn = nil
    end

    -- Signal class
    local Signal = {}
    Signal.__index = Signal

    function Signal.new(errorHandler)
        return setmetatable({
            _listeners = {},
            _errorHandler = errorHandler,
        }, Signal)
    end

    function Signal:Connect(fn)
        assert(type(fn) == "function", "[AuraUI] Signal:Connect expects a function")
        local conn = Connection.new(self, fn)
        table.insert(self._listeners, conn)
        return conn
    end

    function Signal:Once(fn)
        local conn
        conn = self:Connect(function(...)
            if conn then
                conn:Disconnect()
            end
            fn(...)
        end)
        return conn
    end

    function Signal:Fire(...)
        local snapshot = {}
        for i, conn in ipairs(self._listeners) do
            snapshot[i] = conn
        end
        for _, conn in ipairs(snapshot) do
            if conn.Connected and type(conn._fn) == "function" then
                Services.SafeCall(conn._fn, self._errorHandler, ...)
            end
        end
    end

    function Signal:DisconnectAll()
        for i = #self._listeners, 1, -1 do
            local conn = self._listeners[i]
            conn.Connected = false
            conn._signal = nil
            conn._fn = nil
            self._listeners[i] = nil
        end
    end

    function Signal:Destroy()
        self:DisconnectAll()
        self._errorHandler = nil
    end

    -- Janitor / Resource Tracker
    local Maid = {}
    Maid.__index = Maid

    function Maid.new()
        return setmetatable({
            _tasks = {},
        }, Maid)
    end

    function Maid:Add(taskItem)
        if taskItem ~= nil then
            table.insert(self._tasks, taskItem)
        end
        return taskItem
    end

    function Maid:Clean()
        for i = #self._tasks, 1, -1 do
            local item = self._tasks[i]
            self._tasks[i] = nil
            local itemType = typeof and typeof(item) or type(item)
            if itemType == "RBXScriptConnection" then
                if item.Connected then
                    pcall(function()
                        item:Disconnect()
                    end)
                end
            elseif itemType == "Instance" then
                pcall(function()
                    item:Destroy()
                end)
            elseif type(item) == "table" then
                if type(item.Disconnect) == "function" then
                    pcall(item.Disconnect, item)
                elseif type(item.Destroy) == "function" then
                    pcall(item.Destroy, item)
                elseif type(item.Cancel) == "function" then
                    pcall(item.Cancel, item)
                end
            elseif type(item) == "function" then
                pcall(item)
            end
        end
    end

    Signals.Signal = Signal
    Signals.Maid = Maid

    return Signals

end

__AuraModules["Core.Themes"] = function()
    --[[
        AuraUI - Theme Engine
        Manages the signature "Luxury White" design system and additional curated themes.
        Supports live reactive theme switching across all mounted UI elements.
    ]]

    local Services = __require("Core.Services")
    local Animator = __require("Core.Animator")

    local Themes = {}

    Themes.Registry = {
        ["Luxury White"] = {
            Name = "Luxury White",
            IsDark = false,

            -- Surfaces
            WindowBackground = Color3.fromRGB(250, 249, 253),       -- Pearl White
            WindowGlass = Color3.fromRGB(255, 255, 255),            -- Frosted Crystal Highlight
            HeaderBackground = Color3.fromRGB(246, 244, 251),       -- Soft Pearl Header
            SidebarBackground = Color3.fromRGB(247, 247, 248),      -- Clean Off-White / Very Light Gray Sidebar
            SidebarItemSelected = Color3.fromRGB(233, 233, 233),    -- #E9E9E9 Soft Light Gray Selection
            SidebarItemHover = Color3.fromRGB(240, 240, 242),       -- Subtle Light Gray Hover
            SidebarText = Color3.fromRGB(34, 34, 34),               -- #222222 Dark Charcoal
            SectionBackground = Color3.fromRGB(255, 255, 255),      -- Crisp Elevated Card
            ElementBackground = Color3.fromRGB(247, 247, 247),      -- Subtle Pearl Control Surface
            ElementHover = Color3.fromRGB(239, 239, 239),           -- Lavender-tinted Hover
            ElementActive = Color3.fromRGB(226, 226, 226),          -- Pressed Lavender Surface
            InputBackground = Color3.fromRGB(252, 251, 255),        -- Clean Input Field
            PopupBackground = Color3.fromRGB(255, 255, 255),        -- Dropdown / Picker Surface

            -- Borders & Dividers (Thin Silver)
            Border = Color3.fromRGB(219, 222, 233),                 -- Fine Silver Stroke
            BorderStrong = Color3.fromRGB(194, 198, 214),           -- Emphasized Silver Stroke
            BorderAccent = Color3.fromRGB(155, 155, 155),           -- Soft Lavender Active Border
            Divider = Color3.fromRGB(228, 230, 239),                -- Hairline Silver Divider

            -- Typography
            TextPrimary = Color3.fromRGB(30, 30, 30),               -- Deep Charcoal-Violet Ink
            TextSecondary = Color3.fromRGB(95, 95, 95),            -- Refined Slate-Silver Ink
            TextMuted = Color3.fromRGB(148, 146, 170),              -- Muted Silver Placeholder
            TextOnAccent = Color3.fromRGB(255, 255, 255),           -- Pure White on Gradient

            -- Accents & Soft Purple Gradients
            Accent = Color3.fromRGB(25, 25, 25),                  -- Royal Lavender
            AccentSoft = Color3.fromRGB(232, 232, 232),             -- Subtle Lavender Wash
            AccentHover = Color3.fromRGB(65, 65, 65),             -- Deeper Violet Hover
            GradientStart = Color3.fromRGB(18, 18, 18),           -- Soft Violet
            GradientEnd = Color3.fromRGB(85, 85, 85),            -- Luminous Orchid Lavender

            -- Controls & Semantic States
            ToggleTrackOff = Color3.fromRGB(215, 215, 215),         -- Silver Off Track
            ToggleThumb = Color3.fromRGB(255, 255, 255),            -- Pure Pearl Thumb
            ShadowColor = Color3.fromRGB(142, 138, 168),            -- Soft Lavender-Silver Shadow
            RippleColor = Color3.fromRGB(135, 135, 135),

            Success = Color3.fromRGB(16, 185, 129),
            Warning = Color3.fromRGB(245, 158, 11),
            Error = Color3.fromRGB(239, 68, 68),
            Info = Color3.fromRGB(45, 45, 45),

            -- Transparencies
            WindowTransparency = 0.04,
            GlassTransparency = 0.25,
            ShadowTransparency = 0.84,
        },

        ["Lavender Mist"] = {
            Name = "Lavender Mist",
            IsDark = false,
            WindowBackground = Color3.fromRGB(245, 242, 252),
            WindowGlass = Color3.fromRGB(252, 250, 255),
            HeaderBackground = Color3.fromRGB(238, 233, 250),
            SidebarBackground = Color3.fromRGB(244, 242, 249),
            SidebarItemSelected = Color3.fromRGB(231, 227, 242),
            SidebarItemHover = Color3.fromRGB(238, 235, 246),
            SidebarText = Color3.fromRGB(34, 34, 34),
            SectionBackground = Color3.fromRGB(252, 250, 255),
            ElementBackground = Color3.fromRGB(247, 247, 247),
            ElementHover = Color3.fromRGB(239, 239, 239),
            ElementActive = Color3.fromRGB(226, 226, 226),
            InputBackground = Color3.fromRGB(249, 247, 255),
            PopupBackground = Color3.fromRGB(252, 250, 255),
            Border = Color3.fromRGB(211, 204, 232),
            BorderStrong = Color3.fromRGB(184, 174, 216),
            BorderAccent = Color3.fromRGB(155, 155, 155),
            Divider = Color3.fromRGB(221, 215, 238),
            TextPrimary = Color3.fromRGB(30, 30, 30),
            TextSecondary = Color3.fromRGB(95, 95, 95),
            TextMuted = Color3.fromRGB(150, 142, 180),
            TextOnAccent = Color3.fromRGB(255, 255, 255),
            Accent = Color3.fromRGB(25, 25, 25),
            AccentSoft = Color3.fromRGB(232, 232, 232),
            AccentHover = Color3.fromRGB(65, 65, 65),
            GradientStart = Color3.fromRGB(18, 18, 18),
            GradientEnd = Color3.fromRGB(85, 85, 85),
            ToggleTrackOff = Color3.fromRGB(215, 215, 215),
            ToggleThumb = Color3.fromRGB(255, 255, 255),
            ShadowColor = Color3.fromRGB(130, 118, 168),
            RippleColor = Color3.fromRGB(135, 135, 135),
            Success = Color3.fromRGB(16, 185, 129),
            Warning = Color3.fromRGB(245, 158, 11),
            Error = Color3.fromRGB(239, 68, 68),
            Info = Color3.fromRGB(45, 45, 45),
            WindowTransparency = 0.04,
            GlassTransparency = 0.22,
            ShadowTransparency = 0.84,
        },

        ["Silver Frost"] = {
            Name = "Silver Frost",
            IsDark = false,
            WindowBackground = Color3.fromRGB(246, 248, 252),
            WindowGlass = Color3.fromRGB(255, 255, 255),
            HeaderBackground = Color3.fromRGB(239, 242, 248),
            SidebarBackground = Color3.fromRGB(244, 246, 249),
            SidebarItemSelected = Color3.fromRGB(229, 233, 240),
            SidebarItemHover = Color3.fromRGB(237, 240, 245),
            SidebarText = Color3.fromRGB(34, 34, 34),
            SectionBackground = Color3.fromRGB(255, 255, 255),
            ElementBackground = Color3.fromRGB(247, 247, 247),
            ElementHover = Color3.fromRGB(239, 239, 239),
            ElementActive = Color3.fromRGB(226, 226, 226),
            InputBackground = Color3.fromRGB(250, 251, 255),
            PopupBackground = Color3.fromRGB(255, 255, 255),
            Border = Color3.fromRGB(209, 215, 228),
            BorderStrong = Color3.fromRGB(180, 189, 208),
            BorderAccent = Color3.fromRGB(155, 155, 155),
            Divider = Color3.fromRGB(222, 227, 236),
            TextPrimary = Color3.fromRGB(30, 30, 30),
            TextSecondary = Color3.fromRGB(95, 95, 95),
            TextMuted = Color3.fromRGB(142, 152, 174),
            TextOnAccent = Color3.fromRGB(255, 255, 255),
            Accent = Color3.fromRGB(25, 25, 25),
            AccentSoft = Color3.fromRGB(232, 232, 232),
            AccentHover = Color3.fromRGB(65, 65, 65),
            GradientStart = Color3.fromRGB(18, 18, 18),
            GradientEnd = Color3.fromRGB(85, 85, 85),
            ToggleTrackOff = Color3.fromRGB(215, 215, 215),
            ToggleThumb = Color3.fromRGB(255, 255, 255),
            ShadowColor = Color3.fromRGB(130, 140, 165),
            RippleColor = Color3.fromRGB(135, 135, 135),
            Success = Color3.fromRGB(16, 185, 129),
            Warning = Color3.fromRGB(245, 158, 11),
            Error = Color3.fromRGB(239, 68, 68),
            Info = Color3.fromRGB(45, 45, 45),
            WindowTransparency = 0.04,
            GlassTransparency = 0.24,
            ShadowTransparency = 0.84,
        },

        ["Rose Pearl"] = {
            Name = "Rose Pearl",
            IsDark = false,
            WindowBackground = Color3.fromRGB(253, 249, 251),
            WindowGlass = Color3.fromRGB(255, 255, 255),
            HeaderBackground = Color3.fromRGB(249, 242, 246),
            SidebarBackground = Color3.fromRGB(249, 245, 247),
            SidebarItemSelected = Color3.fromRGB(237, 229, 234),
            SidebarItemHover = Color3.fromRGB(243, 237, 241),
            SidebarText = Color3.fromRGB(38, 30, 35),
            SectionBackground = Color3.fromRGB(255, 255, 255),
            ElementBackground = Color3.fromRGB(247, 247, 247),
            ElementHover = Color3.fromRGB(239, 239, 239),
            ElementActive = Color3.fromRGB(226, 226, 226),
            InputBackground = Color3.fromRGB(254, 251, 253),
            PopupBackground = Color3.fromRGB(255, 255, 255),
            Border = Color3.fromRGB(228, 214, 222),
            BorderStrong = Color3.fromRGB(206, 186, 198),
            BorderAccent = Color3.fromRGB(155, 155, 155),
            Divider = Color3.fromRGB(236, 224, 231),
            TextPrimary = Color3.fromRGB(30, 30, 30),
            TextSecondary = Color3.fromRGB(95, 95, 95),
            TextMuted = Color3.fromRGB(165, 142, 156),
            TextOnAccent = Color3.fromRGB(255, 255, 255),
            Accent = Color3.fromRGB(25, 25, 25),
            AccentSoft = Color3.fromRGB(232, 232, 232),
            AccentHover = Color3.fromRGB(65, 65, 65),
            GradientStart = Color3.fromRGB(18, 18, 18),
            GradientEnd = Color3.fromRGB(85, 85, 85),
            ToggleTrackOff = Color3.fromRGB(215, 215, 215),
            ToggleThumb = Color3.fromRGB(255, 255, 255),
            ShadowColor = Color3.fromRGB(162, 134, 150),
            RippleColor = Color3.fromRGB(135, 135, 135),
            Success = Color3.fromRGB(16, 185, 129),
            Warning = Color3.fromRGB(245, 158, 11),
            Error = Color3.fromRGB(239, 68, 68),
            Info = Color3.fromRGB(45, 45, 45),
            WindowTransparency = 0.04,
            GlassTransparency = 0.25,
            ShadowTransparency = 0.84,
        },

        ["Obsidian Amethyst"] = {
            Name = "Obsidian Amethyst",
            IsDark = true,
            WindowBackground = Color3.fromRGB(18, 17, 26),
            WindowGlass = Color3.fromRGB(26, 24, 38),
            HeaderBackground = Color3.fromRGB(23, 21, 33),
            SidebarBackground = Color3.fromRGB(21, 19, 30),
            SidebarItemSelected = Color3.fromRGB(38, 35, 54),
            SidebarItemHover = Color3.fromRGB(30, 28, 44),
            SidebarText = Color3.fromRGB(236, 234, 246),
            SectionBackground = Color3.fromRGB(26, 24, 37),
            ElementBackground = Color3.fromRGB(38, 38, 38),
            ElementHover = Color3.fromRGB(42, 42, 42),
            ElementActive = Color3.fromRGB(58, 58, 58),
            InputBackground = Color3.fromRGB(22, 20, 32),
            PopupBackground = Color3.fromRGB(28, 26, 40),
            Border = Color3.fromRGB(52, 48, 72),
            BorderStrong = Color3.fromRGB(72, 67, 98),
            BorderAccent = Color3.fromRGB(145, 145, 145),
            Divider = Color3.fromRGB(44, 41, 62),
            TextPrimary = Color3.fromRGB(244, 242, 252),
            TextSecondary = Color3.fromRGB(172, 168, 196),
            TextMuted = Color3.fromRGB(115, 111, 140),
            TextOnAccent = Color3.fromRGB(255, 255, 255),
            Accent = Color3.fromRGB(238, 238, 238),
            AccentSoft = Color3.fromRGB(55, 55, 55),
            AccentHover = Color3.fromRGB(255, 255, 255),
            GradientStart = Color3.fromRGB(245, 245, 245),
            GradientEnd = Color3.fromRGB(155, 155, 155),
            ToggleTrackOff = Color3.fromRGB(75, 75, 75),
            ToggleThumb = Color3.fromRGB(245, 243, 255),
            ShadowColor = Color3.fromRGB(5, 4, 10),
            RippleColor = Color3.fromRGB(190, 190, 190),
            Success = Color3.fromRGB(52, 211, 153),
            Warning = Color3.fromRGB(251, 191, 36),
            Error = Color3.fromRGB(248, 113, 113),
            Info = Color3.fromRGB(225, 225, 225),
            WindowTransparency = 0.04,
            GlassTransparency = 0.35,
            ShadowTransparency = 0.65,
        },
    }

    -- Theme Manager Instance Factory
    function Themes.CreateManager(initialThemeName)
        local manager = {
            CurrentName = "Luxury White",
            Current = nil,
            _bindings = {}, -- { instance = { prop = tokenOrFn } }
            _callbacks = {},
        }

        local startName = initialThemeName and Themes.Registry[initialThemeName] and initialThemeName or "Luxury White"
        manager.CurrentName = startName
        manager.Current = Themes.Registry[startName]

        function manager:Get(token)
            return self.Current[token]
        end

        function manager:RegisterTheme(name, themeTable)
            assert(type(name) == "string" and #name > 0, "[AuraUI] Theme name must be a non-empty string")
            assert(type(themeTable) == "table", "[AuraUI] Theme table must be a table")
            local base = Themes.Registry["Luxury White"]
            local merged = {}
            for k, v in pairs(base) do
                merged[k] = themeTable[k] ~= nil and themeTable[k] or v
            end
            merged.Name = name
            Themes.Registry[name] = merged
            return merged
        end

        function manager:GetThemeNames()
            local names = {}
            for name in pairs(Themes.Registry) do
                table.insert(names, name)
            end
            table.sort(names, function(a, b)
                if a == "Luxury White" then return true end
                if b == "Luxury White" then return false end
                return a < b
            end)
            return names
        end

        -- Bind an Instance's properties to theme tokens (or resolver functions)
        function manager:Bind(instance, propertyMap)
            if not instance then
                return instance
            end
            self._bindings[instance] = self._bindings[instance] or {}
            for prop, tokenOrFn in pairs(propertyMap) do
                self._bindings[instance][prop] = tokenOrFn
                local val = type(tokenOrFn) == "function" and tokenOrFn(self.Current) or self.Current[tokenOrFn]
                if val ~= nil then
                    pcall(function()
                        instance[prop] = val
                    end)
                end
            end
            return instance
        end

        function manager:BindGradient(uiGradient, startToken, endToken)
            startToken = startToken or "GradientStart"
            endToken = endToken or "GradientEnd"
            return self:Bind(uiGradient, {
                Color = function(theme)
                    return ColorSequence.new({
                        ColorSequenceKeypoint.new(0, theme[startToken]),
                        ColorSequenceKeypoint.new(1, theme[endToken]),
                    })
                end,
            })
        end

        function manager:OnThemeChanged(fn)
            table.insert(self._callbacks, fn)
            return function()
                for i, cb in ipairs(self._callbacks) do
                    if cb == fn then
                        table.remove(self._callbacks, i)
                        break
                    end
                end
            end
        end

        function manager:SetTheme(name, animate)
            local target = Themes.Registry[name]
            if not target then
                warn("[AuraUI] Unknown theme: " .. tostring(name))
                return false
            end

            self.CurrentName = name
            self.Current = target
            local shouldTween = animate ~= false

            for instance, propMap in pairs(self._bindings) do
                if not instance or not instance.Parent then
                    -- Prune orphaned instances only if destroyed (Parent == nil can happen briefly on hidden templates; check IsDescendantOf or pcall)
                    local ok = pcall(function()
                        return instance.Name
                    end)
                    if not ok then
                        self._bindings[instance] = nil
                    end
                end
                if self._bindings[instance] then
                    local tweenProps = {}
                    local hasTweenProps = false
                    for prop, tokenOrFn in pairs(propMap) do
                        local val = type(tokenOrFn) == "function" and tokenOrFn(target) or target[tokenOrFn]
                        if val ~= nil then
                            local valType = typeof and typeof(val) or type(val)
                            if shouldTween and instance.Parent and (valType == "Color3" or valType == "number") then
                                tweenProps[prop] = val
                                hasTweenProps = true
                            else
                                pcall(function()
                                    instance[prop] = val
                                end)
                            end
                        end
                    end
                    if hasTweenProps then
                        Animator.Tween(instance, tweenProps, Animator.Presets.Smooth)
                    end
                end
            end

            for _, cb in ipairs(self._callbacks) do
                Services.SafeCall(cb, nil, name, target)
            end
            return true
        end

        function manager:Destroy()
            self._bindings = {}
            self._callbacks = {}
        end

        return manager
    end

    return Themes

end

__AuraModules["UI.Components.Base"] = function()
    --[[
        AuraUI - UI Primitives & Component Base
        Shared styling builders for the Luxury White design system:
        rounded corners, thin silver strokes, soft multi-layer shadows,
        frosted glass sheen, and soft purple gradients.
    ]]

    local Animator = __require("Core.Animator")

    local Base = {}

    function Base.Create(className, props, parent)
        local inst = Instance.new(className)
        if props then
            for k, v in pairs(props) do
                if k ~= "Parent" then
                    inst[k] = v
                end
            end
        end
        if parent then
            inst.Parent = parent
        elseif props and props.Parent then
            inst.Parent = props.Parent
        end
        return inst
    end

    function Base.Corner(parent, radius)
        return Base.Create("UICorner", {
            CornerRadius = typeof(radius) == "UDim" and radius or UDim.new(0, radius or 10),
        }, parent)
    end

    function Base.Padding(parent, top, right, bottom, left)
        local t = top or 8
        local r = right or t
        local b = bottom or t
        local l = left or r
        return Base.Create("UIPadding", {
            PaddingTop = UDim.new(0, t),
            PaddingRight = UDim.new(0, r),
            PaddingBottom = UDim.new(0, b),
            PaddingLeft = UDim.new(0, l),
        }, parent)
    end

    function Base.Stroke(parent, themeManager, colorToken, thickness, transparency)
        local stroke = Base.Create("UIStroke", {
            Thickness = thickness or 1,
            Transparency = transparency or 0,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        }, parent)
        if themeManager then
            themeManager:Bind(stroke, {
                Color = colorToken or "Border",
            })
        end
        return stroke
    end

    function Base.Gradient(parent, themeManager, rotation, startToken, endToken)
        local grad = Base.Create("UIGradient", {
            Rotation = rotation or 135,
        }, parent)
        if themeManager then
            themeManager:BindGradient(grad, startToken or "GradientStart", endToken or "GradientEnd")
        end
        return grad
    end

    function Base.GlassSheen(parent, themeManager, cornerRadius, zIndex)
        local sheen = Base.Create("Frame", {
            Name = "FrostedSheen",
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 0,
            BorderSizePixel = 0,
            ZIndex = zIndex or (parent.ZIndex + 1),
        }, parent)
        Base.Corner(sheen, cornerRadius or 14)

        local grad = Base.Create("UIGradient", {
            Rotation = 125,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.72),
                NumberSequenceKeypoint.new(0.45, 0.94),
                NumberSequenceKeypoint.new(1, 0.88),
            }),
        }, sheen)

        if themeManager then
            themeManager:Bind(sheen, {
                BackgroundColor3 = "WindowGlass",
            })
        end

        return sheen, grad
    end

    -- Asset-free multi-layered soft shadow for crisp elevation at any resolution
    function Base.SoftShadow(parent, themeManager, cornerRadius, baseZIndex)
        local holder = Base.Create("Frame", {
            Name = "AuraShadow",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, 0, 0.5, 4),
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = baseZIndex or math.max(0, parent.ZIndex - 3),
        }, parent)

        local layers = {
            { pad = 10, offset = 2, alphaOffset = 0.02, radius = (cornerRadius or 14) + 3 },
            { pad = 22, offset = 6, alphaOffset = 0.08, radius = (cornerRadius or 14) + 7 },
            { pad = 38, offset = 10, alphaOffset = 0.12, radius = (cornerRadius or 14) + 12 },
        }

        local frames = {}
        for idx, layer in ipairs(layers) do
            local f = Base.Create("Frame", {
                Name = "ShadowLayer" .. idx,
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0.5, 0, 0.5, layer.offset),
                Size = UDim2.new(1, layer.pad, 1, layer.pad),
                BorderSizePixel = 0,
                ZIndex = holder.ZIndex,
            }, holder)
            Base.Corner(f, layer.radius)
            if themeManager then
                themeManager:Bind(f, {
                    BackgroundColor3 = "ShadowColor",
                    BackgroundTransparency = function(theme)
                        return math.clamp((theme.ShadowTransparency or 0.84) + layer.alphaOffset, 0, 0.97)
                    end,
                })
            end
            table.insert(frames, f)
        end

        return holder, frames
    end

    -- Helper to wire standard hover/press background + border animations
    function Base.AttachHover(hitTarget, visualFrame, stroke, themeManager, opts)
        opts = opts or {}
        local isHovered = false
        local isDisabled = function()
            return opts.IsDisabled and opts.IsDisabled()
        end

        local function getRestBg()
            if opts.GetRestColor then
                return opts.GetRestColor()
            end
            return themeManager.Current.ElementBackground
        end

        local function getHoverBg()
            if opts.GetHoverColor then
                return opts.GetHoverColor()
            end
            return themeManager.Current.ElementHover
        end

        local function getRestBorder()
            if opts.GetRestBorder then
                return opts.GetRestBorder()
            end
            return themeManager.Current.Border
        end

        local function getHoverBorder()
            if opts.GetHoverBorder then
                return opts.GetHoverBorder()
            end
            return themeManager.Current.BorderStrong
        end

        hitTarget.MouseEnter:Connect(function()
            if isDisabled() then
                return
            end
            isHovered = true
            Animator.Tween(visualFrame, { BackgroundColor3 = getHoverBg() }, Animator.Presets.Fast)
            if stroke then
                Animator.Tween(stroke, { Color = getHoverBorder() }, Animator.Presets.Fast)
            end
        end)

        hitTarget.MouseLeave:Connect(function()
            isHovered = false
            Animator.Tween(visualFrame, { BackgroundColor3 = getRestBg() }, Animator.Presets.Fast)
            if stroke then
                Animator.Tween(stroke, { Color = getRestBorder() }, Animator.Presets.Fast)
            end
        end)

        return function()
            return isHovered
        end
    end

    -- Standard interactive row container inside a Section
    function Base.CreateRowFrame(section, opts)
        opts = opts or {}
        local themeManager = section.ThemeManager
        local hasDesc = type(opts.Description) == "string" and #opts.Description > 0
        local height = opts.Height or (hasDesc and 56 or 42)

        local row = Base.Create("Frame", {
            Name = opts.Name or "Row",
            Size = UDim2.new(1, 0, 0, height),
            AutomaticSize = opts.AutomaticSize or Enum.AutomaticSize.None,
            BorderSizePixel = 0,
            ClipsDescendants = opts.ClipsDescendants ~= false,
            LayoutOrder = section:NextOrder(),
        }, section.Content)
        Base.Corner(row, 10)
        themeManager:Bind(row, {
            BackgroundColor3 = "ElementBackground",
        })
        local stroke = Base.Stroke(row, themeManager, "Border", 1)

        local titleLabel = nil
        local descLabel = nil

        if opts.Title ~= nil or opts.Name ~= nil then
            local textBlock = Base.Create("Frame", {
                Name = "TextBlock",
                BackgroundTransparency = 1,
                Position = UDim2.fromOffset(14, 0),
                Size = UDim2.new(1, -(opts.RightReserve or 28), 1, 0),
            }, row)

            local list = Base.Create("UIListLayout", {
                FillDirection = Enum.FillDirection.Vertical,
                VerticalAlignment = Enum.VerticalAlignment.Center,
                Padding = UDim.new(0, 2),
            }, textBlock)
            local _ = list

            titleLabel = Base.Create("TextLabel", {
                Name = "Title",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 17),
                Font = Enum.Font.GothamMedium,
                Text = tostring(opts.Title or opts.Name or ""),
                TextSize = 13,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
            }, textBlock)
            themeManager:Bind(titleLabel, { TextColor3 = "TextPrimary" })

            if hasDesc then
                descLabel = Base.Create("TextLabel", {
                    Name = "Description",
                    BackgroundTransparency = 1,
                    Size = UDim2.new(1, 0, 0, 14),
                    Font = Enum.Font.Gotham,
                    Text = opts.Description,
                    TextSize = 11,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                }, textBlock)
                themeManager:Bind(descLabel, { TextColor3 = "TextSecondary" })
            end
        end

        return row, stroke, titleLabel, descLabel
    end

    return Base

end

__AuraModules["UI.Components.Button"] = function()
    --[[
        AuraUI - Button Component
        Luxury White interactive action button with soft lavender hover,
        ripple feedback, optional description & action pill badge, and callback management.
    ]]

    local Services = __require("Core.Services")
    local Animator = __require("Core.Animator")
    local Signals = __require("Core.Signals")
    local Base = __require("UI.Components.Base")

    local Button = {}

    function Button.new(section, opts)
        opts = opts or {}
        local themeManager = section.ThemeManager
        local errorHandler = section.ErrorHandler
        local title = opts.Name or opts.Title or "Button"
        local description = opts.Description or opts.Desc
        local actionText = opts.ActionText or "Run"
        local disabled = opts.Disabled == true

        local signal = Signals.Signal.new(errorHandler)
        if type(opts.Callback) == "function" then
            signal:Connect(opts.Callback)
        end

        local row, stroke, titleLabel, descLabel = Base.CreateRowFrame(section, {
            Name = "Button_" .. tostring(title),
            Title = title,
            Description = description,
            RightReserve = 104,
        })

        local hitBtn = Base.Create("TextButton", {
            Name = "HitArea",
            Text = "",
            AutoButtonColor = false,
            BackgroundTransparency = 1,
            Size = UDim2.fromScale(1, 1),
            ZIndex = row.ZIndex + 2,
        }, row)

        -- Sleek subtle right action chip
        local chip = Base.Create("Frame", {
            Name = "ActionChip",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -12, 0.5, 0),
            Size = UDim2.fromOffset(64, 24),
            BorderSizePixel = 0,
            ZIndex = row.ZIndex + 1,
        }, row)
        Base.Corner(chip, 7)
        themeManager:Bind(chip, { BackgroundColor3 = "AccentSoft" })
        local chipStroke = Base.Stroke(chip, themeManager, "BorderAccent", 1, 0.45)

        local chipLabel = Base.Create("TextLabel", {
            Name = "ChipText",
            BackgroundTransparency = 1,
            Size = UDim2.fromScale(1, 1),
            Font = Enum.Font.GothamSemibold,
            Text = actionText,
            TextSize = 11,
            ZIndex = chip.ZIndex + 1,
        }, chip)
        themeManager:Bind(chipLabel, { TextColor3 = "Accent" })

        Base.AttachHover(hitBtn, row, stroke, themeManager, {
            IsDisabled = function() return disabled end,
            GetHoverBorder = function() return themeManager.Current.BorderAccent end,
        })

        hitBtn.MouseEnter:Connect(function()
            if disabled then return end
            Animator.Tween(chip, { BackgroundColor3 = themeManager.Current.Accent }, Animator.Presets.Fast)
            Animator.Tween(chipLabel, { TextColor3 = themeManager.Current.TextOnAccent }, Animator.Presets.Fast)
            Animator.Tween(chipStroke, { Transparency = 1 }, Animator.Presets.Fast)
        end)

        hitBtn.MouseLeave:Connect(function()
            Animator.Tween(chip, { BackgroundColor3 = themeManager.Current.AccentSoft }, Animator.Presets.Fast)
            Animator.Tween(chipLabel, { TextColor3 = themeManager.Current.Accent }, Animator.Presets.Fast)
            Animator.Tween(chipStroke, { Transparency = 0.45 }, Animator.Presets.Fast)
        end)

        local handle = {
            Type = "Button",
            Frame = row,
        }

        function handle:Fire()
            if disabled then return end
            signal:Fire()
        end

        hitBtn.MouseButton1Click:Connect(function()
            if disabled then return end
            local mouseLoc = Services.UserInputService and Services.UserInputService:GetMouseLocation()
            Animator.Ripple(row, mouseLoc and mouseLoc.X, mouseLoc and mouseLoc.Y, themeManager.Current.RippleColor, 0.78)
            Animator.Tween(chip, { Size = UDim2.fromOffset(58, 22) }, TweenInfo.new(0.08), function()
                Animator.Tween(chip, { Size = UDim2.fromOffset(64, 24) }, Animator.Presets.Spring)
            end)
            handle:Fire()
        end)

        function handle:SetText(newTitle)
            if titleLabel then
                titleLabel.Text = tostring(newTitle)
            end
        end
        handle.SetTitle = handle.SetText

        function handle:SetDescription(newDesc)
            if descLabel then
                descLabel.Text = tostring(newDesc or "")
            end
        end

        function handle:SetActionText(text)
            chipLabel.Text = tostring(text)
        end

        function handle:SetCallback(fn)
            signal:DisconnectAll()
            if type(fn) == "function" then
                signal:Connect(fn)
            end
        end

        function handle:OnClicked(fn)
            return signal:Connect(fn)
        end

        function handle:ClearCallbacks()
            signal:DisconnectAll()
        end

        function handle:SetDisabled(state)
            disabled = state == true
            row.BackgroundTransparency = disabled and 0.45 or 0
            if titleLabel then
                titleLabel.TextTransparency = disabled and 0.45 or 0
            end
        end

        function handle:SetVisible(visible)
            row.Visible = visible == true
        end

        function handle:MatchesQuery(query)
            if query == "" then return true end
            local q = string.lower(query)
            local t = titleLabel and string.lower(titleLabel.Text) or ""
            local d = descLabel and string.lower(descLabel.Text) or ""
            return string.find(t, q, 1, true) ~= nil or string.find(d, q, 1, true) ~= nil
        end

        function handle:Destroy()
            signal:Destroy()
            if row and row.Parent then
                row:Destroy()
            end
        end

        section:_registerComponent(handle)
        return handle
    end

    return Button

end

__AuraModules["UI.Components.ColorPicker"] = function()
    --[[
        AuraUI - ColorPicker Component
        Full native HSV ColorPicker (no external image dependencies) with
        2D Saturation/Value pad, rainbow Hue bar, live Hex input, RGB readout,
        curated preset swatches, smooth expand/collapse, and Config Flag persistence.
    ]]

    local Services = __require("Core.Services")
    local Animator = __require("Core.Animator")
    local Signals = __require("Core.Signals")
    local Base = __require("UI.Components.Base")

    local UserInputService = Services.UserInputService

    local ColorPicker = {}

    local PRESETS = {
        Color3.fromRGB(139, 92, 246),
        Color3.fromRGB(192, 132, 252),
        Color3.fromRGB(99, 102, 241),
        Color3.fromRGB(236, 72, 153),
        Color3.fromRGB(16, 185, 129),
        Color3.fromRGB(245, 158, 11),
        Color3.fromRGB(239, 68, 68),
        Color3.fromRGB(255, 255, 255),
    }

    local function colorToHex(c)
        return string.format("#%02X%02X%02X",
            math.floor(c.R * 255 + 0.5),
            math.floor(c.G * 255 + 0.5),
            math.floor(c.B * 255 + 0.5)
        )
    end

    local function hexToColor(hex)
        local clean = tostring(hex):gsub("#", ""):gsub("%s+", "")
        if #clean == 6 then
            local r = tonumber(clean:sub(1, 2), 16)
            local g = tonumber(clean:sub(3, 4), 16)
            local b = tonumber(clean:sub(5, 6), 16)
            if r and g and b then
                return Color3.fromRGB(r, g, b)
            end
        end
        return nil
    end

    function ColorPicker.new(section, opts)
        opts = opts or {}
        local themeManager = section.ThemeManager
        local errorHandler = section.ErrorHandler
        local config = section.Config

        local title = opts.Name or opts.Title or "Color Picker"
        local description = opts.Description or opts.Desc
        local currentColor = opts.Default or Color3.fromRGB(139, 92, 246)
        local flag = opts.Flag
        local disabled = opts.Disabled == true
        local isOpen = false

        local h, s, v = currentColor:ToHSV()

        local signal = Signals.Signal.new(errorHandler)
        if type(opts.Callback) == "function" then
            signal:Connect(opts.Callback)
        end

        local container = Base.Create("Frame", {
            Name = "ColorPicker_" .. tostring(title),
            Size = UDim2.new(1, 0, 0, 44),
            BorderSizePixel = 0,
            ClipsDescendants = true,
            LayoutOrder = section:NextOrder(),
        }, section.Content)
        Base.Corner(container, 10)
        themeManager:Bind(container, { BackgroundColor3 = "ElementBackground" })
        local stroke = Base.Stroke(container, themeManager, "Border", 1)

        local headerBtn = Base.Create("TextButton", {
            Name = "Header",
            Text = "",
            AutoButtonColor = false,
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 44),
            ZIndex = container.ZIndex + 2,
        }, container)

        local titleLabel = Base.Create("TextLabel", {
            Name = "Title",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(14, 0),
            Size = UDim2.new(1, -135, 1, 0),
            Font = Enum.Font.GothamMedium,
            Text = tostring(title),
            TextSize = 13,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, headerBtn)
        themeManager:Bind(titleLabel, { TextColor3 = "TextPrimary" })

        local hexBadge = Base.Create("TextLabel", {
            Name = "HexBadge",
            BackgroundTransparency = 1,
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -56, 0.5, 0),
            Size = UDim2.fromOffset(66, 20),
            Font = Enum.Font.GothamSemibold,
            Text = colorToHex(currentColor),
            TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Right,
        }, headerBtn)
        themeManager:Bind(hexBadge, { TextColor3 = "TextSecondary" })

        local swatch = Base.Create("Frame", {
            Name = "Swatch",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -14, 0.5, 0),
            Size = UDim2.fromOffset(32, 20),
            BackgroundColor3 = currentColor,
            BorderSizePixel = 0,
        }, headerBtn)
        Base.Corner(swatch, 6)
        Base.Stroke(swatch, themeManager, "BorderStrong", 1)

        -- Expandable picker panel
        local body = Base.Create("Frame", {
            Name = "PickerBody",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(12, 44),
            Size = UDim2.new(1, -24, 0, 176),
        }, container)

        local divider = Base.Create("Frame", {
            Name = "Divider",
            Size = UDim2.new(1, 0, 0, 1),
            BorderSizePixel = 0,
        }, body)
        themeManager:Bind(divider, { BackgroundColor3 = "Divider" })

        -- 2D Saturation / Value Canvas
        local svPad = Base.Create("TextButton", {
            Name = "SVPad",
            Text = "",
            AutoButtonColor = false,
            Position = UDim2.fromOffset(0, 10),
            Size = UDim2.new(1, -34, 0, 110),
            BackgroundColor3 = Color3.fromHSV(h, 1, 1),
            BorderSizePixel = 0,
            ClipsDescendants = true,
        }, body)
        Base.Corner(svPad, 8)
        Base.Stroke(svPad, themeManager, "Border", 1)

        local satLayer = Base.Create("Frame", {
            Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
        }, svPad)
        Base.Create("UIGradient", {
            Rotation = 0,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0),
                NumberSequenceKeypoint.new(1, 1),
            }),
        }, satLayer)

        local valLayer = Base.Create("Frame", {
            Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = Color3.new(0, 0, 0),
            BorderSizePixel = 0,
            ZIndex = satLayer.ZIndex + 1,
        }, svPad)
        Base.Create("UIGradient", {
            Rotation = 90,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1),
                NumberSequenceKeypoint.new(1, 0),
            }),
        }, valLayer)

        local svCursor = Base.Create("Frame", {
            Name = "Cursor",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(s, 1 - v),
            Size = UDim2.fromOffset(12, 12),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BackgroundTransparency = 0.1,
            BorderSizePixel = 0,
            ZIndex = valLayer.ZIndex + 2,
        }, svPad)
        Base.Corner(svCursor, 99)
        Base.Create("UIStroke", {
            Thickness = 2,
            Color = Color3.fromRGB(30, 27, 46),
        }, svCursor)

        -- Vertical Hue Bar
        local hueBar = Base.Create("TextButton", {
            Name = "HueBar",
            Text = "",
            AutoButtonColor = false,
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, 0, 0, 10),
            Size = UDim2.fromOffset(22, 110),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
        }, body)
        Base.Corner(hueBar, 8)
        Base.Stroke(hueBar, themeManager, "Border", 1)
        Base.Create("UIGradient", {
            Rotation = 90,
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0.00, Color3.fromRGB(255, 0, 0)),
                ColorSequenceKeypoint.new(0.17, Color3.fromRGB(255, 255, 0)),
                ColorSequenceKeypoint.new(0.33, Color3.fromRGB(0, 255, 0)),
                ColorSequenceKeypoint.new(0.50, Color3.fromRGB(0, 255, 255)),
                ColorSequenceKeypoint.new(0.67, Color3.fromRGB(0, 0, 255)),
                ColorSequenceKeypoint.new(0.83, Color3.fromRGB(255, 0, 255)),
                ColorSequenceKeypoint.new(1.00, Color3.fromRGB(255, 0, 0)),
            }),
        }, hueBar)

        local hueCursor = Base.Create("Frame", {
            Name = "HueCursor",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, h),
            Size = UDim2.new(1, 4, 0, 6),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
            ZIndex = hueBar.ZIndex + 2,
        }, hueBar)
        Base.Corner(hueCursor, 99)
        Base.Create("UIStroke", {
            Thickness = 1.5,
            Color = Color3.fromRGB(30, 27, 46),
        }, hueCursor)

        -- Bottom row: Hex input + Preset Swatches
        local bottomRow = Base.Create("Frame", {
            Name = "BottomRow",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(0, 130),
            Size = UDim2.new(1, 0, 0, 32),
        }, body)

        local hexInput = Base.Create("TextBox", {
            Name = "HexInput",
            Size = UDim2.fromOffset(88, 28),
            Font = Enum.Font.GothamSemibold,
            Text = colorToHex(currentColor),
            PlaceholderText = "#8B5CF6",
            TextSize = 11,
            ClearTextOnFocus = false,
            BorderSizePixel = 0,
        }, bottomRow)
        Base.Corner(hexInput, 7)
        themeManager:Bind(hexInput, {
            BackgroundColor3 = "InputBackground",
            TextColor3 = "TextPrimary",
            PlaceholderColor3 = "TextMuted",
        })
        Base.Stroke(hexInput, themeManager, "Border", 1)

        local presetRow = Base.Create("Frame", {
            Name = "Presets",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(98, 2),
            Size = UDim2.new(1, -98, 0, 24),
        }, bottomRow)

        Base.Create("UIListLayout", {
            FillDirection = Enum.FillDirection.Horizontal,
            HorizontalAlignment = Enum.HorizontalAlignment.Right,
            VerticalAlignment = Enum.VerticalAlignment.Center,
            Padding = UDim.new(0, 6),
        }, presetRow)

        local handle = {
            Type = "ColorPicker",
            Frame = container,
            Flag = flag,
        }

        local function syncVisuals()
            currentColor = Color3.fromHSV(h, s, v)
            swatch.BackgroundColor3 = currentColor
            svPad.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
            svCursor.Position = UDim2.fromScale(s, 1 - v)
            hueCursor.Position = UDim2.fromScale(0.5, h)
            local hex = colorToHex(currentColor)
            hexBadge.Text = hex
            hexInput.Text = hex
        end

        for idx, presetColor in ipairs(PRESETS) do
            local pBtn = Base.Create("TextButton", {
                Name = "Preset_" .. idx,
                Text = "",
                AutoButtonColor = false,
                Size = UDim2.fromOffset(18, 18),
                BackgroundColor3 = presetColor,
                BorderSizePixel = 0,
                LayoutOrder = idx,
            }, presetRow)
            Base.Corner(pBtn, 99)
            Base.Stroke(pBtn, themeManager, "BorderStrong", 1)
            pBtn.MouseButton1Click:Connect(function()
                if disabled then return end
                handle:Set(presetColor)
            end)
        end

        local draggingSV = false
        local draggingHue = false
        local conns = {}

        local function applySV(posX, posY)
            local absPos = svPad.AbsolutePosition
            local absSize = svPad.AbsoluteSize
            s = math.clamp((posX - absPos.X) / math.max(1, absSize.X), 0, 1)
            v = 1 - math.clamp((posY - absPos.Y) / math.max(1, absSize.Y), 0, 1)
            syncVisuals()
            signal:Fire(currentColor)
        end

        local function applyHue(posY)
            local absPos = hueBar.AbsolutePosition
            local absSize = hueBar.AbsoluteSize
            h = math.clamp((posY - absPos.Y) / math.max(1, absSize.Y), 0, 1)
            syncVisuals()
            signal:Fire(currentColor)
        end

        svPad.MouseButton1Down:Connect(function(x, y)
            if disabled then return end
            draggingSV = true
            applySV(x, y)
        end)

        hueBar.MouseButton1Down:Connect(function(_, y)
            if disabled then return end
            draggingHue = true
            applyHue(y)
        end)

        if UserInputService then
            table.insert(conns, UserInputService.InputChanged:Connect(function(input)
                if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
                    if draggingSV then
                        applySV(input.Position.X, input.Position.Y)
                    elseif draggingHue then
                        applyHue(input.Position.Y)
                    end
                end
            end))

            table.insert(conns, UserInputService.InputEnded:Connect(function(input)
                if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                    draggingSV = false
                    draggingHue = false
                end
            end))
        end

        hexInput.FocusLost:Connect(function()
            local parsed = hexToColor(hexInput.Text)
            if parsed then
                handle:Set(parsed)
            else
                hexInput.Text = colorToHex(currentColor)
            end
        end)

        local function setOpen(openState)
            isOpen = openState == true
            local targetH = isOpen and 216 or 44
            Animator.Tween(container, { Size = UDim2.new(1, 0, 0, targetH) }, Animator.Presets.Snappy)
            Animator.Tween(stroke, {
                Color = isOpen and themeManager.Current.BorderAccent or themeManager.Current.Border,
            }, Animator.Presets.Fast)
        end

        headerBtn.MouseButton1Click:Connect(function()
            if disabled then return end
            setOpen(not isOpen)
        end)

        Base.AttachHover(headerBtn, container, stroke, themeManager, {
            IsDisabled = function() return disabled end,
            GetHoverBorder = function()
                return isOpen and themeManager.Current.BorderAccent or themeManager.Current.BorderStrong
            end,
            GetRestBorder = function()
                return isOpen and themeManager.Current.BorderAccent or themeManager.Current.Border
            end,
        })

        function handle:Get()
            return currentColor
        end

        function handle:Set(newColor, silent)
            if typeof and typeof(newColor) == "Color3" then
                currentColor = newColor
                h, s, v = currentColor:ToHSV()
                syncVisuals()
                if not silent then
                    signal:Fire(currentColor)
                end
            end
        end

        function handle:SetText(newTitle)
            titleLabel.Text = tostring(newTitle)
        end
        handle.SetTitle = handle.SetText

        function handle:SetCallback(fn)
            signal:DisconnectAll()
            if type(fn) == "function" then signal:Connect(fn) end
        end

        function handle:OnChanged(fn)
            return signal:Connect(fn)
        end

        function handle:ClearCallbacks()
            signal:DisconnectAll()
        end

        function handle:SetDisabled(state)
            disabled = state == true
            if disabled and isOpen then setOpen(false) end
            container.BackgroundTransparency = disabled and 0.45 or 0
        end

        function handle:SetVisible(visible)
            container.Visible = visible == true
        end

        function handle:MatchesQuery(query)
            if query == "" then return true end
            local q = string.lower(query)
            local t = string.lower(titleLabel.Text)
            local d = description and string.lower(description) or ""
            return string.find(t, q, 1, true) ~= nil or string.find(d, q, 1, true) ~= nil
        end

        function handle:Destroy()
            for _, c in ipairs(conns) do
                if c and c.Connected then c:Disconnect() end
            end
            if flag and config then config:UnregisterFlag(flag) end
            signal:Destroy()
            if container and container.Parent then container:Destroy() end
        end

        if flag and config then
            config:RegisterFlag(flag, handle)
        end
        section:_registerComponent(handle)
        return handle
    end

    return ColorPicker

end

__AuraModules["UI.Components.Divider"] = function()
    --[[
        AuraUI - Divider Component
        Minimalist silver hairline divider with optional centered label.
    ]]

    local Base = __require("UI.Components.Base")

    local Divider = {}

    function Divider.new(section, opts)
        if type(opts) == "string" then
            opts = { Text = opts }
        end
        opts = opts or {}
        local themeManager = section.ThemeManager
        local text = opts.Text or opts.Name

        local holder = Base.Create("Frame", {
            Name = "Divider",
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, text and #tostring(text) > 0 and 18 or 10),
            LayoutOrder = section:NextOrder(),
        }, section.Content)

        local label = nil
        if text and #tostring(text) > 0 then
            local leftLine = Base.Create("Frame", {
                AnchorPoint = Vector2.new(0, 0.5),
                Position = UDim2.new(0, 0, 0.5, 0),
                Size = UDim2.new(0.5, -48, 0, 1),
                BorderSizePixel = 0,
            }, holder)
            themeManager:Bind(leftLine, { BackgroundColor3 = "Divider" })

            local rightLine = Base.Create("Frame", {
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, 0, 0.5, 0),
                Size = UDim2.new(0.5, -48, 0, 1),
                BorderSizePixel = 0,
            }, holder)
            themeManager:Bind(rightLine, { BackgroundColor3 = "Divider" })

            label = Base.Create("TextLabel", {
                BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromOffset(86, 16),
                Font = Enum.Font.GothamSemibold,
                Text = string.upper(tostring(text)),
                TextSize = 10,
                TextTruncate = Enum.TextTruncate.AtEnd,
            }, holder)
            themeManager:Bind(label, { TextColor3 = "TextMuted" })
        else
            local line = Base.Create("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.new(1, 0, 0, 1),
                BorderSizePixel = 0,
            }, holder)
            themeManager:Bind(line, { BackgroundColor3 = "Divider" })
        end

        local handle = {
            Type = "Divider",
            Frame = holder,
        }

        function handle:SetText(newText)
            if label then
                label.Text = string.upper(tostring(newText or ""))
            end
        end

        function handle:SetVisible(visible)
            holder.Visible = visible == true
        end

        function handle:MatchesQuery(query)
            if query == "" then return false end
            if label then
                return string.find(string.lower(label.Text), string.lower(query), 1, true) ~= nil
            end
            return false
        end

        function handle:Destroy()
            if holder and holder.Parent then holder:Destroy() end
        end

        section:_registerComponent(handle)
        return handle
    end

    return Divider

end

__AuraModules["UI.Components.Dropdown"] = function()
    --[[
        AuraUI - Dropdown Component
        Smoothly expanding single-select dropdown with optional internal search filter,
        active lavender highlight, rotating chevron, Refresh support, and Config Flag persistence.
    ]]

    local Animator = __require("Core.Animator")
    local Signals = __require("Core.Signals")
    local Icons = __require("Core.Icons")
    local Base = __require("UI.Components.Base")

    local Dropdown = {}

    function Dropdown.new(section, opts)
        opts = opts or {}
        local themeManager = section.ThemeManager
        local errorHandler = section.ErrorHandler
        local config = section.Config

        local title = opts.Name or opts.Title or "Dropdown"
        local options = opts.Options or opts.Items or {}
        local selected = opts.Default
        if selected == nil and #options > 0 and opts.AllowNone ~= true then
            selected = options[1]
        end
        local allowNone = opts.AllowNone == true
        local searchable = opts.Searchable == true or #options > 6
        local flag = opts.Flag
        local disabled = opts.Disabled == true
        local isOpen = false

        local signal = Signals.Signal.new(errorHandler)
        if type(opts.Callback) == "function" then
            signal:Connect(opts.Callback)
        end

        local container = Base.Create("Frame", {
            Name = "Dropdown_" .. tostring(title),
            Size = UDim2.new(1, 0, 0, 44),
            AutomaticSize = Enum.AutomaticSize.None,
            BorderSizePixel = 0,
            ClipsDescendants = true,
            LayoutOrder = section:NextOrder(),
        }, section.Content)
        Base.Corner(container, 10)
        themeManager:Bind(container, { BackgroundColor3 = "ElementBackground" })
        local stroke = Base.Stroke(container, themeManager, "Border", 1)

        local headerBtn = Base.Create("TextButton", {
            Name = "Header",
            Text = "",
            AutoButtonColor = false,
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 44),
            ZIndex = container.ZIndex + 2,
        }, container)

        local titleLabel = Base.Create("TextLabel", {
            Name = "Title",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(14, 0),
            Size = UDim2.new(0.48, -14, 1, 0),
            Font = Enum.Font.GothamMedium,
            Text = tostring(title),
            TextSize = 13,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, headerBtn)
        themeManager:Bind(titleLabel, { TextColor3 = "TextPrimary" })

        local valuePill = Base.Create("Frame", {
            Name = "ValuePill",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -36, 0.5, 0),
            Size = UDim2.new(0.45, -16, 0, 26),
            BorderSizePixel = 0,
        }, headerBtn)
        Base.Corner(valuePill, 7)
        themeManager:Bind(valuePill, { BackgroundColor3 = "InputBackground" })
        Base.Stroke(valuePill, themeManager, "Border", 1)

        local valueLabel = Base.Create("TextLabel", {
            Name = "ValueText",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(8, 0),
            Size = UDim2.new(1, -16, 1, 0),
            Font = Enum.Font.GothamSemibold,
            Text = selected ~= nil and tostring(selected) or "Select...",
            TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Right,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, valuePill)
        themeManager:Bind(valueLabel, {
            TextColor3 = function(t)
                return selected ~= nil and t.Accent or t.TextMuted
            end,
        })

        local chevronHolder = Base.Create("Frame", {
            Name = "Chevron",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -12, 0.5, 0),
            Size = UDim2.fromOffset(16, 16),
            BackgroundTransparency = 1,
        }, headerBtn)
        local _, chevronParts = Icons.CreateProcedural("chevron-down", chevronHolder, themeManager.Current.TextSecondary, 12)
        for _, part in ipairs(chevronParts) do
            themeManager:Bind(part, { BackgroundColor3 = "TextSecondary" })
        end

        -- Expanded body
        local body = Base.Create("Frame", {
            Name = "DropdownBody",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(10, 44),
            Size = UDim2.new(1, -20, 0, 0),
        }, container)

        local divider = Base.Create("Frame", {
            Name = "Divider",
            Size = UDim2.new(1, 0, 0, 1),
            BorderSizePixel = 0,
        }, body)
        themeManager:Bind(divider, { BackgroundColor3 = "Divider" })

        local searchInput = nil
        local listTopOffset = 8

        if searchable then
            searchInput = Base.Create("TextBox", {
                Name = "SearchFilter",
                Position = UDim2.fromOffset(0, 8),
                Size = UDim2.new(1, 0, 0, 28),
                Font = Enum.Font.Gotham,
                PlaceholderText = "Filter options...",
                Text = "",
                TextSize = 12,
                ClearTextOnFocus = false,
                BorderSizePixel = 0,
            }, body)
            Base.Corner(searchInput, 7)
            Base.Padding(searchInput, 0, 10, 0, 10)
            themeManager:Bind(searchInput, {
                BackgroundColor3 = "InputBackground",
                TextColor3 = "TextPrimary",
                PlaceholderColor3 = "TextMuted",
            })
            Base.Stroke(searchInput, themeManager, "Border", 1)
            listTopOffset = 42
        end

        local scroll = Base.Create("ScrollingFrame", {
            Name = "OptionList",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(0, listTopOffset),
            Size = UDim2.new(1, 0, 0, 140),
            ScrollBarThickness = 3,
            CanvasSize = UDim2.fromScale(0, 0),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            BorderSizePixel = 0,
        }, body)
        themeManager:Bind(scroll, { ScrollBarImageColor3 = "BorderStrong" })

        local listLayout = Base.Create("UIListLayout", {
            FillDirection = Enum.FillDirection.Vertical,
            Padding = UDim.new(0, 4),
            SortOrder = Enum.SortOrder.LayoutOrder,
        }, scroll)

        local optionButtons = {}

        local function getTargetHeight()
            if not isOpen then
                return 44
            end
            local contentH = listLayout.AbsoluteContentSize.Y
            local visibleListH = math.clamp(contentH, 32, 168)
            scroll.Size = UDim2.new(1, 0, 0, visibleListH)
            return 44 + listTopOffset + visibleListH + 10
        end

        local function updateSelectionVisuals()
            valueLabel.Text = selected ~= nil and tostring(selected) or "Select..."
            valueLabel.TextColor3 = selected ~= nil and themeManager.Current.Accent or themeManager.Current.TextMuted
            for _, item in ipairs(optionButtons) do
                local isSel = item.Value == selected
                Animator.Tween(item.Button, {
                    BackgroundColor3 = isSel and themeManager.Current.AccentSoft or themeManager.Current.SectionBackground,
                }, Animator.Presets.Fast)
                Animator.Tween(item.Label, {
                    TextColor3 = isSel and themeManager.Current.Accent or themeManager.Current.TextPrimary,
                }, Animator.Presets.Fast)
                item.CheckMark.Visible = isSel
            end
        end

        local function setOpen(openState)
            isOpen = openState == true
            local targetH = getTargetHeight()
            body.Size = UDim2.new(1, -20, 0, math.max(0, targetH - 44))
            Animator.Tween(container, { Size = UDim2.new(1, 0, 0, targetH) }, Animator.Presets.Snappy)
            Animator.Tween(chevronHolder, { Rotation = isOpen and 180 or 0 }, Animator.Presets.Snappy)
            Animator.Tween(stroke, {
                Color = isOpen and themeManager.Current.BorderAccent or themeManager.Current.Border,
            }, Animator.Presets.Fast)
        end

        local handle = {
            Type = "Dropdown",
            Frame = container,
            Flag = flag,
        }

        local function rebuildOptions()
            for _, item in ipairs(optionButtons) do
                if item.Button and item.Button.Parent then
                    item.Button:Destroy()
                end
            end
            optionButtons = {}

            local filterText = searchInput and string.lower(searchInput.Text) or ""

            for idx, optVal in ipairs(options) do
                local optStr = tostring(optVal)
                local visible = filterText == "" or string.find(string.lower(optStr), filterText, 1, true) ~= nil

                local optBtn = Base.Create("TextButton", {
                    Name = "Opt_" .. optStr,
                    Text = "",
                    AutoButtonColor = false,
                    Size = UDim2.new(1, -4, 0, 30),
                    BorderSizePixel = 0,
                    Visible = visible,
                    LayoutOrder = idx,
                }, scroll)
                Base.Corner(optBtn, 7)

                local isSel = (optVal == selected)
                themeManager:Bind(optBtn, {
                    BackgroundColor3 = function(t)
                        return optVal == selected and t.AccentSoft or t.SectionBackground
                    end,
                })

                local optLabel = Base.Create("TextLabel", {
                    Name = "Label",
                    BackgroundTransparency = 1,
                    Position = UDim2.fromOffset(10, 0),
                    Size = UDim2.new(1, -34, 1, 0),
                    Font = isSel and Enum.Font.GothamSemibold or Enum.Font.Gotham,
                    Text = optStr,
                    TextSize = 12,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                }, optBtn)
                themeManager:Bind(optLabel, {
                    TextColor3 = function(t)
                        return optVal == selected and t.Accent or t.TextPrimary
                    end,
                })

                local checkMark = Base.Create("Frame", {
                    Name = "Check",
                    AnchorPoint = Vector2.new(1, 0.5),
                    Position = UDim2.new(1, -10, 0.5, 0),
                    Size = UDim2.fromOffset(14, 14),
                    BackgroundTransparency = 1,
                    Visible = isSel,
                }, optBtn)
                local _, checkParts = Icons.CreateProcedural("check", checkMark, themeManager.Current.Accent, 11)
                for _, p in ipairs(checkParts) do
                    themeManager:Bind(p, { BackgroundColor3 = "Accent" })
                end

                optBtn.MouseEnter:Connect(function()
                    if optVal ~= selected then
                        Animator.Tween(optBtn, { BackgroundColor3 = themeManager.Current.ElementHover }, Animator.Presets.Fast)
                    end
                end)
                optBtn.MouseLeave:Connect(function()
                    Animator.Tween(optBtn, {
                        BackgroundColor3 = optVal == selected and themeManager.Current.AccentSoft or themeManager.Current.SectionBackground,
                    }, Animator.Presets.Fast)
                end)

                optBtn.MouseButton1Click:Connect(function()
                    if disabled then return end
                    if allowNone and selected == optVal then
                        handle:Set(nil)
                    else
                        handle:Set(optVal)
                    end
                    setOpen(false)
                end)

                table.insert(optionButtons, {
                    Value = optVal,
                    Button = optBtn,
                    Label = optLabel,
                    CheckMark = checkMark,
                })
            end

            if isOpen then
                setOpen(true)
            end
        end

        if searchInput then
            searchInput:GetPropertyChangedSignal("Text"):Connect(function()
                local q = string.lower(searchInput.Text)
                for _, item in ipairs(optionButtons) do
                    item.Button.Visible = q == "" or string.find(string.lower(tostring(item.Value)), q, 1, true) ~= nil
                end
                if isOpen then
                    setOpen(true)
                end
            end)
        end

        headerBtn.MouseButton1Click:Connect(function()
            if disabled then return end
            setOpen(not isOpen)
        end)

        Base.AttachHover(headerBtn, container, stroke, themeManager, {
            IsDisabled = function() return disabled end,
            GetHoverBorder = function()
                return isOpen and themeManager.Current.BorderAccent or themeManager.Current.BorderStrong
            end,
            GetRestBorder = function()
                return isOpen and themeManager.Current.BorderAccent or themeManager.Current.Border
            end,
        })

        rebuildOptions()

        function handle:Get()
            return selected
        end

        function handle:Set(val, silent)
            selected = val
            updateSelectionVisuals()
            if not silent then
                signal:Fire(selected)
            end
        end

        function handle:Refresh(newOptions, keepSelection)
            options = newOptions or {}
            if not keepSelection then
                selected = (#options > 0 and not allowNone) and options[1] or nil
            end
            rebuildOptions()
            updateSelectionVisuals()
        end

        function handle:SetText(newTitle)
            titleLabel.Text = tostring(newTitle)
        end
        handle.SetTitle = handle.SetText

        function handle:SetCallback(fn)
            signal:DisconnectAll()
            if type(fn) == "function" then signal:Connect(fn) end
        end

        function handle:OnChanged(fn)
            return signal:Connect(fn)
        end

        function handle:ClearCallbacks()
            signal:DisconnectAll()
        end

        function handle:SetDisabled(state)
            disabled = state == true
            if disabled and isOpen then setOpen(false) end
            container.BackgroundTransparency = disabled and 0.45 or 0
        end

        function handle:SetVisible(visible)
            container.Visible = visible == true
        end

        function handle:MatchesQuery(query)
            if query == "" then return true end
            local q = string.lower(query)
            if string.find(string.lower(titleLabel.Text), q, 1, true) then
                return true
            end
            for _, optVal in ipairs(options) do
                if string.find(string.lower(tostring(optVal)), q, 1, true) then
                    return true
                end
            end
            return false
        end

        function handle:Destroy()
            if flag and config then config:UnregisterFlag(flag) end
            signal:Destroy()
            if container and container.Parent then container:Destroy() end
        end

        if flag and config then
            config:RegisterFlag(flag, handle)
        end
        section:_registerComponent(handle)
        return handle
    end

    return Dropdown

end

__AuraModules["UI.Components.Keybind"] = function()
    --[[
        AuraUI - Keybind Component
        Custom keycap picker integrated with KeybindManager.
        Supports Toggle, Hold, and Always modes, Escape/Backspace to clear,
        Config Flag persistence, and live state updates.
    ]]

    local Services = __require("Core.Services")
    local Animator = __require("Core.Animator")
    local Signals = __require("Core.Signals")
    local KeybindManager = __require("Core.KeybindManager")
    local Base = __require("UI.Components.Base")

    local UserInputService = Services.UserInputService

    local Keybind = {}

    function Keybind.new(section, opts)
        opts = opts or {}
        local themeManager = section.ThemeManager
        local errorHandler = section.ErrorHandler
        local keybindManager = section.KeybindManager
        local config = section.Config

        local title = opts.Name or opts.Title or "Keybind"
        local description = opts.Description or opts.Desc
        local mode = opts.Mode or "Toggle" -- Toggle | Hold | Always
        local currentKey = opts.Default
        if type(currentKey) == "string" and Enum.KeyCode[currentKey] then
            currentKey = Enum.KeyCode[currentKey]
        end
        local flag = opts.Flag
        local disabled = opts.Disabled == true
        local listening = false

        local triggerSignal = Signals.Signal.new(errorHandler)
        local changedSignal = Signals.Signal.new(errorHandler)
        if type(opts.Callback) == "function" then
            triggerSignal:Connect(opts.Callback)
        end
        if type(opts.ChangedCallback) == "function" then
            changedSignal:Connect(opts.ChangedCallback)
        end

        local row, stroke, titleLabel, descLabel = Base.CreateRowFrame(section, {
            Name = "Keybind_" .. tostring(title),
            Title = title,
            Description = description,
            RightReserve = 124,
        })

        local keyBtn = Base.Create("TextButton", {
            Name = "KeyCap",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -12, 0.5, 0),
            Size = UDim2.fromOffset(92, 26),
            Font = Enum.Font.GothamSemibold,
            Text = KeybindManager.FormatKey(currentKey),
            TextSize = 11,
            AutoButtonColor = false,
            BorderSizePixel = 0,
        }, row)
        Base.Corner(keyBtn, 7)
        themeManager:Bind(keyBtn, {
            BackgroundColor3 = "InputBackground",
            TextColor3 = function(t)
                return currentKey and t.Accent or t.TextMuted
            end,
        })
        local keyStroke = Base.Stroke(keyBtn, themeManager, "Border", 1)

        local bindId = nil
        if keybindManager then
            bindId = keybindManager:Register({
                Key = currentKey,
                Mode = mode,
                Disabled = disabled,
                AllowGameProcessed = opts.AllowGameProcessed == true,
                OnChanged = function(active, key)
                    triggerSignal:Fire(active, key)
                end,
            })
        end

        local handle = {
            Type = "Keybind",
            Frame = row,
            Flag = flag,
        }

        local function updateKeyDisplay()
            if listening then
                keyBtn.Text = "..."
                Animator.Tween(keyStroke, { Color = themeManager.Current.BorderAccent }, Animator.Presets.Fast)
                Animator.Tween(keyBtn, { BackgroundColor3 = themeManager.Current.AccentSoft }, Animator.Presets.Fast)
            else
                keyBtn.Text = KeybindManager.FormatKey(currentKey)
                keyBtn.TextColor3 = currentKey and themeManager.Current.Accent or themeManager.Current.TextMuted
                Animator.Tween(keyStroke, { Color = themeManager.Current.Border }, Animator.Presets.Fast)
                Animator.Tween(keyBtn, { BackgroundColor3 = themeManager.Current.InputBackground }, Animator.Presets.Fast)
            end
        end

        local captureConn = nil
        local function stopListening()
            listening = false
            if keybindManager then
                keybindManager:SetCapturing(false)
            end
            if captureConn and captureConn.Connected then
                captureConn:Disconnect()
                captureConn = nil
            end
            updateKeyDisplay()
        end

        keyBtn.MouseButton1Click:Connect(function()
            if disabled then return end
            if listening then
                stopListening()
                return
            end

            listening = true
            if keybindManager then
                keybindManager:SetCapturing(true)
            end
            updateKeyDisplay()

            if UserInputService then
                captureConn = UserInputService.InputBegan:Connect(function(input)
                    if not listening then return end
                    local newKey = nil

                    if input.UserInputType == Enum.UserInputType.Keyboard then
                        if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Backspace then
                            handle:Set(nil)
                            stopListening()
                            return
                        elseif not KeybindManager.BlacklistedKeys[input.KeyCode] then
                            newKey = input.KeyCode
                        end
                    elseif input.UserInputType == Enum.UserInputType.MouseButton2 or input.UserInputType == Enum.UserInputType.MouseButton3 then
                        newKey = input.UserInputType
                    end

                    if newKey then
                        handle:Set(newKey)
                        stopListening()
                    end
                end)
            end
        end)

        Base.AttachHover(row, row, stroke, themeManager, {
            IsDisabled = function() return disabled end,
        })

        function handle:Get()
            return currentKey
        end

        function handle:Set(newKey, silent)
            if type(newKey) == "string" then
                if Enum.KeyCode[newKey] then
                    newKey = Enum.KeyCode[newKey]
                elseif Enum.UserInputType[newKey] then
                    newKey = Enum.UserInputType[newKey]
                elseif newKey == "None" then
                    newKey = nil
                end
            end
            currentKey = newKey
            if keybindManager and bindId then
                keybindManager:Update(bindId, { Key = currentKey })
            end
            updateKeyDisplay()
            if not silent then
                changedSignal:Fire(currentKey)
            end
        end

        function handle:SetMode(newMode)
            mode = newMode or "Toggle"
            if keybindManager and bindId then
                keybindManager:Update(bindId, { Mode = mode })
            end
        end

        function handle:GetMode()
            return mode
        end

        function handle:SetText(newTitle)
            if titleLabel then titleLabel.Text = tostring(newTitle) end
        end
        handle.SetTitle = handle.SetText

        function handle:SetCallback(fn)
            triggerSignal:DisconnectAll()
            if type(fn) == "function" then triggerSignal:Connect(fn) end
        end

        function handle:OnTriggered(fn)
            return triggerSignal:Connect(fn)
        end

        function handle:OnChanged(fn)
            return changedSignal:Connect(fn)
        end

        function handle:ClearCallbacks()
            triggerSignal:DisconnectAll()
            changedSignal:DisconnectAll()
        end

        function handle:SetDisabled(state)
            disabled = state == true
            if disabled and listening then stopListening() end
            if keybindManager and bindId then
                keybindManager:Update(bindId, { Disabled = disabled })
            end
            row.BackgroundTransparency = disabled and 0.45 or 0
        end

        function handle:SetVisible(visible)
            row.Visible = visible == true
        end

        function handle:MatchesQuery(query)
            if query == "" then return true end
            local q = string.lower(query)
            local t = titleLabel and string.lower(titleLabel.Text) or ""
            local d = descLabel and string.lower(descLabel.Text) or ""
            return string.find(t, q, 1, true) ~= nil or string.find(d, q, 1, true) ~= nil
        end

        function handle:Destroy()
            stopListening()
            if keybindManager and bindId then
                keybindManager:Unregister(bindId)
            end
            if flag and config then config:UnregisterFlag(flag) end
            triggerSignal:Destroy()
            changedSignal:Destroy()
            if row and row.Parent then row:Destroy() end
        end

        if flag and config then
            config:RegisterFlag(flag, handle)
        end
        section:_registerComponent(handle)
        return handle
    end

    return Keybind

end

__AuraModules["UI.Components.Label"] = function()
    --[[
        AuraUI - Label Component
        Refined informational label with optional icon and accent badge style.
    ]]

    local Icons = __require("Core.Icons")
    local Base = __require("UI.Components.Base")

    local Label = {}

    function Label.new(section, opts)
        if type(opts) == "string" then
            opts = { Text = opts }
        end
        opts = opts or {}
        local themeManager = section.ThemeManager
        local text = opts.Text or opts.Name or opts.Title or "Label"
        local icon = opts.Icon

        local row = Base.Create("Frame", {
            Name = "Label_" .. tostring(text),
            Size = UDim2.new(1, 0, 0, 34),
            BorderSizePixel = 0,
            LayoutOrder = section:NextOrder(),
        }, section.Content)
        Base.Corner(row, 9)
        themeManager:Bind(row, { BackgroundColor3 = "ElementBackground" })
        Base.Stroke(row, themeManager, "Border", 1, 0.25)

        local textOffset = 14
        if icon then
            local iconHolder = Base.Create("Frame", {
                Name = "IconHolder",
                AnchorPoint = Vector2.new(0, 0.5),
                Position = UDim2.new(0, 12, 0.5, 0),
                Size = UDim2.fromOffset(18, 18),
                BackgroundTransparency = 1,
            }, row)
            local iconObj, colorProp = Icons.Create(icon, iconHolder, themeManager.Current.Accent, 14)
            themeManager:Bind(iconObj, { [colorProp] = "Accent" })
            textOffset = 36
        end

        local textLabel = Base.Create("TextLabel", {
            Name = "Text",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(textOffset, 0),
            Size = UDim2.new(1, -(textOffset + 12), 1, 0),
            Font = Enum.Font.GothamMedium,
            Text = tostring(text),
            TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, row)
        if opts.Color then
            textLabel.TextColor3 = opts.Color
        else
            themeManager:Bind(textLabel, { TextColor3 = "TextSecondary" })
        end

        local handle = {
            Type = "Label",
            Frame = row,
        }

        function handle:Get()
            return textLabel.Text
        end

        function handle:Set(newText)
            textLabel.Text = tostring(newText or "")
        end
        handle.SetText = handle.Set

        function handle:SetColor(color)
            if color then
                textLabel.TextColor3 = color
            end
        end

        function handle:SetVisible(visible)
            row.Visible = visible == true
        end

        function handle:MatchesQuery(query)
            if query == "" then return true end
            return string.find(string.lower(textLabel.Text), string.lower(query), 1, true) ~= nil
        end

        function handle:Destroy()
            if row and row.Parent then row:Destroy() end
        end

        section:_registerComponent(handle)
        return handle
    end

    return Label

end

__AuraModules["UI.Components.MultiDropdown"] = function()
    --[[
        AuraUI - MultiDropdown Component
        Multi-select dropdown with summary pill, toggleable items with checkmarks,
        search filtering, Select All / Clear controls, and Config Flag support.
    ]]

    local Animator = __require("Core.Animator")
    local Signals = __require("Core.Signals")
    local Icons = __require("Core.Icons")
    local Base = __require("UI.Components.Base")

    local MultiDropdown = {}

    function MultiDropdown.new(section, opts)
        opts = opts or {}
        local themeManager = section.ThemeManager
        local errorHandler = section.ErrorHandler
        local config = section.Config

        local title = opts.Name or opts.Title or "Multi Dropdown"
        local options = opts.Options or opts.Items or {}
        local selectedSet = {}
        if type(opts.Default) == "table" then
            for k, v in pairs(opts.Default) do
                if type(k) == "number" then
                    selectedSet[v] = true
                elseif v == true then
                    selectedSet[k] = true
                end
            end
        end

        local searchable = opts.Searchable == true or #options > 6
        local flag = opts.Flag
        local disabled = opts.Disabled == true
        local isOpen = false

        local signal = Signals.Signal.new(errorHandler)
        if type(opts.Callback) == "function" then
            signal:Connect(opts.Callback)
        end

        local function getSelectedArray()
            local list = {}
            for _, optVal in ipairs(options) do
                if selectedSet[optVal] then
                    table.insert(list, optVal)
                end
            end
            return list
        end

        local function formatSummary()
            local arr = getSelectedArray()
            if #arr == 0 then
                return "None selected"
            elseif #arr <= 2 then
                local strs = {}
                for _, v in ipairs(arr) do table.insert(strs, tostring(v)) end
                return table.concat(strs, ", ")
            else
                return string.format("%d selected", #arr)
            end
        end

        local container = Base.Create("Frame", {
            Name = "MultiDropdown_" .. tostring(title),
            Size = UDim2.new(1, 0, 0, 44),
            BorderSizePixel = 0,
            ClipsDescendants = true,
            LayoutOrder = section:NextOrder(),
        }, section.Content)
        Base.Corner(container, 10)
        themeManager:Bind(container, { BackgroundColor3 = "ElementBackground" })
        local stroke = Base.Stroke(container, themeManager, "Border", 1)

        local headerBtn = Base.Create("TextButton", {
            Name = "Header",
            Text = "",
            AutoButtonColor = false,
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 44),
            ZIndex = container.ZIndex + 2,
        }, container)

        local titleLabel = Base.Create("TextLabel", {
            Name = "Title",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(14, 0),
            Size = UDim2.new(0.45, -14, 1, 0),
            Font = Enum.Font.GothamMedium,
            Text = tostring(title),
            TextSize = 13,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, headerBtn)
        themeManager:Bind(titleLabel, { TextColor3 = "TextPrimary" })

        local valuePill = Base.Create("Frame", {
            Name = "ValuePill",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -36, 0.5, 0),
            Size = UDim2.new(0.48, -16, 0, 26),
            BorderSizePixel = 0,
        }, headerBtn)
        Base.Corner(valuePill, 7)
        themeManager:Bind(valuePill, { BackgroundColor3 = "InputBackground" })
        Base.Stroke(valuePill, themeManager, "Border", 1)

        local valueLabel = Base.Create("TextLabel", {
            Name = "SummaryText",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(8, 0),
            Size = UDim2.new(1, -16, 1, 0),
            Font = Enum.Font.GothamSemibold,
            Text = formatSummary(),
            TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Right,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, valuePill)
        themeManager:Bind(valueLabel, {
            TextColor3 = function(t)
                return #getSelectedArray() > 0 and t.Accent or t.TextMuted
            end,
        })

        local chevronHolder = Base.Create("Frame", {
            Name = "Chevron",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -12, 0.5, 0),
            Size = UDim2.fromOffset(16, 16),
            BackgroundTransparency = 1,
        }, headerBtn)
        local _, chevronParts = Icons.CreateProcedural("chevron-down", chevronHolder, themeManager.Current.TextSecondary, 12)
        for _, p in ipairs(chevronParts) do
            themeManager:Bind(p, { BackgroundColor3 = "TextSecondary" })
        end

        local body = Base.Create("Frame", {
            Name = "Body",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(10, 44),
            Size = UDim2.new(1, -20, 0, 0),
        }, container)

        local divider = Base.Create("Frame", {
            Name = "Divider",
            Size = UDim2.new(1, 0, 0, 1),
            BorderSizePixel = 0,
        }, body)
        themeManager:Bind(divider, { BackgroundColor3 = "Divider" })

        -- Quick action row: Select All / Clear
        local actionRow = Base.Create("Frame", {
            Name = "QuickActions",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(0, 8),
            Size = UDim2.new(1, 0, 0, 24),
        }, body)

        local function makeQuickBtn(text, posScale, anchorX)
            local b = Base.Create("TextButton", {
                Size = UDim2.new(0.49, 0, 1, 0),
                Position = UDim2.fromScale(posScale, 0),
                AnchorPoint = Vector2.new(anchorX, 0),
                Font = Enum.Font.GothamSemibold,
                Text = text,
                TextSize = 11,
                AutoButtonColor = false,
                BorderSizePixel = 0,
            }, actionRow)
            Base.Corner(b, 6)
            themeManager:Bind(b, {
                BackgroundColor3 = "SectionBackground",
                TextColor3 = "TextSecondary",
            })
            Base.Stroke(b, themeManager, "Border", 1)
            return b
        end

        local selectAllBtn = makeQuickBtn("Select All", 0, 0)
        local clearBtn = makeQuickBtn("Clear", 1, 1)

        local searchInput = nil
        local listTopOffset = 38
        if searchable then
            searchInput = Base.Create("TextBox", {
                Name = "SearchFilter",
                Position = UDim2.fromOffset(0, 38),
                Size = UDim2.new(1, 0, 0, 28),
                Font = Enum.Font.Gotham,
                PlaceholderText = "Filter options...",
                Text = "",
                TextSize = 12,
                ClearTextOnFocus = false,
                BorderSizePixel = 0,
            }, body)
            Base.Corner(searchInput, 7)
            Base.Padding(searchInput, 0, 10, 0, 10)
            themeManager:Bind(searchInput, {
                BackgroundColor3 = "InputBackground",
                TextColor3 = "TextPrimary",
                PlaceholderColor3 = "TextMuted",
            })
            Base.Stroke(searchInput, themeManager, "Border", 1)
            listTopOffset = 72
        end

        local scroll = Base.Create("ScrollingFrame", {
            Name = "OptionList",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(0, listTopOffset),
            Size = UDim2.new(1, 0, 0, 140),
            ScrollBarThickness = 3,
            CanvasSize = UDim2.fromScale(0, 0),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            BorderSizePixel = 0,
        }, body)
        themeManager:Bind(scroll, { ScrollBarImageColor3 = "BorderStrong" })

        local listLayout = Base.Create("UIListLayout", {
            FillDirection = Enum.FillDirection.Vertical,
            Padding = UDim.new(0, 4),
            SortOrder = Enum.SortOrder.LayoutOrder,
        }, scroll)

        local optionItems = {}

        local function updateVisuals()
            local arr = getSelectedArray()
            valueLabel.Text = formatSummary()
            valueLabel.TextColor3 = #arr > 0 and themeManager.Current.Accent or themeManager.Current.TextMuted
            for _, item in ipairs(optionItems) do
                local isSel = selectedSet[item.Value] == true
                Animator.Tween(item.Button, {
                    BackgroundColor3 = isSel and themeManager.Current.AccentSoft or themeManager.Current.SectionBackground,
                }, Animator.Presets.Fast)
                Animator.Tween(item.Label, {
                    TextColor3 = isSel and themeManager.Current.Accent or themeManager.Current.TextPrimary,
                }, Animator.Presets.Fast)
                Animator.Tween(item.CheckBox, {
                    BackgroundColor3 = isSel and themeManager.Current.Accent or themeManager.Current.InputBackground,
                }, Animator.Presets.Fast)
                item.CheckMark.Visible = isSel
            end
        end

        local function setOpen(openState)
            isOpen = openState == true
            local targetH = 44
            if isOpen then
                local contentH = listLayout.AbsoluteContentSize.Y
                local visibleListH = math.clamp(contentH, 32, 168)
                scroll.Size = UDim2.new(1, 0, 0, visibleListH)
                targetH = 44 + listTopOffset + visibleListH + 10
            end
            body.Size = UDim2.new(1, -20, 0, math.max(0, targetH - 44))
            Animator.Tween(container, { Size = UDim2.new(1, 0, 0, targetH) }, Animator.Presets.Snappy)
            Animator.Tween(chevronHolder, { Rotation = isOpen and 180 or 0 }, Animator.Presets.Snappy)
            Animator.Tween(stroke, {
                Color = isOpen and themeManager.Current.BorderAccent or themeManager.Current.Border,
            }, Animator.Presets.Fast)
        end

        local handle = {
            Type = "MultiDropdown",
            Frame = container,
            Flag = flag,
        }

        local function rebuildOptions()
            for _, item in ipairs(optionItems) do
                if item.Button and item.Button.Parent then
                    item.Button:Destroy()
                end
            end
            optionItems = {}

            local q = searchInput and string.lower(searchInput.Text) or ""

            for idx, optVal in ipairs(options) do
                local optStr = tostring(optVal)
                local isSel = selectedSet[optVal] == true

                local optBtn = Base.Create("TextButton", {
                    Name = "Opt_" .. optStr,
                    Text = "",
                    AutoButtonColor = false,
                    Size = UDim2.new(1, -4, 0, 30),
                    BorderSizePixel = 0,
                    Visible = q == "" or string.find(string.lower(optStr), q, 1, true) ~= nil,
                    LayoutOrder = idx,
                }, scroll)
                Base.Corner(optBtn, 7)
                themeManager:Bind(optBtn, {
                    BackgroundColor3 = function(t)
                        return selectedSet[optVal] and t.AccentSoft or t.SectionBackground
                    end,
                })

                local checkBox = Base.Create("Frame", {
                    Name = "CheckBox",
                    AnchorPoint = Vector2.new(0, 0.5),
                    Position = UDim2.new(0, 8, 0.5, 0),
                    Size = UDim2.fromOffset(16, 16),
                    BorderSizePixel = 0,
                }, optBtn)
                Base.Corner(checkBox, 5)
                themeManager:Bind(checkBox, {
                    BackgroundColor3 = function(t)
                        return selectedSet[optVal] and t.Accent or t.InputBackground
                    end,
                })
                Base.Stroke(checkBox, themeManager, "BorderStrong", 1)

                local checkMark = Base.Create("Frame", {
                    Name = "CheckMark",
                    Size = UDim2.fromScale(1, 1),
                    BackgroundTransparency = 1,
                    Visible = isSel,
                }, checkBox)
                Icons.CreateProcedural("check", checkMark, Color3.new(1, 1, 1), 10)

                local optLabel = Base.Create("TextLabel", {
                    Name = "Label",
                    BackgroundTransparency = 1,
                    Position = UDim2.fromOffset(32, 0),
                    Size = UDim2.new(1, -40, 1, 0),
                    Font = Enum.Font.GothamMedium,
                    Text = optStr,
                    TextSize = 12,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                }, optBtn)
                themeManager:Bind(optLabel, {
                    TextColor3 = function(t)
                        return selectedSet[optVal] and t.Accent or t.TextPrimary
                    end,
                })

                optBtn.MouseButton1Click:Connect(function()
                    if disabled then return end
                    if selectedSet[optVal] then
                        selectedSet[optVal] = nil
                    else
                        selectedSet[optVal] = true
                    end
                    updateVisuals()
                    signal:Fire(getSelectedArray())
                end)

                table.insert(optionItems, {
                    Value = optVal,
                    Button = optBtn,
                    Label = optLabel,
                    CheckBox = checkBox,
                    CheckMark = checkMark,
                })
            end

            if isOpen then
                setOpen(true)
            end
        end

        selectAllBtn.MouseButton1Click:Connect(function()
            if disabled then return end
            for _, optVal in ipairs(options) do
                selectedSet[optVal] = true
            end
            updateVisuals()
            signal:Fire(getSelectedArray())
        end)

        clearBtn.MouseButton1Click:Connect(function()
            if disabled then return end
            selectedSet = {}
            updateVisuals()
            signal:Fire(getSelectedArray())
        end)

        if searchInput then
            searchInput:GetPropertyChangedSignal("Text"):Connect(function()
                local q = string.lower(searchInput.Text)
                for _, item in ipairs(optionItems) do
                    item.Button.Visible = q == "" or string.find(string.lower(tostring(item.Value)), q, 1, true) ~= nil
                end
                if isOpen then
                    setOpen(true)
                end
            end)
        end

        headerBtn.MouseButton1Click:Connect(function()
            if disabled then return end
            setOpen(not isOpen)
        end)

        Base.AttachHover(headerBtn, container, stroke, themeManager, {
            IsDisabled = function() return disabled end,
            GetHoverBorder = function()
                return isOpen and themeManager.Current.BorderAccent or themeManager.Current.BorderStrong
            end,
            GetRestBorder = function()
                return isOpen and themeManager.Current.BorderAccent or themeManager.Current.Border
            end,
        })

        rebuildOptions()

        function handle:Get()
            return getSelectedArray()
        end

        function handle:Set(newList, silent)
            selectedSet = {}
            if type(newList) == "table" then
                for k, v in pairs(newList) do
                    if type(k) == "number" then
                        selectedSet[v] = true
                    elseif v == true then
                        selectedSet[k] = true
                    end
                end
            end
            updateVisuals()
            if not silent then
                signal:Fire(getSelectedArray())
            end
        end

        function handle:Refresh(newOptions, keepSelection)
            options = newOptions or {}
            if not keepSelection then
                selectedSet = {}
            else
                local valid = {}
                local optLookup = {}
                for _, v in ipairs(options) do optLookup[v] = true end
                for k in pairs(selectedSet) do
                    if optLookup[k] then valid[k] = true end
                end
                selectedSet = valid
            end
            rebuildOptions()
            updateVisuals()
        end

        function handle:SetText(newTitle)
            titleLabel.Text = tostring(newTitle)
        end
        handle.SetTitle = handle.SetText

        function handle:SetCallback(fn)
            signal:DisconnectAll()
            if type(fn) == "function" then signal:Connect(fn) end
        end

        function handle:OnChanged(fn)
            return signal:Connect(fn)
        end

        function handle:ClearCallbacks()
            signal:DisconnectAll()
        end

        function handle:SetDisabled(state)
            disabled = state == true
            if disabled and isOpen then setOpen(false) end
            container.BackgroundTransparency = disabled and 0.45 or 0
        end

        function handle:SetVisible(visible)
            container.Visible = visible == true
        end

        function handle:MatchesQuery(query)
            if query == "" then return true end
            local q = string.lower(query)
            if string.find(string.lower(titleLabel.Text), q, 1, true) then
                return true
            end
            for _, optVal in ipairs(options) do
                if string.find(string.lower(tostring(optVal)), q, 1, true) then
                    return true
                end
            end
            return false
        end

        function handle:Destroy()
            if flag and config then config:UnregisterFlag(flag) end
            signal:Destroy()
            if container and container.Parent then container:Destroy() end
        end

        if flag and config then
            config:RegisterFlag(flag, handle)
        end
        section:_registerComponent(handle)
        return handle
    end

    return MultiDropdown

end

__AuraModules["UI.Components.Paragraph"] = function()
    --[[
        AuraUI - Paragraph Component
        Multi-line auto-sizing content block with crisp title and wrapped body text.
    ]]

    local Base = __require("UI.Components.Base")

    local Paragraph = {}

    function Paragraph.new(section, opts)
        opts = opts or {}
        local themeManager = section.ThemeManager
        local title = opts.Title or opts.Name or "Paragraph"
        local content = opts.Content or opts.Text or opts.Description or ""

        local card = Base.Create("Frame", {
            Name = "Paragraph_" .. tostring(title),
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BorderSizePixel = 0,
            LayoutOrder = section:NextOrder(),
        }, section.Content)
        Base.Corner(card, 10)
        Base.Padding(card, 12, 14, 12, 14)
        themeManager:Bind(card, { BackgroundColor3 = "ElementBackground" })
        Base.Stroke(card, themeManager, "Border", 1)

        Base.Create("UIListLayout", {
            FillDirection = Enum.FillDirection.Vertical,
            Padding = UDim.new(0, 4),
        }, card)

        local titleLabel = Base.Create("TextLabel", {
            Name = "Title",
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 17),
            Font = Enum.Font.GothamBold,
            Text = tostring(title),
            TextSize = 13,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, card)
        themeManager:Bind(titleLabel, { TextColor3 = "TextPrimary" })

        local contentLabel = Base.Create("TextLabel", {
            Name = "Content",
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Font = Enum.Font.Gotham,
            Text = tostring(content),
            TextSize = 12,
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Top,
        }, card)
        themeManager:Bind(contentLabel, { TextColor3 = "TextSecondary" })

        local handle = {
            Type = "Paragraph",
            Frame = card,
        }

        function handle:SetTitle(newTitle)
            titleLabel.Text = tostring(newTitle or "")
        end

        function handle:SetContent(newContent)
            contentLabel.Text = tostring(newContent or "")
        end
        handle.SetText = handle.SetContent

        function handle:Set(newOpts)
            if type(newOpts) == "table" then
                if newOpts.Title or newOpts.Name then
                    handle:SetTitle(newOpts.Title or newOpts.Name)
                end
                if newOpts.Content or newOpts.Text then
                    handle:SetContent(newOpts.Content or newOpts.Text)
                end
            elseif type(newOpts) == "string" then
                handle:SetContent(newOpts)
            end
        end

        function handle:SetVisible(visible)
            card.Visible = visible == true
        end

        function handle:MatchesQuery(query)
            if query == "" then return true end
            local q = string.lower(query)
            return string.find(string.lower(titleLabel.Text), q, 1, true) ~= nil
                or string.find(string.lower(contentLabel.Text), q, 1, true) ~= nil
        end

        function handle:Destroy()
            if card and card.Parent then card:Destroy() end
        end

        section:_registerComponent(handle)
        return handle
    end

    return Paragraph

end

__AuraModules["UI.Components.ProgressBar"] = function()
    --[[
        AuraUI - ProgressBar Component
        Animated progress bar with soft purple gradient fill, percentage & status label,
        and smooth value updates.
    ]]

    local Animator = __require("Core.Animator")
    local Base = __require("UI.Components.Base")

    local ProgressBar = {}

    function ProgressBar.new(section, opts)
        opts = opts or {}
        local themeManager = section.ThemeManager
        local title = opts.Name or opts.Title or "Progress"
        local maxVal = opts.Max or 100
        if maxVal <= 0 then maxVal = 100 end
        local value = math.clamp(opts.Default or opts.Value or 0, 0, maxVal)
        local suffix = opts.Suffix or "%"
        local showPercentage = opts.ShowPercentage ~= false

        local row = Base.Create("Frame", {
            Name = "ProgressBar_" .. tostring(title),
            Size = UDim2.new(1, 0, 0, 56),
            BorderSizePixel = 0,
            LayoutOrder = section:NextOrder(),
        }, section.Content)
        Base.Corner(row, 10)
        themeManager:Bind(row, { BackgroundColor3 = "ElementBackground" })
        Base.Stroke(row, themeManager, "Border", 1)

        local titleLabel = Base.Create("TextLabel", {
            Name = "Title",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(14, 10),
            Size = UDim2.new(1, -90, 0, 17),
            Font = Enum.Font.GothamMedium,
            Text = tostring(title),
            TextSize = 13,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, row)
        themeManager:Bind(titleLabel, { TextColor3 = "TextPrimary" })

        local statusLabel = Base.Create("TextLabel", {
            Name = "Status",
            BackgroundTransparency = 1,
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -14, 0, 10),
            Size = UDim2.fromOffset(72, 17),
            Font = Enum.Font.GothamSemibold,
            Text = "",
            TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Right,
        }, row)
        themeManager:Bind(statusLabel, { TextColor3 = "Accent" })

        local track = Base.Create("Frame", {
            Name = "Track",
            Position = UDim2.fromOffset(14, 36),
            Size = UDim2.new(1, -28, 0, 8),
            BorderSizePixel = 0,
            ClipsDescendants = true,
        }, row)
        Base.Corner(track, 99)
        themeManager:Bind(track, { BackgroundColor3 = "ToggleTrackOff" })

        local fill = Base.Create("Frame", {
            Name = "Fill",
            Size = UDim2.new(value / maxVal, 0, 1, 0),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
        }, track)
        Base.Corner(fill, 99)
        Base.Gradient(fill, themeManager, 0)

        local function formatStatus()
            if opts.StatusText then
                return tostring(opts.StatusText)
            end
            if showPercentage then
                local pct = math.floor((value / maxVal) * 100 + 0.5)
                return tostring(pct) .. suffix
            end
            return string.format("%s / %s", tostring(value), tostring(maxVal))
        end

        statusLabel.Text = formatStatus()

        local handle = {
            Type = "ProgressBar",
            Frame = row,
        }

        function handle:Get()
            return value, maxVal
        end

        function handle:Set(newVal, newMax, customStatus)
            if newMax and newMax > 0 then
                maxVal = newMax
            end
            value = math.clamp(tonumber(newVal) or 0, 0, maxVal)
            opts.StatusText = customStatus
            local pct = math.clamp(value / maxVal, 0, 1)
            statusLabel.Text = formatStatus()
            Animator.Tween(fill, { Size = UDim2.new(pct, 0, 1, 0) }, Animator.Presets.Smooth)
        end

        function handle:Increment(delta, customStatus)
            handle:Set(value + (delta or 1), nil, customStatus)
        end

        function handle:SetText(newTitle)
            titleLabel.Text = tostring(newTitle)
        end
        handle.SetTitle = handle.SetText

        function handle:SetStatus(text)
            opts.StatusText = text
            statusLabel.Text = formatStatus()
        end

        function handle:Refresh(newOpts)
            if type(newOpts) == "table" then
                if newOpts.Title or newOpts.Name then handle:SetText(newOpts.Title or newOpts.Name) end
                handle:Set(newOpts.Value or newOpts.Default or value, newOpts.Max or maxVal, newOpts.StatusText)
            end
        end

        function handle:SetVisible(visible)
            row.Visible = visible == true
        end

        function handle:MatchesQuery(query)
            if query == "" then return true end
            local q = string.lower(query)
            return string.find(string.lower(titleLabel.Text), q, 1, true) ~= nil
        end

        function handle:Destroy()
            if row and row.Parent then row:Destroy() end
        end

        section:_registerComponent(handle)
        return handle
    end

    return ProgressBar

end

__AuraModules["UI.Components.Slider"] = function()
    --[[
        AuraUI - Slider Component
        Smooth interactive slider with soft purple gradient progress track,
        precision increment snapping, editable numeric readout badge, and Config Flag support.
    ]]

    local Services = __require("Core.Services")
    local Animator = __require("Core.Animator")
    local Signals = __require("Core.Signals")
    local Base = __require("UI.Components.Base")

    local UserInputService = Services.UserInputService

    local Slider = {}

    local function roundStep(val, increment)
        if not increment or increment <= 0 then
            return val
        end
        local stepped = math.floor((val / increment) + 0.5) * increment
        -- Avoid floating point noise
        local decimals = 0
        local str = tostring(increment)
        local dot = string.find(str, "%.")
        if dot then
            decimals = #str - dot
        end
        local mult = 10 ^ decimals
        return math.floor(stepped * mult + 0.5) / mult
    end

    function Slider.new(section, opts)
        opts = opts or {}
        local themeManager = section.ThemeManager
        local errorHandler = section.ErrorHandler
        local config = section.Config

        local title = opts.Name or opts.Title or "Slider"
        local description = opts.Description or opts.Desc
        local minVal = opts.Min or 0
        local maxVal = opts.Max or 100
        if maxVal <= minVal then maxVal = minVal + 1 end
        local increment = opts.Increment or opts.Step or 1
        local suffix = opts.Suffix or ""
        local flag = opts.Flag
        local disabled = opts.Disabled == true

        local currentVal = math.clamp(roundStep(opts.Default ~= nil and opts.Default or minVal, increment), minVal, maxVal)

        local signal = Signals.Signal.new(errorHandler)
        if type(opts.Callback) == "function" then
            signal:Connect(opts.Callback)
        end

        local height = (description and #description > 0) and 74 or 60
        local row = Base.Create("Frame", {
            Name = "Slider_" .. tostring(title),
            Size = UDim2.new(1, 0, 0, height),
            BorderSizePixel = 0,
            ClipsDescendants = false,
            LayoutOrder = section:NextOrder(),
        }, section.Content)
        Base.Corner(row, 10)
        themeManager:Bind(row, { BackgroundColor3 = "ElementBackground" })
        local stroke = Base.Stroke(row, themeManager, "Border", 1)

        local titleLabel = Base.Create("TextLabel", {
            Name = "Title",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(14, 10),
            Size = UDim2.new(1, -110, 0, 17),
            Font = Enum.Font.GothamMedium,
            Text = tostring(title),
            TextSize = 13,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, row)
        themeManager:Bind(titleLabel, { TextColor3 = "TextPrimary" })

        local descLabel = nil
        if description and #description > 0 then
            descLabel = Base.Create("TextLabel", {
                Name = "Description",
                BackgroundTransparency = 1,
                Position = UDim2.fromOffset(14, 28),
                Size = UDim2.new(1, -110, 0, 14),
                Font = Enum.Font.Gotham,
                Text = description,
                TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
            }, row)
            themeManager:Bind(descLabel, { TextColor3 = "TextSecondary" })
        end

        -- Editable numeric badge
        local valueBox = Base.Create("TextBox", {
            Name = "ValueBadge",
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -14, 0, 9),
            Size = UDim2.fromOffset(78, 22),
            Font = Enum.Font.GothamSemibold,
            Text = tostring(currentVal) .. suffix,
            TextSize = 11,
            ClearTextOnFocus = false,
            BorderSizePixel = 0,
        }, row)
        Base.Corner(valueBox, 6)
        themeManager:Bind(valueBox, {
            BackgroundColor3 = "InputBackground",
            TextColor3 = "Accent",
        })
        Base.Stroke(valueBox, themeManager, "Border", 1)

        -- Track hit area
        local trackY = (description and #description > 0) and 54 or 40
        local sliderHit = Base.Create("TextButton", {
            Name = "SliderHit",
            Text = "",
            AutoButtonColor = false,
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(14, trackY - 9),
            Size = UDim2.new(1, -28, 0, 22),
            ZIndex = row.ZIndex + 2,
        }, row)

        local track = Base.Create("Frame", {
            Name = "Track",
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.fromScale(0, 0.5),
            Size = UDim2.new(1, 0, 0, 6),
            BorderSizePixel = 0,
            ZIndex = row.ZIndex + 1,
        }, sliderHit)
        Base.Corner(track, 99)
        themeManager:Bind(track, { BackgroundColor3 = "ToggleTrackOff" })

        local initialPct = (currentVal - minVal) / (maxVal - minVal)
        local fill = Base.Create("Frame", {
            Name = "Fill",
            Size = UDim2.new(initialPct, 0, 1, 0),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
            ZIndex = track.ZIndex + 1,
        }, track)
        Base.Corner(fill, 99)
        Base.Gradient(fill, themeManager, 0)

        local knob = Base.Create("Frame", {
            Name = "Knob",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(initialPct, 0, 0.5, 0),
            Size = UDim2.fromOffset(14, 14),
            BorderSizePixel = 0,
            ZIndex = track.ZIndex + 2,
        }, track)
        Base.Corner(knob, 99)
        themeManager:Bind(knob, { BackgroundColor3 = "ToggleThumb" })
        Base.Stroke(knob, themeManager, "Accent", 2)

        local dragging = false
        local dragConns = {}

        local function updateVisual(animate)
            local pct = math.clamp((currentVal - minVal) / (maxVal - minVal), 0, 1)
            valueBox.Text = tostring(currentVal) .. suffix
            if animate then
                Animator.Tween(fill, { Size = UDim2.new(pct, 0, 1, 0) }, Animator.Presets.Fast)
                Animator.Tween(knob, { Position = UDim2.new(pct, 0, 0.5, 0) }, Animator.Presets.Fast)
            else
                fill.Size = UDim2.new(pct, 0, 1, 0)
                knob.Position = UDim2.new(pct, 0, 0.5, 0)
            end
        end

        local handle = {
            Type = "Slider",
            Frame = row,
            Flag = flag,
        }

        function handle:Get()
            return currentVal
        end

        function handle:Set(newVal, silent, animate)
            local num = tonumber(newVal)
            if not num then return end
            local snapped = math.clamp(roundStep(num, increment), minVal, maxVal)
            local changed = snapped ~= currentVal
            currentVal = snapped
            updateVisual(animate ~= false)
            if not silent and changed then
                signal:Fire(currentVal)
            end
        end

        local function applyInputX(screenX)
            local absPos = track.AbsolutePosition.X
            local absSize = math.max(1, track.AbsoluteSize.X)
            local pct = math.clamp((screenX - absPos) / absSize, 0, 1)
            local raw = minVal + (maxVal - minVal) * pct
            local snapped = math.clamp(roundStep(raw, increment), minVal, maxVal)
            if snapped ~= currentVal then
                currentVal = snapped
                updateVisual(false)
                signal:Fire(currentVal)
            else
                updateVisual(false)
            end
        end

        sliderHit.MouseButton1Down:Connect(function(x)
            if disabled then return end
            dragging = true
            Animator.Tween(knob, { Size = UDim2.fromOffset(17, 17) }, Animator.Presets.Fast)
            applyInputX(x)
        end)

        if UserInputService then
            table.insert(dragConns, UserInputService.InputChanged:Connect(function(input)
                if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                    applyInputX(input.Position.X)
                end
            end))

            table.insert(dragConns, UserInputService.InputEnded:Connect(function(input)
                if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
                    dragging = false
                    Animator.Tween(knob, { Size = UDim2.fromOffset(14, 14) }, Animator.Presets.Fast)
                end
            end))
        end

        valueBox.Focused:Connect(function()
            valueBox.Text = tostring(currentVal)
        end)

        valueBox.FocusLost:Connect(function()
            local parsed = tonumber(valueBox.Text)
            if parsed then
                handle:Set(parsed, false, true)
            else
                valueBox.Text = tostring(currentVal) .. suffix
            end
        end)

        Base.AttachHover(row, row, stroke, themeManager, {
            IsDisabled = function() return disabled end,
        })

        function handle:SetMin(newMin)
            minVal = tonumber(newMin) or minVal
            if maxVal <= minVal then maxVal = minVal + 1 end
            handle:Set(currentVal, true, true)
        end

        function handle:SetMax(newMax)
            maxVal = tonumber(newMax) or maxVal
            if maxVal <= minVal then minVal = maxVal - 1 end
            handle:Set(currentVal, true, true)
        end

        function handle:SetText(newTitle)
            titleLabel.Text = tostring(newTitle)
        end
        handle.SetTitle = handle.SetText

        function handle:SetCallback(fn)
            signal:DisconnectAll()
            if type(fn) == "function" then signal:Connect(fn) end
        end

        function handle:OnChanged(fn)
            return signal:Connect(fn)
        end

        function handle:ClearCallbacks()
            signal:DisconnectAll()
        end

        function handle:Refresh(newOpts)
            if type(newOpts) == "table" then
                if newOpts.Min ~= nil then minVal = newOpts.Min end
                if newOpts.Max ~= nil then maxVal = newOpts.Max end
                if newOpts.Increment ~= nil then increment = newOpts.Increment end
                if newOpts.Suffix ~= nil then suffix = newOpts.Suffix end
                if newOpts.Default ~= nil then
                    handle:Set(newOpts.Default, true, true)
                else
                    handle:Set(currentVal, true, true)
                end
            end
        end

        function handle:SetDisabled(state)
            disabled = state == true
            row.BackgroundTransparency = disabled and 0.45 or 0
        end

        function handle:SetVisible(visible)
            row.Visible = visible == true
        end

        function handle:MatchesQuery(query)
            if query == "" then return true end
            local q = string.lower(query)
            local t = string.lower(titleLabel.Text)
            local d = descLabel and string.lower(descLabel.Text) or ""
            return string.find(t, q, 1, true) ~= nil or string.find(d, q, 1, true) ~= nil
        end

        function handle:Destroy()
            for _, conn in ipairs(dragConns) do
                if conn and conn.Connected then conn:Disconnect() end
            end
            if flag and config then config:UnregisterFlag(flag) end
            signal:Destroy()
            if row and row.Parent then row:Destroy() end
        end

        if flag and config then
            config:RegisterFlag(flag, handle)
        end
        section:_registerComponent(handle)
        return handle
    end

    return Slider

end

__AuraModules["UI.Components.Textbox"] = function()
    --[[
        AuraUI - Textbox Component
        Sleek Pearl White input box with lavender focus glow, placeholder,
        numeric filtering, ClearOnFocus, FinishedOnly mode, and Config Flag support.
    ]]

    local Animator = __require("Core.Animator")
    local Signals = __require("Core.Signals")
    local Base = __require("UI.Components.Base")

    local Textbox = {}

    function Textbox.new(section, opts)
        opts = opts or {}
        local themeManager = section.ThemeManager
        local errorHandler = section.ErrorHandler
        local config = section.Config

        local title = opts.Name or opts.Title or "Textbox"
        local description = opts.Description or opts.Desc
        local placeholder = opts.Placeholder or opts.PlaceholderText or "Enter value..."
        local defaultText = opts.Default ~= nil and tostring(opts.Default) or ""
        local clearOnFocus = opts.ClearOnFocus == true
        local numericOnly = opts.Numeric == true
        local finishedOnly = opts.FinishedOnly ~= false
        local flag = opts.Flag
        local disabled = opts.Disabled == true

        local currentText = defaultText

        local signal = Signals.Signal.new(errorHandler)
        if type(opts.Callback) == "function" then
            signal:Connect(opts.Callback)
        end

        local row, stroke, titleLabel, descLabel = Base.CreateRowFrame(section, {
            Name = "Textbox_" .. tostring(title),
            Title = title,
            Description = description,
            RightReserve = 186,
        })

        local inputWrap = Base.Create("Frame", {
            Name = "InputWrapper",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -12, 0.5, 0),
            Size = UDim2.fromOffset(164, 28),
            BorderSizePixel = 0,
        }, row)
        Base.Corner(inputWrap, 7)
        themeManager:Bind(inputWrap, { BackgroundColor3 = "InputBackground" })
        local inputStroke = Base.Stroke(inputWrap, themeManager, "Border", 1)

        local box = Base.Create("TextBox", {
            Name = "Input",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(10, 0),
            Size = UDim2.new(1, -20, 1, 0),
            Font = Enum.Font.Gotham,
            Text = currentText,
            PlaceholderText = placeholder,
            TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Left,
            ClearTextOnFocus = clearOnFocus,
            ClipsDescendants = true,
        }, inputWrap)
        themeManager:Bind(box, {
            TextColor3 = "TextPrimary",
            PlaceholderColor3 = "TextMuted",
        })

        local handle = {
            Type = "Textbox",
            Frame = row,
            Flag = flag,
        }

        local suppressChange = false

        box.Focused:Connect(function()
            if disabled then
                box:ReleaseFocus()
                return
            end
            Animator.Tween(inputStroke, { Color = themeManager.Current.BorderAccent }, Animator.Presets.Fast)
            Animator.Tween(stroke, { Color = themeManager.Current.BorderAccent }, Animator.Presets.Fast)
        end)

        box.FocusLost:Connect(function(enterPressed)
            Animator.Tween(inputStroke, { Color = themeManager.Current.Border }, Animator.Presets.Fast)
            Animator.Tween(stroke, { Color = themeManager.Current.Border }, Animator.Presets.Fast)

            local finalVal = box.Text
            if numericOnly then
                finalVal = finalVal:gsub("[^%d%.%-]", "")
                suppressChange = true
                box.Text = finalVal
                suppressChange = false
            end
            currentText = finalVal
            if finishedOnly then
                signal:Fire(currentText, enterPressed)
            end
        end)

        box:GetPropertyChangedSignal("Text"):Connect(function()
            if suppressChange then return end
            local text = box.Text
            if numericOnly then
                local cleaned = text:gsub("[^%d%.%-]", "")
                if cleaned ~= text then
                    suppressChange = true
                    box.Text = cleaned
                    suppressChange = false
                    text = cleaned
                end
            end
            currentText = text
            if not finishedOnly then
                signal:Fire(currentText, false)
            end
        end)

        Base.AttachHover(row, row, stroke, themeManager, {
            IsDisabled = function() return disabled end,
        })

        function handle:Get()
            return currentText
        end

        function handle:Set(newText, silent)
            currentText = tostring(newText or "")
            suppressChange = true
            box.Text = currentText
            suppressChange = false
            if not silent then
                signal:Fire(currentText, false)
            end
        end

        function handle:SetPlaceholder(text)
            box.PlaceholderText = tostring(text or "")
        end

        function handle:SetText(newTitle)
            if titleLabel then titleLabel.Text = tostring(newTitle) end
        end
        handle.SetTitle = handle.SetText

        function handle:SetCallback(fn)
            signal:DisconnectAll()
            if type(fn) == "function" then signal:Connect(fn) end
        end

        function handle:OnChanged(fn)
            return signal:Connect(fn)
        end

        function handle:ClearCallbacks()
            signal:DisconnectAll()
        end

        function handle:SetDisabled(state)
            disabled = state == true
            box.TextEditable = not disabled
            row.BackgroundTransparency = disabled and 0.45 or 0
        end

        function handle:SetVisible(visible)
            row.Visible = visible == true
        end

        function handle:MatchesQuery(query)
            if query == "" then return true end
            local q = string.lower(query)
            local t = titleLabel and string.lower(titleLabel.Text) or ""
            local d = descLabel and string.lower(descLabel.Text) or ""
            return string.find(t, q, 1, true) ~= nil or string.find(d, q, 1, true) ~= nil
        end

        function handle:Destroy()
            if flag and config then config:UnregisterFlag(flag) end
            signal:Destroy()
            if row and row.Parent then row:Destroy() end
        end

        if flag and config then
            config:RegisterFlag(flag, handle)
        end
        section:_registerComponent(handle)
        return handle
    end

    return Textbox

end

__AuraModules["UI.Components.Toggle"] = function()
    --[[
        AuraUI - Toggle Component
        Animated pill switch with soft purple gradient when active,
        smooth thumb slide, optional description, Config Flag integration, and callback management.
    ]]

    local Services = __require("Core.Services")
    local Animator = __require("Core.Animator")
    local Signals = __require("Core.Signals")
    local Base = __require("UI.Components.Base")

    local Toggle = {}

    function Toggle.new(section, opts)
        opts = opts or {}
        local themeManager = section.ThemeManager
        local errorHandler = section.ErrorHandler
        local config = section.Config
        local title = opts.Name or opts.Title or "Toggle"
        local description = opts.Description or opts.Desc
        local flag = opts.Flag
        local value = opts.Default == true
        local disabled = opts.Disabled == true

        local signal = Signals.Signal.new(errorHandler)
        if type(opts.Callback) == "function" then
            signal:Connect(opts.Callback)
        end

        local row, stroke, titleLabel, descLabel = Base.CreateRowFrame(section, {
            Name = "Toggle_" .. tostring(title),
            Title = title,
            Description = description,
            RightReserve = 72,
        })

        local hitBtn = Base.Create("TextButton", {
            Name = "HitArea",
            Text = "",
            AutoButtonColor = false,
            BackgroundTransparency = 1,
            Size = UDim2.fromScale(1, 1),
            ZIndex = row.ZIndex + 2,
        }, row)

        -- Pill track
        local track = Base.Create("Frame", {
            Name = "Track",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -14, 0.5, 0),
            Size = UDim2.fromOffset(42, 22),
            BorderSizePixel = 0,
            ZIndex = row.ZIndex + 1,
        }, row)
        Base.Corner(track, 99)
        themeManager:Bind(track, { BackgroundColor3 = "ToggleTrackOff" })

        -- Soft purple gradient fill overlay inside track
        local activeFill = Base.Create("Frame", {
            Name = "ActiveFill",
            Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BackgroundTransparency = value and 0 or 1,
            BorderSizePixel = 0,
            ZIndex = track.ZIndex + 1,
        }, track)
        Base.Corner(activeFill, 99)
        Base.Gradient(activeFill, themeManager, 0)

        -- Pearl thumb
        local thumb = Base.Create("Frame", {
            Name = "Thumb",
            AnchorPoint = Vector2.new(0, 0.5),
            Position = value and UDim2.new(1, -19, 0.5, 0) or UDim2.new(0, 3, 0.5, 0),
            Size = UDim2.fromOffset(16, 16),
            BorderSizePixel = 0,
            ZIndex = track.ZIndex + 2,
        }, track)
        Base.Corner(thumb, 99)
        themeManager:Bind(thumb, { BackgroundColor3 = "ToggleThumb" })

        Base.AttachHover(hitBtn, row, stroke, themeManager, {
            IsDisabled = function() return disabled end,
            GetHoverBorder = function()
                return value and themeManager.Current.BorderAccent or themeManager.Current.BorderStrong
            end,
        })

        local function render(animate)
            local targetPos = value and UDim2.new(1, -19, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
            local targetAlpha = value and 0 or 1
            if animate then
                Animator.Tween(thumb, { Position = targetPos }, Animator.Presets.Snappy)
                Animator.Tween(activeFill, { BackgroundTransparency = targetAlpha }, Animator.Presets.Fast)
            else
                thumb.Position = targetPos
                activeFill.BackgroundTransparency = targetAlpha
            end
        end

        local handle = {
            Type = "Toggle",
            Frame = row,
            Flag = flag,
        }

        function handle:Get()
            return value
        end

        function handle:Set(newVal, silent)
            local boolVal = newVal == true
            value = boolVal
            render(true)
            if not silent then
                signal:Fire(value)
            end
        end

        hitBtn.MouseButton1Click:Connect(function()
            if disabled then return end
            local mouseLoc = Services.UserInputService and Services.UserInputService:GetMouseLocation()
            Animator.Ripple(row, mouseLoc and mouseLoc.X, mouseLoc and mouseLoc.Y, themeManager.Current.RippleColor, 0.84)
            handle:Set(not value)
        end)

        function handle:SetText(newTitle)
            if titleLabel then titleLabel.Text = tostring(newTitle) end
        end
        handle.SetTitle = handle.SetText

        function handle:SetDescription(newDesc)
            if descLabel then descLabel.Text = tostring(newDesc or "") end
        end

        function handle:SetCallback(fn)
            signal:DisconnectAll()
            if type(fn) == "function" then
                signal:Connect(fn)
            end
        end

        function handle:OnChanged(fn)
            return signal:Connect(fn)
        end

        function handle:ClearCallbacks()
            signal:DisconnectAll()
        end

        function handle:Refresh(newOpts)
            if type(newOpts) == "table" then
                if newOpts.Name or newOpts.Title then handle:SetText(newOpts.Name or newOpts.Title) end
                if newOpts.Default ~= nil then handle:Set(newOpts.Default, true) end
            end
        end

        function handle:SetDisabled(state)
            disabled = state == true
            row.BackgroundTransparency = disabled and 0.45 or 0
            if titleLabel then titleLabel.TextTransparency = disabled and 0.45 or 0 end
        end

        function handle:SetVisible(visible)
            row.Visible = visible == true
        end

        function handle:MatchesQuery(query)
            if query == "" then return true end
            local q = string.lower(query)
            local t = titleLabel and string.lower(titleLabel.Text) or ""
            local d = descLabel and string.lower(descLabel.Text) or ""
            return string.find(t, q, 1, true) ~= nil or string.find(d, q, 1, true) ~= nil
        end

        function handle:Destroy()
            if flag and config then
                config:UnregisterFlag(flag)
            end
            signal:Destroy()
            if row and row.Parent then row:Destroy() end
        end

        if flag and config then
            config:RegisterFlag(flag, handle)
        end
        section:_registerComponent(handle)
        return handle
    end

    return Toggle

end

__AuraModules["UI.Notifications"] = function()
    --[[
        AuraUI - Notification Queue System
        Luxury White floating toast notifications with soft shadow, frosted sheen,
        type accent bar, countdown progress bar, queue overflow management,
        and smooth enter/exit animations.
    ]]

    local Services = __require("Core.Services")
    local Animator = __require("Core.Animator")
    local Icons = __require("Core.Icons")
    local Base = __require("UI.Components.Base")

    local Notifications = {}
    Notifications.__index = Notifications

    function Notifications.new(screenGui, themeManager)
        local self = setmetatable({
            _gui = screenGui,
            _theme = themeManager,
            _queue = {},
            _active = {},
            _maxVisible = 4,
            _destroyed = false,
        }, Notifications)

        local mobile = Services.IsMobile()
        local container = Base.Create("Frame", {
            Name = "AuraNotifications",
            AnchorPoint = Vector2.new(1, 1),
            Position = UDim2.new(1, mobile and -12 or -22, 1, mobile and -12 or -22),
            Size = UDim2.fromOffset(mobile and 250 or 330, 520),
            BackgroundTransparency = 1,
            ZIndex = 100,
        }, screenGui)

        Base.Create("UIListLayout", {
            FillDirection = Enum.FillDirection.Vertical,
            VerticalAlignment = Enum.VerticalAlignment.Bottom,
            HorizontalAlignment = Enum.HorizontalAlignment.Right,
            Padding = UDim.new(0, 10),
            SortOrder = Enum.SortOrder.LayoutOrder,
        }, container)

        self._container = container
        self._orderCounter = 0
        return self
    end

    function Notifications:Notify(opts)
        if self._destroyed then
            return
        end
        opts = opts or {}
        local entry = {
            Title = opts.Title or "Notification",
            Content = opts.Content or opts.Description or opts.Text or "",
            Duration = opts.Duration or 4.5,
            Type = opts.Type or "Info", -- Info, Success, Warning, Error
            Icon = opts.Icon,
            Callback = opts.Callback,
        }

        if #self._active >= self._maxVisible then
            table.insert(self._queue, entry)
            return
        end

        self:_display(entry)
    end

    function Notifications:_getAccentToken(notifType)
        if notifType == "Success" then
            return "Success", "check-circle"
        elseif notifType == "Warning" then
            return "Warning", "alert-triangle"
        elseif notifType == "Error" then
            return "Error", "x-circle"
        end
        return "Accent", "bell"
    end

    function Notifications:_display(entry)
        if self._destroyed or not self._container or not self._container.Parent then
            return
        end

        self._orderCounter = self._orderCounter + 1
        local accentToken, defaultIcon = self:_getAccentToken(entry.Type)
        local themeManager = self._theme

        -- Outer wrapper so layout height animates cleanly
        local wrapper = Base.Create("Frame", {
            Name = "ToastWrapper",
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
            ClipsDescendants = false,
            LayoutOrder = self._orderCounter,
            ZIndex = 100,
        }, self._container)

        local card = Base.Create("TextButton", {
            Name = "ToastCard",
            Text = "",
            AutoButtonColor = false,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Position = UDim2.fromOffset(38, 0),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ClipsDescendants = false,
            ZIndex = 100,
        }, wrapper)
        Base.SoftShadow(card, themeManager, 12, 100)

        local surface = Base.Create("Frame", {
            Name = "Surface",
            Size = UDim2.new(1, 0, 0, 68),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ClipsDescendants = true,
            ZIndex = 102,
        }, card)
        Base.Corner(surface, 12)
        themeManager:Bind(surface, {
            BackgroundColor3 = "PopupBackground",
        })
        local stroke = Base.Stroke(surface, themeManager, "Border", 1, 1)

        -- Left subtle accent indicator pill
        local accentBar = Base.Create("Frame", {
            Name = "AccentBar",
            Position = UDim2.fromOffset(8, 12),
            Size = UDim2.new(0, 3, 1, -24),
            BorderSizePixel = 0,
            BackgroundTransparency = 1,
            ZIndex = 104,
        }, surface)
        Base.Corner(accentBar, 99)
        themeManager:Bind(accentBar, { BackgroundColor3 = accentToken })

        -- Icon badge
        local iconBg = Base.Create("Frame", {
            Name = "IconBadge",
            Position = UDim2.fromOffset(20, 14),
            Size = UDim2.fromOffset(28, 28),
            BorderSizePixel = 0,
            BackgroundTransparency = 1,
            ZIndex = 104,
        }, surface)
        Base.Corner(iconBg, 8)
        themeManager:Bind(iconBg, {
            BackgroundColor3 = function(t)
                return t[accentToken]
            end,
        })

        local iconObj, iconColorProp = Icons.Create(entry.Icon or defaultIcon, iconBg, Color3.new(1, 1, 1), 14, 105)
        themeManager:Bind(iconObj, { [iconColorProp] = accentToken })

        -- Text container
        local body = Base.Create("Frame", {
            Name = "Body",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(58, 12),
            Size = UDim2.new(1, -74, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            ZIndex = 104,
        }, surface)

        Base.Create("UIListLayout", {
            FillDirection = Enum.FillDirection.Vertical,
            Padding = UDim.new(0, 3),
        }, body)

        local titleLabel = Base.Create("TextLabel", {
            Name = "Title",
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 16),
            Font = Enum.Font.GothamBold,
            Text = tostring(entry.Title),
            TextSize = 13,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTransparency = 1,
            TextTruncate = Enum.TextTruncate.AtEnd,
            ZIndex = 104,
        }, body)
        themeManager:Bind(titleLabel, { TextColor3 = "TextPrimary" })

        if #tostring(entry.Content) > 0 then
            local contentLabel = Base.Create("TextLabel", {
                Name = "Content",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                Font = Enum.Font.Gotham,
                Text = tostring(entry.Content),
                TextSize = 12,
                TextWrapped = true,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTransparency = 1,
                ZIndex = 104,
            }, body)
            themeManager:Bind(contentLabel, { TextColor3 = "TextSecondary" })
            entry._contentLabel = contentLabel
        end

        Base.Create("UIPadding", {
            PaddingBottom = UDim.new(0, 16),
        }, body)

        -- Bottom countdown progress bar
        local progressTrack = Base.Create("Frame", {
            Name = "ProgressTrack",
            AnchorPoint = Vector2.new(0, 1),
            Position = UDim2.new(0, 0, 1, 0),
            Size = UDim2.new(1, 0, 0, 3),
            BorderSizePixel = 0,
            BackgroundTransparency = 0.5,
            ZIndex = 105,
        }, surface)
        themeManager:Bind(progressTrack, { BackgroundColor3 = "Divider" })

        local progressFill = Base.Create("Frame", {
            Name = "ProgressFill",
            Size = UDim2.fromScale(1, 1),
            BorderSizePixel = 0,
            ZIndex = 106,
        }, progressTrack)
        if entry.Type == "Info" then
            Base.Gradient(progressFill, themeManager, 0)
            progressFill.BackgroundColor3 = Color3.new(1, 1, 1)
        else
            themeManager:Bind(progressFill, { BackgroundColor3 = accentToken })
        end

        table.insert(self._active, wrapper)

        -- Entrance animation
        Animator.Tween(card, {
            Position = UDim2.fromOffset(0, 0),
        }, Animator.Presets.WindowOpen)
        Animator.Tween(surface, {
            BackgroundTransparency = 0.02,
        }, Animator.Presets.WindowOpen)
        Animator.Tween(stroke, { Transparency = 0 }, Animator.Presets.Smooth)
        Animator.Tween(accentBar, { BackgroundTransparency = 0 }, Animator.Presets.Smooth)
        Animator.Tween(iconBg, { BackgroundTransparency = 0.86 }, Animator.Presets.Smooth)
        Animator.Tween(titleLabel, { TextTransparency = 0 }, Animator.Presets.Smooth)
        if entry._contentLabel then
            Animator.Tween(entry._contentLabel, { TextTransparency = 0 }, Animator.Presets.Smooth)
        end

        local dismissed = false
        local function dismiss()
            if dismissed or self._destroyed then
                return
            end
            dismissed = true

            for i, item in ipairs(self._active) do
                if item == wrapper then
                    table.remove(self._active, i)
                    break
                end
            end

            Animator.Tween(card, {
                Position = UDim2.fromOffset(48, 0),
            }, Animator.Presets.WindowClose)
            Animator.Tween(surface, {
                BackgroundTransparency = 1,
            }, Animator.Presets.WindowClose)
            Animator.Tween(stroke, { Transparency = 1 }, Animator.Presets.Fast)
            Animator.Tween(accentBar, { BackgroundTransparency = 1 }, Animator.Presets.Fast)
            Animator.Tween(iconBg, { BackgroundTransparency = 1 }, Animator.Presets.Fast)
            Animator.Tween(titleLabel, { TextTransparency = 1 }, Animator.Presets.Fast)
            if entry._contentLabel then
                Animator.Tween(entry._contentLabel, { TextTransparency = 1 }, Animator.Presets.Fast)
            end

            Services.Delay(0.26, function()
                if wrapper and wrapper.Parent then
                    wrapper:Destroy()
                end
                if not self._destroyed and #self._queue > 0 and #self._active < self._maxVisible then
                    local nextEntry = table.remove(self._queue, 1)
                    if nextEntry then
                        self:_display(nextEntry)
                    end
                end
            end)
        end

        card.MouseButton1Click:Connect(function()
            if entry.Callback then
                Services.SafeCall(entry.Callback)
            end
            dismiss()
        end)

        if entry.Duration and entry.Duration > 0 then
            Animator.Tween(
                progressFill,
                { Size = UDim2.fromScale(0, 1) },
                TweenInfo.new(entry.Duration, Enum.EasingStyle.Linear, Enum.EasingDirection.Out)
            )
            Services.Delay(entry.Duration, dismiss)
        else
            progressTrack.Visible = false
        end

        return {
            Dismiss = dismiss,
        }
    end

    function Notifications:Clear()
        self._queue = {}
        for _, wrapper in ipairs(self._active) do
            if wrapper and wrapper.Parent then
                wrapper:Destroy()
            end
        end
        self._active = {}
    end

    function Notifications:Destroy()
        self._destroyed = true
        self:Clear()
        if self._container and self._container.Parent then
            self._container:Destroy()
        end
    end

    return Notifications

end

__AuraModules["UI.Section"] = function()
    --[[
        AuraUI - Section Container
        Spacious Luxury White card container with subtle silver border,
        optional collapse toggle, search filtering, and factory methods for all components.
    ]]

    local Animator = __require("Core.Animator")
    local Icons = __require("Core.Icons")
    local Base = __require("UI.Components.Base")

    local Button = __require("UI.Components.Button")
    local Toggle = __require("UI.Components.Toggle")
    local Slider = __require("UI.Components.Slider")
    local Dropdown = __require("UI.Components.Dropdown")
    local MultiDropdown = __require("UI.Components.MultiDropdown")
    local Textbox = __require("UI.Components.Textbox")
    local Keybind = __require("UI.Components.Keybind")
    local ColorPicker = __require("UI.Components.ColorPicker")
    local Label = __require("UI.Components.Label")
    local Paragraph = __require("UI.Components.Paragraph")
    local Divider = __require("UI.Components.Divider")
    local ProgressBar = __require("UI.Components.ProgressBar")

    local Section = {}
    Section.__index = Section

    function Section.new(tab, opts)
        if type(opts) == "string" then
            opts = { Name = opts }
        end
        opts = opts or {}

        local self = setmetatable({
            Name = opts.Name or opts.Title or "Section",
            Tab = tab,
            Window = tab.Window,
            ThemeManager = tab.ThemeManager,
            KeybindManager = tab.KeybindManager,
            Config = tab.Config,
            ErrorHandler = tab.ErrorHandler,
            Collapsible = opts.Collapsible ~= false,
            Collapsed = opts.Collapsed == true,
            _components = {},
            _order = 0,
        }, Section)

        local themeManager = self.ThemeManager

        local card = Base.Create("Frame", {
            Name = "Section_" .. tostring(self.Name),
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BorderSizePixel = 0,
            ClipsDescendants = true,
            LayoutOrder = tab:NextOrder(),
        }, tab.ScrollContent)
        Base.Corner(card, 12)
        themeManager:Bind(card, { BackgroundColor3 = "SectionBackground" })
        Base.Stroke(card, themeManager, "Border", 1)

        local cardLayout = Base.Create("UIListLayout", {
            FillDirection = Enum.FillDirection.Vertical,
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, 0),
        }, card)
        local _ = cardLayout

        -- Header bar
        local header = Base.Create("TextButton", {
            Name = "Header",
            Text = "",
            AutoButtonColor = false,
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 38),
            LayoutOrder = 1,
        }, card)

        -- Soft lavender pill dot
        local dot = Base.Create("Frame", {
            Name = "AccentDot",
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 14, 0.5, 0),
            Size = UDim2.fromOffset(7, 7),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
        }, header)
        Base.Corner(dot, 99)
        Base.Gradient(dot, themeManager, 135)

        local titleLabel = Base.Create("TextLabel", {
            Name = "Title",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(29, 0),
            Size = UDim2.new(1, -64, 1, 0),
            Font = Enum.Font.GothamBold,
            Text = tostring(self.Name),
            TextSize = 13,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, header)
        themeManager:Bind(titleLabel, { TextColor3 = "TextPrimary" })

        local chevronHolder = nil
        if self.Collapsible then
            chevronHolder = Base.Create("Frame", {
                Name = "Chevron",
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, -14, 0.5, 0),
                Size = UDim2.fromOffset(14, 14),
                BackgroundTransparency = 1,
                Rotation = self.Collapsed and -90 or 0,
            }, header)
            local _, parts = Icons.CreateProcedural("chevron-down", chevronHolder, themeManager.Current.TextSecondary, 11)
            for _, p in ipairs(parts) do
                themeManager:Bind(p, { BackgroundColor3 = "TextSecondary" })
            end
        end

        local headerDivider = Base.Create("Frame", {
            Name = "HeaderDivider",
            Size = UDim2.new(1, 0, 0, 1),
            BackgroundTransparency = 0,
            BorderSizePixel = 0,
            LayoutOrder = 2,
            Visible = not self.Collapsed,
        }, card)
        themeManager:Bind(headerDivider, { BackgroundColor3 = "Divider" })

        -- Content holder
        local content = Base.Create("Frame", {
            Name = "Content",
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Visible = not self.Collapsed,
            LayoutOrder = 3,
        }, card)
        Base.Padding(content, 10, 12, 12, 12)
        Base.Create("UIListLayout", {
            FillDirection = Enum.FillDirection.Vertical,
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, 8),
        }, content)

        if self.Collapsible then
            header.MouseButton1Click:Connect(function()
                self:SetCollapsed(not self.Collapsed)
            end)
        end

        self.Frame = card
        self.Content = content
        self._titleLabel = titleLabel
        self._headerDivider = headerDivider
        self._chevronHolder = chevronHolder

        return self
    end

    function Section:NextOrder()
        self._order = self._order + 1
        return self._order
    end

    function Section:_registerComponent(component)
        table.insert(self._components, component)
        return component
    end

    function Section:SetCollapsed(collapsed)
        self.Collapsed = collapsed == true
        self.Content.Visible = not self.Collapsed
        self._headerDivider.Visible = not self.Collapsed
        if self._chevronHolder then
            Animator.Tween(self._chevronHolder, { Rotation = self.Collapsed and -90 or 0 }, Animator.Presets.Snappy)
        end
    end

    function Section:SetTitle(newTitle)
        self.Name = tostring(newTitle)
        self._titleLabel.Text = self.Name
    end
    Section.SetText = Section.SetTitle

    function Section:SetVisible(visible)
        self.Frame.Visible = visible == true
    end

    function Section:ApplyFilter(query)
        if not query or query == "" then
            self.Frame.Visible = true
            for _, comp in ipairs(self._components) do
                if comp.SetVisible then
                    comp:SetVisible(true)
                end
            end
            return #self._components
        end

        local q = string.lower(query)
        local sectionMatched = string.find(string.lower(self.Name), q, 1, true) ~= nil
        local matches = 0

        for _, comp in ipairs(self._components) do
            local matched = sectionMatched or (comp.MatchesQuery and comp:MatchesQuery(q))
            if comp.SetVisible then
                comp:SetVisible(matched == true)
            end
            if matched then
                matches = matches + 1
            end
        end

        self.Frame.Visible = matches > 0 or sectionMatched
        if matches > 0 and self.Collapsed then
            self:SetCollapsed(false)
        end
        return matches
    end

    -- Component Factories
    function Section:CreateButton(opts)
        return Button.new(self, opts)
    end

    function Section:CreateToggle(opts)
        return Toggle.new(self, opts)
    end

    function Section:CreateSlider(opts)
        return Slider.new(self, opts)
    end

    function Section:CreateDropdown(opts)
        return Dropdown.new(self, opts)
    end

    function Section:CreateMultiDropdown(opts)
        return MultiDropdown.new(self, opts)
    end

    function Section:CreateTextbox(opts)
        return Textbox.new(self, opts)
    end
    Section.CreateInput = Section.CreateTextbox

    function Section:CreateKeybind(opts)
        return Keybind.new(self, opts)
    end

    function Section:CreateColorPicker(opts)
        return ColorPicker.new(self, opts)
    end
    Section.CreateColorpicker = Section.CreateColorPicker

    function Section:CreateLabel(opts)
        return Label.new(self, opts)
    end

    function Section:CreateParagraph(opts)
        return Paragraph.new(self, opts)
    end

    function Section:CreateDivider(opts)
        return Divider.new(self, opts)
    end

    function Section:CreateProgressBar(opts)
        return ProgressBar.new(self, opts)
    end
    Section.CreateProgress = Section.CreateProgressBar

    function Section:Destroy()
        for _, comp in ipairs(self._components) do
            if comp.Destroy then
                comp:Destroy()
            end
        end
        self._components = {}
        if self.Frame and self.Frame.Parent then
            self.Frame:Destroy()
        end
    end

    return Section

end

__AuraModules["UI.Tab"] = function()
    --[[
        AuraUI - Tab Container
        Minimalist sidebar navigation item matching clean light-gray pill aesthetics:
        - Transparent when unselected, #E9E9E9 rounded pill when selected
        - Individual colored minimalist outline icons (Blue, Green, Purple, Orange)
        - Medium-weight dark charcoal (#222222) typography
        - Search match badge and scrolling page container
        - Compact metrics on mobile
    ]]

    local Animator = __require("Core.Animator")
    local Icons = __require("Core.Icons")
    local Base = __require("UI.Components.Base")
    local Section = __require("UI.Section")

    local Tab = {}
    Tab.__index = Tab

    function Tab.new(window, opts)
        if type(opts) == "string" then
            opts = { Name = opts }
        end
        opts = opts or {}

        local self = setmetatable({
            Name = opts.Name or opts.Title or "Tab",
            Icon = opts.Icon or "layers",
            IconColor = opts.IconColor,
            Window = window,
            ThemeManager = window.ThemeManager,
            KeybindManager = window.KeybindManager,
            Config = window.Config,
            ErrorHandler = window.ErrorHandler,
            Active = false,
            _sections = {},
            _order = 0,
        }, Tab)

        local themeManager = self.ThemeManager
        local tabIndex = #window._tabs + 1
        local iconAccent = Icons.GetAccentColor(self.Icon, self.Name, self.IconColor)

        local mobile = window.IsMobile
        local titleX = mobile and 32 or 38

        -- Sidebar Navigation Item (rounded rectangle, transparent unselected, #E9E9E9 selected)
        local navBtn = Base.Create("TextButton", {
            Name = "TabBtn_" .. tostring(self.Name),
            Text = "",
            AutoButtonColor = false,
            Size = UDim2.new(1, 0, 0, mobile and 36 or 38),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ClipsDescendants = true,
            LayoutOrder = tabIndex,
        }, window._sidebarList)
        Base.Corner(navBtn, 10)
        themeManager:Bind(navBtn, {
            BackgroundColor3 = function(t)
                return self.Active and t.SidebarItemSelected or t.SidebarItemHover
            end,
            BackgroundTransparency = function()
                return self.Active and 0 or 1
            end,
        })

        -- Minimalist Outline Icon (left-aligned, 16x16)
        local iconHolder = Base.Create("Frame", {
            Name = "IconHolder",
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, mobile and 10 or 12, 0.5, 0),
            Size = UDim2.fromOffset(16, 16),
            BackgroundTransparency = 1,
            ZIndex = navBtn.ZIndex + 2,
        }, navBtn)
        local iconObj = Icons.CreateOutline(self.Icon, iconHolder, iconAccent, 16, navBtn.ZIndex + 2)

        -- Medium-weight Dark Charcoal Label
        local titleLabel = Base.Create("TextLabel", {
            Name = "Title",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(titleX, 0),
            Size = UDim2.new(1, -(titleX + (mobile and 8 or 26)), 1, 0),
            Font = Enum.Font.GothamMedium,
            Text = tostring(self.Name),
            TextSize = mobile and 12 or 13,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            ZIndex = navBtn.ZIndex + 2,
        }, navBtn)
        themeManager:Bind(titleLabel, {
            TextColor3 = "SidebarText",
        })

        -- Search match count badge
        local matchBadge = Base.Create("TextLabel", {
            Name = "MatchBadge",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -10, 0.5, 0),
            Size = UDim2.fromOffset(22, 18),
            Font = Enum.Font.GothamSemibold,
            Text = "0",
            TextSize = 10,
            Visible = false,
            BorderSizePixel = 0,
            ZIndex = navBtn.ZIndex + 2,
        }, navBtn)
        Base.Corner(matchBadge, 99)
        themeManager:Bind(matchBadge, {
            BackgroundColor3 = function(t)
                return self.Active and t.SectionBackground or t.SidebarItemSelected
            end,
            TextColor3 = "SidebarText",
        })

        -- Page Scroll Container
        local page = Base.Create("ScrollingFrame", {
            Name = "Page_" .. tostring(self.Name),
            BackgroundTransparency = 1,
            Size = UDim2.fromScale(1, 1),
            CanvasSize = UDim2.fromScale(0, 0),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            ScrollBarThickness = 4,
            BorderSizePixel = 0,
            Visible = false,
        }, window._contentContainer)
        themeManager:Bind(page, { ScrollBarImageColor3 = "BorderStrong" })
        if mobile then
            Base.Padding(page, 10, 10, 14, 10)
        else
            Base.Padding(page, 14, 16, 20, 16)
        end

        Base.Create("UIListLayout", {
            FillDirection = Enum.FillDirection.Vertical,
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, 12),
        }, page)

        navBtn.MouseEnter:Connect(function()
            if not self.Active then
                Animator.Tween(navBtn, {
                    BackgroundColor3 = themeManager.Current.SidebarItemHover,
                    BackgroundTransparency = 0,
                }, Animator.Presets.Fast)
            end
        end)

        navBtn.MouseLeave:Connect(function()
            if not self.Active then
                Animator.Tween(navBtn, {
                    BackgroundTransparency = 1,
                }, Animator.Presets.Fast)
            end
        end)

        navBtn.MouseButton1Click:Connect(function()
            window:SelectTab(self)
        end)

        self.NavButton = navBtn
        self.ScrollContent = page
        self._iconObj = iconObj
        self._titleLabel = titleLabel
        self._matchBadge = matchBadge

        return self
    end

    function Tab:NextOrder()
        self._order = self._order + 1
        return self._order
    end

    function Tab:_setActive(active)
        self.Active = active == true
        local theme = self.ThemeManager.Current

        if self.Active then
            self.ScrollContent.Visible = true
            Animator.Tween(self.NavButton, {
                BackgroundColor3 = theme.SidebarItemSelected,
                BackgroundTransparency = 0,
            }, Animator.Presets.Fast)
            Animator.Tween(self._matchBadge, {
                BackgroundColor3 = theme.SectionBackground,
            }, Animator.Presets.Fast)
        else
            self.ScrollContent.Visible = false
            Animator.Tween(self.NavButton, {
                BackgroundColor3 = theme.SidebarItemHover,
                BackgroundTransparency = 1,
            }, Animator.Presets.Fast)
            Animator.Tween(self._matchBadge, {
                BackgroundColor3 = theme.SidebarItemSelected,
            }, Animator.Presets.Fast)
        end
    end

    function Tab:CreateSection(opts)
        local section = Section.new(self, opts)
        table.insert(self._sections, section)
        return section
    end

    function Tab:ApplyFilter(query)
        if not query or query == "" then
            self._matchBadge.Visible = false
            for _, sec in ipairs(self._sections) do
                sec:ApplyFilter("")
            end
            return 0
        end

        local q = string.lower(query)
        local tabMatched = string.find(string.lower(self.Name), q, 1, true) ~= nil
        local totalMatches = 0

        for _, sec in ipairs(self._sections) do
            local m = sec:ApplyFilter(tabMatched and "" or query)
            if tabMatched then
                totalMatches = totalMatches + math.max(1, m)
            else
                totalMatches = totalMatches + m
            end
        end

        self._matchBadge.Visible = totalMatches > 0
        self._matchBadge.Text = tostring(totalMatches)
        return totalMatches
    end

    function Tab:SetTitle(newTitle)
        self.Name = tostring(newTitle)
        self._titleLabel.Text = self.Name
    end
    Tab.SetText = Tab.SetTitle

    function Tab:Destroy()
        for _, sec in ipairs(self._sections) do
            sec:Destroy()
        end
        self._sections = {}
        if self.NavButton and self.NavButton.Parent then
            self.NavButton:Destroy()
        end
        if self.ScrollContent and self.ScrollContent.Parent then
            self.ScrollContent:Destroy()
        end
    end

    return Tab

end

__AuraModules["UI.Window"] = function()
    --[[
        AuraUI - Main Window
        Luxury White main application frame featuring:
        - Always opens centered on the screen (AnchorPoint 0.5, 0.5)
        - Desktop + Mobile layout profiles (auto-detected, override with opts.Mobile)
        - Custom smooth dragging
        - Header with bespoke logo mark, Title, SubTitle, Version badge
        - Built-in Search Bar with Ctrl+F shortcut & cross-tab component filtering
        - Minimize, Maximize/Restore, and Close controls
        - Modern left sidebar navigation with theme & keybind footer
        - Responsive UIScale auto-fit & smooth open/close transitions
    ]]

    local Services = __require("Core.Services")
    local Animator = __require("Core.Animator")
    local Icons = __require("Core.Icons")
    local KeybindManager = __require("Core.KeybindManager")
    local Base = __require("UI.Components.Base")
    local Tab = __require("UI.Tab")
    local MiniPill = __require("UI.MiniPill")

    local UserInputService = Services.UserInputService
    local Workspace = Services.Workspace

    local Window = {}
    Window.__index = Window

    local CENTER = UDim2.fromScale(0.5, 0.5)

    function Window.new(library, opts)
        opts = opts or {}

        -- Layout profile: desktop vs mobile
        local isMobile = opts.Mobile
        if isMobile == nil then
            isMobile = Services.IsMobile()
        end

        local P = isMobile and {
            Size = UDim2.fromOffset(560, 330), HeaderH = 44, SidebarW = 150, Radius = 16,
            SearchW = 124, SearchWFocus = 168, LogoSize = 28, TitleX = 50, Pad = 10,
        } or {
            Size = UDim2.fromOffset(720, 480), HeaderH = 56, SidebarW = 196, Radius = 22,
            SearchW = 210, SearchWFocus = 230, LogoSize = 32, TitleX = 56, Pad = 14,
        }

        local self = setmetatable({
            Library = library,
            Title = opts.Title or opts.Name or "AuraUI",
            SubTitle = opts.SubTitle or "Luxury Interface",
            Version = opts.Version or library.Version or "v1.0.0",
            ThemeManager = library.ThemeManager,
            KeybindManager = library.KeybindManager,
            Config = library.Config,
            Notifications = library.Notifications,
            ErrorHandler = library.ErrorHandler,
            RememberPosition = opts.RememberPosition ~= false,
            DestroyOnClose = opts.DestroyOnClose == true,
            AutoScale = opts.AutoScale ~= false,
            IsMobile = isMobile,
            _profile = P,
            _headerH = P.HeaderH,
            _userScale = opts.Scale or 1,
            _tabs = {},
            _activeTab = nil,
            _isMinimized = false,
            _isMaximized = false,
            _isVisible = true,
            _destroyed = false,
            _connections = {},
        }, Window)

        local themeManager = self.ThemeManager
        local defaultSize = opts.Size or P.Size
        self._baseSize = defaultSize
        self._savedSize = defaultSize

        -- Always open centered (explicit opts.Position still wins).
        -- Only the theme is restored from saved state, never the position.
        local savedState = self.RememberPosition and self.Config:LoadState() or nil
        local initialPos = opts.Position or CENTER
        self._savedPos = initialPos

        if opts.Theme then
            themeManager:SetTheme(opts.Theme, false)
        elseif savedState and savedState.Theme and library.ThemeManager then
            -- Only apply saved theme if user didn't explicitly pass opts.Theme
            themeManager:SetTheme(savedState.Theme, false)
        end

        if opts.ToggleKey then
            self.KeybindManager:SetToggleKey(opts.ToggleKey)
        end

        -- Root scale wrapper inside ScreenGui
        local rootLayer = Base.Create("Frame", {
            Name = "AuraWindowRoot",
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            ZIndex = 10,
        }, library.ScreenGui)

        local uiScale = Base.Create("UIScale", {
            Scale = 1,
        }, rootLayer)
        self._uiScale = uiScale
        self._rootLayer = rootLayer

        local WINDOW_RADIUS = P.Radius

        -- Main Floating Window Container (transparent wrapper holding shadow behind shell)
        -- AnchorPoint 0.5 so Position (0.5, 0.5) puts the window in the exact screen center
        local main = Base.Create("Frame", {
            Name = "AuraMainWindow",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = initialPos,
            Size = defaultSize,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ClipsDescendants = false,
            ZIndex = 12,
        }, rootLayer)
        Base.SoftShadow(main, themeManager, WINDOW_RADIUS, 9)

        -- Inner Clipped Shell with surface background and crisp outer corners
        local shell = Base.Create("Frame", {
            Name = "Shell",
            Size = UDim2.fromScale(1, 1),
            BorderSizePixel = 0,
            ClipsDescendants = true,
            ZIndex = 13,
        }, main)
        Base.Corner(shell, WINDOW_RADIUS)
        themeManager:Bind(shell, {
            BackgroundColor3 = "WindowBackground",
            BackgroundTransparency = "WindowTransparency",
        })

        -- Subtle frosted glass sheen overlay
        Base.GlassSheen(shell, themeManager, WINDOW_RADIUS, 13)

        -- Outer Border Overlay so the rounded silver stroke cleanly frames all 4 corners
        local borderOverlay = Base.Create("Frame", {
            Name = "BorderOverlay",
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = 30,
        }, main)
        Base.Corner(borderOverlay, WINDOW_RADIUS)
        Base.Stroke(borderOverlay, themeManager, "Border", 1.2)

        -- Window-level UIScale for open/close zoom animation (zooms from the center)
        local animScale = Base.Create("UIScale", {
            Scale = 0.94,
        }, main)
        self._animScale = animScale
        self.Frame = main

        -- =========================================================================
        -- HEADER BAR (rounded top corners, flat bottom edge)
        -- =========================================================================
        local header = Base.Create("Frame", {
            Name = "Header",
            Size = UDim2.new(1, 0, 0, P.HeaderH),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = 16,
        }, shell)

        local headerBg = Base.Create("Frame", {
            Name = "HeaderBg",
            Size = UDim2.fromScale(1, 1),
            BorderSizePixel = 0,
            ZIndex = 14,
        }, header)
        Base.Corner(headerBg, WINDOW_RADIUS)
        themeManager:Bind(headerBg, { BackgroundColor3 = "HeaderBackground" })

        local headerBottomPatch = Base.Create("Frame", {
            Name = "HeaderBottomPatch",
            Position = UDim2.fromOffset(0, WINDOW_RADIUS),
            Size = UDim2.new(1, 0, 1, -WINDOW_RADIUS),
            BorderSizePixel = 0,
            ZIndex = 14,
        }, header)
        themeManager:Bind(headerBottomPatch, { BackgroundColor3 = "HeaderBackground" })
        self._headerBottomPatch = headerBottomPatch

        local headerBorder = Base.Create("Frame", {
            Name = "BottomBorder",
            AnchorPoint = Vector2.new(0, 1),
            Position = UDim2.fromScale(0, 1),
            Size = UDim2.new(1, 0, 0, 1),
            BorderSizePixel = 0,
            ZIndex = 17,
        }, header)
        themeManager:Bind(headerBorder, { BackgroundColor3 = "Divider" })

        -- Logo Mark Badge
        local logoBadge = Base.Create("Frame", {
            Name = "LogoBadge",
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, P.Pad, 0.5, 0),
            Size = UDim2.fromOffset(P.LogoSize, P.LogoSize),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
            ZIndex = 17,
        }, header)
        Base.Corner(logoBadge, 10)
        Base.Gradient(logoBadge, themeManager, 135)

        -- Keep the built-in mark as a fallback if the executor cannot load
        -- a local image asset from the supplied URL.
        local fallbackLogo = Icons.CreateProcedural(
            "logo", logoBadge, Color3.fromRGB(255, 255, 255), 18
        )

        local customLogo = Base.Create("ImageLabel", {
            Name = "CustomLogo",
            BackgroundTransparency = 1,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromScale(1, 1),
            Image = "",
            ScaleType = Enum.ScaleType.Fit,
            ZIndex = 19,
        }, logoBadge)
        Base.Corner(customLogo, 10)

        -- Roblox image asset ID supplied by the user.
        customLogo.Image = "rbxassetid://111969059791523"
        customLogo.Visible = true
        if fallbackLogo and fallbackLogo:IsA("GuiObject") then
            fallbackLogo.Visible = false
        end
        logoBadge.BackgroundTransparency = 1

        -- Title + SubTitle + Version Badge
        local titleBlock = Base.Create("Frame", {
            Name = "TitleBlock",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(P.TitleX, 0),
            Size = UDim2.new(0, 200, 1, 0),
            ZIndex = 17,
        }, header)

        local titleRow = Base.Create("Frame", {
            Name = "TitleRow",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(0, isMobile and 13 or 10),
            Size = UDim2.new(1, 0, 0, 18),
            ZIndex = 17,
        }, titleBlock)

        Base.Create("UIListLayout", {
            FillDirection = Enum.FillDirection.Horizontal,
            VerticalAlignment = Enum.VerticalAlignment.Center,
            Padding = UDim.new(0, 7),
        }, titleRow)

        local titleLabel = Base.Create("TextLabel", {
            Name = "Title",
            BackgroundTransparency = 1,
            Size = UDim2.fromOffset(0, 18),
            AutomaticSize = Enum.AutomaticSize.X,
            Font = Enum.Font.GothamBold,
            Text = tostring(self.Title),
            TextSize = isMobile and 14 or 15,
            ZIndex = 17,
        }, titleRow)
        themeManager:Bind(titleLabel, { TextColor3 = "TextPrimary" })

        local versionPill = Base.Create("TextLabel", {
            Name = "VersionBadge",
            Size = UDim2.fromOffset(0, 17),
            AutomaticSize = Enum.AutomaticSize.X,
            Font = Enum.Font.GothamSemibold,
            Text = tostring(self.Version),
            TextSize = 10,
            BorderSizePixel = 0,
            ZIndex = 17,
        }, titleRow)
        Base.Corner(versionPill, 99)
        Base.Padding(versionPill, 0, 7, 0, 7)
        themeManager:Bind(versionPill, {
            BackgroundColor3 = "AccentSoft",
            TextColor3 = "Accent",
        })

        local subTitleLabel = Base.Create("TextLabel", {
            Name = "SubTitle",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(0, 30),
            Size = UDim2.new(1, 0, 0, 14),
            Font = Enum.Font.Gotham,
            Text = tostring(self.SubTitle),
            TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            ZIndex = 17,
        }, titleBlock)
        themeManager:Bind(subTitleLabel, { TextColor3 = "TextSecondary" })

        -- Mobile header is short: hide version + subtitle to keep it clean
        versionPill.Visible = not isMobile
        subTitleLabel.Visible = not isMobile

        -- Built-in Search Bar (with Ctrl + F support)
        local searchWrap = Base.Create("Frame", {
            Name = "SearchBar",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -124, 0.5, 0),
            Size = UDim2.fromOffset(P.SearchW, 32),
            BorderSizePixel = 0,
            ZIndex = 17,
        }, header)
        Base.Corner(searchWrap, 9)
        themeManager:Bind(searchWrap, { BackgroundColor3 = "InputBackground" })
        local searchStroke = Base.Stroke(searchWrap, themeManager, "Border", 1)

        local searchIconHolder = Base.Create("Frame", {
            Name = "SearchIcon",
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 10, 0.5, 0),
            Size = UDim2.fromOffset(14, 14),
            BackgroundTransparency = 1,
            ZIndex = 18,
        }, searchWrap)
        local _, searchIconParts = Icons.CreateProcedural("search", searchIconHolder, themeManager.Current.TextMuted, 13)
        for _, p in ipairs(searchIconParts) do
            if p:IsA("UIStroke") then
                themeManager:Bind(p, { Color = "TextMuted" })
            else
                themeManager:Bind(p, { BackgroundColor3 = "TextMuted" })
            end
        end

        local searchBox = Base.Create("TextBox", {
            Name = "SearchInput",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(30, 0),
            Size = UDim2.new(1, isMobile and -40 or -82, 1, 0),
            Font = Enum.Font.Gotham,
            Text = "",
            PlaceholderText = "Search UI...",
            TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Left,
            ClearTextOnFocus = false,
            ClipsDescendants = true,
            ZIndex = 18,
        }, searchWrap)
        themeManager:Bind(searchBox, {
            TextColor3 = "TextPrimary",
            PlaceholderColor3 = "TextMuted",
        })

        local shortcutHint = Base.Create("TextLabel", {
            Name = "CtrlFHint",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -8, 0.5, 0),
            Size = UDim2.fromOffset(44, 18),
            Font = Enum.Font.GothamSemibold,
            Text = "Ctrl+F",
            TextSize = 10,
            BorderSizePixel = 0,
            ZIndex = 18,
        }, searchWrap)
        Base.Corner(shortcutHint, 5)
        themeManager:Bind(shortcutHint, {
            BackgroundColor3 = "ElementBackground",
            TextColor3 = "TextMuted",
        })
        Base.Stroke(shortcutHint, themeManager, "Border", 1)
        -- No Ctrl+F on touch devices
        if isMobile then
            shortcutHint.Parent = nil
        end

        local clearSearchBtn = Base.Create("TextButton", {
            Name = "ClearSearch",
            Text = "",
            AutoButtonColor = false,
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -8, 0.5, 0),
            Size = UDim2.fromOffset(18, 18),
            Visible = false,
            BorderSizePixel = 0,
            ZIndex = 19,
        }, searchWrap)
        Base.Corner(clearSearchBtn, 99)
        themeManager:Bind(clearSearchBtn, { BackgroundColor3 = "ElementHover" })
        local _, clearParts = Icons.CreateProcedural("close", clearSearchBtn, themeManager.Current.TextSecondary, 8)
        for _, p in ipairs(clearParts) do
            themeManager:Bind(p, { BackgroundColor3 = "TextSecondary" })
        end

        -- Window Control Buttons (Minimize, Maximize, Close)
        local controlsRow = Base.Create("Frame", {
            Name = "WindowControls",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -14, 0.5, 0),
            Size = UDim2.fromOffset(96, 28),
            BackgroundTransparency = 1,
            ZIndex = 17,
        }, header)

        Base.Create("UIListLayout", {
            FillDirection = Enum.FillDirection.Horizontal,
            HorizontalAlignment = Enum.HorizontalAlignment.Right,
            VerticalAlignment = Enum.VerticalAlignment.Center,
            Padding = UDim.new(0, 6),
        }, controlsRow)

        local function createControlBtn(name, iconName, hoverBg, hoverIconColor)
            local btn = Base.Create("TextButton", {
                Name = name,
                Text = "",
                AutoButtonColor = false,
                Size = UDim2.fromOffset(28, 28),
                BorderSizePixel = 0,
                ZIndex = 18,
            }, controlsRow)
            Base.Corner(btn, 8)
            themeManager:Bind(btn, { BackgroundColor3 = "ElementBackground" })
            Base.Stroke(btn, themeManager, "Border", 1)

            local _, iconParts = Icons.CreateProcedural(iconName, btn, themeManager.Current.TextSecondary, 11)
            for _, p in ipairs(iconParts) do
                if p:IsA("UIStroke") then
                    themeManager:Bind(p, { Color = "TextSecondary" })
                else
                    themeManager:Bind(p, { BackgroundColor3 = "TextSecondary" })
                end
            end

            btn.MouseEnter:Connect(function()
                Animator.Tween(btn, {
                    BackgroundColor3 = hoverBg or themeManager.Current.ElementHover,
                }, Animator.Presets.Fast)
                if hoverIconColor then
                    for _, p in ipairs(iconParts) do
                        if p:IsA("UIStroke") then
                            Animator.Tween(p, { Color = hoverIconColor }, Animator.Presets.Fast)
                        else
                            Animator.Tween(p, { BackgroundColor3 = hoverIconColor }, Animator.Presets.Fast)
                        end
                    end
                end
            end)

            btn.MouseLeave:Connect(function()
                Animator.Tween(btn, {
                    BackgroundColor3 = themeManager.Current.ElementBackground,
                }, Animator.Presets.Fast)
                for _, p in ipairs(iconParts) do
                    if p:IsA("UIStroke") then
                        Animator.Tween(p, { Color = themeManager.Current.TextSecondary }, Animator.Presets.Fast)
                    else
                        Animator.Tween(p, { BackgroundColor3 = themeManager.Current.TextSecondary }, Animator.Presets.Fast)
                    end
                end
            end)

            return btn
        end

        local minBtn = createControlBtn("MinimizeBtn", "minimize")
        local maxBtn = createControlBtn("MaximizeBtn", "maximize")
        local closeBtn = createControlBtn("CloseBtn", "close", Color3.fromRGB(254, 226, 226), Color3.fromRGB(220, 38, 38))

        -- =========================================================================
        -- BODY: LEFT SIDEBAR + MAIN CONTENT AREA
        -- =========================================================================
        local body = Base.Create("Frame", {
            Name = "Body",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(0, P.HeaderH),
            Size = UDim2.new(1, 0, 1, -P.HeaderH),
            ZIndex = 14,
        }, shell)

        local sidebar = Base.Create("Frame", {
            Name = "Sidebar",
            Size = UDim2.new(0, P.SidebarW, 1, 0),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = 15,
        }, body)

        -- Rounded bottom-left corner matching the window shell, flat on top & right joins
        local sidebarBg = Base.Create("Frame", {
            Name = "SidebarBg",
            Size = UDim2.fromScale(1, 1),
            BorderSizePixel = 0,
            ZIndex = 14,
        }, sidebar)
        Base.Corner(sidebarBg, WINDOW_RADIUS)
        themeManager:Bind(sidebarBg, { BackgroundColor3 = "SidebarBackground" })

        local sidebarTopPatch = Base.Create("Frame", {
            Name = "SidebarTopPatch",
            Position = UDim2.fromOffset(0, 0),
            Size = UDim2.new(1, 0, 0, WINDOW_RADIUS),
            BorderSizePixel = 0,
            ZIndex = 14,
        }, sidebar)
        themeManager:Bind(sidebarTopPatch, { BackgroundColor3 = "SidebarBackground" })

        local sidebarBottomRightPatch = Base.Create("Frame", {
            Name = "SidebarBottomRightPatch",
            AnchorPoint = Vector2.new(1, 1),
            Position = UDim2.fromScale(1, 1),
            Size = UDim2.fromOffset(WINDOW_RADIUS, WINDOW_RADIUS),
            BorderSizePixel = 0,
            ZIndex = 14,
        }, sidebar)
        themeManager:Bind(sidebarBottomRightPatch, { BackgroundColor3 = "SidebarBackground" })

        local sidebarBorder = Base.Create("Frame", {
            Name = "RightBorder",
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.fromScale(1, 0),
            Size = UDim2.new(0, 1, 1, 0),
            BorderSizePixel = 0,
            ZIndex = 16,
        }, sidebar)
        themeManager:Bind(sidebarBorder, { BackgroundColor3 = "Divider" })

        local sidebarList = Base.Create("ScrollingFrame", {
            Name = "TabList",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(0, 4),
            Size = UDim2.new(1, -1, 1, -54),
            ScrollBarThickness = 2,
            CanvasSize = UDim2.fromScale(0, 0),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            BorderSizePixel = 0,
            ZIndex = 16,
        }, sidebar)
        if isMobile then
            Base.Padding(sidebarList, 8, 8, 6, 8)
        else
            Base.Padding(sidebarList, 10, 12, 8, 12)
        end
        themeManager:Bind(sidebarList, { ScrollBarImageColor3 = "BorderStrong" })
        Base.Create("UIListLayout", {
            FillDirection = Enum.FillDirection.Vertical,
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, 4),
        }, sidebarList)

        -- Sidebar Footer (Theme & Toggle Key Pill)
        local sidebarFooter = Base.Create("Frame", {
            Name = "Footer",
            AnchorPoint = Vector2.new(0, 1),
            Position = UDim2.fromScale(0, 1),
            Size = UDim2.new(1, -1, 0, 48),
            BackgroundTransparency = 1,
            ZIndex = 16,
        }, sidebar)

        local footerTopLine = Base.Create("Frame", {
            Size = UDim2.new(1, -20, 0, 1),
            Position = UDim2.fromOffset(10, 0),
            BorderSizePixel = 0,
            ZIndex = 16,
        }, sidebarFooter)
        themeManager:Bind(footerTopLine, { BackgroundColor3 = "Divider" })

        local footerText = Base.Create("TextLabel", {
            Name = "FooterInfo",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(14, 6),
            Size = UDim2.new(1, -28, 1, -10),
            Font = Enum.Font.GothamMedium,
            Text = "",
            TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            ZIndex = 16,
        }, sidebarFooter)
        themeManager:Bind(footerText, { TextColor3 = "TextMuted" })

        local function refreshFooterText()
            if isMobile then
                footerText.Text = themeManager.CurrentName
                return
            end
            local keyName = KeybindManager.FormatKey(self.KeybindManager:GetToggleKey())
            footerText.Text = string.format("%s  •  [%s]", themeManager.CurrentName, keyName)
        end
        refreshFooterText()
        themeManager:OnThemeChanged(function(newThemeName)
            refreshFooterText()
            if self.RememberPosition then
                self.Config:SaveState({
                    Theme = newThemeName,
                })
            end
        end)

        -- Content Container (inset cleanly so scrolling stays inside the bottom-right corner)
        local contentContainer = Base.Create("Frame", {
            Name = "ContentArea",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(P.SidebarW, 0),
            Size = UDim2.new(1, -(P.SidebarW + 2), 1, -8),
            ClipsDescendants = true,
            ZIndex = 15,
        }, body)

        -- Empty search state overlay
        local emptySearch = Base.Create("TextLabel", {
            Name = "EmptySearch",
            BackgroundTransparency = 1,
            Size = UDim2.fromScale(1, 1),
            Font = Enum.Font.GothamMedium,
            Text = "No matching tabs or components found.",
            TextSize = 13,
            Visible = false,
            ZIndex = 18,
        }, contentContainer)
        themeManager:Bind(emptySearch, { TextColor3 = "TextMuted" })

        self._header = header
        self._body = body
        self._sidebarList = sidebarList
        self._contentContainer = contentContainer
        self._searchBox = searchBox
        self._emptySearch = emptySearch
        self._refreshFooter = refreshFooterText

        -- =========================================================================
        -- DRAGGING (Smooth)
        -- =========================================================================
        local dragging = false
        local dragStartPos = nil
        local windowStartPos = nil

        header.InputBegan:Connect(function(input)
            if self._isMaximized then return end
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                -- Don't drag if clicking inside searchBox
                if UserInputService and UserInputService:GetFocusedTextBox() == searchBox then
                    return
                end
                dragging = true
                dragStartPos = input.Position
                windowStartPos = main.Position
            end
        end)

        if UserInputService then
            table.insert(self._connections, UserInputService.InputChanged:Connect(function(input)
                if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                    local delta = input.Position - dragStartPos
                    local scale = math.max(0.3, self._uiScale.Scale)
                    main.Position = UDim2.new(
                        windowStartPos.X.Scale,
                        windowStartPos.X.Offset + math.floor(delta.X / scale),
                        windowStartPos.Y.Scale,
                        windowStartPos.Y.Offset + math.floor(delta.Y / scale)
                    )
                end
            end))

            table.insert(self._connections, UserInputService.InputEnded:Connect(function(input)
                if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
                    dragging = false
                    if not self._isMaximized then
                        self._savedPos = main.Position
                    end
                end
            end))
        end

        -- =========================================================================
        -- SEARCH BAR + CTRL+F SHORTCUT
        -- =========================================================================
        local function applySearch(query)
            local trimmed = query or ""
            local hasText = #trimmed > 0
            clearSearchBtn.Visible = hasText
            shortcutHint.Visible = not hasText and (not UserInputService or UserInputService:GetFocusedTextBox() ~= searchBox)

            local totalMatches = 0
            local firstMatchingTab = nil
            local activeHasMatch = false

            for _, tab in ipairs(self._tabs) do
                local m = tab:ApplyFilter(trimmed)
                totalMatches = totalMatches + m
                if m > 0 then
                    if not firstMatchingTab then
                        firstMatchingTab = tab
                    end
                    if tab == self._activeTab then
                        activeHasMatch = true
                    end
                end
            end

            if hasText then
                emptySearch.Visible = totalMatches == 0
                if not activeHasMatch and firstMatchingTab then
                    self:SelectTab(firstMatchingTab)
                end
            else
                emptySearch.Visible = false
            end
        end

        searchBox:GetPropertyChangedSignal("Text"):Connect(function()
            applySearch(searchBox.Text)
        end)

        searchBox.Focused:Connect(function()
            shortcutHint.Visible = false
            Animator.Tween(searchStroke, { Color = themeManager.Current.BorderAccent }, Animator.Presets.Fast)
            Animator.Tween(searchWrap, { Size = UDim2.fromOffset(P.SearchWFocus, 32) }, Animator.Presets.Snappy)
        end)

        searchBox.FocusLost:Connect(function()
            shortcutHint.Visible = #searchBox.Text == 0
            Animator.Tween(searchStroke, { Color = themeManager.Current.Border }, Animator.Presets.Fast)
            Animator.Tween(searchWrap, { Size = UDim2.fromOffset(P.SearchW, 32) }, Animator.Presets.Snappy)
        end)

        clearSearchBtn.MouseButton1Click:Connect(function()
            searchBox.Text = ""
            searchBox:CaptureFocus()
        end)

        self.KeybindManager:OnSearchShortcut(function()
            if self._destroyed then return end
            if not self._isVisible then
                self:SetVisible(true)
            end
            if self._isMinimized then
                self:SetMinimized(false)
            end
            searchBox:CaptureFocus()
        end)

        -- =========================================================================
        -- WINDOW CONTROLS (MINIMIZE / MAXIMIZE / CLOSE)
        -- =========================================================================
        self._pill = MiniPill.new(library.ScreenGui, {
            ServerLabel = opts.ServerLabel,
            UserName = opts.UserName,
        })
        self._pill:OnEyeClick(function()
            if not self._destroyed then
                self:SetVisible(not self._isVisible)
            end
        end)

        minBtn.MouseButton1Click:Connect(function()
            self:Minimize()
        end)

        maxBtn.MouseButton1Click:Connect(function()
            self:SetMaximized(not self._isMaximized)
        end)

        closeBtn.MouseButton1Click:Connect(function()
            -- Mobile has no toggle key: close tucks the window into the pill instead
            if isMobile and not self.DestroyOnClose then
                self:Minimize()
                return
            end

            self._pillActive = false
            if self._pill then
                self._pill:Hide()
            end
            if self.DestroyOnClose then
                self:Destroy()
            else
                self:SetVisible(false)
                if self.Notifications then
                    local toggleKeyName = KeybindManager.FormatKey(self.KeybindManager:GetToggleKey())
                    self.Notifications:Notify({
                        Title = self.Title .. " Minimized",
                        Content = "Press " .. toggleKeyName .. " to reopen the interface.",
                        Type = "Info",
                        Duration = 3,
                    })
                end
            end
        end)

        self.KeybindManager:OnToggleUI(function()
            if not self._destroyed then
                self:Toggle()
            end
        end)

        -- =========================================================================
        -- RESPONSIVE AUTO-SCALING
        -- =========================================================================
        self:_setupAutoScale()

        -- Opening entrance animation
        animScale.Scale = 0.94
        Animator.Tween(animScale, { Scale = 1 }, Animator.Presets.WindowOpen)

        return self
    end

    function Window:_setupAutoScale()
        local function recalcScale()
            if self._destroyed or not self._uiScale then return end
            local vp = Services.GetViewport()
            local factor = 1

            if not self.AutoScale then
                factor = 1
            elseif self.IsMobile then
                -- Fit the whole window inside ~82% x 80% of the screen
                local base = self._baseSize
                if base.X.Scale == 0 and base.Y.Scale == 0 then
                    local fitW = (vp.X * 0.82) / math.max(1, base.X.Offset)
                    local fitH = (vp.Y * 0.80) / math.max(1, base.Y.Offset)
                    factor = math.clamp(math.min(fitW, fitH), 0.5, 1)
                end
            else
                local minDim = math.min(vp.X, vp.Y)
                if vp.X < 900 or minDim < 580 then
                    factor = math.clamp(vp.X / 880, 0.62, 0.95)
                elseif vp.X > 2400 then
                    factor = 1.15
                end
            end

            local s = math.max(0.3, factor * self._userScale)
            self._uiScale.Scale = s
            -- UIScale shrinks from the top-left corner, so grow the root by 1/s.
            -- This keeps the root exactly covering the screen and the window centered.
            self._rootLayer.Size = UDim2.fromScale(1 / s, 1 / s)
        end

        recalcScale()
        if Workspace then
            local cam = Workspace.CurrentCamera
            if cam then
                table.insert(self._connections, cam:GetPropertyChangedSignal("ViewportSize"):Connect(recalcScale))
            end
            table.insert(self._connections, Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
                local newCam = Workspace.CurrentCamera
                if newCam then
                    table.insert(self._connections, newCam:GetPropertyChangedSignal("ViewportSize"):Connect(recalcScale))
                    recalcScale()
                end
            end))
        end
        self._recalcScale = recalcScale
    end

    function Window:SetScale(scaleMultiplier)
        self._userScale = math.clamp(tonumber(scaleMultiplier) or 1, 0.5, 2.0)
        if self._recalcScale then
            self._recalcScale()
        end
    end

    -- Snap the window back to the middle of the screen
    function Window:Center(animate)
        if self._destroyed or not self.Frame then return end
        self._savedPos = CENTER
        if self._isMaximized then return end
        if animate then
            Animator.Tween(self.Frame, { Position = CENTER }, Animator.Presets.Smooth)
        else
            self.Frame.Position = CENTER
        end
    end

    function Window:SetMinimized(minimized)
        self._isMinimized = minimized == true
        if self._isMinimized then
            if not self._isMaximized then
                self._savedSize = self.Frame.Size
            end
            self._body.Visible = false
            if self._headerBottomPatch then
                self._headerBottomPatch.Visible = false
            end
            Animator.Tween(self.Frame, {
                Size = UDim2.new(self.Frame.Size.X.Scale, self.Frame.Size.X.Offset, 0, self._headerH),
            }, Animator.Presets.Snappy)
        else
            self._body.Visible = true
            if self._headerBottomPatch then
                self._headerBottomPatch.Visible = true
            end
            local targetSize = self._isMaximized and UDim2.fromScale(0.88, 0.86) or self._savedSize
            Animator.Tween(self.Frame, { Size = targetSize }, Animator.Presets.Snappy)
        end
    end

    function Window:SetMaximized(maximized)
        self._isMaximized = maximized == true
        if self._isMinimized then
            self._isMinimized = false
            self._body.Visible = true
            if self._headerBottomPatch then
                self._headerBottomPatch.Visible = true
            end
        end

        if self._isMaximized then
            self._savedPos = self.Frame.Position
            self._savedSize = self.Frame.Size
            Animator.Tween(self.Frame, {
                Position = CENTER,
                Size = UDim2.fromScale(0.88, 0.86),
            }, Animator.Presets.Smooth)
        else
            Animator.Tween(self.Frame, {
                Position = self._savedPos,
                Size = self._savedSize,
            }, Animator.Presets.Smooth)
        end
    end

    function Window:SetVisible(visible)
        if self._destroyed then return end
        self._isVisible = visible == true

        -- Keep the pill's eye and status layout synchronized with the main window.
        if self._pill and self._pillActive then
            self._pill:Sync(self._isVisible)
        end

        if self._isVisible then
            self._rootLayer.Visible = true
            self._animScale.Scale = 0.94
            Animator.Tween(self._animScale, { Scale = 1 }, Animator.Presets.WindowOpen)
        else
            Animator.Tween(self._animScale, { Scale = 0.94 }, Animator.Presets.WindowClose, function()
                if not self._isVisible and self._rootLayer then
                    self._rootLayer.Visible = false
                end
            end)
        end
    end

    function Window:Minimize()
        if self._destroyed then return end
        if not self._pill then
            self:SetMinimized(not self._isMinimized)
            return
        end
        self._pillActive = true
        self._pill:Show()
        self:SetVisible(false)
    end

    function Window:Toggle()
        self:SetVisible(not self._isVisible)
    end

    function Window:CreateTab(opts)
        local tab = Tab.new(self, opts)
        table.insert(self._tabs, tab)
        if #self._tabs == 1 then
            self:SelectTab(tab)
        end
        return tab
    end

    function Window:SelectTab(targetTab)
        if type(targetTab) == "string" then
            for _, t in ipairs(self._tabs) do
                if t.Name == targetTab then
                    targetTab = t
                    break
                end
            end
        end
        if not targetTab or type(targetTab) ~= "table" then
            return
        end

        self._activeTab = targetTab
        for _, tab in ipairs(self._tabs) do
            tab:_setActive(tab == targetTab)
        end
    end

    function Window:Notify(opts)
        if self.Notifications then
            return self.Notifications:Notify(opts)
        end
    end

    function Window:SetTheme(themeName)
        return self.ThemeManager:SetTheme(themeName, true)
    end

    function Window:SetToggleKey(keyCode)
        self.KeybindManager:SetToggleKey(keyCode)
        if self._refreshFooter then
            self._refreshFooter()
        end
    end

    function Window:Destroy()
        if self._destroyed then return end
        self._destroyed = true

        if self._pill then
            self._pill:Destroy()
            self._pill = nil
        end

        for _, conn in ipairs(self._connections) do
            if conn and conn.Connected then
                pcall(function() conn:Disconnect() end)
            end
        end
        self._connections = {}

        for _, tab in ipairs(self._tabs) do
            tab:Destroy()
        end
        self._tabs = {}

        if self._rootLayer and self._rootLayer.Parent then
            self._rootLayer:Destroy()
        end
    end

    return Window

end

__AuraModules["UI.MiniPill"] = function()
    local Services = __require("Core.Services")
    local Animator = __require("Core.Animator")
    local Base = __require("UI.Components.Base")

    local Players = Services.Players
    local RunService = Services.RunService
    local TextService = Services.TextService
    local UserInputService = Services.UserInputService or game:GetService("UserInputService")

    local MiniPill = {}
    MiniPill.__index = MiniPill

    local PILL_H = 36
    local BTN = 28
    local COMPACT_W = 76
    local TOP_GAP = 12
    local FPS_W = 54

    local C = {
        Surface = Color3.fromRGB(15, 15, 15),
        Stroke = Color3.fromRGB(65, 65, 65),
        Text = Color3.fromRGB(245, 245, 245),
        Muted = Color3.fromRGB(165, 165, 165),
        Good = Color3.fromRGB(74, 222, 128),
        Warn = Color3.fromRGB(210, 175, 90),
        Bad = Color3.fromRGB(220, 90, 90),
        Avatar = Color3.fromRGB(38, 38, 38),
    }

    local function measure(text, size, font)
        if TextService then
            local ok, vec = pcall(function()
                return TextService:GetTextSize(text, size, font, Vector2.new(1000, 100))
            end)
            if ok and vec then
                return math.ceil(vec.X)
            end
        end
        return math.ceil(#text * size * 0.58)
    end

    local function clearChildren(holder)
        for _, child in ipairs(holder:GetChildren()) do
            child:Destroy()
        end
    end

    -- Rounded rotated bar, used to hand-draw glyphs without any image asset
    local function bar(parent, w, h, cx, cy, rot, color, z)
        local f = Base.Create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromOffset(cx, cy),
            Size = UDim2.fromOffset(w, h),
            Rotation = rot,
            BackgroundColor3 = color,
            BorderSizePixel = 0,
            ZIndex = z,
        }, parent)
        Base.Corner(f, UDim.new(1, 0))
        return f
    end

    local function drawChevron(holder, dir, color)
        clearChildren(holder)
        local z = holder.ZIndex + 1
        if dir == "right" then
            bar(holder, 7, 1.8, 8.5, 5.5, 45, color, z)
            bar(holder, 7, 1.8, 8.5, 10.5, -45, color, z)
        else
            bar(holder, 7, 1.8, 7.5, 5.5, -45, color, z)
            bar(holder, 7, 1.8, 7.5, 10.5, 45, color, z)
        end
    end

    local function drawEye(holder, slashed, color)
        clearChildren(holder)
        local z = holder.ZIndex + 1

        local outline = Base.Create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromOffset(8, 8),
            Size = UDim2.fromOffset(16, 10),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = z,
        }, holder)
        Base.Corner(outline, UDim.new(1, 0))
        Base.Create("UIStroke", {
            Thickness = 1.6,
            Color = color,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        }, outline)

        local pupil = Base.Create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromOffset(8, 8),
            Size = UDim2.fromOffset(4, 4),
            BackgroundColor3 = color,
            BorderSizePixel = 0,
            ZIndex = z,
        }, holder)
        Base.Corner(pupil, UDim.new(1, 0))

        if slashed then
            -- dark under-stroke gives the "cut through the eye" look
            bar(holder, 21, 3.6, 8, 8, 45, C.Surface, z + 1)
            bar(holder, 21, 1.8, 8, 8, 45, color, z + 2)
        end
    end

    function MiniPill.new(screenGui, opts)
        opts = opts or {}
        local self = setmetatable({
            _expanded = false,
            _eyeHidden = true,
            _visible = false,
            _destroyed = false,
            _onEye = nil,
            _conns = {},
            _expandedW = COMPACT_W + 260,
            _dragging = false,
            _dragMoved = false,
            _savedPosition = nil,
        }, MiniPill)

        local localPlayer = Services.GetLocalPlayer()
        local userText = "@" .. tostring(opts.UserName or (localPlayer and localPlayer.Name) or "player")
        local serverText = tostring(opts.ServerLabel or "Server")

        local pill = Base.Create("Frame", {
            Name = "AuraMiniPill",
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.new(0.5, 0, 0, -(PILL_H + 12)),
            Size = UDim2.fromOffset(COMPACT_W, PILL_H),
            BackgroundColor3 = C.Surface,
            BackgroundTransparency = 0.04,
            BorderSizePixel = 0,
            ClipsDescendants = true,
            Visible = false,
            ZIndex = 60,
        }, screenGui)
        Base.Corner(pill, 14)
        Base.Create("UIStroke", {
            Thickness = 1,
            Color = C.Stroke,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        }, pill)

        -- Status group (fades in/out as one unit)
        local stats = Base.Create("CanvasGroup", {
            Name = "Stats",
            BackgroundTransparency = 1,
            Size = UDim2.new(0, 260, 1, 0),
            GroupTransparency = 1,
            Visible = false,
            ZIndex = 61,
        }, pill)

        local dot = Base.Create("Frame", {
            Name = "FpsDot",
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 14, 0.5, 0),
            Size = UDim2.fromOffset(8, 8),
            BackgroundColor3 = C.Good,
            BorderSizePixel = 0,
            ZIndex = 62,
        }, stats)
        Base.Corner(dot, UDim.new(1, 0))

        local fpsLabel = Base.Create("TextLabel", {
            Name = "Fps",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(28, 0),
            Size = UDim2.new(0, FPS_W, 1, 0),
            Font = Enum.Font.GothamBold,
            Text = "-- FPS",
            TextSize = 12,
            TextColor3 = C.Text,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 62,
        }, stats)

        local sep1 = Base.Create("Frame", {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 88, 0.5, 0),
            Size = UDim2.fromOffset(1, 16),
            BackgroundColor3 = C.Stroke,
            BorderSizePixel = 0,
            ZIndex = 62,
        }, stats)

        local avatar = Base.Create("ImageLabel", {
            Name = "Avatar",
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 96, 0.5, 0),
            Size = UDim2.fromOffset(24, 24),
            BackgroundColor3 = C.Avatar,
            BorderSizePixel = 0,
            Image = "",
            ZIndex = 62,
        }, stats)
        Base.Corner(avatar, UDim.new(1, 0))

        local nameLabel = Base.Create("TextLabel", {
            Name = "UserName",
            BackgroundTransparency = 1,
            Size = UDim2.new(0, 80, 1, 0),
            Font = Enum.Font.GothamMedium,
            Text = userText,
            TextSize = 12,
            TextColor3 = C.Text,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            ZIndex = 62,
        }, stats)

        local sep2 = Base.Create("Frame", {
            AnchorPoint = Vector2.new(0, 0.5),
            Size = UDim2.fromOffset(1, 16),
            BackgroundColor3 = C.Stroke,
            BorderSizePixel = 0,
            ZIndex = 62,
        }, stats)

        local serverLabel = Base.Create("TextLabel", {
            Name = "Server",
            BackgroundTransparency = 1,
            Size = UDim2.new(0, 100, 1, 0),
            Font = Enum.Font.GothamMedium,
            Text = serverText,
            TextSize = 12,
            TextColor3 = C.Text,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            ZIndex = 62,
        }, stats)

        -- Icon buttons (always pinned to the right edge)
        local function makeButton(name, rightOffset)
            local b = Base.Create("TextButton", {
                Name = name,
                Text = "",
                AutoButtonColor = false,
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, rightOffset, 0.5, 0),
                Size = UDim2.fromOffset(BTN, BTN),
                BackgroundColor3 = Color3.new(1, 1, 1),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                ZIndex = 64,
            }, pill)
            Base.Corner(b, 9)
            local holder = Base.Create("Frame", {
                Name = "Glyph",
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromOffset(16, 16),
                BackgroundTransparency = 1,
                ZIndex = 65,
            }, b)
            b.MouseEnter:Connect(function()
                b.BackgroundColor3 = Color3.fromRGB(90, 90, 90)
                Animator.Tween(b, { BackgroundTransparency = 0.72 }, Animator.Presets.Fast)
            end)
            b.MouseLeave:Connect(function()
                Animator.Tween(b, { BackgroundTransparency = 1 }, Animator.Presets.Fast)
            end)
            return b, holder
        end

        local eyeBtn, eyeHolder = makeButton("EyeButton", -8)
        local arrowBtn, arrowHolder = makeButton("ArrowButton", -(8 + BTN + 4))

        -- The status pill can be repositioned by dragging its body.
        -- Keep the icon buttons clickable and clamp the pill to the screen.
        local dragInput = nil
        local dragStart = nil
        local dragStartPosition = nil

        local function clampPosition(x, y)
            local camera = workspace.CurrentCamera
            local viewport = camera and camera.ViewportSize or Vector2.new(1920, 1080)
            local halfWidth = pill.AbsoluteSize.X * 0.5
            x = math.clamp(x, halfWidth, math.max(halfWidth, viewport.X - halfWidth))
            y = math.clamp(y, 0, math.max(0, viewport.Y - pill.AbsoluteSize.Y))
            return x, y
        end

        local function beginDrag(input)
            if input.UserInputType ~= Enum.UserInputType.MouseButton1
                and input.UserInputType ~= Enum.UserInputType.Touch then
                return
            end
            dragInput = input
            dragStart = input.Position
            dragStartPosition = pill.AbsolutePosition + Vector2.new(pill.AbsoluteSize.X * 0.5, 0)
            self._dragMoved = false
        end

        pill.InputBegan:Connect(beginDrag)
        if UserInputService then
            table.insert(self._conns, UserInputService.InputChanged:Connect(function(input)
                if not dragInput or not dragStart or not dragStartPosition then return end
                local isMouseMove = dragInput.UserInputType == Enum.UserInputType.MouseButton1
                    and input.UserInputType == Enum.UserInputType.MouseMovement
                local isTouchMove = dragInput.UserInputType == Enum.UserInputType.Touch
                    and input == dragInput
                if not isMouseMove and not isTouchMove then return end

                local delta = input.Position - dragStart
                if not self._dragMoved and delta.Magnitude < 5 then return end
                self._dragMoved = true

                local x, y = clampPosition(
                    dragStartPosition.X + delta.X,
                    dragStartPosition.Y + delta.Y
                )
                pill.Position = UDim2.fromOffset(x, y)
                self._savedPosition = pill.Position
            end))
            table.insert(self._conns, UserInputService.InputEnded:Connect(function(input)
                if input == dragInput
                    or input.UserInputType == Enum.UserInputType.MouseButton1 then
                    dragInput = nil
                    dragStart = nil
                    dragStartPosition = nil
                    if self._dragMoved then
                        task.defer(function()
                            self._dragMoved = false
                        end)
                    end
                end
            end))
        end

        self._pill = pill
        self._stats = stats
        self._dot = dot
        self._fpsLabel = fpsLabel
        self._avatar = avatar
        self._nameLabel = nameLabel
        self._serverLabel = serverLabel
        self._sep2 = sep2
        self._eyeHolder = eyeHolder
        self._arrowHolder = arrowHolder
        self._serverText = serverText
        self._userText = userText

        drawChevron(arrowHolder, "right", C.Text)
        drawEye(eyeHolder, true, C.Text)

        -- Positions depend on measured text, so layout is a function
        function self:_layout()
            local nameW = measure(self._userText, 12, Enum.Font.GothamMedium) + 4
            local serverW = measure(self._serverText, 12, Enum.Font.GothamMedium) + 4
            local nameX = 96 + 24 + 7
            local sepX = nameX + nameW + 8
            local serverX = sepX + 9

            nameLabel.Position = UDim2.fromOffset(nameX, 0)
            nameLabel.Size = UDim2.new(0, nameW, 1, 0)
            sep2.Position = UDim2.new(0, sepX, 0.5, 0)
            serverLabel.Position = UDim2.fromOffset(serverX, 0)
            serverLabel.Size = UDim2.new(0, serverW, 1, 0)

            local statsW = serverX + serverW + 10
            stats.Size = UDim2.new(0, statsW, 1, 0)
            self._expandedW = statsW + COMPACT_W
        end
        self:_layout()

        eyeBtn.MouseButton1Click:Connect(function()
            if self._onEye then
                Services.SafeCall(self._onEye)
            end
        end)
        arrowBtn.MouseButton1Click:Connect(function()
            self:SetExpanded(not self._expanded)
        end)

        -- FPS sampling (only while the bar is actually visible)
        if RunService then
            local acc, frames = 0, 0
            table.insert(self._conns, RunService.Heartbeat:Connect(function(dt)
                if not self._visible or not self._expanded then
                    return
                end
                acc = acc + dt
                frames = frames + 1
                if acc >= 0.5 then
                    local fps = math.floor(frames / acc + 0.5)
                    acc, frames = 0, 0
                    fpsLabel.Text = tostring(fps) .. " FPS"
                    dot.BackgroundColor3 = fps >= 50 and C.Good or (fps >= 30 and C.Warn or C.Bad)
                end
            end))
        end

        -- Avatar headshot (async, safe to fail)
        Services.Spawn(function()
            if not localPlayer or not Players then
                return
            end
            local ok, content = pcall(function()
                return Players:GetUserThumbnailAsync(
                    localPlayer.UserId,
                    Enum.ThumbnailType.HeadShot,
                    Enum.ThumbnailSize.Size48x48
                )
            end)
            if ok and content and not self._destroyed then
                avatar.Image = content
            end
        end)

        -- Experience name as server label (async) unless caller supplied one
        if not opts.ServerLabel then
            Services.Spawn(function()
                local ok, info = pcall(function()
                    return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId)
                end)
                if self._destroyed then
                    return
                end
                local label = (ok and info and info.Name) or "Server"
                self:SetServerLabel(label)
            end)
        end

        return self
    end

    function MiniPill:SetServerLabel(text)
        text = tostring(text or "")
        if #text > 30 then
            text = string.sub(text, 1, 29) .. "…"
        end
        self._serverText = text
        self._serverLabel.Text = text
        self:_layout()
        if self._expanded then
            Animator.Tween(self._pill, {
                Size = UDim2.fromOffset(self._expandedW, PILL_H),
            }, Animator.Presets.Smooth)
        end
    end

    function MiniPill:SetEyeHidden(hidden)
        self._eyeHidden = hidden == true
        drawEye(self._eyeHolder, self._eyeHidden, C.Text)
    end

    function MiniPill:SetExpanded(expanded, instant)
        self._expanded = expanded == true
        drawChevron(self._arrowHolder, self._expanded and "left" or "right", C.Text)

        local targetW = self._expanded and self._expandedW or COMPACT_W
        local targetSize = UDim2.fromOffset(targetW, PILL_H)

        if self._expanded then
            self._stats.Visible = true
        end

        if instant then
            self._pill.Size = targetSize
            self._stats.GroupTransparency = self._expanded and 0 or 1
            self._stats.Visible = self._expanded
            return
        end

        Animator.Tween(self._pill, { Size = targetSize }, Animator.Presets.Smooth)
        Animator.Tween(self._stats, {
            GroupTransparency = self._expanded and 0 or 1,
        }, Animator.Presets.Smooth, function()
            if not self._expanded and self._stats then
                self._stats.Visible = false
            end
        end)
    end

    -- Mirror the main window: visible -> open eye + bar, hidden -> slashed eye + compact
    function MiniPill:Sync(windowVisible)
        self:SetEyeHidden(not windowVisible)
        self:SetExpanded(windowVisible)
    end

    function MiniPill:OnEyeClick(fn)
        self._onEye = fn
    end

    function MiniPill:Show()
        if self._destroyed then return end
        self._visible = true
        self._pill.Visible = true
        local targetPosition = self._savedPosition or UDim2.new(0.5, 0, 0, TOP_GAP)
        Animator.Tween(self._pill, {
            Position = targetPosition,
        }, Animator.Presets.Spring)
    end

    function MiniPill:Hide()
        if self._destroyed or not self._visible then return end
        self._visible = false
        if not self._savedPosition then
            self._savedPosition = UDim2.new(0.5, 0, 0, TOP_GAP)
        end
        Animator.Tween(self._pill, {
            Position = UDim2.new(self._savedPosition.X.Scale, self._savedPosition.X.Offset,
                0, -(PILL_H + 12)),
        }, Animator.Presets.WindowClose, function()
            if not self._visible and self._pill then
                self._pill.Visible = false
            end
        end)
    end

    function MiniPill:Destroy()
        if self._destroyed then return end
        self._destroyed = true
        for _, conn in ipairs(self._conns) do
            if conn and conn.Connected then
                conn:Disconnect()
            end
        end
        self._conns = {}
        if self._pill and self._pill.Parent then
            self._pill:Destroy()
        end
    end

    return MiniPill
end

-- Entrypoint
--[[
    AuraUI - Luxury White Roblox UI Library
    Main entry point exposing Window creation, Theme management,
    Config Save/Load/Export/Import, Notification Queue, Keybind management,
    UI Scaling, and full lifecycle teardown.
]]

local Services = __require("Core.Services")
local Themes = __require("Core.Themes")
local Config = __require("Core.Config")
local KeybindManager = __require("Core.KeybindManager")
local Notifications = __require("UI.Notifications")
local Window = __require("UI.Window")

local AuraUI = {}
AuraUI.__index = AuraUI
AuraUI.Version = "v1.0.0"

local function createLibraryInstance()
    local lib = setmetatable({
        Version = AuraUI.Version,
        _windows = {},
        _destroyed = false,
    }, AuraUI)

    lib.ErrorHandler = function(errMsg)
        warn("[AuraUI] Error: " .. tostring(errMsg))
        if lib.Notifications then
            lib.Notifications:Notify({
                Title = "AuraUI Error",
                Content = tostring(errMsg),
                Type = "Error",
                Duration = 5,
            })
        end
    end

    -- Mount dedicated ScreenGui safely
    local gui = Instance.new("ScreenGui")
    gui.Name = "AuraUI_" .. Services.GenerateUID()
    gui.ResetOnSpawn = false
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.IgnoreGuiInset = true
    Services.ProtectGui(gui)
    gui.Parent = Services.GetGuiParent()

    lib.ScreenGui = gui
    lib.ThemeManager = Themes.CreateManager("Luxury White")
    lib.Config = Config.new("AuraUI/Configs")
    lib.KeybindManager = KeybindManager.new(lib.ErrorHandler)
    lib.Notifications = Notifications.new(gui, lib.ThemeManager)

    return lib
end

-- Create singleton-friendly library object (also supports AuraUI.new() if multiple isolated instances are needed)
local DefaultInstance = createLibraryInstance()

function DefaultInstance.new()
    return createLibraryInstance()
end

function AuraUI:CreateWindow(opts)
    if self._destroyed then
        error("[AuraUI] Cannot create window on a destroyed library instance")
    end
    opts = opts or {}
    if opts.ConfigFolder then
        self.Config:SetFolder(opts.ConfigFolder)
    end
    local win = Window.new(self, opts)
    table.insert(self._windows, win)
    return win
end

function AuraUI:Notify(opts)
    if self.Notifications then
        return self.Notifications:Notify(opts)
    end
end

function AuraUI:SetTheme(themeName)
    return self.ThemeManager:SetTheme(themeName, true)
end

function AuraUI:GetThemes()
    return self.ThemeManager:GetThemeNames()
end

function AuraUI:RegisterTheme(name, themeTable)
    return self.ThemeManager:RegisterTheme(name, themeTable)
end

function AuraUI:SaveConfig(name)
    local meta = {
        Theme = self.ThemeManager.CurrentName,
    }
    return self.Config:Save(name or "Default", meta)
end

function AuraUI:LoadConfig(name)
    local ok, metaOrErr = self.Config:Load(name or "Default")
    if ok and type(metaOrErr) == "table" then
        if metaOrErr.Theme then
            self:SetTheme(metaOrErr.Theme)
        end
        -- Window position is intentionally not restored: the menu always stays centered.
    end
    return ok, metaOrErr
end

function AuraUI:DeleteConfig(name)
    return self.Config:Delete(name)
end

function AuraUI:GetConfigs()
    return self.Config:List()
end

function AuraUI:ExportConfig()
    return self.Config:Export({
        Theme = self.ThemeManager.CurrentName,
    })
end

function AuraUI:ImportConfig(jsonString)
    return self.Config:Import(jsonString)
end

function AuraUI:GetFlags()
    return self.Config:GetFlags()
end

function AuraUI:SetToggleKey(keyCode)
    self.KeybindManager:SetToggleKey(keyCode)
    for _, win in ipairs(self._windows) do
        if win._refreshFooter then
            win._refreshFooter()
        end
    end
end

function AuraUI:ToggleUI()
    for _, win in ipairs(self._windows) do
        win:Toggle()
    end
end

function AuraUI:SetVisible(visible)
    for _, win in ipairs(self._windows) do
        win:SetVisible(visible)
    end
end

function AuraUI:SetScale(scale)
    for _, win in ipairs(self._windows) do
        win:SetScale(scale)
    end
end

function AuraUI:CenterWindows(animate)
    for _, win in ipairs(self._windows) do
        win:Center(animate)
    end
end

function AuraUI:Destroy()
    if self._destroyed then return end
    self._destroyed = true

    for _, win in ipairs(self._windows) do
        win:Destroy()
    end
    self._windows = {}

    if self.KeybindManager then
        self.KeybindManager:Destroy()
    end
    if self.Notifications then
        self.Notifications:Destroy()
    end
    if self.Config then
        self.Config:Destroy()
    end
    if self.ThemeManager then
        self.ThemeManager:Destroy()
    end
    if self.ScreenGui and self.ScreenGui.Parent then
        self.ScreenGui:Destroy()
    end
end

return DefaultInstance
