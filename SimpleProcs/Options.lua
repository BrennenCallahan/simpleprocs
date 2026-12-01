-- Simple Procs: the settings window.

local _, ns = ...

local Options = {}
ns.Options = Options

local WIDTH, HEIGHT = 440, 520
local BACKGROUND = "Interface\\Tooltips\\UI-Tooltip-Background"
local BORDER = "Interface\\Tooltips\\UI-Tooltip-Border"
local CLASS_ICONS = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"

local window, home, classPage
local viewedClass -- nil while the class list is showing
local rows = {}

local function ClassColor(token)
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
    if color then
        return color.r, color.g, color.b
    end
    return 1, 0.82, 0
end

local function Box(frame, red, green, blue, alpha)
    frame:SetBackdrop({
        bgFile = BACKGROUND,
        edgeFile = BORDER,
        edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    frame:SetBackdropColor(red, green, blue, alpha)
    frame:SetBackdropBorderColor(0.5, 0.5, 0.5, 1)
end

local function Text(parent, font, text)
    local fontString = parent:CreateFontString(nil, "ARTWORK", font)
    fontString:SetText(text or "")
    return fontString
end

local function Button(parent, width, height, label, onClick)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, height)
    button:SetText(label)
    button:SetScript("OnClick", onClick)
    return button
end

local function CheckBox(parent, label, onClick)
    local box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    box:SetSize(26, 26)
    box.label = Text(box, "GameFontHighlight", label)
    box.label:SetPoint("LEFT", box, "RIGHT", 4, 0)
    box:SetScript("OnClick", function(self)
        self.onClick(self:GetChecked() and true or false)
    end)
    box.onClick = onClick
    return box
end

-- The first ticked ability of a class, for previews.
local function PreviewEntry(class)
    local entries = ns.SPELLS[class] or {}
    for _, entry in ipairs(entries) do
        if ns.IsEntryEnabled(class, entry)
            and (class ~= ns.GetPlayerClass() or ns.Detect:IsLearned(entry)) then
            return entry
        end
    end
    return entries[1]
end

local function PreviewIcon(class)
    local entry = PreviewEntry(class)
    return entry and ns.EntryIcon(entry) or ns.QUESTION_MARK
end

---------------------------------------------------------------------------
-- Class list
---------------------------------------------------------------------------

local function CreateClassButton(parent, token)
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    button:SetSize(128, 72)
    Box(button, 0.1, 0.1, 0.12, 0.9)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(34, 34)
    icon:SetPoint("TOP", button, "TOP", 0, -8)
    icon:SetTexture(CLASS_ICONS)
    local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[token]
    if coords then
        icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    end

    local name = Text(button, "GameFontNormal", ns.ClassName(token))
    name:SetPoint("TOP", icon, "BOTTOM", 0, -3)
    name:SetTextColor(ClassColor(token))

    button.yours = Text(button, "GameFontGreenSmall", "Your class")
    button.yours:SetPoint("BOTTOM", button, "BOTTOM", 0, 5)

    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetPoint("TOPLEFT", button, "TOPLEFT", 3, -3)
    highlight:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -3, 3)
    highlight:SetColorTexture(1, 1, 1, 0.12)

    button:SetScript("OnClick", function()
        Options:ShowClass(token)
    end)
    return button
end

local function BuildHome()
    home.status = Text(home, "GameFontHighlight")
    home.status:SetPoint("TOP", home, "TOP", 0, -8)

    home.setButton = Button(home, 220, 28, "Set My Character's Class", function()
        ns.charDB.class = ns.GetPlayerClass()
        Options:Refresh()
    end)
    home.setButton:SetPoint("TOP", home, "TOP", 0, -30)

    local choose = Text(home, "GameFontNormalSmall", "Click a class to choose which spells flash.")
    choose:SetPoint("TOP", home, "TOP", 0, -70)

    home.classButtons = {}
    for index, token in ipairs(ns.CLASS_ORDER) do
        local column = (index - 1) % 3
        local row = math.floor((index - 1) / 3)
        local button = CreateClassButton(home, token)
        button:SetPoint("TOPLEFT", home, "TOPLEFT", 20 + column * 136, -90 - row * 80)
        home.classButtons[token] = button
    end
