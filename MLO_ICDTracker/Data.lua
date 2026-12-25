-- MLO - ICD Tracker / Data.lua: trinket and enchant proc database + icon defaults
-- Created by Sorcher @ Icecrown
-- Proc maps adapted from TrinketCDs (Ridepad / fork).
local ADDON = ...
local MLO = _G.MLO
local ns = MLO and MLO.GetNamespace and MLO.GetNamespace()
if not ns then return end
local ICD = ns.ICDTracker or {}
ns.ICDTracker = ICD

local DB = {}
ICD.Data = DB

ICD.SORTED_SLOTS = { 13, 14, 11, 15, 16, 17, 10, 8, 6 }
ICD.MEDIA = "Interface\\AddOns\\MLO_ICDTracker\\media\\"
ICD.DEFAULT_FONT = ICD.MEDIA .. "Emblem.ttf"
ICD.BORDER = ICD.MEDIA .. "BigBorder.blp"
ICD.DEFAULT_CHICKEN = 10725

local TRINKET_PROC_CD = {}
DB.TRINKET_PROC_CD = TRINKET_PROC_CD

local procs_grouped_by_CD = {
    --  Heroic  Normal
    [0] = {
        47059,  47041, -- Solace of the Defeated
        47432,  47271, -- Solace of the Fallen
        47188,  47182, -- Reign of the Unliving
        47477,  47316, -- Reign of the Dead
        50345,  50340, -- Muradin's Spyglass
        50706,  50351, -- Tiny Abomination in a Jar
        50344,  50341, -- Unidentifiable Organ
                37111, -- Soul Preserver
                40430, -- Majestic Dragon Figurine
                40431, -- Fury of the Five Flights
                40432, -- Illustration of the Dragon Soul
                42989, -- Darkmoon Card: Berserker!
                45308, -- Eye of the Broodmother
                50355, -- Herkuml War Token
                38072, -- Thunder Capacitor
                32496, -- Memento of Tyrande
                28727, -- Pendant of the Violet Eye
                28785, -- The Lightning Capacitor
                31856, -- Darkmoon Card: Crusade
                31857, -- Darkmoon Card: Wrath
    },
    [45] = {
        50366,  50359, -- Althor's Abacus (heroic / normal)
    },
    [10] = {
                38572, -- Bounty Procurement Enhancer
    },
    [50] = {
        54588,  54572, -- Charred Twilight Scale
                64790, -- Blood of the Old God
                65014, -- Pyrite Infuser
    },
    [100] = {
        50365,  50360, -- Phylactery of the Nameless Lich
    },
    [105] = {
        50363,  50362, -- Deathbringer's Will
    },
}
for cd_duration, itemIDs in pairs(procs_grouped_by_CD) do
    for _, itemID in pairs(itemIDs) do
        TRINKET_PROC_CD[itemID] = cd_duration
    end
end

