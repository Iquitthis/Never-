--[[
  Never Hub — Complete Script (Loader + Hub + Discord Logs + Top Bar Timer)
  - Validates the key and binds it to the Roblox account.
  - Sends an entry log to the Discord GENERAL channel, including who joined, the key used, and the remaining time.
  - Removes the used key from the Created Keys list and records it in Used Keys.
  - Displays a real-time countdown in the Hub GUI Top Bar.
]]

-- ═══════════════════ CONFIG ═══════════════════
local WEBHOOK_GERAL  = "https://discord.com/api/webhooks/1582315592608649337/xaX7iiCd-t_8drm_nMhnTASHg-ic0JJJpR6VISYYsEHFAzJELjDRNsRsUomIIrsBkxBb"
local WEBHOOK_KEYS   = "https://discord.com/api/webhooks/1582948722357174315/uJEi2vICrYkIRymqzu84G_AXhl34dmfHVzJW1z4GttFPNXxMQBE5lLfDyWCxX-5Hgw9s"
local WEBHOOK_USADAS = "https://discord.com/api/webhooks/1582950591703945297/R-VqvpIw0DNa-AWHF1E_EvFE5ndchC_C-cKKKmqHu9w74jtv3ojCfZH-Jc8lG_KV5GQm"
local DISCORD_INVITE = nil
local DISCORD_CODE   = "ZrYbmmfRQ"
local KEY_FILE       = "NeverHub_key.txt"
local REGISTRY_FILE  = "NeverHub_KeysCriadas_DB.json"
local USED_FILE      = "NeverHub_KeysUsadas.txt"
local HEARTBEAT      = 60
local LOGO           = "rbxassetid://88881203131634"

-- ═══════════════════ SERVICES ═══════════════════
local Players      = game:GetService("Players")
local HttpService  = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")
local RunService   = game:GetService("RunService")
local CoreGui      = game:GetService("CoreGui")
local StarterGui   = game:GetService("StarterGui")
local LocalPlayer  = Players.LocalPlayer
while not LocalPlayer do task.wait(0.1); LocalPlayer = Players.LocalPlayer end

local genv = (getgenv and getgenv()) or _G
local httpRequest = (syn and syn.request) or (http and http.request) or http_request or request or (fluxus and fluxus.request)

local C = {
    bg = Color3.fromRGB(253, 244, 245),
    panel = Color3.fromRGB(254, 254, 254),
    active = Color3.fromRGB(255, 228, 230),
    line = Color3.fromRGB(242, 222, 224),
    text = Color3.fromRGB(40, 22, 26),
    dim = Color3.fromRGB(130, 92, 98),
    accent = Color3.fromRGB(225, 45, 58),
    accent2 = Color3.fromRGB(170, 20, 35),
    light = Color3.fromRGB(255, 170, 175),
    shadow = Color3.fromRGB(140, 15, 25),
    ok = Color3.fromRGB(30, 150, 80),
    err = Color3.fromRGB(200, 28, 44),
}

-- ═══════════════════ UTIL ═══════════════════
local function new(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props) do o[k] = v end
    if parent then o.Parent = parent end
    return o
end
local function round(o, r) return new("UICorner", { CornerRadius = UDim.new(0, r) }, o) end
local function stroke(o, color, thick, transp)
    return new("UIStroke", {
        Color = color, Thickness = thick, Transparency = transp or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, o)
end
local function tween(o, t, props, style)
    TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end

local function toast(title, text)
    pcall(function()
        StarterGui:SetCore("SendNotification", { Title = title, Text = text, Duration = 5 })
    end)
end

local function guiParent()
    if type(gethui) == "function" then
        local ok, h = pcall(gethui)
        if ok and h then return h end
    end
    return CoreGui
end

-- ═══════════════════ ARQUIVOS LOCAIS ═══════════════════
local function readSavedKey()
    if type(isfile) ~= "function" or type(readfile) ~= "function" then return nil end
    local ok, v = pcall(function()
        if isfile(KEY_FILE) then return readfile(KEY_FILE) end
        return nil
    end)
    if ok and type(v) == "string" then
        v = v:gsub("%s+", "")
        if v ~= "" then return v end
    end
    return nil
end
local function saveKey(key)
    if type(writefile) == "function" then pcall(writefile, KEY_FILE, key) end
end
local function deleteSavedKey()
    if type(delfile) == "function" then pcall(function() if isfile(KEY_FILE) then delfile(KEY_FILE) end end) end
end

local function getDeviceId()
    local ok, id = pcall(function() return game:GetService("RbxAnalyticsService"):GetClientId() end)
    if ok and type(id) == "string" and id ~= "" then return id end
    return "unknown"
end

local function payloadFor(key)
    return { key = key, userId = LocalPlayer.UserId, username = LocalPlayer.Name, deviceId = getDeviceId() }
end

-- ═══════════════════ KEYLIB ═══════════════════
local KEY_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
local KEY_SECRET = { 0x9D464652, 0xA520EC70, 0x4466AA2E, 0x510C6CFC }
local KEY_KINDS = {
    [0] = { id = "1d",   label = "1 dia",      seconds = 1 * 86400 },
    [1] = { id = "3d",   label = "3 dias",     seconds = 3 * 86400 },
    [2] = { id = "7d",   label = "7 dias",     seconds = 7 * 86400 },
    [3] = { id = "30d",  label = "30 dias",    seconds = 30 * 86400 },
    [4] = { id = "perm", label = "Permanente", seconds = nil },
}

local function mul32(a, b)
    local ah, al = math.floor(a / 65536), a % 65536
    local bh, bl = math.floor(b / 65536), b % 65536
    return (al * bl + ((ah * bl + al * bh) % 65536) * 65536) % 4294967296
end

local function keyMac(nonce, kindIndex)
    local a = bit32.bxor(nonce, mul32(kindIndex + 1, 0x9E3779B1))
    for i = 1, #KEY_SECRET do
        a = bit32.bxor(a, KEY_SECRET[i])
        a = bit32.bxor(a, bit32.rshift(a, 16))
        a = mul32(a, 0x85EBCA6B)
        a = bit32.bxor(a, bit32.rshift(a, 13))
        a = mul32(a, 0xC2B2AE35)
        a = bit32.bxor(a, bit32.rshift(a, 16))
    end
    return bit32.rshift(a, 7)
end

local function pushBits(bits, value, n)
    for i = n - 1, 0, -1 do bits[#bits + 1] = math.floor(value / 2 ^ i) % 2 end
end

local function decodeKey(key)
    local a, b, c = tostring(key):match("^NEVER%-(%w%w%w%w)%-(%w%w%w%w)%-(%w%w%w%w)$")
    if not a then return nil end
    local s = a .. b .. c
    local bits = {}
    for i = 1, 12 do
        local idx = KEY_ALPHABET:find(s:sub(i, i), 1, true)
        if not idx then return nil end
        for j = 4, 0, -1 do bits[#bits + 1] = math.floor((idx - 1) / 2 ^ j) % 2 end
    end
    local pos = 1
    local function take(n)
        local v = 0
        for _ = 1, n do v = v * 2 + bits[pos]; pos = pos + 1 end
        return v
    end
    local kindIndex = take(3)
    local nonce = take(32)
    local mac = take(25)
    if not KEY_KINDS[kindIndex] then return nil end
    if keyMac(nonce, kindIndex) ~= mac then return nil end
    return kindIndex
end

-- Activation and account binding
local ACTIVATION_FILE = "NeverHub_ativacao.txt"

local function getActivationData(key)
    local mem = genv.NeverHubActivations
    if not mem then mem = {}; genv.NeverHubActivations = mem end
    if mem[key] then return mem[key] end

    local old = ""
    if type(isfile) == "function" and type(readfile) == "function" then
        local ok, content = pcall(function() return isfile(ACTIVATION_FILE) and readfile(ACTIVATION_FILE) or "" end)
        if ok and type(content) == "string" then old = content end
    end

    for k, t, uid in old:gmatch("(NEVER%-[%w%-]+)|(%d+)|?(%d*)") do
        if k == key then
            local rec = { time = tonumber(t), userId = tonumber(uid) or LocalPlayer.UserId, isFirst = false }
            mem[key] = rec
            return rec
        end
    end

    local now = os.time()
    local rec = { time = now, userId = LocalPlayer.UserId, isFirst = true }
    mem[key] = rec
    if type(writefile) == "function" then
        pcall(writefile, ACTIVATION_FILE, old .. key .. "|" .. now .. "|" .. LocalPlayer.UserId .. "\n")
    end
    return rec
end

local function fmtRemaining(sec)
    if sec == nil then return "Lifetime (No expiration)" end
    sec = math.max(0, math.floor(sec))
    local d = math.floor(sec / 86400)
    local h = math.floor((sec % 86400) / 3600)
    local m = math.floor((sec % 3600) / 60)
    local s = sec % 60
    if d > 0 then return string.format("%dd %02dh %02dm", d, h, m) end
    if h > 0 then return string.format("%02dh %02dm %02ds", h, m, s) end
    return string.format("%02dm %02ds", m, s)
end

local function fmtTopBar(sec)
    if sec == nil then return "KEY: LIFETIME" end
    sec = math.max(0, math.floor(sec))
    local d = math.floor(sec / 86400)
    local h = math.floor((sec % 86400) / 3600)
    local m = math.floor((sec % 3600) / 60)
    local s = sec % 60
    if d > 0 then return string.format("RESTA: %dd %02dh %02dm", d, h, m) end
    return string.format("RESTA: %02d:%02d:%02d", h, m, s)
end

-- ═══════════════════ DISCORD LOGS & KEY MANAGEMENT ═══════════════════
local function sendDiscordWebhook(url, method, bodyTable)
    if not httpRequest then return false end
    local ok, res = pcall(httpRequest, {
        Url = url,
        Method = method or "POST",
        Headers = { ["Content-Type"] = "application/json" },
        Body = bodyTable and HttpService:JSONEncode(bodyTable) or nil,
    })
    if not ok or type(res) ~= "table" then return false end
    local code = res.StatusCode or res.status_code
    return type(code) == "number" and code >= 200 and code < 300
end

-- Moves a key from "Created Keys" to "Used Keys" and updates the Discord message
local function markKeyAsUsed(key, kindLabel)
    task.spawn(function()
        -- 1. Saves to the local Used Keys file
        local alreadyUsed = false
        local usedContent = ""
        if type(isfile) == "function" and type(readfile) == "function" and isfile(USED_FILE) then
            pcall(function() usedContent = readfile(USED_FILE) end)
            if usedContent:find(key, 1, true) then alreadyUsed = true end
        end

        if not alreadyUsed and type(writefile) == "function" then
            local line = string.format("[%s] %s | Type: %s | Player: %s (%d)\n",
                os.date("%d/%m/%Y %H:%M:%S"), key, kindLabel, LocalPlayer.Name, LocalPlayer.UserId)
            pcall(writefile, USED_FILE, usedContent .. line)
        end

        -- 2. Removes the key from the Created Keys list (by editing/deleting the Keys webhook message)
        if type(isfile) == "function" and type(readfile) == "function" and isfile(REGISTRY_FILE) then
            local ok, db = pcall(function() return HttpService:JSONDecode(readfile(REGISTRY_FILE)) end)
            if ok and type(db) == "table" then
                local changed = false
                for idx = #db, 1, -1 do
                    local entry = db[idx]
                    if type(entry.keys) == "table" then
                        for kIdx = #entry.keys, 1, -1 do
                            if entry.keys[kIdx] == key then
                                table.remove(entry.keys, kIdx)
                                changed = true
                            end
                        end
                        if changed and entry.messageId then
                            if #entry.keys == 0 then
                                -- All keys in this batch have been used -> deletes the Created Keys message
                                sendDiscordWebhook(WEBHOOK_KEYS .. "/messages/" .. entry.messageId, "DELETE", nil)
                                table.remove(db, idx)
                            else
                                -- Updates the message by removing the key that was just used
                                local head = ("**Never Hub · Created Keys (%s)** · %d remaining\n"):format(entry.kind or kindLabel, #entry.keys)
                                sendDiscordWebhook(WEBHOOK_KEYS .. "/messages/" .. entry.messageId, "PATCH", {
                                    content = head .. "```\n" .. table.concat(entry.keys, "\n") .. "\n```",
                                    allowed_mentions = { parse = {} }
                                })
                            end
                            break
                        end
                    end
                end
                if changed and type(writefile) == "function" then
                    pcall(writefile, REGISTRY_FILE, HttpService:JSONEncode(db))
                end
            end
        end

        -- 3. Posts to the Used Keys log (only the first time the key is activated)
        if not alreadyUsed then
            sendDiscordWebhook(WEBHOOK_USADAS, "POST", {
                embeds = {
                    {
                        title = "🔑 Key Moved to Used Keys",
                        description = "A key was activated and removed from the available keys list.",
                        color = 15158332,
                        fields = {
                            { name = "Used Key", value = "`" .. key .. "`", inline = true },
                            { name = "Plan", value = kindLabel, inline = true },
                            { name = "Player", value = LocalPlayer.Name .. " (`" .. LocalPlayer.UserId .. "`)", inline = false },
                        },
                        footer = { text = "Never Hub · Controle de Keys" },
                        timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ")
                    }
                }
            })
        end
    end)
end

-- Sends an entry log to the Discord GENERAL channel, including the remaining time
local function logEntryToDiscordGeral(key, kindLabel, remainingSeconds, actTime)
    task.spawn(function()
        local timeRemaining = fmtRemaining(remainingSeconds)
        local expiraEm = remainingSeconds and os.date("%d/%m/%Y at %H:%M:%S", actTime + remainingSeconds) or "Never (Lifetime)"

        sendDiscordWebhook(WEBHOOK_GERAL, "POST", {
            embeds = {
                {
                    title = "🟢 Player Joined Never Hub",
                    color = 3066993,
                    thumbnail = {
                        url = "https://www.roblox.com/headshot-thumbnail/image?userId=" .. tostring(LocalPlayer.UserId) .. "&width=150&height=150&format=png"
                    },
                    fields = {
                        { name = "👤 Player", value = string.format("**%s** (`%d`)", LocalPlayer.Name, LocalPlayer.UserId), inline = true },
                        { name = "🔑 Used Key", value = "`" .. key .. "`", inline = true },
                        { name = "📦 Key Type", value = kindLabel, inline = true },
                        { name = "⏳ Time Remaining", value = "**" .. timeRemaining .. "**", inline = true },
                        { name = "📅 Expires On", value = expiraEm, inline = true },
                    },
                    footer = { text = "Never Hub · General Access Log" },
                    timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ")
                }
            }
        })
    end)
end

-- ═══════════════════ VALIDATION ═══════════════════
local function api(path, payload)
    if path ~= "/validate" then return nil, "Route unavailable." end
    local kindIndex = decodeKey(payload.key)
    if not kindIndex then return { ok = false, message = "Invalid key." } end
    local kind = KEY_KINDS[kindIndex]
    local act = getActivationData(payload.key)
    if act.userId and act.userId ~= LocalPlayer.UserId then
        return { ok = false, message = "This key is already linked to another Roblox account." }
    end
    if kind.seconds == nil then
        return { ok = true, kind = kind.id, label = kind.label, remaining = nil, actTime = act.time }
    end
    local remaining = kind.seconds - (os.time() - act.time)
    if remaining <= 0 then
        return { ok = false, message = "Key expired." }
    end
    return { ok = true, kind = kind.id, label = kind.label, remaining = remaining, actTime = act.time }
end

-- ═══════════════════ EFFECTS ═══════════════════
local FX = {}

-- Particles fall across the screen; colorFn returns the GUI’s current color
function FX.fall(sg, colorFn, visibleFn)
    local layer = new("Frame", {
        Name = "Bolinhas", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
        BorderSizePixel = 0, ZIndex = 0,
    }, sg)
    layer:SetAttribute("NoTheme", true)
    local balls = {}
    for i = 1, 45 do
        local size = math.random(6, 18)
        local f = new("Frame", {
            Size = UDim2.fromOffset(size, size), AnchorPoint = Vector2.new(0.5, 0.5),
            BorderSizePixel = 0, BackgroundTransparency = math.random(15, 60) / 100,
            BackgroundColor3 = colorFn(),
        }, layer)
        f:SetAttribute("NoTheme", true)
        new("UICorner", { CornerRadius = UDim.new(1, 0) }, f)
        balls[i] = { f = f, x = math.random(), y = -math.random(), speed = math.random(12, 38) / 100, phase = math.random() * 6 }
    end
    local conn
    conn = RunService.RenderStepped:Connect(function(dt)
        layer.Visible = visibleFn == nil or visibleFn()
        if not layer.Visible then return end
        local color, t = colorFn(), os.clock()
        for _, b in ipairs(balls) do
            b.y = b.y + b.speed * dt
            if b.y > 1.05 then b.y, b.x = -0.05, math.random() end
            b.f.Position = UDim2.new(b.x, math.sin(t + b.phase) * 12, b.y, 0)
            b.f.BackgroundColor3 = color
        end
    end)
    layer.Destroying:Connect(function() conn:Disconnect() end)
    return layer
end

-- Onda no lugar do clique
function FX.burst(sg, button, color)
    local center = button.AbsolutePosition - sg.AbsolutePosition + button.AbsoluteSize / 2
    local ring = new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(center.X, center.Y),
        Size = UDim2.fromOffset(10, 10), BackgroundColor3 = color, BackgroundTransparency = 0.45,
        BorderSizePixel = 0, ZIndex = 50,
    }, sg)
    ring:SetAttribute("NoTheme", true)
    new("UICorner", { CornerRadius = UDim.new(1, 0) }, ring)
    tween(ring, 0.4, { Size = UDim2.fromOffset(110, 110), BackgroundTransparency = 1 })
    task.delay(0.42, function() ring:Destroy() end)
end
genv.NeverHubFX = FX

-- ═══════════════════ DISCORD SCREEN ═══════════════════
local function showSplash(onClose)
    local parentGui = guiParent()
    local old = parentGui:FindFirstChild("NeverHubSplash")
    if old then old:Destroy() end

    local sg = new("ScreenGui", {
        Name = "NeverHubSplash", ResetOnSpawn = false, IgnoreGuiInset = true,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 999,
    })
    if syn and syn.protect_gui then pcall(syn.protect_gui, sg) end
    if not pcall(function() sg.Parent = parentGui end) then
        sg.Parent = LocalPlayer:WaitForChild("PlayerGui")
    end

    local backdrop = new("Frame", {
        Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 1, BorderSizePixel = 0, Active = true, ZIndex = -1,
    }, sg)
    tween(backdrop, 0.35, { BackgroundTransparency = 0.45 })
    FX.fall(sg, function() return C.accent end)

    local card = new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(340, 370), BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0, ZIndex = 2,
    }, sg)
    round(card, 64)
    stroke(card, C.light, 3, 0.2)
    new("UIGradient", { Rotation = 90, Color = ColorSequence.new(C.accent, C.accent2) }, card)

    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
    local target = math.clamp(math.min(vp.X / 380, vp.Y / 410), 0.5, 1)
    local scale = new("UIScale", { Scale = 0 }, card)
    tween(scale, 0.55, { Scale = target }, Enum.EasingStyle.Back)

    local function label(y, h, text, size, font, parent)
        return new("TextLabel", {
            Position = UDim2.new(0, 10, 0, y), Size = UDim2.new(1, -20, 0, h), BackgroundTransparency = 1,
            Text = text, Font = font or Enum.Font.GothamBold, TextSize = size,
            TextColor3 = Color3.new(1, 1, 1), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 3,
        }, parent or card)
    end

    local icon = new("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 34), Size = UDim2.fromOffset(100, 100),
        BackgroundColor3 = C.panel, BorderSizePixel = 0, Image = LOGO, ScaleType = Enum.ScaleType.Crop, ZIndex = 3,
    }, card)
    round(icon, 30)
    stroke(icon, Color3.new(1, 1, 1), 3, 0)
    local nameLbl = label(146, 26, "Never Hub", 20, Enum.Font.GothamBlack)
    label(172, 18, "discord.gg/" .. DISCORD_CODE, 12, Enum.Font.GothamMedium)

    local function stat(x, title, dot)
        local f = new("Frame", {
            Position = UDim2.fromOffset(x, 204), Size = UDim2.fromOffset(138, 66),
            BackgroundColor3 = C.shadow, BackgroundTransparency = 0.35, BorderSizePixel = 0, ZIndex = 3,
        }, card)
        round(f, 18)
        local d = new("Frame", {
            Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(9, 9),
            BackgroundColor3 = dot, BorderSizePixel = 0, ZIndex = 4,
        }, f)
        round(d, 9)
        label(9, 18, title, 10, Enum.Font.GothamBold, f)
        return label(30, 28, "...", 22, Enum.Font.GothamBlack, f)
    end
    local onlineNum = stat(26, "ONLINE", Color3.fromRGB(60, 230, 120))
    local totalNum  = stat(176, "MEMBROS", Color3.new(1, 1, 1))

    local function button(props)
        props.AutoButtonColor, props.BorderSizePixel, props.ZIndex = false, 0, 4
        props.Font = Enum.Font.GothamBlack
        local b = new("TextButton", props, card)
        local bs = new("UIScale", { Scale = 1 }, b)
        b.MouseEnter:Connect(function() tween(bs, 0.12, { Scale = 1.06 }) end)
        b.MouseLeave:Connect(function() tween(bs, 0.12, { Scale = 1 }) end)
        b.MouseButton1Down:Connect(function() tween(bs, 0.08, { Scale = 0.9 }) end)
        b.MouseButton1Up:Connect(function() tween(bs, 0.2, { Scale = 1 }, Enum.EasingStyle.Back) end)
        return b
    end

    local copy = button({
        AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 290), Size = UDim2.fromOffset(288, 46),
        BackgroundColor3 = C.panel, Text = "COPIAR LINK", TextSize = 14, TextColor3 = C.accent2,
    })
    round(copy, 18)
    copy.Activated:Connect(function()
        FX.burst(sg, copy, C.light)
        local clip = setclipboard or toclipboard
        local ok = clip and pcall(clip, "https://discord.gg/" .. DISCORD_CODE)
        copy.Text = ok and "COPIED ✓" or "NO CLIPBOARD"
    end)

    local close = button({
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -40, 0, 40), Size = UDim2.fromOffset(36, 36),
        BackgroundColor3 = C.panel, Text = "X", TextSize = 15, TextColor3 = C.accent2,
    })
    round(close, 14)
    local closing = false
    close.Activated:Connect(function()
        if closing then return end
        closing = true
        FX.burst(sg, close, C.light)
        TweenService:Create(scale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0 }):Play()
        tween(backdrop, 0.4, { BackgroundTransparency = 1 })
        task.delay(0.43, function()
            sg:Destroy()
            onClose()
        end)
    end)

    task.spawn(function()
        local function get(url)
            if not httpRequest then return nil end
            local ok, r = pcall(httpRequest, { Url = url, Method = "GET" })
            if ok and type(r) == "table" and (r.StatusCode or r.status_code) == 200 then return r.Body end
            return nil
        end
        local body = get("https://discord.com/api/v10/invites/" .. DISCORD_CODE .. "?with_counts=true")
        local ok, data = pcall(function() return game:GetService("HttpService"):JSONDecode(body) end)
        if not sg.Parent then return end
        if not ok or type(data) ~= "table" then
            onlineNum.Text, totalNum.Text = "-", "-"
            return
        end
        onlineNum.Text = tostring(data.approximate_presence_count or "-")
        totalNum.Text = tostring(data.approximate_member_count or "-")
        local g = data.guild
        if type(g) ~= "table" then return end
        if type(g.name) == "string" then nameLbl.Text = g.name end
        if type(g.id) ~= "string" or type(g.icon) ~= "string" or not g.id:match("^%d+$") or not g.icon:match("^[%w_]+$") then return end
        if not writefile or not getcustomasset then return end
        local png = get("https://cdn.discordapp.com/icons/" .. g.id .. "/" .. g.icon .. ".png?size=256")
        if not png then return end
        local saved, asset = pcall(function()
            writefile("neverhub_dc.png", png)
            return getcustomasset("neverhub_dc.png")
        end)
        if saved and sg.Parent then icon.Image = asset end
    end)
