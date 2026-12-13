-- Race onboarding routes based on the installed ForeverDB quest data.

local durotarCoastalCircuit = {
    map = 1411, bounds = {0.60, 0.76, 0.42, 0.91},
    objectives = {808, 815, 817, 825, 826, 97223, 97225},
    alongTheWay = 818,
    returnObjective = 786,
    returnBounds = {0.45, 0.76, 0.74, 0.91},
}
local _, ns = ...

-- Both Skyborne races share the island steps in Route.lua.
ns.skyborneRaces = { [95] = true, [96] = true }

ns.starts = {
    [1] = {
        { id = "northshire", level = 1, title = "Northshire Abbey",
          text = "Meet Marshal McBride and work the kobold and wolf quests around the abbey. Return to the quest givers between short loops, then report to Goldshire when the abbey sends you onward.",
          quests = { { id = 783, title = "A Threat Within" }, { id = 7, title = "Kobold Camp Cleanup" }, { id = 15, title = "Investigate Echo Ridge" }, { id = 18, title = "Brotherhood of Thieves" }, { id = 21, title = "Skirmish at Echo Ridge" }, { id = 33, title = "Wolves Across the Border" } } },
        { id = "goldshire", level = 5, title = "Goldshire and Elwynn Forest",
          text = "Use Goldshire as the next hub. Work its nearby farms and forests, completing quests in short loops and returning to Goldshire for turn-ins. Continue to Westfall after the Elwynn quests are exhausted.",
          quests = { { id = 54, title = "Report to Goldshire" }, { id = 6, title = "Bounty on Garrick Padfoot" }, { id = 52, title = "Protect the Frontier" }, { id = 40, title = "A Fishy Peril" } } },
    },
    [2] = {
        { id = "valley_trials", level = 1, title = "Valley of Trials",
          text = "Report to Gornek and follow the nearby training quests. Clear the scorpids and boars around the valley before taking the road east toward Razor Hill.",
          quests = { { id = 4641, title = "Your Place in the World" }, { id = 788, title = "Cutting Teeth" }, { id = 789, title = "Sting of the Scorpid" }, { id = 790, title = "Sarkoth", enRouteQuest = 788 },
              { id = 804, title = "Sarkoth", deliver = true, optional = true, hubHandoff = true },
              { id = 98576, title = "Glyphic Parchment", classID = 8, deliver = true, optional = true } } },
        { id = "durotar_hubs", level = 5, fieldCircuit = durotarCoastalCircuit, title = "Razor Hill and Sen'jin Village",
          text = "Use Razor Hill and Sen'jin Village for the Durotar quest loops. Clear the local peons, pirates and troll objectives, returning to each hub for turn-ins. At the end of the zone, travel north to Orgrimmar for the next Horde route and Ragefire Chasm preparations.",
          quests = { { id = 805, title = "Report to Sen'jin Village", minLevel = 5, deliver = true, optional = true, preferred = true },
                     { id = 96652, title = "The Adventurer", minLevel = 5, deliver = true, optional = true },
                     { id = 5441, title = "Lazy Peons" }, { id = 6394, title = "Thazz'ril's Pick" }, { id = 784, title = "Vanquish the Betrayers", unlockNearby = 825 },
                     { id = 825, title = "From The Wreckage....", minLevel = 7, optional = true, hubHandoff = true },
                     { id = 99048, title = "A Missing Hand", minLevel = 8, deliver = true, optional = true },
                     { id = 830, title = "The Admiral's Orders", deliver = true, optional = true, acceptedOnly = true }, { id = 808, title = "Minshina's Skull" }, { id = 823, title = "Report to Orgnil" }, { id = 815, title = "Break a Few Eggs" } } },
    },
    [3] = {
        { id = "coldridge", level = 1, title = "Coldridge Valley",
          text = "Follow Sten Stoutarm's opening instructions and clear the nearby wolves, boars and troggs. Finish the valley quests before continuing to Kharanos.",
          quests = { { id = 179, title = "Dwarven Outfitters" }, { id = 183, title = "The Boar Hunter" }, { id = 182, title = "The Troll Cave" }, { id = 233, title = "Coldridge Valley Mail Delivery" } } },
        { id = "kharanos", level = 5, title = "Kharanos and Dun Morogh",
          text = "Use Kharanos as the next hub and work the nearby trogg, boar and supply quests. At level 12, continue through Dun Morogh toward Ironforge and the wider Alliance quest routes.",
          quests = { { id = 170, title = "A New Threat" }, { id = 384, title = "Beer Basted Boar Ribs" }, { id = 312, title = "Tundra MacGrann's Stolen Stash" } } },
    },
    [4] = {
        { id = "shadowglen", level = 1, title = "Shadowglen",
          text = "Follow the balance and woodland protection quests around Shadowglen. Return to the grove between loops, then continue to Dolanaar when the opening area is complete.",
          quests = { { id = 456, title = "The Balance of Nature" }, { id = 457, title = "The Balance of Nature" }, { id = 458, title = "The Woodland Protector" }, { id = 459, title = "The Woodland Protector" } } },
        { id = "dolanaar", level = 5, title = "Dolanaar and Teldrassil",
          text = "Use Dolanaar as the next hub. Work the nearby furbolg and wildlife quests, then follow the road toward Darnassus after completing the local objectives.",
          quests = { { id = 488, title = "Zenn's Bidding" }, { id = 475, title = "A Troubling Breeze" }, { id = 476, title = "Gnarlpine Corruption" }, { id = 483, title = "The Relics of Wakening" }, { id = 487, title = "The Road to Darnassus" }, { id = 486, title = "Ursal the Mauler" } } },
    },
    [5] = {
        { id = "deathknell", level = 1, title = "Deathknell",
          text = "Begin at Deathknell and clear the nearby mindless undead and graveyard quests. Continue north to Brill when the starting area quests point you there.",
          quests = { { id = 363, title = "Rude Awakening" }, { id = 364, title = "The Mindless Ones" }, { id = 376, title = "The Damned" } } },
        { id = "brill", level = 5, title = "Brill and Tirisfal Glades",
          text = "Use Brill as the next hub and work the nearby farms and undead camps. At level 12, travel to Undercity; for Ragefire Chasm, take the zeppelin from Tirisfal to Orgrimmar and prepare there.",
          quests = { { id = 404, title = "A Putrid Task" }, { id = 375, title = "The Chill of Death" }, { id = 365, title = "Fields of Grief" }, { id = 398, title = "WANTED: Maggot Eye" } } },
    },
    [6] = {
        { id = "camp_narache", level = 1, title = "Camp Narache",
          text = "Take the opening hunt from Grull Hawkwind and help the tribe with the Humble Task and Earthmother rites. Continue to Bloodhoof Village as the quests lead you there.",
          quests = { { id = 747, title = "The Hunt Begins" }, { id = 750, title = "The Hunt Continues" }, { id = 752, title = "A Humble Task" }, { id = 753, title = "A Humble Task" }, { id = 755, title = "Rites of the Earthmother" }, { id = 757, title = "Rite of Strength" } } },
        { id = "bloodhoof", level = 5, title = "Bloodhoof Village and Mulgore",
          text = "Use Bloodhoof Village as the next hub and continue the Earthmother chain alongside local wildlife quests. At level 12, go to Thunder Bluff; for Ragefire Chasm, cross the Barrens toward Orgrimmar and prepare there.",
          quests = { { id = 763, title = "Rites of the Earthmother" }, { id = 748, title = "Poison Water" }, { id = 754, title = "Winterhoof Cleansing" }, { id = 767, title = "Rite of Vision" }, { id = 771, title = "Rite of Vision" }, { id = 772, title = "Rite of Vision" }, { id = 773, title = "Rite of Wisdom" }, { id = 775, title = "Journey into Thunder Bluff" } } },
    },
    [7] = {
        { id = "coldridge", level = 1, title = "Coldridge Valley",
          text = "Gnomes share the common Coldridge Valley quests with dwarves. Clear the nearby boars, troggs and supply objectives, then continue to Kharanos.",
          quests = { { id = 179, title = "Dwarven Outfitters" }, { id = 183, title = "The Boar Hunter" }, { id = 182, title = "The Troll Cave" }, { id = 233, title = "Coldridge Valley Mail Delivery" } } },
        { id = "kharanos", level = 5, title = "Kharanos and Dun Morogh",
          text = "Use Kharanos as the next hub and work the nearby trogg, boar and supply quests. At level 12, continue through Dun Morogh toward Ironforge and the wider Alliance quest routes.",
          quests = { { id = 170, title = "A New Threat" }, { id = 384, title = "Beer Basted Boar Ribs" }, { id = 312, title = "Tundra MacGrann's Stolen Stash" } } },
    },
    [8] = {
        { id = "valley_trials", level = 1, title = "Valley of Trials",
          text = "Trolls share the Durotar opening with orcs. Follow the training quests through the Valley of Trials, then use Sen'jin Village and Razor Hill as the next hubs.",
          quests = { { id = 4641, title = "Your Place in the World" }, { id = 788, title = "Cutting Teeth" }, { id = 789, title = "Sting of the Scorpid" }, { id = 790, title = "Sarkoth", enRouteQuest = 788 },
              { id = 804, title = "Sarkoth", deliver = true, optional = true, hubHandoff = true },
              { id = 98576, title = "Glyphic Parchment", classID = 8, deliver = true, optional = true } } },
        { id = "durotar_hubs", level = 5, fieldCircuit = durotarCoastalCircuit, title = "Sen'jin Village and Razor Hill",
          text = "Work the local troll, pirate and supply quests from Sen'jin Village and Razor Hill. At the end of the zone, travel north to Orgrimmar for the next Horde route and Ragefire Chasm preparations.",
          quests = { { id = 808, title = "Minshina's Skull" }, { id = 823, title = "Report to Orgnil" }, { id = 815, title = "Break a Few Eggs" }, { id = 784, title = "Vanquish the Betrayers", unlockNearby = 825 },
                     { id = 825, title = "From The Wreckage....", minLevel = 7, optional = true, hubHandoff = true },
                     { id = 99048, title = "A Missing Hand", minLevel = 8, deliver = true, optional = true },
                     { id = 830, title = "The Admiral's Orders", deliver = true, optional = true, acceptedOnly = true } } },
    },
}

-- High Order uses its own variants of the island finale quests.
ns.allianceFinale = {
    id = "skyborne_alliance_departure", level = 12,
    title = "Alliance departure from Zephras Isle",
    text = "After the shared island story, take The Fate of Zephras from Elaadrin Evengale, then What Comes Next to board the skycutter. Speak with Danaaris Stargale in Dalaran for The Magical City of Dalaran, then follow Welcome to Azeroth to Stormwind.",
    quests = { { id = 94369, title = "The Fate of Zephras" }, { id = 93089, title = "What Comes Next" }, { id = 94946, title = "The Magical City of Dalaran" } },
}