DB.TRINKET_PROC_ID = {
    [54588] = 75473, -- Charred Twilight Scale
    [54572] = 75466,
    [54590] = 75456, -- Sharpened Twilight Scale
    [54569] = 75458,
    [54591] = 75480, -- Petrified Twilight Scale
    [54571] = 75477,
    [50365] = 71636, -- Phylactery of the Nameless Lich
    [50360] = 71605,
    [50366] = 71641, -- Althor's Abacus heroic: Echoes of Light (instant heal, no buff, 45s ICD)
    [50359] = 71610, -- Althor's Abacus: Echoes of Light (instant heal, no buff, 45s ICD)
    [50348] = 71644, -- Dislodged Foreign Object
    [50353] = 71601,
    [50345] = 71572, -- Muradin's Spyglass
    [50340] = 71570,
    [47432] = 67750, -- Solace of the Fallen
    [47271] = 67696,
    [47059] = 67750, -- Solace of the Defeated
    [47041] = 67696,
    [50706] = 71432, -- Tiny Abomination in a Jar
    [50351] = 71432,
    [50343] = 71541, -- Whispering Fanged Skull
    [50342] = 71401,
    [50344] = 71577, -- Unidentifiable Organ
    [50341] = 71575,
    [47477] = 67759, -- Reign of the Dead
    [47316] = 67713,
    [47188] = 67759, -- Reign of the Unliving
    [47182] = 67713,
    [50349] = 71639, -- Corpse Tongue Coin
    [50352] = 71633,

    [54589] = 75495, -- Glowing Twilight Scale
    [54573] = 75490,
    [50364] = 71638, -- Sindragosa's Flawless Fang
    [50361] = 71635,
    [47451] = 67753, -- Juggernaut's Vitality
    [47290] = 67699,
    [47088] = 67753, -- Satrina's Impeding Scarab
    [47080] = 67699,
    [47879] = 67735, -- Fetish of Volatile Power
    [48018] = 67743,
    [47726] = 67735, -- Talisman of Volatile Power
    [47946] = 67743,
    [48021] = 67741, -- Eitrigg's Oath
    [47882] = 67727,
    [47949] = 67741, -- Fervor of the Frostborn
    [47727] = 67727,
    [48020] = 67746, -- Vengeance of the Forsaken
    [47881] = 67737,
    [47948] = 67746, -- Victor's Call
    [47725] = 67737,
    [48019] = 67739, -- Binding Stone
    [47880] = 67723,
    [47947] = 67739, -- Binding Light
    [47728] = 67723,

    [47213] = 67669, -- Abyssal Rune
    [47214] = 67671, -- Banner of Victory
    [50358] = 71584, -- Purified Lunar Dust
    [47216] = 67631, -- The Black Heart
    [40371] = 60443, -- Bandit's Insignia
    [45866] = 65004, -- Elemental Focus Stone
    [50355] = 71396, -- Herkuml War Token (Rage of the Fallen, stacks to 20, no ICD)
    [44912] = 60064, -- Flow of Knowledge
    [40682] = 60064, -- Sundial of the Exiled
    [49076] = 60064, -- Mithril Pocketwatch
    [44914] = 60065, -- Anvil of Titans
    [40684] = 60065, -- Mirror of Truth
    [49074] = 60065, -- Coren's Chromium Coaster
    [40430] = 60525, -- Majestic Dragon Figurine
    [40431] = 60314, -- Fury of the Five Flights
    [40432] = 60486, -- Illustration of the Dragon Soul
    [45308] = 65006, -- Eye of the Broodmother
    [42989] = 60196, -- Darkmoon Card: Berserker!
    [45490] = 64741, -- Pandora's Plea
    [45286] = 65014, -- Pyrite Infuser
    [45929] = 65003, -- Sif's Remembrance
    [46038] = 65024, -- Dark Matter
    [45518] = 64713, -- Flare of the Heavens
    [45609] = 64772, -- Comet's Trail
    [40255] = 60494, -- Dying Curse
    [38675] = 52424, -- Signet of the Dark Brotherhood
    [38674] = 52419, -- Soul Harvester's Charm
    [39229] = 60492, -- Embrace of the Spider
    [43573] = 58904, -- Tears of Bitter Anguish
    [37835] = 49623, -- Je'Tze's Bell
    [40685] = 60062, -- The Egg of Mortal Essence
    [49078] = 60062, -- Ancient Pickled Egg
    [47215] = 67666, -- Tears of the Vanquished
    [40382] = 60538, -- Soul of the Dead
    [40256] = 60437, -- Grim Troll
    [40258] = 60530, -- Forethought Talisman
    [40373] = 60488, -- Extract of Necromantic Power
    [45507] = 64765, -- The General's Heart
    [45931] = 65019, -- Mjolnir Runestone
    [45522] = 64790, -- Blood of the Old God
    [50198] = 71403, -- Needle-Encrusted Scorpion
    [45535] = 64739, -- Show of Faith
    [42988] = 57350, -- Darkmoon Card: Illusion
    [42990] = 60203, -- Darkmoon Card: Death
    [38572] = 51359, -- Bounty Procurement Enhancer (10s ICD)
    [30619] = 38324, -- Fel Reaver's Piston
    [30663] = 37243, -- Fathom-Brooch of the Tidewalker
    [32770] = 41261, -- Skyguard Silver Cross
    [32771] = 41263, -- Airman's Ribbon of Gallantry
    [34470] = 45055, -- Timbal's Focusing Crystal
    [38358] = 51353, -- Arcane Revitalizer
    [38359] = 51348, -- Goblin Repetition Reducer

    [42128] = 55915, -- Battlemaster's Hostility
    [42129] = 55915, -- Battlemaster's Accuracy
    [42130] = 55915, -- Battlemaster's Avidity
    [42131] = 55915, -- Battlemaster's Conviction
    [42132] = 55915, -- Battlemaster's Bravery
    [42133] = 67596, -- Battlemaster's Fury
    [42134] = 67596, -- Battlemaster's Precision
    [42135] = 67596, -- Battlemaster's Vivacity
    [42136] = 67596, -- Battlemaster's Rage
    [42137] = 67596, -- Battlemaster's Ruination
    [50356] = 71586, -- Corroded Skeleton Key
    [50259] = 71564, -- Nevermelting Ice Crystal
    [48724] = 67684, -- Talisman of Resurgence
    [50260] = 71568, -- Ephemeral Snowflake
    [46051] = 64999, -- Meteorite Crystal
    [47734] = 67695, -- Mark of Supremacy
    [50235] = 71569, -- Ick's Rotting Thumb
    [49080] = 68443, -- Brawler's Souvenir
    [50357] = 71579, -- Maghia's Misguided Quill
    [40257] = 60286, -- Defender's Code
    [45292] = 65008, -- Energy Siphon
    [45313] = 65011, -- Furnace Stone
    [47735] = 67694, -- Glyph of Indomitability
    [45158] = 64763, -- Heart of Iron
    [45148] = 64712, -- Living Flame
    [39257] = 60439, -- Loatheb's Shadow
    [40531] = 60319, -- Mark of Norgannon
    [46086] = 64524, -- Platinum Disks of Battle
    [46087] = 64525, -- Platinum Disks of Sorcery
    [46088] = 64527, -- Platinum Disks of Swiftness
    [39292] = 60180, -- Repelling Charge
    [46021] = 65012, -- Royal Seal of King Llane
    [40372] = 60258, -- Rune of Repulsion
    [45466] = 64707, -- Scale of Fates
    [48722] = 67683, -- Shard of the Crystal Heart
    [39388] = 60527, -- Spirit-World Glass
    [40683] = 60054, -- Valor Medal of the First War
    [45263] = 64800, -- Wrathstone
    [37254] = 48333, -- Super Simian Sphere

    [37166] = 60305, -- Sphere of Red Dragon's Blood
    [37220] = 60218, -- Essence of Gossamer
    [37264] = 60483, -- Pendulum of Telluric Currents
    [37390] = 60302, -- Meteorite Whetstone
    [37638] = 60180, -- Offering of Sacrifice
    [37657] = 60520, -- Spark of Life
    [37660] = 60479, -- Forge Ember
    [37723] = 60299, -- Incisor Fragment
    [37734] = 60517, -- Talisman of Troll Divinity
    [37844] = 60521, -- Winged Talisman
    [37872] = 60215, -- Lavanthor's Talisman
    [37873] = 60480, -- Mark of the War Prisoner
    [42341] = 56121, -- Figurine - Ruby Hare
    [42395] = 68351, -- Figurine - Twilight Serpent
    [42413] = 56186, -- Figurine - Sapphire Owl
    [44063] = 59757, -- Figurine - Monarch Crab
    [45131] = 63250, -- Jouster's Fury
    [45219] = 63250, -- Jouster's Fury
    [36972] = 60471, -- Tome of Arcane Phenomena
    [36993] = 60214, -- Seal of the Pantheon
    [37064] = 60307, -- Vestige of Haldor
    [37111] = 60515, -- Soul Preserver
    [44013] = 59657, -- Cannoneer's Fuselighter
    [44014] = 59658, -- Fezzik's Pocketwatch
    [44015] = 59657, -- Cannoneer's Morale
    [40767] = 55018, -- Sonic Booster
    [40865] = 55019, -- Noise Machine
    [36871] = 47806, -- Fury of the Encroaching Storm
    [36872] = 47807, -- Mender of the Oncoming Dawn
    [36874] = 47816, -- Horn of the Herald
    [38257] = 47816, -- Strike of the Seas
    [38258] = 50261, -- Sailor's Knotted Charm
    [38259] = 50263, -- First Mate's Pocketwatch

    -- 174
    [38763] = 61426, -- Futuresight Rune
    [38764] = 61427, -- Rune of Finite Variation
    [38765] = 61428, -- Rune of Infinite Power
    [43829] = 59345, -- Crusader's Locket
    [43836] = 61620, -- Thorny Rose Brooch
    [43837] = 61617, -- Softly Glowing Orb
    [43838] = 61618, -- Chuchu's Tiny Box of Horrors
    -- 158
    [39811] = 62088, -- Badge of the Infiltrator
    [39819] = 48875, -- Bloodbinder's Runestone
    [39821] = 48875, -- Spiritist's Focus
    [39889] = 55747, -- Horn of Argent Fury
    -- 154
    [38760] = 48875, -- Mendicant's Charm
    [38761] = 61778, -- Talon of Hatred
    [38762] = 48875, -- Insignia of Bloody Fire
    -- 146
    [38070] = 51985, -- Foresight's Anticipation
    [38071] = 54839, -- Valonforth's Remembrance
    [38072] = 54842, -- Thunder Capacitor
    [38073] = 33662, -- Will of the Red Dragonflight
    [38080] = 51978, -- Automated Weapon Coater
    [38081] = 51987, -- Scarab of Isanoth
    -- 138
    [35935] = 47215, -- Infused Coldstone Rune
    [35937] = 47217, -- Braxley's Backyard Moonshine
    [37555] = 48846, -- Warsong's Wrath
    [37556] = 48847, -- Talisman of the Tundra
    [37557] = 48848, -- Warsong's Fervor
    [37558] = 48855, -- Tidal Boon
    [37559] = 54738, -- Serrah's Star
    [37560] = 48865, -- Vial of Renewal
    [37562] = 48868, -- Fury of the Crimson Drake
    [38212] = 54696, -- Death Knight's Anguish
    [38213] = 48846, -- Harbinger's Wrath

    -- TBC
    [44073] = 59821, -- Frenzyheart Insignia of Fury
    [44074] = 59789, -- Oracle Talisman of Ablution
    [41587] = 44055, -- Battlemaster's Celerity
    [41588] = 44055, -- Battlemaster's Aggression
    [41589] = 44055, -- Battlemaster's Resolve
    [41590] = 44055, -- Battlemaster's Courage
    [34427] = 45040, -- Blackened Naaru Sliver
    [34428] = 45049, -- Steely Naaru Sliver
    [34429] = 45042, -- Shifting Naaru Sliver
    [34430] = 45052, -- Glimmering Naaru Sliver
    [32483] = 40396, -- The Skull of Gul'dan
    [32496] = 37656, -- Memento of Tyrande
    [32485] = 40459, -- Ashtongue Talisman of Valor
    [32487] = 40487, -- Ashtongue Talisman of Swiftness
    [32488] = 40483, -- Ashtongue Talisman of Insight
    [32492] = 40461, -- Ashtongue Talisman of Lethality
    [32493] = 40480, -- Ashtongue Talisman of Shadows
    [32501] = 40464, -- Shadowmoon Insignia
    [32505] = 40477, -- Madness of the Betrayer
    [33828] = 43710, -- Tome of Diabolic Remedy
    [33829] = 43712, -- Hex Shrunken Head
    [33830] = 43713, -- Ancient Aqir Artifact
    [33831] = 43716, -- Berserker's Call
    [30446] = 58157, -- Solarian's Sapphire
    [30447] = 37198, -- Tome of Fiery Redemption
    [30448] = 37508, -- Talon of Al'ar
    [30450] = 37174, -- Warp-Spring Coil
    [30620] = 38325, -- Spyglass of the Hidden Fleet
    [30626] = 38348, -- Sextant of Unstable Currents
    [30627] = 42084, -- Tsunami Talisman
    [30629] = 38351, -- Scarab of Displacement
    [30665] = 40402, -- Earring of Soulful Meditation
    [28789] = 34747, -- Eye of Magtheridon
    [28830] = 34775, -- Dragonspine Trophy
    [35693] = 46780, -- Figurine - Empyrean Tortoise
    [35700] = 46783, -- Figurine - Crimson Serpent
    [35702] = 46784, -- Figurine - Shadowsong Panther
    [35703] = 46785, -- Figurine - Seaspray Albatross
    [28528] = 34519, -- Moroes' Lucky Pocket Watch
    [28590] = 38332, -- Ribbon of Sacrifice
    [28727] = 35095, -- Pendant of the Violet Eye
    [28785] = 37658, -- The Lightning Capacitor
    [34472] = 45053, -- Shard of Contempt
    [29370] = 35163, -- Icon of the Silver Crescent
    [29376] = 35165, -- Essence of the Martyr
    [29383] = 35166, -- Bloodlust Brooch
    [29387] = 35169, -- Gnomeregan Auto-Blocker 600
    [31856] = 39439, -- Darkmoon Card: Crusade
    [31857] = 39443, -- Darkmoon Card: Wrath

    [24125] = 31039, -- Figurine - Dawnstone Crab
    [24126] = 31040, -- Figurine - Living Ruby Serpent
    [24127] = 31045, -- Figurine - Talasite Owl
    [24128] = 31047, -- Figurine - Nightseye Panther
    [27529] = 33089, -- Figurine of the Colossus
    [27683] = 33370, -- Quagmirran's Eye
    [27770] = 39228, -- Argussian Compass
    [27828] = 33400, -- Warp-Scarab Brooch
    [28121] = 34106, -- Icon of Unyielding Courage
    [28190] = 33370, -- Scarab of the Infinite Cycle
    [28223] = 34000, -- Arcanist's Stone
    [28288] = 33807, -- Abacus of Violent Odds
    [28370] = 38346, -- Bangle of Endless Blessings
    [28418] = 34321, -- Shiffar's Nexus-Horn
    [29132] = 35337, -- Scryer's Bloodgem
    [29179] = 35337, -- Xi'ri's Gift
    [32534] = 40538, -- Brooch of the Immortal King
    [32654] = 40724, -- Crystalforged Trinket
    [32658] = 40729, -- Badge of Tenacity
    [27891] = 33479, -- Adamantine Figurine
    [28034] = 33649, -- Hourglass of the Unraveller
    [30300] = 36372, -- Dabiri's Enigma
    [24376] = 31771, -- Runed Fungalcap
    [28040] = 33662, -- Vengeance of the Illidari
    [28041] = 33667, -- Bladefist's Breadth
    [28042] = 33668, -- Regal Protectorate
    [21473] = 26166, -- Eye of Moam
    [24390] = 31794, -- Auslese's Light Channeler
    [21488] = 26168, -- Fetish of Chitinous Spikes

    [30340] = 36432, -- Starkiller's Bauble
    [30293] = 36347, -- Heavenly Inspiration
    [29776] = 35733, -- Core of Ar'kelos
    [25634] = 32367, -- Oshu'gun Relic
    [25628] = 32362, -- Ogre Mauler's Badge
    [25633] = 32362, -- Uniting Charm
    [31615] = 33662, -- Ancient Draenei Arcane Relic
    [31617] = 33667, -- Ancient Draenei War Talisman
    [25936] = 39201, -- Terokkar Tablet of Vim
    [25937] = 39200, -- Terokkar Tablet of Precision
    [25619] = 32355, -- Glowing Crystal Insignia
    [25620] = 32355, -- Ancient Crystal Talisman
    [25787] = 32600, -- Charm of Alacrity
    [25994] = 32955, -- Rune of Force
    [25995] = 32956, -- Star of Sha'naar
    [25996] = 32957, -- Emblem of Perseverance
    -- Classic
    [15867] = 19638, -- Prismcharm
    [21777] = 26600, -- Figurine - Emerald Owl
    [17774] = 21970, -- Mark of the Chosen
    [18951] = 12438, -- Evonice's Landin' Pilla
    [2820]  = 14530, -- Nifty Stopwatch
    [21756] = 26571, -- Figurine - Golden Hare
    [21748] = 26551, -- Figurine - Jade Owl
    [5079]  =  1139, -- Cold Basilisk Eye
    [4397]  =  4079, -- Gnomish Cloaking Device
    [21758] = 26576, -- Figurine - Black Pearl Panther
    [21760] = 26581, -- Figurine - Truesilver Crab
}

