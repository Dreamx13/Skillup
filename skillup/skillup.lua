addon.name      = 'SkillUp'
addon.author    = 'Dream'
addon.version   = '2.3'
addon.desc      = 'An automated GUI skillup'

require('common')
local imgui = require('imgui')

-- ==========================================
-- CONFIGURATION
-- ==========================================
local min_mp_to_rest = 50   -- start resting below this much MP
local resume_mp_pct  = 90   -- stop resting at this MP %
local cast_delay_slider = { 6.5 }  -- seconds between casts (default; typed in the window)
local DELAY_MIN, DELAY_MAX, DELAY_STEP = 1.0, 30.0, 0.05  -- limits and auto-adjust step
local summon_delay   = 7.5  -- seconds after a summon before releasing

local STATUS_RESTING = 33

-- Modes that cost no MP (ninja tools / ammo instead), so resting and Refresh are skipped.
local no_mp_modes = { ninjutsu = true, archery = true, marksmanship = true, throwing = true }

-- Job IDs: 3=WHM, 4=BLM, 5=RDM, 7=PLD, 8=DRK, 10=BRD, 13=NIN, 15=SMN, 16=BLU, 20=SCH
-- Each spell lists the level it is learned at, per job.
local master_spells = {
    -- Paralyze, Slow, Silence removed as all jobs that can use those can also use Dia. Dia can be used on cooldown within typical animation lockouts. 
    -- Blind, Poison, Bind and Sleep retained for BLMs. Remove the [5] job lines get RDM to not cast 'black magic' enfeebles if that is what you want.
    enfeebling = {
        { name = 'Dia',            id = 23,  target = '<t>',  jobs = { [3]=3,  [5]=1,  [7]=7,  [20]=5  } },
        { name = 'Blind',          id = 254, target = '<t>',  jobs = { [4]=4,  [5]=8,  [8]=15, [20]=10 } },
        { name = 'Poison',         id = 220, target = '<t>',  jobs = { [4]=3,  [5]=5,  [8]=10, [20]=8  } },
        { name = 'Bind',           id = 258, target = '<t>',  jobs = { [4]=7,  [5]=11, [8]=20 } },
        { name = 'Sleep',          id = 253, target = '<t>',  jobs = { [4]=20, [5]=25, [8]=30, [20]=30 } },
    },
    dark = {
        { name = 'Bio',            id = 230, target = '<t>',  jobs = { [4]=10, [5]=10, [8]=15, [20]=15 } },
        { name = 'Drain',          id = 245, target = '<t>',  jobs = { [4]=12, [8]=10, [20]=21 } },
        { name = 'Stun',           id = 252, target = '<t>',  jobs = { [4]=45, [8]=37 } },
        { name = 'Absorb-STR',     id = 267, target = '<t>',  jobs = { [8]=31 } },
        { name = 'Absorb-DEX',     id = 268, target = '<t>',  jobs = { [8]=33 } },
        { name = 'Absorb-VIT',     id = 269, target = '<t>',  jobs = { [8]=35 } },
    },
    -- BLM's most effective spell for spam is stone, extremely short cd and extremely low MP cost. Pair with refresh rdm for maximum power. -Dexee
    elemental = {
        { name = 'Stone',          id = 159, target = '<t>',  jobs = { [4]=1,  [5]=4,  [8]=5,  [20]=4  } },
    --    { name = 'Water',          id = 169, target = '<t>',  jobs = { [4]=5,  [5]=9,  [8]=11, [20]=8  } },
    --    { name = 'Aero',           id = 154, target = '<t>',  jobs = { [4]=9,  [5]=14, [8]=17, [20]=12 } },
    --    { name = 'Fire',           id = 144, target = '<t>',  jobs = { [4]=13, [5]=19, [8]=23, [20]=16 } },
    --    { name = 'Blizzard',       id = 149, target = '<t>',  jobs = { [4]=17, [5]=24, [8]=29, [20]=20 } },
    --    { name = 'Thunder',        id = 164, target = '<t>',  jobs = { [4]=21, [5]=29, [8]=35, [20]=24 } },
    },
    divine = {
        { name = 'Banish',         id = 28,  target = '<t>',  jobs = { [3]=5,  [7]=7  } },
        { name = 'Flash',          id = 112, target = '<t>',  jobs = { [3]=45, [7]=37 } },
        { name = 'Repose',         id = 98,  target = '<t>',  jobs = { [3]=48 } },
    },
    -- White Mage only has the area (-ra) Barspells; Red Mage use the single-target ones.
    enhancing = {
        { name = 'Barstonra',      id = 69,  target = '<me>', jobs = { [3]=5  } },
        { name = 'Barwatera',      id = 71,  target = '<me>', jobs = { [3]=9  } },
        { name = 'Baraera',        id = 68,  target = '<me>', jobs = { [3]=13 } },
        { name = 'Barfira',        id = 66,  target = '<me>', jobs = { [3]=17 } },
        { name = 'Barblizzara',    id = 67,  target = '<me>', jobs = { [3]=21 } },
        { name = 'Barthundra',     id = 70,  target = '<me>', jobs = { [3]=25 } },
        { name = 'Barstone',       id = 63,  target = '<me>', jobs = { [5]=5  } },
        { name = 'Barwater',       id = 65,  target = '<me>', jobs = { [5]=9  } },
        { name = 'Baraero',        id = 62,  target = '<me>', jobs = { [5]=13 } },
        { name = 'Barfire',        id = 60,  target = '<me>', jobs = { [5]=17 } },
        { name = 'Barblizzard',    id = 61,  target = '<me>', jobs = { [5]=21 } },
        { name = 'Barthunder',     id = 64,  target = '<me>', jobs = { [5]=25 } },
    },
    -- All four jobs that use Healing can use Cure (WHM RDM PLD SCH). Maximizes skill up opportunities per rest cycle with virtually zero downtime.
    healing = {
        { name = 'Cure',           id = 1,   target = '<me>', jobs = { [3]=1,  [5]=3,  [7]=5,  [20]=5  } },
    },
    -- Carbuncle may have a slightly longer cast time, but it is far more MP efficient to cast/dismiss than the spirits across all level ranges. Pair with a refresh RDM for next to zero downtime. -Dexee
    summoning = {
    --    { name = 'Fire Spirit',    id = 288, target = '<me>', jobs = { [15]=1 } },
    --    { name = 'Ice Spirit',     id = 289, target = '<me>', jobs = { [15]=1 } },
    --    { name = 'Air Spirit',     id = 290, target = '<me>', jobs = { [15]=1 } },
    --    { name = 'Earth Spirit',   id = 291, target = '<me>', jobs = { [15]=1 } },
    --    { name = 'Thunder Spirit', id = 292, target = '<me>', jobs = { [15]=1 } },
    --    { name = 'Water Spirit',   id = 293, target = '<me>', jobs = { [15]=1 } },
    --    { name = 'Light Spirit',   id = 294, target = '<me>', jobs = { [15]=1 } },
    --    { name = 'Dark Spirit',    id = 295, target = '<me>', jobs = { [15]=1 } },
        { name = 'Carbuncle',      id = 296, target = '<me>', jobs = { [15]=1 } },
    },
    bard = {
        { name = "Knight's Minne", id = 389, target = '<me>', jobs = { [10]=1  } },
        { name = 'Valor Minuet',   id = 394, target = '<me>', jobs = { [10]=3  } },
        { name = "Army's Paeon",   id = 378, target = '<me>', jobs = { [10]=5  } },
        { name = 'Herb Pastoral',  id = 406, target = '<me>', jobs = { [10]=7  } },
        { name = 'Sword Madrigal', id = 399, target = '<me>', jobs = { [10]=11 } },
        { name = "Mage's Ballad",  id = 386, target = '<me>', jobs = { [10]=25 } },
    },
    -- Elemental Ni spells only. These consume ninja tools instead of MP.
    ninjutsu = {
        { name = 'Katon: Ni',      id = 321, target = '<t>',  jobs = { [13]=40 } },
        { name = 'Hyoton: Ni',     id = 324, target = '<t>',  jobs = { [13]=40 } },
        { name = 'Huton: Ni',      id = 327, target = '<t>',  jobs = { [13]=40 } },
        { name = 'Doton: Ni',      id = 330, target = '<t>',  jobs = { [13]=40 } },
        { name = 'Raiton: Ni',     id = 333, target = '<t>',  jobs = { [13]=40 } },
        { name = 'Suiton: Ni',     id = 336, target = '<t>',  jobs = { [13]=40 } },
    },
    -- The "ideal" blue magic skillup rotation: Pollen only (self-target, so no mob is
    -- needed). Blue magic can only be cast from spells you have SET, so the
    -- addon checks your set against this list. Spell IDs are looked up by name at runtime.
    -- Edit this list to change the ideal rotation.
    blue = {
        { name = 'Pollen',         target = '<me>', main_only = true, jobs = { [16]=1 } },
    },
}

-- String and wind instrument skillups cast the same songs as the bard mode, with an
-- instrument of that type equipped in the range slot.
master_spells.stringed = master_spells.bard
master_spells.wind     = master_spells.bard

-- Ranged attack skillups: one "Ranged Attack" action per skill, available to the main job
-- only. The job IDs listed are the jobs that have a rank in that skill.
local function ranged_action(jobs)
    return { { name = 'Ranged Attack', cmd = '/ra', target = '<t>', main_only = true, jobs = jobs } }
end
master_spells.archery      = ranged_action({ [1]=1, [5]=1, [6]=1, [11]=1, [12]=1, [13]=1 })
master_spells.marksmanship = ranged_action({ [1]=1, [6]=1, [8]=1, [11]=1, [13]=1, [17]=1 })
master_spells.throwing     = ranged_action({ [1]=1, [2]=1, [3]=1, [4]=1, [5]=1, [6]=1, [10]=1, [11]=1, [12]=1, [13]=1, [17]=1, [18]=1, [19]=1, [20]=1 })

-- Gear the addon may equip for ranged skillups. Every entry is { name, level, delay, jobs }
-- ("jobs" lists the jobs that can equip it; nil means any job). Entries are limited to
-- levels 1-75. From the gear you own that your job and level can equip, the addon picks
-- the one with the LOWEST DELAY (ties go to the lower level), then falls back to the next
-- lowest if that isn't found. Add or remove entries to suit what you own.
local JOB_IDS = {
    WAR = 1, MNK = 2, WHM = 3, BLM = 4, RDM = 5, THF = 6, PLD = 7, DRK = 8, BST = 9, BRD = 10,
    RNG = 11, SAM = 12, NIN = 13, DRG = 14, SMN = 15, BLU = 16, COR = 17, PUP = 18, DNC = 19, SCH = 20,
}

local function gear_list(rows)
    local out = {}
    for _, r in ipairs(rows) do
        local jobs = nil
        if (r[4] ~= nil) then
            jobs = {}
            for abbr in r[4]:gmatch('%a+') do
                jobs[JOB_IDS[abbr]] = true
            end
        end
        table.insert(out, { name = r[1], level = r[2], delay = r[3], jobs = jobs })
    end
    return out
end

local ARCHERS = 'WAR/RDM/THF/PLD/DRK/BST/RNG/SAM/NIN'
local HEAVY   = 'WAR/PLD/DRK/RNG/SAM'
local CROSS   = 'WAR/THF/DRK/RNG'
local GUNNERS = 'THF/RNG/NIN/COR'
local THROWER = 'WAR/RDM/THF/DRK/NIN/COR'

