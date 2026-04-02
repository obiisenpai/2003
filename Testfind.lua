--[[
    ╔══════════════════════════════════════════════════════╗
    ║   OBIISENPAI HUB - BLOX FRUIT AUTO FIND & HOP       ║
    ║   v2.0 - Full Sync với Script Ngoài                  ║
    ║   Smart Detection + Tween/ByPass + Auto Team         ║
    ║   + Webhook Discord + Server Hop + GUI               ║
    ╚══════════════════════════════════════════════════════╝
]]

-- ═══════════════════════════════════════════
-- ĐỌC CONFIG TỪ SCRIPT NGOÀI
-- ═══════════════════════════════════════════
local ExternalConfig = getgenv().ObiisenpaiHub_Config
if not ExternalConfig then
    warn("[ObiisenpaiHub] Không tìm thấy Config! Dùng mặc định.")
    ExternalConfig = {
        ["Enable"] = true,
        ["HopServer"] = 1,
        ["ByPass"] = false,
        ["TweenSpeed"] = 340,
        ["Team"] = "Marines",
        ["Webhook"] = {
            ["Url"] = "",
            ["Enable"] = false,
        }
    }
end

-- Kiểm tra Enable
if not ExternalConfig["Enable"] then
    warn("[ObiisenpaiHub] Script đã bị tắt (Enable = false)")
    return
end

-- ═══════════════════════════════════════════
-- ÁP DỤNG CONFIG NGOÀI VÀO CONFIG NỘI BỘ
-- ═══════════════════════════════════════════
local Config = {
    -- Từ Script Ngoài (đồng bộ)
    HopDelay            = tonumber(ExternalConfig["HopServer"]) or 1,
    ByPass              = ExternalConfig["ByPass"] == true,
    TweenSpeed          = tonumber(ExternalConfig["TweenSpeed"]) or 340,
    Team                = tostring(ExternalConfig["Team"] or "Marines"),
    WebhookURL          = (ExternalConfig["Webhook"] and tostring(ExternalConfig["Webhook"]["Url"])) or "",
    WebhookEnabled      = (ExternalConfig["Webhook"] and ExternalConfig["Webhook"]["Enable"] == true) or false,

    -- Config nội bộ
    FruitCheckInterval  = 0.5,
    MaxHopAttempts      = 1000,
    MaxScanAttempts     = 12,
    AutoPickup          = true,
    PreferredServer     = "Lowest",
    BlacklistedFruits   = {},
    WhitelistedFruits   = {},
}

-- ═══════════════════════════════════════════
-- SERVICES
-- ═══════════════════════════════════════════
local Players            = game:GetService("Players")
local TeleportService    = game:GetService("TeleportService")
local HttpService        = game:GetService("HttpService")
local Workspace          = game:GetService("Workspace")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local RunService         = game:GetService("RunService")
local StarterGui         = game:GetService("StarterGui")
local TweenService       = game:GetService("TweenService")
local Teams              = game:GetService("Teams")

local Player  = Players.LocalPlayer
local PlaceId = game.PlaceId
local JobId   = game.JobId

-- ═══════════════════════════════════════════
-- NOTIFICATION SYSTEM
-- ═══════════════════════════════════════════
local function Notify(title, text, duration)
    pcall(function()
        StarterGui:SetCore("SendNotification", {
            Title = tostring(title),
            Text = tostring(text),
            Duration = duration or 5
        })
    end)
    print(string.format("[ObiisenpaiHub] %s: %s", title, text))
end

-- ═══════════════════════════════════════════
-- SMART API MODULE
-- ═══════════════════════════════════════════
local SmartAPI = {}

SmartAPI.FruitNames = {
    "Bomb", "Spin", "Blade", "Spring", "Rocket",
    "Smoke", "Spike", "Flame", "Eagle", "Ice",
    "Sand", "Dark", "Diamond", "Light", "Rubber",
    "Creation", "Ghost", "Magma", "Quake", "Buddha",
    "Love", "Spider", "Sound", "Phoenix", "Portal",
    "Lightning", "Pain", "Blizzard", "Gravity", "Mammoth",
    "T-Rex", "Dough", "Shadow", "Venom", "Control",
    "Spirit", "Dragon", "Tiger", "Kitsune", "Yeti"
}