end

-- ═══════════════════ INTERFACE DO LOADER ═══════════════════
local CARD_W, CARD_H = 400, 316

local function fitScale()
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
    return math.clamp(math.min(vp.X / (CARD_W + 40), vp.Y / (CARD_H + 40)), 0.5, 1)
end

local function buildUI()
    local parentGui = guiParent()
    local old = parentGui:FindFirstChild("NeverHubKey")
    if old then old:Destroy() end

    local sg = new("ScreenGui", {
        Name = "NeverHubKey", ResetOnSpawn = false, IgnoreGuiInset = true,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 999,
    })
    if syn and syn.protect_gui then pcall(syn.protect_gui, sg) end
    if not pcall(function() sg.Parent = parentGui end) then
        sg.Parent = LocalPlayer:WaitForChild("PlayerGui")
    end

    local conns = {}
    sg.Destroying:Connect(function()
        for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    end)

    local backdrop = new("Frame", {
        Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 1, BorderSizePixel = 0, Active = true,
    }, sg)
    tween(backdrop, 0.3, { BackgroundTransparency = 0.45 })
    backdrop.ZIndex = -1
    FX.fall(sg, function() return C.accent end)

    local holder = new("Frame", {
        Name = "Holder", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(CARD_W, CARD_H), BackgroundTransparency = 1, ZIndex = 2,
    }, sg)
    local scale = new("UIScale", { Scale = 0 }, holder)
    tween(scale, 0.45, { Scale = fitScale() }, Enum.EasingStyle.Back)
    local cam = workspace.CurrentCamera
    if cam then
        conns[#conns + 1] = cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
            scale.Scale = fitScale()
        end)
    end

    local shadow = new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 10),
        Size = UDim2.new(1, 26, 1, 26), BackgroundColor3 = C.shadow, BackgroundTransparency = 0.78,
        BorderSizePixel = 0, ZIndex = 1,
    }, holder)
    round(shadow, 30)

    local card = new("Frame", {
        Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.bg, BorderSizePixel = 0, ZIndex = 2,
    }, holder)
    round(card, 20)
    local edge = stroke(card, Color3.new(1, 1, 1), 2.5, 0)
    local edgeGrad = new("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, C.accent),
            ColorSequenceKeypoint.new(0.35, C.accent2),
            ColorSequenceKeypoint.new(0.65, C.light),
            ColorSequenceKeypoint.new(1, C.accent),
        }),
    }, edge)

    local logo = new("ImageLabel", {
        Position = UDim2.fromOffset(20, 18), Size = UDim2.fromOffset(52, 52),
        BackgroundColor3 = C.panel, BorderSizePixel = 0, Image = LOGO, ScaleType = Enum.ScaleType.Fit, ZIndex = 3,
    }, card)
    round(logo, 14)
    stroke(logo, C.accent, 2, 0)

    new("TextLabel", {
        Position = UDim2.fromOffset(84, 20), Size = UDim2.new(1, -140, 0, 26), BackgroundTransparency = 1,
        Text = "NEVER HUB", Font = Enum.Font.GothamBlack, TextSize = 22, TextColor3 = C.accent,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3,
    }, card)
    new("TextLabel", {
        Position = UDim2.fromOffset(84, 46), Size = UDim2.new(1, -140, 0, 18), BackgroundTransparency = 1,
        Text = "Key Activation", Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = C.dim,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3,
    }, card)

    local closeBtn = new("TextButton", {
        AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 16), Size = UDim2.fromOffset(30, 30),
        BackgroundColor3 = C.active, BorderSizePixel = 0, Text = "X", Font = Enum.Font.GothamBold,
        TextSize = 13, TextColor3 = C.accent2, AutoButtonColor = false, ZIndex = 3,
    }, card)
    round(closeBtn, 10)
    local closing = false
    closeBtn.Activated:Connect(function()
        if closing then return end
        closing = true
        FX.burst(sg, closeBtn, C.accent)
        TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0 }):Play()
        tween(backdrop, 0.35, { BackgroundTransparency = 1 })
        task.delay(0.38, function() sg:Destroy() end)
    end)

    local divider = new("Frame", {
        Position = UDim2.fromOffset(20, 84), Size = UDim2.new(1, -40, 0, 3), BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0, ZIndex = 3,
    }, card)
    round(divider, 2)
    local divGrad = new("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, C.accent2),
            ColorSequenceKeypoint.new(0.5, C.accent),
            ColorSequenceKeypoint.new(1, C.light),
        }),
    }, divider)

    new("TextLabel", {
        Position = UDim2.fromOffset(20, 98), Size = UDim2.new(1, -40, 0, 16), BackgroundTransparency = 1,
        Text = "Paste your key below", Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = C.dim,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3,
    }, card)

    local inputFrame = new("Frame", {
        Position = UDim2.fromOffset(20, 120), Size = UDim2.new(1, -40, 0, 48), BackgroundColor3 = C.panel,
        BorderSizePixel = 0, ZIndex = 3,
    }, card)
    round(inputFrame, 12)
    local inputStroke = stroke(inputFrame, C.line, 1.6, 0)
    local box = new("TextBox", {
        Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -28, 1, 0), BackgroundTransparency = 1,
        Text = "", PlaceholderText = "NEVER-XXXX-XXXX-XXXX", PlaceholderColor3 = Color3.fromRGB(190, 160, 164),
        Font = Enum.Font.Code, TextSize = 17, TextColor3 = C.text, ClearTextOnFocus = false,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4,
    }, inputFrame)
    box.Focused:Connect(function() tween(inputStroke, 0.15, { Color = C.accent, Thickness = 2.2 }) end)
    box.FocusLost:Connect(function() tween(inputStroke, 0.15, { Color = C.line, Thickness = 1.6 }) end)

    local btn = new("TextButton", {
        Position = UDim2.fromOffset(20, 180), Size = UDim2.new(1, -40, 0, 46), BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0, Text = "", AutoButtonColor = false, ZIndex = 3,
    }, card)
    round(btn, 12)
    new("UIGradient", { Rotation = 0, Color = ColorSequence.new(C.accent, C.accent2) }, btn)
    local btnScale = new("UIScale", { Scale = 1 }, btn)
    local btnText = new("TextLabel", {
        Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "VERIFY KEY",
        Font = Enum.Font.GothamBlack, TextSize = 15, TextColor3 = Color3.new(1, 1, 1), ZIndex = 4,
    }, btn)
    btn.MouseEnter:Connect(function() tween(btnScale, 0.12, { Scale = 1.02 }) end)
    btn.MouseLeave:Connect(function() tween(btnScale, 0.12, { Scale = 1 }) end)
    btn.MouseButton1Down:Connect(function() tween(btnScale, 0.08, { Scale = 0.97 }) end)
    btn.MouseButton1Up:Connect(function() tween(btnScale, 0.08, { Scale = 1.02 }) end)

    local status = new("TextLabel", {
        Position = UDim2.fromOffset(20, 236), Size = UDim2.new(1, -40, 0, 34), BackgroundTransparency = 1,
        Text = "The key is locked to the first Roblox account that uses it.", Font = Enum.Font.GothamMedium, TextSize = 12,
        TextColor3 = C.dim, TextWrapped = true, ZIndex = 3,
    }, card)

    new("TextLabel", {
        Position = UDim2.fromOffset(20, 280), Size = UDim2.new(1, -40, 0, 22), BackgroundTransparency = 1,
        Text = "The key expires automatically when its time runs out.", Font = Enum.Font.Gotham, TextSize = 10,
        TextColor3 = Color3.fromRGB(175, 140, 146), ZIndex = 3,
    }, card)

    conns[#conns + 1] = RunService.RenderStepped:Connect(function()
        local t = os.clock()
        edgeGrad.Rotation = (t * 90) % 360
        divGrad.Offset = Vector2.new(math.sin(t * 1.6) * 0.35, 0)
    end)

    local ui = {}
    local submitCb
    local busy = false

    local function submit()
        if submitCb then task.spawn(submitCb, box.Text) end
    end
    btn.Activated:Connect(function()
        FX.burst(sg, btn, C.light)
        submit()
    end)
    box.FocusLost:Connect(function(enter) if enter then submit() end end)

    function ui.onSubmit(cb) submitCb = cb end
    function ui.setInput(text) box.Text = text end
    function ui.setStatus(text, kind)
        status.Text = text
        status.TextColor3 = (kind == "ok" and C.ok) or (kind == "err" and C.err) or (kind == "load" and C.accent) or C.dim
    end
    function ui.setBusy(b)
        if b == busy then return end
        busy = b
        if b then
            task.spawn(function()
                local i = 0
                while busy and sg.Parent do
                    i = i % 3 + 1
                    btnText.Text = "VERIFYING" .. string.rep(".", i)
                    task.wait(0.3)
                end
            end)
        else
            btnText.Text = "VERIFY KEY"
        end
    end
    function ui.shake()
        task.spawn(function()
            for _, dx in ipairs({ -10, 10, -7, 7, -3, 3, 0 }) do
                if not sg.Parent then return end
                holder.Position = UDim2.new(0.5, dx, 0.5, 0)
                task.wait(0.04)
            end
        end)
    end
    function ui.close()
        tween(backdrop, 0.25, { BackgroundTransparency = 1 })
        tween(scale, 0.25, { Scale = scale.Scale * 0.9 })
        task.delay(0.28, function() sg:Destroy() end)
    end
    return ui
