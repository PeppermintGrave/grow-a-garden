-- PeppermintGrave | Garden Harvester
-- © PeppermintGrave • All Rights Reserved

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer
local GameEvents = ReplicatedStorage:WaitForChild("GameEvents")
local Collect = GameEvents:WaitForChild("Crops"):WaitForChild("Collect")

local env = getgenv and getgenv() or _G
if env.AutoCollectUnload then pcall(env.AutoCollectUnload) end

local alive, enabled = true, false
local batchSize, batchDelay, scanDelay = 20, 0.1, 1
local buyDelay = 1
local selected, total = {}, 0

local function getPlants()
    local farms = workspace:FindFirstChild("Farm")
    if not farms then return nil end

    for _, farm in farms:GetChildren() do
        local important = farm:FindFirstChild("Important")
        local data = important and important:FindFirstChild("Data")
        local owner = data and data:FindFirstChild("Owner")

        if owner and owner.Value == LocalPlayer.Name then
            return important:FindFirstChild("Plants_Physical")
        end
    end

    return nil
end

local function getReady()
    local ready, seen = {}, {}
    local plants = getPlants()
    if not plants then return ready, false end

    for _, item in plants:GetDescendants() do
        if item:IsA("ProximityPrompt") and item.Enabled then
            local crop = item:FindFirstAncestorOfClass("Model")

            if crop and not seen[crop] then
                seen[crop] = true
                table.insert(ready, crop)
            end
        end
    end

    return ready, true
end

local function matches(crop)
    return next(selected) == nil or selected[crop.Name] == true
end

local function collect(ready)
    local queue = {}
    for _, crop in ready do
        if matches(crop) then table.insert(queue, crop) end
    end

    for i = 1, #queue, batchSize do
        if not (alive and enabled) then return end

        local batch = {}
        for j = i, math.min(i + batchSize - 1, #queue) do
            if queue[j] and queue[j].Parent then
                table.insert(batch, queue[j])
            end
        end

        if #batch > 0 then
            Collect:FireServer(batch)
            total += #batch
            task.wait(batchDelay)
        end
    end
end

-- Shops are read from the game's own shop GUIs, so new items appear by themselves
local shops = {
    {title = "Seeds", gui = "Seed_Shop", remote = "BuySeedStock", prefix = {"Shop"}},
    {title = "Gears", gui = "Gear_Shop", remote = "BuyGearStock", prefix = {}},
    {title = "Eggs", gui = "PetShop_UI", remote = "BuyPetEgg", prefix = {}},
}

local function scanShop(shop)
    local items = {}
    local screen = LocalPlayer.PlayerGui:FindFirstChild(shop.gui)
    if not screen then return items, false end

    for _, frame in screen:GetDescendants() do
        if frame.Name == "Main_Frame" then
            local label = frame:FindFirstChild("Stock_Text")
            local name = frame.Parent.Name
            if label and not name:find("Template") then
                items[name] = tonumber((label.Text:gsub(",", "")):match("%d+")) or 0
            end
        end
    end

    return items, true
end

local function buyShop(shop)
    local remote = GameEvents:FindFirstChild(shop.remote)
    if not remote then return end

    for name, stock in (scanShop(shop)) do
        local wanted = next(shop.selected) == nil or shop.selected[name]
        local last = shop.tried[name]

        if stock == 0 then
            shop.tried[name] = nil
        -- wait 10s before retrying a purchase that did not change the stock
        elseif wanted and not (last and last.stock == stock and os.clock() - last.time < 10) then
            for _ = 1, math.min(stock, 100) do
                if not (alive and shop.enabled) then return end
                local args = table.clone(shop.prefix)
                table.insert(args, name)
                remote:FireServer(table.unpack(args))
                task.wait(0.1)
            end
            shop.tried[name] = {stock = stock, time = os.clock()}
        end
    end
end

-- UI helpers (paper and ink)
local PAPER, CARD, INK = Color3.fromRGB(247,238,215), Color3.fromRGB(255,250,235), Color3.fromRGB(62,44,32)
local LEAF, SUN, SOIL = Color3.fromRGB(120,176,82), Color3.fromRGB(244,194,72), Color3.fromRGB(176,124,84)
local touch = UIS.TouchEnabled and not UIS.KeyboardEnabled
local ROW = touch and 46 or 38
local connections = {}

local FONT = Font.fromEnum(Enum.Font.PatrickHand) -- built-in fallback
pcall(function()
    local getAsset = getcustomasset or getsynasset
    if not isfile("PatrickHand.ttf") then
        writefile("PatrickHand.ttf", game:HttpGet("https://raw.githubusercontent.com/PeppermintGrave/test/main/PatrickHand-Regular.ttf"))
    end
    writefile("PatrickHand.json", game:GetService("HttpService"):JSONEncode({
        name = "PatrickHand",
        faces = {{name = "Regular", weight = 400, style = "normal", assetId = getAsset("PatrickHand.ttf")}},
    }))
    FONT = Font.new(getAsset("PatrickHand.json"))
end)

local function connect(signal, fn)
    local c = signal:Connect(fn)
    table.insert(connections, c)
    return c
end

local function new(class, props, parent)
    local o = Instance.new(class)
    for k, v in props do o[k] = v end
    o.Parent = parent
    return o
end

local function corner(o, r) new("UICorner", {CornerRadius = r or UDim.new(0, 8)}, o) end

local function ink(o, thickness)
    new("UIStroke", {Color = INK, Thickness = thickness or 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, o)
end

local function tween(o, t, props, style)
    local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quint), props)
    tw:Play()
    return tw