-- Dùng string key để tránh lỗi cú pháp Lua với tên có dấu cách/đặc biệt
SmartAPI.RarityTier = {
    -- Common (1)
    ["Bomb"] = 1, ["Spin"] = 1, ["Chop"] = 1, ["Spring"] = 1, ["Spike"] = 1, ["Smoke"] = 1, ["Blade"] = 1, ["Rocket"] = 1,
    -- Uncommon (2)
    ["Flame"] = 2, ["Eagle"] = 2, ["Ice"] = 2, ["Sand"] = 2, ["Diamond"] = 2,
    -- Rare (3)
    ["Dark"] = 3, ["Light"] = 3, ["Rubber"] = 3, ["Ghost"] = 3, ["Magma"] = 3,
    -- Legendary (4)
    ["Quake"] = 4, ["Buddha"] = 4, ["Love"] = 4, ["Spider"] = 4, ["Sound"] = 4,
    ["Phoenix"] = 4, ["Portal"] = 4, ["Creation"] = 4, ["Lightning"] = 4,
    ["Blizzard"] = 4, ["Pain"] = 4,
    -- Mythical (5)
    ["Gravity"] = 5, ["Mammoth"] = 5, ["T-Rex"] = 5, ["Dough"] = 5,
    ["Shadow"] = 5, ["Venom"] = 5, ["Control"] = 5, ["Spirit"] = 5,
    ["Dragon"] = 5, ["Tiger"] = 5, ["Kitsune"] = 5, ["Yeti"] = 5,
}

function SmartAPI:GetFruitRarity(fruitName)
    local rarities = {"Common", "Uncommon", "Rare", "Legendary", "Mythical"}
    for name, tier in pairs(self.RarityTier) do
        if string.find(string.lower(fruitName), string.lower(name)) then
            return rarities[tier] or "Unknown", tier
        end
    end
    return "Unknown", 0
end

function SmartAPI:IsBlacklisted(fruitName)
    for _, name in ipairs(Config.BlacklistedFruits) do
        if string.find(string.lower(fruitName), string.lower(name)) then
            return true
        end
    end
    return false
end

function SmartAPI:IsWhitelisted(fruitName)
    if #Config.WhitelistedFruits == 0 then return true end
    for _, name in ipairs(Config.WhitelistedFruits) do
        if string.find(string.lower(fruitName), string.lower(name)) then
            return true
        end
    end
    return false
end

-- ═══════════════════════════════════════════
-- AUTO TEAM JOIN (Đồng bộ Script Ngoài)
-- ═══════════════════════════════════════════
local function AutoJoinTeam()
    local teamName = Config.Team
    if not teamName or teamName == "" then return end

    Notify("⚓ Team", "Đang gia nhập " .. teamName .. "...", 3)

    -- Cách 1: Dùng RemoteEvent của Blox Fruit
    pcall(function()
        local remote = ReplicatedStorage:FindFirstChild("Remotes")
        if remote then
            -- Thử các remote phổ biến cho việc chọn team
            local teamRemote = remote:FindFirstChild("TeamSelect") or
                               remote:FindFirstChild("ChooseTeam") or
                               remote:FindFirstChild("SelectTeam")
            if teamRemote then
                teamRemote:FireServer(teamName)
            end
        end
    end)

    -- Cách 2: Dùng game Teams service
    pcall(function()
        for _, team in pairs(Teams:GetTeams()) do
            if string.lower(team.Name) == string.lower(teamName) then
                Player.Team = team
                break
            end
        end
    end)

    -- Cách 3: Nhấn nút GUI tương ứng
    pcall(function()
        local playerGui = Player:WaitForChild("PlayerGui", 10)
        if playerGui then
            for _, gui in pairs(playerGui:GetDescendants()) do
                if gui:IsA("TextButton") or gui:IsA("ImageButton") then
                    if string.find(string.lower(gui.Text or gui.Name or ""), string.lower(teamName)) then
                        -- Simulate click
                        if fireclickdetector then
                            gui:Activate()
                        end
                    end
                end
            end
        end
    end)

    task.wait(1)
    Notify("✅ Team", "Đã thử gia nhập " .. teamName, 3)
end

-- ═══════════════════════════════════════════
-- FRUIT DETECTION ENGINE
-- ═══════════════════════════════════════════
local FruitDetector = {}