-- On-use trinkets. Value is the item's own cooldown in seconds.
-- 0 means the item is activated but has no listed cooldown.
-- These are not proc ICDs. GetItemSpell also catches other on-use trinkets at runtime.
-- Medallion of the Alliance: 28234-28238, 30348-30351, 37864, 38589, 42123, 42124, 51377
-- Medallion of the Horde: 28239-28243, 30343-30346, 37865, 38588, 42122, 42126, 51378
-- Corroded Skeleton Key 50356. Herkuml War Token 50355 is a proc with no ICD and is not listed here.
DB.TRINKET_ON_USE = {
    [18845] = 300, [18854] = 300, [28234] = 120, [28235] = 120, [28236] = 120, [28237] = 120, [28238] = 120, [28239] = 120,
    [28240] = 120, [28241] = 120, [28242] = 120, [28243] = 120, [30343] = 120, [30344] = 120, [30345] = 120, [30346] = 120,
    [30348] = 120, [30349] = 120, [30350] = 120, [30351] = 120, [33832] = 180, [34049] = 180, [34050] = 180, [34162] = 180,
    [34163] = 180, [34576] = 180, [34577] = 180, [34578] = 180, [34579] = 180, [34580] = 180, [35326] = 180, [35327] = 180,
    [35693] = 120, [35694] = 300, [35700] = 120, [35702] = 90, [35703] = 180, [35935] = 120, [35937] = 120, [36871] = 90,
    [36872] = 120, [36874] = 120, [36972] = 120, [36993] = 120, [37166] = 120, [37254] = 3600, [37555] = 120, [37556] = 120,
    [37557] = 120, [37558] = 120, [37560] = 120, [37562] = 120, [37638] = 120, [37723] = 120, [37734] = 120, [37844] = 120,
    [37864] = 120, [37865] = 120, [37872] = 120, [37873] = 120, [38070] = 120, [38073] = 120, [38080] = 120, [38081] = 120,
    [38213] = 120, [38257] = 120, [38258] = 120, [38259] = 120, [38287] = 120, [38288] = 120, [38289] = 120, [38290] = 120,
    [38588] = 120, [38589] = 120, [38760] = 120, [38761] = 120, [38762] = 120, [38763] = 120, [38764] = 120, [38765] = 120,
    [39257] = 120, [39292] = 180, [39388] = 120, [39811] = 120, [39819] = 120, [39821] = 120, [40257] = 120, [40372] = 120,
    [40476] = 300, [40477] = 300, [40483] = 300, [40531] = 120, [40532] = 60, [40683] = 120, [41587] = 180, [41588] = 180,
    [41589] = 180, [41590] = 180, [42122] = 120, [42123] = 120, [42124] = 120, [42126] = 120, [42128] = 180, [42129] = 180,
    [42130] = 180, [42131] = 180, [42132] = 180, [42133] = 180, [42134] = 180, [42135] = 180, [42136] = 180, [42137] = 180,
    [42341] = 180, [42395] = 120, [42413] = 300, [42988] = 300, [43836] = 120, [43837] = 120, [44013] = 120, [44014] = 120,
    [44015] = 120, [44063] = 60, [44097] = 300, [44098] = 300, [44579] = 120, [44597] = 120, [44869] = 0, [44870] = 0,
    [45148] = 120, [45158] = 120, [45263] = 120, [45292] = 120, [45313] = 120, [45466] = 120, [46021] = 120, [46051] = 120,
    [46081] = 120, [46082] = 120, [46083] = 120, [46084] = 120, [46085] = 120, [46086] = 120, [46087] = 120, [46088] = 120,
    [46312] = 120, [47080] = 180, [47088] = 180, [47290] = 180, [47451] = 180, [47725] = 120, [47726] = 120, [47727] = 120,
    [47728] = 120, [47734] = 120, [47735] = 120, [47879] = 120, [47880] = 120, [47881] = 120, [47882] = 120, [47946] = 120,
    [47947] = 120, [47948] = 120, [47949] = 120, [48018] = 120, [48019] = 120, [48020] = 120, [48021] = 120, [48722] = 120,
    [48724] = 120, [49080] = 120, [50235] = 180, [50259] = 180, [50260] = 120, [50339] = 120, [50346] = 120, [50354] = 120,
    [50356] = 120, [50357] = 120, [50361] = 60, [50364] = 60, [50726] = 120, [51377] = 120, [51378] = 120, [54573] = 120,
    [54589] = 120,
}