local bows = gear_list({
    { 'Loxley Bow', 57, 120, 'RNG' },
    { 'Lamian Kaman +1', 75, 261, ARCHERS },
    { 'Lamian Kaman', 75, 270, ARCHERS },
    { 'Killer Bow', 75, 288, 'RNG' },
    { 'Shadow Bow +1', 34, 320, 'RNG' },
    { 'Speed Bow', 38, 324, ARCHERS },
    { "Assassin's Bow", 29, 330, 'RNG' },
    { 'Shadow Bow', 34, 330, 'RNG' },
    { 'Windurstian Bow', 15, 350, ARCHERS },
    { 'Kaman +1', 50, 350, ARCHERS },
    { 'Rapid Bow +1', 58, 350, ARCHERS },
    { 'Rosenbogen +1', 70, 350, ARCHERS },
    { 'Wrapped Bow +1', 24, 351, ARCHERS },
    { 'Shortbow +1', 1, 351, ARCHERS },
    { 'Lightning Bow +1', 55, 352, ARCHERS },
    { 'Shortbow', 1, 360, ARCHERS },
    { "Freesword's Bow", 10, 360, ARCHERS },
    { 'Wrapped Bow', 24, 360, ARCHERS },
    { 'Kaman', 50, 360, ARCHERS },
    { 'Rapid Bow', 58, 360, ARCHERS },
    { "Pharaoh's Bow", 63, 360, ARCHERS },
    { 'Rosenbogen', 70, 360, ARCHERS },
    { 'Imperial Kaman', 71, 360, ARCHERS },
    { 'Rune Bow', 73, 360, nil },
    { 'Perdu Bow', 73, 360, nil },
    { 'Self Bow +1', 7, 441, ARCHERS },
    { 'Self Bow', 7, 450, ARCHERS },
    { 'Mighty Bow', 70, 450, nil },
    { "Hunter's Longbow", 12, 490, 'RNG' },
    { "Vali's Bow", 55, 490, nil },
    { 'Kingdom Bow', 15, 508, HEAVY },
    { "San d'Orian Bow", 15, 524, HEAVY },
    { 'Longbow +1', 5, 524, HEAVY },
    { 'Longbow', 5, 540, HEAVY },
    { "Royal Archer's Longbow", 10, 540, HEAVY },
    { 'Power Bow', 16, 540, HEAVY },
    { 'Wurger', 21, 540, HEAVY },
    { 'Great Bow', 30, 540, HEAVY },
    { 'Battle Bow', 40, 540, HEAVY },
    { "Selene's Bow", 60, 540, 'RNG' },
    { 'Imperial Bow', 70, 540, HEAVY },
    { "Master Caster's Bow", 71, 540, nil },
    { 'Martial Bow', 72, 540, HEAVY },
    { 'Wolver Bow', 75, 540, nil },
    { 'Lamian Kaman -1', 75, 540, ARCHERS },
    { 'Failnaught', 69, 582, ARCHERS },
    { 'Cerberus Bow +1', 75, 582, nil },
    { 'Cerberus Bow', 75, 600, nil },
    { 'Sarnga', 59, 720, 'RNG' },
})

local arrows = gear_list({
    { 'Wooden Arrow', 1, 120 }, { 'Bone Arrow', 1, 120 }, { 'Crude Arrow', 1, 120 }, { 'Crude Arrow +1', 1, 120 },
    { 'Iron Arrow', 1, 120 }, { 'Silver Arrow', 1, 120 }, { 'Kabura Arrow', 1, 120 }, { 'Fire Arrow', 1, 120 },
    { 'Marid Arrow', 1, 120 }, { 'Paralysis Arrow', 1, 120 }, { 'Stone Arrow', 1, 120 },
})

local crossbows = gear_list({
    { 'Octant', 71, 194, 'THF/RNG' },
    { 'Lion Crossbow', 54, 260, CROSS },
    { 'Republic Crossbow', 15, 272, CROSS },
    { 'Bastokan Crossbow', 15, 280, CROSS },
    { 'Light Crossbow +1', 1, 280, CROSS },
    { 'Crossbow +1', 12, 280, CROSS },
    { 'Zamburak +1', 30, 280, CROSS },
    { 'Arbalest +1', 1, 280, CROSS },
    { 'Light Crossbow', 1, 288, CROSS },
    { 'Crossbow', 12, 288, CROSS },
    { "Legionnaire's Crossbow", 1, 288, CROSS },
    { 'Power Crossbow', 25, 288, CROSS },
    { 'Zamburak', 30, 288, CROSS },
    { 'Nous Arbalest', 1, 288, CROSS },
    { 'Rikonodo', 1, 288, CROSS },
    { "Thug's Zamburak", 1, 288, CROSS },
    { 'Killer Crossbow', 1, 288, CROSS },
    { 'Arbalest', 1, 288, CROSS },
    { 'Storm Zamburak', 70, 288, CROSS },
    { 'Grand Crossbow', 1, 288, CROSS },
})

local bolts = gear_list({
    { 'Bronze Bolt', 1, 192 }, { 'Crossbow Bolt', 1, 192 }, { 'Blind Bolt', 1, 192 }, { 'Acid Bolt', 1, 192 },
    { 'Sleep Bolt', 1, 192 }, { 'Bloody Bolt', 1, 192 }, { 'Holy Bolt', 1, 192 }, { 'Venom Bolt', 1, 192 },
    { 'Mythril Bolt', 1, 192 }, { 'Darksteel Bolt', 1, 192 },
})

local guns = gear_list({
    { 'Peacemaker', 72, 270, 'COR' },
    { "Mars's Hexagun +1", 30, 466, 'COR' },
    { 'Death Penalty', 75, 480, 'COR' },
    { 'Quicksilver', 75, 480, nil },
    { 'Military Gun', 30, 548, GUNNERS },
    { 'Musketeer Gun +2', 52, 548, 'RNG' },
    { 'Musketeer Gun +1', 52, 565, 'RNG' },
    { 'Silver Gun +1', 1, 582, nil },
    { "Bandit's Gun +1", 15, 582, GUNNERS },
    { "Pirate's Gun +1", 27, 582, GUNNERS },
    { 'Arquebus +1', 22, 582, GUNNERS },
    { 'Seadog Gun +1', 50, 582, GUNNERS },
    { 'Musketeer Gun', 50, 582, 'RNG' },
    { 'Matchlock Gun +1', 56, 582, 'RNG/COR' },
    { "Corsair's Gun +1", 75, 582, 'RNG/COR' },
    { 'Dragonmaw', 75, 590, 'RNG/COR' },
    { 'Troll Gun', 1, 600, nil },
    { 'Firefly', 5, 600, GUNNERS },
    { 'Hakenbuechse', 6, 600, GUNNERS },
    { "Bandit's Gun", 15, 600, GUNNERS },
    { 'Arquebus', 22, 600, GUNNERS },
    { "Pirate's Gun", 27, 600, GUNNERS },
    { 'Seadog Gun', 50, 600, GUNNERS },
    { 'Matchlock Gun', 56, 600, 'RNG/COR' },
    { "Magoichi's Gun", 65, 600, 'RNG' },
    { 'Imperial Gun', 71, 600, 'RNG' },
    { "Corsair's Gun", 75, 600, 'RNG/COR' },
    { 'Magnatus', 75, 600, 'RNG/COR' },
    { 'Marksman Gun', 75, 600, 'RNG' },
    { 'Martial Gun', 72, 612, 'RNG/COR' },
    { 'Culverin', 73, 760, 'RNG/COR' },
})

local bullets = gear_list({
    { 'Bronze Bullet', 1, 240 }, { 'Bullet', 1, 240 }, { 'Paktong Bullet', 1, 240 }, { 'Electrum Bullet', 1, 240 },
    { 'Iron Bullet', 1, 240 }, { 'Silver Bullet', 1, 240 }, { 'Steel Bullet', 1, 240 },
})

-- Throwing items go in the range slot (boomerangs) or the ammo slot (darts, shuriken, ...).
local throw_range = gear_list({
    { 'Ungur Boomerang', 70, 220, 'THF/NIN' },
    { 'Combat Caster\'s Boomerang +2', 43, 278, 'WAR/THF/RNG' },
    { 'Boomerang +1', 14, 286, 'WAR/THF/RNG' },
    { 'Wingedge +1', 24, 286, 'THF/NIN' },
    { "Combat Caster's Boomerang +1", 43, 286, 'WAR/THF/RNG' },
    { 'Rising Sun +1', 68, 286, 'THF/NIN/BLU/DNC' },
    { 'Boomerang', 14, 294, 'WAR/THF/RNG' },
    { 'Flame Boomerang', 19, 294, 'WAR/THF/RNG' },
    { 'Wingedge', 24, 294, 'THF/NIN' },
    { 'Long Boomerang', 33, 294, 'WAR/THF/RNG' },
    { "Combat Caster's Boomerang", 40, 294, 'WAR/THF/RNG' },
    { 'Light Boomerang', 60, 294, 'WAR/THF/RNG' },
    { 'Rising Sun', 68, 294, 'THF/NIN/BLU/DNC' },
    { 'Snakeeye', 75, 294, 'WAR/THF/RNG' },
    { 'Coarse Boomerang', 6, 323, 'WAR/THF/RNG' },
})

local throw_ammo = gear_list({
    { 'Dart', 7, 168, THROWER },
    { 'Hawkeye', 14, 168, THROWER },
    { 'Pinwheel', 24, 168, THROWER },
    { 'Hyo', 36, 168, THROWER },
    { 'Dart +1', 58, 168, THROWER },
    { 'Aht Urhgan Dart', 65, 168, THROWER },
    { 'Shuriken', 1, 192, 'NIN' },
    { 'Juji Shuriken', 23, 192, 'NIN' },
    { 'Manji Shuriken', 40, 192, 'NIN' },
    { 'Fuma Shuriken', 56, 192, 'NIN' },
    { 'Koga Shuriken', 75, 192, 'NIN' },
    { 'Astragalos', 50, 276, nil },
    { 'Grenade', 19, 300, 'WAR/THF/DRK/NIN' },
    { 'Quake Grenade', 32, 300, 'WAR/THF/DRK/NIN' },
})

-- Each skill lists gear "families": a weapon list and/or an ammo list that work together
-- (bows use arrows, crossbows use bolts, guns use bullets).
local ranged_gear = {
    archery      = { { weapons = bows, ammo = arrows } },
    marksmanship = { { weapons = crossbows, ammo = bolts }, { weapons = guns, ammo = bullets } },
    throwing     = { { weapons = throw_range }, { ammo = throw_ammo } },
}

-- Instruments the addon may equip, in order of preference (the first one found in your
-- inventory or wardrobes is used). Add or remove names to suit what you own.
local instruments = {
    stringed = {
        'Maple Harp', 'Maple Harp +1', 'Harp', 'Harp +1', 'Military Harp', 'Rose Harp', 'Rose Harp +1',
        'Lamia Harp', 'Ebony Harp', 'Ebony Harp +1', 'Ebony Harp +2', "Nursemaid's Harp", 'Mythic Harp',
        'Mythic Harp +1', 'Sorrowful Harp', 'Angel Lyre', 'Cythara Anglica', 'Cythara Anglica +1',
    },
    wind = {
        'Flute', 'Flute +1', 'Flute +2', 'Cornette', 'Cornette +1', 'Cornette +2', 'Piccolo', 'Piccolo +1',
        "Mary's Horn", 'Gemshorn', 'Gemshorn +1', "Royal Spearman's Horn", 'Siren Flute', 'Kingdom Horn',
        "San d'Orian Horn", 'Traversiere', 'Traversiere +1', 'Traversiere +2', 'Faerie Piccolo', 'Horn',
        'Horn +1', 'Oliphant', "Angel's Flute", 'Angel Flute +1', 'Storm Fife', 'Crumhorn', 'Crumhorn +1',
        'Crumhorn +2', 'Hamelin Flute', 'Iron Ram Horn', 'Frenzy Fife', "Harlequin's Horn", 'Cradle Horn',
        'Requiem Flute', 'Gjallarhorn',
    },
}

-- ==========================================
-- STATE
-- ==========================================
local running      = false
local resting      = false
local need_release = false
local active_mode  = 'enfeebling'
local active_pool  = {}
local spell_idx    = 1
local next_act     = 0
local status_text  = 'Idle'
local use_refresh  = { false } -- GUI checkbox: keep Refresh up while casting MP spells
local last_spell   = nil

-- Skill-up tracking, fed by the skill-up lines in chat (see text_in handler).
--   gained: total points gained since start, events: number of skill-up lines seen,
--   level: running estimate of the skill (from the game's value at start, then chat lines).
local track = { mode = nil, start_clock = 0, gained = 0, events = 0, level = nil }

-- ==========================================
-- HELPERS
-- ==========================================
local function print_msg(msg, color)
    print(string.format('\31\200[\31\05Skillup\31\200]%s %s', string.char(31, color or 1), msg))
end

-- Chat colors for each skill name (FFXI chat color indexes; tweak to taste).
local mode_color = {
    enfeebling = 39,
    dark      = 68,
    elemental = 123,
    divine    = 36,
    enhancing = 6,
    healing   = 2,
    summoning = 69,
    bard      = 141,
    stringed  = 141,
    wind      = 141,
    ninjutsu  = 57,
    blue      = 33,
    archery      = 31,
    marksmanship = 31,
    throwing     = 31,
}

-- Wraps text in the mode's chat color and resets the color afterward.
local function colorize(mode, text)
    local color = mode_color[mode]
    if (color == nil) then
        return text
    end
    return string.char(31, color) .. text .. string.char(31, 1)
end

-- The mode name in upper case, in its chat color.
local function skill_tag(mode)
    return colorize(mode, mode:upper())
end

local last_queue_at = 0 -- when the addon last sent a command (used by the auto cast delay)

local function queue(cmd)
    last_queue_at = os.clock()
    AshitaCore:GetChatManager():QueueCommand(1, cmd)
end

local function delay(seconds)
    next_act = os.clock() + seconds
end

-- Stops the loop, records why for the window, and optionally prints a chat message.
local function stop_mode(status, chat)
    running     = false
    resting     = false
    status_text = status
    if (chat ~= nil) then
        print_msg(chat)
    end
end

-- Spell IDs are looked up by name from the game's resource data (a name -> ID map built
-- once, on first use). A listed ID is only a fallback if the name can't be found.
local spell_ids_by_name = nil