function FruitDetector:IsPlayerOrNPC(obj)
    local current = obj
    for _ = 1, 10 do
        if not current then break end
        if Players:GetPlayerFromCharacter(current) then return true end
        if current:FindFirstChildOfClass("Humanoid") and Players:GetPlayerFromCharacter(current) then
            return true
        end
        current = current.Parent
    end
    return false
end

function FruitDetector:IsFruitObject(obj)
    if not obj then return false end
    local name = string.lower(obj.Name)

    for _, fruitName in ipairs(SmartAPI.FruitNames) do
        if string.find(name, string.lower(fruitName)) then
            if not self:IsPlayerOrNPC(obj) then
                return true
            end
        end
    end

    local fruitKeywords = {"fruit", "_fruit", "devilfruit", "devil_fruit", "df_"}
    for _, keyword in ipairs(fruitKeywords) do
        if string.find(name, keyword) then
            if not self:IsPlayerOrNPC(obj) then
                return true
            end
        end
    end

    return false
end

function FruitDetector:ExtractFruitName(obj)
    if not obj then return "Unknown" end
    local name = obj.Name
    for _, fruitName in ipairs(SmartAPI.FruitNames) do
        if string.find(string.lower(name), string.lower(fruitName)) then
            return fruitName
        end
    end
    return name
end

function FruitDetector:GetPosition(obj)
    if not obj then return nil end
    if obj:IsA("Model") then
        local primary = obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart")
        if primary then return primary.Position end
    elseif obj:IsA("BasePart") then
        return obj.Position
    end
    return nil
end

-- Method 1: Scan Workspace
function FruitDetector:ScanWorkspace()
    local fruits = {}
    for _, obj in pairs(Workspace:GetDescendants()) do
        if self:IsFruitObject(obj) then
            table.insert(fruits, {
                Object = obj,
                Name = self:ExtractFruitName(obj),
                Position = self:GetPosition(obj),
                Method = "Workspace"
            })
        end
    end
    return fruits
end

-- Method 2: Scan Fruit Folders
function FruitDetector:ScanFruitFolder()
    local fruits = {}
    local possiblePaths = {
        Workspace:FindFirstChild("Fruits"),
        Workspace:FindFirstChild("FruitSpawns"),
        Workspace:FindFirstChild("_Fruits"),
        Workspace:FindFirstChild("DroppedItems"),
    }

    for _, child in pairs(Workspace:GetChildren()) do
        if child:IsA("Folder") or child:IsA("Model") then
            for _, subChild in pairs(child:GetChildren()) do
                if self:IsFruitObject(subChild) then
                    table.insert(fruits, {
                        Object = subChild,
                        Name = self:ExtractFruitName(subChild),
                        Position = self:GetPosition(subChild),
                        Method = "FruitFolder"
                    })
                end
            end
        end
    end

    for _, folder in pairs(possiblePaths) do
        if folder then
            for _, obj in pairs(folder:GetChildren()) do
                if self:IsFruitObject(obj) then
                    table.insert(fruits, {
                        Object = obj,
                        Name = self:ExtractFruitName(obj),
                        Position = self:GetPosition(obj),
                        Method = "FruitFolder"
                    })
                end
            end
        end
    end

    return fruits
end

-- Method 3: Scan Interactables
function FruitDetector:ScanInteractables()
    local fruits = {}
    for _, obj in pairs(Workspace:GetDescendants()) do
        local hasClick = obj:FindFirstChildOfClass("ClickDetector")
        local hasPrompt = obj:FindFirstChildOfClass("ProximityPrompt")
        if (hasClick or hasPrompt) and self:IsFruitObject(obj) then
            table.insert(fruits, {
                Object = obj,
                Name = self:ExtractFruitName(obj),
                Position = self:GetPosition(obj),
                Method = "Interactable"
            })
        end
    end
    return fruits
end

-- Method 4: Scan Tool Pattern
function FruitDetector:ScanToolPattern()
    local fruits = {}
    for _, obj in pairs(Workspace:GetDescendants()) do
        if obj:IsA("Tool") or (obj:IsA("Model") and obj:FindFirstChild("Handle")) then
            if self:IsFruitObject(obj) then
                table.insert(fruits, {
                    Object = obj,
                    Name = self:ExtractFruitName(obj),
                    Position = self:GetPosition(obj),
                    Method = "ToolPattern"
                })
            end
        end
    end
    return fruits