end

local promptKey
local EMBEDDED_HUB = [=[

-- Never Hub — EQUIPE Corrida Queda — abas MISC + SKINS + PLAYER + CONFIG
local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local TweenService      = game:GetService("TweenService")
local Workspace         = game:GetService("Workspace")
local CoreGui           = game:GetService("CoreGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer     = game:GetService("StarterPlayer")
local HttpService       = game:GetService("HttpService")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do task.wait(0.1); LocalPlayer = Players.LocalPlayer end
local Camera = Workspace.CurrentCamera
while not Camera do task.wait(0.1); Camera = Workspace.CurrentCamera end

local T = {
    bar    = Color3.fromRGB(244, 248, 253),
    rail   = Color3.fromRGB(254, 254, 254),
    bg     = Color3.fromRGB(244, 248, 253),
    panel  = Color3.fromRGB(254, 254, 254),
    active = Color3.fromRGB(226, 239, 255),
    line   = Color3.fromRGB(223, 231, 242),
    off    = Color3.fromRGB(221, 230, 242),
    text   = Color3.fromRGB(28, 36, 50),
    dim    = Color3.fromRGB(112, 128, 150),
    accent = Color3.fromRGB(0, 150, 255),
    brand  = Enum.Font.Michroma,
}

local MISC_IMAGE = "rbxassetid://120931571546328"
local themeImages = {}
local DW, DH   = 680, 440
local SIDE_W   = 52
local topH     = 58
local gap      = 10

local conns = {}
local function connect(sig, fn)
    local c = sig:Connect(fn)
    conns[#conns + 1] = c
    return c
end

local function new(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props) do o[k] = v end
    if parent then o.Parent = parent end
    return o
end

local function round(o, r) return new("UICorner", { CornerRadius = UDim.new(0, r or 6) }, o) end
local function circle(o) return new("UICorner", { CornerRadius = UDim.new(1, 0) }, o) end
local function stroke(o, col, th, tr) return new("UIStroke", { Color = col, Thickness = th or 1, Transparency = tr or 0 }, o) end
local function tween(o, t, props) pcall(function() TweenService:Create(o, TweenInfo.new(t), props):Play() end) end

local orders = {}
local function nextOrder(p) orders[p] = (orders[p] or 0) + 1; return orders[p] end

local function guiParent()
    if typeof(gethui) == "function" then
        local ok, h = pcall(gethui)
        if ok and h then return h end
    end
    local ok = pcall(function() local f = Instance.new("Frame"); f.Parent = CoreGui; f:Destroy() end)
    if ok then return CoreGui end
    return LocalPlayer:WaitForChild("PlayerGui")
end

local function randName()
    local t = {}
    for i = 1, 12 do t[i] = string.char(math.random(97, 122)) end
    return table.concat(t)
end

local function iconHolder(parent)
    return new("Frame", {
        Size = UDim2.fromOffset(28, 28), AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1,
    }, parent)
end

local function seg(parent, x1, y1, x2, y2, th, list)
    local dx, dy = x2 - x1, y2 - y1
    local f = new("Frame", {
        Size = UDim2.fromOffset(math.sqrt(dx*dx + dy*dy) + th*0.6, th),
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset((x1+x2)/2, (y1+y2)/2),
        Rotation = math.deg(math.atan2(dy, dx)), BorderSizePixel = 0,
    }, parent)
    circle(f)
    if list then list[#list + 1] = f end
    return f
end

local function painter(parts)
    return { color = function(c) for _, p in ipairs(parts) do p.BackgroundColor3 = c end end }
end

local function iconMisc(parent)
    local f = iconHolder(parent)
    local parts = {}
    for _, dx in ipairs({0, 9}) do
        seg(f,  5+dx,  6, 12+dx, 14, 2.4, parts)
        seg(f, 12+dx, 14,  5+dx, 22, 2.4, parts)
    end
    return painter(parts)
end

local function iconConfig(parent)
    local f = iconHolder(parent)
    local parts = {}
    for i, y in ipairs({ 7, 14, 21 }) do
        seg(f, 5, y, 23, y, 2.2, parts)
        local kx = ({ 10, 18, 12 })[i]
        seg(f, kx, y, kx + 0.1, y, 6, parts)
    end
    return painter(parts)
end

local function imageIcon(parent, image)
    local frame = new("Frame", {
        Size = UDim2.fromOffset(32, 32), AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = T.active,
        BorderSizePixel = 0, Visible = image ~= nil,
    }, parent)
    round(frame, 10)
    local st = stroke(frame, T.line, 1.6, 0)
    local img = new("ImageLabel", {
        Size = UDim2.new(1, -6, 1, -6), AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1,
        Image = image or "", ScaleType = Enum.ScaleType.Fit,
    }, frame)
    round(img, 8)
    return frame, st, img
end

local function iconLogo(parent)
    local _, st, img = imageIcon(parent, MISC_IMAGE)
    themeImages[#themeImages + 1] = img
    return { color = function(c)
        st.Color = c
        img.ImageTransparency = (c == T.accent) and 0 or 0.4
    end }
end

local function iconSkin(parent)
    local f = iconHolder(parent)
    local parts = {}
    seg(f, 14,  4, 14, 24, 2.6, parts)
    seg(f,  4, 14, 24, 14, 2.6, parts)
    seg(f,  8,  8, 20, 20, 1.8, parts)
    seg(f, 20,  8,  8, 20, 1.8, parts)
    local frame, st, img = imageIcon(parent, nil)
    local cur = T.dim
    local o = {}
    function o.color(c)
        cur = c
        for _, p in ipairs(parts) do p.BackgroundColor3 = c end
        st.Color = c
        img.ImageTransparency = (c == T.accent) and 0 or 0.4
    end
    function o.setImage(id)
        img.Image = id
        frame.Visible = true
        f.Visible = false
        o.color(cur)
    end
    return o
end

local parentGui = guiParent()
local gui = new("ScreenGui", {
    Name = randName(), ResetOnSpawn = false, IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 1000,
}, parentGui)

local anchor = new("Frame", {
    Size = UDim2.fromOffset(0, 0), AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, Visible = false,
}, gui)
local fit = new("Frame", {
    Size = UDim2.fromOffset(DW, DH), AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromOffset(0, 0), BackgroundTransparency = 1,
}, anchor)
local fitScale = new("UIScale", { Scale = 1 }, fit)
local root = new("Frame", {
    Size = UDim2.fromScale(1, 1), AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1,
}, fit)
new("UIScale", { Scale = 1 }, root)

local uiMul = 1
local function refit()
    local cam = Workspace.CurrentCamera or Camera
    local vp  = cam.ViewportSize
    local fitMax = math.min(vp.X * 0.94 / DW, vp.Y * 0.92 / DH)
    local base   = math.min(fitMax, 1.25)
    fitScale.Scale = math.max(math.min(base * uiMul, fitMax), 0.2)
end
refit()
connect(Camera:GetPropertyChangedSignal("ViewportSize"), refit)

local shell = new("Frame", {
    Size = UDim2.fromScale(1, 1), BackgroundColor3 = T.bar, BorderSizePixel = 0, Active = true,
}, root)
round(shell, 22)
stroke(shell, T.accent, 1.5, 0.35)

local top  = new("Frame", { Size = UDim2.new(1, 0, 0, topH), BackgroundTransparency = 1, BorderSizePixel = 0, Active = true }, root)
local side = new("Frame", {
    Size = UDim2.new(0, SIDE_W, 1, -(topH + gap)), Position = UDim2.fromOffset(gap, topH),
    BackgroundColor3 = T.rail, BorderSizePixel = 0, Active = true,
}, root)
round(side, 16)
stroke(side, T.line)

local logo = new("ImageLabel", {
    Size = UDim2.fromOffset(44, 44), AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromOffset(36, topH / 2), BackgroundTransparency = 1,
    BorderSizePixel = 0, Image = "rbxassetid://120931571546328", ScaleType = Enum.ScaleType.Fit,
}, top)
round(logo, 12)

new("TextLabel", {
    Size = UDim2.fromOffset(220, 24), Position = UDim2.fromOffset(68, 8),
    BackgroundTransparency = 1, Text = "DASH COMP",
    Font = T.brand, TextSize = 18, TextColor3 = T.accent, TextXAlignment = Enum.TextXAlignment.Left,
}, top)

local title = new("TextLabel", {
    Size = UDim2.fromOffset(220, 16), Position = UDim2.fromOffset(68, 32),
    BackgroundTransparency = 1, Text = "MISC",
    Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = T.dim, TextXAlignment = Enum.TextXAlignment.Left,
}, top)

-- ═══ REMAINING TIME BADGE IN TOP BAR ═══
local timeBadge = new("Frame", {
    Size = UDim2.fromOffset(186, 32), AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -70, 0.5, 0), BackgroundColor3 = T.active, BorderSizePixel = 0,
}, top)
round(timeBadge, 11)
stroke(timeBadge, T.accent, 1.3, 0.3)

local timeDot = new("Frame", {
    Size = UDim2.fromOffset(8, 8), AnchorPoint = Vector2.new(0, 0.5),
    Position = UDim2.new(0, 12, 0.5, 0), BackgroundColor3 = T.accent, BorderSizePixel = 0,
}, timeBadge)
circle(timeDot)

local timeLabel = new("TextLabel", {
    Size = UDim2.new(1, -28, 1, 0), Position = UDim2.fromOffset(26, 0),
    BackgroundTransparency = 1, Text = "CALCULANDO...",
    Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = T.text,
    TextXAlignment = Enum.TextXAlignment.Left,
}, timeBadge)

-- Updates the Top Bar countdown every second in real time
task.spawn(function()
    local genv = (getgenv and getgenv()) or _G
    while gui and gui.Parent do
        local info = genv.NeverHubKeyInfo
        if info then
            if info.remaining == nil then
                timeLabel.Text = "KEY: LIFETIME"
            else
                local left = math.max(0, math.floor(info.remaining - (os.clock() - info.baseClock)))
                local d = math.floor(left / 86400)
                local h = math.floor((left % 86400) / 3600)
                local m = math.floor((left % 3600) / 60)
                local s = left % 60
                if d > 0 then
                    timeLabel.Text = string.format("EXPIRES: %dd %02dh %02dm", d, h, m)
                else
                    timeLabel.Text = string.format("EXPIRES: %02d:%02d:%02d", h, m, s)
                end
            end
        end
        task.wait(0.5)
    end
end)

local minBtn = new("TextButton", {
    Size = UDim2.fromOffset(46, 34), AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -14, 0.5, 0), BackgroundColor3 = Color3.new(1, 1, 1),
    BorderSizePixel = 0, Text = "", AutoButtonColor = false,
}, top)
round(minBtn, 12)
new("UIGradient", { Rotation = 0, Color = ColorSequence.new(T.accent, Color3.fromRGB(37, 99, 235)) }, minBtn)
stroke(minBtn, Color3.fromRGB(170, 215, 255), 1.2, 0.35)
local minScale = new("UIScale", { Scale = 1 }, minBtn)
local dashBar = new("Frame", {
    Size = UDim2.fromOffset(16, 3), AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
}, minBtn)
circle(dashBar)
connect(minBtn.MouseEnter,       function() tween(minScale, 0.12, { Scale = 1.06 }) end)
connect(minBtn.MouseLeave,       function() tween(minScale, 0.12, { Scale = 1    }) end)
connect(minBtn.MouseButton1Down, function() tween(minScale, 0.08, { Scale = 0.93 }) end)
connect(minBtn.MouseButton1Up,   function() tween(minScale, 0.12, { Scale = 1    }) end)

local content = new("Frame", {
    Size = UDim2.new(1, -(gap*3 + SIDE_W), 1, -(topH + gap)),
    Position = UDim2.fromOffset(gap*2 + SIDE_W, topH),
    BackgroundTransparency = 1, BorderSizePixel = 0, Active = true,
}, root)

local tabHolder = new("ScrollingFrame", {
    Size = UDim2.new(1, 0, 1, -66), Position = UDim2.fromOffset(0, 10),
    BackgroundTransparency = 1, BorderSizePixel = 0,
    ScrollBarThickness = 0, CanvasSize = UDim2.new(),
    AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
}, side)
new("UIListLayout", {
    FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 4),
    SortOrder = Enum.SortOrder.LayoutOrder,
    HorizontalAlignment = Enum.HorizontalAlignment.Center,
    VerticalAlignment = Enum.VerticalAlignment.Top,
}, tabHolder)

local tabs, tabList = {}, {}

local function newPage()
    local sf = new("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, 0), Position = UDim2.fromOffset(0, 0),
        BackgroundTransparency = 1, BorderSizePixel = 0,
        ScrollBarThickness = 2, ScrollBarImageColor3 = T.accent,
        CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        ElasticBehavior = Enum.ElasticBehavior.Never, Visible = false,
    }, content)
    local cols = {}
    for i = 1, 2 do
        local c = new("Frame", {
            Size = UDim2.new(0.5, -4, 0, 0),
            Position = UDim2.new(i == 1 and 0 or 0.5, i == 1 and 0 or 4, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
        }, sf)
        new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, c)
        cols[i] = c
    end
    new("UIPadding", { PaddingBottom = UDim.new(0, 10), PaddingRight = UDim.new(0, 4) }, sf)
    return { sf = sf, L = cols[1], R = cols[2] }
end

local function newRawPage()
    local f = new("Frame", {
        Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false,
    }, content)
    return { sf = f }
end

local curTabId = "misc"
local function selectTab(id)
    curTabId = id
    for _, t in ipairs(tabList) do
        local on = (t.id == id)
        t.btn.BackgroundTransparency = on and 0 or 1
        t.btn.BackgroundColor3 = T.active
        t.icon.color(on and T.accent or T.dim)
        t.mark.Visible    = on
        t.page.sf.Visible = on
        if on then title.Text = t.name end
    end
end

local function addTab(id, name, iconFn, raw)
    local btn = new("TextButton", {
        Size = UDim2.fromOffset(36, 36), BackgroundColor3 = T.active,
        BackgroundTransparency = 1, Text = "", AutoButtonColor = false,
        LayoutOrder = #tabList + 1,
    }, tabHolder)
    round(btn, 14)

    local icon = iconFn(btn)

    local mark = new("Frame", {
        Size = UDim2.fromOffset(3, 22), AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 7, 0.5, 0), BackgroundColor3 = T.accent,
        BorderSizePixel = 0, Visible = false,
    }, btn)
    circle(mark)

    local t = {
        id = id, name = name, btn = btn, icon = icon,
        mark = mark, page = raw and newRawPage() or newPage(),
    }
    tabs[id]  = t
    tabList[#tabList + 1] = t
    connect(btn.Activated, function() selectTab(id) end)
    return t
end

local tMisc  = addTab("misc",  "MISC",  iconLogo)
local tSkins = addTab("skins", "SKINS", iconSkin, true)
local tPlayer = addTab("player", "PLAYER", iconMisc)
local tConfig = addTab("config", "CONFIG", iconConfig)

-- Dash Comp keeps the Player/Combat feature set; other legacy tabs are hidden.
tMisc.btn.Visible = false
tSkins.btn.Visible = false
tConfig.btn.Visible = false
selectTab("player")

local opened = false

local bubble = new("TextButton", {
    Size = UDim2.fromOffset(62, 62), AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.28, 0.2), BackgroundTransparency = 1,
    BorderSizePixel = 0, Text = "", AutoButtonColor = false, Visible = true,
}, gui)
local bScale  = new("UIScale", { Scale = 1 }, bubble)
local bShadow = new("Frame", {
    Size = UDim2.new(1, 8, 1, 8), AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.new(0.5, 0, 0.5, 4), BackgroundColor3 = Color3.fromRGB(0, 70, 160),
    BackgroundTransparency = 0.78, BorderSizePixel = 0, ZIndex = 1,
}, bubble)
round(bShadow, 22)
local bOrb = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 2 }, bubble)
round(bOrb, 19)
new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(214, 232, 255)) }, bOrb)
local bRing    = stroke(bOrb, Color3.new(1, 1, 1), 3, 0)
local bRingGrad = new("UIGradient", {
    Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0,    T.accent),
        ColorSequenceKeypoint.new(0.33, Color3.fromRGB(0, 230, 255)),
        ColorSequenceKeypoint.new(0.66, Color3.fromRGB(37, 99, 235)),
        ColorSequenceKeypoint.new(1,    T.accent),
    }),
}, bRing)
local bImg = new("ImageLabel", {
    Size = UDim2.new(1, -16, 1, -16), AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1,
    Image = logo.Image, ScaleType = Enum.ScaleType.Fit, ZIndex = 3,
}, bOrb)
round(bImg, 14)
themeImages[#themeImages + 1] = logo
themeImages[#themeImages + 1] = bImg
local bTag = new("TextLabel", {
    Size = UDim2.fromOffset(46, 15), AnchorPoint = Vector2.new(0.5, 0),
    Position = UDim2.new(0.5, 0, 1, 5), BackgroundColor3 = Color3.new(1, 1, 1),
    BorderSizePixel = 0, Text = "MENU", Font = T.brand, TextSize = 8,
    TextColor3 = T.accent, ZIndex = 3,
}, bubble)
round(bTag, 8)
stroke(bTag, T.accent, 1, 0.5)

pcall(function()
    TweenService:Create(bRingGrad, TweenInfo.new(3.2, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1), { Rotation = 360 }):Play()
    TweenService:Create(bShadow,   TweenInfo.new(1.4, Enum.EasingStyle.Sine,   Enum.EasingDirection.InOut, -1, true),
        { BackgroundTransparency = 0.62, Size = UDim2.new(1, 14, 1, 14) }):Play()
end)

connect(bubble.MouseEnter,       function() tween(bScale, 0.12, { Scale = 1.08 }) end)
connect(bubble.MouseLeave,       function() tween(bScale, 0.12, { Scale = 1    }) end)
connect(bubble.MouseButton1Down, function() tween(bScale, 0.08, { Scale = 0.92 }) end)
connect(bubble.MouseButton1Up,   function() tween(bScale, 0.12, { Scale = 1    }) end)

local popScale = new("UIScale", { Scale = 1 }, root)

local function setOpen(v)
    if v == opened then return end
    opened = v
    bubble.Visible = not v
    if v then
        anchor.Visible = true
        popScale.Scale = 0.88
        tween(popScale, 0.18, { Scale = 1 })
    else
        tween(popScale, 0.12, { Scale = 0.88 })
        task.delay(0.13, function() if not opened then anchor.Visible = false end end)
    end
end

connect(minBtn.Activated, function() setOpen(false) end)

do
    local dragging, moved, startIn, startPos, cur = false, false, nil, nil, nil
    connect(bubble.InputBegan, function(i)
        local t = i.UserInputType
        if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
            dragging, moved, startIn, startPos, cur = true, false, i.Position, bubble.Position, i
        end
    end)
    connect(UserInputService.InputChanged, function(i)
        if not dragging then return end
        local t = i.UserInputType
        if t ~= Enum.UserInputType.MouseMovement and t ~= Enum.UserInputType.Touch then return end
        if t == Enum.UserInputType.Touch and i ~= cur then return end
        local d = i.Position - startIn
        if not moved and d.Magnitude < 6 then return end
        moved = true
        bubble.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
                                    startPos.Y.Scale, startPos.Y.Offset + d.Y)
    end)
    connect(UserInputService.InputEnded, function(i)
        if not dragging then return end
        local t = i.UserInputType
        if t == Enum.UserInputType.MouseButton1 or (t == Enum.UserInputType.Touch and i == cur) then
            dragging = false
            if not moved then setOpen(true) end
        end
    end)
end

do
    local dragging, startIn, startPos = false, nil, nil
    for _, handle in ipairs({ top, side }) do
        connect(handle.InputBegan, function(i)
            local t = i.UserInputType
            if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
                dragging, startIn, startPos = true, i.Position, anchor.Position
                local c; c = i.Changed:Connect(function()
                    if i.UserInputState == Enum.UserInputState.End then dragging = false; c:Disconnect() end
                end)
            end
        end)
    end
    connect(UserInputService.InputChanged, function(i)
        if not dragging then return end
        local t = i.UserInputType
        if t ~= Enum.UserInputType.MouseMovement and t ~= Enum.UserInputType.Touch then return end
        local d = i.Position - startIn
        anchor.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
                                    startPos.Y.Scale, startPos.Y.Offset + d.Y)
    end)
