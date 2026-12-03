-- Alliance leveling route for WoW Forever. Dungeon rows are optional; outdoor
-- zones remain the backbone of the route.
local _, ns = ...

-- Race specific routes carry each character to the shared Wetlands circuit at
-- level 18. The starter module supplies ordinary racial starting zones.
ns.allianceJoins = {
    [1] = {
        { id = "human_westfall_10_15", level = 10, title = "Westfall: Sentinel Hill",
          text = "From Goldshire, follow the west road to Sentinel Hill and learn the flight point. Take the People's Militia and Westfall Stew chains, then clear the nearby harvest-watchers, bandits and gnolls in short loops. Return to town for turn-ins.",
          quests = { { id = 12, title = "The People's Militia" }, { id = 36, title = "Westfall Stew" }, { id = 102, title = "Patrolling Westfall" } } },
        { id = "deadmines", level = 16, title = "The Deadmines", dungeon = true,
          text = "Take the Defias Brotherhood follow-up from Gryan Stoutmantle in Sentinel Hill. Enter the mine in Moonbrook and complete the chain objectives with a group. Turn in to Gryan afterward; if no party forms, continue outdoor quests in Redridge.",
          quests = { { id = 166, title = "The Defias Brotherhood" } } },
        { id = "redridge_15_18", level = 15, title = "Redridge Mountains: Lakeshire",
          text = "Travel east from Elwynn to Lakeshire and learn the flight point. Work the town's nearby gnoll and murloc objectives in short loops, turn in between circuits, then return to Stormwind, ride the Deeprun Tram to Ironforge, and cross Loch Modan through Dun Algaz toward Menethil Harbor when you reach 18.",
          quests = { { id = 128, title = "Blackrock Bounty" }, { id = 150, title = "Murloc Poachers" } } },
    },
    [3] = {
        { id = "dwarf_loch_10_16", level = 10, title = "Loch Modan: Thelsamar",
          text = "Take the eastern pass from Dun Morogh into Loch Modan. Learn Thelsamar's flight point, complete the King's Lands and local wildlife quests around the loch, and return to town for turn-ins.",
          quests = { { id = 224, title = "In Defense of the King's Lands" }, { id = 257, title = "A Hunter's Boast" }, { id = 271, title = "Vyrin's Revenge" } } },
        { id = "hall_of_thanes", level = 15, title = "The Hall of Thanes", dungeon = true,
          text = "In Ironforge, enter the Hall of Thanes beneath Old Ironforge and complete its available quests as a group. Return An Ancient Grudge to the Ghostly Attendant and take Durgen's head to Magni, then return to Loch Modan or take the road north to Menethil Harbor when you reach 18.",
          quests = { { id = 96393, title = "Old Ironforge Incursion" }, { id = 96395, title = "An Ancient Grudge" }, { id = 96403, title = "Important Heirlooms" } } },
    },
    [7] = {
        { id = "gnome_loch_10_16", level = 10, title = "Loch Modan: Thelsamar",
          text = "From Kharanos, take the eastern pass into Loch Modan. Learn Thelsamar's flight point, complete the King's Lands and local wildlife quests around the loch, and return to town for turn-ins.",
          quests = { { id = 224, title = "In Defense of the King's Lands" }, { id = 257, title = "A Hunter's Boast" }, { id = 271, title = "Vyrin's Revenge" } } },
        { id = "hall_of_thanes_gnome", level = 15, title = "The Hall of Thanes", dungeon = true,
          text = "In Ironforge, enter the Hall of Thanes beneath Old Ironforge and complete its available quests as a group. Return An Ancient Grudge to the Ghostly Attendant and take Durgen's head to Magni, then return to Loch Modan or take the road north to Menethil Harbor when you reach 18.",
          quests = { { id = 96393, title = "Old Ironforge Incursion" }, { id = 96395, title = "An Ancient Grudge" }, { id = 96403, title = "Important Heirlooms" } } },
    },
    [4] = {
        { id = "darkshore_10_18", level = 10, title = "Darkshore: Auberdine",
          text = "Take the boat from Rut'theran Village to Auberdine and learn the flight point. Work the coast and forest quests in short loops, returning to Auberdine for turn-ins. At 18, take the boat from Auberdine to Menethil Harbor for the shared route.",
          quests = { { id = 729, title = "The Absent Minded Prospector" }, { id = 984, title = "How Big a Threat?" }, { id = 947, title = "Cave Mushrooms" }, { id = 954, title = "Bashal'Aran" } } },
    },
    [95] = {
        { id = "skyborne_alliance_westfall", level = 12, title = "Alliance departure: Westfall",
          text = "After the Alliance island handoff to Dalaran, continue to Stormwind and travel west to Sentinel Hill. Take the People's Militia and Westfall Stew chains, then clear nearby harvest-watchers, bandits and gnolls in short loops. At 18, travel north to Menethil Harbor for the shared route.",
          quests = { { id = 12, title = "The People's Militia" }, { id = 36, title = "Westfall Stew" }, { id = 102, title = "Patrolling Westfall" } } },
        { id = "skyborne_deadmines", level = 16, title = "The Deadmines", dungeon = true,
          text = "If you are in Westfall and a group is available, pick up Gryan Stoutmantle's Defias Brotherhood follow-up and enter the mine at Moonbrook. Otherwise continue Westfall outdoor quests toward 18." ,
          quests = { { id = 166, title = "The Defias Brotherhood" } } },
    },
}