end

local function text(class, str, parent, props)
    local o = new(class, {
        BackgroundTransparency = 1, Text = str, TextColor3 = INK, FontFace = FONT, TextSize = 19,
        TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.fromScale(1, 1),
    }, parent)
    for k, v in props or {} do o[k] = v end
    return o
end

local function button(str, parent, props)
    local b = text("TextButton", str, parent, {BackgroundTransparency = 0, BackgroundColor3 = CARD, AutoButtonColor = false})
    for k, v in props or {} do b[k] = v end
    corner(b)
    ink(b)
    local sc = new("UIScale", {}, b)
    connect(b.MouseButton1Down, function() tween(sc, 0.08, {Scale = 0.95}) end)
    connect(b.MouseButton1Up, function() tween(sc, 0.25, {Scale = 1}, Enum.EasingStyle.Back) end)
    connect(b.MouseLeave, function() tween(sc, 0.2, {Scale = 1}) end)
    return b
end

local function isPress(i)
    return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch
end

local gui = new("ScreenGui", {Name = "GardenHarvester", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling},
    gethui and gethui() or LocalPlayer:WaitForChild("PlayerGui"))

local function drag(handle, target, onTap)
    local start, origin, input, moved
    connect(handle.InputBegan, function(i)
        if isPress(i) then
            input, start, origin, moved = i, i.Position, target.Position, false
        end
    end)
    connect(UIS.InputChanged, function(i)
        if input and (i == input or i.UserInputType == Enum.UserInputType.MouseMovement) then
            local d = i.Position - start
            moved = moved or d.Magnitude > 6
            local area = gui.AbsoluteSize
            local x = math.clamp(origin.X.Scale * area.X + origin.X.Offset + d.X, 30, area.X - 30)
            local y = math.clamp(origin.Y.Scale * area.Y + origin.Y.Offset + d.Y, 30, area.Y - 30)
            target.Position = UDim2.fromOffset(x, y)
        end
    end)
    connect(UIS.InputEnded, function(i)
        if input and isPress(i) then
            input = nil
            if onTap and not moved then onTap() end
        end
    end)
end

local ok, thumb = pcall(function()
    return Players:GetUserThumbnailAsync(LocalPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
end)

local function avatar(parent, size, pos)
    local img = new("ImageLabel", {Image = ok and thumb or "", Size = UDim2.fromOffset(size, size),
        Position = pos, BackgroundColor3 = SUN}, parent)
    corner(img, UDim.new(1, 0))
    ink(img, 2.5)
    return img
end

local window = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1}, gui)
local shadow = new("Frame", {Size = UDim2.fromScale(1, 1), Position = UDim2.fromOffset(6, 7),
    BackgroundColor3 = INK, BackgroundTransparency = 0.6}, window)
corner(shadow, UDim.new(0, 14))
local panel = new("Frame", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = PAPER, Active = true}, window)
corner(panel, UDim.new(0, 14))
ink(panel, 3)
local winScale = new("UIScale", {Scale = 0}, window)

local header = new("Frame", {Size = UDim2.new(1, 0, 0, 60), BackgroundTransparency = 1, Active = true}, panel)
avatar(header, 42, UDim2.fromOffset(12, 10))
text("TextLabel", LocalPlayer.DisplayName, header, {Position = UDim2.fromOffset(66, 8), Size = UDim2.new(1, -164, 0, 26),
    TextSize = 25, TextXAlignment = Enum.TextXAlignment.Left})
