-- Garden Harvester: custom UI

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
local buyDelay, buysPerCycle = 5, 5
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

local shops = {
    {
        title = "Seeds", remote = "BuySeedStock", prefix = {"Shop"},
        items = {"Carrot","Strawberry","Blueberry","Buttercup","Tomato","Corn","Daffodil","Watermelon","Pumpkin","Apple","Bamboo","Coconut","Cactus","Dragon Fruit","Mango","Grape","Mushroom","Pepper","Cacao","Sunflower","Beanstalk","Ember Lily","Sugar Apple","Burning Bud","Giant Pinecone","Elder Strawberry","Romanesco","Crimson Thorn","Zebrazinkle","Octobloom","Alien Apple","Peppermint Delight","Slushy Snowdrop"},
    },
    {
        title = "Gears", remote = "BuyGearStock", prefix = {},
        items = {"Watering Can","Trading Ticket","Trowel","Recall Wrench","Basic Sprinkler","Advanced Sprinkler","Medium Toy","Medium Treat","Godly Sprinkler","Magnifying Glass","Master Sprinkler","Cleaning Spray","Favorite Tool","Harvest Tool","Friendship Pot","Pet Name Reroller","Pet Lead","Cleansing Pet Shard","Grandmaster Sprinkler","Levelup Lollipop"},
    },
    {
        title = "Eggs", remote = "BuyPetEgg", prefix = {},
        items = {"Common Egg","Uncommon Egg","Rare Egg","Legendary Egg","Mythical Egg","Bug Egg","Jungle Egg"},
    },
}

-- Candy canes
local caneRemote
do
    local node = GameEvents
    for _, name in {"Events", "Christmas2026Event", "CandyCaneChase", "Collect"} do
        node = node and node:FindFirstChild(name)
    end
    caneRemote = node
end

local caneEnabled, caneMax = false, 30

-- Learn the round ID from the game's own collect calls
env.CaneRemote = caneRemote
if caneRemote and hookmetamethod and not env.CaneHooked then
    env.CaneHooked = true
    local old
    old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
        if self == env.CaneRemote and getnamecallmethod() == "FireServer" and not checkcaller() then
            env.CaneRound = (...)
        end
        return old(self, ...)
    end))
end


-- UI helpers
local BG, CARD, ACCENT = Color3.fromRGB(18,16,28), Color3.fromRGB(31,28,46), Color3.fromRGB(150,100,255)
local ACCENT2, TEXT, OFF = Color3.fromRGB(70,220,170), Color3.fromRGB(240,238,250), Color3.fromRGB(62,58,82)
local touch = UIS.TouchEnabled and not UIS.KeyboardEnabled
local ROW = touch and 46 or 38
local connections = {}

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

local function corner(o, r) new("UICorner", {CornerRadius = r or UDim.new(0, 10)}, o) end

local function tween(o, t, props, style)
    local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quint), props)
    tw:Play()
    return tw
end

local function text(class, str, parent, props)
    local o = new(class, {
        BackgroundTransparency = 1, Text = str, TextColor3 = TEXT,
        Font = Enum.Font.GothamMedium, TextSize = 14,
        TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.fromScale(1, 1),
    }, parent)
    for k, v in props or {} do o[k] = v end
    return o
end

local function button(str, parent, props)
    local b = text("TextButton", str, parent, {BackgroundTransparency = 0, BackgroundColor3 = CARD, AutoButtonColor = false})
    for k, v in props or {} do b[k] = v end
    corner(b)
    local s = new("UIScale", {}, b)
    connect(b.MouseButton1Down, function() tween(s, 0.1, {Scale = 0.95}) end)
    connect(b.MouseButton1Up, function() tween(s, 0.25, {Scale = 1}, Enum.EasingStyle.Back) end)
    connect(b.MouseLeave, function() tween(s, 0.2, {Scale = 1}) end)
    return b
end

local function glow(o)
    local st = new("UIStroke", {Thickness = 2, Color = Color3.new(1,1,1), ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, o)
    local g = new("UIGradient", {Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, ACCENT), ColorSequenceKeypoint.new(0.5, ACCENT2), ColorSequenceKeypoint.new(1, ACCENT)})}, st)
    TweenService:Create(g, TweenInfo.new(4, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), {Rotation = 360}):Play()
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
        Position = pos, BackgroundColor3 = CARD}, parent)
    corner(img, UDim.new(1, 0))
    glow(img)
    return img
end

local window = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
    BackgroundColor3 = BG, ClipsDescendants = true}, gui)
corner(window, UDim.new(0, 16))
glow(window)
local winScale = new("UIScale", {Scale = 0}, window)