end

connect(UserInputService.InputBegan, function(i, gp)
    if gp then return end
    if i.KeyCode == Enum.KeyCode.RightShift then setOpen(not opened) end
end)

local notifHolder = new("Frame", {
    Size = UDim2.fromOffset(210, 400), AnchorPoint = Vector2.new(1, 1),
    Position = UDim2.new(1, -14, 1, -50), BackgroundTransparency = 1,
}, gui)
new("UIListLayout", {
    Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder,
    VerticalAlignment = Enum.VerticalAlignment.Bottom,
    HorizontalAlignment = Enum.HorizontalAlignment.Right,
}, notifHolder)

local notifN = 0
local function notify(titleText, subText)
    notifN += 1
    local kids = {}
    for _, c in ipairs(notifHolder:GetChildren()) do
        if c:IsA("Frame") then kids[#kids + 1] = c end
    end
    if #kids >= 4 then kids[1]:Destroy() end

    local wrap = new("Frame", { Size = UDim2.fromOffset(200, 54), BackgroundTransparency = 1, LayoutOrder = notifN }, notifHolder)
    local card = new("Frame", {
        Size = UDim2.fromScale(1, 1), Position = UDim2.fromOffset(230, 0),
        BackgroundColor3 = T.panel, BorderSizePixel = 0,
    }, wrap)
    round(card, 16)
    stroke(card, T.accent, 1.5)
    local barL = new("Frame", {
        Size = UDim2.new(0, 4, 1, -20), Position = UDim2.fromOffset(9, 10),
        BackgroundColor3 = T.accent, BorderSizePixel = 0,
    }, card)
    circle(barL)
    new("TextLabel", {
        Size = UDim2.new(1, -34, 0, 18), Position = UDim2.fromOffset(24, 9),
        BackgroundTransparency = 1, Text = titleText, Font = Enum.Font.GothamBold,
        TextSize = 13, TextColor3 = T.text, TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, card)
    new("TextLabel", {
        Size = UDim2.new(1, -34, 0, 14), Position = UDim2.fromOffset(24, 28),
        BackgroundTransparency = 1, Text = subText or "Active",
        Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = T.accent,
        TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
    }, card)
    local timer = new("Frame", {
        Size = UDim2.new(1, -24, 0, 2), Position = UDim2.new(0, 12, 1, -5),
        BackgroundColor3 = T.accent, BorderSizePixel = 0,
    }, card)
    circle(timer)

    tween(card, 0.22, { Position = UDim2.fromOffset(0, 0) })
    pcall(function()
        TweenService:Create(timer, TweenInfo.new(3, Enum.EasingStyle.Linear),
            { Size = UDim2.new(0, 0, 0, 2) }):Play()
    end)
    task.delay(3, function()
        if not card.Parent then return end
        tween(card, 0.22, { Position = UDim2.fromOffset(230, 0) })
        task.wait(0.25); wrap:Destroy()
    end)
end

local function panel(col, name)
    local p = new("Frame", {
        Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = T.panel, BorderSizePixel = 0, LayoutOrder = nextOrder(col),
    }, col)
    round(p, 16)
    stroke(p, T.line)
    new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder,
        HorizontalAlignment = Enum.HorizontalAlignment.Center }, p)
    new("UIPadding", {
        PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14), PaddingBottom = UDim.new(0, 12),
    }, p)
    local head = new("Frame", { Size = UDim2.new(1, 0, 0, 36), BackgroundTransparency = 1, LayoutOrder = 0 }, p)
    new("TextLabel", {
        Position = UDim2.fromOffset(0, 10), Size = UDim2.new(1, 0, 0, 18),
        BackgroundTransparency = 1, Text = name, Font = Enum.Font.GothamMedium,
        TextSize = 13, TextColor3 = T.text, TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, head)
    new("Frame", {
        Size = UDim2.new(1, 0, 0, 1), Position = UDim2.new(0, 0, 1, -4),
        BackgroundColor3 = T.accent, BorderSizePixel = 0,
    }, head)
    return p
end

local function note(p, text)
    return new("TextLabel", {
        Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1, Text = text, Font = Enum.Font.Gotham,
        TextSize = 11, TextColor3 = T.dim, TextXAlignment = Enum.TextXAlignment.Left,
        TextWrapped = true, LayoutOrder = nextOrder(p), RichText = true,
    }, p)
end

local function button(p, text, fn)
    local b = new("TextButton", {
        Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = T.active, BorderSizePixel = 0,
        Text = text, AutoButtonColor = false, Font = Enum.Font.GothamBold, TextSize = 12,
        TextColor3 = T.text, LayoutOrder = nextOrder(p),
    }, p)
    round(b, 12); stroke(b, T.accent, 1.2, 0.2)
    connect(b.Activated, fn)
    return b
end

local unloaded = false
local DISCORD_CODE = "ZrYbmmfRQ"
local DISCORD_LINK = "https://discord.gg/" .. DISCORD_CODE
local DISCORD_IMAGE = nil

local function httpGet(url)
    local req = (typeof(request) == "function" and request)
        or (typeof(http_request) == "function" and http_request)
        or (typeof(syn) == "table" and syn.request)
        or (typeof(http) == "table" and http.request)
        or (typeof(fluxus) == "table" and fluxus.request)
    if req then
        local ok, r = pcall(req, { Url = url, Method = "GET" })
        if ok and type(r) == "table" and type(r.Body) == "string" then return r.Body end
    end
    local ok, body = pcall(function() return game:HttpGet(url) end)
    if ok and type(body) == "string" then return body end
    return nil
end

local function fetchInvite()
    local body = httpGet("https://discord.com/api/v10/invites/" .. DISCORD_CODE .. "?with_counts=true")
    if not body then return nil end
    local ok, data = pcall(function() return HttpService:JSONDecode(body) end)
    if ok and type(data) == "table" then return data end
    return nil
end

local function fmtNum(n)
    local s = tostring(math.floor(tonumber(n) or 0))
    local out = s:reverse():gsub("(%d%d%d)", "%1."):reverse()
    return (out:gsub("^%.", ""))
end

local function copyText(text)
    local clip = (typeof(setclipboard) == "function" and setclipboard)
        or (typeof(toclipboard) == "function" and toclipboard)
        or (typeof(Clipboard) == "table" and Clipboard.set)
    if clip then return pcall(clip, text) end
    return false
end

local pB
do
    local pg = tMisc.page
    pB = panel(pg.L, "Never Hub")
    local ban = new("ImageLabel", {
        Size = UDim2.new(1, 0, 0, 150), BackgroundColor3 = T.active, BorderSizePixel = 0,
        Image = MISC_IMAGE, ScaleType = Enum.ScaleType.Fit, LayoutOrder = nextOrder(pB),
    }, pB)
    round(ban, 14)
    themeImages[#themeImages + 1] = ban
    stroke(ban, T.accent, 1.5, 0.45)
    new("UIGradient", {
        Rotation = 90,
        Color = ColorSequence.new(Color3.fromRGB(240, 247, 255), Color3.fromRGB(214, 232, 255)),
    }, ban)
    note(pB, "Game: <b>EQUIPE Corrida Queda</b>\nShortcut: <b>RightShift</b> opens/closes the menu.")

    local pD = panel(pg.R, "Discord")
    local head = new("Frame", {
        Size = UDim2.new(1, 0, 0, 68), BackgroundTransparency = 1, LayoutOrder = nextOrder(pD),
    }, pD)
    local dcBtn = new("ImageButton", {
        Size = UDim2.fromOffset(64, 64), Position = UDim2.fromOffset(0, 2), BackgroundColor3 = T.active,
        BorderSizePixel = 0, AutoButtonColor = false, Image = DISCORD_IMAGE or "",
        ScaleType = Enum.ScaleType.Crop,
    }, head)
    round(dcBtn, 18); stroke(dcBtn, T.accent, 1.5, 0.35)
    local dcFallback = new("TextLabel", {
        Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "DC",
        Font = Enum.Font.GothamBold, TextSize = 20, TextColor3 = T.accent,
        Visible = DISCORD_IMAGE == nil,
    }, dcBtn)
    local nameLbl = new("TextLabel", {
        Position = UDim2.fromOffset(76, 10), Size = UDim2.new(1, -76, 0, 22), BackgroundTransparency = 1,
        Text = "<b>Comunidade Never Hub</b>", RichText = true, Font = Enum.Font.GothamBold, TextSize = 14,
        TextColor3 = T.text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
    }, head)
    new("TextLabel", {
        Position = UDim2.fromOffset(76, 34), Size = UDim2.new(1, -76, 0, 18), BackgroundTransparency = 1,
        Text = "discord.gg/" .. DISCORD_CODE, Font = Enum.Font.GothamMedium, TextSize = 11,
        TextColor3 = T.accent, TextXAlignment = Enum.TextXAlignment.Left,
    }, head)

    local statRow = new("Frame", {
        Size = UDim2.new(1, 0, 0, 68), BackgroundTransparency = 1, LayoutOrder = nextOrder(pD),
    }, pD)
    local function statBox(xScale, xOff, label, dot)
        local b = new("Frame", {
            Size = UDim2.new(0.5, -4, 1, 0), Position = UDim2.new(xScale, xOff, 0, 0),
            BackgroundColor3 = T.active, BorderSizePixel = 0,
        }, statRow)
        round(b, 12); stroke(b, T.line, 1, 0)
        local d = new("Frame", {
            Size = UDim2.fromOffset(8, 8), Position = UDim2.fromOffset(10, 12),
            BackgroundColor3 = dot, BorderSizePixel = 0,
        }, b)
        circle(d)
        new("TextLabel", {
            Size = UDim2.new(1, -26, 0, 14), Position = UDim2.fromOffset(24, 9), BackgroundTransparency = 1,
            Text = label, Font = Enum.Font.GothamBold, TextSize = 9, TextColor3 = T.dim,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, b)
        return new("TextLabel", {
            Size = UDim2.new(1, -20, 0, 30), Position = UDim2.fromOffset(10, 28), BackgroundTransparency = 1,
            Text = "—", Font = Enum.Font.GothamBold, TextSize = 24, TextColor3 = T.text,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, b)
    end
    local onlineNum = statBox(0, 0, "ONLINE", Color3.fromRGB(34, 197, 94))
    local totalNum  = statBox(0.5, 4, "NO SERVIDOR", T.accent)

    local copyBtn = new("TextButton", {
        Size = UDim2.new(1, 0, 0, 42), BackgroundColor3 = T.accent, BorderSizePixel = 0,
        Text = "COPIAR LINK", AutoButtonColor = false, Font = Enum.Font.GothamBold, TextSize = 13,
        TextColor3 = Color3.new(1, 1, 1), LayoutOrder = nextOrder(pD),
    }, pD)
    round(copyBtn, 14)
    local copyBusy = false
    local function doCopy()
        local ok = copyText(DISCORD_LINK)
        notify("Discord", ok and "Link copied" or ("Executor has no clipboard support: " .. DISCORD_LINK))
        if copyBusy then return end
        copyBusy = true
        copyBtn.Text = ok and "COPIED ✓" or "NO CLIPBOARD"
        task.delay(1.3, function()
            copyBusy = false
            if not unloaded then copyBtn.Text = "COPIAR LINK" end
        end)
    end
    connect(copyBtn.Activated, doCopy)
    connect(dcBtn.Activated, doCopy)

    local statusLbl = note(pD, "Fetching count…")
    statusLbl.TextSize = 10

    local iconLoaded = DISCORD_IMAGE ~= nil
    local function loadServerIcon(g)
        if iconLoaded or type(g) ~= "table" then return end
        if typeof(writefile) ~= "function" or typeof(getcustomasset) ~= "function" then return end
        local id, ic = g.id, g.icon
        if type(id) ~= "string" or type(ic) ~= "string" or not id:match("^%d+$") or not ic:match("^[%w_]+$") then return end
        local body = httpGet("https://cdn.discordapp.com/icons/" .. id .. "/" .. ic .. ".png?size=256")
        if type(body) ~= "string" or #body < 100 then return end
        local ok, asset = pcall(function()
            writefile("neverhub_dc.png", body)
            return getcustomasset("neverhub_dc.png")
        end)
        if ok and type(asset) == "string" and asset ~= "" then
            dcBtn.Image = asset
            dcFallback.Visible = false
            iconLoaded = true
        end
    end

    local function refresh()
        local d = fetchInvite()
        if d then pcall(loadServerIcon, d.guild) end
        if d and d.approximate_member_count then
            onlineNum.Text = fmtNum(d.approximate_presence_count)
            totalNum.Text  = fmtNum(d.approximate_member_count)
            if type(d.guild) == "table" and type(d.guild.name) == "string" then
                local nm = d.guild.name:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
                nameLbl.Text = "<b>" .. nm .. "</b>"
            end
            statusLbl.Text = "Atualizado às " .. os.date("%H:%M") .. " · renova a cada 60 s"
        else
            statusLbl.Text = "Count unavailable (invalid invite or executor has no internet connection)"
        end
    end
    task.spawn(function()
        while not unloaded do
            pcall(refresh)
            for _ = 1, 60 do
                if unloaded then break end
                task.wait(1)
            end
        end
    end)
end

-- ═══════════════════════════ SKINS ══════════════════════════════
local RAR = {
    Common    = Color3.fromRGB(113, 129, 151),
    Rare      = Color3.fromRGB(0, 151, 255),
    Epic      = Color3.fromRGB(150, 90, 255),
    Legendary = Color3.fromRGB(255, 170, 30),
    Cosmic    = Color3.fromRGB(255, 80, 170),
}
local RAR_TXT   = { Common = "COMMON", Rare = "RARE", Epic = "EPIC", Legendary = "LEGENDARY", Cosmic = "COSMIC" }
local RAR_ORDER = { Common = 1, Rare = 2, Epic = 3, Legendary = 4, Cosmic = 5 }
local SLOT_LABEL = { Glove = "PUNCH", Footstep = "FOOTSTEPS" }
local SLOT_NONE  = { Glove = "default", Footstep = "none" }

local Cos, Cust
local original = {}
local gloveSync = false

local function findPath(rootInst, ...)
    local cur = rootInst
    for _, n in ipairs({ ... }) do
        cur = cur and cur:WaitForChild(n, 6)
        if not cur then return nil end
    end
    return cur
end

local function loadGameData()
    local m = findPath(ReplicatedStorage, "Shared", "Util", "Cosmetics")
    if m then
        local ok, r = pcall(require, m)
        if ok and type(r) == "table" then Cos = r end
    end
    local c = findPath(ReplicatedStorage, "Shared", "Config", "Customize")
    if c then
        local ok, r = pcall(require, c)
        if ok and type(r) == "table" then Cust = r end
    end
    return Cos ~= nil and type(Cos.Items) == "table" and type(Cos.EquippedAttributePrefix) == "string"
end

local function equippedAttr(slot) return Cos.EquippedAttributePrefix .. slot end
local function equippedId(slot)
    if not Cos then return "" end
    return LocalPlayer:GetAttribute(equippedAttr(slot)) or ""
end

local function ownedSet()
    local s = {}
    if Cos and Cos.OwnedAttribute then
        for id in string.gmatch(LocalPlayer:GetAttribute(Cos.OwnedAttribute) or "", "[^,]+") do s[id] = true end
    end
    return s
end

local function listSlot(slot)
    local own = ownedSet()
    local out = {}
    for id, it in pairs(Cos.Items) do
        if type(it) == "table" and it.Slot == slot and type(it.Style) == "table"
            and (it.Source ~= "Legacy" or own[id])
            and (slot ~= "Glove" or it.Style.Skin) then
            local name = (Cust and Cust.ShortNames and Cust.ShortNames[id]) or it.Name or it.Style.Skin or tostring(id)
            out[#out + 1] = {
                id = id, name = tostring(name), rarity = it.Rarity or "Common",
                item = it, owned = own[id] == true,
            }
        end
    end
    table.sort(out, function(a, b)
        if a.owned ~= b.owned then return a.owned end
        local ra, rb = RAR_ORDER[a.rarity] or 0, RAR_ORDER[b.rarity] or 0
        if ra ~= rb then return ra < rb end
        return a.name < b.name
    end)
    return out
end

local function iconsFolder()
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    local m = pg and pg:FindFirstChild("Menu")
    local s = m and m:FindFirstChild("Shop")
    local t = s and s:FindFirstChild("Templates")
    return t and t:FindFirstChild("Icons")
end

local function asImage(v)
    if type(v) == "number" then return "rbxassetid://" .. v end
    if type(v) == "string" and string.find(v, "rbxassetid://", 1, true) then return v end
    return nil
end

local function artOf(entry)
    local a = Cust and Cust.CardArt and asImage(Cust.CardArt[entry.id])
    if a then return { Image = a } end
    a = asImage(entry.item.Icon)
    if a then return { Image = a } end
    if type(entry.item.Icon) == "string" then
        local f = iconsFolder()
        local ic = f and f:FindFirstChild(entry.item.Icon)
        if ic and ic:IsA("ImageLabel") then
            return { Image = ic.Image, Offset = ic.ImageRectOffset, Size = ic.ImageRectSize }
        end
    end
    return nil
end

local gloveSkinsFolder
local function gloveSource(id)
    local it = id ~= "" and Cos and Cos.Items[id]
    local skin = it and it.Style and it.Style.Skin
    if skin then
        gloveSkinsFolder = gloveSkinsFolder or findPath(ReplicatedStorage, "Shared", "VfxAssets", "GloveSkins")
        return gloveSkinsFolder and gloveSkinsFolder:FindFirstChild(skin)
    end
    local sc = StarterPlayer:FindFirstChild("StarterCharacter")
    return sc and sc:FindFirstChild("Glove")
end

local function myGloves()
    local list, roots = {}, {}
    if LocalPlayer.Character then roots[#roots + 1] = LocalPlayer.Character end
    local m = Workspace:FindFirstChild(LocalPlayer.Name)
    if m and m ~= LocalPlayer.Character then roots[#roots + 1] = m end
    for _, r in ipairs(roots) do
        for _, d in ipairs(r:GetDescendants()) do
            if d.Name == "Glove" and d:IsA("MeshPart") then list[#list + 1] = d end
        end
    end
    return list
end

local GLOVE_PROPS = { "MeshId", "TextureID", "Color", "Material", "Reflectance" }
local function paintGlove(g, src)
    if not (g and src and src:IsA("MeshPart")) then return end
    local sa = src:FindFirstChildOfClass("SurfaceAppearance")
    local ga = g:FindFirstChildOfClass("SurfaceAppearance")
    if g.MeshId == src.MeshId and g.TextureID == src.TextureID and g.Color == src.Color
        and (sa == nil) == (ga == nil) then
        return
    end
    for _, p in ipairs(GLOVE_PROPS) do
        local ok = pcall(function() g[p] = src[p] end)
        if not ok and typeof(sethiddenproperty) == "function" then
            pcall(sethiddenproperty, g, p, src[p])
        end
    end
    if ga then ga:Destroy() end
    if sa then pcall(function() sa:Clone().Parent = g end) end
end

local function paintMyGloves(id)
    local src = gloveSource(id)
    if not src then return end
    for _, g in ipairs(myGloves()) do paintGlove(g, src) end
end

task.spawn(function()
    while not unloaded do
        task.wait(0.5)
        if gloveSync and Cos then paintMyGloves(equippedId("Glove")) end
    end
end)

local function remoteOf(name)
    return findPath(ReplicatedStorage, "Shared", "Remotes", name)
end

local function applyEquip(slot, id)
    local own = ownedSet()
    local real = id ~= "" and own[id] == true
    if real then
        pcall(function()
            if slot == "Glove" then
                remoteOf("LockerEquip"):FireServer(id)
            else
                remoteOf("ProfileEquip"):FireServer(slot, id)
            end
        end)
    end
    LocalPlayer:SetAttribute(equippedAttr(slot), id ~= "" and id or nil)
    if slot == "Glove" then
        gloveSync = true
        paintMyGloves(id)
    end
    return real
end

local skinPage = tSkins.page.sf
local SK = { slot = "Glove", sel = {}, cards = {}, byId = {}, list = {}, ready = false }
local setSlot, refreshStates, updatePreview

local pills = {}
local function stylePills()
    for slot, p in pairs(pills) do
        local on = (slot == SK.slot)
        p.btn.BackgroundColor3 = on and T.accent or T.panel
        p.btn.TextColor3 = on and Color3.new(1, 1, 1) or T.dim
        p.stroke.Color = on and T.accent or T.line
    end
end
for i, slot in ipairs({ "Glove", "Footstep" }) do
    local b = new("TextButton", {
        Size = UDim2.fromOffset(112, 30), Position = UDim2.fromOffset((i - 1) * 120, 0),
        BackgroundColor3 = T.panel, BorderSizePixel = 0, Text = SLOT_LABEL[slot],
        Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = T.dim, AutoButtonColor = false,
    }, skinPage)
    round(b, 12)
    pills[slot] = { btn = b, stroke = stroke(b, T.line, 1.2, 0) }
    connect(b.Activated, function() if SK.ready then setSlot(slot) end end)
end
local counter = new("TextLabel", {
    Size = UDim2.new(0.5, 0, 0, 30), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0),
    BackgroundTransparency = 1, Text = "", Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = T.dim,
    TextXAlignment = Enum.TextXAlignment.Right,
}, skinPage)

local pv = new("Frame", {
    Size = UDim2.new(0, 214, 1, -40), Position = UDim2.fromOffset(0, 40),
    BackgroundColor3 = T.panel, BorderSizePixel = 0,
}, skinPage)
round(pv, 16); stroke(pv, T.line)

local artBox = new("Frame", {
    Size = UDim2.fromOffset(170, 170), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 12),
    BackgroundColor3 = T.accent, BackgroundTransparency = 0.88, BorderSizePixel = 0,
}, pv)
round(artBox, 16)
local artStroke = stroke(artBox, T.accent, 2, 0.1)
new("UIGradient", {
    Rotation = 90,
    Transparency = NumberSequence.new(0, 0.55),
}, artBox)
local pvImage = new("ImageLabel", {
    Size = UDim2.new(1, -20, 1, -20), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
    BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Visible = false,
}, artBox)
local pvLetter = new("TextLabel", {
    Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", Font = Enum.Font.GothamBold,
    TextSize = 64, TextColor3 = T.accent, Visible = false,
}, artBox)
local pvVP = new("ViewportFrame", {
    Size = UDim2.new(1, -12, 1, -12), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
    BackgroundTransparency = 1, Visible = false, Ambient = Color3.fromRGB(190, 190, 205),
    LightColor = Color3.new(1, 1, 1), LightDirection = Vector3.new(-1, -1, -1),
}, artBox)
local vcam = new("Camera", { FieldOfView = 35 }, pvVP)
pvVP.CurrentCamera = vcam

local pvName = new("TextLabel", {
    Size = UDim2.new(1, -16, 0, 22), Position = UDim2.fromOffset(8, 190), BackgroundTransparency = 1,
    Text = "", Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = T.text, TextTruncate = Enum.TextTruncate.AtEnd,
}, pv)
local pvRarity = new("TextLabel", {
    Size = UDim2.new(1, -16, 0, 18), Position = UDim2.fromOffset(8, 213), BackgroundTransparency = 1,
    Text = "", Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = T.dim,
}, pv)
local pvStatus = new("TextLabel", {
    Size = UDim2.new(1, -16, 0, 16), Position = UDim2.fromOffset(8, 234), BackgroundTransparency = 1,
    Text = "", Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = T.dim,
}, pv)

local equipBtn = new("TextButton", {
    Size = UDim2.new(1, -24, 0, 36), Position = UDim2.fromOffset(12, 262), BackgroundColor3 = T.accent,
    BorderSizePixel = 0, Text = "EQUIP", Font = Enum.Font.GothamBold, TextSize = 13,
    TextColor3 = Color3.new(1, 1, 1), AutoButtonColor = false,
}, pv)
round(equipBtn, 12)
local removeBtn = new("TextButton", {
    Size = UDim2.new(1, -24, 0, 32), Position = UDim2.fromOffset(12, 306), BackgroundColor3 = T.active,
    BorderSizePixel = 0, Text = "REMOVER", Font = Enum.Font.GothamBold, TextSize = 11,
    TextColor3 = T.text, AutoButtonColor = false,
}, pv)
round(removeBtn, 12); stroke(removeBtn, T.accent, 1.2, 0.3)

local gridPanel = new("Frame", {
    Size = UDim2.new(1, -224, 1, -40), Position = UDim2.fromOffset(224, 40),
    BackgroundColor3 = T.panel, BorderSizePixel = 0,
}, skinPage)
round(gridPanel, 16); stroke(gridPanel, T.line)
local grid = new("ScrollingFrame", {
    Size = UDim2.new(1, -12, 1, -12), Position = UDim2.fromOffset(6, 6), BackgroundTransparency = 1,
    BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = T.accent,
    CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
    ScrollingDirection = Enum.ScrollingDirection.Y, ElasticBehavior = Enum.ElasticBehavior.Never,
}, gridPanel)
new("UIGridLayout", {
    CellSize = UDim2.fromOffset(122, 140), CellPadding = UDim2.fromOffset(8, 8),
    SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Left,
}, grid)
new("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 2) }, grid)
local status = new("TextLabel", {
    Size = UDim2.new(1, -30, 1, 0), Position = UDim2.fromOffset(15, 0), BackgroundTransparency = 1,
    Text = "Loading game items…", Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = T.dim,
    TextWrapped = true,
}, gridPanel)

local function setArt(img, letter, art, name, col)
    if art then
        img.Visible = true; letter.Visible = false
        img.Image = art.Image
        img.ImageRectOffset = art.Offset or Vector2.zero
        img.ImageRectSize = art.Size or Vector2.zero
    else
        img.Visible = false; letter.Visible = true
        letter.Text = string.upper(string.sub(name, 1, 1))
        letter.TextColor3 = col
    end
end

local vpAngle = 0
local function clearVP()
    for _, c in ipairs(pvVP:GetChildren()) do
        if c ~= vcam then c:Destroy() end
    end
end
local function showModel(src)
    clearVP()
    if not (src and src:IsA("BasePart")) then return false end
    local ok = pcall(function()
        local c = src:Clone()
        for _, t in ipairs(c:GetTags()) do c:RemoveTag(t) end
        for _, d in ipairs(c:GetDescendants()) do
            if d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Beam") or d:IsA("Script")
                or d:IsA("LocalScript") or d:IsA("Sound") or d:IsA("Light") then
                d:Destroy()
            end
        end
        local m = math.max(c.Size.X, c.Size.Y, c.Size.Z)
        c.Size = c.Size * (2 / math.max(m, 0.001))
        c.Anchored = true
        c.CFrame = CFrame.new(0, 0, 0)
        c.Parent = pvVP
    end)
    return ok and #pvVP:GetChildren() > 1
end

connect(RunService.RenderStepped, function(dt)
    if not (opened and skinPage.Visible and pvVP.Visible) then return end
    vpAngle += dt * 1.1
    vcam.CFrame = CFrame.lookAt(Vector3.new(math.cos(vpAngle) * 4.4, 1.3, math.sin(vpAngle) * 4.4), Vector3.zero)
end)

local function selected()
    return SK.byId[SK.sel[SK.slot]]
end

function updatePreview()
    local e = selected()
    if not e then
        pvName.Text = "—"; pvRarity.Text = ""; pvStatus.Text = ""
        pvImage.Visible = false; pvLetter.Visible = false; pvVP.Visible = false
        equipBtn.Text = "EQUIP"
        return
    end
    local col = RAR[e.rarity] or RAR.Common
    artBox.BackgroundColor3 = col
    artStroke.Color = col
    pvName.Text = string.upper(e.name)
    pvRarity.Text = RAR_TXT[e.rarity] or string.upper(e.rarity)
    pvRarity.TextColor3 = col
    local isEq = equippedId(SK.slot) == e.id
    pvStatus.Text = isEq and "Currently equipped" or (e.owned and "You own this item" or "Local visual · only you can see it")
    pvStatus.TextColor3 = isEq and T.accent or T.dim
    equipBtn.Text = isEq and "EQUIPPED" or "EQUIP"
    equipBtn.BackgroundColor3 = isEq and T.off or T.accent
    equipBtn.TextColor3 = isEq and T.dim or Color3.new(1, 1, 1)
    removeBtn.Text = "REMOVER (" .. string.upper(SLOT_NONE[SK.slot]) .. ")"

    local modelOk = false
    if SK.slot == "Glove" then modelOk = showModel(gloveSource(e.id)) end
    pvVP.Visible = modelOk
    if modelOk then
        pvImage.Visible = false; pvLetter.Visible = false
    else
        setArt(pvImage, pvLetter, artOf(e), e.name, col)
    end
end

function refreshStates()
    local eq = equippedId(SK.slot)
    local sel = SK.sel[SK.slot]
    for id, c in pairs(SK.cards) do
        local isEq, isSel = (id == eq), (id == sel)
        c.stroke.Color = (isSel or isEq) and T.accent or T.line
        c.stroke.Thickness = isSel and 2.4 or (isEq and 1.6 or 1.2)
        c.root.BackgroundColor3 = isSel and T.active or T.panel
        c.foot.Text = isEq and "EQUIPPED" or (RAR_TXT[c.entry.rarity] or "")
        c.foot.TextColor3 = isEq and T.accent or (RAR[c.entry.rarity] or T.dim)
    end
end

local function selectItem(id)
    SK.sel[SK.slot] = id
    refreshStates()
    updatePreview()
end

local function makeCard(entry, idx)
    local col = RAR[entry.rarity] or RAR.Common
    local root_ = new("TextButton", {
        BackgroundColor3 = T.panel, BorderSizePixel = 0, Text = "", AutoButtonColor = false, LayoutOrder = idx,
    }, grid)
    round(root_, 14)
    local st = stroke(root_, T.line, 1.2, 0)
    local art = new("Frame", {
        Size = UDim2.new(1, -12, 0, 86), Position = UDim2.fromOffset(6, 6),
        BackgroundColor3 = col, BackgroundTransparency = 0.86, BorderSizePixel = 0,
    }, root_)
    round(art, 10)
    local img = new("ImageLabel", {
        Size = UDim2.new(1, -14, 1, -14), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Visible = false,
    }, art)
    local letter = new("TextLabel", {
        Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", Font = Enum.Font.GothamBold,
        TextSize = 34, TextColor3 = col, Visible = false,
    }, art)
    setArt(img, letter, artOf(entry), entry.name, col)
    if entry.owned then
        local badge = new("TextLabel", {
            Size = UDim2.fromOffset(30, 14), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -4, 0, 4),
            BackgroundColor3 = Color3.fromRGB(34, 197, 94), BorderSizePixel = 0, Text = "SEU",
            Font = Enum.Font.GothamBold, TextSize = 8, TextColor3 = Color3.new(1, 1, 1),
        }, art)
        round(badge, 7)
    end
    new("TextLabel", {
        Size = UDim2.new(1, -10, 0, 16), Position = UDim2.fromOffset(5, 96), BackgroundTransparency = 1,
        Text = entry.name, Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = T.text,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, root_)
    local foot = new("TextLabel", {
        Size = UDim2.new(1, -10, 0, 14), Position = UDim2.fromOffset(5, 116), BackgroundTransparency = 1,
        Text = RAR_TXT[entry.rarity] or "", Font = Enum.Font.GothamBold, TextSize = 9, TextColor3 = col,
    }, root_)
    connect(root_.Activated, function() selectItem(entry.id) end)
    SK.cards[entry.id] = { root = root_, stroke = st, foot = foot, entry = entry }
end

local function populate()
    for _, c in pairs(SK.cards) do c.root:Destroy() end
    SK.cards, SK.byId = {}, {}
    local list = listSlot(SK.slot)
    SK.list[SK.slot] = list
    local ownedN = 0
    for i, e in ipairs(list) do
        SK.byId[e.id] = e
        if e.owned then ownedN += 1 end
        makeCard(e, i)
    end
    counter.Text = #list .. " items · " .. ownedN .. " yours"
    status.Visible = #list == 0
    if #list == 0 then status.Text = "No items found in this category." end
    grid.CanvasPosition = Vector2.zero
    local keep = SK.sel[SK.slot]
    if not (keep and SK.byId[keep]) then
        local eq = equippedId(SK.slot)
        SK.sel[SK.slot] = SK.byId[eq] and eq or (list[1] and list[1].id) or nil
    end
    refreshStates()
    updatePreview()
end

function setSlot(slot)
    SK.slot = slot
    stylePills()
    populate()
end

local function doEquip(id)
    local e = SK.byId[id]
    if not e then return end
    local real = applyEquip(SK.slot, id)
    notify(e.name, real and "Actually equipped" or "Local visual · only you can see it")
    refreshStates(); updatePreview()
end

connect(equipBtn.Activated, function()
    if not SK.ready then return end
    local e = selected()
    if e and equippedId(SK.slot) ~= e.id then doEquip(e.id) end
end)
connect(removeBtn.Activated, function()
    if not SK.ready then return end
    applyEquip(SK.slot, "")
    notify(SLOT_LABEL[SK.slot], "Voltou ao " .. SLOT_NONE[SK.slot])
    refreshStates(); updatePreview()
end)
stylePills()

task.spawn(function()
    if not loadGameData() then
        status.Text = "Could not read this game’s items.\nJoin the EQUIPE Corrida Queda (lobby) and run it again."
        notify("Skins", "Game items not found")
        return
    end
    for _, slot in ipairs({ "Glove", "Footstep" }) do
        original[slot] = LocalPlayer:GetAttribute(equippedAttr(slot))
    end
    SK.ready = true
    status.Visible = false
    setSlot("Glove")

    pcall(function()
        local lc = findPath(ReplicatedStorage, "Shared", "Config", "Locker")
        local cfg = lc and require(lc)
        local img = cfg and asImage(cfg.DefaultArt)
        if not img then
            local first = SK.list.Glove and SK.list.Glove[1]
            local a = first and artOf(first)
            img = a and not a.Offset and a.Image or nil
        end
        if img then tSkins.icon.setImage(img) end
    end)

    connect(LocalPlayer.AttributeChanged, function(name)
        if unloaded or not SK.ready then return end
        if name == equippedAttr("Glove") or name == equippedAttr("Footstep") then
            refreshStates(); updatePreview()
        elseif name == Cos.OwnedAttribute then
            populate()
        end
    end)
end)

-- ── PLAYER (Buff + Auto Punch + Manual Punch) ──
local PlayerFeat = {}
if type(getgenv) == "function" and getgenv().BombadoUnload then pcall(getgenv().BombadoUnload) end
;(function()
    local CollectionService = game:GetService("CollectionService")

    local CFG = {
        AUTO_MARGIN      = 0.92,
        MANUAL_AIM_RANGE = 10,
        SCAN_INTERVAL    = 0.05,
        TURN_HOLD        = 0.25,
        RAGDOLL_TAG      = "Ragdolled",
        BOMB_MARGIN      = 1.0,
        DIVE_DELAY       = 0.003,
        MIN_AIR_TIME     = 0.13,
        DIVE_WINDOW      = 0.25,
    }
    local State = { auto = false, manual = false, visualTurn = true, bombado = false, dashIndicator = true }

    local function flatDir(fromPos, toPos)
        local d = Vector3.new(toPos.X - fromPos.X, 0, toPos.Z - fromPos.Z)
        if d.Magnitude < 0.001 then return nil end
        return d.Unit
    end

    local function wouldHit(g, myPos, targetPos, dir, radiusFactor)
        local pivot = myPos + Vector3.new(0, g.pivotUp, 0) + dir * g.reach
        return (targetPos - pivot).Magnitude <= g.radius * (radiusFactor or 1)
    end

    PlayerFeat._flatDir, PlayerFeat._wouldHit = flatDir, wouldHit

    local gameCfg
    local function loadGameCfg()
        if gameCfg then return gameCfg end
        local ok, res = pcall(function()
            local shared = ReplicatedStorage:FindFirstChild("Shared")
            local folder = shared and shared:FindFirstChild("Config")
            local combatM = folder and folder:FindFirstChild("Combat")
            local moveM = folder and folder:FindFirstChild("Movement")
            if not (combatM and moveM) then return nil end
            local C, M = require(combatM), require(moveM)
            local s = M.Scale
            return {
                reach   = C.PunchReach * s,
                radius  = (C.PunchRadius + M.SphereRadius) * s,
                pivotUp = C.PunchPivotHeight * s,
            }
        end)
        if ok and type(res) == "table"
            and type(res.reach) == "number" and type(res.radius) == "number" and type(res.pivotUp) == "number"
            and res.radius > 0 then
            gameCfg = res
        end
        return gameCfg
    end

    local function ballPos(model)
        local b = model:FindFirstChild("PhysicsBall")
        if b and b:IsA("BasePart") then return b.Position end
        local r = model:FindFirstChild("HumanoidRootPart")
        return r and r.Position or nil
    end

    local function aliveTargets()
        local list = {}
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer then
                local ch = plr.Character
                local hum = ch and ch:FindFirstChildOfClass("Humanoid")
                if hum and hum.Health > 0 and ch:FindFirstChild("HumanoidRootPart") then
                    list[#list + 1] = ch
                end
            end
        end
        return list
    end

    local function pickTarget(myPos, accept)
        local best, bestDist
        for _, ch in ipairs(aliveTargets()) do
            local tp = ballPos(ch)
            local dir = tp and flatDir(myPos, tp)
            if dir then
                local dist = (tp - myPos).Magnitude
                if (not bestDist or dist < bestDist) and accept(ch, tp, dir, dist) then
                    best, bestDist = { model = ch, dir = dir, dist = dist }, dist
                end
            end
        end
        return best
    end

    local PunchMod, origTry, inst
    local forcing = false
    local lastInstScan = 0

    local function getModule()
        if PunchMod then return PunchMod end
        local ok, m = pcall(function()
            local ps = LocalPlayer:FindFirstChild("PlayerScripts")
            local c = ps and ps:FindFirstChild("Client")
            local cb = c and c:FindFirstChild("Combat")
            local pa = cb and cb:FindFirstChild("PunchAbility")
            return pa and require(pa)
        end)
        if ok and type(m) == "table" and type(rawget(m, "TryPunch")) == "function" then PunchMod = m end
        return PunchMod
    end

    local function validInst(i)
        if type(i) ~= "table" then return false end
        local ch, root = rawget(i, "character"), rawget(i, "root")
        return ch ~= nil and ch == LocalPlayer.Character and typeof(root) == "Instance" and root.Parent ~= nil
    end

    local function findInst()
        if validInst(inst) then return inst end
        inst = nil
        if type(getgc) ~= "function" or not PunchMod then return nil end
        local now = os.clock()
        if now - lastInstScan < 1.5 then return nil end
        lastInstScan = now
        local ok, all = pcall(getgc, true)
        if not ok or type(all) ~= "table" then return nil end
        for _, t in ipairs(all) do
            if type(t) == "table" and rawget(t, "requestRemote") ~= nil and rawget(t, "getSim") ~= nil
                and getmetatable(t) == PunchMod and validInst(t) then
                inst = t
                return t
            end
        end
        return nil
    end

    local function canPunch(self)
        local ok, res = pcall(function()
            local sim = self.getSim()
            return sim ~= nil and not sim.isStunned and sim:CanUseEmote("Punch")
        end)
        return ok and res == true
    end

    local turnToken = 0
    local function holdTurn(root, dir)
        turnToken = turnToken + 1
        local mine, t0 = turnToken, os.clock()
        local c
        c = RunService.RenderStepped:Connect(function()
            if mine ~= turnToken or unloaded or os.clock() - t0 > CFG.TURN_HOLD or not root.Parent then
                c:Disconnect()
                return
            end
            root.CFrame = CFrame.lookAt(root.Position, root.Position + dir)
        end)
    end

    local function punchToward(self, dir)
        local realRoot = rawget(self, "root")
        local pos = realRoot.Position
        local fake = { CFrame = CFrame.lookAt(pos, pos + dir) }
        forcing = true
        rawset(self, "root", fake)
        local ok = pcall(origTry, self)
        rawset(self, "root", realRoot)
        forcing = false
        if ok and State.visualTurn then holdTurn(realRoot, dir) end
        return ok
    end

    local function installHook()
        if origTry then return true end
        local m = getModule()
        if not m then return false end
        local f = rawget(m, "TryPunch")
        local ok = pcall(function()
            origTry = f
            m.TryPunch = function(self, ...)
                if not forcing and validInst(self) then inst = self end
                if forcing or not State.manual or not validInst(self) or not canPunch(self) then
                    return origTry(self, ...)
                end
                local myPos = ballPos(LocalPlayer.Character)
                local t = myPos and pickTarget(myPos, function(_, _, _, dist) return dist <= CFG.MANUAL_AIM_RANGE end)
                if t then
                    punchToward(self, t.dir)
                    return
                end
                return origTry(self, ...)
            end
        end)
        if not ok then origTry = nil end
        return origTry ~= nil
    end

    local function autoStep()
        local self = findInst()
        if not self or not canPunch(self) then return end
        local g = loadGameCfg()
        local myPos = LocalPlayer.Character and ballPos(LocalPlayer.Character)
        if not g or not myPos then return end
        local t = pickTarget(myPos, function(ch, tp, dir)
            if CollectionService:HasTag(ch, CFG.RAGDOLL_TAG) then return false end
            return wouldHit(g, myPos, tp, dir, CFG.AUTO_MARGIN)
        end)
        if t then punchToward(self, t.dir) end
    end

    local MoveMod, origRead, hookedRead, Controller
    local dive, airSince, fallback = nil, nil, nil
    local indicatorDir, indicatorUntil = nil, 0
    local lastRead = 0

    local function clientModule(folder, name)
        local ok, m = pcall(function()
            return require(LocalPlayer.PlayerScripts.Client[folder][name])
        end)
        return ok and type(m) == "table" and m or nil
    end

    local function getSim()
        return Controller and Controller.GetActiveSim() or nil
    end

    local function airborne(sim)
        return sim.isJumping and not sim.isGrounded
    end

    local function injectDive(input)
        local d = dive
        if not d or os.clock() < d.at then return end
        dive = nil
        local sim = getSim()
        if os.clock() > d.expires or not sim or not airborne(sim) or sim.isStunned then return end
        input.jumpPressed = true
        table.insert(input.jumpEvents, false)
        table.insert(input.jumpEvents, true)
        if not input.isJumpHeld then table.insert(input.jumpEvents, false) end
        input.move = Vector2.new(d.dir.X, d.dir.Z)
        indicatorDir = d.dir
        indicatorUntil = os.clock() + 0.35
    end

    local function installDive()
        Controller = Controller or clientModule("Controllers", "MovementController")
        if origRead then return Controller ~= nil end
        MoveMod = clientModule("Movement", "MoveInput")
        local f = MoveMod and rawget(MoveMod, "Read")
        if not (Controller and f) then return false end
        hookedRead = function(self, ...)
            local input = f(self, ...)
            lastRead = os.clock()
            pcall(injectDive, input)
            return input
        end
        if not pcall(function() MoveMod.Read = hookedRead end) then return false end
        origRead = f
        return true
    end

    local function punchSelf()
        local real = findInst()
        if real then return real end
        if fallback and validInst(fallback) then return fallback end
        local ch = LocalPlayer.Character
        local root = ch and ch:FindFirstChild("HumanoidRootPart")
        local shared = ReplicatedStorage:FindFirstChild("Shared")
        local remotes = shared and shared:FindFirstChild("Remotes")
        local remote = remotes and remotes:FindFirstChild("PunchRequest")
        if not (root and remote and Controller) then return nil end
        local track
        pcall(function()
            local anim = Instance.new("Animation")
            anim.AnimationId = require(shared.Config.Combat).PunchAnimationId
            track = ch:FindFirstChildOfClass("Humanoid"):FindFirstChildOfClass("Animator"):LoadAnimation(anim)
            track.Priority = Enum.AnimationPriority.Action
        end)
        fallback = { character = ch, root = root, getSim = Controller.GetActiveSim,
            requestRemote = remote, track = track, isUnderDive = false }
        return fallback
    end

    local function bombStep()
        local sim = getSim()
        if not sim or not airborne(sim) then airSince = nil; return false end
        local now = os.clock()
        airSince = airSince or now
        local self = punchSelf()
        if dive or sim.isStunned or sim.isSliding or not self or not canPunch(self) then return true end
        local g = loadGameCfg()
        local myPos = ballPos(LocalPlayer.Character)
        if not g or not myPos then return true end
        local look = rawget(self, "root").CFrame.LookVector
        local facing = flatDir(Vector3.new(0, 0, 0), look)
        local punchDir
        local t = pickTarget(myPos, function(ch, tp, dir)
            if CollectionService:HasTag(ch, CFG.RAGDOLL_TAG) then return false end
            local d = dir
            if sim.isEngine then d = facing end
            if d and wouldHit(g, myPos, tp, d, CFG.BOMB_MARGIN) then punchDir = d; return true end
            return false
        end)
        if t and punchToward(self, sim.isEngine and punchDir or t.dir) then
            local at = math.max(os.clock() + CFG.DIVE_DELAY, airSince + CFG.MIN_AIR_TIME)
            dive = { at = at, expires = at + CFG.DIVE_WINDOW, dir = t.dir }
            indicatorDir = t.dir
            indicatorUntil = at + CFG.DIVE_WINDOW
        end
        return true
    end

    local function toggle(p, text, initial, fn)
        local b = new("TextButton", {
            Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = T.active, BorderSizePixel = 0,
            Text = "", AutoButtonColor = false, LayoutOrder = nextOrder(p),
        }, p)
        round(b, 12); stroke(b, T.accent, 1.2, 0.2)
        new("TextLabel", {
            Size = UDim2.new(1, -64, 1, 0), Position = UDim2.fromOffset(12, 0), BackgroundTransparency = 1,
            Text = text, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = T.text,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, b)
        local track = new("Frame", {
            Size = UDim2.fromOffset(34, 18), AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -10, 0.5, 0), BackgroundColor3 = T.off, BorderSizePixel = 0,
        }, b)
        circle(track)
        local knob = new("Frame", {
            Size = UDim2.fromOffset(14, 14), AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 2, 0.5, 0), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
        }, track)
        circle(knob)
        local on = initial
        local function paint()
            tween(track, 0.12, { BackgroundColor3 = on and T.accent or T.off })
            tween(knob, 0.12, { Position = on and UDim2.new(1, -16, 0.5, 0) or UDim2.new(0, 2, 0.5, 0) })
        end
        paint()
        connect(b.Activated, function()
            on = not on
            paint()
            fn(on)
        end)
    end

    local pg = tPlayer.page
    local pBomb = panel(pg.L, "Bombado")
    note(pBomb, "Jump at the player: when you make contact, use <b>punch + dash</b> toward them. During the match, face them.")
    toggle(pBomb, "Bombado", State.bombado, function(v) State.bombado = v; dive, airSince = nil, nil end)
    local bombLbl = note(pBomb, "Dash: iniciando…")
    local lastBomb
    local function setBomb(s)
        if s ~= lastBomb then lastBomb = s; bombLbl.Text = "Dash: " .. s end
    end

    local pAuto = panel(pg.L, "Auto Punch")
    note(pAuto, "Automatically punches <b>toward the player</b> when they enter punch range.")
    toggle(pAuto, "Auto punch", State.auto, function(v) State.auto = v end)
    local statusLbl = note(pAuto, "Status: iniciando…")

    local pMan = panel(pg.R, "Manual Punch")
    note(pMan, "The punch button aims at the <b>nearest player</b>, not the camera.")
    toggle(pMan, "Aimed manual punch", State.manual, function(v) State.manual = v end)
    toggle(pMan, "Turn character (visual only)", State.visualTurn, function(v) State.visualTurn = v end)

    local indicatorGui, indicatorLabel
    do
        local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        if playerGui then
            indicatorGui = Instance.new("BillboardGui")
            indicatorGui.Name = "DashCompDirectionIndicator"
            indicatorGui.Size = UDim2.fromOffset(54, 54)
            indicatorGui.StudsOffset = Vector3.new(0, 4, 0)
            indicatorGui.AlwaysOnTop = true
            indicatorGui.Enabled = false
            indicatorGui.Parent = playerGui

            indicatorLabel = Instance.new("TextLabel")
            indicatorLabel.BackgroundTransparency = 1
            indicatorLabel.Size = UDim2.fromScale(1, 1)
            indicatorLabel.Font = Enum.Font.GothamBlack
            indicatorLabel.Text = "▲"
            indicatorLabel.TextColor3 = T.accent
            indicatorLabel.TextStrokeTransparency = 0.2
            indicatorLabel.TextScaled = true
            indicatorLabel.Parent = indicatorGui
        end
    end
    toggle(pMan, "Dash direction indicator", State.dashIndicator, function(v)
        State.dashIndicator = v
        if not v and indicatorGui then indicatorGui.Enabled = false end
    end)

    connect(RunService.RenderStepped, function()
        if not indicatorGui or not indicatorLabel then return end
        local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        local visible = State.dashIndicator and indicatorDir ~= nil
            and os.clock() <= indicatorUntil and root ~= nil
        indicatorGui.Enabled = visible
        if not visible then
            if os.clock() > indicatorUntil then indicatorDir = nil end
            return
        end

        indicatorGui.Adornee = root
        local camera = workspace.CurrentCamera
        if camera then
            local dir = indicatorDir
            local right = dir:Dot(camera.CFrame.RightVector)
            local up = dir:Dot(camera.CFrame.UpVector)
            indicatorLabel.Rotation = math.deg(math.atan2(-right, up))
        end
    end)

    local lastStatus
    local function setStatus(s)
        if s ~= lastStatus then lastStatus = s; statusLbl.Text = "Status: " .. s end
    end

    local acc, hookAcc = 0, 0
    connect(RunService.Heartbeat, function(dt)
        if unloaded then return end
        hookAcc = hookAcc + dt
        if not origTry and hookAcc >= 2 then
            hookAcc = 0
            installHook()
        end
        local bombBusy = false
        if State.bombado and origTry and origRead then
            local ok, res = pcall(bombStep)
            if not ok then setBomb("error: " .. tostring(res)) end
            bombBusy = ok and res
        end

        acc = acc + dt
        if acc < CFG.SCAN_INTERVAL then return end
        acc = 0
        if not installDive() then
            setBomb("Could not find MoveInput / MovementController")
        elseif not getSim() then
            setBomb("No active character")
        elseif os.clock() - lastRead > 1 then
            setBomb("The game is not passing through the hook")
        else
            setBomb("pronto")
        end

        if not origTry then
            setStatus("Waiting for the game’s punch module")
        elseif not loadGameCfg() then
            setStatus("Could not read Config.Combat / Config.Movement")
        elseif not findInst() then
            setStatus(type(getgc) == "function" and "waiting for your character" or "getgc unavailable: press punch once to sync")
        else
            setStatus("pronto")
            if State.auto and not bombBusy then pcall(autoStep) end
        end
    end)

    task.spawn(installHook)

    function PlayerFeat.stop()
        State.auto, State.manual, State.bombado, State.dashIndicator = false, false, false, false
        dive, indicatorDir, indicatorUntil = nil, nil, 0
        if indicatorGui then pcall(function() indicatorGui:Destroy() end) end
        if MoveMod and origRead and rawget(MoveMod, "Read") == hookedRead then
            pcall(function() MoveMod.Read = origRead end)
        end
        turnToken = turnToken + 1
        if PunchMod and origTry and rawget(PunchMod, "TryPunch") ~= origTry then
            pcall(function() PunchMod.TryPunch = origTry end)
        end
    end
end)()

-- ── CONFIG (tamanho do menu) ──
do
    local LO, HI, STEP = 0.5, 1.5, 0.05
    local pg = tConfig.page
    local pS = panel(pg.L, "Tamanho do menu")

    local function snap(v) return math.clamp(math.floor(v / STEP + 0.5) * STEP, LO, HI) end

    local topRow = new("Frame", {
        Size = UDim2.new(1, 0, 0, 52), BackgroundTransparency = 1, LayoutOrder = nextOrder(pS),
    }, pS)
    local pct = new("TextLabel", {
        Size = UDim2.new(1, -96, 1, 0), Position = UDim2.fromOffset(48, 0), BackgroundTransparency = 1,
        Text = "100%", Font = Enum.Font.GothamBold, TextSize = 32, TextColor3 = T.accent,
    }, topRow)
    local function roundBtn(text, xScale, xOff)
        local b = new("TextButton", {
            Size = UDim2.fromOffset(40, 40), AnchorPoint = Vector2.new(xScale, 0.5),
            Position = UDim2.new(xScale, xOff, 0.5, 0), BackgroundColor3 = T.active, BorderSizePixel = 0,
            Text = text, AutoButtonColor = false, Font = Enum.Font.GothamBold, TextSize = 20, TextColor3 = T.text,
        }, topRow)
        round(b, 14); stroke(b, T.line, 1.2, 0)
        return b
    end
    local minus = roundBtn("−", 0, 0)
    local plus  = roundBtn("+", 1, 0)

    local holder = new("Frame", {
        Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1, LayoutOrder = nextOrder(pS),
    }, pS)
    local track = new("Frame", {
        Size = UDim2.new(1, -24, 0, 8), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0),
        BackgroundColor3 = T.off, BorderSizePixel = 0,
    }, holder)
    circle(track)
    local fill = new("Frame", { Size = UDim2.fromScale(0.5, 1), BackgroundColor3 = T.accent, BorderSizePixel = 0 }, track)
    circle(fill)
    local knob = new("Frame", {
        Size = UDim2.fromOffset(22, 22), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 2,
    }, track)
    circle(knob); stroke(knob, T.accent, 2.2, 0)
    local hit = new("TextButton", {
        Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 3,
    }, holder)

    local chipRow = new("Frame", {
        Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1, LayoutOrder = nextOrder(pS),
    }, pS)
    new("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, chipRow)
    local chips = {}
    for i, v in ipairs({ 0.75, 1, 1.25, 1.5 }) do
        local c = new("TextButton", {
            Size = UDim2.new(0.25, -5, 1, 0), BackgroundColor3 = T.active, BorderSizePixel = 0,
            Text = string.format("%d%%", v * 100), AutoButtonColor = false, Font = Enum.Font.GothamBold,
            TextSize = 12, TextColor3 = T.text, LayoutOrder = i,
        }, chipRow)
        round(c, 12)
        chips[i] = { btn = c, v = v }
    end

    local hint = note(pS, "")
    hint.TextSize = 10
    hint.TextXAlignment = Enum.TextXAlignment.Center

    local function paint(v)
        local r = (v - LO) / (HI - LO)
        fill.Size = UDim2.new(r, 0, 1, 0)
        knob.Position = UDim2.new(r, 0, 0.5, 0)
        pct.Text = string.format("%d%%", math.floor(v * 100 + 0.5))
        for _, c in ipairs(chips) do
            local on = math.abs(c.v - v) < 0.001
            c.btn.BackgroundColor3 = on and T.accent or T.active
            c.btn.TextColor3 = on and Color3.new(1, 1, 1) or T.text
        end
    end
    local function paintHint()
        local cam = Workspace.CurrentCamera or Camera
        local vp = cam.ViewportSize
        local fitMax = math.min(vp.X * 0.94 / DW, vp.Y * 0.92 / DH)
        hint.Text = math.min(fitMax, 1.25) * uiMul > fitMax + 0.001
            and "Limited by screen size: the window is already at its maximum size." or ""
    end
    local function commit(v)
        uiMul = snap(v)
        refit()
        paint(uiMul)
        paintHint()
    end

    local dragging, preview = false, uiMul
    local function fromX(x)
        local w = track.AbsoluteSize.X
        if w <= 0 then return preview end
        return snap(LO + math.clamp((x - track.AbsolutePosition.X) / w, 0, 1) * (HI - LO))
    end
    local function isPress(i)
        return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch
    end
    connect(hit.InputBegan, function(i)
        if isPress(i) then
            dragging = true
            preview = fromX(i.Position.X)
            paint(preview)
        end
    end)
    connect(UserInputService.InputChanged, function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            preview = fromX(i.Position.X)
            paint(preview)
        end
    end)
    connect(UserInputService.InputEnded, function(i)
        if dragging and isPress(i) then
            dragging = false
            commit(preview)
        end
    end)

    connect(minus.Activated, function() commit(uiMul - STEP * 2) end)
    connect(plus.Activated,  function() commit(uiMul + STEP * 2) end)
    for _, c in ipairs(chips) do
        connect(c.btn.Activated, function() commit(c.v) end)
    end
    connect(Camera:GetPropertyChangedSignal("ViewportSize"), paintHint)
    paint(uiMul)
    paintHint()

    local pK = panel(pg.R, "Shortcuts")
    note(pK, "<b>RightShift</b> opens and closes the menu.\nThe floating button also opens and closes it.")
end

-- ── ESTILOS ──
local Theme = (function()
    local FILE = "NeverHub_estilo2.txt"
    local KEYS = { "bg", "panel", "active", "line", "off", "text", "dim", "accent",
        "accent2", "accentLight", "shadow", "tint", "bannerTop", "cyan" }
    local function rgb(r, g, b) return Color3.fromRGB(r, g, b) end

    local THEMES = {
        { id = "azul", name = "Azul", image = MISC_IMAGE, pal = {
            bg = T.bg, panel = T.panel, active = T.active, line = T.line, off = T.off, text = T.text,
            dim = T.dim, accent = T.accent, accent2 = rgb(37, 99, 235), accentLight = rgb(170, 215, 255),
            shadow = rgb(0, 70, 160), tint = rgb(214, 232, 255), bannerTop = rgb(240, 247, 255), cyan = rgb(0, 230, 255),
        } },
        { id = "roxo", name = "Roxo", image = "rbxassetid://70491392245986", pal = {
            bg = rgb(246, 243, 253), panel = T.panel, active = rgb(236, 226, 255), line = rgb(228, 220, 244),
            off = rgb(222, 214, 240), text = rgb(30, 24, 48), dim = rgb(122, 112, 150), accent = rgb(139, 76, 245),
            accent2 = rgb(105, 48, 214), accentLight = rgb(203, 176, 255), shadow = rgb(70, 25, 140),
            tint = rgb(233, 222, 255), bannerTop = rgb(247, 242, 255), cyan = rgb(200, 110, 255),
        } },
        { id = "vermelho", name = "Vermelho", image = "rbxassetid://88881203131634", pal = {
            bg = rgb(253, 244, 245), panel = T.panel, active = rgb(255, 228, 230), line = rgb(242, 222, 224),
            off = rgb(244, 216, 219), text = rgb(40, 22, 26), dim = rgb(150, 112, 118), accent = rgb(225, 45, 58),
            accent2 = rgb(170, 20, 35), accentLight = rgb(255, 170, 175), shadow = rgb(140, 15, 25),
            tint = rgb(255, 222, 224), bannerTop = rgb(255, 245, 246), cyan = rgb(255, 140, 80),
        } },
    }

    local current = THEMES[1]
    local token = 0

    local function lookup(map, c)
        for i = 1, #map do
            if map[i][1] == c then return map[i][2] end
        end
        return nil
    end

    local function buildMap(fromPal, toPal)
        local map = {}
        for _, k in ipairs(KEYS) do
            if fromPal[k] ~= toPal[k] then map[#map + 1] = { fromPal[k], toPal[k] } end
        end
        return map
    end

    local function remap(inst, map)
        if inst:GetAttribute("NoTheme") then return end
        local function fix(prop)
            local c = inst[prop]
            if typeof(c) == "Color3" then
                local n = lookup(map, c)
                if n then inst[prop] = n end
            end
        end
        if inst:IsA("GuiObject") then fix("BackgroundColor3") end
        if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then fix("TextColor3") end
        if inst:IsA("ImageLabel") or inst:IsA("ImageButton") then fix("ImageColor3") end
        if inst:IsA("ScrollingFrame") then fix("ScrollBarImageColor3") end
        if inst:IsA("UIStroke") then fix("Color") end
        if inst:IsA("UIGradient") then
            local out, changed = {}, false
            for i, kp in ipairs(inst.Color.Keypoints) do
                local n = lookup(map, kp.Value)
                if n then changed = true end
                out[i] = ColorSequenceKeypoint.new(kp.Time, n or kp.Value)
            end
            if changed then inst.Color = ColorSequence.new(out) end
        end
    end

    local function remapAll(map)
        if #map == 0 then return end
        for _, inst in ipairs(gui:GetDescendants()) do pcall(remap, inst, map) end
    end

    local M = {}
    local cards = {}

    local function paintCards()
        for _, c in ipairs(cards) do
            local on = (c.theme == current)
            c.stroke.Color = on and T.accent or T.line
            c.stroke.Thickness = on and 2.2 or 1.4
        end
    end

    function M.apply(id)
        local theme
        for _, t in ipairs(THEMES) do
            if t.id == id then theme = t end
        end
        if not theme then return false end
        local from = current
        local map = buildMap(from.pal, theme.pal)
        local pal = theme.pal
        T.bg, T.bar, T.panel, T.rail = pal.bg, pal.bg, pal.panel, pal.panel
        T.active, T.line, T.off, T.text, T.dim, T.accent = pal.active, pal.line, pal.off, pal.text, pal.dim, pal.accent
        remapAll(map)
        current = theme
        for _, img in ipairs(themeImages) do pcall(function() img.Image = theme.image end) end
        pcall(selectTab, curTabId)
        if SK.ready then
            pcall(stylePills); pcall(refreshStates); pcall(updatePreview)
        end
        paintCards()
        token = token + 1
        local mine = token
        task.delay(0.35, function()
            if unloaded or mine ~= token then return end
            remapAll(map)
            paintCards()
        end)
        return true
    end

    local function save(id)
        if type(writefile) == "function" then pcall(writefile, FILE, id) end
    end

    function M.restore()
        local saved
        if type(isfile) == "function" and type(readfile) == "function" then
            local ok, id = pcall(function()
                if isfile(FILE) then return readfile(FILE) end
                return nil
            end)
            if ok and type(id) == "string" then saved = id:gsub("%s+", "") end
        end
        if not (saved and saved ~= "" and M.apply(saved)) then M.apply("vermelho") end
    end

    local pStyle = panel(tConfig.page.R, "Menu Style")
    note(pStyle, "Choose the menu <b>color and image</b>. Your choice is saved for the next time you run it.")
    local row = new("Frame", {
        Size = UDim2.new(1, 0, 0, 100), BackgroundTransparency = 1, LayoutOrder = nextOrder(pStyle),
    }, pStyle)
    new("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, row)
    for i, theme in ipairs(THEMES) do
        local b = new("TextButton", {
            Size = UDim2.new(1 / 3, -4, 1, 0), BackgroundColor3 = T.active, BorderSizePixel = 0,
            Text = "", AutoButtonColor = false, LayoutOrder = i,
        }, row)
        round(b, 14)
        local st = stroke(b, T.line, 1.4, 0)
        new("ImageLabel", {
            Size = UDim2.fromOffset(46, 46), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 10),
            BackgroundTransparency = 1, Image = theme.image, ScaleType = Enum.ScaleType.Fit,
        }, b)
        local dot = new("Frame", {
            Size = UDim2.fromOffset(12, 12), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -7, 0, 7),
            BackgroundColor3 = theme.pal.accent, BorderSizePixel = 0,
        }, b)
        dot:SetAttribute("NoTheme", true)
        circle(dot)
        new("TextLabel", {
            Size = UDim2.new(1, -8, 0, 16), Position = UDim2.fromOffset(4, 70), BackgroundTransparency = 1,
            Text = theme.name, Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = T.text,
        }, b)
        cards[#cards + 1] = { theme = theme, stroke = st }
        connect(b.Activated, function()
            if current == theme then return end
            if M.apply(theme.id) then
                save(theme.id)
                notify("Estilo", theme.name)
            end
        end)
    end
    paintCards()
    return M
end)()
Theme.restore()

local function unload()
    if unloaded then return end
    unloaded = true
    pcall(function() local g = getgenv(); if g.NeverHubOnUnload then g.NeverHubOnUnload() end end)
    gloveSync = false
    pcall(PlayerFeat.stop)
    if Cos and SK.ready then
        for slot, v in pairs(original) do
            pcall(function() LocalPlayer:SetAttribute(equippedAttr(slot), v) end)
        end
        pcall(paintMyGloves, original.Glove or "")
    end
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    pcall(function() gui:Destroy() end)
end
button(pB, "Unload Never Hub", unload)
pcall(function() getgenv().NeverHubUnload = unload end)

do
    local fx = ((getgenv and getgenv()) or _G).NeverHubFX
    if fx then
        fx.fall(gui, function() return T.accent end, function() return opened end)
        local function hook(o)
            if o:IsA("GuiButton") then
                connect(o.Activated, function() fx.burst(gui, o, T.accent) end)
            end
        end
        for _, o in ipairs(gui:GetDescendants()) do hook(o) end
        connect(gui.DescendantAdded, hook)
    end
end

setOpen(true)
notify("Never Hub", "Loaded · Corrida Queda")

]=]

local function fetchAndRun()
    if type(loadstring) ~= "function" then return false, "Your executor does not support loadstring." end
    local fn, cerr = loadstring(EMBEDDED_HUB, "=NeverHub")
    if not fn then return false, "Error compiling the hub: " .. tostring(cerr) end
    local ok, rerr = pcall(fn)
    if not ok then return false, "Error starting the hub: " .. tostring(rerr) end
    return true
end

local function startWatch(key, remaining)
    local token = {}
    genv.NeverHubKeyToken = token
    genv.NeverHubOnUnload = function()
        if genv.NeverHubKeyToken == token then genv.NeverHubKeyToken = nil end
    end
    local base, rem = os.clock(), remaining
    genv.NeverHubKeyInfo = { remaining = rem, baseClock = base }

    task.spawn(function()
        while genv.NeverHubKeyToken == token do
            local wait = HEARTBEAT
            if rem then wait = math.clamp(rem - (os.clock() - base) + 1, 3, HEARTBEAT) end
            task.wait(wait)
            if genv.NeverHubKeyToken ~= token then return end
            local data = api("/validate", payloadFor(key))
            if data then
                if data.ok then
                    base, rem = os.clock(), data.remaining
                    genv.NeverHubKeyInfo = { remaining = rem, baseClock = base }
                else
                    genv.NeverHubKeyToken = nil
                    genv.NeverHubKeyInfo = nil
                    deleteSavedKey()
                    if type(genv.NeverHubUnload) == "function" then pcall(genv.NeverHubUnload) end
                    toast("Never Hub", data.message or "Your key has expired.")
                    promptKey(data.message or "Your key has expired.")
                    return
                end
            end
        end
    end)
end

function promptKey(message, prefill)
    local ui = buildUI()
    local working = false
    if message then ui.setStatus(message, "err") end

    local function handle(raw)
        if working then return end
        local key = (tostring(raw):gsub("%s+", "")):upper()
        if key == "" then
            ui.setStatus("Paste your key first.", "err")
            ui.shake()
            return
        end
        if not key:match("^NEVER%-%w%w%w%w%-%w%w%w%w%-%w%w%w%w$") then
            ui.setStatus("Invalid format. Example: NEVER-XXXX-XXXX-XXXX", "err")
            ui.shake()
            return
        end
        working = true
        ui.setBusy(true)
        ui.setStatus("Checking key…", "load")

        local data, err = api("/validate", payloadFor(key))
        if not data or not data.ok then
            working = false
            ui.setBusy(false)
            if data then deleteSavedKey() end
            ui.setStatus((data and (data.message or "Invalid key.")) or err, "err")
            ui.shake()
            return
        end

        ui.setStatus("Valid key · " .. fmtRemaining(data.remaining) .. ". Loading hub…", "ok")
        saveKey(key)

        -- Updates information for the Hub Top Bar countdown
        genv.NeverHubKeyInfo = { remaining = data.remaining, baseClock = os.clock() }

        -- Moves the used key to Used Keys (and removes it from Created Keys) + sends a log to the Discord General channel
        markKeyAsUsed(key, data.label)
        logEntryToDiscordGeral(key, data.label, data.remaining, data.actTime)

        local ok, rerr = fetchAndRun()
        if not ok then
            working = false
            ui.setBusy(false)
            ui.setStatus(rerr, "err")
            ui.shake()
            return
        end
        startWatch(key, data.remaining)
        task.wait(0.6)
        ui.close()
    end

    ui.onSubmit(handle)
    if prefill then
        ui.setInput(prefill)
        ui.setStatus("Checking saved key…", "load")
        task.spawn(handle, prefill)
    end
end

if genv.NeverHubKeyToken then
    toast("Never Hub", "The hub is already loaded.")
    return
end
showSplash(function() promptKey(nil, readSavedKey()) end)
