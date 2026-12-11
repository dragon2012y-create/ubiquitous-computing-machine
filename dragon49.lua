--// UI สไตล์ Linoria ภาษาไทย (ทำตามรูป)
--// ฟังก์ชันที่ใช้งานได้: Crosshair, Color Correction, Bloom, Gun/Hand Chams, Visualize LocalPlayer
--// (ทั้งหมดเป็นเอฟเฟกต์บนจอของตัวเองเท่านั้น)

local repo = "https://raw.githubusercontent.com/violin-suzutsuki/LinoriaLib/main/"

--// แก้ปัญหา "กดอะไรไม่ได้" บนมือถือ:
--// Linoria ดั้งเดิมรับแค่ MouseButton1 แต่การแตะจอเป็น Touch จึงกดไม่ติด
--// เลยแพตช์ซอร์สให้นับ Touch เป็นการคลิกด้วย (ก่อน loadstring)
local UIS = game:GetService("UserInputService")
local env = (getgenv and getgenv()) or _G
env.__DragonTouchDown = false
UIS.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.Touch then env.__DragonTouchDown = true end
end)
UIS.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.Touch then env.__DragonTouchDown = false end
end)

local function loadLinoria()
    local src = game:HttpGet(repo .. "Library.lua")
    local patched = src
    -- X.UserInputType == MouseButton1  ->  (… หรือ Touch)
    patched = patched:gsub("([%w_%.]+)%.UserInputType == Enum%.UserInputType%.MouseButton1", function(v)
        return "(" .. v .. ".UserInputType == Enum.UserInputType.MouseButton1 or "
            .. v .. ".UserInputType == Enum.UserInputType.Touch)"
    end)
    -- สไลเดอร์/ลากที่ใช้ IsMouseButtonPressed
    patched = patched:gsub("([%w_]+):IsMouseButtonPressed%(Enum%.UserInputType%.MouseButton1%)", function(v)
        return "(" .. v .. ":IsMouseButtonPressed(Enum.UserInputType.MouseButton1) or getgenv().__DragonTouchDown)"
    end)
    -- เคอร์เซอร์เมาส์: ให้ใช้สีที่เราตั้งเอง (env.__DragonCursorColor) ถ้าไม่มีก็ใช้สีหลักของ UI
    local cursorPatched
    patched, cursorPatched = patched:gsub("Cursor%.Color = Library%.AccentColor",
        "Cursor.Color = (getgenv().__DragonCursorColor or Library.AccentColor)")
    env.__DragonCursorPatched = cursorPatched > 0
    local fn = loadstring(patched)
    if not fn then fn = loadstring(src) end   -- ถ้าแพตช์พัง ใช้ของเดิม
    return fn()
end

local Library = loadLinoria()

local Toggles = getgenv().Toggles or Library.Toggles
local Options = getgenv().Options or Library.Options

local Players          = game:GetService("Players")
local Lighting         = game:GetService("Lighting")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer
local Camera      = workspace.CurrentCamera

-- ฟอนต์ที่แสดงภาษาไทยได้
Library.Font = Enum.Font.SourceSans

--------------------------------------------------
-- หน้าต่างหลัก
--------------------------------------------------
-- ปิดระบบลากของ Linoria ชั่วคราวตอนสร้างหน้าต่าง
-- (ไม่งั้นจะมี 2 ระบบลากแย่งกันตั้งตำแหน่ง -> UI เด้งไปมา)
local _origMakeDraggable = Library.MakeDraggable
Library.MakeDraggable = function() end

local Window = Library:CreateWindow({
    Title = "DRAGON HUB",
    Center = true,
    AutoShow = false,   -- ไม่โชว์ UI ตอนรัน ต้องเรียกเอง (แตะ 3 นิ้ว 2 ครั้ง)
    TabPadding = 8,
    MenuFadeTime = 0,   -- เปิด/ปิดเมนูทันที ไม่มีเฟด
})

Library.MakeDraggable = _origMakeDraggable

--------------------------------------------------
-- ขยายขนาด UI (ปรับตัวเลขได้ที่ UI_SCALE: 1 = ขนาดเดิม, 1.25 = ใหญ่ขึ้น)
--------------------------------------------------
local UI_SCALE = 1.7   -- ขนาดสูงสุดตอนปรับอัตโนมัติ (ปรับเองได้ที่แท็บ การตั้งค่า)
local uiScale = 1
local defaultScale = 1
local scaleObj
local fitWindow = function() end
do
    local holder = Window.Holder
    if holder then
        local vp = workspace.CurrentCamera.ViewportSize
        -- ขยายให้ใหญ่ขึ้นเท่าที่จอให้ได้ แล้วลดความสูงหน้าต่างให้พอดีจอ (กล่องในแท็บเลื่อนขึ้นลงได้)
        uiScale = math.clamp((vp.Y - 40) / 380, 0.85, UI_SCALE)
        defaultScale = uiScale
        local s = Instance.new("UIScale")
        s.Name = "DRAGON_Scale"
        s.Scale = uiScale
        s.Parent = holder
        scaleObj = s
        fitWindow = function(scale)
            local v = workspace.CurrentCamera.ViewportSize
            local w = math.min(550, (v.X * 0.96) / scale)
            local h = math.max(200, (v.Y - 30) / scale)
            holder.Size = UDim2.fromOffset(w, h)
        end
        fitWindow(uiScale)
        -- ให้ขยาย/ย่อจากกึ่งกลางจอ (ไม่งั้นหน้าต่างจะเลื่อนไปมุมขวาล่าง)
        holder.AnchorPoint = Vector2.new(0.5, 0.5)
        holder.Position = UDim2.fromScale(0.5, 0.5)
    end
end

--------------------------------------------------
-- ลากย้ายหน้าต่าง (เมาส์ + นิ้ว) : ลากที่แถบชื่อด้านบน
--  ทำให้ลื่นขึ้น:
--   - คำนวณขนาด/ขอบเขตของหน้าต่าง "ครั้งเดียวตอนเริ่มลาก" (เดิมอ่านขนาดใหม่ทุกครั้งที่นิ้วขยับ
--     ทำให้เอนจินต้องจัดเลย์เอาต์ทั้งหน้าต่างใหม่ทุกครั้ง = สะดุด)
--   - ตอนนิ้วขยับแค่จดตำแหน่งเป้าหมาย แล้วขยับหน้าต่างจริง "ครั้งเดียวต่อเฟรม"
--------------------------------------------------
do
    local holder = Window.Holder
    if holder then
        local TITLE_H = 30
        local dragging, startInput, startPos, startMouse
        local x0, x1, y0, y1                 -- ขอบเขตตำแหน่ง (คำนวณตอนเริ่มลาก)
        local targetX, targetY, dirty = 0, 0, false

        local function isPress(i)
            return i.UserInputType == Enum.UserInputType.MouseButton1
                or i.UserInputType == Enum.UserInputType.Touch
        end

        holder.InputBegan:Connect(function(i)
            if not isPress(i) or dragging then return end
            if Toggles.LockUI and Toggles.LockUI.Value then return end
            local rel = i.Position.Y - holder.AbsolutePosition.Y
            if rel > TITLE_H * uiScale then return end
            dragging, startInput = true, i
            -- เก็บตำแหน่งเป็นพิกเซลล้วน (ไม่ผสม Scale) จะได้ไม่กระโดดตอนเริ่มลาก
            local par = holder.Parent
            local hasPar = par and par:IsA("GuiBase2d")
            local origin = hasPar and par.AbsolutePosition or Vector2.zero
            local vp = hasPar and par.AbsoluteSize or workspace.CurrentCamera.ViewportSize
            local sz, ap = holder.AbsoluteSize, holder.AnchorPoint
            local abs = holder.AbsolutePosition - origin + sz * ap
            startPos = Vector2.new(abs.X, abs.Y)
            startMouse = Vector2.new(i.Position.X, i.Position.Y)
            -- ขอบเขตกันหน้าต่างหลุดขอบจอ (คิดครั้งเดียว)
            x0, x1 = sz.X * ap.X, math.max(sz.X * ap.X, vp.X - sz.X * (1 - ap.X))
            y0, y1 = sz.Y * ap.Y, math.max(sz.Y * ap.Y, vp.Y - sz.Y * (1 - ap.Y))
            dirty = false
        end)

        UserInputService.InputChanged:Connect(function(i)
            if not dragging then return end
            if Toggles.LockUI and Toggles.LockUI.Value then dragging = false return end
            -- รับเฉพาะนิ้ว/เมาส์ตัวเดียวกับที่เริ่มลาก (กันนิ้วอื่นหรือเมาส์จำลองมาแทรก)
            if startInput.UserInputType == Enum.UserInputType.Touch then
                if i ~= startInput then return end
            elseif i.UserInputType ~= Enum.UserInputType.MouseMovement then
                return
            end
            targetX = math.clamp(startPos.X + (i.Position.X - startMouse.X), x0, x1)
            targetY = math.clamp(startPos.Y + (i.Position.Y - startMouse.Y), y0, y1)
            dirty = true
        end)

        UserInputService.InputEnded:Connect(function(i)
            if not dragging then return end
            if i == startInput or i.UserInputType == Enum.UserInputType.MouseButton1 then
                dragging = false
                if dirty then   -- ปล่อยนิ้วแล้ว ขยับครั้งสุดท้ายให้ถึงจุดที่ปล่อย
                    holder.Position = UDim2.fromOffset(targetX, targetY)
                    dirty = false
                end
            end
        end)

        local dragStep = RunService.RenderStepped:Connect(function()
            if dragging and dirty then
                holder.Position = UDim2.fromOffset(targetX, targetY)
                dirty = false
            end
        end)
        Library:OnUnload(function() dragStep:Disconnect() end)
    end
end

local Tabs = {
    Legit    = Window:AddTab("หน้าหลัก"),
    ESP      = Window:AddTab("ESP"),
    Teleport = Window:AddTab("เทเลพอร์ต"),
    Help     = Window:AddTab("ช่วยเหลือ"),
    Visuals  = Window:AddTab("ภาพ"),
    Rage     = Window:AddTab("ความโกรธ"),
    Misc     = Window:AddTab("เบ็ดเตล็ด"),
    Settings = Window:AddTab("การตั้งค่า"),
}