--                 STR    AGI    INT    SPI
local DARKMOON = {60229, 60233, 60234, 60235}
local DEATH_HEROIC = {67772, 67773}
local DEATH_NORMAL = {67703, 67708}
local DBW_HEROIC = {
    71556, -- agility
    71557, -- arp
    71558, -- ap
    71559, -- crit
    71560, -- haste
    71561, -- strength
}
local DBW_NORMAL = {
    71484, -- strength
    71485, -- agility
    71486, -- ap
    71487, -- arp
    71491, -- crit
    71492, -- haste
}

DB.TRINKET_PROC_MULTIBUFF = {
    [42987] = DARKMOON, -- Strength
    [44253] = DARKMOON, -- Agility
    [44254] = DARKMOON, -- Spirit
    [44255] = DARKMOON, -- Intellect
    [47464] = DEATH_HEROIC,
    [47131] = DEATH_HEROIC,
    [47303] = DEATH_NORMAL,
    [47115] = DEATH_NORMAL,
    [50363] = DBW_HEROIC,
    [50362] = DBW_NORMAL,
}

DB.TRINKET_PROC_STACKS = {
    [71644] = 71643,
    [71601] = 71600,
    [64999] = 65000,
    [45040] = 45041,
    [45042] = 45043,
}

DB.ASHEN_RINGS = {
    [50397] = 72416, -- SP DD
    [50398] = 72416,
    [50399] = 72418, -- SP Heal
    [50400] = 72418,
    [50401] = 72412, -- ATK AGI
    [50402] = 72412,
    [50403] = 72414, -- TANK
    [50404] = 72414,
    [52571] = 72412, -- ATK STR
    [52572] = 72412,
}