end

-- Method 5: Deep Scan
function FruitDetector:DeepScan()
    local fruits = {}
    for _, obj in pairs(Workspace:GetDescendants()) do
        if obj:IsA("MeshPart") or obj:IsA("UnionOperation") or obj:IsA("Part") then
            local parent = obj.Parent
            if parent and not Players:GetPlayerFromCharacter(parent) then
                local objName = string.lower(obj.Name)
                local parentName = parent and string.lower(parent.Name) or ""

                for _, fruitName in ipairs(SmartAPI.FruitNames) do
                    local lowerFruit = string.lower(fruitName)
                    if string.find(objName, lowerFruit) or
                       string.find(parentName, lowerFruit) or
                       string.find(objName, "fruit") or
                       string.find(parentName, "fruit") then
                        if not self:IsPlayerOrNPC(obj) then
                            table.insert(fruits, {
                                Object = parent or obj,
                                Name = self:ExtractFruitName(parent or obj),
                                Position = self:GetPosition(parent or obj),
                                Method = "DeepScan"
                            })
                            break
                        end
                    end
                end
            end
        end
    end
    return fruits
end

-- MASTER SCAN: Kết hợp tất cả methods
function FruitDetector:MasterScan()
    local allFruits = {}
    local seen = {}

    local scanMethods = {
        self.ScanWorkspace,
        self.ScanFruitFolder,
        self.ScanInteractables,
        self.ScanToolPattern,
        self.DeepScan
    }

    for _, method in ipairs(scanMethods) do
        local success, results = pcall(method, self)
        if success and results then
            for _, fruit in ipairs(results) do
                local key = tostring(fruit.Object)
                if not seen[key] then
                    seen[key] = true
                    if not SmartAPI:IsBlacklisted(fruit.Name) and
                       SmartAPI:IsWhitelisted(fruit.Name) then
                        table.insert(allFruits, fruit)
                    end
                end
            end
        end
    end

    return allFruits
end

-- ═══════════════════════════════════════════
-- TWEEN BAY ĐẾN FRUIT (Đồng bộ TweenSpeed + ByPass)
-- ═══════════════════════════════════════════
local function MoveToFruit(fruitData)
    if not fruitData or not fruitData.Position then return false end

    local character = Player.Character
    if not character then return false end
    local hrp = character:FindFirstChild("HumanoidRootPart")
    if not hrp then return false end

    local targetPos = fruitData.Position + Vector3.new(0, 3, 0)

    if Config.ByPass then
        -- ═══ BYPASS MODE: Dịch chuyển thẳng (instant) ═══
        Notify("⚡ ByPass TP", string.format("Dịch chuyển thẳng đến %s!", fruitData.Name), 3)
        hrp.CFrame = CFrame.new(targetPos)
        task.wait(0.3)
        hrp.CFrame = CFrame.new(targetPos)
        return true
    else
        -- ═══ TWEEN MODE: Bay mượt theo TweenSpeed ═══
        local distance = (hrp.Position - targetPos).Magnitude
        local tweenSpeed = Config.TweenSpeed
        if tweenSpeed <= 0 then tweenSpeed = 340 end
        local duration = distance / tweenSpeed

        Notify("✈️ Tween Bay",
            string.format("Bay đến %s | Tốc độ: %d | Khoảng cách: %d",
                fruitData.Name, tweenSpeed, math.floor(distance)), 5)

        local tweenInfo = TweenInfo.new(
            duration,
            Enum.EasingStyle.Linear,
            Enum.EasingDirection.In,
            0, false, 0
        )

        local tween = TweenService:Create(hrp, tweenInfo, {
            CFrame = CFrame.new(targetPos)
        })

        tween:Play()
        tween.Completed:Wait()

        -- Đảm bảo đến đúng vị trí
        hrp.CFrame = CFrame.new(targetPos)
        return true
    end
end