-- เก็บกล่องฟังก์ชันทุกกล่อง (ยกเว้นแท็บ ภาพ ที่เป็นแค่หน้าตา) ไว้ขยายปุ่ม/ตัวหนังสือทีหลัง
local BigBoxes = {}
for name, tab in pairs(Tabs) do
    if name ~= "Visuals" then
        for _, fn in ipairs({ "AddLeftGroupbox", "AddRightGroupbox" }) do
            local orig = tab[fn]
            if type(orig) == "function" then
                tab[fn] = function(self, ...)
                    local g = orig(self, ...)
                    if g then table.insert(BigBoxes, g) end
                    return g
                end
            end
        end
    end
end

--------------------------------------------------
-- แท็บ ESP : มองบทบาทผู้เล่น (มองทะลุกำแพง)
--  - บทบาทอ่านจาก Attribute "TeamID" ของผู้เล่น (Killer / Survivor) และ "Downed" ของคนล้ม
--  - ผู้รอดชีวิต = น้ำเงิน / นักฆ่า = แดง / คนที่โดนฟันล้ม = เหลือง
--  - ไฮไลท์เฉพาะฝั่งเครื่องเรา ไม่ส่งผลกับผู้เล่นอื่น  ปิดสวิตช์แล้วลบไฮไลท์ทั้งหมด
--------------------------------------------------
local ESPMainBox = Tabs.ESP:AddLeftGroupbox("ESP")
ESPMainBox:AddToggle("RoleESP", {
    Text = "มองบทบาทผู้เล่น",
    Default = false,
    Tooltip = "มองผู้เล่นทะลุกำแพง: ผู้รอดชีวิต=น้ำเงิน นักฆ่า=แดง คนที่โดนฟันล้ม=เหลือง",
})

--------------------------------------------------
-- ซ้ายบน : [อีเอสพีศัตรู | การตั้งค่าอีเอสพี]  (หน้าตา UI เท่านั้น)
--------------------------------------------------
local EspBox      = Tabs.Visuals:AddLeftTabbox()
local EnemyESP    = EspBox:AddTab("อีเอสพีศัตรู")
local ESPSettings = EspBox:AddTab("การตั้งค่าอีเอสพี")

EnemyESP:AddToggle("Nametags", { Text = "ป้ายชื่อ", Default = false })
    :AddColorPicker("NametagsColor", { Default = Color3.fromRGB(255, 255, 255), Title = "ป้ายชื่อ" })

EnemyESP:AddToggle("DisplayDistance", { Text = "แสดงระยะทาง", Default = false })

EnemyESP:AddToggle("Boxes", { Text = "กล่อง", Default = false })
    :AddColorPicker("BoxesColor", { Default = Color3.fromRGB(255, 255, 255), Title = "กล่อง" })
    :AddColorPicker("BoxesOutline", { Default = Color3.fromRGB(255, 255, 255), Title = "ขอบกล่อง" })

EnemyESP:AddToggle("Healthbars", { Text = "แถบสุขภาพ", Default = false })
    :AddColorPicker("HealthbarsColor", { Default = Color3.fromRGB(140, 170, 255), Title = "แถบสุขภาพ" })

EnemyESP:AddToggle("OffscreenArrows", { Text = "ลูกศรนอกจอ", Default = false })
    :AddColorPicker("OffscreenArrowsColor", { Default = Color3.fromRGB(255, 0, 255), Title = "ลูกศรนอกจอ" })

--------------------------------------------------
-- ซ้ายล่าง : [ท้องถิ่น | ศัตรู]
--------------------------------------------------
local ChamsBox = Tabs.Visuals:AddLeftTabbox()
local LocalTab = ChamsBox:AddTab("ท้องถิ่น")
local EnemyTab = ChamsBox:AddTab("ศัตรู")

LocalTab:AddToggle("GunChams", { Text = "กัน ชัมส์", Default = false })
    :AddColorPicker("GunChamsColor", { Default = Color3.fromRGB(110, 40, 255), Title = "กัน ชัมส์" })
LocalTab:AddSlider("GunChamsTransparency", {
    Text = "ความโปร่งใสของ Gun Chams", Default = 33, Min = 0, Max = 100, Rounding = 0, Suffix = "%",
})

LocalTab:AddToggle("HandChams", { Text = "จามมือ", Default = false })
    :AddColorPicker("HandChamsColor", { Default = Color3.fromRGB(80, 30, 255), Title = "จามมือ" })
LocalTab:AddSlider("HandChamsTransparency", {
    Text = "ความโปร่งใสของ Hand Chams", Default = 33, Min = 0, Max = 100, Rounding = 0, Suffix = "%",
})

LocalTab:AddToggle("VisualizeLocalPlayer", { Text = "เห็นภาพ LocalPlayer", Default = false })
    :AddColorPicker("VisualizeLocalPlayerColor", { Default = Color3.fromRGB(80, 30, 255), Title = "LocalPlayer" })
LocalTab:AddSlider("LocalPlayerTransparency", {
    Text = "ความโปร่งใสของ LocalPlayer", Default = 78, Min = 0, Max = 100, Rounding = 0, Suffix = "%",
})

LocalTab:AddToggle("UseCustomCharacterModel", { Text = "ใช้โมเดลตัวละครแบบกำหนดเอง", Default = false })
LocalTab:AddDropdown("SelectedCharacterModel", {
    Text = "โมเดลตัวละครที่เลือก",
    Values = { "เสื้อคลุม (กำหนดเอง)" },
    Default = 1,
    Multi = false,
})
LocalTab:AddSlider("CharacterModelTransparency", {
    Text = "ความโปร่งใสของโมเดลตัวละคร", Default = 0, Min = 0, Max = 100, Rounding = 0, Suffix = "%",
})

--------------------------------------------------
-- ขวาบน : ครอสแฮร์
--------------------------------------------------
local Crosshair = Tabs.Visuals:AddRightGroupbox("ครอสแฮร์")

Crosshair:AddToggle("EnableCrosshair", { Text = "เปิดใช้งาน Crosshair", Default = false })
    :AddColorPicker("CrosshairColor", { Default = Color3.fromRGB(140, 0, 255), Title = "Crosshair" })
Crosshair:AddToggle("AttachToMouse", { Text = "แนบไปกับเมาส์", Default = false })
Crosshair:AddToggle("ShowCrosshairDot", { Text = "แสดงจุดเล็ง", Default = false })
Crosshair:AddSlider("CrosshairSize", {
    Text = "ขนาดเป้าเล็ง", Default = 7, Min = 0, Max = 100, Rounding = 0, Suffix = "px",
})
Crosshair:AddSlider("CrosshairSpacing", {
    Text = "ระยะห่างของ Crosshair", Default = 2, Min = 0, Max = 20, Rounding = 0, Suffix = "px",
})

--------------------------------------------------
-- ขวาล่าง : [เรนเดอร์ | โลก]
--------------------------------------------------
local WorldBox  = Tabs.Visuals:AddRightTabbox()
local RenderTab = WorldBox:AddTab("เรนเดอร์")
local WorldTab  = WorldBox:AddTab("โลก")

RenderTab:AddToggle("ColorCorrection", { Text = "การแก้ไขสี", Default = false })
    :AddColorPicker("ColorCorrectionColor", { Default = Color3.fromRGB(170, 150, 220), Title = "การแก้ไขสี" })
RenderTab:AddSlider("Brightness", {
    Text = "ความสว่าง", Default = 0, Min = 0, Max = 100, Rounding = 0, Suffix = "%",
})
RenderTab:AddSlider("Contrast", {
    Text = "ตัดกัน", Default = 0, Min = 0, Max = 100, Rounding = 0, Suffix = "%",
})
RenderTab:AddSlider("Saturation", {
    Text = "ความอิ่มตัว", Default = 65, Min = 0, Max = 100, Rounding = 0, Suffix = "%",
})

RenderTab:AddToggle("Bloom", { Text = "บลูม", Default = false })
RenderTab:AddSlider("BloomIntensity", { Text = "ความเข้ม", Default = 12, Min = 0, Max = 40, Rounding = 0 })
RenderTab:AddSlider("BloomSize",      { Text = "ขนาด",     Default = 24, Min = 0, Max = 56, Rounding = 0 })
RenderTab:AddSlider("BloomThreshold", { Text = "เกณฑ์",    Default = 8,  Min = 0, Max = 40, Rounding = 0 })

--------------------------------------------------
-- แท็บ การตั้งค่า : ล็อก UI + ปรับขนาด UI
--------------------------------------------------
local UIGroup = Tabs.Settings:AddLeftGroupbox("ตั้งค่า UI")

-- แผ่นโปร่งใสคลุมแถบชื่อ เพื่อกันการลากย้ายของ Linoria ตอนล็อก
local lockOverlay = Instance.new("TextButton")
lockOverlay.Name = "DRAGON_LockOverlay"
lockOverlay.Size = UDim2.new(1, 0, 0, 26)
lockOverlay.BackgroundTransparency = 1
lockOverlay.Text = ""
lockOverlay.AutoButtonColor = false
lockOverlay.Active = true
lockOverlay.ZIndex = 1000
lockOverlay.Visible = false
if Window.Holder then lockOverlay.Parent = Window.Holder end

UIGroup:AddToggle("LockUI", { Text = "ล็อก UI (กันเผลอลากย้าย)", Default = false })
Toggles.LockUI:OnChanged(function()
    lockOverlay.Visible = Toggles.LockUI.Value
end)

UIGroup:AddSlider("UISize", {
    Text = "ขนาด UI", Default = uiScale, Min = 0.6, Max = 2.5, Rounding = 2, Suffix = "x",
})
Options.UISize:OnChanged(function()
    uiScale = Options.UISize.Value
    if scaleObj then scaleObj.Scale = uiScale end
    fitWindow(uiScale)
end)