DB.ENCHANTS = {
    ["3601"] = 54793, -- Frag Belt
    ["3604"] = 54758, -- Hyperspeed Accelerators
    ["3606"] = 54861, -- Nitro Boosts
    ["3722"] = 55637, -- Lightweave
    ["3730"] = 55775, -- Swordguard
    ["3790"] = 59626, -- Black Magic
    ["3789"] = 59620, -- Berserking
    ["2673"] = 28093, -- Mongoose
    ["3870"] = 64568, -- Blood Draining
    ["1900"] = 20007, -- Crusader
    ["3225"] = 42976, -- Executioner
    ["3859"] = 55001, -- Springy Arachnoweave
    ["3605"] = 55001, -- Flexweave Underlay
    -- ["3728"] = 55767, -- Darkglow
}

DB.ENCHANT_PROC_CD = {
    [55637] = 60, -- Lightweave
    [55775] = 55, -- Swordguard
    [59626] = 35, -- Black Magic
    [20007] = 0,  -- Crusader
    [28093] = 0,  -- Mongoose
    [42976] = 0,  -- Executioner
    [59620] = 0,  -- Berserking
    [64568] = 0,  -- Blood Draining
    -- [55767] = 45, -- Darkglow
}

DB.ITEM_QUALITY = {
    [1] = function() return 1.00, 1.00, 1.00 end,
    [2] = function() return 0.12, 1.00, 0.00 end,
    [3] = function() return 0.00, 0.44, 0.87 end,
    [4] = function() return 0.66, 0.33, 1.00 end,
    [7] = function() return 0.90, 0.80, 0.50 end,
}