end

local function RefreshHome()
    local chosen = ns.charDB.class
    if chosen then
        home.status:SetText("This character: " .. ns.ClassName(chosen))
    else
        home.status:SetText("This character's class is not set yet.")
    end
    for token, button in pairs(home.classButtons) do
        local mine = token == chosen
        button.yours:SetShown(mine)
        if mine then
            button:SetBackdropBorderColor(1, 0.82, 0, 1)
        else
            button:SetBackdropBorderColor(0.5, 0.5, 0.5, 1)
        end
    end
end

---------------------------------------------------------------------------
-- One class's options
---------------------------------------------------------------------------

local function GetRow(index)
    if rows[index] then
        return rows[index]
    end
    local row = CreateFrame("Frame", nil, classPage)
    row:SetSize(400, 44)

    row.check = CheckBox(row, "", function() end)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(30, 30)
    row.icon:SetPoint("LEFT", row, "LEFT", 32, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    row.name = Text(row, "GameFontHighlight")
    row.name:SetJustifyH("LEFT")

    row.hint = Text(row, "GameFontDisableSmall")
    row.hint:SetJustifyH("LEFT")
    row.hint:SetWidth(272)

    row.test = Button(row, 52, 22, "Test", function() end)
    row.test:SetPoint("RIGHT", row, "RIGHT", 0, 0)

    rows[index] = row
    return row
end

-- data: key, default, name, hint, icon, entry (for the Test button), indented
local function FillRow(row, data)
    local height = data.indented and 28 or 46
    row:SetHeight(height)

    row.check:ClearAllPoints()
    row.check:SetPoint("LEFT", row, "LEFT", data.indented and 32 or 0, 0)
    row.check:SetChecked(ns.GetOption(data.key, data.default))
    row.check.onClick = function(checked)
        ns.SetOption(data.key, checked)
    end

    row.icon:SetShown(data.icon ~= nil)
    if data.icon then
        row.icon:SetTexture(data.icon)
    end

    row.name:ClearAllPoints()
    row.hint:ClearAllPoints()
    local left = data.indented and 62 or (data.icon and 70 or 32)
    if data.hint then
        row.name:SetPoint("TOPLEFT", row, "TOPLEFT", left, -8)
        row.hint:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -3)
    else
        row.name:SetPoint("LEFT", row, "LEFT", left, 0)
    end
    row.name:SetText(data.name)
    row.hint:SetText(data.hint or "")

    row.test:SetShown(data.entry ~= nil)
    row.test:SetScript("OnClick", function()
        ns.Flash:Play("test:" .. data.key, ns.EntryIcon(data.entry))
    end)
    row:Show()
    return height
end

local function BuildClassPage()
    local back = Button(classPage, 80, 22, "< Classes", function()
        Options:ShowHome()
    end)
    back:SetPoint("TOPLEFT", classPage, "TOPLEFT", 20, -6)

    classPage.title = Text(classPage, "GameFontNormalLarge")
    classPage.title:SetPoint("TOP", classPage, "TOP", 0, -10)

    classPage.note = Text(classPage, "GameFontNormalSmall")
    classPage.note:SetPoint("TOPLEFT", classPage, "TOPLEFT", 20, -36)
    classPage.note:SetWidth(400)
    classPage.note:SetJustifyH("LEFT")
end

