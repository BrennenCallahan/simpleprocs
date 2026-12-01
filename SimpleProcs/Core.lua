-- Simple Procs: flashes a spell's icon when it becomes available.
-- Core: saved settings, game events and slash commands.

local ADDON_NAME, ns = ...

ns.DEFAULT_SIZE = 96
ns.MIN_SIZE = 32
ns.MAX_SIZE = 400
ns.DEFAULT_X = 0
ns.DEFAULT_Y = 150
ns.QUESTION_MARK = 134400

local CHECK_INTERVAL = 0.1

-- WoW Forever hides some values from addons ("secret values").
-- Comparing a hidden value raises an error, so always ask first.
function ns.CanRead(value)
    if canaccessvalue then
        return canaccessvalue(value)
    end
    if issecretvalue then
        return not issecretvalue(value)
    end
    return true
end

function ns.Print(text)
    print("|cffffd100Simple Procs:|r " .. text)
end

function ns.Clamp(value, low, high)
    if value < low then
        return low
    elseif value > high then
        return high
    end
    return value
end

function ns.InitDB()
    if type(SimpleProcsDB) ~= "table" then
        SimpleProcsDB = {}
    end
    if type(SimpleProcsCharDB) ~= "table" then
        SimpleProcsCharDB = {}
    end

    local db = SimpleProcsDB
    if type(db.enabled) ~= "boolean" then
        db.enabled = true
    end
    if type(db.options) ~= "table" then
        db.options = {}
    end
    if type(db.size) ~= "number" then
        db.size = ns.DEFAULT_SIZE
    end
    db.size = ns.Clamp(db.size, ns.MIN_SIZE, ns.MAX_SIZE)
    if type(db.x) ~= "number" then
        db.x = ns.DEFAULT_X
    end
    if type(db.y) ~= "number" then
        db.y = ns.DEFAULT_Y
    end

    ns.db = db
    ns.charDB = SimpleProcsCharDB
end

function ns.GetPlayerClass()
    local _, token = UnitClass("player")
    return token
end

function ns.GetOption(key, default)
    local value = ns.db.options[key]
    if value == nil then
        return default
    end
    return value
end

function ns.SetOption(key, value)
    ns.db.options[key] = value and true or false
    ns.Detect:Refresh()
end

function ns.SetEnabled(enabled)
    ns.db.enabled = enabled and true or false
    if ns.db.enabled then
        ns.Detect:Reset()
        ns.Print("turned |cff40ff40on|r.")
    else
        ns.Flash:HideAll()
        ns.Print("turned |cffff4040off|r.")
    end
    ns.Options:Refresh()
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local events = CreateFrame("Frame")
local handlers = {}

function handlers.PLAYER_LOGIN()
    ns.Detect:Start(ns.GetPlayerClass())
end

function handlers.PLAYER_ENTERING_WORLD()
    -- Spell states settle for a moment after a loading screen.
    ns.Detect:Mute(2)
    ns.Detect:Rebuild()
end

function handlers.SPELLS_CHANGED()
    ns.Detect:Rebuild()
end

function handlers.SPELL_UPDATE_COOLDOWN()
    ns.Detect:OnCooldownEvent()
end

function handlers.SPELL_UPDATE_USABLE()
    ns.Detect:Update()
end

function handlers.PLAYER_TARGET_CHANGED()
    ns.Detect:Update()
end

function handlers.UPDATE_SHAPESHIFT_FORM()
    ns.Detect:Update()
end

function handlers.UNIT_POWER_UPDATE(unit, powerType)
    ns.Detect:OnPower(unit, powerType)
end

function handlers.UNIT_SPELLCAST_SUCCEEDED(_, _, spellID)
    ns.Detect:OnCast(spellID)
end

function handlers.PLAYER_DEAD()
    ns.Detect:OnDeath()
end

function handlers.SPELL_ACTIVATION_OVERLAY_GLOW_SHOW(spellID)
    ns.Detect:OnGlow(spellID, true)
end

function handlers.SPELL_ACTIVATION_OVERLAY_GLOW_HIDE(spellID)
    ns.Detect:OnGlow(spellID, false)
end

local unitEvents = {
    UNIT_POWER_UPDATE = true,
    UNIT_SPELLCAST_SUCCEEDED = true,
}

local sinceCheck = 0

local function OnTick(_, elapsed)
    sinceCheck = sinceCheck + elapsed
    if sinceCheck >= CHECK_INTERVAL then
        sinceCheck = 0
        ns.Detect:Update()
    end
end

events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= ADDON_NAME then
            return
        end
        self:UnregisterEvent("ADDON_LOADED")
        ns.InitDB()
        ns.Flash:Init()
        for name in pairs(handlers) do
            if unitEvents[name] then
                self:RegisterUnitEvent(name, "player")
            else
                self:RegisterEvent(name)
            end
        end
        self:SetScript("OnUpdate", OnTick)
    elseif handlers[event] then
        handlers[event](...)
    end
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------

SLASH_SIMPLEPROCS1 = "/simpleprocs"
SlashCmdList.SIMPLEPROCS = function(message)
    local command = string.lower(string.match(message or "", "^%s*(.-)%s*$"))
    if command == "" then
        ns.Options:Open()
    elseif command == "on" then
        ns.SetEnabled(true)
    elseif command == "off" then
        ns.SetEnabled(false)
    else
        ns.Print("commands: /simpleprocs (settings), /simpleprocs on, /simpleprocs off")
    end
end