DB.ITEM_PROC_TYPES = {
    [6] = "enchant",
    [8] = "enchant",
    [10] = "enchant",
    [11] = "ring",
    [12] = "ring",
    [13] = "trinket",
    [14] = "trinket",
    [15] = "enchant",
    [16] = "enchant",
    [17] = "enchant",
}

DB.ITEM_GROUP = {
    [6] = "Belt",
    [8] = "Boots",
    [10] = "Hands",
    [11] = "Ring",
    [12] = "Ring",
    [13] = "Trinket1",
    [14] = "Trinket2",
    [15] = "Cloak",
    [16] = "MainHand",
    [17] = "OffHand",
}

local function SlotDefault(x, y, size, edge, showIlvl)
	return {
		show = true,
		showIlvl = showIlvl and true or false,
		x = x,
		y = y,
		size = size,
		zoom = 0,
		border = 0,
		edge = edge,
		cdSize = 40,
		ilvlSize = 25,
		stacksSize = 50,
		glow = true,
	}
end

ICD.SlotDefaults = {
	[13] = SlotDefault(128, -172, 44, 10, true),
	[14] = SlotDefault(174, -172, 44, 10, true),
	[6]  = SlotDefault(121, -70, 30, 7, false),
	[10] = SlotDefault(151, -70, 30, 7, false),
	[8]  = SlotDefault(181, -70, 30, 7, false),
	[11] = SlotDefault(136, -100, 30, 7, false),
	[15] = SlotDefault(166, -100, 30, 7, false),
	[16] = SlotDefault(136, -130, 30, 7, false),
	[17] = SlotDefault(166, -130, 30, 7, false),
}