text("TextLabel", "Garden Harvester by PeppermintGrave", header, {Position = UDim2.fromOffset(66, 33), Size = UDim2.new(1, -164, 0, 18),
    TextSize = 17, TextTransparency = 0.3, TextXAlignment = Enum.TextXAlignment.Left})
drag(header, window)

local minimise = button("–", header, {Size = UDim2.fromOffset(36, 36), Position = UDim2.new(1, -90, 0, 12), BackgroundColor3 = SUN})
local close = button("x", header, {Size = UDim2.fromOffset(36, 36), Position = UDim2.new(1, -48, 0, 12),
    BackgroundColor3 = Color3.fromRGB(232,132,110)})

local bubble = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(46, 110),
    Size = UDim2.fromOffset(56, 56), BackgroundTransparency = 1, Active = true, Visible = false}, gui)
avatar(bubble, 56, UDim2.new())
local bubbleScale = new("UIScale", {Scale = 0}, bubble)

local open = true
local function setOpen(v)
    open = v
    if v then
        window.Visible = true
        tween(winScale, 0.45, {Scale = 1}, Enum.EasingStyle.Back)
        tween(bubbleScale, 0.2, {Scale = 0})
        task.delay(0.2, function() if open then bubble.Visible = false end end)
    else
        bubble.Visible = true
        tween(winScale, 0.25, {Scale = 0})
        tween(bubbleScale, 0.45, {Scale = 1}, Enum.EasingStyle.Back)
        task.delay(0.25, function() if not open then window.Visible = false end end)
    end
end
connect(minimise.Activated, function() setOpen(false) end)
drag(bubble, bubble, function() setOpen(true) end)
connect(UIS.InputBegan, function(i, busy)
    if not busy and i.KeyCode == Enum.KeyCode.K then setOpen(not open) end
end)

local tabs = new("Frame", {Position = UDim2.fromOffset(12, 62), Size = UDim2.new(1, -24, 0, ROW - 4), BackgroundTransparency = 1}, panel)
new("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder}, tabs)
local body = new("Frame", {Position = UDim2.fromOffset(10, ROW + 68), Size = UDim2.new(1, -20, 1, -(ROW + 100)),
    BackgroundTransparency = 1, ClipsDescendants = true}, panel)

text("TextLabel", "© PeppermintGrave • All Rights Reserved", panel, {AnchorPoint = Vector2.new(0, 1),
    Position = UDim2.new(0, 0, 1, -6), Size = UDim2.new(1, 0, 0, 18), TextSize = 16, TextTransparency = 0.35})

local function resize()
    local area = gui.AbsoluteSize
    window.Size = UDim2.fromOffset(math.min(480, area.X - 24), math.min(420, area.Y - 24))
    window.Position = UDim2.fromScale(0.5, 0.5)
end
connect(gui:GetPropertyChangedSignal("AbsoluteSize"), resize)
resize()

local current
local function tab(name)
    local page = new("ScrollingFrame", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0,
        ScrollBarThickness = 4, ScrollBarImageColor3 = SOIL, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y, Visible = false}, body)
    new("UIListLayout", {Padding = UDim.new(0, 9), SortOrder = Enum.SortOrder.LayoutOrder}, page)
    new("UIPadding", {PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 3),
        PaddingBottom = UDim.new(0, 4)}, page)
    local b = button(name, tabs, {Size = UDim2.new(1/4, -6, 1, 0)})
    local function show()
        if current then
            current.page.Visible = false
            tween(current.button, 0.2, {BackgroundColor3 = CARD})
        end
        current = {page = page, button = b}
        page.Visible, page.Position = true, UDim2.fromOffset(20, 0)
        tween(page, 0.3, {Position = UDim2.new()})
        tween(b, 0.2, {BackgroundColor3 = SUN})
    end
    connect(b.Activated, show)
    if not current then show() end
    return page
end

local function card(page, height)
    local f = new("Frame", {Size = UDim2.new(1, 0, 0, height or ROW), BackgroundColor3 = CARD}, page)
    corner(f)
    ink(f)
    return f
end

local function label(page, str)
    return text("TextLabel", str, card(page))
end

