-- Horde Windshaper Skyborne solo route for WoW Forever.
-- Dungeon entries are optional detours; every level band has an outdoor path.
local _, ns = ...

ns.steps = {
    {
        id = "zephras_1_5", level = 1, title = "Thendal Grove: learn the island",
        text = "Speak with Ailee Farheart for Coming of Age, then find Rorian the Dayseeker in Thendal Grove. Pair Harmony in Balance with Infestation Investigation. Return to Rorian and follow Elemental Unrest to Yala Windwatcher before tackling Agitators.",
        quests = {
            { id = 92460, title = "Coming of Age" },
            { id = 92461, title = "Harmony in Balance" },
            { id = 92462, title = "Infestation Investigation" },
            { id = 92464, title = "Elemental Unrest" },
            { id = 92465, title = "Agitators" },
        },
    },
    {
        id = "zephras_5_9", level = 5, title = "Shen'dar Highlands and villages",
        text = "Report to Constable Aonda in Shen'dar Village after The Next Step. Work the Prideclaw, hippogryph and bandit quests around the highlands, returning to the village to turn in. If a quest is too difficult alone, skip it and continue nearby kill or gathering quests.",
        quests = {
            { id = 92472, title = "The Next Step" },
            { id = 92514, title = "Welcome to Shen'dar Village" },
            { id = 92515, title = "The Problem With Prideclaws" },
            { id = 92516, title = "Hippogryph Harassment" },
            { id = 92528, title = "Among the Faithful" },
        },
    },
    {
        id = "zephras_9_12", level = 9, title = "Valanaar and Gustberry Lowlands",
        text = "Follow the Broken Construct and village chains into Valanaar. Take the local orchard, lowlands and cult quests as they appear; complete one loop and return to the quest giver before pushing toward the Shrine of Akir. Solo the named enemies cautiously and skip a stalled elite.",
        quests = {
            { id = 92698, title = "What Is My Purpose?" },
            { id = 92700, title = "The Grand Skyseer" },
            { id = 93735, title = "The Broken Construct" },
            { id = 93737, title = "The Broken Construct" },
            { id = 93738, title = "The Broken Construct" },
            { id = 93746, title = "A Firm Response" },
            { id = 92679, title = "Blood Tithe" },
        },
    },
    {
        id = "zephras_12_13", level = 12, title = "Finish the island story",
        text = "At Valanaar, take the finale chain when offered. The Horde exit sequence is The Fate of Zephras → What Comes Next → The Earthen Ring. What Comes Next sends you to Ayessa Dawnsinger. Board the skycutter to Mulgore for The Earthen Ring, speak with Alaana Stormwalker, and travel to Thunder Bluff. Finish nearby unfinished island quests first for solo experience.",
        quests = {
            { id = 93836, title = "The Fate of Zephras" },
            { id = 93090, title = "What Comes Next" },
            { id = 95349, title = "The Earthen Ring" },
        },
    },
    {
        id = "rfc", level = 13, title = "Ragefire Chasm (RFC)", dungeon = true,
        text = "In Thunder Bluff, get Rahauro's two quests on Elder Rise. Head east across the Barrens toward Orgrimmar and learn the Crossroads flight point on the way. In Orgrimmar pick up Slaying the Beast from Neeru Fireblade. While recruiting, start Hidden Enemies with Thrall and finish its outdoor Skull Rock and city steps until the objective names Bazzalan and Jergosh. If already visiting Undercity, ask Varimathras for The Power to Destroy... Enter at the Cleft of Shadow. Inside, search Maur Grimtotem's corpse and accept Returning the Lost Satchel. After the run turn in locally; save Rahauro for your next Thunder Bluff visit.",
        quests = {
            { id = 5726, title = "Hidden Enemies", dungeonPrep = true },
            { id = 5727, title = "Hidden Enemies", dungeonPrep = true },
            { id = 5728, title = "Hidden Enemies" },
            { id = 5723, title = "Testing an Enemy's Strength" },
            { id = 5722, title = "Searching for the Lost Satchel" },
            { id = 5724, title = "Returning the Lost Satchel" },
            { id = 5761, title = "Slaying the Beast" },
            { id = 5725, title = "The Power to Destroy..." },
        },
    },
    {
        id = "silverpine_14_16", level = 14, title = "Silverpine Forest: the Forsaken road",
        text = "In Tirisfal, do both Rear Guard Patrol quests for Deathguard Linnea, then see Deathguard Kristof. At the Sepulcher, learn the flight point and pick up Tabitha's request and A Recipe For Death. Pair the Silverpine collection stops before visiting the Undercity apothecaries. The last Recipe step opens at 17 and The New Plague at 18, so defer them if you run the Ruins earlier.",
        quests = {
            { id = 477, title = "Border Crossings" },
            { id = 356, title = "Rear Guard Patrol" },
            { id = 99156, title = "Rear Guard Patrol" },
            { id = 447, title = "A Recipe For Death" },
            { id = 450, title = "A Recipe For Death" },
            { id = 451, title = "A Recipe For Death", optional = true },
            { id = 92422, title = "The Wrath of Rath'mael", optional = true },
            { id = 92401, title = "A Frightened Request" },
            { id = 264, title = "Until Death Do Us Part", optional = true, quick = true, deliver = true },
            { id = 428, title = "Lost Deathstalkers", optional = true, quick = true, deliver = true },
            { id = 429, title = "Wild Hearts", prev = 428, optional = true, quick = true },
            { id = 438, title = "The Decrepit Ferry", optional = true, quick = true, deliver = true },
            { id = 439, title = "Rot Hide Clues", optional = true, quick = true },
        },
    },
    {
        id = "rol", level = 15, title = "Ruins of Lordaeron (RoL)", dungeon = true,
        entrance = {1420,0.633,0.675},
        text = "Complete both Rear Guard Patrols before asking Kristof for The Wrath of Rath'mael. Finish A Recipe For Death before taking The New Plague at level 18. Pick up Light's Justice in Undercity and A Frightened Request at the Sepulcher. Enter through the ruins above Undercity. Investigate Edward, collect limbs, kill Rath'mael, and check Witherfang for the strain if you have that quest. Turn in with your city and Brill givers, then return to Tabitha in Silverpine.",
        quests = {
            { id = 356, title = "Rear Guard Patrol", dungeonPrep = true },
            { id = 99156, title = "Rear Guard Patrol", dungeonPrep = true },
            { id = 447, title = "A Recipe For Death", dungeonPrep = true },
            { id = 450, title = "A Recipe For Death", dungeonPrep = true },
            { id = 451, title = "A Recipe For Death", dungeonPrep = true },
            { id = 92401, title = "A Frightened Request" },
            { id = 92421, title = "Light's Justice" },
            { id = 92422, title = "The Wrath of Rath'mael" },
            { id = 95216, title = "The New Plague" },
            { id = 95204, title = "Crest of Lordaeron", deliver = true, acceptedOnly = true },
            { id = 97288, title = "Unending Torment", deliver = true, acceptedOnly = true },
            { id = 264, title = "Until Death Do Us Part", quick = true, deliver = true, dungeonPrep = true },
            { id = 428, title = "Lost Deathstalkers", quick = true, deliver = true, dungeonPrep = true },
            { id = 429, title = "Wild Hearts", prev = 428, quick = true, dungeonPrep = true },
            { id = 438, title = "The Decrepit Ferry", quick = true, deliver = true, dungeonPrep = true },
            { id = 439, title = "Rot Hide Clues", quick = true, dungeonPrep = true },
        },
    },
    {
        id = "barrens_16_19", level = 16, title = "The Barrens: Crossroads",
        text = "Take the Tirisfal zeppelin back to Durotar. Cross west into the Barrens and stop at the Crossroads. Before forming for Wailing Caverns, work Tonga Runetotem's chain in order: The Forgotten Pools, The Stagnant Oasis, then Altered Beings. Take Hamuul Runetotem to Thunder Bluff and follow Nara Wildmane to unlock Leaders of the Fang. Turn in Rahauro's RFC quests on the same visit. In Ratchet, finish Raptor Horns for Mebok to unlock Smart Drinks.",
        quests = {
            { id = 870, title = "The Forgotten Pools" },
            { id = 877, title = "The Stagnant Oasis" },
            { id = 880, title = "Altered Beings" },
            { id = 1489, title = "Hamuul Runetotem" },
            { id = 1490, title = "Nara Wildmane" },
            { id = 865, title = "Raptor Horns" },
        },
    },
    {
        id = "wc", level = 17, title = "Wailing Caverns (WC)", dungeon = true,
        text = "Get Leaders of the Fang from Nara Wildmane and Serpentbloom from Apothecary Zamah in Thunder Bluff. In Ratchet get Trouble at the Docks and, after Raptor Horns, Smart Drinks. Head to the Lushwater Oasis southwest of the Crossroads; visit Nalpak and Ebru in the cave above the approach before entering. Loot the four Fanglord gems and finish any remaining cave objectives before leaving. Return the cave quests at the entrance. If you get the Glowing Shard, ask in Ratchet and deliver it to Falla Sagewind above the caverns. Turn in Ratchet and Thunder Bluff quests together with other errands.",
        quests = {
            { id = 870, title = "The Forgotten Pools", dungeonPrep = true },
            { id = 877, title = "The Stagnant Oasis", dungeonPrep = true },
            { id = 880, title = "Altered Beings", dungeonPrep = true },
            { id = 1489, title = "Hamuul Runetotem", dungeonPrep = true, deliver = true },
            { id = 1490, title = "Nara Wildmane", dungeonPrep = true, deliver = true },
            { id = 914, title = "Leaders of the Fang" },
            { id = 1486, title = "Deviate Hides", entrancePickup = true },
            { id = 1487, title = "Deviate Eradication", entrancePickup = true },
            { id = 1491, title = "Smart Drinks" },
            { id = 962, title = "Serpentbloom" },
            { id = 959, title = "Trouble at the Docks", skipPrepObjective = true },
            { id = 851, title = "Verog the Dervish", dungeonPrep = true, quick = true, acceptedOnly = true },
            { id = 852, title = "Hezrul Bloodmark", dungeonPrep = true, quick = true, prev = 851,
                skipPrepObjective = true },
            { id = 6981, title = "The Glowing Shard", acceptedOnly = true },
        },
    },
    {
        id = "barrens_19_22", level = 19, title = "Northern Barrens: finish the local circuit",
        text = "Return to Crossroads and finish available quests there; add Ratchet errands and the nearby harpy, quillboar and oasis circuits. Turn in at Crossroads or Ratchet before moving on. If WC was declined, stay until roughly 21–22 and complete ordinary outdoor quests rather than waiting for a group.",
        quests = {
            { id = 881, title = "Echeyakee" },
            { id = 865, title = "Raptor Horns" },
        },
    },
    {
        id = "hillsbrad_22_24", level = 22, title = "Hillsbrad Foothills: Tarren Mill",
        text = "From the Barrens, return to Orgrimmar and take the zeppelin at the tower outside the city to Tirisfal. Travel south through Silverpine into Hillsbrad. Use Tarren Mill as the hub; accept its Forsaken assignments and work the nearby farms and roads in short circuits. Turn in at Tarren Mill. Avoid Alliance settlements when solo; abandon a difficult escort or elite and continue the kill quests.",
        quests = {
            { id = 496, title = "Elixir of Suffering" },
            { id = 527, title = "Battle of Hillsbrad" },
        },
    },
    {
        id = "sfk", level = 22, title = "Shadowfang Keep",
        dungeon = true,
        text = "Pick up Deathstalkers in Shadowfang from High Executor Hadrec at the Sepulcher and Arugal Must Die from Dalar Dawnweaver there; Keeper Bel'dugur in Undercity offers The Book of Ur. Follow the west road from Hillsbrad into southern Silverpine; Shadowfang Keep is at the southern end of the forest. Complete Tarren Mill quests while recruiting. Turn in to the Sepulcher/Undercity givers and return to Hillsbrad. Decline if no group.",
        quests = {
            { id = 1098, title = "Deathstalkers in Shadowfang" },
            { id = 1014, title = "Arugal Must Die" },
            { id = 1013, title = "The Book of Ur" },
        },
    },
    {
        id = "stonetalon_24_26", level = 24, title = "Stonetalon and southern Barrens",
        text = "From the Crossroads, take the west road into Stonetalon and use Sun Rock Retreat as a quest hub. Clear the nearby Venture Co. and wildlife quests, returning to the retreat between circuits; then mop up southern Barrens quests around Camp Taurajo. Turn in in the zone before heading east to Ashenvale.",
        quests = {
            { id = 1062, title = "Goblin Invaders" },
            { id = 1093, title = "Super Reaper 6000" },
        },
    },
    {
        id = "ashenvale_26_28", level = 26, title = "Ashenvale: Splintertree Post",
        text = "Enter Ashenvale from Stonetalon and report to Splintertree Post. Take local Horde quests, clear nearby satyr, furbolg and wildlife objectives in short loops, and return to the post for turn-ins. If enemies are too dense, retreat to the Barrens/Stonetalon outdoor loops until another level.",
        quests = {
            { id = 6441, title = "Satyr Horns" },
            { id = 6503, title = "Ashenvale Outrunners" },
        },
    },
    {
        id = "bfd", level = 26, title = "Blackfathom Deeps",
        dungeon = true,
        text = "At Zoram'gar, take The Essence of Aku'Mai and Amongst the Ruins from Je'neu Sancrea. While grouping, work the beach and cave approach. If you find a Damp Note, bring it to Je'neu to unlock the Lorgus Jett objective. Enter Blackfathom Deeps at the Zoram Strand ruins. Take a Strange Water Globe back to Je'neu if it drops; Blackfathom Villainy turns in to Bashana Runetotem in Thunder Bluff.",
        quests = {
            { id = 6563, title = "The Essence of Aku'Mai" },
            { id = 6565, title = "Allegiance to the Old Gods" },
        },
    },
    {
        id = "thousand_needles_28_31", level = 28, title = "Thousand Needles: Freewind Post",
        text = "Travel south from the Barrens into Thousand Needles and take Freewind Post as your hub. Work the nearby centaur and wildlife quests, returning to the post for turn-ins; use the Shimmering Flats circuit when the post's quests thin out. This is the next outdoor fallback whether or not you ran Blackfathom Deeps.",
        quests = {
            { id = 4821, title = "Alien Egg" },
            { id = 4841, title = "Pacify the Centaur" },
            { id = 1110, title = "Rocket Car Parts" },
        },
    },
    {
        id = "rfk", level = 30, title = "Razorfen Kraul",
        dungeon = true,
        text = "Pick up Blueleaf Tubers from Mebok Mizzyrix in Ratchet, A Vengeful Fate from Auld Stonespire in Thunder Bluff, and any level-appropriate available instance quests. The dungeon entrance is in southern Barrens, south of Camp Taurajo. Continue Freewind/Shimmering Flats quests while recruiting; do not solo the instance. Return to each quest giver in Ratchet or Thunder Bluff, then move to Desolace or Stranglethorn.",
        quests = {
            { id = 1221, title = "Blueleaf Tubers" },
            { id = 1102, title = "A Vengeful Fate" },
        },
    },
    {
        id = "desolace_31_35", level = 31, title = "Desolace: Ghost Walker Post",
        text = "Enter Desolace from Stonetalon and take Ghost Walker Post as the Horde hub. Work the centaur and local wildlife quests in safe loops; turn in to the post between trips. When those quests run dry, choose Stranglethorn Vale or Dustwallow Marsh for the next outdoor band.",
        quests = { { id = 93225, title = "Carved Centaur Totems" } },
    },
    {
        id = "stranglethorn_33_38", level = 33, title = "Stranglethorn Vale: Grom'gol",
        text = "Take the zeppelin to Grom'gol Base Camp and use it as the hub. Pick up the camp's hunting and supply quests, then clear one nearby jungle circuit at a time; return to Grom'gol for turn-ins. If contested or overwhelmed, shift to Dustwallow or the Barrens instead of grinding dangerous camps.",
        quests = {
            { id = 581, title = "Hunt for Yenniku" },
            { id = 185, title = "Tiger Mastery" },
        },
    },
    {
        id = "dustwallow_36_40", level = 36, title = "Dustwallow Marsh: Brackenwall",
        text = "Travel to Brackenwall Village and build a quest loop through the marsh around it. Take quests from the Horde village, complete nearby deliveries and creature objectives, then turn in before traveling farther south. Alternate with Desolace or Stranglethorn to avoid over-leveling a single camp.",
        quests = {
            { id = 1206, title = "Jarl Needs Eyes" },
            { id = 1251, title = "The Black Shield" },
        },
    },
    {
        id = "rfd", level = 38, title = "Razorfen Downs",
        dungeon = true,
        text = "At the southern Barrens entrance to Razorfen Downs, check for A Host of Evil. Check Sutara Plainstalker for The Coldbringer's Eye. If you completed Passing the Blame in Desolace, ask Kog'thug about Agamaggan's Blood before leaving that zone. Collect the blood and the eye objectives on the same run when available. Return each to its giver. Continue Brackenwall quests while arranging the party and move on to Gadgetzan if the group falls through.",
        quests = {
            { id = 6626, title = "A Host of Evil" },
            { id = 93601, title = "Passing the Blame" },
            { id = 93604, title = "Agamaggan's Blood" },
            { id = 97196, title = "The Coldbringer's Eye" },
        },
    },
    {
        id = "tanaris_40_44", level = 40, title = "Tanaris: Gadgetzan",
        text = "Travel from Freewind Post south across the Shimmering Flats to Gadgetzan and take the town's quests. Clear the pirates, wastewanderers and desert wildlife in compact loops, returning to town to turn in. Mix in Feralas or Hinterlands when solo targets become too difficult; this keeps a steady outdoor route without relying on a dungeon party.",
        quests = {
            { id = 1690, title = "Wastewander Justice" },
            { id = 1707, title = "Water Pouch Bounty" },
        },
    },
    {
        id = "zulfarak", level = 44, title = "Zul'Farrak",
        dungeon = true,
        text = "Before traveling to the instance, pick up Scarab Shells and Divino-matic Rod in Gadgetzan, Troll Temper from Trenton Lighthammer there, Tiara of the Deep from Tabetha in Dustwallow, The Spider God from Master Gadrin in Sen'jin, and Gahz'rilla from Wizzle Brassbolts at the Shimmering Flats raceway. Zul'Farrak is northwest of Gadgetzan. Keep Tanaris quests active while recruiting; turn in to the original givers in Gadgetzan, Sen'jin, Tabetha's hut or the raceway after the run. Skip it and continue Tanaris/Un'Goro if no group.",
        quests = {
            { id = 2865, title = "Scarab Shells" },
            { id = 2846, title = "Tiara of the Deep" },
            { id = 2768, title = "Divino-matic Rod" },
            { id = 2936, title = "The Spider God" },
            { id = 3042, title = "Troll Temper" },
            { id = 2770, title = "Gahz'rilla" },
        },
    },
    {
        id = "ungoro_45_49", level = 45, title = "Feralas to Un'Goro Crater",
        text = "At 45, use Camp Mojache in Feralas for The Ogres of Feralas and War on the Woodpaw. Finish Gadgetzan's wastewander loop on the way south. Around 48, enter Un'Goro from Tanaris and visit Torwa Pathfinder near the entrance for The Fare of Lar'korwi. Learn the flight point at Marshal's Refuge and take Crystals of Power from J.D. Collie. Gather crystals as you work the crater rim.",
        quests = {
            { id = 2975, title = "The Ogres of Feralas" },
            { id = 2862, title = "War on the Woodpaw" },
            { id = 4290, title = "The Fare of Lar'korwi" },
            { id = 4284, title = "Crystals of Power" },
        },
    },
    {
        id = "maraudon", level = 48, title = "Maraudon",
        dungeon = true,
        text = "Before heading to Maraudon in Desolace, take The Pariah's Instructions from the Centaur Pariah, Shadowshard Fragments from Uthel'nay in Orgrimmar, and Vyletongue Corruption from Vark Battlescar in Shadowprey Village when available. The entrance lies in the Valley of Spears in western Desolace. Quest at Ghost Walker Post and Bristleback Retreat while seeking a party; turn in to the named givers in Desolace or Orgrimmar. Skip the instance if no group and continue Un'Goro/Feralas.",
        quests = {
            { id = 7029, title = "Vyletongue Corruption" },
            { id = 7067, title = "The Pariah's Instructions" },
            { id = 7068, title = "Shadowshard Fragments" },
        },
    },
    {
        id = "felwood_49_52", level = 49, title = "Felwood: Emerald Sanctuary",
        text = "Travel north from Ashenvale to Felwood and make Emerald Sanctuary the hub. Take the local cleansing, furbolg and satyr quests; clear the safer road-side objectives first and return for turn-ins. Alternate with Azshara or Winterspring if the southern fel camps are too dense.",
        quests = {
            { id = 8460, title = "Timbermaw Ally" },
        },
    },
    {
        id = "western_plaguelands_52_55", level = 52, title = "Western Plaguelands: The Bulwark",
        text = "Travel to the Horde foothold at The Bulwark and take its quests. Work the nearby undead and farm circuits in short pulls, returning to the Bulwark after each. Pick up the Horde cauldron line when it becomes available. Pair with Burning Steppes or Winterspring outdoor quests if the plague camps are unsafe alone.",
        quests = {
            { id = 5096, title = "Scarlet Diversions" },
            { id = 5228, title = "The Scourge Cauldrons" },
        },
    },
    {
        id = "winterspring_55_58", level = 55, title = "Winterspring: Everlook",
        text = "Travel north through Felwood to Everlook. Pick up its local quests, complete the nearby yeti, furbolg and wildlife objectives in loops, and return to town for turn-ins. Keep Azshara or Burning Steppes as a fallback for difficult solo camps.",
        quests = {
            { id = 3783, title = "Are We There, Yeti?" },
            { id = 5082, title = "Threat of the Winterfall" },
        },
    },
    {
        id = "blackmaw_hold", level = 55, title = "Blackmaw Hold",
        dungeon = true,
        text = "In Azshara, check Jediga at Valormok for Beneath Nordrassil. Visit Nara Wildmane on Elder Rise in Thunder Bluff and accept Get to the Roots of It before returning to Azshara. Group for Blackmaw Hold, gather ten Nordrassil Root Caps inside, then turn them in to Nara on your next Thunder Bluff visit. Work outdoor Azshara quests while recruiting. If a party is unavailable, continue the Winterspring loop.",
        quests = {
            { id = 92346, title = "Beneath Nordrassil" },
            { id = 92343, title = "Get to the Roots of It" },
        },
    },
    {
        id = "hyjal_58_60", level = 58, title = "Mount Hyjal: finish to 60",
        text = "Check Greta Mosshoof in Felwood for The Source of the Corruption, which sends you to the hermit Ketharas on Mount Hyjal. At Ketharas, take available local quests such as Seeds for a New Season and Hope for Hatchlings and return to the hermit between loops. If the chain is locked or an objective needs a party, finish your Everlook and Plaguelands quests through 60.",
        quests = {
            { id = 91952, title = "The Source of the Corruption" },
            { id = 95568, title = "Seeds for a New Season" },
            { id = 95569, title = "Hope for Hatchlings" },
        },
    },
}