function ICD.BuildIconDefaults()
	local slots = {}
	for id, def in pairs(ICD.SlotDefaults) do
		local copy = {}
		for k, v in pairs(def) do copy[k] = v end
		slots[id] = copy
	end
	return {
		enabled = true,
		combatOnly = false,
		hideReady = false,
		useOnClick = false,
		stacksBottom = false,
		showDecimals = false,
		force30 = false,
		showProcIcon = false,
		fontFile = ICD.DEFAULT_FONT,
		chickenId = ICD.DEFAULT_CHICKEN,
		glow = { enabled = false, style = 1 },
		slots = slots,
		layoutSlot = 13,
		-- Per itemId: { glow = bool|nil, procIcon = "item"|"spell"|nil }.
		-- nil procIcon = item icon (trinket default). nil glow = follow Glow tab.
		trinketOverrides = {},
	}
end

-- True for on-use trinkets. The cooldown enable flag is not reliable: a Medallion
-- can report enable 0 while it is not currently usable, and some clients report
-- only the GCD through one of the cooldown APIs.
function ICD.IsOnUseItem(itemID)
	if type(itemID) ~= "number" then return false end
	local data = ICD.Data
	if data and data.TRINKET_ON_USE and data.TRINKET_ON_USE[itemID] then return true end
	if type(_G.GetItemSpell) == "function" then
		local spell = _G.GetItemSpell(itemID)
		if spell then return true end
	end
	return false
