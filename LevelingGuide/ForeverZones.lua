-- Factional outdoor routes built from the installed ForeverDB quest records.
-- Quest IDs and giver locations were checked against Quests.lua, QuestForever.lua,
-- QuestGuide.lua, and the zone records for Riverglades (2548) and Mount Hyjal (2482).
-- ForeverDB's QuestGuide objectives explicitly place the branch's quests inside
-- Krol'dok Stronghold. Dungeons.lua has no Krol'dok entry or q list in this build.
local _, ns = ...

ns.foreverZones = {
    Alliance = {
        river = {
            {
                id = "river_alliance_farholde", level = 38,
                title = "Farholde Keep and the southern farms",
                text = "Start at Refuge Pointe in Arathi Highlands. Ask Captain Nials for The Riverglades Report and deliver it to Demar Brant at Farholde Keep on the southeastern coast of Riverglades. Use the keep as your base for the surrounding farms. Follow the keep's western front story as its next quests open.",
                quests = {
                    { id = 95315, title = "The Riverglades Report" },
                    { id = 94886, title = "The Western Front" },
                    { id = 94877, title = "Saving Sunnyglade" },
                    { id = 95329, title = "Out in the Field" },
                },
            },
            {
                id = "river_alliance_sunnyglade", level = 40,
                title = "Sunnyglade and the Twilight foothills",
                text = "Pick up available work from Demar Brant and Ashe Amberhall, then clear the nearby Twilight camps and recover their records. Return to Farholde Keep between the eastern and western loops; continue the chain only when its prerequisites are available.",
                quests = {
                    { id = 94879, title = "Scraps of Knowledge" },
                    { id = 94884, title = "An Unsettling Discovery" },
                    { id = 94894, title = "The Twilight Threat" },
                    { id = 94907, title = "A Small Favor" },
                },
            },
            {
                id = "river_alliance_bolderok", level = 42,
                title = "Twilight's Shroud and Krol'dok approach",
                text = "Work from Sergeant Riftan's camp in Twilight's Shroud, clearing the cultists and rescuing Farholde scouts together. Return to Riftan for turn-ins. Krol'dok is a separate instance branch and can be deferred if you do not have a group.",
                quests = {
                    { id = 94888, title = "No Soldier Left Behind" },
                    { id = 94889, title = "Carving a Path" },
                    { id = 94890, title = "Bring Me His Head" },
                },
            },
            {
                id = "river_alliance_kroldok", level = 42, dungeon = true,
                title = "Krol'dok Stronghold",
                text = "Krol'dok Stronghold is an instanced dungeon. Enter with a group, complete the Twilight Mementos and Tome of Twilight objectives inside, then finish Eye of Mugg for Commander Brant. Once you turn in at Farholde Keep, resume the outdoor Riverglades route.",
                quests = {
                    { id = 94983, title = "Twilight Mementos" },
                    { id = 94984, title = "Tome of Twilight" },
                    { id = 94982, title = "Eye of Mugg" },
                },
            },
            {
                id = "river_alliance_farholde_finish", level = 45,
                title = "Farholde Keep conclusion",
                text = "Return to Farholde Keep to turn in the stronghold and western front work. Pick up the next available follow-up from Demar Brant, and continue nearby Riverglades objectives until you are ready to move on.",
                quests = {
                    { id = 94891, title = "News to Farholde" },
                    { id = 94893, title = "Delivering Closure" },
                    { id = 94887, title = "Saving Marshal Ryan" },
                },
            },
        },
        hyjal = {
            {
                id = "hyjal_alliance_refuge", level = 56,
                title = "Nordrassil foothills",
                text = "Check Greta Mosshoof at Emerald Sanctuary in Felwood for The Source of the Corruption, which leads to Ketharas on Mount Hyjal. Gather the new-season and hatchling tasks from Ketharas, then loop through the lower foothills for kindling and plant samples. Return to the refuge to turn in before pushing farther into the forest.",
                quests = {
                    { id = 91952, title = "The Source of the Corruption" },
                    { id = 95568, title = "Seeds for a New Season" },
                    { id = 95569, title = "Hope for Hatchlings" },
                    { id = 95611, title = "Rites of Respect" },
                    { id = 92594, title = "Kindling, Kinda" },
                    { id = 91755, title = "Leaves to Ligatures" },
                },
            },
            {
                id = "hyjal_alliance_ashwood", level = 57,
                title = "Ashwood Lake and Elderwild",
                text = "Use Ashwood Lake for the local wildlife and research requests, then travel north toward Elderwild for barkskin and feather objectives. These hubs are spread out, so finish each cluster before crossing the zone again.",
                quests = {
                    { id = 95320, title = "A Curious Question" },
                    { id = 95317, title = "Notation, Notation, Notation" },
                    { id = 94504, title = "Barkskin Beginnings" },
                    { id = 91923, title = "Celastrus the Bitter" },
                },
            },
            {
                id = "hyjal_alliance_tainted", level = 58,
                title = "Tainted Foothills",
                text = "Clear the foothills around the western camps, combining the revenge and blight work with the nearby corrupted wildlife. Return to the refuge for turn-ins before heading to the southern ridge.",
                quests = {
                    { id = 96322, title = "A Revenge Now Bitter" },
                    { id = 92317, title = "Stolen Life" },
                    { id = 92011, title = "Rubble Rummage" },
                },
            },
            {
                id = "hyjal_alliance_summit", level = 59,
                title = "Southern ridge and Summit of Eternity",
                text = "Work the southern ridge in one pass, dealing with the demon scouts and collecting your available objectives. Turn in at the relevant camps, then continue toward the Summit when you have the necessary level and follow-up quests.",
                quests = {
                    { id = 92335, title = "Ashes of the Legion Ascent" },
                    { id = 95793, title = "Stemming the Demon Tide" },
                    { id = 92960, title = "Siphoned Ephemeral Essence" },
                },
            },
            {
                id = "hyjal_alliance_final", level = 60,
                title = "Final foothill threats",
                text = "Finish the remaining demon and wildlife objectives from the southern camps. The final quests are level 60 content; group up if the named targets are difficult, and return to the quest givers after each cluster.",
                quests = {
                    { id = 96971, title = "To Outfox a Demon" },
                    { id = 96991, title = "Trail Assist" },
                    { id = 93407, title = "A Thorn in the Paw" },
                    { id = 96003, title = "Drawing Down the Malevolent" },
                },
            },
        },
    },
    Horde = {
        river = {
            {
                id = "river_horde_rogmar", level = 36,
                title = "Rog'mar and Meadowsbrook Farm",
                text = "Pick up Report to Rog'mar from Commander Aggro'gosh at Grom'gol Base Camp in Stranglethorn Vale. Deliver it to Krom'rosh at Rog'mar in Riverglades, then clear the Alliance farm to the west for food and supply objectives. Return to Rog'mar to turn in the farm work and pick up the next local requests.",
                quests = {
                    { id = 95141, title = "Report to Rog'mar" },
                    { id = 93786, title = "A Message in Blood" },
                    { id = 93787, title = "Food for the Taking" },
                    { id = 94480, title = "A Gift From Our Enemies" },
                },
            },
            {
                id = "river_horde_riverbank", level = 38,
                title = "Rog'mar riverside and the plains",
                text = "Pick up Tan'jani's requests at Rog'mar and work the nearby plains and riverside objectives in a single loop. Return to the outpost for turn-ins, then follow Krom'rosh's story as it opens toward the Twilight foothills.",
                quests = {
                    { id = 95143, title = "Finding Tan'jani" },
                    { id = 95951, title = "Fetch 'n' Fletch" },
                    { id = 95955, title = "Stick 'Em" },
                    { id = 94483, title = "Show Them How It's Done" },
                    { id = 94744, title = "The Wayward Warrior" },
                },
            },
            {
                id = "river_horde_twilight", level = 41,
                title = "Twilight foothills and Krol'dok approach",
                text = "From Rog'mar, work the southern foothills and Twilight camps, returning to Tran'gul and Krom'rosh between loops. Krol'dok is a separate instance branch and can be deferred until you have a group.",
                quests = {
                    { id = 94672, title = "Encroaching Twilight" },
                    { id = 94680, title = "Twilight Missives" },
                    { id = 95427, title = "Twilight No More!" },
                    { id = 94974, title = "Key Ingredients" },
                },
            },
            {
                id = "river_horde_kroldok", level = 42, dungeon = true,
                title = "Krol'dok Stronghold",
                text = "Krol'dok Stronghold is an instanced dungeon. Enter with a group, collect the cultist ears and recover the Tome of Twilight inside, then complete Eye of Mugg for Krom'rosh and return to Rog'mar.",
                quests = {
                    { id = 94975, title = "A Token of Vengeance" },
                    { id = 94972, title = "Tome of Twilight" },
                    { id = 94968, title = "Eye of Mugg" },
                },
            },
            {
                id = "river_horde_port", level = 43,
                title = "Powderfuse Port",
                text = "When ready, travel east to Powderfuse Port and use the harbor as a separate quest cluster. Work the smuggler and shoreline objectives together, then return to town for turn-ins before leaving Riverglades.",
                quests = {
                    { id = 95118, title = "Saltwater Savages" },
                    { id = 95119, title = "Unfriendly Competition" },
                    { id = 95122, title = "Unchecked Expansion" },
                    { id = 95123, title = "A Blast Ye Scurvy Dogs!" },
                },
            },
        },
        hyjal = {
            {
                id = "hyjal_horde_refuge", level = 56,
                title = "Nordrassil foothills",
                text = "Check Greta Mosshoof at Emerald Sanctuary in Felwood for The Source of the Corruption, which leads to Ketharas on Mount Hyjal. Gather the new-season and hatchling tasks from Ketharas, then loop through the lower foothills for kindling and plant samples. Return to the refuge to turn in before pushing farther into the forest.",
                quests = {
                    { id = 91952, title = "The Source of the Corruption" },
                    { id = 95568, title = "Seeds for a New Season" },
                    { id = 95569, title = "Hope for Hatchlings" },
                    { id = 95611, title = "Rites of Respect" },
                    { id = 92594, title = "Kindling, Kinda" },
                    { id = 91754, title = "Rub Some Dirt In It" },
                },
            },
            {
                id = "hyjal_horde_ashwood", level = 57,
                title = "Ashwood Lake and Elderwild",
                text = "Use Ashwood Lake for the local wildlife and research requests, then travel north toward Elderwild for herb and feather objectives. These hubs are spread out, so finish each cluster before crossing the zone again.",
                quests = {
                    { id = 95320, title = "A Curious Question" },
                    { id = 95317, title = "Notation, Notation, Notation" },
                    { id = 92609, title = "Feathers in Flight" },
                    { id = 96616, title = "Herbs for the Bruised and Weary" },
                    { id = 90854, title = "Leather for Inclement Weather" },
                },
            },
            {
                id = "hyjal_horde_tainted", level = 58,
                title = "Tainted Foothills",
                text = "Clear the foothills around the western camps, combining the revenge and blight work with the nearby corrupted wildlife. Return to the refuge for turn-ins before heading to the southern ridge.",
                quests = {
                    { id = 96322, title = "A Revenge Now Bitter" },
                    { id = 95026, title = "Blight No More" },
                    { id = 92317, title = "Stolen Life" },
                    { id = 92011, title = "Rubble Rummage" },
                },
            },
            {
                id = "hyjal_horde_summit", level = 59,
                title = "Southern ridge and Summit of Eternity",
                text = "Work the southern ridge in one pass, dealing with the demon scouts and collecting your available objectives. Turn in at the relevant camps, then continue toward the Summit when you have the necessary level and follow-up quests.",
                quests = {
                    { id = 92335, title = "Ashes of the Legion Ascent" },
                    { id = 95793, title = "Stemming the Demon Tide" },
                    { id = 92960, title = "Siphoned Ephemeral Essence" },
                    { id = 91794, title = "Flags of Our Forebears" },
                    { id = 95248, title = "To the Summit of Eternity" },
                },
            },
            {
                id = "hyjal_horde_final", level = 60,
                title = "Final foothill threats",
                text = "Finish the remaining demon and wildlife objectives from the southern camps. The final quests are level 60 content; group up if the named targets are difficult, and return to the quest givers after each cluster.",
                quests = {
                    { id = 96971, title = "To Outfox a Demon" },
                    { id = 96991, title = "Trail Assist" },
                    { id = 93407, title = "A Thorn in the Paw" },
                    { id = 96003, title = "Drawing Down the Malevolent" },
                },
            },
        },
    },
}