UIGroup:AddButton({
    Text = "รีเซ็ตขนาด / ตำแหน่ง",
    Func = function()
        Options.UISize:SetValue(defaultScale)
        if Window.Holder then Window.Holder.Position = UDim2.fromScale(0.5, 0.5) end
    end,
})

--==================================================
-- ฟังก์ชันการทำงาน
--==================================================
local connections, cleanups = {}, {}
local function connect(signal, fn)
    local c = signal:Connect(fn)
    table.insert(connections, c)
    return c
end

--------------------------------------------------
-- Crosshair (ใช้ Drawing API)
--------------------------------------------------
local lines = {}
for i = 1, 4 do
    local l = Drawing.new("Line")
    l.Thickness = 1.5
    l.Visible = false
    lines[i] = l
end
local dot = Drawing.new("Circle")
dot.Radius = 2
dot.Filled = true
dot.NumSides = 16
dot.Visible = false

local crossHidden = false
connect(RunService.RenderStepped, function()
    if not Toggles.EnableCrosshair.Value then
        -- ซ่อนครั้งเดียว ไม่ตั้งค่าซ้ำทุกเฟรม
        if not crossHidden then
            for _, l in ipairs(lines) do l.Visible = false end
            dot.Visible = false
            crossHidden = true
        end
        return
    end
    crossHidden = false

    local center = Toggles.AttachToMouse.Value
        and UserInputService:GetMouseLocation()
        or (Camera.ViewportSize / 2)

    local size  = Options.CrosshairSize.Value
    local gap   = Options.CrosshairSpacing.Value
    local color = Options.CrosshairColor.Value

    local dirs = { Vector2.new(0, -1), Vector2.new(0, 1), Vector2.new(-1, 0), Vector2.new(1, 0) }
    for i, d in ipairs(dirs) do
        local l = lines[i]
        l.From = center + d * gap
        l.To   = center + d * (gap + size)
        l.Color = color
        l.Visible = size > 0
    end

    dot.Position = center
    dot.Color = color
    dot.Visible = Toggles.ShowCrosshairDot.Value
end)

table.insert(cleanups, function()
    for _, l in ipairs(lines) do l:Remove() end
    dot:Remove()
end)

--------------------------------------------------
-- Color Correction + Bloom (Lighting)
--------------------------------------------------
local cc = Instance.new("ColorCorrectionEffect")
cc.Name = "UI_ColorCorrection"
cc.Parent = Lighting

local bloom = Instance.new("BloomEffect")
bloom.Name = "UI_Bloom"
bloom.Parent = Lighting

local function updateRender()
    cc.Enabled = Toggles.ColorCorrection.Value
    cc.Brightness = Options.Brightness.Value / 100
    cc.Contrast   = Options.Contrast.Value / 100
    cc.Saturation = Options.Saturation.Value / 100
    cc.TintColor  = Options.ColorCorrectionColor.Value

    bloom.Enabled   = Toggles.Bloom.Value
    bloom.Intensity = Options.BloomIntensity.Value / 10
    bloom.Size      = Options.BloomSize.Value
    bloom.Threshold = Options.BloomThreshold.Value / 10
end

for _, id in ipairs({ "ColorCorrection", "Bloom" }) do
    Toggles[id]:OnChanged(updateRender)
end
for _, id in ipairs({ "Brightness", "Contrast", "Saturation", "ColorCorrectionColor",
                      "BloomIntensity", "BloomSize", "BloomThreshold" }) do
    Options[id]:OnChanged(updateRender)
end
updateRender()

table.insert(cleanups, function()
    cc:Destroy()
    bloom:Destroy()
end)

--------------------------------------------------
-- Gun Chams / Hand Chams (viewmodel ของตัวเองบน Camera)
--------------------------------------------------
local original = setmetatable({}, { __mode = "k" })

local function isHandPart(part)
    local m = part:FindFirstAncestorWhichIsA("Model")
    while m do
        if m.Name:lower():find("arm") or m.Name:lower():find("hand") then return true end
        m = m:FindFirstAncestorWhichIsA("Model")
    end
    return false
end

local function paint(part, enabled, color, transparency)
    if enabled then
        if not original[part] then
            original[part] = { part.Material, part.Color, part.Transparency }
        end
        part.Material = Enum.Material.ForceField
        part.Color = color
        part.Transparency = transparency
    elseif original[part] then
        local o = original[part]
        part.Material, part.Color, part.Transparency = o[1], o[2], o[3]
        original[part] = nil
    end
end

connect(RunService.RenderStepped, function()
    -- ปิดทั้งคู่และไม่มีอะไรค้างอยู่ = ไม่ต้องไล่ทุกชิ้นส่วนทุกเฟรม (ช่วยให้ลื่นขึ้น)
    if not Toggles.HandChams.Value and not Toggles.GunChams.Value and next(original) == nil then return end
    for _, obj in ipairs(Camera:GetDescendants()) do
        if obj:IsA("BasePart") and obj.Name ~= "HumanoidRootPart" then
            if isHandPart(obj) then
                paint(obj, Toggles.HandChams.Value,
                    Options.HandChamsColor.Value, Options.HandChamsTransparency.Value / 100)
            else
                paint(obj, Toggles.GunChams.Value,
                    Options.GunChamsColor.Value, Options.GunChamsTransparency.Value / 100)
            end
        end
    end
end)

table.insert(cleanups, function()
    for part, o in pairs(original) do
        if part and part.Parent then
            part.Material, part.Color, part.Transparency = o[1], o[2], o[3]
        end
    end
end)

--------------------------------------------------
-- Visualize LocalPlayer (Highlight บนตัวละครตัวเอง)
--------------------------------------------------
local hl = Instance.new("Highlight")
hl.Name = "UI_LocalHighlight"
hl.DepthMode = Enum.HighlightDepthMode.Occluded
hl.OutlineTransparency = 1

connect(RunService.RenderStepped, function()
    local char = LocalPlayer.Character
    if Toggles.VisualizeLocalPlayer.Value and char then
        hl.Adornee = char
        hl.Parent = char
        hl.FillColor = Options.VisualizeLocalPlayerColor.Value
        hl.FillTransparency = Options.LocalPlayerTransparency.Value / 100
        hl.Enabled = true
    elseif hl.Enabled then
        hl.Enabled = false
    end
end)
table.insert(cleanups, function() hl:Destroy() end)

--------------------------------------------------
-- หน้าหลัก : วิ่งเร็ว (พิมพ์ความเร็ว 1-1000)
--------------------------------------------------
do
    local SpeedBox = Tabs.Legit:AddLeftGroupbox("วิ่งเร็ว")
    SpeedBox:AddToggle("SpeedOn", {
        Text = "วิ่งเร็ว",
        Default = false,
        Tooltip = "ติ๊กเพื่อเปิดวิ่งเร็ว ความเร็วปกติของเกมประมาณ 16 (ความเร็วสูงมากอาจโดนเซิร์ฟเวอร์ดึงกลับ ลองลดลงถ้าตัวกระตุก)",
    })
    -- Finished = false: ค่าที่พิมพ์มีผลทันทีที่พิมพ์ ไม่ต้องกด Enter/ตกลง
    -- (เดิม Finished = true ถ้าพิมพ์แล้วปิดคีย์บอร์ดด้วยการแตะที่อื่น ค่าจะไม่ถูกบันทึก
    --  ช่องโชว์ 22 แต่ความเร็วจริงยังเป็นค่าเริ่มต้น 50 จึงรู้สึกว่า 22 เร็วเกินไป)
    SpeedBox:AddInput("SpeedValue", {
        Default = "50",
        Numeric = true,
        Finished = false,
        Text = "ความเร็ว (1-1000)",
        Placeholder = "พิมพ์ความเร็ว 1-1000 (มีผลทันที)",
    })

    local function getSpeed()
        local n = tonumber(Options.SpeedValue.Value) or 16
        return math.clamp(n, 1, 1000)
    end

    local origSpeed = setmetatable({}, { __mode = "k" })
    local function humanoid()
        local c = LocalPlayer.Character
        return c and c:FindFirstChildOfClass("Humanoid")
    end

    -- ทำไมเดิมตั้ง 1000 แล้วยังช้า: เกมมักตั้ง WalkSpeed ทับกลับเป็นค่าปกติทุกเฟรม (ก่อนฟิสิกส์คำนวณ)
    -- เราตั้งค่าหลังฟิสิกส์ (Heartbeat) จึงแพ้ทุกเฟรม  วิธีใหม่ไม่พึ่ง WalkSpeed อย่างเดียว:
    -- ตั้ง WalkSpeed ไว้ตามเดิม และ "ใส่ความเร็วให้ตัวละครตรง ๆ" ตามทิศที่เรากดเดิน (MoveDirection)
    -- จึงได้ความเร็วตามที่พิมพ์จริง ไม่ว่าเกมจะตั้ง WalkSpeed ทับหรือไม่
    --  - ปล่อยจอยแล้วหยุดทันที ไม่ไถลต่อ
    --  - แกนแนวตั้ง (กระโดด/ตก) ไม่แตะ จึงกระโดดและตกตามปกติ
    local boosting = false
    connect(RunService.Heartbeat, function()
        local h = humanoid()
        if not h then return end
        if Toggles.SpeedOn.Value then
            if origSpeed[h] == nil then origSpeed[h] = h.WalkSpeed end
            local sp = getSpeed()
            if h.WalkSpeed ~= sp then h.WalkSpeed = sp end

            local root = h.RootPart
            if root and h.Health > 0 and not h.Sit then
                local dir = h.MoveDirection
                local v = root.AssemblyLinearVelocity
                if dir.Magnitude > 0.05 then
                    local d = dir * sp   -- จอยดันไม่สุด = ช้าลงตามสัดส่วน
                    root.AssemblyLinearVelocity = Vector3.new(d.X, v.Y, d.Z)
                    boosting = true
                elseif boosting then
                    root.AssemblyLinearVelocity = Vector3.new(0, v.Y, 0)
                    boosting = false
                end
            end
        elseif origSpeed[h] ~= nil then
            h.WalkSpeed = origSpeed[h]
            origSpeed[h] = nil
            boosting = false
        end
    end)

    table.insert(cleanups, function()
        local h = humanoid()
        if h and origSpeed[h] ~= nil then h.WalkSpeed = origSpeed[h] end
    end)