local function toggle(page, name, callback)
    local row = button("", page, {Size = UDim2.new(1, 0, 0, ROW)})
    text("TextLabel", name, row, {Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -60, 1, 0),
        TextXAlignment = Enum.TextXAlignment.Left})
    local box = new("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0),
        Size = UDim2.fromOffset(26, 26), BackgroundColor3 = PAPER}, row)
    corner(box, UDim.new(0, 5))
    ink(box)
    local mark = text("TextLabel", "✓", box, {TextSize = 28})
    local markScale = new("UIScale", {Scale = 0}, mark)
    local on = false
    local function set(v)
        on = v
        tween(markScale, 0.3, {Scale = on and 1 or 0}, Enum.EasingStyle.Back)
        tween(box, 0.2, {BackgroundColor3 = on and LEAF or PAPER})
        callback(on)
    end
    connect(row.Activated, function() set(not on) end)
    return set
end

local function slider(page, name, min, max, step, value, callback)
    local f = card(page, ROW + 16)
    local title = text("TextLabel", name .. ": " .. value, f, {Position = UDim2.fromOffset(12, 6),
        Size = UDim2.new(1, -24, 0, 18), TextXAlignment = Enum.TextXAlignment.Left})
    local hit = new("TextButton", {Text = "", BackgroundTransparency = 1, Position = UDim2.new(0, 12, 1, -26),
        Size = UDim2.new(1, -24, 0, 22)}, f)
    local bar = new("Frame", {Position = UDim2.new(0, 0, 0.5, -3), Size = UDim2.new(1, 0, 0, 6), BackgroundColor3 = PAPER}, hit)
    local fill = new("Frame", {Size = UDim2.fromScale((value - min) / (max - min), 1), BackgroundColor3 = LEAF}, bar)
    corner(bar); corner(fill); ink(bar, 1.5)
    local input
    local function apply(v)
        v = math.floor(math.clamp(v, min, max) * 100 + 0.5) / 100
        title.Text = name .. ": " .. v
        tween(fill, 0.1, {Size = UDim2.fromScale((v - min) / (max - min), 1)})
        callback(v)
    end
    local function set(x)
        local a = math.clamp((x - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1)
        apply(min + math.floor(a * (max - min) / step + 0.5) * step)
    end
    connect(hit.InputBegan, function(i)
        if isPress(i) then input = i; page.ScrollingEnabled = false; set(i.Position.X) end
    end)
    connect(UIS.InputChanged, function(i)
        if input and (i == input or i.UserInputType == Enum.UserInputType.MouseMovement) then set(i.Position.X) end
    end)
    connect(UIS.InputEnded, function(i)
        if input and isPress(i) then input = nil; page.ScrollingEnabled = true end
    end)
    return apply
end

-- multi-select; getItems returns {key, label} pairs, chosen is edited in place
local function picker(page, name, getItems, chosen)
    local head = button("", page, {Size = UDim2.new(1, 0, 0, ROW)})
    local list = new("ScrollingFrame", {Size = UDim2.new(1, 0, 0, 0), Visible = false, BackgroundTransparency = 1,
        BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = SOIL,
        CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y}, page)
    new("UIListLayout", {Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder}, list)
    new("UIPadding", {PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 3)}, list)
    local opened = false
    local function title()
        local n = 0
        for _ in chosen do n += 1 end
        head.Text = name .. ": " .. (n == 0 and "all" or n .. " picked") .. (opened and "  ▴" or "  ▾")
    end
    title()
    connect(head.Activated, function()
        opened = not opened
        if opened then
            for _, c in list:GetChildren() do
                if c:IsA("TextButton") then c:Destroy() end
            end
            for i, item in getItems() do
                local key = item[1]
                local b = button(item[2], list, {LayoutOrder = i, Size = UDim2.new(1, 0, 0, ROW - 8),
                    BackgroundColor3 = chosen[key] and LEAF or CARD})
                b.Activated:Connect(function()
                    if not key then return end
                    chosen[key] = not chosen[key] or nil
                    tween(b, 0.2, {BackgroundColor3 = chosen[key] and LEAF or CARD})
                    title()
                end)
            end
            list.Visible = true
        end
        title()
        tween(list, 0.3, {Size = UDim2.new(1, 0, 0, opened and 170 or 0)})
        task.delay(0.3, function() if not opened then list.Visible = false end end)
    end)
    return title
end

local function sorted(set)
    local names = {}
    for n in set do table.insert(names, n) end
    table.sort(names)
    return names
end

-- Pages
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local TextChatService = game:GetService("TextChatService")
local farm, shopPage, playerPage, settings = tab("Farm"), tab("Shop"), tab("Player"), tab("Settings")