local function resolve_spell_id(spell)
    if (spell_ids_by_name == nil) then
        spell_ids_by_name = {}
        local res = AshitaCore:GetResourceManager()
        for i = 1, 800 do
            local ok, r = pcall(function() return res:GetSpellById(i) end)
            if (ok and r ~= nil) then
                for lang = 0, 4 do
                    local ok2, nm = pcall(function() return r.Name[lang] end)
                    if (ok2 and type(nm) == 'string' and nm ~= '') then
                        spell_ids_by_name[nm:lower()] = i
                    end
                end
            end
        end
    end

    if (not spell.id_checked) then
        spell.id_checked = true
        local named = spell_ids_by_name[spell.name:lower()]
        if (named ~= nil) then
            spell.id = named
        end
    end
    return spell.id
end

-- True if the player's main or sub job is high enough to cast the spell.
local function can_cast_spell(player, spell)
    local id = resolve_spell_id(spell)
    if (id ~= nil and not player:HasSpell(id)) then
        return false
    end

    local req_main = spell.jobs[player:GetMainJob()]
    if (req_main ~= nil and player:GetMainJobLevel() >= req_main) then
        return true
    end

    if (spell.main_only) then
        return false
    end

    local req_sub = spell.jobs[player:GetSubJob()]
    if (req_sub ~= nil and player:GetSubJobLevel() >= req_sub) then
        return true
    end

    return false
end

local function build_spell_pool(mode)
    local pool   = {}
    local player = AshitaCore:GetMemoryManager():GetPlayer()
    if (player == nil or master_spells[mode] == nil) then
        return pool
    end

    for _, spell in ipairs(master_spells[mode]) do
        if (can_cast_spell(player, spell)) then
            table.insert(pool, spell)
        end
    end
    return pool
end

-- Combat skill ID used by each mode (for the skill-cap auto-stop).
local mode_skill = {
    enfeebling = 35, -- Enfeebling Magic
    dark      = 37, -- Dark Magic
    elemental = 36, -- Elemental Magic
    divine    = 32, -- Divine Magic
    enhancing = 34, -- Enhancing Magic
    healing   = 33, -- Healing Magic
    summoning = 38, -- Summoning Magic
    bard      = 40, -- Singing
    stringed  = 41, -- String Instrument
    wind      = 42, -- Wind Instrument
    ninjutsu  = 39, -- Ninjutsu
    blue      = 43, -- Blue Magic
    archery      = 25, -- Archery
    marksmanship = 26, -- Marksmanship
    throwing     = 27, -- Throwing
}

-- Lists the member names an API object exposes (best effort), for diagnostics.
local function list_keys(obj)
    local keys = {}
    local mt = getmetatable(obj)
    if (type(mt) == 'table') then
        for k, _ in pairs(mt) do
            table.insert(keys, tostring(k))
        end
        if (type(mt.__index) == 'table') then
            for k, _ in pairs(mt.__index) do
                table.insert(keys, tostring(k))
            end
        end
    end
    table.sort(keys)
    return #keys > 0 and table.concat(keys, ', ') or '(unknown)'
end

-- Reads the "capped" flag from a skill object without assuming how the API exposes it
-- (field vs. method). Returns true/false, or nil if no known accessor exists.
local function read_capped(skill)
    for _, key in ipairs({ 'Capped', 'IsCapped', 'GetCapped', 'GetIsCapped' }) do
        local ok, v = pcall(function() return skill[key] end)
        if (ok and v ~= nil) then
            if (type(v) == 'function') then
                local ok2, r = pcall(v, skill)
                if (ok2 and r ~= nil) then
                    return r == true or r == 1
                end
            else
                return v == true or v == 1
            end
        end
    end
    return nil
end

local capped_warned = false

-- Prints what the skill object exposes so the right accessor can be identified.
local function warn_capped_unavailable(skill)
    if (capped_warned) then
        return
    end
    capped_warned = true

    print_msg('Could not read skill cap; auto-stop at cap is disabled.')
    print_msg(string.format('Skill object exposes: %s', list_keys(skill)))
end

-- ------------------------------------------
-- Skill cap calculation (main job rank + main job level)
-- ------------------------------------------
-- Cap rules: levels 1-50 and 51-60 use formulas, 61-75 use a lookup table.
local cap_lo = { -- floor((L-1)*mult + base), levels 1-50
    ['A+'] = { 3.0, 6 }, ['A-'] = { 3.0, 6 },
    ['B+'] = { 2.9, 5 }, ['B'] = { 2.9, 5 }, ['B-'] = { 2.9, 5 },
    ['C+'] = { 2.8, 5 }, ['C'] = { 2.8, 5 }, ['C-'] = { 2.8, 5 },
    ['D']  = { 2.7, 4 }, ['E'] = { 2.5, 4 }, ['F'] = { 2.3, 4 },
}
local cap_mid = { -- floor((L-50)*mult + base), levels 51-60
    ['A+'] = { 5.0, 153 }, ['A-'] = { 5.0, 153 },
    ['B+'] = { 4.9, 147 }, ['B'] = { 4.9, 147 }, ['B-'] = { 4.9, 147 },
    ['C+'] = { 4.8, 142 }, ['C'] = { 4.8, 142 }, ['C-'] = { 4.8, 142 },
    ['D']  = { 4.7, 136 }, ['E'] = { 4.5, 126 }, ['F'] = { 4.3, 116 },
}
local cap_hi = { -- levels 61-75
    ['A+'] = { 207, 212, 217, 222, 227, 232, 236, 241, 246, 251, 256, 261, 266, 271, 276 },
    ['A-'] = { 207, 211, 215, 219, 223, 227, 231, 235, 239, 244, 249, 254, 259, 264, 269 },
    ['B+'] = { 199, 203, 207, 210, 214, 218, 221, 225, 229, 233, 237, 241, 246, 251, 256 },
    ['B']  = { 199, 202, 205, 208, 212, 215, 218, 221, 225, 228, 232, 236, 240, 245, 250 },
    ['B-'] = { 198, 201, 204, 206, 209, 212, 214, 217, 220, 223, 226, 229, 232, 236, 240 },
    ['C+'] = { 192, 195, 197, 200, 202, 205, 207, 210, 212, 215, 218, 221, 224, 227, 230 },
    ['C']  = { 192, 194, 196, 199, 201, 203, 205, 208, 210, 212, 214, 217, 219, 222, 225 },
    ['C-'] = { 192, 194, 196, 198, 200, 202, 204, 206, 208, 210, 212, 214, 216, 218, 220 },
    ['D']  = { 184, 186, 188, 190, 192, 194, 195, 197, 199, 201, 203, 205, 207, 208, 210 },
    ['E']  = { 172, 174, 176, 178, 180, 182, 184, 186, 188, 190, 192, 194, 196, 198, 200 },
    ['F']  = { 161, 163, 165, 167, 169, 171, 173, 175, 177, 179, 181, 183, 185, 187, 189 },
}

-- Skill rank by mode, then by main job ID. A missing entry means the cap is unknown.
local mode_rank = {
    enfeebling = { [3]='C',  [4]='C+', [5]='A+', [8]='C',  [20]='D'  },
    dark       = { [4]='A-', [5]='E',  [8]='A-', [20]='D'  },
    elemental  = { [4]='A+', [5]='C+', [8]='B+', [20]='D'  },
    divine     = { [3]='A-', [5]='E',  [7]='B+', [20]='D'  },
    enhancing  = { [3]='C+', [4]='E',  [5]='B+', [7]='D',  [20]='D' },
    healing    = { [3]='A+', [5]='C-', [7]='C'  },
    summoning  = { [15]='A-' },
    bard       = { [10]='C' },
    stringed   = { [10]='C' },
    wind       = { [10]='C' },
    ninjutsu   = { [13]='A-' }, --NIN has A- during era and current retail -Dexee
    blue       = { [16]='A+' },
    archery      = { [1]='D', [5]='D', [6]='C-', [11]='A-', [12]='C+', [13]='E' }, --RNG is A- in era. -Dexee
    marksmanship = { [1]='D', [6]='C+', [8]='E', [11]='A-', [13]='C', [17]='B' }, --RNG is A- in era. -Dexee
    throwing     = { [1]='D', [2]='E', [3]='E', [4]='D', [5]='F', [6]='D', [10]='E', [11]='C-',
                     [12]='C+', [13]='A-', [17]='C+', [18]='C+', [19]='C+', [20]='D' },
}

-- Skill cap for a mode at the given main job and level (nil if unknown or above level 75).
local function skill_cap(mode, job, level)
    local ranks = mode_rank[mode]
    local rank  = ranks ~= nil and ranks[job] or nil
    if (rank == nil or level == nil or level < 1 or level > 75) then
        return nil
    end

    if (level <= 50) then
        local r = cap_lo[rank]
        return math.floor((level - 1) * r[1] + r[2])
    elseif (level <= 60) then
        local r = cap_mid[rank]
        return math.floor((level - 50) * r[1] + r[2])
    end
    return cap_hi[rank][level - 60]
end

-- Best-effort read of the current skill level (field or method); nil if unavailable.
local function read_skill_level(skill)
    for _, key in ipairs({ 'Skill', 'GetSkill' }) do
        local ok, v = pcall(function() return skill[key] end)
        if (ok and v ~= nil) then
            if (type(v) == 'function') then
                local ok2, r = pcall(v, skill)
                if (ok2 and type(r) == 'number') then
                    return r
                end
            elseif (type(v) == 'number') then
                return v
            end
        end
    end
    return nil
end

-- Returns skill level (or nil) and the capped flag (true/false, or nil if unreadable).
local function get_skill_info(player, mode)
    local skill_id = mode_skill[mode]
    if (skill_id == nil) then
        return nil, nil
    end
    local ok, skill = pcall(function() return player:GetCombatSkill(skill_id) end)
    if (not ok or skill == nil) then
        return nil, nil
    end
    return read_skill_level(skill), read_capped(skill)
end

-- True if the mode's skill is at the cap for the current job/level.
-- Never errors: if the cap can't be read, returns false (loop keeps running).
local function is_skill_capped(player, mode)
    local skill_id = mode_skill[mode]
    if (player == nil or skill_id == nil) then
        return false
    end

    local ok, skill = pcall(function() return player:GetCombatSkill(skill_id) end)
    if (not ok or skill == nil) then
        return false
    end

    local capped = read_capped(skill)
    if (capped == nil) then
        -- No capped flag: fall back to comparing the skill level with the computed cap.
        local level = read_skill_level(skill)
        if (level == nil and track.mode == mode and track.level ~= nil) then
            level = math.floor(track.level)
        end
        local cap   = skill_cap(mode, player:GetMainJob(), player:GetMainJobLevel())
        if (level ~= nil and cap ~= nil) then
            return level >= cap
        end
        warn_capped_unavailable(skill)
        return false
    end
    return capped
end

-- Best-effort read of the blue magic spells currently SET. Returns a set of lowercase
-- spell names, or nil if the game's set list can't be read through any known accessor.
local blue_set_accessors = { 'GetBlueMagicSpells', 'GetSetBlueMagic', 'GetBlueSpells', 'GetSetSpells' }
local blue_set_warned = false

local function read_equipped_blue_spells(player)
    for _, fname in ipairs(blue_set_accessors) do
        local ok, result = pcall(function() return player[fname](player) end)
        if (ok and type(result) == 'table') then
            local set = {}
            for _, v in pairs(result) do
                if (type(v) == 'string') then
                    set[v:lower()] = true
                elseif (type(v) == 'number' and v > 0) then
                    -- Set lists may hold raw spell IDs or IDs offset by 512.
                    for _, spell in ipairs(master_spells.blue) do
                        local id = resolve_spell_id(spell)
                        if (id ~= nil and (v == id or v + 512 == id)) then
                            set[spell.name:lower()] = true
                        end
                    end
                end
            end
            return set
        end
    end

    if (not blue_set_warned) then
        blue_set_warned = true
        print_msg('Could not read your set blue magic; unable to verify the rotation.')
        print_msg(string.format('Player object exposes: %s', list_keys(player)))
    end
    return nil
end

-- True while every spell in the running blue pool is still set. Returns true when the set
-- can't be read (nothing to verify against).
local function blue_spells_still_set(player, pool)
    local equipped = read_equipped_blue_spells(player)
    if (equipped == nil) then
        return true
    end
    for _, spell in ipairs(pool) do
        if (not equipped[spell.name:lower()]) then
            return false
        end
    end
    return true
end