ns.allianceSteps = {
    {
        id = "wetlands_18_22", level = 18, title = "Wetlands: Menethil Harbor",
        text = "From any Alliance starting circuit, reach Menethil Harbor at 18 and learn the flight point. Work harbor errands and nearby raptors, murlocs and crocolisks in short loops, returning to turn in before continuing south to Duskwood.",
        quests = { { id = 464, title = "War Banners" }, { id = 469, title = "Daily Delivery" }, { id = 484, title = "Young Crocolisk Skins" } },
    },
    {
        id = "duskwood_20_26", level = 20, title = "Duskwood: Darkshire",
        text = "Use Darkshire as the hub and learn its flight point. Follow the town's investigation chains in sequence, then clear nearby undead, spiders and wolves. Return to town after each loop. Skip elite or escort steps that need a party and mix in Redridge or Wetlands outdoor quests until about 26.",
        quests = { { id = 70, title = "The Legend of Stalvan" } },
    },
    {
        id = "stockades", level = 22, title = "The Stockade", dungeon = true,
        text = "In Stormwind, collect available Stockade quests before forming a party. Pick up Crime and Punishment in Darkshire. Enter the Stockade by the canals in Stormwind and finish prisoner objectives together. Turn in while still in the city, then continue outdoor work in Duskwood if the group is unavailable.",
        quests = { { id = 377, title = "Crime and Punishment" }, { id = 387, title = "Quell the Uprising" }, { id = 388, title = "The Color of Blood" } },
    },
    {
        id = "ashenvale_26_30", level = 26, title = "Ashenvale: Astranaar",
        text = "From Menethil Harbor, sail to Auberdine in Darkshore, then follow the road south into Ashenvale and make Astranaar your hub. Learn the flight point, take local Alliance quests and clear road-side furbolg, satyr and wildlife objectives. Return for turn-ins and avoid deep hostile camps when solo.",
        quests = { { id = 1021, title = "Vile Satyr! Dryads in Danger!" }, { id = 1010, title = "Bathran's Hair" } },
    },
    {
        id = "gnomeregan", level = 28, title = "Gnomeregan", dungeon = true,
        text = "Pick up Gnomeregan quests in Ironforge and Tinker Town before forming a group. The entrance is in the contaminated, trogg-filled Gnomeregan complex in Dun Morogh. Complete available collection and boss objectives in one run, then return to the original givers. Continue Ashenvale or Hillsbrad outdoors if no group is ready.",
        quests = { { id = 2928, title = "Gyrodrillmatic Excavationators" }, { id = 2929, title = "The Grand Betrayal" } },
    },
    {
        id = "hillsbrad_30_34", level = 30, title = "Hillsbrad Foothills: Southshore",
        text = "Use Southshore as your Alliance hub. Take the town's errands and work the nearby murloc, naga, farm and wildlife quests in short circuits. Return to turn in and avoid Tarren Mill and other Horde areas when solo. Alternate with Arathi Highlands if local quests run out.",
        quests = { { id = 538, title = "Southshore" }, { id = 536, title = "Down the Coast" }, { id = 559, title = "Farren's Proof" } },
    },
    {
        id = "arathi_32_36", level = 32, title = "Arathi Highlands: Refuge Pointe",
        text = "Travel east from Hillsbrad to Refuge Pointe and learn its flight point. Work the Alliance foothold's errands and nearby raptor, elemental and ogre objectives. Stay near roads and the hub when solo, then return for turn-ins. Mix in Stranglethorn Vale or Desolace as the quests become available.",
        quests = { { id = 634, title = "Plea to the Alliance" }, { id = 631, title = "The Thandol Span" }, { id = 647, title = "MacKreel's Moonshine" } },
    },
    {
        id = "scarlet_monastery", level = 35, title = "Scarlet Monastery", dungeon = true,
        text = "Before traveling to Tirisfal for a group, collect the Alliance monastery quests in Ironforge and the appropriate city hubs. Scarlet Monastery is in northern Tirisfal; its wings can be run separately. Complete the named objectives you have, then return to the original givers. If unavailable, continue outdoor quests in Stranglethorn or Dustwallow.",
        quests = { { id = 1050, title = "Mythology of the Titans" }, { id = 1052, title = "Down the Scarlet Path" }, { id = 1053, title = "In the Name of the Light" } },
    },
    {
        id = "stranglethorn_35_40", level = 35, title = "Stranglethorn Vale: Rebel Camp and Booty Bay",
        text = "Begin at Rebel Camp in northern Stranglethorn and learn the flight point, then use Booty Bay for southern quests and turn-ins. Work the tiger, panther, raptor and troll chains in manageable loops. Keep the Nesingwary hunt progression in order. Pair the two hubs to reach 40 without relying on a dungeon.",
        quests = { { id = 185, title = "Tiger Mastery" }, { id = 190, title = "Panther Mastery" }, { id = 194, title = "Raptor Mastery" }, { id = 578, title = "The Stone of the Tides" } },
    },
    {
        id = "dustwallow_40_44", level = 40, title = "Dustwallow Marsh: Theramore",
        text = "Travel to Theramore and learn the flight point. Take the town's courier and investigation quests, then clear nearby wildlife, pirates and marsh creatures in compact loops. Turn in at Theramore and alternate with Feralas or Tanaris when camps become difficult.",
        quests = { { id = 1258, title = "... and Bugs" }, { id = 1252, title = "Lieutenant Paval Reethe" }, { id = 1253, title = "The Black Shield" } },
    },
    {
        id = "zulfarak", level = 44, title = "Zul'Farrak", dungeon = true,
        text = "Collect the Zul'Farrak quests in Gadgetzan and from the appropriate Alliance hubs before forming a group. The instance is northwest of Gadgetzan. Complete the troll, pyramid and named enemy objectives that are available, then return to their givers. If no party is available, keep leveling through Tanaris and Feralas.",
        quests = { { id = 2865, title = "Scarab Shells" }, { id = 2768, title = "Divino-matic Rod" }, { id = 2770, title = "Gahz'rilla" } },
    },
    {
        id = "feralas_44_48", level = 44, title = "Feralas: Feathermoon Stronghold",
        text = "Use Feathermoon Stronghold as your Alliance base and learn the flight point. Work local ogre, wildlife and delivery quests in loops and return for turn-ins. Take the boat to the mainland as needed. Continue Tanaris outdoor quests alongside Feralas before moving to Un'Goro.",
        quests = { { id = 2866, title = "The Ruins of Solarsal" }, { id = 2867, title = "Return to Feathermoon Stronghold" } },
    },
    {
        id = "ungoro_48_51", level = 48, title = "Un'Goro Crater: Marshal's Refuge",
        text = "Enter from Tanaris and use Marshal's Refuge as your hub. Take the local research and crystal quests, gather while circling the crater rim, and return between circuits. Start Torwa Pathfinder's Lar'korwi chain when offered. Pair with Feralas or Tanaris if a named creature is too difficult alone.",
        quests = { { id = 4284, title = "Crystals of Power" }, { id = 4290, title = "The Fare of Lar'korwi" }, { id = 4501, title = "Beware of Pterrordax" } },
    },
    {
        id = "felwood_51_54", level = 51, title = "Felwood: Emerald Sanctuary",
        text = "Travel north through Ashenvale to Emerald Sanctuary and learn the flight point. Take the Alliance cleansing and furbolg quests and clear the safer road-side objectives first. Return to the sanctuary for turn-ins; use Winterspring or Un'Goro as a fallback for dense camps.",
        quests = { { id = 5155, title = "Forces of Jaedenar" }, { id = 5202, title = "A Strange Red Key" } },
    },
    {
        id = "blackrock_depths", level = 52, title = "Blackrock Depths", dungeon = true,
        text = "Collect Alliance BRD quests from Ironforge, Morgan's Vigil and other city givers before traveling to Blackrock Mountain. Coordinate a group for the long instance and complete the objectives you accepted. Turn in at each original hub afterward. If no group forms, continue outdoor quests in Felwood and Western Plaguelands.",
        quests = { { id = 4322, title = "Jail Break!" }, { id = 4286, title = "The Good Stuff" }, { id = 4241, title = "Marshal Windsor" } },
    },
    {
        id = "western_plaguelands_54_57", level = 54, title = "Western Plaguelands: Chillwind Camp",
        text = "Travel east to Chillwind Camp and learn the flight point. Work the Alliance cauldron and farm quests in short loops, returning to camp between objectives. Add quests at Andorhal only if you can handle the area safely. Alternate with Felwood or Winterspring to avoid grinding elite camps.",
        quests = { { id = 5401, title = "Argent Dawn Commission" }, { id = 5215, title = "The Scourge Cauldrons" }, { id = 5222, title = "Target: Writhing Haunt" } },
    },
    {
        id = "winterspring_57_60", level = 57, title = "Winterspring: Everlook",
        text = "Travel north through Felwood to Everlook and learn the flight point. Take the local yeti, furbolg and wildlife quests and complete safe loops around town. Turn in between circuits. Finish with remaining quests in Felwood and Western Plaguelands until 60; skip a difficult elite rather than waiting on a group.",
        quests = { { id = 3783, title = "Are We There, Yeti?" }, { id = 5082, title = "Threat of the Winterfall" }, { id = 5245, title = "Troubled Spirits of Kel'Theril" } },
    },
}