local values, setters, defaults, titles = {}, {}, {}, {}
local function bindToggle(page, name, key, fn)
    values[key], defaults[key] = false, false
    setters[key] = toggle(page, name, function(v) values[key] = v; if fn then fn(v) end end)
end
local function bindSlider(page, name, key, min, max, step, default, fn)
    values[key], defaults[key] = default, default
    setters[key] = slider(page, name, min, max, step, default, function(v) values[key] = v; if fn then fn(v) end end)
end

bindToggle(farm, "Auto collect", "collect", function(v) enabled = v end)
titles.crops = picker(farm, "Crops", function()
    local names = table.clone(selected)
    for _, crop in (getReady()) do names[crop.Name] = true end
    local out = {}
    for _, n in sorted(names) do table.insert(out, {n, n}) end
    return out
end, selected)
local readyLabel, totalLabel = label(farm, "Ready: 0"), label(farm, "Collect requests: 0")

local picks = {crops = selected}
for _, shop in shops do
    shop.selected, shop.tried, shop.enabled = {}, {}, false
    picks[shop.title] = shop.selected
    bindToggle(shopPage, "Auto buy " .. shop.title, "buy" .. shop.title, function(v) shop.enabled = v; shop.tried = {} end)
    titles[shop.title] = picker(shopPage, shop.title, function()
        local items = scanShop(shop)
        local out = {}
        for _, n in sorted(items) do table.insert(out, {n, n .. "  (x" .. items[n] .. ")"}) end
        if #out == 0 then out[1] = {nil, "Shop not found yet"} end
        return out
    end, shop.selected)
end

-- Player features
local function character()
    local char = LocalPlayer.Character
    if not char then return end
    return char, char:FindFirstChildOfClass("Humanoid"), char:FindFirstChild("HumanoidRootPart")
end

local controls
pcall(function()
    controls = require(LocalPlayer.PlayerScripts:WaitForChild("PlayerModule", 5)):GetControls()
end)

local upHeld, downHeld = false, false
local function holdButton(str, offset, fn)
    local b = button(str, gui, {Size = UDim2.fromOffset(52, 52), Position = UDim2.new(1, -70, 0.5, offset), Visible = false})
    connect(b.InputBegan, function(i) if isPress(i) then fn(true) end end)
    connect(b.InputEnded, function(i) if isPress(i) then fn(false) end end)
    return b
end
local upButton = holdButton("▲", -90, function(v) upHeld = v end)
local downButton = holdButton("▼", -30, function(v) downHeld = v end)
local function showArrows()
    local show = touch and (values.fly or values.freecam) == true
    upButton.Visible, downButton.Visible = show, show
    if not show then upHeld, downHeld = false, false end
end

local function direction(cf)
    local mv = controls and controls:GetMoveVector() or Vector3.zero
    local y = 0
    if not UIS:GetFocusedTextBox() then
        if upHeld or UIS:IsKeyDown(Enum.KeyCode.Space) or UIS:IsKeyDown(Enum.KeyCode.E) then y += 1 end
        if downHeld or UIS:IsKeyDown(Enum.KeyCode.Q) or UIS:IsKeyDown(Enum.KeyCode.LeftControl) then y -= 1 end
    end
    local d = cf.RightVector * mv.X - cf.LookVector * mv.Z + Vector3.yAxis * y
    return d.Magnitude > 1 and d.Unit or d
end

local velocity, gyro
local function stopFly()
    if velocity then velocity:Destroy(); gyro:Destroy(); velocity, gyro = nil, nil end
    local _, hum = character()
    if hum then hum.PlatformStand = false end
end

local saved = {} -- humanoid -> original stats
local function override(key, props)
    local _, hum = character()
    if not hum then return end
    saved[hum] = saved[hum] or {}
    if values[key] then
        saved[hum][key] = saved[hum][key] or {}
        for prop, v in props do
            if saved[hum][key][prop] == nil then saved[hum][key][prop] = hum[prop] end
            hum[prop] = v
        end
    elseif saved[hum][key] then
        for prop, v in saved[hum][key] do hum[prop] = v end
        saved[hum][key] = nil
    end
end

local clipped = {}
connect(RunService.Stepped, function()
    local char = character()
    if values.noclip and char then
        for _, part in char:GetDescendants() do
            if part:IsA("BasePart") and part.CanCollide then
                clipped[part] = true
                part.CanCollide = false
            end
        end
    end
end)

