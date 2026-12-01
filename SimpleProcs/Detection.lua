-- Simple Procs: works out when an ability has just become available.
--
-- WoW Forever does not let addons read the combat log, and hides buffs during
-- combat. So Simple Procs watches what a proc changes instead:
--   * the game marks an ability usable          (Revenge, Execute, Riposte...)
--   * a warrior gains a hidden combo point      (Overpower, in any stance)
--   * a spell becomes instant, faster or free   (Shadow Trance, Clearcasting...)
--   * the game itself lights up a spell         (its own proc glow)

local _, ns = ...

local Detect = {
    states = {},   -- one per ability of this character's class
    known = {},    -- spell name -> highest learned spell ID
    glowing = {},  -- spell names the game is currently highlighting
    comboPoints = 0,
    muteUntil = 0,
    started = false,
}
ns.Detect = Detect

local REPEAT_GUARD = 1      -- seconds before the same proc can flash again
local LOW_POWER_MEMORY = 5  -- seconds a dip in rage or energy is forgiven

local CanRead = ns.CanRead

local function ScanSpellBook()
    local known = {}
    local bank = Enum.SpellBookSpellBank.Player
    local spellType = Enum.SpellBookItemType.Spell
    for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
        local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
        if info then
            local first = info.itemIndexOffset + 1
            local last = info.itemIndexOffset + info.numSpellBookItems
            for slot = first, last do
                local item = C_SpellBook.GetSpellBookItemInfo(slot, bank)
                if item and item.itemType == spellType and not item.isPassive
                    and item.spellID and item.name then
                    -- Higher ranks come later, so the last one wins.
                    known[item.name] = item.spellID
                end
            end
        end
    end
    return known
end

-- The learned spell ID for { baseID, englishName }, or nil.
function Detect:FindKnown(spell)
    return self.known[ns.SpellName(spell)] or self.known[spell[2]]
end

function Detect:FindAll(list)
    local ids = {}
    for _, spell in ipairs(list or {}) do
        local id = self:FindKnown(spell)
        if id then
            table.insert(ids, id)
        end
    end
    return ids
end

function Detect:Start(class)
    self.class = class
    self.states = {}
    for _, entry in ipairs(ns.SPELLS[class] or {}) do
        table.insert(self.states, { entry = entry, baseline = {}, prime = true })
    end
    self.started = true
    self:Mute(2)
    self:Rebuild()
end

function Detect:Mute(seconds)
    self.muteUntil = math.max(self.muteUntil, GetTime() + seconds)
end

-- Re-reads which spells the character has learned.
function Detect:Rebuild()
    if not self.started then
        return
    end
    self.known = ScanSpellBook()
    for _, state in ipairs(self.states) do
        local entry = state.entry
        local spellID
        if entry.spell then
            state.spellName = ns.SpellName(entry.spell)
            spellID = self:FindKnown(entry.spell)
        end
        state.refIDs = self:FindAll(entry.refs)
        state.unlessIDs = self:FindAll(entry.unless)

        local signature = tostring(spellID) .. ":" .. table.concat(state.refIDs, ",")
        if signature ~= state.signature then
            -- Newly learned: note its current state without flashing.
            state.signature = signature
            state.prime = true
        end
        state.spellID = spellID
    end
    self:Update()
end

function Detect:IsLearned(entry)
    if entry.spell then
        return self:FindKnown(entry.spell) ~= nil
    end
    return #self:FindAll(entry.refs) > 0
end

-- Settings changed: take note of current states without flashing.
function Detect:Refresh()
    for _, state in ipairs(self.states) do
        state.prime = true
    end
    self:Update()
end

-- Turned back on: forget anything that happened while off.
function Detect:Reset()
    self.glowing = {}
    self.comboPoints = 0
    for _, state in ipairs(self.states) do
        state.windowEnd = nil
        state.active = false
    end
    self:Refresh()
end

---------------------------------------------------------------------------
-- Conditions
---------------------------------------------------------------------------

local function OnRealCooldown(state)
    if not state.realCooldown then
        return false
    end
    local info = C_Spell.GetSpellCooldown(state.spellID)
    if info and info.isActive then
        return true
    end
    state.realCooldown = false
    return false
end

local function TargetMatches(kind)
    local attackable = UnitCanAttack("player", "target")
    if CanRead(attackable) and not attackable then
        return false
    end
    local dead = UnitIsDead("target")
    if CanRead(dead) and dead then
        return false
    end
    if kind == "undead" then
        local _, creatureType = UnitCreatureType("target")
        if not CanRead(creatureType) then
            return false
        end
        return creatureType == 3 or creatureType == 6 -- Demon, Undead
    end
    return true
end

-- Each check returns true (available), false (not), or nil (cannot tell).
local checks = {}

function checks.usable(self, state, now)
    local entry = state.entry
    if not state.spellID then
        return false
    end
    if entry.target and not TargetMatches(entry.target) then
        return false
    end
    if entry.notStealthed and IsStealthed() then
        return false
    end

    local usable, lowPower = C_Spell.IsSpellUsable(state.spellID)
    if not CanRead(usable) then
        return nil
    end
    if usable then
        state.lastUsable = now
    end
    if OnRealCooldown(state) then
        return false
    end
    if usable then
        return true
    end

    -- Overpower after a dodge, even when the stance is wrong.
    if state.windowEnd and state.windowEnd > now
        and ns.GetOption(self.class .. "." .. entry.sub.id, entry.sub.default) then
        return true
    end

    if CanRead(lowPower) and lowPower and state.active and state.lastUsable
        and now - state.lastUsable < LOW_POWER_MEMORY then
        return nil
    end
    return false
end