-- ═══════════════════════════════════════════
-- AUTO PICKUP FRUIT
-- ═══════════════════════════════════════════
local function AutoPickupFruit(fruitData)
    if not fruitData or not fruitData.Object then return end
    local obj = fruitData.Object

    -- Try ClickDetector
    pcall(function()
        local clickDetector = obj:FindFirstChildOfClass("ClickDetector")
        if not clickDetector then
            for _, desc in pairs(obj:GetDescendants()) do
                if desc:IsA("ClickDetector") then
                    clickDetector = desc
                    break
                end
            end
        end
        if clickDetector and fireclickdetector then
            fireclickdetector(clickDetector)
            task.wait(0.3)
            fireclickdetector(clickDetector)
        end
    end)

    -- Try ProximityPrompt
    pcall(function()
        local prompt = obj:FindFirstChildOfClass("ProximityPrompt")
        if not prompt then
            for _, desc in pairs(obj:GetDescendants()) do
                if desc:IsA("ProximityPrompt") then
                    prompt = desc
                    break
                end
            end
        end
        if prompt and fireproximityprompt then
            fireproximityprompt(prompt)
            task.wait(0.3)
            fireproximityprompt(prompt)
        end
    end)

    -- Try Touch
    pcall(function()
        local character = Player.Character
        if character then
            local hrp = character:FindFirstChild("HumanoidRootPart")
            if hrp and firetouchinterest then
                for _, part in pairs(obj:GetDescendants()) do
                    if part:IsA("BasePart") then
                        firetouchinterest(hrp, part, 0)
                        task.wait(0.1)
                        firetouchinterest(hrp, part, 1)
                    end
                end
            end
        end
    end)
end

-- ═══════════════════════════════════════════
-- DISCORD WEBHOOK (Đồng bộ Script Ngoài)
-- ═══════════════════════════════════════════
local ServerHop = {} -- Forward declare
ServerHop.HopCount = 0
ServerHop.IsHopping = false
ServerHop.FoundFruit = false

local function SendWebhook(fruitData)
    if not Config.WebhookEnabled then return end
    if Config.WebhookURL == "" then return end

    local rarity, tier = SmartAPI:GetFruitRarity(fruitData.Name)
    local playerName = Player.Name or "Unknown"
    local displayName = Player.DisplayName or playerName

    local data = {
        content = nil,
        embeds = {{
            title = "🍎 FRUIT FOUND!",
            description = string.format(
                "**Fruit:** %s\n**Rarity:** %s ⭐\n**Player:** %s (@%s)\n**Server:** `%s`\n**Hops:** %d\n**Position:** %s\n**Mode:** %s\n**Team:** %s",
                fruitData.Name,
                rarity,
                displayName,
                playerName,
                string.sub(JobId, 1, 25),
                ServerHop.HopCount,
                tostring(fruitData.Position),
                Config.ByPass and "ByPass (Instant)" or ("Tween (Speed: " .. Config.TweenSpeed .. ")"),
                Config.Team
            ),
            color = tier >= 5 and 16711680 or (tier >= 4 and 16776960 or (tier >= 3 and 65280 or 5592405)),
            thumbnail = {url = "https://tr.rbxcdn.com/180DAY-placeholder/150/150/Image/Webp/noFilter"},
            footer = {text = "ObiisenpaiHub | Blox Fruit Auto Find"},
            timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ")
        }}
    }

    pcall(function()
        local jsonData = HttpService:JSONEncode(data)
        local httpRequest = (syn and syn.request) or (http and http.request) or request or http_request
        if httpRequest then
            httpRequest({
                Url = Config.WebhookURL,
                Method = "POST",
                Headers = {["Content-Type"] = "application/json"},
                Body = jsonData
            })
            Notify("📨 Webhook", "Đã gửi thông báo Discord!", 3)
        end
    end)
end

-- ═══════════════════════════════════════════
-- SERVER HOP ENGINE (Đồng bộ HopServer delay)
-- ═══════════════════════════════════════════
function ServerHop:GetServers()
    local servers = {}
    local cursor = ""
    local attempts = 0

    repeat
        attempts = attempts + 1
        local url = string.format(
            "https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100%s",
            PlaceId,
            cursor ~= "" and ("&cursor=" .. cursor) or ""
        )

        local success, result = pcall(function()
            return game:HttpGet(url)
        end)

        if success then
            local ok, data = pcall(function() return HttpService:JSONDecode(result) end)
            if ok and data and data.data then
                for _, server in ipairs(data.data) do
                    if server.id ~= JobId and
                       server.playing and server.maxPlayers and
                       server.playing < server.maxPlayers and
                       server.playing > 0 then
                        table.insert(servers, {
                            id = server.id,
                            playing = server.playing,
                            maxPlayers = server.maxPlayers,
                        })
                    end
                end
            end
            cursor = (data and data.nextPageCursor) or nil
        else
            cursor = nil
        end
    until not cursor or attempts >= 5

    return servers