end

--------------------------------------------------
-- หน้าหลัก : กระโดด2ครั้ง (เหมือนซื้อเกมพาส Double Jump ของเกมจริง)
--  ระบบกระโดด 2 ครั้งของเกมอยู่ฝั่งเครื่องเรา (ClientMovement) และจะทำงานเมื่อ
--  LocalPlayer.Settings มี Attribute "double_jump" เป็นจริง (ค่าที่เซิร์ฟเวอร์ตั้งให้คนที่ซื้อเกมพาส)
--  จึงเปิดค่านี้ให้เรา แล้วให้ "โค้ดของเกมเอง" ทำงานต่อ = ได้ของจริงทั้งชุด:
--    - กระโดดครั้งที่ 2 สูงตามค่าของเกม (DOUBLE_JUMP_HEIGHT)
--    - เล่นท่าตีลังกา (front_flip) ตอนกระโดดครั้งที่ 2
--    - ลงพื้นแล้วนับใหม่  ตอนเป็นนักฆ่าเกมจะไม่ให้กระโดด 2 ครั้ง (กฎเดียวกับของจริง)
--  หลังเปิดสวิตช์ ต้องลงพื้นหนึ่งครั้งก่อน ถึงจะกระโดดได้ 2 ครั้ง (เกมรีเซ็ตจำนวนครั้งตอนลงพื้น)
--  ปิดสวิตช์ = คืนค่าเดิมของเกม
--------------------------------------------------
do
    local JumpBox = Tabs.Legit:AddLeftGroupbox("กระโดด2ครั้ง")
    JumpBox:AddToggle("DoubleJumpGame", {
        Text = "กระโดด2ครั้ง",
        Default = false,
        Tooltip = "กระโดดซ้ำกลางอากาศ + ตีลังกา เหมือนซื้อเกมพาสของเกม (เปิดแล้วต้องลงพื้นก่อน 1 ครั้ง)",
    })

    local conn
    local captured = false
    local original

    local function getSettings()
        return LocalPlayer:FindFirstChild("Settings")
    end

    local function apply()
        local st = getSettings()
        if st and st:GetAttribute("double_jump") ~= true then
            st:SetAttribute("double_jump", true)
        end
    end

    local function release()
        if conn then conn:Disconnect() conn = nil end
        local st = getSettings()
        if st and captured then
            st:SetAttribute("double_jump", original)   -- คืนค่าเดิมที่เซิร์ฟเวอร์ตั้งไว้
        end
        captured = false
    end

    Toggles.DoubleJumpGame:OnChanged(function()
        if Toggles.DoubleJumpGame.Value then
            local st = getSettings()
            if not st then
                pcall(function() Library:Notify("ไม่พบ Settings ของผู้เล่น ใช้ไม่ได้ในเกมนี้", 4) end)
                return
            end
            if not captured then
                original = st:GetAttribute("double_jump")
                captured = true
            end
            apply()
            if conn then conn:Disconnect() end
            -- เซิร์ฟเวอร์ตั้งค่ากลับ (เช่น ซิงก์ข้อมูลเกมพาส) -> ตั้งใหม่ให้เป็นจริงเสมอตอนเปิดอยู่
            conn = st:GetAttributeChangedSignal("double_jump"):Connect(function()
                if Toggles.DoubleJumpGame.Value and st:GetAttribute("double_jump") ~= true then
                    task.defer(apply)
                end
            end)
        else
            release()
        end
    end)

    table.insert(cleanups, release)
end