-- Compares the ideal blue magic rotation with what is learned and set. Prints guidance
-- when the rotation is not ideal. Returns the pool to cast (empty if none is usable).
local function check_blue_rotation(player)
    if (player == nil or player:GetMainJob() ~= 16) then
        print_msg(string.format('[%s] needs Blue Mage as your main job.', skill_tag('blue')))
        return {}
    end

    local mlvl = player:GetMainJobLevel()
    local eligible, unlearned = {}, {}
    for _, spell in ipairs(master_spells.blue) do
        if (mlvl >= spell.jobs[16]) then
            local id = resolve_spell_id(spell)
            if (id ~= nil and not player:HasSpell(id)) then
                table.insert(unlearned, spell.name)
            else
                table.insert(eligible, spell)
            end
        end
    end

    local ideal_names = {}
    for _, spell in ipairs(eligible) do
        table.insert(ideal_names, spell.name)
    end

    if (#unlearned > 0) then
        print_msg(string.format('[%s] Not learned yet: %s.', skill_tag('blue'), table.concat(unlearned, ', ')))
    end

    local equipped = read_equipped_blue_spells(player)
    if (equipped == nil) then
        if (#ideal_names > 0) then
            print_msg(string.format('[%s] Make sure these are set for the ideal rotation: %s.', skill_tag('blue'), table.concat(ideal_names, ', ')))
        end
        return eligible
    end

    local pool, missing = {}, {}
    for _, spell in ipairs(eligible) do
        if (equipped[spell.name:lower()]) then
            table.insert(pool, spell)
        else
            table.insert(missing, spell.name)
        end
    end

    if (#missing > 0) then
        print_msg(string.format('[%s] Ideal rotation not met. Not set: %s.', skill_tag('blue'), table.concat(missing, ', ')))
    end
    if (#pool == 0) then
        print_msg(string.format('[%s] None of the ideal spells are set. Set them, then /blue start.', skill_tag('blue')))
    end
    return pool
end

-- Display order for listing modes (pairs() on a hash has no stable order).
local mode_order = { 'enfeebling', 'dark', 'elemental', 'divine', 'enhancing', 'healing', 'summoning', 'bard', 'stringed', 'wind', 'ninjutsu', 'blue', 'archery', 'marksmanship', 'throwing' }

-- Job change detection: if your main or sub job changes while the loop is running, the
-- spell pool is no longer valid, so the loop stops (the window shows why).
local job_poll_interval = 1.0   -- seconds between job checks
local last_main         = nil
local last_sub          = nil
local next_job_poll     = 0

local function check_job_change()
    local now = os.clock()
    if (now < next_job_poll) then
        return
    end
    next_job_poll = now + job_poll_interval

    local player = AshitaCore:GetMemoryManager():GetPlayer()
    if (player == nil) then
        return
    end

    local main = player:GetMainJob()
    local sub  = player:GetSubJob()
    if (main == 0) then
        return -- logged out or zoning; wait for valid data
    end

    if (last_main == nil) then
        last_main, last_sub = main, sub
    elseif (main ~= last_main or sub ~= last_sub) then
        last_main, last_sub = main, sub
        if (running) then
            stop_mode('Stopped: job changed')
        end
    end
end

-- Pick the next spell off recast, advancing the rotation. Returns nil if all are on cooldown.
local function pick_spell(recast)
    for _ = 1, #active_pool do
        local candidate = active_pool[spell_idx]
        spell_idx = (spell_idx % #active_pool) + 1

        if (candidate.id == nil or recast:GetSpellTimer(candidate.id) == 0) then
            return candidate
        end
    end
    return nil
end

-- Handles the resting state. Returns true if the loop should skip this frame.
local function handle_resting(current_mp, current_mpp, status)
    if (resting) then
        if (current_mpp >= resume_mp_pct) then
            if (status == STATUS_RESTING) then
                queue('/heal') -- toggles rest off
            end
            resting     = false
            status_text = 'Running'
            delay(2.0)
        elseif (status ~= STATUS_RESTING) then
            queue('/heal')
            delay(2.0)
        else
            delay(3.0)
        end
        return true
    end

    -- Low-level characters can have less total MP than min_mp_to_rest, which would keep them
    -- resting forever. Cap the threshold at half of max MP (worked out from MP and MP %).
    local threshold = min_mp_to_rest
    if (current_mpp > 0) then
        local max_mp = current_mp * 100 / current_mpp
        threshold = math.min(min_mp_to_rest, math.floor(max_mp * 0.5))
    end

    if (current_mp < threshold) then
        if (active_mode == 'summoning' and need_release) then
            queue('/pet Release <me>')
            need_release = false
            delay(2.0)
            return true
        end
        resting     = true
        status_text = 'Resting (low MP)'
        delay(1.5)
        return true
    end

    return false
end

-- ------------------------------------------
-- Optional Refresh upkeep
-- ------------------------------------------
local REFRESH_BUFF_ID     = 43
local REFRESH_MP_COST     = 40
local refresh_fallback    = 120 -- seconds to wait before recasting if buffs can't be read
local refresh_cast_at     = -1000
local refresh_spell       = { name = 'Refresh', id = 109, target = '<me>', jobs = { [5]=41 } }

-- True/false if the buff is on, or nil if the buff list can't be read.
local function has_buff(player, buff_id)
    local ok, buffs = pcall(function() return player:GetBuffs() end)
    if (not ok or buffs == nil) then
        return nil
    end

    for i = 0, 31 do
        local ok2, v = pcall(function() return buffs[i] end)
        if (ok2 and v == buff_id) then
            return true
        end
    end
    if (type(buffs) == 'table') then
        for _, v in pairs(buffs) do
            if (v == buff_id) then
                return true
            end
        end
    end
    return false
end

-- If enabled and available, queues Refresh when it isn't active. Returns true if it cast.
local function try_refresh(player, recast, current_mp)
    if (not use_refresh[1] or no_mp_modes[active_mode] or current_mp < REFRESH_MP_COST) then
        return false
    end
    if (not can_cast_spell(player, refresh_spell)) then
        return false
    end
    if (recast:GetSpellTimer(refresh_spell.id) ~= 0) then
        return false
    end

    local active = has_buff(player, REFRESH_BUFF_ID)
    if (active == nil) then
        active = (os.clock() - refresh_cast_at) < refresh_fallback
    end
    if (active) then
        return false
    end

    status_text    = 'Casting Refresh'
    last_spell     = 'Refresh'
    refresh_cast_at = os.clock()
    queue(string.format('/ma "%s" %s', refresh_spell.name, refresh_spell.target))
    delay(cast_delay_slider[1])
    return true
end

-- ------------------------------------------
-- Instrument lookup (string / wind instrument modes)
-- ------------------------------------------
local item_name_cache = {} -- item ID -> set of lowercase names in every language

local function item_names(id)
    local cached = item_name_cache[id]
    if (cached ~= nil) then
        return cached
    end

    local names = {}
    local res = AshitaCore:GetResourceManager()
    local ok, r = pcall(function() return res:GetItemById(id) end)
    if (ok and r ~= nil) then
        for lang = 0, 4 do
            local ok2, nm = pcall(function() return r.Name[lang] end)
            if (ok2 and type(nm) == 'string' and nm ~= '') then
                names[nm:lower()] = true
            end
        end
    end
    item_name_cache[id] = names
    return names
end

-- How many items the last bag scan saw. If this is 0 the bags could not be read at all, and
-- the gear checks are skipped (you are then asked to equip the gear yourself).
local last_scan_count = -1

local function scan_failed()
    return last_scan_count == 0
end

-- Size of a bag. The API method name differs between versions, so try the known ones and
-- fall back to 80 slots (the standard size) if none of them answers.
local function container_size(inv, container)
    for _, fname in ipairs({ 'GetContainerCountMax', 'GetContainerItemsMax' }) do
        local ok, n = pcall(function() return inv[fname](inv, container) end)
        if (ok and type(n) == 'number' and n > 0) then
            return n
        end
    end
    return 80
end

local scan_warned = false

-- Returns a set of the lowercase names of every item in the inventory and wardrobes.
local function get_owned_names()
    local owned = {}
    local inv   = AshitaCore:GetMemoryManager():GetInventory()
    last_scan_count = 0
    if (inv == nil) then
        return owned
    end

    for _, container in ipairs({ 0, 8, 10, 11, 12, 13, 14, 15, 16 }) do
        local max = container_size(inv, container)
        for slot = 0, max do
            local oki, item = pcall(function() return inv:GetContainerItem(container, slot) end)
            if (oki and item ~= nil) then
                local id = item.Id
                if (type(id) == 'number' and id > 0 and id < 65535) then
                    last_scan_count = last_scan_count + 1
                    for name, _ in pairs(item_names(id)) do
                        owned[name] = true
                    end
                end
            end
        end
    end

    if (last_scan_count == 0 and not scan_warned) then
        scan_warned = true
        print_msg('Could not read any items from your bags.')
        print_msg(string.format('Inventory object exposes: %s', list_keys(inv)))
    end
    return owned
end

-- First name in `list` (by preference order) that is in the owned set, or nil.
local function first_owned(list, owned)
    if (list == nil) then
        return nil
    end
    for _, name in ipairs(list) do
        if (owned[name:lower()]) then
            return name
        end
    end
    return nil
end

-- Returns the name of the first instrument of this type (by preference order) found in
-- the inventory or wardrobes, or nil if none is found.
local function find_instrument(kind)
    return first_owned(instruments[kind], get_owned_names())
end

-- Lowest-delay entry (ties: lower level) that you own and that your main job and level can
-- equip, or nil if there is none.
local function best_owned(entries, owned, job, level)
    local best = nil
    for _, e in ipairs(entries) do
        local level_ok = (level == nil) or (e.level <= level)
        local job_ok   = (e.jobs == nil) or (job == nil) or (e.jobs[job] == true)
        if (owned[e.name:lower()] and level_ok and job_ok) then
            if (best == nil or e.delay < best.delay or (e.delay == best.delay and e.level < best.level)) then
                best = e
            end
        end
    end
    return best
end

-- Returns { weapon = name|nil, ammo = name|nil } for the lowest-delay gear you own for this
-- ranged skill, or nil if you own none that works.
local function find_ranged_gear(mode)
    local families = ranged_gear[mode]
    if (families == nil) then
        return nil
    end

    local job, level = nil, nil
    local player = AshitaCore:GetMemoryManager():GetPlayer()
    if (player ~= nil) then
        job, level = player:GetMainJob(), player:GetMainJobLevel()
    end

    local owned = get_owned_names()
    local choice, choice_delay = nil, nil
    for _, family in ipairs(families) do
        local w = family.weapons ~= nil and best_owned(family.weapons, owned, job, level) or nil
        local a = family.ammo ~= nil and best_owned(family.ammo, owned, job, level) or nil
        local complete = (family.weapons == nil or w ~= nil) and (family.ammo == nil or a ~= nil)
        if (complete) then
            local d = (w ~= nil) and w.delay or a.delay
            if (choice == nil or d < choice_delay) then
                choice       = { weapon = w ~= nil and w.name or nil, ammo = a ~= nil and a.name or nil }
                choice_delay = d
            end
        end
    end
    return choice
end

-- Starts a mode (used by both the chat commands and the window's buttons).
local function start_mode(mode)
    local player = AshitaCore:GetMemoryManager():GetPlayer()

    local pool
    if (mode == 'blue') then
        pool = check_blue_rotation(player)
    else
        pool = build_spell_pool(mode)
    end

    if (#pool == 0) then
        if (mode ~= 'blue') then
            print_msg(string.format('No learned/usable [%s] spells available for your current job!', skill_tag(mode)))
        end
        status_text = 'Not started: no usable spells'
        return
    end

    -- String / wind instrument modes need an instrument of that type to equip.
    local instrument = nil
    if (mode == 'stringed' or mode == 'wind') then
        instrument = find_instrument(mode)
        if (instrument == nil) then
            if (scan_failed()) then
                print_msg(string.format('[%s] Could not read your bags; make sure a %s instrument is equipped.', skill_tag(mode), mode))
            else
                print_msg(string.format('[%s] No %s instrument found in your inventory or wardrobes (%d items checked).', skill_tag(mode), mode, last_scan_count))
                status_text = 'Not started: no instrument'
                return
            end
        end
    end

    -- Ranged modes need a matching weapon and/or ammo to equip.
    local gear = nil
    if (ranged_gear[mode] ~= nil) then
        gear = find_ranged_gear(mode)
        if (gear == nil) then
            if (scan_failed()) then
                print_msg(string.format('[%s] Could not read your bags; make sure your ranged weapon and ammo are equipped.', skill_tag(mode)))
            else
                print_msg(string.format('[%s] No usable ranged gear found in your inventory or wardrobes (%d items checked).', skill_tag(mode), last_scan_count))
                status_text = 'Not started: no ranged gear'
                return
            end
        end
    end

    if (is_skill_capped(player, mode)) then
        status_text = 'Not started: skill capped'
        return
    end

    active_mode  = mode
    active_pool  = pool
    running      = true
    resting      = false
    need_release = false
    spell_idx    = 1
    last_spell   = nil
    status_text  = 'Running'
    next_act     = os.clock()

    if (instrument ~= nil) then
        queue(string.format('/equip range "%s"', instrument))
        status_text = 'Equipping ' .. instrument
        delay(3.0)
    end

    if (gear ~= nil) then
        if (gear.weapon ~= nil) then
            queue(string.format('/equip range "%s"', gear.weapon))
        end
        if (gear.ammo ~= nil) then
            queue(string.format('/equip ammo "%s"', gear.ammo))
        end
        status_text = 'Equipping ranged gear'
        delay(4.0)
    end

    local start_level = get_skill_info(player, mode)
    track = { mode = mode, start_clock = os.clock(), gained = 0, events = 0, level = start_level }

end

-- ==========================================
-- GUI (toggle with /skillup)
-- ==========================================
local gui = {
    visible   = { false },
    info      = {},
    info_at   = 0,
    logged_in  = false,
    refresh_ok = false,
    err_shown  = false,
}

local COLOR_GREEN  = { 0.40, 1.00, 0.40, 1.0 }
local COLOR_YELLOW = { 1.00, 0.85, 0.30, 1.0 }
local COLOR_RED    = { 1.00, 0.45, 0.45, 1.0 }
local COLOR_GRAY   = { 0.65, 0.65, 0.65, 1.0 }

-- Sorts a mode's spells into usable and blocked (with the reason) for the current job.
local function get_mode_info(player, mode)
    local mjob, mlvl = player:GetMainJob(), player:GetMainJobLevel()
    local sjob, slvl = player:GetSubJob(), player:GetSubJobLevel()
    local info = { mode = mode, relevant = 0, usable = {}, blocked = {} }
    local equipped = nil

    for _, spell in ipairs(master_spells[mode]) do
        local req_main = spell.jobs[mjob]
        local req_sub  = (not spell.main_only) and spell.jobs[sjob] or nil
        if (req_main ~= nil or req_sub ~= nil) then
            info.relevant = info.relevant + 1
            local level_ok = (req_main ~= nil and mlvl >= req_main) or (req_sub ~= nil and slvl >= req_sub)
            if (not level_ok) then
                local need = math.min(req_main or 999, req_sub or 999)
                table.insert(info.blocked, { name = spell.name, why = string.format('needs Lv%d', need) })
            else
                local id = resolve_spell_id(spell)
                if (id ~= nil and not player:HasSpell(id)) then
                    table.insert(info.blocked, { name = spell.name, why = 'not learned' })
                else
                    local is_set = true
                    if (mode == 'blue') then
                        if (equipped == nil) then
                            equipped = read_equipped_blue_spells(player) or false
                        end
                        if (equipped and not equipped[spell.name:lower()]) then
                            is_set = false
                        end
                    end
                    if (is_set) then
                        table.insert(info.usable, spell.name)
                    else
                        table.insert(info.blocked, { name = spell.name, why = 'not set' })
                    end
                end
            end
        end
    end

    if ((mode == 'stringed' or mode == 'wind') and #info.usable > 0 and find_instrument(mode) == nil and not scan_failed()) then
        info.disabled_reason = string.format('No %s instrument found in your inventory or wardrobes (%d items checked).', mode, last_scan_count)
        table.insert(info.blocked, 1, { name = 'Instrument', why = 'none found' })
    end

    if (ranged_gear[mode] ~= nil and #info.usable > 0 and find_ranged_gear(mode) == nil and not scan_failed()) then
        info.disabled_reason = string.format('No usable ranged gear found in your inventory or wardrobes (%d items checked).\nSee the ranged_gear list at the top of the script.', last_scan_count)
        table.insert(info.blocked, 1, { name = 'Gear', why = 'none found' })
    end

    if (info.relevant > 0) then
        info.level, info.capped = get_skill_info(player, mode)
        if (info.level == nil and track.mode == mode and track.level ~= nil) then
            info.level = math.floor(track.level)
        end
        info.cap = skill_cap(mode, mjob, mlvl)
        if (info.capped == nil and info.level ~= nil and info.cap ~= nil) then
            info.capped = info.level >= info.cap
        end
    end
    return info
end

local function refresh_gui_info()
    gui.info_at = os.clock()
    gui.info    = {}

    local player = AshitaCore:GetMemoryManager():GetPlayer()
    if (player == nil or player:GetMainJob() == 0) then
        gui.logged_in = false
        return
    end
    gui.logged_in  = true
    gui.refresh_ok = can_cast_spell(player, refresh_spell)

    for _, mode in ipairs(mode_order) do
        local info = get_mode_info(player, mode)
        if (info.relevant > 0) then
            table.insert(gui.info, info)
        end
    end
end

local function get_window_width()
    local ok, w = pcall(function() return imgui.GetWindowWidth() end)
    if (ok and type(w) == 'number') then
        return w
    end
    return 520
end

local BUTTON_GRAY = { 0.20, 0.20, 0.20, 0.85 }
local TEXT_GRAY   = { 0.55, 0.55, 0.55, 1.00 }

-- A grayed-out, unclickable button with an explanatory tooltip on hover.
local function draw_disabled_button(label, tip)
    local pushes = 0
    local styles = {
        { ImGuiCol_Button,        BUTTON_GRAY },
        { ImGuiCol_ButtonHovered, BUTTON_GRAY },
        { ImGuiCol_ButtonActive,  BUTTON_GRAY },
        { ImGuiCol_Text,          TEXT_GRAY },
    }
    for _, st in ipairs(styles) do
        if (pcall(function() imgui.PushStyleColor(st[1], st[2]) end)) then
            pushes = pushes + 1
        end
    end

    pcall(function() imgui.Button(label, { 150, 0 }) end)

    if (pushes > 0) then
        imgui.PopStyleColor(pushes)
    end

    if (tip ~= nil) then
        pcall(function()
            if (imgui.IsItemHovered()) then
                imgui.SetTooltip(tip)
            end
        end)
    end
end

-- Why a mode's button is disabled, as tooltip text.
local function disabled_tip(info, locked)
    if (locked) then
        return 'Stop the running mode first.'
    end
    if (info.disabled_reason ~= nil) then
        return info.disabled_reason
    end
    local lines = { 'No usable spells right now:' }
    for i, b in ipairs(info.blocked) do
        if (i > 8) then
            table.insert(lines, '  ...')
            break
        end
        table.insert(lines, string.format('  %s: %s', b.name, b.why))
    end
    return table.concat(lines, '\n')
end

local function format_duration(minutes)
    local total = math.floor(minutes + 0.5)
    if (total < 1) then
        return 'under a minute'
    end
    local h, m = math.floor(total / 60), total % 60
    if (h > 0) then
        return string.format('%dh %dm', h, m)
    end
    return string.format('%d min', m)
end

-- Local PC clock time that is `minutes` from now, e.g. "9:47 PM" (with the weekday if it's another day).
local function format_clock(minutes)
    local t    = os.time() + math.floor(minutes * 60)
    local text = (os.date('%I:%M %p', t):gsub('^0', ''))
    if (os.date('%Y%m%d', t) ~= os.date('%Y%m%d')) then
        text = os.date('%a ', t) .. text
    end
    return text
end

-- Draws the rate / time-to-cap lines for the running mode.
local function draw_eta()
    if (track.mode ~= active_mode) then
        return
    end

    local cap = nil
    for _, info in ipairs(gui.info) do
        if (info.mode == active_mode) then
            cap = info.cap
        end
    end

    if (cap == nil) then
        imgui.TextColored(COLOR_GRAY, 'Time to cap: unknown (cap not known for this job/level)')
        return
    end
    if (track.level ~= nil and track.level >= cap) then
        imgui.TextColored(COLOR_YELLOW, 'Skill is capped')
        return
    end

    local elapsed = (os.clock() - track.start_clock) / 60
    if (track.events < 2 or track.gained <= 0 or elapsed <= 0) then
        imgui.TextColored(COLOR_GRAY, 'Time to cap: calculating... (needs a few skill-ups)')
        return
    end

    local rate = track.gained / elapsed
    if (track.level == nil) then
        imgui.TextColored(COLOR_GRAY, 'Time to cap: waiting for your skill level (shown at the next level-up)')
        return
    end

    local minutes = (cap - track.level) / rate
    imgui.TextColored(COLOR_GREEN, string.format('Time to cap: ~%s (capped around %s)', format_duration(minutes), format_clock(minutes)))
end

local function draw_skillup_tab()
    if (os.clock() - gui.info_at > 1.0) then
        refresh_gui_info()
    end

    if (not gui.logged_in) then
        imgui.Text('Log in to a character to use SkillUp.')
        return
    end

    -- Status
    local color = COLOR_GRAY
    if (running) then
        color = resting and COLOR_YELLOW or COLOR_GREEN
    end
    imgui.Text('Status:')
    imgui.SameLine()
    imgui.TextColored(color, status_text)

    -- Optional Refresh upkeep, top right
    local width = get_window_width()
    imgui.SameLine(math.max(width - 210, 220))
    if (gui.refresh_ok) then
        imgui.Checkbox('Keep Refresh up##refresh', use_refresh)
    else
        imgui.TextColored(COLOR_GRAY, 'Refresh unavailable')
    end

    if (running) then
        local nxt = active_pool[spell_idx]
        imgui.Text(string.format('Mode: %s', active_mode:upper()))
        imgui.Text(string.format('Last cast: %s', last_spell or '-'))
        imgui.SameLine(260)
        imgui.Text(string.format('Next: %s', nxt ~= nil and nxt.name or '-'))
        draw_eta()
    end

    -- MP
    local party = AshitaCore:GetMemoryManager():GetParty()
    if (party ~= nil) then
        local mp, mpp = party:GetMemberMP(0), party:GetMemberMPPercent(0)
        -- Bar color by MP %: red up to 33%, orange up to 66%, green above.
        local bar_color = { 0.30, 0.80, 0.30, 1.0 }
        if (mpp <= 33) then
            bar_color = { 0.90, 0.25, 0.25, 1.0 }
        elseif (mpp <= 66) then
            bar_color = { 1.00, 0.60, 0.15, 1.0 }
        end
        local pushed = pcall(function() imgui.PushStyleColor(ImGuiCol_PlotHistogram, bar_color) end)
        pcall(function() imgui.ProgressBar(mpp / 100, { -1, 0 }) end)
        if (pushed) then
            imgui.PopStyleColor()
        end
        imgui.Text(string.format('MP: %d (%d%%)', mp, mpp))
    end

    -- Cast delay: type a value (or use the +/- buttons), right-aligned on the MP row
    imgui.SameLine(math.max(get_window_width() - 255, 150))
    imgui.TextColored(COLOR_GRAY, 'Cast delay')
    imgui.SameLine()
    pcall(function() imgui.SetNextItemWidth(125) end)
    local typed = pcall(function() imgui.InputFloat('##cast_delay', cast_delay_slider, 0.05, 0.5, '%.2f') end)
    if (not typed) then
        pcall(function() imgui.SliderFloat('##cast_delay', cast_delay_slider, DELAY_MIN, DELAY_MAX, '%.2fs') end)
    end

    -- Keep the value within limits once you've finished typing.
    local editing = false
    pcall(function() editing = imgui.IsItemActive() end)
    if (not editing) then
        cast_delay_slider[1] = math.max(DELAY_MIN, math.min(cast_delay_slider[1], DELAY_MAX))
    end

    pcall(function()
        if (imgui.IsItemHovered()) then
            imgui.SetTooltip(string.format('Seconds to wait between casts (%.1f - %.1f). Type a value.\nRaised by %.2fs automatically when the game says\n"You must wait longer to perform that action."', DELAY_MIN, DELAY_MAX, DELAY_STEP))
        end
    end)

    -- Modes
    imgui.Separator()
    imgui.Text('Modes for your current job')
    if (#gui.info == 0) then
        imgui.TextColored(COLOR_GRAY, 'No skillup modes are available for this job.')
    end

    for _, info in ipairs(gui.info) do
        local mode      = info.mode
        local is_active = running and active_mode == mode
        local locked    = running and not is_active -- another mode is running

        local label = string.format('%s %s##btn_%s', is_active and 'Stop' or 'Start', mode:upper(), mode)
        local disabled = (not is_active) and (locked or #info.usable == 0 or info.disabled_reason ~= nil)

        if (disabled) then
            draw_disabled_button(label, disabled_tip(info, locked))
        elseif (imgui.Button(label, { 150, 0 })) then
            if (is_active) then
                stop_mode('Stopped')
            else
                start_mode(mode)
            end
        end

        imgui.SameLine(190)
        local count_text = string.format('%d/%d spells', #info.usable, info.relevant)
        if (ranged_gear[mode] ~= nil) then
            count_text = (#info.usable > 0 and info.disabled_reason == nil) and 'gear ready' or 'no gear'
        end
        imgui.TextColored(disabled and COLOR_GRAY or COLOR_GREEN, count_text)

        -- Skill: current level / cap for your main job and level
        imgui.SameLine(330)
        local skill_text = string.format('Skill %s / %s', info.level ~= nil and tostring(info.level) or '?', info.cap ~= nil and tostring(info.cap) or '?')
        if (info.capped == true) then
            skill_text = skill_text .. ' (capped)'
        end
        local skill_color = COLOR_GRAY
        if (not locked) then
            skill_color = (info.capped == true) and COLOR_YELLOW or COLOR_GREEN
            if (info.capped == nil) then
                skill_color = COLOR_GRAY
            end
        end
        imgui.TextColored(skill_color, skill_text)
    end

    -- Spell details
    imgui.Separator()
    if (imgui.CollapsingHeader('Spell details')) then
        for _, info in ipairs(gui.info) do
            imgui.Text(string.format('%s (%d/%d usable)', info.mode:upper(), #info.usable, info.relevant))
            if (#info.usable > 0) then
                imgui.TextColored(COLOR_GREEN, '  Usable: ' .. table.concat(info.usable, ', '))
            end
            for _, b in ipairs(info.blocked) do
                imgui.TextColored(COLOR_RED, string.format('  %s: %s', b.name, b.why))
            end
        end
    end
end

-- ==========================================
-- WEAPON BREAK TAB: auto weapon skill + skillchain planner
-- ==========================================
-- BEGIN WS DATA
local ws_types = { 'Hand-to-Hand', 'Dagger', 'Sword', 'Great Sword', 'Axe', 'Great Axe', 'Scythe',
                   'Polearm', 'Katana', 'Great Katana', 'Club', 'Staff', 'Archery', 'Marksmanship' }

-- Combat skill ID of each weapon type (used to detect the equipped weapon).
local ws_skill_ids = {
    [1] = 'Hand-to-Hand', [2] = 'Dagger', [3] = 'Sword', [4] = 'Great Sword', [5] = 'Axe',
    [6] = 'Great Axe', [7] = 'Scythe', [8] = 'Polearm', [9] = 'Katana', [10] = 'Great Katana',
    [11] = 'Club', [12] = 'Staff', [25] = 'Archery', [26] = 'Marksmanship',
}

-- Rows are 'Weapon Skill|Property/Property/Property'.
local function ws_list(rows)
    local out = {}
    for _, row in ipairs(rows) do
        local name, props = row:match('^(.-)|(.*)$')
        local list = {}
        for prop in props:gmatch('[^/]+') do
            table.insert(list, prop)
        end
        table.insert(out, { name = name, props = list })
    end
    return out
end

local ws_db = {
    ['Hand-to-Hand'] = ws_list({
        'Combo|Impaction', 'Shoulder Tackle|Reverberation/Impaction', 'One Inch Punch|Compression',
        'Backhand Blow|Detonation', 'Raging Fists|Impaction', 'Spinning Attack|Liquefaction/Impaction',
        'Howling Fist|Transfixion/Impaction', 'Dragon Kick|Fragmentation', 'Asuran Fists|Gravitation/Liquefaction',
        'Tornado Kick|Induration/Impaction/Detonation', 'Final Heaven|Light/Fusion', "Ascetic's Fury|Fusion/Transfixion",
        'Stringing Pummel|Gravitation/Liquefaction', 'Victory Smite|Light/Fragmentation', 'Shijin Spiral|Fusion/Reverberation',
    }),
    ['Dagger'] = ws_list({
        'Wasp Sting|Scission', 'Viper Bite|Scission', 'Shadowstitch|Reverberation', 'Gust Slash|Detonation',
        'Cyclone|Detonation', 'Energy Steal|', 'Energy Drain|', 'Dancing Edge|Scission/Detonation',
        'Shark Bite|Fragmentation', 'Evisceration|Gravitation/Transfixion', 'Aeolian Edge|Scission/Detonation/Impaction',
        'Mercy Stroke|Darkness/Gravitation', 'Mandalic Stab|Fusion/Compression', 'Mordant Rime|Fragmentation/Distortion',
        'Pyrrhic Kleos|Distortion/Scission', "Rudra's Storm|Darkness/Distortion", 'Exenterator|Fragmentation/Scission/Reverberation',
    }),
    ['Sword'] = ws_list({
        'Fast Blade|Scission', 'Burning Blade|Liquefaction', 'Red Lotus Blade|Liquefaction/Detonation', 'Flat Blade|Impaction',
        'Shining Blade|Scission', 'Seraph Blade|Scission', 'Circle Blade|Reverberation/Impaction', 'Spirits Within|',
        'Vorpal Blade|Scission/Impaction', 'Swift Blade|Gravitation', 'Savage Blade|Fragmentation/Scission',
        'Sanguine Blade|', 'Requiescat|Gravitation/Scission', 'Knights of Round|Light/Fusion',
        'Death Blossom|Fragmentation/Distortion', 'Atonement|', 'Expiacion|Distortion/Scission',
        'Chant du Cygne|Light/Distortion', 'Uriel Blade|Light/Fragmentation',
    }),
    ['Great Sword'] = ws_list({
        'Hard Slash|Scission', 'Power Slash|Transfixion', 'Frostbite|Induration', 'Freezebite|Induration/Detonation',
        'Shockwave|Reverberation', 'Crescent Moon|Scission', 'Sickle Moon|Scission/Impaction', 'Spinning Slash|Fragmentation',
        'Ground Strike|Fragmentation/Distortion', 'Herculean Slash|Induration', 'Scourge|Light/Fusion',
        'Torcleaver|Light/Distortion', 'Resolution|Fragmentation/Scission', 'Dimidiation|Light/Fragmentation',
    }),
    ['Axe'] = ws_list({
        'Raging Axe|Detonation/Impaction', 'Smash Axe|Induration/Reverberation', 'Gale Axe|Detonation',
        'Avalanche Axe|Scission/Impaction', 'Spinning Axe|Liquefaction/Scission/Impaction', 'Rampage|Scission',
        'Calamity|Scission/Impaction', 'Mistral Axe|Fusion', 'Decimation|Fusion', 'Bora Axe|Scission/Detonation',
        'Onslaught|Darkness/Gravitation', 'Primal Rend|Gravitation/Reverberation', 'Cloudsplitter|Darkness/Fragmentation',
        'Ruinator|Distortion/Detonation',
    }),
    ['Great Axe'] = ws_list({
        'Shield Break|Impaction', 'Iron Tempest|Scission', 'Sturmwind|Reverberation/Scission', 'Armor Break|Impaction',
        'Keen Edge|Compression', 'Weapon Break|Impaction', 'Raging Rush|Induration/Reverberation', 'Full Break|Distortion',
        'Steel Cyclone|Distortion/Detonation', 'Metatron Torment|Light/Fusion', "King's Justice|Fragmentation/Scission",
        'Fell Cleave|Scission/Detonation', "Ukko's Fury|Light/Fragmentation", 'Upheaval|Fusion/Compression',
    }),
    ['Scythe'] = ws_list({
        'Slice|Scission', 'Dark Harvest|Reverberation', 'Shadow of Death|Induration/Reverberation',
        'Nightmare Scythe|Compression/Scission', 'Spinning Scythe|Reverberation/Scission', 'Vorpal Scythe|Transfixion/Scission',
        'Guillotine|Induration', 'Cross Reaper|Distortion/Scission', 'Spiral Hell|Distortion/Scission',
        'Catastrophe|Darkness/Gravitation', 'Quietus|Darkness/Distortion', 'Insurgency|Fusion/Compression',
    }),
    ['Polearm'] = ws_list({
        'Double Thrust|Transfixion', 'Thunder Thrust|Transfixion/Impaction', 'Raiden Thrust|Transfixion/Impaction',
        'Leg Sweep|Impaction', 'Penta Thrust|Compression', 'Vorpal Thrust|Reverberation/Transfixion',
        'Skewer|Transfixion/Impaction', 'Wheeling Thrust|Fusion', 'Impulse Drive|Gravitation/Induration',
        'Sonic Thrust|Transfixion/Scission', 'Geirskogul|Light/Distortion', 'Drakesbane|Fusion/Transfixion',
        'Camlann\'s Torment|Light/Fragmentation', 'Stardiver|Gravitation/Transfixion',
    }),
    ['Katana'] = ws_list({
        'Blade: Rin|Transfixion', 'Blade: Retsu|Scission', 'Blade: Teki|Reverberation', 'Blade: To|Induration/Detonation',
        'Blade: Chi|Impaction/Transfixion', 'Blade: Ei|Compression', 'Blade: Jin|Detonation/Impaction', 'Blade: Ten|Gravitation',
        'Blade: Ku|Gravitation/Transfixion', 'Blade: Metsu|Darkness/Gravitation', 'Blade: Kamu|Compression/Fragmentation',
    }),
    ['Great Katana'] = ws_list({
        'Tachi: Enpi|Transfixion/Scission', 'Tachi: Hobaku|Induration', 'Tachi: Goten|Transfixion/Impaction',
        'Tachi: Kagero|Liquefaction', 'Tachi: Jinpu|Scission/Detonation', 'Tachi: Koki|Reverberation/Impaction',
        'Tachi: Yukikaze|Induration/Detonation', 'Tachi: Gekko|Distortion/Reverberation', 'Tachi: Kasha|Fusion/Compression',
        'Tachi: Kaiten|Light/Fragmentation',
    }),
    ['Club'] = ws_list({
        'Shining Strike|Impaction', 'Seraph Strike|Impaction', 'Brainshaker|Reverberation', 'Starlight|', 'Moonlight|',
        'Skullbreaker|Induration/Reverberation', 'True Strike|Detonation/Impaction', 'Judgment|Impaction',
        'Hexa Strike|Fusion', 'Black Halo|Fragmentation/Compression', 'Randgrith|Light/Fragmentation',
        'Flash Nova|Fusion/Reverberation',
    }),
    ['Staff'] = ws_list({
        'Heavy Swing|Impaction', 'Rock Crusher|Impaction', 'Earth Crusher|Detonation/Impaction',
        'Starburst|Compression/Reverberation', 'Sunburst|Compression/Reverberation', 'Shell Crusher|Detonation',
        'Full Swing|Liquefaction/Impaction', 'Spirit Taker|', 'Retribution|Gravitation/Reverberation',
        'Cataclysm|Compression/Reverberation', 'Gate of Tartarus|Darkness/Distortion', 'Shattersoul|Gravitation/Induration',
        'Omniscience|Gravitation/Transfixion',
    }),
    ['Archery'] = ws_list({
        'Flaming Arrow|Liquefaction/Transfixion', 'Piercing Arrow|Reverberation/Transfixion',
        'Dulling Arrow|Liquefaction/Transfixion', 'Sidewinder|Reverberation/Transfixion/Detonation',
        'Blast Arrow|Induration/Transfixion', 'Arching Arrow|Fusion', 'Empyreal Arrow|Fusion/Transfixion',
        'Namas Arrow|Light/Distortion', "Jishnu's Radiance|Light/Fusion",
    }),
    ['Marksmanship'] = ws_list({
        'Hot Shot|Liquefaction/Transfixion', 'Split Shot|Reverberation/Transfixion', 'Sniper Shot|Liquefaction/Transfixion',
        'Slug Shot|Reverberation/Transfixion/Detonation', 'Blast Shot|Induration/Transfixion', 'Heavy Shot|Fusion',
        'Detonator|Fusion/Transfixion', 'Coronach|Darkness/Fragmentation', 'Trueflight|Fragmentation/Scission',
        'Leaden Salute|Gravitation/Transfixion', 'Last Stand|Fusion/Reverberation',
    }),
}

-- Skillchain rules: 'first property>second property' = resulting skillchain.
local chain_rules = {
    -- Level 1
    ['Compression>Transfixion'] = 'Transfixion',   ['Impaction>Liquefaction']  = 'Liquefaction',
    ['Scission>Liquefaction']   = 'Liquefaction',  ['Reverberation>Impaction'] = 'Impaction',
    ['Induration>Impaction']    = 'Impaction',     ['Impaction>Detonation']    = 'Detonation',
    ['Compression>Detonation']  = 'Detonation',    ['Scission>Detonation']     = 'Detonation',
    ['Transfixion>Compression'] = 'Compression',   ['Induration>Compression']  = 'Compression',
    ['Liquefaction>Scission']   = 'Scission',      ['Detonation>Scission']     = 'Scission',
    ['Transfixion>Reverberation'] = 'Reverberation', ['Scission>Reverberation'] = 'Reverberation',
    ['Reverberation>Induration'] = 'Induration',
    -- Level 2
    ['Liquefaction>Impaction']  = 'Fusion',        ['Distortion>Fusion']       = 'Fusion',
    ['Induration>Reverberation'] = 'Fragmentation', ['Gravitation>Fragmentation'] = 'Fragmentation',
    ['Detonation>Compression']  = 'Gravitation',   ['Fusion>Gravitation']      = 'Gravitation',
    ['Transfixion>Scission']    = 'Distortion',    ['Fragmentation>Distortion'] = 'Distortion',
    -- Level 3
    ['Fusion>Fragmentation']    = 'Light',         ['Fragmentation>Fusion']    = 'Light',
    ['Gravitation>Distortion']  = 'Darkness',      ['Distortion>Gravitation']  = 'Darkness',
    ['Light>Light']             = 'Light',         ['Darkness>Darkness']       = 'Darkness',
}

local chain_level = {
    Transfixion = 1, Compression = 1, Liquefaction = 1, Scission = 1, Reverberation = 1,
    Detonation = 1, Induration = 1, Impaction = 1,
    Fusion = 2, Fragmentation = 2, Gravitation = 2, Distortion = 2,
    Light = 3, Darkness = 3,
}

-- Every skillchain that opener properties `a` followed by closer properties `b` can make,
-- as a list of { name, level }, highest level first.
local function chain_results(a, b)
    local seen, out = {}, {}
    for _, pa in ipairs(a) do
        for _, pb in ipairs(b) do
            local result = chain_rules[pa .. '>' .. pb]
            if (result ~= nil and not seen[result]) then
                seen[result] = true
                table.insert(out, { name = result, level = chain_level[result] })
            end
        end
    end
    table.sort(out, function(x, y)
        if (x.level ~= y.level) then
            return x.level > y.level
        end
        return x.name < y.name
    end)
    return out
end
-- END WS DATA

local wsx = {
    check_broken = { true }, -- checkbox: stop when a WSNM weapon's elemental resist is gone
    trials    = nil,     -- tracking info for an equipped "... of Trials" weapon
    poll_at   = 0,
    running   = false,
    selected  = nil,      -- weapon skill used by the auto weapon skill
    override  = nil,      -- weapon type picked in the window (nil = auto-detect)
    detected  = nil,      -- weapon type detected from the equipped weapon
    detect_at = 0,
    opener    = nil,      -- weapon skill shown in the skillchain planner
    partner   = 'Sword',  -- partner weapon type in the skillchain planner
    next_at   = 0,
    status    = 'Idle',
}

local ws_ids = nil -- lowercase weapon skill name -> ID, built from the game's resource data

local function ws_id_for(name)
    if (ws_ids == nil) then
        ws_ids = {}
        local res = AshitaCore:GetResourceManager()
        for i = 1, 600 do
            local ok, r = pcall(function() return res:GetAbilityById(i) end)
            if (ok and r ~= nil) then
                for lang = 0, 4 do
                    local ok2, nm = pcall(function() return r.Name[lang] end)
                    if (ok2 and type(nm) == 'string' and nm ~= '' and ws_ids[nm:lower()] == nil) then
                        ws_ids[nm:lower()] = i
                    end
                end
            end
        end
    end
    return ws_ids[name:lower()]
end

-- true / false if the game says you know the weapon skill, nil if that can't be determined.
local function ws_is_known(player, name)
    local id = ws_id_for(name)
    if (id == nil) then
        return nil
    end
    local ok, has = pcall(function() return player:HasWeaponSkill(id) end)
    if (not ok or has == nil) then
        return nil
    end
    return has == true
end

-- The weapon skills of a weapon type that you can use. Returns the list and whether the
-- game's list could be read (if not, every weapon skill of that type is listed).
local function ws_available(player, wtype)
    local all = ws_db[wtype] or {}
    local out, readable = {}, true
    for _, w in ipairs(all) do
        local known = ws_is_known(player, w.name)
        if (known == nil) then
            readable = false
        end
        if (known ~= false) then
            table.insert(out, w)
        end
    end
    return out, readable
end

-- Item ID of whatever is equipped in an equipment slot (0 = main hand, 2 = range), or nil.
local function equipped_item_id(slot)
    local inv = AshitaCore:GetMemoryManager():GetInventory()
    if (inv == nil) then
        return nil
    end

    local ok, eq = pcall(function() return inv:GetEquippedItem(slot) end)
    if (not ok or eq == nil or type(eq.Index) ~= 'number' or eq.Index == 0) then
        return nil
    end

    local container = math.floor(eq.Index / 256)
    local index     = eq.Index % 256
    local ok2, item = pcall(function() return inv:GetContainerItem(container, index) end)
    if (not ok2 or item == nil or type(item.Id) ~= 'number' or item.Id == 0) then
        return nil
    end
    return item.Id
end

-- Weapon type of the equipped main-hand weapon, or nil if it can't be read.
local function detect_weapon_type()
    local id = equipped_item_id(0)
    if (id == nil) then
        return nil
    end

    local res = AshitaCore:GetResourceManager()
    local ok, r = pcall(function() return res:GetItemById(id) end)
    if (not ok or r == nil) then
        return nil
    end
    return ws_skill_ids[r.Skill]
end

-- ------------------------------------------
-- WSNM ("... of Trials") weapon check
-- ------------------------------------------
local resist_names = { 'Fire', 'Ice', 'Wind', 'Earth', 'Lightning', 'Water', 'Light', 'Dark' }

-- Name of an equipped "... of Trials" weapon (main hand or range slot), or nil.
local function equipped_trials_weapon()
    for _, slot in ipairs({ 0, 2 }) do
        local id = equipped_item_id(slot)
        if (id ~= nil) then
            for name, _ in pairs(item_names(id)) do
                if (name:match(' of trials$')) then
                    return (name:gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b end))
                end
            end
        end
    end
    return nil
end

local resist_warned = false

-- The eight elemental resist values (Fire, Ice, Wind, Earth, Lightning, Water, Light, Dark),
-- or nil if they can't be read.
local function read_resists(player)
    for _, fname in ipairs({ 'GetResist', 'GetResistance', 'GetElementalResist' }) do
        local vals, complete = {}, true
        for i = 0, 7 do
            local ok, v = pcall(function() return player[fname](player, i) end)
            if (not ok or type(v) ~= 'number') then
                complete = false
                break
            end
            vals[i + 1] = v
        end
        if (complete) then
            return vals
        end
    end

    if (not resist_warned) then
        resist_warned = true
        print_msg('Could not read your elemental resists; the WSNM weapon check is unavailable.')
        print_msg(string.format('Player object exposes: %s', list_keys(player)))
    end
    return nil
end

-- Watches an equipped WSNM weapon. Its elemental resist bonus disappears when the weapon has
-- been broken; when that happens it announces it and turns the auto weapon skill off.
local function wsnm_poll()
    if (not (wsx.running or gui.visible[1])) then
        return
    end

    local now = os.clock()
    if (now < wsx.poll_at) then
        return
    end
    wsx.poll_at = now + 1.0

    local player = AshitaCore:GetMemoryManager():GetPlayer()
    local weapon = player ~= nil and equipped_trials_weapon() or nil
    if (weapon == nil) then
        wsx.trials = nil
        return
    end

    local resists = read_resists(player)
    if (resists == nil) then
        wsx.trials = { weapon = weapon, unreadable = true }
        return
    end

    local t = wsx.trials
    if (t == nil or t.weapon ~= weapon or t.unreadable) then
        -- Start tracking: the weapon's bonus is the strongest elemental resist right now.
        local best, best_i = 0, nil
        for i = 1, 8 do
            if (resists[i] > best) then
                best, best_i = resists[i], i
            end
        end
        t = { weapon = weapon, element = best_i, base = best, now = best, drops = 0, broken = false }
        wsx.trials = t
    end

    if (t.element == nil or t.broken) then
        return
    end

    t.now = resists[t.element]
    if (t.now < t.base) then
        t.drops = t.drops + 1
    else
        t.drops = 0
    end

    -- Two drops in a row (one second apart) so a brief gear swap doesn't count.
    if (t.drops >= 2 and wsx.check_broken[1]) then
        t.broken = true
        print_msg('Weapon is successfully broken!')
        if (wsx.running) then
            wsx.running = false
            wsx.status  = 'Stopped: weapon broken'
        end
    end
end

local function queue_raw(cmd)
    AshitaCore:GetChatManager():QueueCommand(1, cmd)
end

-- Fires the chosen weapon skill whenever you have 1000 TP, are engaged and have a target.
local function ws_tick()
    if (not wsx.running) then
        return
    end

    local now = os.clock()
    if (now < wsx.next_at) then
        return
    end

    local mem    = AshitaCore:GetMemoryManager()
    local party  = mem:GetParty()
    local target = mem:GetTarget()
    local entity = GetPlayerEntity()
    if (party == nil or target == nil or entity == nil or wsx.selected == nil) then
        return
    end

    wsx.next_at = now + 0.5
    local tp = party:GetMemberTP(0)
    if (tp < 1000) then
        wsx.status = string.format('Waiting for TP (%d / 1000)', tp)
    elseif (entity.Status ~= 1 or target:GetTargetIndex(0) == 0) then
        wsx.status = 'Waiting for an engaged target'
    else
        queue_raw(string.format('/ws "%s" <t>', wsx.selected))
        wsx.status  = 'Used ' .. wsx.selected
        wsx.next_at = now + 3.0
    end
end

-- Dropdown helper: items is a list of strings; on_pick(name) runs when one is clicked.
local function draw_combo(label, preview, items, selected, on_pick)
    local ok, open = pcall(function() return imgui.BeginCombo(label, preview) end)
    if (ok and open) then
        pcall(function()
            for _, item in ipairs(items) do
                if (imgui.Selectable(item, item == selected)) then
                    on_pick(item)
                end
            end
        end)
        imgui.EndCombo()
    end
end

local function ws_names(list)
    local names = {}
    for _, w in ipairs(list) do
        table.insert(names, w.name)
    end
    return names
end

local function find_ws(wtype, name)
    for _, w in ipairs(ws_db[wtype] or {}) do
        if (w.name == name) then
            return w
        end
    end
    return nil
end

local function chain_color(level)
    if (level >= 3) then
        return COLOR_RED
    elseif (level == 2) then
        return COLOR_YELLOW
    end
    return COLOR_GREEN
end

-- One line per partner weapon skill that chains with the opener (or closer) properties.
local function draw_chain_lines(title, own, own_first, partner_type)
    imgui.Text(title)
    local lines = {}
    for _, w in ipairs(ws_db[partner_type] or {}) do
        local results
        if (own_first) then
            results = chain_results(own.props, w.props)
        else
            results = chain_results(w.props, own.props)
        end
        if (#results > 0) then
            table.insert(lines, { name = w.name, results = results })
        end
    end
    table.sort(lines, function(x, y)
        if (x.results[1].level ~= y.results[1].level) then
            return x.results[1].level > y.results[1].level
        end
        return x.name < y.name
    end)

    if (#lines == 0) then
        imgui.TextColored(COLOR_GRAY, '  No skillchains')
    end
    for _, line in ipairs(lines) do
        local parts = {}
        for _, r in ipairs(line.results) do
            table.insert(parts, string.format('Lv%d %s', r.level, r.name))
        end
        local text
        if (own_first) then
            text = string.format('  %s -> %s = %s', own.name, line.name, table.concat(parts, ' / '))
        else
            text = string.format('  %s -> %s = %s', line.name, own.name, table.concat(parts, ' / '))
        end
        imgui.TextColored(chain_color(line.results[1].level), text)
    end
end

local function draw_weapon_break_tab()
    local player = AshitaCore:GetMemoryManager():GetPlayer()
    if (player == nil or player:GetMainJob() == 0) then
        imgui.Text('Log in to a character to use Weapon Break.')
        return
    end

    -- Weapon type: auto-detected from the equipped weapon, or picked here.
    if (os.clock() - wsx.detect_at > 1.0) then
        wsx.detect_at = os.clock()
        wsx.detected  = detect_weapon_type()
    end
    local wtype = wsx.override or wsx.detected
    if (wtype == nil) then
        for _, t in ipairs(ws_types) do
            if (#ws_available(player, t) > 0) then
                wtype = t
                break
            end
        end
        wtype = wtype or ws_types[1]
    end

    local type_items = { 'Auto' }
    for _, t in ipairs(ws_types) do
        table.insert(type_items, t)
    end
    imgui.Text('Weapon type:')
    imgui.SameLine(145)
    draw_combo('##ws_type', wtype .. (wsx.override == nil and wsx.detected ~= nil and ' (detected)' or ''),
        type_items, wsx.override or 'Auto', function(pick)
            wsx.override = (pick ~= 'Auto') and pick or nil
        end)

    -- Weapon skill: the ones you know for this weapon type.
    local avail, readable = ws_available(player, wtype)
    local avail_names = ws_names(avail)
    local still_valid = false
    for _, n in ipairs(avail_names) do
        if (n == wsx.selected) then
            still_valid = true
        end
    end
    if (not still_valid) then
        if (wsx.running) then
            wsx.running = false
            wsx.status  = 'Stopped: weapon skill no longer available'
        end
        wsx.selected = avail_names[1]
    end

    imgui.Text('Weapon skill:')
    imgui.SameLine(145)
    draw_combo('##ws_pick', wsx.selected or 'None available', avail_names, wsx.selected, function(pick)
        wsx.selected = pick
    end)
    if (not readable) then
        imgui.TextColored(COLOR_GRAY, 'Could not read your learned weapon skills; showing every weapon skill for this type.')
    end

    -- TP and controls
    local party = AshitaCore:GetMemoryManager():GetParty()
    local tp = party ~= nil and party:GetMemberTP(0) or 0
    imgui.Text(string.format('TP: %d / 3000     Uses the weapon skill at 1000 TP while engaged', tp))

    local label = (wsx.running and 'Stop Auto WS' or 'Start Auto WS') .. '##ws_toggle'
    if (wsx.selected == nil) then
        draw_disabled_button(label, 'No weapon skill is available for this weapon type.')
    elseif (imgui.Button(label, { 150, 0 })) then
        wsx.running = not wsx.running
        wsx.status  = wsx.running and 'Running' or 'Stopped'
        wsx.next_at = 0
    end
    imgui.SameLine()
    imgui.TextColored(wsx.running and COLOR_GREEN or COLOR_GRAY, wsx.status)

    -- WSNM weapon check
    imgui.Checkbox('Stop when a WSNM weapon is broken##wsnm_check', wsx.check_broken)
    pcall(function()
        if (imgui.IsItemHovered()) then
            imgui.SetTooltip('For "... of Trials" weapons: watches the elemental resist the weapon adds.\nWhen it disappears the weapon is broken: a chat message is shown\nand the auto weapon skill is turned off.')
        end
    end)
    local t = wsx.trials
    if (wsx.check_broken[1] and t ~= nil) then
        if (t.unreadable) then
            imgui.TextColored(COLOR_GRAY, string.format('%s equipped (could not read your elemental resists)', t.weapon))
        elseif (t.element == nil) then
            imgui.TextColored(COLOR_GRAY, string.format('%s equipped: no elemental resist bonus found (already broken?)', t.weapon))
        elseif (t.broken) then
            imgui.TextColored(COLOR_YELLOW, string.format('%s: broken (%s resist %d -> %d)', t.weapon, resist_names[t.element], t.base, t.now))
        else
            imgui.TextColored(COLOR_GREEN, string.format('%s: %s resist %d (started at %d)', t.weapon, resist_names[t.element], t.now, t.base))
        end
    end

    -- Skillchain planner
    imgui.Separator()
    if (imgui.CollapsingHeader('Skillchain partners')) then
        local opener_name = wsx.opener or wsx.selected
        local opener = find_ws(wtype, opener_name)
        if (opener == nil) then
            opener = (ws_db[wtype] or {})[1]
            opener_name = opener ~= nil and opener.name or nil
        end

        if (opener == nil) then
            imgui.TextColored(COLOR_GRAY, 'No weapon skills for this weapon type.')
            return
        end

        local all_names = ws_names(ws_db[wtype])
        draw_combo('##chain_ws', opener.name, all_names, opener.name, function(pick)
            wsx.opener = pick
        end)
        imgui.SameLine()
        imgui.Text('+')
        imgui.SameLine()
        draw_combo('##chain_partner', wsx.partner, ws_types, wsx.partner, function(pick)
            wsx.partner = pick
        end)

        local props = #opener.props > 0 and table.concat(opener.props, ' / ') or 'none'
        imgui.TextColored(COLOR_GRAY, string.format('%s properties: %s', opener.name, props))

        draw_chain_lines(string.format('%s first, then a %s weapon skill:', opener.name, wsx.partner), opener, true, wsx.partner)
        draw_chain_lines(string.format('A %s weapon skill first, then %s:', wsx.partner, opener.name), opener, false, wsx.partner)
    end
end

local function draw_safe(fn)
    local ok, err = pcall(fn)
    if (not ok) then
        imgui.Text('Window error; see chat.')
        if (not gui.err_shown) then
            gui.err_shown = true
            print_msg('GUI error: ' .. tostring(err))
        end
    end
end

-- A tab button: highlighted blue when it is the selected tab. Returns true when clicked.
local function draw_tab_button(label, selected)
    local pushed = 0
    if (selected) then
        for _, col in ipairs({ ImGuiCol_Button, ImGuiCol_ButtonHovered, ImGuiCol_ButtonActive }) do
            if (pcall(function() imgui.PushStyleColor(col, { 0.20, 0.45, 0.80, 1.0 }) end)) then
                pushed = pushed + 1
            end
        end
    end

    local clicked = false
    pcall(function() clicked = imgui.Button(label .. '##tab_' .. label, { 130, 0 }) end)

    if (pushed > 0) then
        imgui.PopStyleColor(pushed)
    end
    return clicked
end

-- Draws the tab buttons and the selected tab. (Plain buttons are used instead of ImGui's
-- tab bar, which isn't available in every Ashita build.)
local function draw_tabs()
    gui.tab = gui.tab or 'SkillUp'

    if (draw_tab_button('SkillUp', gui.tab == 'SkillUp')) then
        gui.tab = 'SkillUp'
    end
    imgui.SameLine()
    if (draw_tab_button('Weapon Break', gui.tab == 'Weapon Break')) then
        gui.tab = 'Weapon Break'
    end
    imgui.Separator()

    if (gui.tab == 'Weapon Break') then
        draw_safe(draw_weapon_break_tab)
    else
        draw_safe(draw_skillup_tab)
    end
end

local function render_gui()
    if (not gui.visible[1]) then
        return
    end

    imgui.SetNextWindowSize({ 560, 480 }, ImGuiCond_FirstUseEver)
    if (imgui.Begin(string.format('SkillUp v%s###skillup_main', addon.version), gui.visible)) then
        draw_safe(draw_tabs)
    end
    imgui.End()
end

-- ==========================================
-- EVENTS
-- ==========================================
-- Chat color for the load message (FFXI chat color index).
local load_msg_color = 158

ashita.events.register('load', 'load_cb', function ()
    print_msg('Type /skillup to open the control window.', load_msg_color)
    print_msg(string.format('Version %s, loaded from: %s', addon.version, tostring(addon.path or 'unknown path')))
end)

-- Skill-up lines from chat, e.g. "Name's enhancing magic skill rises 0.9 points." and
-- "Name's enhancing magic skill reaches level 126."
local skill_names = {
    ['enfeebling magic'] = 'enfeebling',
    ['dark magic']       = 'dark',
    ['elemental magic']  = 'elemental',
    ['divine magic']     = 'divine',
    ['enhancing magic']  = 'enhancing',
    ['healing magic']    = 'healing',
    ['summoning magic']  = 'summoning',
    ['singing']          = 'bard',
    ['string instrument']   = 'stringed',
    ['stringed instrument'] = 'stringed',
    ['wind instrument']     = 'wind',
    ['ninjutsu']         = 'ninjutsu',
    ['blue magic']       = 'blue',
    ['archery']          = 'archery',
    ['marksmanship']     = 'marksmanship',
    ['throwing']         = 'throwing',
}

-- Auto cast delay: each time the game says an action came too soon, raise the cast delay by
-- DELAY_STEP seconds (never lowered automatically; type a lower value yourself if you like).
local last_bump_at = 0

ashita.events.register('text_in', 'text_in_wait_cb', function (e)
    if (not running or e.message == nil) then
        return
    end

    local msg = (e.message:gsub('\30.', ''):gsub('\31.', '')):lower()
    if (not msg:find('wait longer to perform', 1, true)) then
        return
    end

    -- At most once per second: one failed action can print the message more than once.
    local now = os.clock()
    if (now - last_bump_at < 1.0) then
        return
    end

    last_bump_at = now
    cast_delay_slider[1] = math.min(cast_delay_slider[1] + DELAY_STEP, DELAY_MAX)
end)

ashita.events.register('text_in', 'text_in_cb', function (e)
    if (not running or track.mode ~= active_mode or e.message == nil) then
        return
    end

    -- Remove chat color codes, then look for a skill-up line.
    local msg = (e.message:gsub('\30.', ''):gsub('\31.', ''))

    -- Ranged modes: stop when the game says there is no ammo or no ranged weapon.
    if (ranged_gear[active_mode] ~= nil) then
        local low = msg:lower()
        if (low:find('do not have any ammunition', 1, true)) then
            stop_mode('Stopped: out of ammo', string.format('[%s] Out of ammo. Stopping.', skill_tag(active_mode)))
            return
        elseif (low:find('ranged weapon equipped', 1, true)) then
            stop_mode('Stopped: no ranged weapon', string.format('[%s] No ranged weapon equipped. Stopping.', skill_tag(active_mode)))
            return
        end
    end
    local who, skill, amount = msg:match("(%S+)'s (.-) skill rises ([%d%.]+) points?")
    local reached = false
    if (who == nil) then
        who, skill, amount = msg:match("(%S+)'s (.-) skill reaches level (%d+)")
        reached = who ~= nil
    end
    if (who == nil or skill_names[skill:lower()] ~= active_mode) then
        return
    end

    -- Only count your own skill-ups.
    local party = AshitaCore:GetMemoryManager():GetParty()
    local me = party ~= nil and party:GetMemberName(0) or nil
    if (me ~= nil and me ~= '' and who:lower() ~= me:lower()) then
        return
    end

    local value = tonumber(amount)
    if (value == nil) then
        return
    end

    if (reached) then
        -- Keep the running estimate if it agrees with the reported level; otherwise snap to it.
        if (track.level == nil or track.level < value or track.level >= value + 1) then
            track.level = value
        end
    else
        track.gained = track.gained + value
        track.events = track.events + 1
        if (track.level ~= nil) then
            track.level = track.level + value
        end
    end
end)

ashita.events.register('command', 'command_cb', function (e)
    local args = e.command:args()
    if (#args == 0) then
        return
    end

    local prefix = args[1]:lower():gsub('^/', '')

    if (prefix == 'skillup') then
        e.blocked = true

        gui.visible[1] = not gui.visible[1]
        gui.info_at    = 0 -- refresh the window's data on open
        return
    end

    if (master_spells[prefix] == nil) then
        return
    end
    e.blocked = true

    local cmd = (#args >= 2) and args[2]:lower() or nil

    if (cmd == 'start') then
        start_mode(prefix)
    elseif (cmd == 'stop') then
        stop_mode('Stopped')
    else
        print_msg(string.format('Usage: /%s start | /%s stop', prefix, prefix))
    end
end)

ashita.events.register('d3d_present', 'present_cb', function ()
    check_job_change()
    render_gui()
    ws_tick()
    wsnm_poll()

    if (not running or os.clock() < next_act) then
        return
    end

    local mem    = AshitaCore:GetMemoryManager()
    local party  = mem:GetParty()
    local target = mem:GetTarget()
    local recast = mem:GetRecast()
    local entity = GetPlayerEntity()

    if (party == nil or entity == nil or target == nil or recast == nil) then
        return
    end

    -- Stop once the skill being trained hits its cap.
    if (is_skill_capped(mem:GetPlayer(), active_mode)) then
        stop_mode('Stopped: skill capped', string.format('[%s] skill capped. Stopping.', skill_tag(active_mode)))
        return
    end

    -- Ninjutsu costs no MP, so skip the resting logic for it.
    if (not no_mp_modes[active_mode]) then
        if (handle_resting(party:GetMemberMP(0), party:GetMemberMPPercent(0), entity.Status)) then
            return
        end
    end

    -- Blue magic only works with the spells set: stop if the required ones are gone.
    if (active_mode == 'blue' and not blue_spells_still_set(mem:GetPlayer(), active_pool)) then
        stop_mode('Stopped: required blue spells not set', string.format('[%s] Required spells are not set. Stopping.', skill_tag('blue')))
        return
    end

    -- Release the active spirit before summoning the next one.
    if (active_mode == 'summoning' and need_release) then
        queue('/pet Release <me>')
        need_release = false
        delay(2.0)
        return
    end

    if (#active_pool == 0) then
        stop_mode('Stopped: no spells')
        return
    end

    if (try_refresh(mem:GetPlayer(), recast, party:GetMemberMP(0))) then
        return
    end

    local spell = pick_spell(recast)
    if (spell == nil) then
        status_text = 'Waiting on recasts'
        delay(1.0)
        return
    end

    -- Spells aimed at <t> need a target.
    if (spell.target == '<t>' and target:GetTargetIndex(0) == 0) then
        stop_mode('Paused: no target selected', 'No target selected. Pausing...')
        return
    end

    status_text = 'Running'
    last_spell  = spell.name
    if (spell.cmd ~= nil) then
        queue(string.format('%s %s', spell.cmd, spell.target))
    else
        queue(string.format('/ma "%s" %s', spell.name, spell.target))
    end

    if (active_mode == 'summoning') then
        need_release = true
        delay(summon_delay)
    else
        delay(cast_delay_slider[1])
    end
end)