end

function ServerHop:GetBestServer()
    local servers = self:GetServers()

    if #servers == 0 then
        Notify("⚠️ Warning", "Không tìm thấy server, thử lại...", 3)
        task.wait(3)
        servers = self:GetServers()
        if #servers == 0 then return nil end
    end

    if Config.PreferredServer == "Lowest" then
        table.sort(servers, function(a, b) return a.playing < b.playing end)
    else
        for i = #servers, 2, -1 do
            local j = math.random(1, i)
            servers[i], servers[j] = servers[j], servers[i]
        end
    end

    return servers[1]
end

function ServerHop:Hop()
    if self.FoundFruit then return end

    self.HopCount = self.HopCount + 1
    self.IsHopping = true

    local hopDelay = Config.HopDelay
    
    -- ═══ HIỂN THỊ COUNTDOWN HOP LÊN MÀN HÌNH ═══
    Notify("🔄 Hop Server",
        string.format("Hop #%d | Chờ %d giây trước khi hop...", self.HopCount, hopDelay),
        hopDelay + 1)

    UpdateGUI(string.format("⏳ Hop trong %ds...", hopDelay), self.HopCount)

    -- Countdown hiển thị
    for i = hopDelay, 1, -1 do
        UpdateGUI(string.format("⏳ Hop trong %ds...", i), self.HopCount)
        task.wait(1)
    end

    UpdateGUI("🔄 Đang tìm server...", self.HopCount)

    local server = self:GetBestServer()

    if server then
        Notify("🌐 Server Found",
            string.format("Players: %d/%d | Đang teleport...", server.playing, server.maxPlayers),
            3)
        UpdateGUI("🌐 Teleporting...", self.HopCount)

        task.wait(0.5)

        local success, err = pcall(function()
            TeleportService:TeleportToPlaceInstance(PlaceId, server.id, Player)
        end)

        if not success then
            warn("[ObiisenpaiHub] Teleport failed:", err)
            task.wait(3)
            pcall(function()
                TeleportService:Teleport(PlaceId, Player)
            end)
        end

        task.wait(10)
        if not self.FoundFruit then
            self:Hop()
        end
    else
        Notify("❌ Error", "Không tìm được server! Thử lại sau 5s...", 5)
        task.wait(5)
        if not self.FoundFruit then
            self:Hop()
        end
    end
end

-- ═══════════════════════════════════════════
-- ANTI-DISCONNECT
-- ═══════════════════════════════════════════
local function SetupAntiDisconnect()
    TeleportService.TeleportInitFailed:Connect(function(_, err)
        warn("[ObiisenpaiHub] Teleport failed:", err)
        task.wait(5)
        if not ServerHop.FoundFruit then
            ServerHop:Hop()
        end
    end)
end

