-- Simple Procs: the flashing icon, and the "move / resize" mode.

local _, ns = ...

local Flash = {}
ns.Flash = Flash

-- Timeline of one flash, in seconds.
Flash.FADE_IN = 0.12   -- pops in, slightly oversized
Flash.BURST_END = 0.5  -- bright flash dies down
Flash.HOLD_END = 0.8   -- holds steady
Flash.DURATION = 2.6   -- slow fade finishes
Flash.MAX_ICONS = 4

local GLOW = "Interface\\SpellActivationOverlay\\IconAlert"
local GRIP = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-"

local active = {} -- icons on screen, oldest first
local pool = {}   -- icons ready for reuse
local anchor, driver
local moveMode = false

-- Returns alpha, scale and burst strength at time t, or nil when finished.
function Flash.Curve(t)
    if t < Flash.FADE_IN then
        local p = t / Flash.FADE_IN
        return p, 1.4 - 0.4 * p, 1
    elseif t < Flash.BURST_END then
        local p = (t - Flash.FADE_IN) / (Flash.BURST_END - Flash.FADE_IN)
        return 1, 1, 1 - p
    elseif t < Flash.HOLD_END then
        return 1, 1, 0
    elseif t < Flash.DURATION then
        local p = (t - Flash.HOLD_END) / (Flash.DURATION - Flash.HOLD_END)
        return 1 - p, 1, 0
    end
    return nil
end

local function CreateIcon()
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetFrameStrata("HIGH")

    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetAllPoints(frame)
    frame.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    -- A second copy of the icon, added on top, makes the bright flash.
    frame.burst = frame:CreateTexture(nil, "OVERLAY")
    frame.burst:SetAllPoints(frame)
    frame.burst:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    frame.burst:SetBlendMode("ADD")

    frame.ring = frame:CreateTexture(nil, "OVERLAY", nil, 1)
    frame.ring:SetTexture(GLOW)
    frame.ring:SetTexCoord(0.0078125, 0.5078125, 0.27734375, 0.52734375)
    frame.ring:SetBlendMode("ADD")
    frame.ring:SetPoint("CENTER", frame, "CENTER", 0, 0)

    frame:Hide()
    return frame
end

local function Draw(frame)
    local alpha, scale, burst = Flash.Curve(frame.time)
    if not alpha then
        return false
    end
    local size = ns.db.size * scale
    frame:SetSize(size, size)
    frame.ring:SetSize(size * 1.5, size * 1.5)
    frame:SetAlpha(alpha)
    frame.burst:SetAlpha(burst)
    return true
end