local header = new("Frame", {Size = UDim2.new(1, 0, 0, 60), BackgroundTransparency = 1, Active = true}, window)
avatar(header, 40, UDim2.fromOffset(12, 10))
text("TextLabel", "Garden Harvester", header, {Position = UDim2.fromOffset(62, 11), Size = UDim2.new(1, -160, 0, 20),
    Font = Enum.Font.GothamBold, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left})
text("TextLabel", "@" .. LocalPlayer.Name, header, {Position = UDim2.fromOffset(62, 31), Size = UDim2.new(1, -160, 0, 16),
    TextSize = 12, TextTransparency = 0.45, TextXAlignment = Enum.TextXAlignment.Left})
drag(header, window)

local minimise = button("–", header, {Size = UDim2.fromOffset(36, 36), Position = UDim2.new(1, -90, 0, 12)})
local close = button("×", header, {Size = UDim2.fromOffset(36, 36), Position = UDim2.new(1, -48, 0, 12), TextSize = 20})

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

local side = new("Frame", {Position = UDim2.fromOffset(10, 68), BackgroundTransparency = 1}, window)
new("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, side)
local body = new("Frame", {BackgroundTransparency = 1, ClipsDescendants = true}, window)

local function resize()
    local area = gui.AbsoluteSize
    local w, h = math.min(560, area.X - 20), math.min(400, area.Y - 20)
    local sw = w < 460 and 76 or 124
    window.Size = UDim2.fromOffset(w, h)
    window.Position = UDim2.fromScale(0.5, 0.5)
    side.Size = UDim2.new(0, sw, 1, -78)
    body.Position = UDim2.fromOffset(sw + 20, 68)
    body.Size = UDim2.new(1, -(sw + 30), 1, -78)
end
connect(gui:GetPropertyChangedSignal("AbsoluteSize"), resize)
resize()

local current
local function tab(name)
    local page = new("ScrollingFrame", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0,
        ScrollBarThickness = 3, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y, Visible = false}, body)
    new("UIListLayout", {Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder}, page)
    new("UIPadding", {PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 2)}, page)
    local b = button(name, side, {Size = UDim2.new(1, 0, 0, ROW)})
    local function show()
        if current then
            current.page.Visible = false
            tween(current.button, 0.25, {BackgroundColor3 = CARD})
        end
        current = {page = page, button = b}
        page.Visible, page.Position = true, UDim2.fromOffset(0, 24)
        tween(page, 0.35, {Position = UDim2.new()})
        tween(b, 0.25, {BackgroundColor3 = ACCENT})
    end
    connect(b.Activated, show)
    if not current then show() end
    return page
end

local function card(page, height)
    local f = new("Frame", {Size = UDim2.new(1, 0, 0, height or ROW), BackgroundColor3 = CARD}, page)
    corner(f)
    return f
end

local function label(page, str)
    return text("TextLabel", str, card(page))
end

local function toggle(page, name, callback)
    local row = button("", page, {Size = UDim2.new(1, 0, 0, ROW)})
    text("TextLabel", name, row, {Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -70, 1, 0),
        TextXAlignment = Enum.TextXAlignment.Left})
    local track = new("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0),
        Size = UDim2.fromOffset(42, 22), BackgroundColor3 = OFF}, row)
    corner(track, UDim.new(1, 0))
    local knob = new("Frame", {Position = UDim2.fromOffset(3, 3), Size = UDim2.fromOffset(16, 16), BackgroundColor3 = TEXT}, track)
    corner(knob, UDim.new(1, 0))
    local on = false
    connect(row.Activated, function()
        on = not on
        tween(knob, 0.3, {Position = UDim2.fromOffset(on and 23 or 3, 3)}, Enum.EasingStyle.Back)
        tween(track, 0.25, {BackgroundColor3 = on and ACCENT2 or OFF})
        callback(on)
    end)
end