-- ═══════════════════════════════════════════
-- GUI HIỂN THỊ
-- ═══════════════════════════════════════════
local function CreateGUI()
    pcall(function()
        local old = Player.PlayerGui:FindFirstChild("ObiisenpaiHubGUI")
        if old then old:Destroy() end

        local ScreenGui = Instance.new("ScreenGui")
        ScreenGui.Name = "ObiisenpaiHubGUI"
        ScreenGui.ResetOnSpawn = false
        ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        ScreenGui.Parent = Player.PlayerGui

        local Frame = Instance.new("Frame")
        Frame.Size = UDim2.new(0, 320, 0, 160)
        Frame.Position = UDim2.new(0, 10, 0.5, -80)
        Frame.BackgroundColor3 = Color3.fromRGB(15, 15, 25)
        Frame.BackgroundTransparency = 0.1
        Frame.BorderSizePixel = 0
        Frame.Parent = ScreenGui

        local Corner = Instance.new("UICorner")
        Corner.CornerRadius = UDim.new(0, 12)
        Corner.Parent = Frame

        local Stroke = Instance.new("UIStroke")
        Stroke.Color = Color3.fromRGB(130, 50, 255)
        Stroke.Thickness = 2
        Stroke.Transparency = 0.2
        Stroke.Parent = Frame

        local Title = Instance.new("TextLabel")
        Title.Size = UDim2.new(1, 0, 0, 30)
        Title.BackgroundTransparency = 1
        Title.Text = "🍎 OBIISENPAI HUB - FIND FRUIT"
        Title.TextColor3 = Color3.fromRGB(255, 170, 50)
        Title.TextSize = 14
        Title.Font = Enum.Font.GothamBold
        Title.Parent = Frame

        local function MakeLabel(name, yPos, color)
            local label = Instance.new("TextLabel")
            label.Name = name
            label.Size = UDim2.new(1, -20, 0, 22)
            label.Position = UDim2.new(0, 10, 0, yPos)
            label.BackgroundTransparency = 1
            label.TextColor3 = color
            label.TextSize = 12
            label.Font = Enum.Font.Gotham
            label.TextXAlignment = Enum.TextXAlignment.Left
            label.Text = ""
            label.Parent = Frame
            return label
        end

        local status = MakeLabel("Status", 32, Color3.fromRGB(200, 200, 200))
        status.Text = "Status: Đang khởi động..."

        local hopLabel = MakeLabel("HopCount", 54, Color3.fromRGB(150, 200, 255))
        hopLabel.Text = "Hops: 0"

        local modeLabel = MakeLabel("Mode", 76, Color3.fromRGB(180, 255, 180))
        modeLabel.Text = string.format("Mode: %s | Speed: %d | Team: %s",
            Config.ByPass and "ByPass" or "Tween",
            Config.TweenSpeed,
            Config.Team)

        local serverLabel = MakeLabel("ServerInfo", 98, Color3.fromRGB(150, 150, 150))
        serverLabel.Text = "Server: " .. string.sub(JobId, 1, 24) .. "..."

        local webhookLabel = MakeLabel("WebhookInfo", 120, Color3.fromRGB(120, 120, 180))
        webhookLabel.Text = "Webhook: " .. (Config.WebhookEnabled and "✅ Bật" or "❌ Tắt")
        
        -- Kéo thả GUI
        local dragging, dragInput, dragStart, startPos
        Frame.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or
               input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                dragStart = input.Position
                startPos = Frame.Position
                input.Changed:Connect(function()
                    if input.UserInputState == Enum.UserInputState.End then
                        dragging = false
                    end
                end)
            end
        end)
        Frame.InputChanged:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseMovement or
               input.UserInputType == Enum.UserInputType.Touch then
                dragInput = input
            end
        end)
        game:GetService("UserInputService").InputChanged:Connect(function(input)
            if input == dragInput and dragging then
                local delta = input.Position - dragStart
                Frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X,
                                           startPos.Y.Scale, startPos.Y.Offset + delta.Y)
            end
        end)
    end)
end

function UpdateGUI(status, hopCount)
    pcall(function()
        local gui = Player.PlayerGui:FindFirstChild("ObiisenpaiHubGUI")
        if not gui then return end
        local frame = gui:FindFirstChildWhichIsA("Frame")
        if not frame then return end

        local statusLabel = frame:FindFirstChild("Status")
        if statusLabel then statusLabel.Text = "Status: " .. tostring(status) end

        local hopLabel = frame:FindFirstChild("HopCount")
        if hopLabel then hopLabel.Text = "Hops: " .. tostring(hopCount or 0) end
    end)
end