connect(RunService.Heartbeat, function()
    override("wsOn", {WalkSpeed = values.ws})
    override("jpOn", {UseJumpPower = true, JumpPower = values.jp})
    local _, hum, root = character()
    if values.fly and not values.freecam and hum and root then
        if not velocity or velocity.Parent ~= root then
            stopFly()
            velocity = new("BodyVelocity", {MaxForce = Vector3.one * 1e9}, root)
            gyro = new("BodyGyro", {MaxTorque = Vector3.one * 1e9, P = 1e4}, root)
        end
        local cf = workspace.CurrentCamera.CFrame
        hum.PlatformStand = true
        velocity.Velocity = direction(cf) * values.flySpeed * 50
        gyro.CFrame = cf
    elseif velocity then
        stopFly()
    end
end)

local camPos, yaw, pitch, anchored
local function setFreecam(on)
    local cam = workspace.CurrentCamera
    local _, hum, root = character()
    if on then
        camPos = cam.CFrame.Position
        pitch, yaw = cam.CFrame:ToOrientation()
        cam.CameraType = Enum.CameraType.Scriptable
        if root then anchored = root; root.Anchored = true end
        RunService:BindToRenderStep("PGFreecam", Enum.RenderPriority.Camera.Value + 1, function(dt)
            local rot = CFrame.fromOrientation(pitch, yaw, 0)
            camPos += direction(rot) * values.fcSpeed * 50 * dt
            cam.CameraType = Enum.CameraType.Scriptable
            cam.CFrame = rot + camPos
        end)
    elseif camPos then
        RunService:UnbindFromRenderStep("PGFreecam")
        cam.CameraType = Enum.CameraType.Custom
        if hum then cam.CameraSubject = hum end
        if anchored then anchored.Anchored = false; anchored = nil end
        UIS.MouseBehavior = Enum.MouseBehavior.Default
        camPos = nil
    end
end

local function look(delta)
    yaw -= delta.X * 0.005
    pitch = math.clamp(pitch - delta.Y * 0.005, -1.5, 1.5)
end
connect(UIS.InputChanged, function(i, busy)
    if not camPos then return end
    if i.UserInputType == Enum.UserInputType.MouseMovement and UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
        UIS.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
        look(i.Delta)
    elseif i.UserInputType == Enum.UserInputType.Touch and not busy then
        look(i.Delta)
    end
end)
connect(UIS.InputEnded, function(i)
    if camPos and i.UserInputType == Enum.UserInputType.MouseButton2 then UIS.MouseBehavior = Enum.MouseBehavior.Default end
end)

connect(UIS.JumpRequest, function()
    local _, hum = character()
    if values.infJump and hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
end)
connect(LocalPlayer.Idled, function()
    if values.antiAfk then
        local vu = game:GetService("VirtualUser")
        vu:CaptureController()
        vu:ClickButton2(Vector2.zero)
    end
end)

bindToggle(playerPage, "Fly", "fly", showArrows)
bindSlider(playerPage, "Fly speed", "flySpeed", 0.5, 10, 0.5, 1)
bindToggle(playerPage, "Custom walkspeed", "wsOn")
bindSlider(playerPage, "Walkspeed", "ws", 16, 300, 1, 50)
bindToggle(playerPage, "Custom jump power", "jpOn")
bindSlider(playerPage, "Jump power", "jp", 50, 400, 5, 75)
bindToggle(playerPage, "Noclip", "noclip", function(v)
    if not v then
        for part in clipped do part.CanCollide = true end
        table.clear(clipped)
    end
end)
bindToggle(playerPage, "Freecam (right-drag / swipe to look)", "freecam", function(v) setFreecam(v); showArrows() end)
bindSlider(playerPage, "Freecam speed", "fcSpeed", 0.5, 10, 0.5, 1)
bindToggle(playerPage, "Infinite jump", "infJump")
bindToggle(playerPage, "Anti AFK", "antiAfk")
label(playerPage, "Type /cmds in chat for commands")

bindSlider(settings, "Batch size", "batchSize", 1, 50, 1, batchSize, function(v) batchSize = v end)
bindSlider(settings, "Batch delay (s)", "batchDelay", 0.05, 1, 0.05, batchDelay, function(v) batchDelay = v end)
bindSlider(settings, "Crop scan delay (s)", "scanDelay", 0.5, 10, 0.5, scanDelay, function(v) scanDelay = v end)
bindSlider(settings, "Shop scan delay (s)", "buyDelay", 0.5, 10, 0.5, buyDelay, function(v) buyDelay = v end)

