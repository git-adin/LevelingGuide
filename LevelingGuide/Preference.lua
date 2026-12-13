local _, ns = ...

-- Match authored route IDs to the zone names used by the quest database.
local zones = {
    northshire = "Elwynn Forest", goldshire = "Elwynn Forest", coldridge = "Dun Morogh",
    kharanos = "Dun Morogh", shadowglen = "Teldrassil", dolanaar = "Teldrassil",
    valley = "Durotar", durotar = "Durotar", deathknell = "Tirisfal Glades",
    brill = "Tirisfal Glades", camp = "Mulgore", bloodhoof = "Mulgore",
    zephras = "Zephras Isle", high = "Zephras Isle", skyborne_alliance_departure = "Zephras Isle",
    skyborne_alliance_westfall = "Westfall", human = "Westfall", redridge = "Redridge Mountains",
    dwarf = "Loch Modan", gnome = "Loch Modan", darkshore = "Darkshore", wetlands = "Wetlands",
    duskwood = "Duskwood", silverpine = "Silverpine Forest", barrens = "The Barrens",
    hillsbrad = "Hillsbrad Foothills", stonetalon = "Stonetalon Mountains", ashenvale = "Ashenvale",
    thousand = "Thousand Needles", desolace = "Desolace", arathi = "Arathi Highlands",
    stranglethorn = "Stranglethorn Vale", dustwallow = "Dustwallow Marsh", river = "Riverglades",
    tanaris = "Tanaris", feralas = "Feralas", ungoro = "Un'Goro Crater", felwood = "Felwood",
    western = "Western Plaguelands", winterspring = "Winterspring", hyjal = "Mount Hyjal",
}

local function allowed(mask, bit)
    return not mask or mask == 0 or (bit and math.floor(mask / bit) % 2 == 1)
end

function ns.zoneExtras(step, race, faction, classID, level, isTurnedIn)
    local result = {}
    if step.dungeon then return result end
    local zone = step.zone or zones[step.id] or zones[step.id:match("^[^_]+")]
    if step.id == "ungoro_45_49" and level < 48 then zone = "Feralas" end
    local candidates = ns.foreverQuests[zone]
    if not candidates then return result end

    local seen = {}
    for _, quest in ipairs(step.quests or {}) do seen[quest.id] = true end
    local raceBit = race == 95 and 256 or race == 96 and 512 or race and 2 ^ (race - 1)
    local classBit = classID and 2 ^ (classID - 1)
    local side = faction == "Alliance" and "a" or "h"
    for _, quest in ipairs(candidates) do
        if not seen[quest.id] and (quest.side == "" or quest.side == side)
            and allowed(quest.races, raceBit) and allowed(quest.classes, classBit)
            and quest.level >= level - 5 and quest.level <= level + 2
            and level >= (quest.minLevel or 1)
            and (not quest.prev or isTurnedIn(quest.prev)) and not isTurnedIn(quest.id) then
            result[#result + 1] = quest
        end
    end
    return result
end