-- ═══════════════════════════════════════════
-- MAIN EXECUTION
-- ═══════════════════════════════════════════
local function Main()
    -- Chờ game load
    if not game:IsLoaded() then
        game.Loaded:Wait()
    end
    task.wait(3)

    -- Chờ character
    local character = Player.Character or Player.CharacterAdded:Wait()
    character:WaitForChild("HumanoidRootPart", 15)
    task.wait(2)

    -- Setup
    SetupAntiDisconnect()
    CreateGUI()

    -- ═══ AUTO JOIN TEAM (Đồng bộ Script Ngoài) ═══
    AutoJoinTeam()

    Notify("🚀 ObiisenpaiHub",
        string.format("Find Fruit đang chạy!\nMode: %s | Speed: %d\nTeam: %s | HopDelay: %ds",
            Config.ByPass and "ByPass" or "Tween",
            Config.TweenSpeed,
            Config.Team,
            Config.HopDelay), 8)

    UpdateGUI("🔍 Scanning...", ServerHop.HopCount)

    -- ═══ SCAN FRUIT ═══
    local scanAttempts = 0
    local fruitFound = false

    repeat
        scanAttempts = scanAttempts + 1
        UpdateGUI(string.format("🔍 Scan %d/%d...", scanAttempts, Config.MaxScanAttempts), ServerHop.HopCount)

        local fruits = FruitDetector:MasterScan()

        if #fruits > 0 then
            fruitFound = true
            ServerHop.FoundFruit = true

            -- Tìm fruit có rarity cao nhất
            local bestFruit = fruits[1]
            local bestTier = 0
            for _, fruit in ipairs(fruits) do
                local _, tier = SmartAPI:GetFruitRarity(fruit.Name)
                if tier > bestTier then
                    bestTier = tier
                    bestFruit = fruit
                end
            end

            local rarity, _ = SmartAPI:GetFruitRarity(bestFruit.Name)

            -- ═══ FRUIT FOUND! ═══
            Notify("🍎 FRUIT FOUND!",
                string.format("%s (%s) | Hop #%d\nĐang %s đến fruit...",
                    bestFruit.Name, rarity, ServerHop.HopCount,
                    Config.ByPass and "dịch chuyển" or "bay"), 30)

            UpdateGUI("✅ FOUND: " .. bestFruit.Name .. " (" .. rarity .. ")", ServerHop.HopCount)

            -- Di chuyển đến fruit (Tween hoặc ByPass)
            task.wait(0.5)
            MoveToFruit(bestFruit)

            -- Auto Pickup
            if Config.AutoPickup then
                task.wait(0.5)
                for i = 1, 8 do
                    AutoPickupFruit(bestFruit)
                    task.wait(0.4)
                end
            end

            -- Send Webhook
            SendWebhook(bestFruit)

            if #fruits > 1 then
                Notify("📋 Total Fruits",
                    string.format("Tìm thấy %d fruit trong server!", #fruits), 10)
            end

            -- ═══ SAU KHI NHẶT XONG → HOP ═══
            Notify("✅ Đã nhặt fruit!",
                string.format("Chuẩn bị hop server trong %ds...", Config.HopDelay), Config.HopDelay + 1)

            task.wait(2)

            -- Kiểm tra fruit còn tồn tại không (đã nhặt thành công?)
            local fruitStillExists = fruitData and fruitData.Object and fruitData.Object.Parent ~= nil
            
            -- Hop sau khi nhặt
            ServerHop.FoundFruit = false -- Reset để có thể hop tiếp
            UpdateGUI("🔄 Nhặt xong - Đang hop...", ServerHop.HopCount)
            
            for i = Config.HopDelay, 1, -1 do
                UpdateGUI(string.format("🔄 Hop trong %ds...", i), ServerHop.HopCount)
                task.wait(1)
            end
            
            ServerHop:Hop()
            break
        end

        task.wait(Config.FruitCheckInterval)
    until scanAttempts >= Config.MaxScanAttempts

    -- ═══ KHÔNG TÌM THẤY → HOP ═══
    if not fruitFound then
        Notify("❌ No Fruit",
            string.format("Server trống! Hop trong %ds... (#%d)",
                Config.HopDelay, ServerHop.HopCount + 1), Config.HopDelay + 1)

        UpdateGUI("❌ Không có fruit", ServerHop.HopCount)

        -- Countdown hop
        for i = Config.HopDelay, 1, -1 do
            UpdateGUI(string.format("⏳ Hop trong %ds...", i), ServerHop.HopCount)
            task.wait(1)
        end

        if ServerHop.HopCount < Config.MaxHopAttempts then
            ServerHop:Hop()
        else
            Notify("⚠️ Max Hops", "Đã đạt giới hạn hop!", 10)
            UpdateGUI("⚠️ Đạt giới hạn hop!", ServerHop.HopCount)
        end
    end
end

-- ═══════════════════════════════════════════
-- EXECUTE
-- ═══════════════════════════════════════════
local success, err = pcall(Main)
if not success then
    warn("[ObiisenpaiHub ERROR]:", err)
    Notify("❌ Error", tostring(err), 10)
    task.wait(5)
    if not ServerHop.FoundFruit then
        ServerHop:Hop()
    end
end