local music = button("Play PeppermintMusic", settings, {Size = UDim2.new(1, 0, 0, ROW), BackgroundColor3 = SUN})
connect(music.Activated, function()
    music.Text = "Loading music..."
    local good, err = pcall(function()
        loadstring(game:HttpGet("https://raw.githubusercontent.com/PeppermintGrave/PeppermintMusic/main/PeppermintMusic.lua"))()
    end)
    music.Text = good and "Play PeppermintMusic" or "Music failed, tap to retry"
    if not good then warn("[Harvester] music:", err) end
end)

-- Config: named files in the executor's workspace/Garden Harvester folder
local FOLDER = "Garden Harvester"
local META = FOLDER .. "/last-used.json"
local active, autoSave, lastSaved = "Garden", false, nil

local function clean(name)
    name = name:gsub("[^%w _%-]", ""):sub(1, 32)
    name = name:match("^%s*(.-)%s*$")
    name = name:gsub("%-config$", "")
    return name ~= "" and name or nil
end

local function pathFor(name) return FOLDER .. "/" .. name .. "-config.json" end

local function write(path, data)
    return pcall(function()
        if not isfolder(FOLDER) then makefolder(FOLDER) end
        writefile(path, data)
    end)
end

local function read(path)
    local good, data = pcall(function()
        return isfile(path) and HttpService:JSONDecode(readfile(path)) or nil
    end)
    return good and type(data) == "table" and data or nil
end

local function writeMeta()
    write(META, HttpService:JSONEncode({name = active, auto = autoSave}))
end

local function writeConfig()
    local copy = table.clone(values)
    copy.freecam = false
    local data = HttpService:JSONEncode({values = copy, picks = picks})
    if data == lastSaved then return true end
    local good = write(pathFor(active), data)
    if good then lastSaved = data end
    return good
end

local function save()
    if autoSave then writeConfig() end
end

local function refreshTitles()
    for _, title in titles do title() end
end

local function resetAll()
    for key, v in defaults do setters[key](v) end
    for _, set in picks do table.clear(set) end
    refreshTitles()
end

local function loadConfig(name)
    local data = read(pathFor(name))
    if not data then return false end
    resetAll()
    for group, set in data.picks or {} do
        if picks[group] then
            for key, v in set do
                if type(key) == "string" then picks[group][key] = v end
            end
        end
    end
    for key, v in data.values or {} do
        if setters[key] and type(v) == type(values[key]) then setters[key](v) end
    end
    refreshTitles()
    return true
end

local status = label(settings, "Config: none loaded")
local box = new("TextBox", {Size = UDim2.new(1, 0, 0, ROW), BackgroundColor3 = CARD, Text = "",
    PlaceholderText = "Type a config name", FontFace = FONT, TextSize = 19, TextColor3 = INK,
    PlaceholderColor3 = SOIL, ClearTextOnFocus = false}, settings)
corner(box)
ink(box)

local function action(str, fn)
    local b = button(str, settings, {Size = UDim2.new(1, 0, 0, ROW)})
    connect(b.Activated, fn)
    return b
end

local function typedName()
    local name = clean(box.Text)
    if not name then status.Text = "Type a name first" end
    return name
end

action("Save config", function()
    local name = typedName()
    if not name then return end
    active, lastSaved = name, nil
    if writeConfig() then
        writeMeta()
        status.Text = "Saved " .. name .. "-config"
    else
        status.Text = "Save failed on this executor"
    end
end)

action("Load config", function()
    local name = typedName()
    if not name then return end
    local wasAuto = autoSave
    autoSave = false -- don't write over any file while loading
    local good = loadConfig(name)
    if good then
        active, lastSaved = name, nil
        status.Text = "Loaded " .. name .. "-config"
    else
        status.Text = "Couldn't load " .. name .. "-config"
    end
    autoSave = wasAuto
    writeMeta()
end)

local index = 0
action("Browse saved configs", function()
    local names = {}
    pcall(function()
        for _, path in listfiles(FOLDER) do
            local name = path:match("([^/\\]+)%-config%.json$")
            if name then table.insert(names, name) end
        end
    end)
    table.sort(names)
    if #names == 0 then status.Text = "No saved configs yet"; return end
    index = index % #names + 1
    box.Text = names[index]
    status.Text = "Press Load to use " .. names[index]
end)