local function slider(page, name, min, max, step, value, callback)
    local f = card(page, ROW + 16)
    local title = text("TextLabel", name .. ": " .. value, f, {Position = UDim2.fromOffset(12, 6),
        Size = UDim2.new(1, -24, 0, 18), TextXAlignment = Enum.TextXAlignment.Left})
    local hit = new("TextButton", {Text = "", BackgroundTransparency = 1, Position = UDim2.new(0, 12, 1, -26),
        Size = UDim2.new(1, -24, 0, 22)}, f)
    local bar = new("Frame", {Position = UDim2.new(0, 0, 0.5, -3), Size = UDim2.new(1, 0, 0, 6), BackgroundColor3 = OFF}, hit)
    local fill = new("Frame", {Size = UDim2.fromScale((value - min) / (max - min), 1), BackgroundColor3 = ACCENT}, bar)
    corner(bar); corner(fill)
    local input
    local function set(x)
        local a = math.clamp((x - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1)
        local v = math.clamp(min + math.floor(a * (max - min) / step + 0.5) * step, min, max)
        v = math.floor(v * 100 + 0.5) / 100
        title.Text = name .. ": " .. v
        tween(fill, 0.1, {Size = UDim2.fromScale((v - min) / (max - min), 1)})
        callback(v)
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
end

-- multi-select; chosen is a set that gets edited in place
local function picker(page, name, getItems, chosen)
    local head = button(name .. "  ▾", page, {Size = UDim2.new(1, 0, 0, ROW)})
    local list = new("ScrollingFrame", {Size = UDim2.new(1, 0, 0, 0), Visible = false, BackgroundTransparency = 1,
        BorderSizePixel = 0, ScrollBarThickness = 3, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y}, page)
    new("UIListLayout", {Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder}, list)
    local opened = false
    connect(head.Activated, function()
        opened = not opened
        if opened then
            for _, c in list:GetChildren() do
                if c:IsA("TextButton") then c:Destroy() end
            end
            for _, item in getItems() do
                local b = button(item, list, {Size = UDim2.new(1, -8, 0, ROW - 6),
                    BackgroundColor3 = chosen[item] and ACCENT or OFF})
                b.Activated:Connect(function()
                    chosen[item] = not chosen[item] or nil
                    tween(b, 0.2, {BackgroundColor3 = chosen[item] and ACCENT or OFF})
                end)
            end
            list.Visible = true
        end
        tween(list, 0.3, {Size = UDim2.new(1, 0, 0, opened and 150 or 0)})
        task.delay(0.3, function() if not opened then list.Visible = false end end)
    end)
end

-- Pages
local farm, shopPage, eventPage, settings = tab("Farm"), tab("Shop"), tab("Event"), tab("Settings")

toggle(farm, "Auto collect", function(v) enabled = v end)
picker(farm, "Crop filter (none = all)", function()
    local names, seen = {}, {}
    local function add(n)
        if not seen[n] then seen[n] = true; table.insert(names, n) end
    end
    for n in selected do add(n) end
    for _, crop in (getReady()) do add(crop.Name) end
    table.sort(names)
    return names
end, selected)
local readyLabel, totalLabel = label(farm, "Ready: 0"), label(farm, "Collect requests: 0")

for _, shop in shops do
    shop.selected, shop.enabled = {}, false
    toggle(shopPage, "Auto buy " .. shop.title, function(v) shop.enabled = v end)
    picker(shopPage, "Choose " .. shop.title, function() return shop.items end, shop.selected)
end

slider(settings, "Batch size", 1, 50, 1, batchSize, function(v) batchSize = v end)
slider(settings, "Batch delay (s)", 0.05, 1, 0.05, batchDelay, function(v) batchDelay = v end)
slider(settings, "Scan delay (s)", 0.5, 10, 0.5, scanDelay, function(v) scanDelay = v end)
slider(settings, "Buy attempts per item", 1, 25, 1, buysPerCycle, function(v) buysPerCycle = v end)
slider(settings, "Buy cycle delay (s)", 1, 60, 1, buyDelay, function(v) buyDelay = v end)

local roundLabel = label(eventPage, "Collect one cane by hand")
toggle(eventPage, "Auto collect candy canes", function(v) caneEnabled = v end)
slider(eventPage, "Highest cane number", 10, 200, 5, caneMax, function(v) caneMax = v end)

local function unload()
    alive, enabled, caneEnabled = false, false, false
    env.AutoCollectUnload = nil
    for _, c in connections do c:Disconnect() end
    gui:Destroy()
end
env.AutoCollectUnload = unload
connect(close.Activated, unload)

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

task.spawn(function()
    while alive do
        for _, shop in shops do
            local remote = GameEvents:FindFirstChild(shop.remote)
            if remote and shop.enabled then
                for item in table.clone(shop.selected) do
                    for _ = 1, buysPerCycle do
                        if not (alive and shop.enabled) then break end
                        local args = table.clone(shop.prefix)
                        table.insert(args, item)
                        remote:FireServer(table.unpack(args))
                        task.wait(0.15)
                    end
                end
            end
        end
        task.wait(buyDelay)
    end
end)

task.spawn(function()
    while alive do
        if not caneRemote then
            roundLabel.Text = "Event remote not found"
        elseif not hookmetamethod then
            roundLabel.Text = "Executor lacks hookmetamethod"
        elseif env.CaneRound then
            roundLabel.Text = "Round: " .. tostring(env.CaneRound)
            if caneEnabled then
                for i = 1, caneMax do
                    if not (alive and caneEnabled) then break end
                    caneRemote:FireServer(env.CaneRound, i)
                    task.wait(0.2)
                end
            end
        end
        task.wait(2)
    end
end)

setOpen(true)