local function RefreshClassPage()
    local class = viewedClass
    local entries = ns.SPELLS[class]
    local isMine = class == ns.GetPlayerClass()

    classPage.title:SetText(ns.ClassName(class))
    classPage.title:SetTextColor(ClassColor(class))

    if #entries == 0 then
        classPage.note:SetText("No built-in procs for this class. The option below flashes any spell the game highlights.")
    elseif isMine then
        classPage.note:SetText("Tick the spells you want to flash.")
    else
        classPage.note:SetText("These settings are used when you play a " .. ns.ClassName(class) .. ".")
    end

    local list = {}
    for _, entry in ipairs(entries) do
        local name = ns.EntryTitle(entry)
        if isMine and not ns.Detect:IsLearned(entry) then
            name = name .. " |cff999999(not learned yet)|r"
        end
        table.insert(list, {
            key = ns.EntryKey(class, entry),
            default = entry.default,
            name = name,
            hint = entry.hint,
            icon = ns.EntryIcon(entry),
            entry = entry,
        })
        if entry.sub then
            table.insert(list, {
                key = class .. "." .. entry.sub.id,
                default = entry.sub.default,
                name = entry.sub.label,
                indented = true,
            })
        end
    end
    table.insert(list, {
        key = ns.OtherKey(class),
        default = true,
        name = "Other spells the game highlights",
        hint = "Flashes anything else that gets the game's proc glow.",
    })

    local y = -60
    for index, data in ipairs(list) do
        local row = GetRow(index)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", classPage, "TOPLEFT", 20, y)
        y = y - FillRow(row, data)
    end
    for index = #list + 1, #rows do
        rows[index]:Hide()
    end
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

local function Build()
    window = CreateFrame("Frame", "SimpleProcsOptions", UIParent, "BackdropTemplate")
    window:Hide()
    window:SetSize(WIDTH, HEIGHT)
    window:SetPoint("CENTER", UIParent, "CENTER", -300, 0)
    window:SetFrameStrata("DIALOG")
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    Box(window, 0.04, 0.04, 0.06, 0.96)
    table.insert(UISpecialFrames, "SimpleProcsOptions") -- Escape closes it

    local title = Text(window, "GameFontNormalLarge", "Simple Procs")
    title:SetPoint("TOP", window, "TOP", 0, -14)

    local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", window, "TOPRIGHT", -4, -4)
    -- The template's own close handler can be blocked for addons in combat.
    close:SetScript("OnClick", function() window:Hide() end)

    window.enable = CheckBox(window, "Enable Simple Procs", function(checked)
        ns.SetEnabled(checked)
    end)
    window.enable:SetPoint("TOPLEFT", window, "TOPLEFT", 20, -42)

    window.move = CheckBox(window, "Move / resize the flash icon", function(checked)
        ns.Flash:SetMoveMode(checked, PreviewIcon(viewedClass or ns.GetPlayerClass()))
    end)
    window.move:SetPoint("TOPLEFT", window, "TOPLEFT", 20, -70)

    local test = Button(window, 100, 24, "Test Flash", function()
        local class = viewedClass or ns.GetPlayerClass()
        ns.Flash:Play("test:window", PreviewIcon(class))
    end)
    test:SetPoint("TOPRIGHT", window, "TOPRIGHT", -20, -56)

    local divider = window:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(1, 0.82, 0, 0.35)
    divider:SetPoint("TOPLEFT", window, "TOPLEFT", 16, -102)
    divider:SetSize(WIDTH - 32, 1)

    local footer = Text(window, "GameFontDisableSmall", "Commands: /simpleprocs, /simpleprocs on, /simpleprocs off")
    footer:SetPoint("BOTTOM", window, "BOTTOM", 0, 14)

    home = CreateFrame("Frame", nil, window)
    home:SetPoint("TOPLEFT", window, "TOPLEFT", 0, -108)
    home:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", 0, 30)
    BuildHome()

    classPage = CreateFrame("Frame", nil, window)
    classPage:SetPoint("TOPLEFT", window, "TOPLEFT", 0, -108)
    classPage:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", 0, 30)
    BuildClassPage()

    -- Closing the window also puts the icon away.
    window:SetScript("OnHide", function()
        window:StopMovingOrSizing()
        window.move:SetChecked(false)
        ns.Flash:SetMoveMode(false)
    end)
end

function Options:Refresh()
    if not window then
        return
    end
    window.enable:SetChecked(ns.db.enabled)
    window.move:SetChecked(ns.Flash:IsMoveMode())
    home:SetShown(viewedClass == nil)
    classPage:SetShown(viewedClass ~= nil)
    if viewedClass then
        RefreshClassPage()
    else
        RefreshHome()
    end
end

function Options:ShowHome()
    viewedClass = nil
    self:Refresh()
end

function Options:ShowClass(token)
    viewedClass = token
    self:Refresh()
end

function Options:Open()
    if not window then
        Build()
    end
    viewedClass = nil
    window:Show()
    self:Refresh()
end