-- Several procs at once sit side by side, centred on the chosen spot.
local function Layout()
    local step = ns.db.size * 1.25
    for index, frame in ipairs(active) do
        local x = (index - (#active + 1) / 2) * step
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", anchor, "CENTER", x, 0)
    end
end

local function Release(index)
    local frame = table.remove(active, index)
    frame:Hide()
    frame.key = nil
    table.insert(pool, frame)
end

function Flash:Play(key, texture)
    local frame
    for _, candidate in ipairs(active) do
        if candidate.key == key then
            frame = candidate
            break
        end
    end
    if not frame then
        if #active >= self.MAX_ICONS then
            Release(1)
        end
        frame = table.remove(pool) or CreateIcon()
        frame.key = key
        table.insert(active, frame)
    end
    frame.time = 0
    frame.icon:SetTexture(texture)
    frame.burst:SetTexture(texture)
    Layout()
    Draw(frame)
    frame:Show()
    driver:Show()
end

function Flash:Update(elapsed)
    local removed = false
    for index = #active, 1, -1 do
        local frame = active[index]
        frame.time = frame.time + elapsed
        if not Draw(frame) then
            Release(index)
            removed = true
        end
    end
    if removed then
        Layout()
    end
    if #active == 0 then
        driver:Hide()
    end
end

function Flash:HideAll()
    while #active > 0 do
        Release(#active)
    end
    driver:Hide()
end

function Flash:ActiveCount()
    return #active
end

---------------------------------------------------------------------------
-- Move / resize mode
---------------------------------------------------------------------------

function Flash:ApplyPosition()
    anchor:ClearAllPoints()
    anchor:SetSize(ns.db.size, ns.db.size)
    anchor:SetPoint("CENTER", UIParent, "CENTER", ns.db.x, ns.db.y)
end

local function SavePosition()
    local x, y = anchor:GetCenter()
    local parentX, parentY = UIParent:GetCenter()
    if x and parentX then
        ns.db.x = x - parentX
        ns.db.y = y - parentY
    end
    ns.db.size = ns.Clamp(anchor:GetWidth(), ns.MIN_SIZE, ns.MAX_SIZE)
    Flash:ApplyPosition()
    Layout()
end

local function CursorPosition()
    local x, y = GetCursorPosition()
    local scale = anchor:GetEffectiveScale()
    return x / scale, y / scale
end

local drag -- state while moving or resizing

local function StopDragging()
    if not drag then
        return
    end
    if drag.mode == "move" then
        anchor:StopMovingOrSizing()
        anchor:SetUserPlaced(false)
    else
        anchor.grip:SetScript("OnUpdate", nil)
    end
    drag = nil
    SavePosition()
end

-- Keeps the icon square and its top-left corner still while resizing.
local function ResizeStep()
    if not drag then
        return
    end
    local x, y = CursorPosition()
    local right, down = x - drag.x, drag.y - y
    local change = math.abs(right) > math.abs(down) and right or down
    local size = ns.Clamp(drag.size + change, ns.MIN_SIZE, ns.MAX_SIZE)
    anchor:SetSize(size, size)
    anchor.sizeText:SetText(math.floor(size + 0.5) .. " px")
    ns.db.size = size
    Layout()
end

local function StartResizing(_, button)
    if button ~= "LeftButton" then
        return
    end
    local left, top = anchor:GetLeft(), anchor:GetTop()
    if not left then
        return
    end
    local x, y = CursorPosition()
    drag = { mode = "size", x = x, y = y, size = anchor:GetWidth() }
    anchor:ClearAllPoints()
    anchor:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    anchor.grip:SetScript("OnUpdate", ResizeStep)
end

-- A dark backing with a green outline, shown only in move mode.
local function AddBorder(frame)
    local backing = frame:CreateTexture(nil, "BACKGROUND")
    backing:SetAllPoints(frame)
    backing:SetColorTexture(0, 0, 0, 0.35)

    local edges = {
        { "TOPLEFT", "TOPRIGHT", "SetHeight" },
        { "BOTTOMLEFT", "BOTTOMRIGHT", "SetHeight" },
        { "TOPLEFT", "BOTTOMLEFT", "SetWidth" },
        { "TOPRIGHT", "BOTTOMRIGHT", "SetWidth" },
    }
    for _, edge in ipairs(edges) do
        local line = frame:CreateTexture(nil, "OVERLAY")
        line:SetColorTexture(0.2, 1, 0.2, 1)
        line:SetPoint(edge[1], frame, edge[1], 0, 0)
        line:SetPoint(edge[2], frame, edge[2], 0, 0)
        line[edge[3]](line, 2)
    end
end

function Flash:Init()
    anchor = CreateFrame("Frame", "SimpleProcsAnchor", UIParent)
    anchor:SetFrameStrata("FULLSCREEN_DIALOG")
    anchor:SetMovable(true)
    anchor:SetClampedToScreen(true)
    anchor:EnableMouse(false)
    anchor:RegisterForDrag("LeftButton")
    AddBorder(anchor)
    anchor:SetScript("OnDragStart", function(self)
        drag = { mode = "move" }
        self:StartMoving()
    end)
    anchor:SetScript("OnDragStop", StopDragging)

    anchor.preview = anchor:CreateTexture(nil, "ARTWORK")
    anchor.preview:SetPoint("TOPLEFT", anchor, "TOPLEFT", 2, -2)
    anchor.preview:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", -2, 2)
    anchor.preview:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    anchor.preview:SetAlpha(0.5)

    local help = anchor:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    help:SetPoint("BOTTOM", anchor, "TOP", 0, 6)
    help:SetText("Drag to move, corner to resize")

    anchor.sizeText = anchor:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    anchor.sizeText:SetPoint("TOP", anchor, "BOTTOM", 0, -4)

    local grip = CreateFrame("Button", nil, anchor)
    grip:SetSize(18, 18)
    grip:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", -1, 1)
    grip:SetNormalTexture(GRIP .. "Up")
    grip:SetHighlightTexture(GRIP .. "Highlight")
    grip:SetPushedTexture(GRIP .. "Down")
    grip:SetScript("OnMouseDown", StartResizing)
    grip:SetScript("OnMouseUp", StopDragging)
    anchor.grip = grip

    anchor:Hide()
    self:ApplyPosition()

    driver = CreateFrame("Frame")
    driver:Hide()
    driver:SetScript("OnUpdate", function(_, elapsed)
        Flash:Update(elapsed)
    end)
end

function Flash:SetMoveMode(on, previewTexture)
    on = on and true or false
    if not on then
        StopDragging()
    end
    moveMode = on
    if on then
        anchor.preview:SetTexture(previewTexture or ns.QUESTION_MARK)
        anchor.sizeText:SetText(math.floor(ns.db.size + 0.5) .. " px")
        self:ApplyPosition()
    end
    anchor:EnableMouse(on)
    anchor:SetShown(on)
end

function Flash:IsMoveMode()
    return moveMode
end