function checks.cast(_, state)
    if not state.spellID then
        return false
    end
    local info = C_Spell.GetSpellInfo(state.spellID)
    local castTime = info and info.castTime
    if not CanRead(castTime) or castTime == nil then
        return nil
    end
    -- The normal cast time is the longest one seen for this rank.
    local normal = state.baseline[state.spellID]
    if not normal or castTime > normal then
        normal = castTime
        state.baseline[state.spellID] = normal
    end
    if normal <= 0 or castTime > normal * state.entry.ratio then
        return false
    end
    return not OnRealCooldown(state)
end

-- The spell's current mana cost, or nil when it cannot be told.
local function ManaCost(spellID)
    local total, applied, skipped = 0, false, false
    for _, cost in ipairs(C_Spell.GetSpellPowerCost(spellID) or {}) do
        if not CanRead(cost.cost) then
            return nil
        end
        if cost.name == "MANA" then
            if (cost.requiredAuraID or 0) == 0 or cost.hasRequiredAura then
                applied = true
                total = math.max(total, cost.cost)
            else
                skipped = true
            end
        end
    end
    -- Only costs for some other form or stance: that is not the same as free.
    if skipped and not applied then
        return nil
    end
    return total
end

-- True when a spell that normally costs mana is free right now.
local function AnyFree(state, ids)
    local free = false
    for _, spellID in ipairs(ids) do
        local cost = ManaCost(spellID)
        if cost then
            if cost > 0 then
                state.baseline[spellID] = cost
            elseif state.baseline[spellID] then
                free = true
            end
        end
    end
    return free
end

function checks.free(_, state)
    -- Check both lists every time so that normal costs stay recorded.
    local free = AnyFree(state, state.refIDs)
    local blocked = AnyFree(state, state.unlessIDs)
    return free and not blocked
end

---------------------------------------------------------------------------
-- Updating
---------------------------------------------------------------------------

function Detect:Activate(state, now)
    state.active = true
    state.since = nil
    if now < self.muteUntil then
        return
    end
    if state.lastFlash and now - state.lastFlash < REPEAT_GUARD then
        return
    end
    state.lastFlash = now
    ns.Flash:Play(ns.EntryKey(self.class, state.entry), ns.EntryIcon(state.entry))
end

function Detect:Update()
    if not self.started or not ns.db.enabled then
        return
    end
    local now = GetTime()
    local dead = UnitIsDeadOrGhost("player")
    dead = CanRead(dead) and dead

    for _, state in ipairs(self.states) do
        local entry = state.entry
        local available = false
        if not dead and ns.IsEntryEnabled(self.class, entry) then
            available = checks[entry.kind](self, state, now)
        end

        if available == true then
            if state.prime then
                state.active = true
            elseif not state.active then
                if entry.settle then
                    state.since = state.since or now
                    if now - state.since >= entry.settle then
                        self:Activate(state, now)
                    end
                else
                    self:Activate(state, now)
                end
            end
        elseif available == false then
            state.active = false
            state.since = nil
        end
        if available ~= nil then
            state.prime = false
        end
    end
end

-- Only this event says reliably whether a cooldown is just the global one.
function Detect:OnCooldownEvent()
    for _, state in ipairs(self.states) do
        if state.spellID then
            local info = C_Spell.GetSpellCooldown(state.spellID)
            if info then
                state.realCooldown = info.isActive and not info.isOnGCD
            end
        end
    end
    self:Update()
end

-- Warriors receive a combo point when a target dodges: that is Overpower.
function Detect:OnPower(unit, powerType)
    if self.class ~= "WARRIOR" or not ns.db.enabled then
        return
    end
    if not CanRead(unit) or not CanRead(powerType)
        or unit ~= "player" or powerType ~= "COMBO_POINTS" then
        return
    end
    local points = UnitPower("player", Enum.PowerType.ComboPoints)
    if not CanRead(points) or type(points) ~= "number" then
        return
    end
    local previous = self.comboPoints
    self.comboPoints = points
    for _, state in ipairs(self.states) do
        if state.entry.comboWindow then
            if points > previous then
                state.windowEnd = GetTime() + state.entry.comboWindow
            elseif points == 0 then
                state.windowEnd = nil
            end
        end
    end
    self:Update()
end

function Detect:OnCast(spellID)
    if not CanRead(spellID) then
        return
    end
    local name = C_Spell.GetSpellName(spellID)
    for _, state in ipairs(self.states) do
        if state.entry.comboWindow and name == state.spellName then
            state.windowEnd = nil
        end
    end
    self:Update()
end

function Detect:OnDeath()
    self.comboPoints = 0
    for _, state in ipairs(self.states) do
        state.windowEnd = nil
        state.active = false
    end
    ns.Flash:HideAll()
end

-- The game's own proc highlight.
function Detect:OnGlow(spellID, shown)
    if not CanRead(spellID) then
        return
    end
    local name = C_Spell.GetSpellName(spellID)
    if not name then
        return
    end
    if not shown then
        self.glowing[name] = nil
        return
    end
    if self.glowing[name] then
        return
    end
    self.glowing[name] = true

    local now = GetTime()
    if not self.started or not ns.db.enabled or now < self.muteUntil then
        return
    end

    local listed = false
    for _, state in ipairs(self.states) do
        local entry = state.entry
        if state.spellName == name and (entry.kind ~= "free" or entry.glow) then
            -- A listed ability follows its own checkbox.
            listed = true
            if ns.IsEntryEnabled(self.class, entry) and not state.active
                and not (state.spellID and OnRealCooldown(state)) then
                self:Activate(state, now)
            end
        end
    end
    if not listed and ns.GetOption(ns.OtherKey(self.class), true) then
        ns.Flash:Play("glow:" .. name, C_Spell.GetSpellTexture(spellID) or ns.QUESTION_MARK)
    end
end