--------------------------------------------------
-- หน้าหลัก : เดินทะลุ
--  - ปิดการชน (CanCollide) ของทุกชิ้นส่วนตัวละครทุกเฟรมฟิสิกส์ (Stepped)
--    เพราะเกม/Humanoid ชอบเปิดการชนคืนเอง
--  - จำค่าเดิมของแต่ละชิ้นไว้ ปิดสวิตช์แล้วคืนให้เหมือนเดิม
--    (ไม่ใช่เปิดชนทุกชิ้นมั่ว ๆ)
--  - ยังยืนบนพื้นได้ปกติ ไม่ตกแมพ (Humanoid ตรวจพื้นด้วยการยิงเรย์
--    ไม่ได้ใช้การชนของตัวละคร)
--------------------------------------------------
do
    local WalkBox = Tabs.Legit:AddLeftGroupbox("เดินทะลุ")
    WalkBox:AddToggle("WalkThrough", {
        Text = "เดินทะลุ",
        Default = false,
        Tooltip = "เดินทะลุกำแพงและสิ่งของได้ ปิดแล้วกลับมาชนตามปกติ",
    })

    local saved = {}      -- [BasePart] = ค่า CanCollide เดิม
    local active = false

    local function restore()
        for part, was in pairs(saved) do
            if part and part.Parent then part.CanCollide = was end
            saved[part] = nil
        end
        active = false
    end

    -- จดรายชื่อชิ้นส่วนตัวละครไว้ใช้ซ้ำ ทำใหม่ทุก 0.5 วิ (เดิมไล่ GetDescendants ทุกเฟรมฟิสิกส์ = กินเครื่อง)
    local parts, partsChar, partsAt = {}, nil, 0
    connect(RunService.Stepped, function()
        local char = LocalPlayer.Character
        if Toggles.WalkThrough.Value and char then
            active = true
            local now = os.clock()
            if partsChar ~= char or now >= partsAt then
                parts, partsChar, partsAt = {}, char, now + 0.5
                for _, part in ipairs(char:GetDescendants()) do
                    if part:IsA("BasePart") then parts[#parts + 1] = part end
                end
            end
            for k = 1, #parts do
                local part = parts[k]
                if part.Parent and part.CanCollide then
                    if saved[part] == nil then saved[part] = true end
                    part.CanCollide = false
                elseif part.Parent and saved[part] == nil then
                    saved[part] = false
                end
            end
        elseif active then
            restore()
            parts, partsChar = {}, nil
        end
    end)

    table.insert(cleanups, restore)
end

--------------------------------------------------
-- หน้าหลัก : กระโดดไม่จำกัด
--  - กดปุ่มกระโดดกี่ครั้งก็ได้ แม้อยู่กลางอากาศ (ไม่ต้องลงพื้น)
--  - ใช้ JumpRequest (ปุ่มกระโดดบนจอ/Space) แล้วดันตัวขึ้นด้วยความสูงกระโดดปกติของตัวละคร
--  - ไม่แตะระบบกระโดดของเกม จึงใช้ร่วมกับ กระโดด2ครั้ง ได้
--------------------------------------------------
do
    local InfJumpBox = Tabs.Legit:AddLeftGroupbox("กระโดดไม่จำกัด")
    InfJumpBox:AddToggle("InfiniteJump", {
        Text = "กระโดดไม่จำกัด",
        Default = false,
        Tooltip = "กดปุ่มกระโดดซ้ำกลางอากาศได้เรื่อยๆ ไม่ต้องลงพื้น",
    })

    connect(UserInputService.JumpRequest, function()
        if not Toggles.InfiniteJump.Value then return end
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if not (hum and root) or hum.Health <= 0 or hum.Sit then return end

        pcall(function() hum:ChangeState(Enum.HumanoidStateType.Jumping) end)

        -- ดันขึ้นตรงๆ ด้วยความเร็วเท่ากระโดดปกติ (เผื่อเกมไม่ยอมให้กระโดดกลางอากาศ)
        local up
        if hum.UseJumpPower then
            up = hum.JumpPower
        else
            up = math.sqrt(2 * workspace.Gravity * hum.JumpHeight)
        end
        local v = root.AssemblyLinearVelocity
        if v.Y < up then
            root.AssemblyLinearVelocity = Vector3.new(v.X, up, v.Z)
        end
    end)
end

--------------------------------------------------
-- หน้าหลัก (คอลัมน์ขวา) : บิน
--  - ทิศบิน = ทิศที่กล้องหัน x ทิศที่ดันจอยเดิน (ดันหน้า = บินไปทางที่กล้องมอง รวมก้ม/เงย, ดันข้าง = เลื่อนข้าง)
--  - กดปุ่มกระโดดค้าง (หรือ Space) = พุ่งขึ้น / Ctrl ซ้าย = ลง / ปล่อยจอยแล้วลอยนิ่ง
--  - เลื่อนตัวด้วย CFrame ทุกเฟรม ตั้งความเร็วฟิสิกส์เป็น 0 ไม่ให้แรงโน้มถ่วงดึง
--  - เปิด PlatformStand ระหว่างบิน ปิดสวิตช์แล้วคืนให้เอง
--------------------------------------------------
do
    local FlyBox = Tabs.Legit:AddRightGroupbox("บิน")
    FlyBox:AddToggle("FlyMode", {
        Text = "บิน",
        Default = false,
        Tooltip = "บินไปตามทิศที่กล้องหันและจอยเดิน (ดันจอยไปข้างหน้าแล้วเงยกล้องขึ้น = บินขึ้น) กดปุ่มกระโดดค้างเพื่อพุ่งขึ้น",
    })
    -- ช่องพิมพ์ตัวเลขเอง (ไม่ใช้แถบเลื่อน) ช่วง 1-1000 มีผลทันทีที่พิมพ์
    FlyBox:AddInput("FlySpeedValue", {
        Default = "60",
        Numeric = true,
        Finished = false,
        Text = "ความเร็วบิน (พิมพ์ 1-1000)",
        Placeholder = "พิมพ์ตัวเลข 1-1000",
        Tooltip = "หน่วยเป็น studs ต่อวินาที เกิน 1000 จะถูกจำกัดที่ 1000 ถ้าบินเร็วแล้วโดนดึงกลับให้ลดลง",
    })

    local lastValid = 60
    local flyingHum

    local function flySpeedValue()
        local n = tonumber(Options.FlySpeedValue and Options.FlySpeedValue.Value)
        if n then lastValid = math.clamp(n, 1, 1000) end
        return lastValid
    end

    local function stopFlying()
        if flyingHum and flyingHum.Parent then
            flyingHum.PlatformStand = false
        end
        flyingHum = nil
    end

    connect(RunService.Heartbeat, function(dt)
        dt = math.min(dt, 0.1)

        local char = LocalPlayer.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local hum  = char and char:FindFirstChildOfClass("Humanoid")

        local active = Toggles.FlyMode.Value
            and root and hum and hum.Health > 0
            and not LocalPlayer:GetAttribute("Downed")
            and not LocalPlayer:GetAttribute("IsTrapped")
            and not LocalPlayer:GetAttribute("HeldByPlayer")

        if not active then
            if flyingHum then stopFlying() end
            return
        end

        if flyingHum ~= hum then
            if flyingHum then stopFlying() end     -- ตัวละครใหม่ (รีสปอน)
            flyingHum = hum
        end
        hum.PlatformStand = true

        local cam = workspace.CurrentCamera
        local look = cam.CFrame.LookVector
        local right = cam.CFrame.RightVector
        local dir = Vector3.zero

        local md = hum.MoveDirection
        if md.Magnitude > 0.05 then
            local flatLook = Vector3.new(look.X, 0, look.Z)
            local flatRight = Vector3.new(right.X, 0, right.Z)
            if flatLook.Magnitude > 0.01 and flatRight.Magnitude > 0.01 then
                local fwd  = md:Dot(flatLook.Unit)
                local side = md:Dot(flatRight.Unit)
                dir = look * fwd + right * side
            end
        end

        if hum.Jump or UserInputService:IsKeyDown(Enum.KeyCode.Space) then
            dir += Vector3.new(0, 1, 0)
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
            dir -= Vector3.new(0, 1, 0)
        end

        if dir.Magnitude > 1 then dir = dir.Unit end

        local keepRot = root.CFrame - root.CFrame.Position
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
        if dir.Magnitude > 0.01 then
            root.CFrame = CFrame.new(root.Position + dir * flySpeedValue() * dt) * keepRot
        end
    end)

    table.insert(cleanups, stopFlying)
end

--------------------------------------------------
-- มองบทบาทผู้เล่น (ฟังก์ชันของแท็บ ESP)
--------------------------------------------------
do
    local COLOR_SURVIVOR = Color3.fromRGB(0, 110, 255)
    local COLOR_KILLER   = Color3.fromRGB(255, 40, 40)
    local COLOR_DOWNED   = Color3.fromRGB(255, 220, 0)

    local folder
    local highlights = {}   -- [Player] = Highlight
    local acc = 0

    local function getFolder()
        if folder and folder.Parent then return folder end
        local f = Instance.new("Folder")
        f.Name = "DragonRoleESP"
        local ok = pcall(function()
            f.Parent = (gethui and gethui()) or game:GetService("CoreGui")
        end)
        if not ok or not f.Parent then
            f.Parent = LocalPlayer:WaitForChild("PlayerGui")
        end
        folder = f
        return f
    end

    local function dropOne(p)
        local h = highlights[p]
        highlights[p] = nil
        if h then pcall(function() h:Destroy() end) end
    end

    local function clearAll()
        for p in pairs(highlights) do dropOne(p) end
        if folder then
            pcall(function() folder:Destroy() end)
            folder = nil
        end
    end

    local function roleColor(p)
        local team = p:GetAttribute("TeamID") or (p.Team and p.Team.Name)
        if team == "Killer" then return COLOR_KILLER end
        if team == "Survivor" then
            if p:GetAttribute("Downed") then return COLOR_DOWNED end
            return COLOR_SURVIVOR
        end
        return nil   -- ล็อบบี้/ผู้ชม/อื่นๆ ไม่ไฮไลท์
    end

    connect(RunService.Heartbeat, function(dt)
        acc += dt
        if acc < 0.2 then return end
        acc = 0

        if not Toggles.RoleESP.Value then
            if next(highlights) or folder then clearAll() end
            return
        end

        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer then
                local char = p.Character
                local color = char and char.Parent and roleColor(p)
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                if color and hum and hum.Health > 0 then
                    local h = highlights[p]
                    if not h or not h.Parent then
                        h = Instance.new("Highlight")
                        h.Name = "RoleESP"
                        h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                        h.FillTransparency = 0.5
                        h.OutlineTransparency = 0
                        h.Parent = getFolder()
                        highlights[p] = h
                    end
                    if h.Adornee ~= char then h.Adornee = char end
                    if h.FillColor ~= color then
                        h.FillColor = color
                        h.OutlineColor = color
                    end
                else
                    dropOne(p)
                end
            end
        end
        -- ผู้เล่นที่ออกจากเกมไปแล้ว
        for p in pairs(highlights) do
            if not p.Parent then dropOne(p) end
        end
    end)

    table.insert(cleanups, clearAll)
end

--------------------------------------------------
-- แท็บ เทเลพอร์ต : วาปเก็บของ
--  - ของในเกมคือโมเดลแท็ก "Loot" ที่มีพาร์ท "Border" (เกมนับว่าเก็บเมื่อตัวละครแตะ Border)
--  - วาปไปที่ Border ของชิ้นที่ใกล้ที่สุดทีละชิ้น แล้วไปชิ้นถัดไปทันที
--  - ความเร็ว 1-1000 = จำนวนครั้งที่วาปต่อวินาที (พิมพ์ตัวเลขเอง)
--  - ชิ้นที่วาปไปแล้วแต่ยังเก็บไม่ติด จะเว้น 1.5 วิแล้วค่อยลองใหม่
--  - ใช้ได้เฉพาะตอนเป็นผู้รอดชีวิต ไม่วาปตอนล้ม/ติดกับดัก/โดนอุ้ม
--------------------------------------------------
do
    local CollectionService = game:GetService("CollectionService")
    local LootBox = Tabs.Teleport:AddLeftGroupbox("วาปเก็บของ")
    LootBox:AddToggle("TPLoot", {
        Text = "วาปเก็บของ",
        Default = false,
        Tooltip = "วาปไปเก็บของ/ไอเท็มในด่านทีละชิ้นจนหมด ใช้ตอนเป็นผู้รอดชีวิต",
    })
    LootBox:AddInput("TPLootSpeed", {
        Default = "5",
        Numeric = true,
        Finished = false,
        Text = "ความเร็วการวาป (1-1000)",
        Placeholder = "พิมพ์ 1-1000 (ครั้งต่อวินาที)",
        Tooltip = "จำนวนชิ้นที่วาปไปเก็บต่อวินาที ยิ่งสูงยิ่งเร็ว ถ้าโดนเซิร์ฟเวอร์ดึงกลับให้ลดลง",
    })

    local function getSpeed()
        local n = tonumber(Options.TPLootSpeed.Value) or 5
        return math.clamp(n, 1, 1000)
    end

    local skip = {}   -- [Border] = เวลาที่ลองใหม่ได้
    local function pickTarget(root)
        local best, bestDist
        for _, loot in ipairs(CollectionService:GetTagged("Loot")) do
            if loot:IsA("Model") and loot:IsDescendantOf(workspace)
                and not loot:GetAttribute("CollectedLocally") then
                local border = loot:FindFirstChild("Border")
                if border and border:IsA("BasePart") and (skip[border] or 0) <= os.clock() then
                    local d = (border.Position - root.Position).Magnitude
                    if not bestDist or d < bestDist then best, bestDist = border, d end
                end
            end
        end
        return best
    end

    local running, token = false, 0
    local function start()
        token += 1
        local my = token
        if running then return end
        running = true
        task.spawn(function()
            local emptyNoted = false
            while Toggles.TPLoot.Value and my == token do
                local char = LocalPlayer.Character
                local root = char and char:FindFirstChild("HumanoidRootPart")
                local hum  = char and char:FindFirstChildOfClass("Humanoid")
                local ok = root and hum and hum.Health > 0
                    and (LocalPlayer:GetAttribute("TeamID") ~= "Killer")
                    and not LocalPlayer:GetAttribute("Downed")
                    and not LocalPlayer:GetAttribute("IsTrapped")
                    and not LocalPlayer:GetAttribute("HeldByPlayer")
                local waitT = 0.3
                if ok then
                    local b = pickTarget(root)
                    if b then
                        emptyNoted = false
                        skip[b] = os.clock() + 1.5
                        root.AssemblyLinearVelocity = Vector3.zero
                        local cf = CFrame.new(b.Position) * (root.CFrame - root.CFrame.Position)
                        pcall(function() char:PivotTo(cf) end)
                        root.CFrame = cf
                        if firetouchinterest then
                            pcall(function()
                                firetouchinterest(root, b, 0)
                                firetouchinterest(root, b, 1)
                            end)
                        end
                        waitT = 1 / getSpeed()
                    elseif not emptyNoted then
                        emptyNoted = true
                        pcall(function() Library:Notify("ไม่มีของให้เก็บแล้ว (จะคอยเช็กต่อ)", 3) end)
                    end
                end
                task.wait(waitT)
            end
            if my == token then running = false end
        end)
    end

    Toggles.TPLoot:OnChanged(function()
        if Toggles.TPLoot.Value then
            start()
        else
            token += 1
            running = false
        end
    end)

    table.insert(cleanups, function() token += 1 running = false end)
end

--------------------------------------------------
-- แท็บ เทเลพอร์ต (คอลัมน์ขวา) : วาปเพื่อชนะ
--  - ติ๊กค้างไว้ พอประตูทางออกเปิด (attribute "Open") จะวาปไปที่พาร์ท Trigger ของประตูเพื่อหนีออกจากแมพ
--  - เลือกประตูที่เปิดอยู่และไกลนักฆ่าที่สุด (ไม่มีนักฆ่า = ประตูที่ใกล้ตัวเรา)
--  - ใช้ได้เฉพาะตอนเป็นผู้รอดชีวิต
--------------------------------------------------
do
    local CollectionService = game:GetService("CollectionService")
    local WinBox = Tabs.Teleport:AddRightGroupbox("วาปเพื่อชนะ")
    WinBox:AddToggle("TPWin", {
        Text = "วาปเพื่อชนะ",
        Default = false,
        Tooltip = "ติ๊กค้างไว้ พอประตูทางออกเปิดจะวาปออกจากแมพทันที (ถ้าเปิดอยู่แล้วตอนติ๊กก็ออกเลย) ใช้ตอนเป็นผู้รอดชีวิต",
    })
    WinBox:AddToggle("TPDoorFront", {
        Text = "วาปไปหน้าประตู",
        Default = false,
        Tooltip = "วาปไปยืนหน้าประตูทางออกที่ไกลนักฆ่าที่สุด (ไม่เข้าประตู) ติ๊กครั้งเดียววาปครั้งเดียวแล้วสวิตช์ปิดเอง",
    })

    local function note(msg) pcall(function() Library:Notify(msg, 4) end) end
    local function myRoot()
        local c = LocalPlayer.Character
        local h = c and c:FindFirstChildOfClass("Humanoid")
        local r = c and c:FindFirstChild("HumanoidRootPart")
        if r and h and h.Health > 0 then return r end
    end
    local function isKiller(p)
        return (p:GetAttribute("TeamID") or (p.Team and p.Team.Name)) == "Killer"
    end
    local function killerPositions()
        local list = {}
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer and isKiller(p) then
                local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
                if r then table.insert(list, r.Position) end
            end
        end
        return list
    end
    local function bestOpenTrigger(me)
        local killers = killerPositions()
        local best, bestScore
        for _, m in ipairs(CollectionService:GetTagged("Exit")) do
            if m:GetAttribute("Open") then
                local t = m:FindFirstChild("Trigger", true)
                if t and t:IsA("BasePart") then
                    local score
                    if #killers > 0 then
                        score = math.huge
                        for _, kp in ipairs(killers) do score = math.min(score, (kp - t.Position).Magnitude) end
                    else
                        score = -(me.Position - t.Position).Magnitude
                    end
                    if not bestScore or score > bestScore then best, bestScore = t, score end
                end
            end
        end
        return best
    end
    local function escapeNow(trigger)
        for _ = 1, 20 do
            local r = myRoot()
            if not r or LocalPlayer:GetAttribute("Escaped") then return end
            r.AssemblyLinearVelocity = Vector3.zero
            r.AssemblyAngularVelocity = Vector3.zero
            local cf = CFrame.new(trigger.Position) * (r.CFrame - r.CFrame.Position)
            pcall(function() r.Parent:PivotTo(cf) end)
            r.CFrame = cf
            if firetouchinterest then
                pcall(function() firetouchinterest(r, trigger, 0) end)
                pcall(function() firetouchinterest(r, trigger, 1) end)
            end
            RunService.Heartbeat:Wait()
        end
    end

    -- วาปไปหน้าประตู (เขียนใหม่ ทำงานแบบในวิดีโอ: กดแล้วไปยืนอยู่หน้าประตูทางออกเลย ไม่เข้าประตู)
    --  - ประตูทางออก = โมเดลแท็ก "Exit" ที่มีพาร์ท "Trigger" (พาร์ทที่แตะแล้วหนีออก ห้ามเหยียบ)
    --  - เลือกประตูที่ไกลนักฆ่าที่สุด (ไม่มีนักฆ่า = ประตูที่ใกล้ตัวเรา) ไม่สนว่าเปิดหรือยัง
    --  - จุดยืน = ห่างขอบ Trigger ออกมา 6 studs ในทิศที่โล่ง (ลอง 4 ทิศรอบ Trigger เช็กพื้น + กำแพงกั้น)
    --    แล้วหันหน้าเข้าหาประตู
    --  - ติ๊กครั้งเดียววาปครั้งเดียว สวิตช์ปิดเอง  ถ้าเกมดึงตัวกลับ (ช่วงนับถอยหลัง) จะรอแล้วลองใหม่
    local FRONT_GAP = 6

    local function doorList()
        local list = {}
        for _, m in ipairs(CollectionService:GetTagged("Exit")) do
            if m:IsDescendantOf(workspace) then
                local t = m:FindFirstChild("Trigger", true)
                if t and t:IsA("BasePart") then table.insert(list, { model = m, trig = t }) end
            end
        end
        return list
    end

    local function pickDoor(me)
        local killers = killerPositions()
        local best, bestScore
        for _, d in ipairs(doorList()) do
            local score
            if #killers > 0 then
                score = math.huge
                for _, kp in ipairs(killers) do score = math.min(score, (kp - d.trig.Position).Magnitude) end
            else
                score = -(me.Position - d.trig.Position).Magnitude
            end
            if not bestScore or score > bestScore then best, bestScore = d, score end
        end
        return best
    end

    -- จุดยืนหน้าประตู: เลือกทิศที่มีพื้นรองรับ ไม่มีกำแพงกั้นระหว่างประตูกับจุดยืน และใกล้ตัวเราที่สุด
    local function frontCFrame(d, me)
        local t = d.trig
        local cf, size = t.CFrame, t.Size
        local filter = { d.model }
        for _, p in ipairs(Players:GetPlayers()) do
            if p.Character then table.insert(filter, p.Character) end
        end
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = filter

        local best, bestScore
        for _, v in ipairs({ cf.LookVector, -cf.LookVector, cf.RightVector, -cf.RightVector }) do
            local dir = Vector3.new(v.X, 0, v.Z)
            if dir.Magnitude > 0.01 then
                dir = dir.Unit
                local half = (math.abs(dir:Dot(cf.RightVector)) * size.X
                    + math.abs(dir:Dot(cf.UpVector)) * size.Y
                    + math.abs(dir:Dot(cf.LookVector)) * size.Z) / 2
                local xz = Vector3.new(t.Position.X, 0, t.Position.Z) + dir * (math.max(half, 3) + FRONT_GAP)
                -- ระดับพื้นหน้าประตู = ขอบล่างของ Trigger
                -- (เดิมยิงเรย์ลงจากสูงกว่า Trigger 25 studs จึงไปโดนหลังคา/ชั้นบน แล้วพาไปยืนข้างบนประตู)
                -- ตอนนี้ยิงจากสูงกว่าพื้นหน้าประตูแค่ 6 studs และรับเฉพาะพื้นที่ระดับเดียวกับประตู (±8 studs)
                local baseY = t.Position.Y - math.min(size.Y / 2, 8)
                local g = workspace:Raycast(Vector3.new(xz.X, baseY + 6, xz.Z), Vector3.new(0, -40, 0), params)
                if g and math.abs(g.Position.Y - baseY) > 8 then g = nil end
                if g then
                    local stand = Vector3.new(xz.X, g.Position.Y + 3.5, xz.Z)
                    local from = Vector3.new(t.Position.X, g.Position.Y + 3, t.Position.Z)
                    local wall = workspace:Raycast(from, Vector3.new(stand.X - from.X, 0, stand.Z - from.Z), params)
                    local ahead = workspace:Raycast(stand, dir * 5, params)
                    local score = (wall and -1000 or 0) + (ahead and -200 or 0) - (me - stand).Magnitude * 0.01
                    if not bestScore or score > bestScore then
                        best = CFrame.lookAt(stand, Vector3.new(t.Position.X, stand.Y, t.Position.Z))
                        bestScore = score
                    end
                end
            end
        end
        if not best then
            -- ไม่เจอพื้นรองรับทุกด้าน: ยืนที่ระดับพื้นหน้าประตู ด้านที่ไม่มีกำแพงกั้น (ไม่ปล่อยให้ไปอยู่ข้างบน)
            local baseY = t.Position.Y - math.min(size.Y / 2, 8)
            for _, v in ipairs({ cf.LookVector, -cf.LookVector, cf.RightVector, -cf.RightVector }) do
                local dir = Vector3.new(v.X, 0, v.Z)
                if dir.Magnitude > 0.01 then
                    dir = dir.Unit
                    local stand = Vector3.new(t.Position.X, baseY + 3.5, t.Position.Z) + dir * (4 + FRONT_GAP)
                    local from = Vector3.new(t.Position.X, baseY + 3, t.Position.Z)
                    local wall = workspace:Raycast(from, Vector3.new(stand.X - from.X, 0, stand.Z - from.Z), params)
                    if not wall then
                        best = CFrame.lookAt(stand, Vector3.new(t.Position.X, stand.Y, t.Position.Z))
                        break
                    end
                end
            end
        end
        return best
    end

    -- กดแล้ววาปทันที (ไม่มีข้อความแจ้งเตือน) แล้วสวิตช์ปิดเอง
    -- ถ้าเกมดึงตัวกลับ (ช่วงนับถอยหลัง) จะวาปซ้ำเงียบ ๆ สูงสุด 5 ครั้ง
    local frontToken = 0
    Toggles.TPDoorFront:OnChanged(function()
        frontToken += 1
        local my = frontToken
        if not Toggles.TPDoorFront.Value then return end
        task.spawn(function()
            local tries = 0
            while Toggles.TPDoorFront.Value and my == frontToken do
                if isKiller(LocalPlayer) then break end
                local root = myRoot()
                local d = root and pickDoor(root)
                local cf = d and frontCFrame(d, root.Position)
                if cf then
                    root.AssemblyLinearVelocity = Vector3.zero
                    root.AssemblyAngularVelocity = Vector3.zero
                    pcall(function() LocalPlayer.Character:PivotTo(cf) end)
                    task.wait(0.5)
                    local r2 = myRoot()
                    if r2 and (r2.Position - cf.Position).Magnitude < 15 then break end
                    tries += 1
                    if tries >= 5 then break end
                else
                    task.wait(0.2)
                    tries += 1
                    if tries >= 25 then break end   -- ไม่พบประตู (รอโหลดได้ ~5 วิ)
                end
            end
            if my == frontToken then
                pcall(function() Toggles.TPDoorFront:SetValue(false) end)
            end
        end)
    end)

    local token = 0
    Toggles.TPWin:OnChanged(function()
        token += 1
        local my = token
        if not Toggles.TPWin.Value then return end
        task.spawn(function()
            local waited = false
            while Toggles.TPWin.Value and my == token do
                local r = myRoot()
                if r and not isKiller(LocalPlayer) and not LocalPlayer:GetAttribute("Escaped") then
                    local t = bestOpenTrigger(r)
                    if t then
                        note("ประตูเปิดแล้ว วาปออก")
                        escapeNow(t)
                        waited = false
                        task.wait(1)
                    elseif not waited then
                        waited = true
                        note("รอประตูทางออกเปิด...")
                    end
                end
                task.wait(0.3)
            end
        end)
    end)

    table.insert(cleanups, function()
        token += 1
        frontToken += 1
    end)
end

--------------------------------------------------
-- แท็บ การตั้งค่า (คอลัมน์ขวา) : สี UI / สีเคอร์เซอร์เมาส์
--  - ช่องเลือกสีเลือกได้ทุกสี (ลากเลือกโทนสี/ความเข้ม) + สวิตช์สีสายรุ้ง (วนสีตลอด)
--  - สีของ UI = สีหลักของเมนู (เส้นฟ้า, ช่องติ๊ก ฯลฯ)  สีพื้นหลัง = พื้นเมนู
--  - สีเคอร์เซอร์แยกจากสี UI (ต้องแพตช์ซอร์ส Linoria ตอนโหลดสำเร็จ ถ้าแพตช์ไม่ติด เคอร์เซอร์จะตามสี UI แทน)
--------------------------------------------------
do
    local ColorBox = Tabs.Settings:AddRightGroupbox("สี UI / เคอร์เซอร์")
    local baseAccent, baseMain = Library.AccentColor, Library.MainColor

    ColorBox:AddLabel("สีของ UI (เลือกได้ทุกสี)"):AddColorPicker("UIAccentColor", { Default = baseAccent, Title = "สีของ UI" })
    ColorBox:AddToggle("UIRainbow", { Text = "สีของ UI : สายรุ้ง", Default = false })
    ColorBox:AddLabel("สีพื้นหลัง UI"):AddColorPicker("UIBackColor", { Default = baseMain, Title = "สีพื้นหลัง UI" })
    ColorBox:AddLabel("สีเคอร์เซอร์เมาส์"):AddColorPicker("CursorColor", { Default = baseAccent, Title = "สีเคอร์เซอร์เมาส์" })
    ColorBox:AddToggle("CursorRainbow", { Text = "เคอร์เซอร์ : สายรุ้ง", Default = false })
    ColorBox:AddInput("RainbowSpeed", {
        Default = "20",
        Numeric = true,
        Finished = false,
        Text = "ความเร็วสายรุ้ง (1-100)",
        Placeholder = "พิมพ์ 1-100",
    })

    local function setAccent(c)
        Library.AccentColor = c
        pcall(function() Library.AccentColorDark = Library:GetDarkerColor(c) end)
    end
    local function refresh()
        pcall(function() Library:UpdateColorsUsingRegistry() end)
    end
    local function speed()
        return math.clamp(tonumber(Options.RainbowSpeed.Value) or 20, 1, 100)
    end

    local function applyUI()
        if not Toggles.UIRainbow.Value then setAccent(Options.UIAccentColor.Value) end
        local m = Options.UIBackColor.Value
        Library.MainColor = m
        Library.BackgroundColor = Color3.new(m.R * 0.72, m.G * 0.72, m.B * 0.72)
        refresh()
    end
    Options.UIAccentColor:OnChanged(applyUI)
    Options.UIBackColor:OnChanged(applyUI)
    Toggles.UIRainbow:OnChanged(applyUI)

    local ready, warned = false, false
    local function applyCursor()
        if not Toggles.CursorRainbow.Value then env.__DragonCursorColor = Options.CursorColor.Value end
        if ready and not warned and env.__DragonCursorPatched == false then
            warned = true
            pcall(function() Library:Notify("เปลี่ยนสีเคอร์เซอร์แยกไม่ได้ในเวอร์ชันนี้ เคอร์เซอร์จะตามสี UI แทน", 5) end)
        end
    end
    Options.CursorColor:OnChanged(applyCursor)
    Toggles.CursorRainbow:OnChanged(applyCursor)
    ready = true

    local acc = 0
    connect(RunService.RenderStepped, function(dt)
        local ui, cur = Toggles.UIRainbow.Value, Toggles.CursorRainbow.Value
        if not ui and not cur then return end
        local col = Color3.fromHSV((os.clock() * speed() * 0.01) % 1, 1, 1)
        if cur then env.__DragonCursorColor = col end
        if ui then
            acc += dt
            if acc >= 0.08 then
                acc = 0
                setAccent(col)
                refresh()
            end
        end
    end)

    ColorBox:AddButton({
        Text = "รีเซ็ตสี",
        Func = function()
            Toggles.UIRainbow:SetValue(false)
            Toggles.CursorRainbow:SetValue(false)
            pcall(function() Options.UIAccentColor:SetValueRGB(baseAccent) end)
            pcall(function() Options.UIBackColor:SetValueRGB(baseMain) end)
            pcall(function() Options.CursorColor:SetValueRGB(baseAccent) end)
        end,
    })

    table.insert(cleanups, function() env.__DragonCursorColor = nil end)
end

--------------------------------------------------
-- แท็บ ESP (คอลัมน์ขวา) : ลบหมอก
--  - ลบหมอกถาวรตราบที่สวิตช์เปิดอยู่ (เปิดไว้ตั้งแต่เริ่ม): ดันระยะหมอกให้ไกลสุด และปิดชั้นหมอกของ
--    Atmosphere ทุกอัน (Density/Haze = 0)
--  - เกมตั้งหมอกกลับมาเมื่อไหร่ก็ตาม (เริ่มรอบ/เปลี่ยนฉาก/เพิ่ม Atmosphere ใหม่) จะถูกลบซ้ำทันที
--    ผ่านสัญญาณเปลี่ยนค่า + ตรวจซ้ำทุก 0.25 วิ
--  - ปิดสวิตช์ = คืนค่าเดิมของเกม
--------------------------------------------------
do
    local FogBox = Tabs.ESP:AddRightGroupbox("ลบหมอก")
    FogBox:AddToggle("NoFog", {
        Text = "ลบหมอก",
        Default = true,
        Tooltip = "ลบหมอกถาวร เกมตั้งกลับมากี่ครั้งก็ลบซ้ำทันที (ปิดสวิตช์ = คืนหมอกเดิม)",
    })

    local FOG_START, FOG_END = 8e8, 9e8
    local origFog                      -- { start, finish }
    local origAtmo = setmetatable({}, { __mode = "k" })   -- [Atmosphere] = { Density, Haze }
    local watched = setmetatable({}, { __mode = "k" })    -- Atmosphere ที่ผูกสัญญาณแล้ว
    local conns = {}

    local function clearAtmo(a)
        if origAtmo[a] == nil then origAtmo[a] = { Density = a.Density, Haze = a.Haze } end
        if a.Density ~= 0 then a.Density = 0 end
        if a.Haze ~= 0 then a.Haze = 0 end
    end

    local function apply()
        if not Toggles.NoFog.Value then return end
        if not origFog then origFog = { Lighting.FogStart, Lighting.FogEnd } end
        if Lighting.FogEnd ~= FOG_END then Lighting.FogEnd = FOG_END end
        if Lighting.FogStart ~= FOG_START then Lighting.FogStart = FOG_START end
        for _, c in ipairs(Lighting:GetChildren()) do
            if c:IsA("Atmosphere") then
                clearAtmo(c)
                if not watched[c] then
                    watched[c] = true
                    table.insert(conns, c:GetPropertyChangedSignal("Density"):Connect(apply))
                    table.insert(conns, c:GetPropertyChangedSignal("Haze"):Connect(apply))
                end
            end
        end
    end

    local function restore()
        if origFog then
            Lighting.FogStart, Lighting.FogEnd = origFog[1], origFog[2]
            origFog = nil
        end
        for a, o in pairs(origAtmo) do
            if a and a.Parent then a.Density, a.Haze = o.Density, o.Haze end
            origAtmo[a] = nil
        end
    end

    table.insert(conns, Lighting:GetPropertyChangedSignal("FogEnd"):Connect(apply))
    table.insert(conns, Lighting:GetPropertyChangedSignal("FogStart"):Connect(apply))
    table.insert(conns, Lighting.ChildAdded:Connect(function() task.defer(apply) end))

    local acc = 0
    table.insert(conns, RunService.Heartbeat:Connect(function(dt)
        acc += dt
        if acc < 0.25 then return end
        acc = 0
        apply()
    end))

    Toggles.NoFog:OnChanged(function()
        if Toggles.NoFog.Value then apply() else restore() end
    end)
    apply()   -- เปิดไว้ตั้งแต่เริ่ม

    table.insert(cleanups, function()
        for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
        restore()
    end)
end

--------------------------------------------------
-- แท็บ ESP (คอลัมน์ขวา) : แสงสว่าง
--  - เพิ่มแสงในแมพ ปรับระดับได้ด้วยการพิมพ์ 0-10 (มีผลทันทีที่พิมพ์ ไม่ต้องกดตกลง)
--  - ระดับแสง = เพิ่ม Brightness + ทำให้แสงรอบตัว (Ambient/OutdoorAmbient) ขาวขึ้นตามสัดส่วน
--    + เปิดรับแสง (ExposureCompensation) เล็กน้อย  10 = สว่างเต็มที่ เห็นชัดทุกมุม
--  - เกมตั้งแสงกลับ จะถูกตั้งทับทันที  ปิดสวิตช์ = คืนค่าเดิม
--------------------------------------------------
do
    local BrightBox = Tabs.ESP:AddRightGroupbox("แสงสว่าง")
    BrightBox:AddToggle("Bright", {
        Text = "แสงสว่าง",
        Default = false,
        Tooltip = "เพิ่มแสงสว่างในแมพ ปรับระดับด้านล่าง",
    })
    BrightBox:AddInput("BrightLevel", {
        Default = "5",
        Numeric = true,
        Finished = false,
        Text = "ระดับแสง (0-10)",
        Placeholder = "พิมพ์ 0-10 (มีผลทันที)",
    })

    local orig        -- ค่าเดิมของเกม (จดตอนเปิดครั้งแรก)
    local WHITE = Color3.new(1, 1, 1)
    local conns = {}

    local function level()
        return math.clamp(tonumber(Options.BrightLevel.Value) or 5, 0, 10)
    end

    local function apply()
        if not Toggles.Bright.Value then return end
        if not orig then
            orig = {
                Brightness = Lighting.Brightness,
                Ambient = Lighting.Ambient,
                OutdoorAmbient = Lighting.OutdoorAmbient,
                Exposure = Lighting.ExposureCompensation,
            }
        end
        local L = level()
        local t = L / 10
        local want = {
            Brightness = orig.Brightness + L,
            Ambient = orig.Ambient:Lerp(WHITE, t),
            OutdoorAmbient = orig.OutdoorAmbient:Lerp(WHITE, t),
            ExposureCompensation = orig.Exposure + t * 1.5,
        }
        for prop, v in pairs(want) do
            if Lighting[prop] ~= v then Lighting[prop] = v end
        end
    end

    local function restore()
        if orig then
            Lighting.Brightness = orig.Brightness
            Lighting.Ambient = orig.Ambient
            Lighting.OutdoorAmbient = orig.OutdoorAmbient
            Lighting.ExposureCompensation = orig.Exposure
            orig = nil
        end
    end

    for _, prop in ipairs({ "Brightness", "Ambient", "OutdoorAmbient", "ExposureCompensation" }) do
        table.insert(conns, Lighting:GetPropertyChangedSignal(prop):Connect(apply))
    end

    local acc = 0
    table.insert(conns, RunService.Heartbeat:Connect(function(dt)
        acc += dt
        if acc < 0.25 then return end
        acc = 0
        apply()
    end))

    Toggles.Bright:OnChanged(function()
        if Toggles.Bright.Value then apply() else restore() end
    end)
    Options.BrightLevel:OnChanged(apply)

    table.insert(cleanups, function()
        for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
        restore()
    end)
end

--------------------------------------------------
-- แท็บ ESP (คอลัมน์ขวา) : ลบจอแดง
--  - เกมทำให้หน้าจอเป็นสีแดงเวลานักฆ่าเข้าใกล้ ผ่าน ColorCorrectionEffect ชื่อ "ScreenTint" ใน Lighting
--    (ปรับ TintColor ทุกเฟรม) เราบังคับ TintColor ให้เป็นสีขาว (= ไม่ย้อมสี) หลังเกมตั้งค่าทุกเฟรม
--  - มีผลเฉพาะฝั่งเครื่องเรา  ปิดสวิตช์ = เกมกลับมาย้อมจอแดงตามเดิม
--------------------------------------------------
do
    local RedBox = Tabs.ESP:AddRightGroupbox("ลบจอแดง")
    RedBox:AddToggle("NoRedScreen", {
        Text = "ลบจอแดง",
        Default = false,
        Tooltip = "ไม่ให้หน้าจอเป็นสีแดงเวลานักฆ่าเข้าใกล้ (เห็นฉากปกติ)",
    })

    local WHITE = Color3.new(1, 1, 1)
    local function fix()
        if not Toggles.NoRedScreen.Value then return end
        local st = Lighting:FindFirstChild("ScreenTint")
        if st and st:IsA("ColorCorrectionEffect") and st.TintColor ~= WHITE then
            st.TintColor = WHITE
        end
    end

    local conns = {}
    local watched
    local function watch()
        local st = Lighting:FindFirstChild("ScreenTint")
        if st and st ~= watched then
            watched = st
            table.insert(conns, st:GetPropertyChangedSignal("TintColor"):Connect(fix))
        end
    end
    table.insert(conns, Lighting.ChildAdded:Connect(function() watch() fix() end))
    watch()

    -- ทำงานหลังสคริปต์ของเกมทุกเฟรม (ลำดับท้ายสุดก่อนวาดภาพ)
    local ok = pcall(function()
        RunService:BindToRenderStep("DragonNoRedScreen", 2000, function() watch() fix() end)
    end)
    if not ok then
        table.insert(conns, RunService.RenderStepped:Connect(function() watch() fix() end))
    end

    Toggles.NoRedScreen:OnChanged(fix)

    table.insert(cleanups, function()
        pcall(function() RunService:UnbindFromRenderStep("DragonNoRedScreen") end)
        for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    end)
end

--------------------------------------------------
-- ขยายปุ่มติ๊ก/ตัวหนังสือในกล่องฟังก์ชัน ให้กดง่ายและอ่านง่ายขึ้น (ทำหลังสร้างทุกกล่องเสร็จ)
--  - ช่องติ๊ก 13px -> 22px (พื้นที่กดสูงขึ้นตาม) ตัวหนังสือ +2  แล้วคำนวณความสูงกล่องใหม่
--------------------------------------------------
do
    for _, g in ipairs(BigBoxes) do
        pcall(function()
            local c = g.Container
            if not c then return end
            for _, d in ipairs(c:GetDescendants()) do
                if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
                    d.TextSize = d.TextSize + 2
                end
            end
            for _, ch in ipairs(c:GetChildren()) do
                if ch:IsA("Frame") and ch.Size == UDim2.new(0, 13, 0, 13) then
                    ch.Size = UDim2.new(0, 22, 0, 22)
                    for _, t in ipairs(ch:GetDescendants()) do
                        if t:IsA("TextLabel") then t.TextSize = 18 end
                    end
                end
            end
            g:Resize()
        end)
    end
end

--------------------------------------------------
-- แตะ 3 นิ้ว 2 ครั้ง เพื่อเปิด/ปิดเมนู (มือถือ)
--   ต้องวาง 3 นิ้ว "พร้อมกัน" แล้วยกออกเร็ว ๆ ถึงจะนับ 1 ครั้ง
--   ใช้ได้ขณะเดิน: นิ้วที่ค้างจอยสติ๊กไม่นับ (แตะ 3 นิ้วใหม่ หรือ 2 นิ้วใหม่ + นิ้วเดิน)
--------------------------------------------------
local REQUIRED_FINGERS = 3
local REQUIRED_TAPS    = 2
local SIMUL_WINDOW     = 0.2   -- 3 นิ้วต้องลงจอห่างกันไม่เกินกี่วินาที
local MAX_HOLD         = 0.5   -- แตะค้างได้นานสุดกี่วินาที (นานกว่านี้ไม่นับ)
local TAP_GAP          = 1.0   -- แตะครั้งที่ 2 ต้องตามมาภายในกี่วินาที

local live = {}      -- นิ้วที่แตะจออยู่ตอนนี้ (รวมนิ้วที่ค้างจอยสติ๊ก)
local owner = {}     -- นิ้ว -> กลุ่มแตะที่นิ้วนั้นอยู่
local burst = nil    -- กลุ่มนิ้วที่ลงพร้อมกัน (ไม่นับนิ้วที่ค้างอยู่ก่อน เช่นนิ้วเดิน)
local tapCount, lastTap = 0, 0

local function liveCount()
    local n = 0
    for input in pairs(live) do
        if input.UserInputState == Enum.UserInputState.End
            or input.UserInputState == Enum.UserInputState.Cancel then
            live[input] = nil
        else
            n += 1
        end
    end
    return n
end

-- ครบเงื่อนไข: นิ้วใหม่ 3 นิ้ว หรือ นิ้วค้างอยู่ 1 (เช่นจอยสติ๊ก) + นิ้วใหม่ 2 นิ้ว
local function qualified(b)
    return b.new == REQUIRED_FINGERS or (b.held >= 1 and b.new == REQUIRED_FINGERS - 1)
end

connect(UserInputService.InputBegan, function(input)
    if input.UserInputType ~= Enum.UserInputType.Touch then return end
    local now = os.clock()
    local held = liveCount()          -- นิ้วที่ลงจออยู่ก่อนหน้านิ้วนี้
    live[input] = true

    if not burst or now - burst.start > SIMUL_WINDOW then
        burst = { start = now, held = held, new = 0, set = {}, left = 0 }
    end
    burst.new += 1
    burst.set[input] = true
    burst.left += 1
    owner[input] = burst

    -- แตะครั้งที่ 2: สั่งเปิด/ปิดเมนูทันทีที่นิ้วลงครบ ไม่รอยกนิ้ว
    if tapCount == 1 and not burst.fired and qualified(burst)
        and now - lastTap <= TAP_GAP then
        burst.fired = true
        tapCount = 0
        Library:Toggle()
    end
end)

connect(UserInputService.InputEnded, function(input)
    if input.UserInputType ~= Enum.UserInputType.Touch then return end
    live[input] = nil
    local b = owner[input]
    owner[input] = nil
    if not b then return end          -- นิ้วค้างจอยสติ๊กยกขึ้น ไม่เกี่ยว
    b.left -= 1
    if b.left > 0 then return end     -- รอให้นิ้วในกลุ่มยกครบก่อน

    local now = os.clock()
    if burst == b then burst = nil end
    if b.fired then return end

    if not (qualified(b) and (now - b.start) <= MAX_HOLD) then
        tapCount = 0
        return
    end

    if now - lastTap > TAP_GAP then tapCount = 0 end
    lastTap = now
    tapCount += 1

    if tapCount >= REQUIRED_TAPS then
        tapCount = 0
        Library:Toggle()
    end
end)

--------------------------------------------------
-- เก็บกวาดตอนปิดสคริปต์
--------------------------------------------------
Library:OnUnload(function()
    for _, c in ipairs(connections) do c:Disconnect() end
    for _, f in ipairs(cleanups) do pcall(f) end
end)