end

-- Best active use cooldown for an item. Ignores the GCD and the enable flag.
-- Returns start, duration or nil.
function ICD.GetUseCooldown(itemID, slot)
	if type(itemID) ~= "number" then return nil end
	local now = _G.GetTime()
	local bestS, bestD
	local function consider(s, d)
		if type(s) == "number" and type(d) == "number" and s > 0 and d > 1.5 and s + d > now then
			if not bestD or s + d > bestS + bestD then bestS, bestD = s, d end
		end
	end
	if type(_G.GetItemCooldown) == "function" then
		consider(_G.GetItemCooldown(itemID))
	end
	if type(slot) == "number" and type(_G.GetInventoryItemCooldown) == "function" then
		consider(_G.GetInventoryItemCooldown("player", slot))
	elseif type(_G.GetInventoryItemCooldown) == "function" then
		for s = 1, 19 do
			local id = _G.GetInventoryItemID and _G.GetInventoryItemID("player", s)
			if not id and _G.GetInventoryItemLink then
				local link = _G.GetInventoryItemLink("player", s)
				id = link and tonumber(string.match(link, "item:(%d+)"))
			end
			if id == itemID then
				consider(_G.GetInventoryItemCooldown("player", s))
				break
			end
		end
	end
	return bestS, bestD
end

-- Equip-swap ICD length for a slot/item, or nil if none (usable items, buff-only enchants, unknown).
-- Returns durationSeconds, spellID.
function ICD.GetEquipSwapCD(slot, itemID)
	if type(slot) ~= "number" or type(itemID) ~= "number" then return nil end
	local data = ICD.Data
	if not data then return nil end
	local procType = data.ITEM_PROC_TYPES[slot]
	if not procType then return nil end

	if ICD.IsOnUseItem(itemID) then return nil end
	local _, _, usable = _G.GetInventoryItemCooldown("player", slot)
	if usable == 1 then return nil end

	local spell, cd
	if procType == "trinket" then
		spell = data.TRINKET_PROC_ID[itemID]
		if not spell and not data.TRINKET_PROC_MULTIBUFF[itemID] then return nil end
		cd = data.TRINKET_PROC_CD[itemID] or 45
	elseif procType == "ring" then
		spell = data.ASHEN_RINGS[itemID]
		if not spell then return nil end
		cd = data.ENCHANT_PROC_CD[spell] or 60
	elseif procType == "enchant" then
		local link = _G.GetInventoryItemLink("player", slot)
		if not link then return nil end
		-- Prefer full item:id:enchant form; fall back to legacy digit:digit match.
		local ench = link:match("item:%d+:(%d+)") or link:match("%d:(%d+)")
		spell = ench and data.ENCHANTS[ench]
		if not spell then return nil end
		cd = data.ENCHANT_PROC_CD[spell] or 60
	else
		return nil
	end
	if not cd or cd <= 0 then return nil end
	return cd, spell
end