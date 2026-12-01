-- Simple Procs: the abilities and procs offered for each class.
--
-- Each spell is { spellID, "English name" }. The ID is the first rank. The
-- addon looks up your highest learned rank by name, so ranks need no entries.
--
-- kind = "usable"  flash when the ability becomes usable
-- kind = "cast"    flash when the spell's cast time drops (ratio 0 = instant)
-- kind = "free"    flash when one of the "refs" spells costs no mana

local _, ns = ...

ns.CLASS_ORDER = {
    "WARRIOR", "PALADIN", "HUNTER",
    "ROGUE", "PRIEST", "SHAMAN",
    "MAGE", "WARLOCK", "DRUID",
}

local FALLBACK_CLASS_NAMES = {
    WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter",
    ROGUE = "Rogue", PRIEST = "Priest", SHAMAN = "Shaman",
    MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid",
}

function ns.ClassName(token)
    local localized = LOCALIZED_CLASS_NAMES_MALE
    return (localized and localized[token]) or FALLBACK_CLASS_NAMES[token] or token
end

local MAGE_DAMAGE_SPELLS = {
    { 133, "Fireball" },
    { 116, "Frostbolt" },
    { 2136, "Fire Blast" },
}

ns.SPELLS = {
    WARRIOR = {
        {
            id = "overpower", kind = "usable", default = true,
            spell = { 7384, "Overpower" },
            hint = "After your target dodges.",
            comboWindow = 5,
            sub = { id = "overpowerAnyStance", label = "Also flash outside Battle Stance", default = true },
        },
        {
            id = "revenge", kind = "usable", default = true,
            spell = { 6572, "Revenge" },
            hint = "After you dodge, parry or block (Defensive Stance).",
        },
        {
            id = "execute", kind = "usable", default = true,
            spell = { 5308, "Execute" },
            target = "attackable",
            hint = "When your target is low on health.",
        },
        {
            id = "victoryRush", kind = "usable", default = true,
            spell = { 402927, "Victory Rush" },
            hint = "After a kill that unlocks it.",
        },
    },
    PALADIN = {
        {
            id = "hammerOfWrath", kind = "usable", default = true,
            spell = { 24275, "Hammer of Wrath" },
            target = "attackable",
            hint = "When your target is low on health.",
        },
        {
            id = "exorcism", kind = "usable", default = false,
            spell = { 879, "Exorcism" },
            target = "undead",
            hint = "Undead or Demon target. Not in dungeons or raids.",
        },
    },
    HUNTER = {
        {
            id = "mongooseBite", kind = "usable", default = true,
            spell = { 1495, "Mongoose Bite" },
            hint = "After you dodge.",
        },
        {
            id = "counterattack", kind = "usable", default = true,
            spell = { 19306, "Counterattack" },
            hint = "After you parry.",
        },
    },
    ROGUE = {
        {
            id = "riposte", kind = "usable", default = true,
            spell = { 14251, "Riposte" },
            hint = "After you parry.",
        },
        {
            id = "cutthroat", kind = "usable", default = true,
            spell = { 8676, "Ambush" },
            title = "Ambush (Cutthroat)",
            notStealthed = true,
            settle = 0.3,
            hint = "When Ambush is usable without Stealth.",
        },
    },
    PRIEST = {},
    SHAMAN = {
        {
            id = "maelstrom", kind = "cast", default = true, ratio = 0,
            spell = { 403, "Lightning Bolt" },
            title = "Instant Lightning Bolt",
            hint = "Maelstrom Weapon: 5 stacks, talent maxed.",
        },
        {
            id = "clearcasting", kind = "free", default = true,
            title = "Clearcasting",
            icon = 16246,
            refs = {
                { 8042, "Earth Shock" },
                { 8050, "Flame Shock" },
                { 8056, "Frost Shock" },
            },
            hint = "Elemental Focus. Needs a Shock spell learned.",
        },
    },
    MAGE = {
        {
            id = "clearcasting", kind = "free", default = true,
            title = "Clearcasting",
            icon = 12536,
            refs = MAGE_DAMAGE_SPELLS,
            hint = "Arcane Concentration: your next spell is free.",
        },
        {
            id = "missileBarrage", kind = "free", default = true,
            title = "Missile Barrage",
            spell = { 5143, "Arcane Missiles" },
            refs = { { 5143, "Arcane Missiles" } },
            unless = MAGE_DAMAGE_SPELLS,
            glow = true,
            hint = "Arcane Missiles becomes free and faster.",
        },
        {
            id = "hotStreak", kind = "cast", default = true, ratio = 0,
            spell = { 11366, "Pyroblast" },
            title = "Instant Pyroblast",
            hint = "When Pyroblast becomes instant.",
        },
    },
    WARLOCK = {
        {
            id = "shadowTrance", kind = "cast", default = true, ratio = 0,
            spell = { 686, "Shadow Bolt" },
            title = "Instant Shadow Bolt",
            hint = "Shadow Trance (Nightfall).",
        },
        {
            id = "decimation", kind = "cast", default = true, ratio = 0.7,
            spell = { 6353, "Soul Fire" },
            title = "Faster Soul Fire",
            hint = "Decimation.",
        },
    },
    DRUID = {
        {
            id = "clearcasting", kind = "free", default = true,
            title = "Clearcasting",
            icon = 16870,
            refs = {
                { 5176, "Wrath" },
                { 5185, "Healing Touch" },
                { 8921, "Moonfire" },
            },
            hint = "Omen of Clarity: your next spell is free.",
        },
    },
}

function ns.SpellName(spell)
    return C_Spell.GetSpellName(spell[1]) or spell[2]
end

function ns.EntryTitle(entry)
    return entry.title or ns.SpellName(entry.spell)
end

function ns.EntryIcon(entry)
    local texture
    if entry.icon then
        texture = C_Spell.GetSpellTexture(entry.icon)
    elseif entry.spell then
        texture = C_Spell.GetSpellTexture(ns.Detect:FindKnown(entry.spell) or entry.spell[1])
    end
    return texture or ns.QUESTION_MARK
end

function ns.EntryKey(class, entry)
    return class .. "." .. entry.id
end

function ns.IsEntryEnabled(class, entry)
    return ns.GetOption(ns.EntryKey(class, entry), entry.default)
end

-- "Other spells the game highlights", offered to every class.
function ns.OtherKey(class)
    return class .. ".otherGlows"
end