local setAuto = toggle(settings, "Auto save", function(v)
    autoSave, lastSaved = v, nil
    if v then
        status.Text = writeConfig() and ("Auto saving to " .. active .. "-config") or "Save failed on this executor"
    end
    writeMeta()
end)

action("Reset to defaults", resetAll)

-- restore the last choice; auto save stays off if its file can't be read
local meta = read(META)
if meta and type(meta.name) == "string" then
    active = clean(meta.name) or active
    box.Text = active
    if meta.auto and loadConfig(active) then
        setAuto(true)
    end
end

task.spawn(function()
    while alive do
        task.wait(2)
        if alive then save() end
    end
end)

-- Chat commands
local function featureCommand(toggleKey, numberKey)
    return function(arg)
        local n = tonumber(arg)
        if n and numberKey then
            setters[numberKey](n)
            setters[toggleKey](true)
        elseif arg == "on" then setters[toggleKey](true)
        elseif arg == "off" then setters[toggleKey](false)
        else setters[toggleKey](not values[toggleKey]) end
    end
end

local commands = {
    fly = featureCommand("fly", "flySpeed"),
    unfly = function() setters.fly(false) end,
    ws = featureCommand("wsOn", "ws"),
    jp = featureCommand("jpOn", "jp"),
    nc = featureCommand("noclip"),
    fc = featureCommand("freecam", "fcSpeed"),
    ij = featureCommand("infJump"),
    afk = featureCommand("antiAfk"),
    collect = featureCommand("collect"),
    gui = function() setOpen(not open) end,
    cmds = function()
        game:GetService("StarterGui"):SetCore("SendNotification", {Title = "PeppermintGrave", Duration = 15,
            Text = "/fly /unfly /ws /jp /nc /fc /ij /afk /collect /gui"})
    end,
}

local function run(message)
    local name, arg = message:lower():match("^/(%a+)%s*(%S*)")
    if name and commands[name] then commands[name](arg) end
end

local chatObjects = {}
if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
    for name in commands do
        local cmd = new("TextChatCommand", {Name = "PG_" .. name, PrimaryAlias = "/" .. name}, TextChatService)
        table.insert(chatObjects, cmd)
        connect(cmd.Triggered, function(source, message)
            if source.UserId == LocalPlayer.UserId then run(message) end
        end)
    end
else
    connect(LocalPlayer.Chatted, run)
end

local function unload()
    save()
    for _, key in {"fly", "wsOn", "jpOn", "noclip", "freecam"} do setters[key](false) end
    override("wsOn", {})
    override("jpOn", {})
    stopFly()
    alive, enabled = false, false
    env.AutoCollectUnload = nil
    for _, o in chatObjects do o:Destroy() end
    for _, c in connections do c:Disconnect() end
    gui:Destroy()
end
env.AutoCollectUnload = unload

-- Close confirmation
local confirm = new("TextButton", {Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 10,
    BackgroundColor3 = PAPER, BackgroundTransparency = 0.08, Visible = false}, panel)
corner(confirm, UDim.new(0, 14))
text("TextLabel", "Really close Garden Harvester?", confirm, {Position = UDim2.new(0, 10, 0.5, -60),
    Size = UDim2.new(1, -20, 0, 40), TextSize = 24})
button("Yes, close", confirm, {Size = UDim2.fromOffset(120, ROW), Position = UDim2.new(0.5, -128, 0.5, 0),
    BackgroundColor3 = Color3.fromRGB(232,132,110)}).Activated:Connect(unload)
button("Keep it", confirm, {Size = UDim2.fromOffset(120, ROW), Position = UDim2.new(0.5, 8, 0.5, 0),
    BackgroundColor3 = LEAF}).Activated:Connect(function() confirm.Visible = false end)
connect(close.Activated, function() confirm.Visible = true end)

task.spawn(function()
    while alive do
        local good, err = pcall(function()
            local ready, found = getReady()
            readyLabel.Text = found and ("Ready: " .. #ready) or "Plot not found"
            if enabled then collect(ready) end
            totalLabel.Text = "Collect requests: " .. total
        end)
        if not good and alive then warn("[Harvester]", err) end
        task.wait(scanDelay)
    end
end)

for _, shop in shops do
    task.spawn(function()
        while alive do
            if shop.enabled then
                local good, err = pcall(buyShop, shop)
                if not good then warn("[Harvester]", shop.title, err) end
            end
            task.wait(buyDelay)
        end
    end)
end

setOpen(true)
