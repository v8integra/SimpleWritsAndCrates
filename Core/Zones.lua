local _, SWC = ...

-- Zone names, used to spot which zone a writ's tooltip mentions.
-- Read from the game's own map data when possible (so they match the client's
-- language); the English list is the fallback.
local Zones = {}
SWC.Zones = Zones

local FALLBACK = {
    -- Eastern Kingdoms
    "Alterac Mountains", "Arathi Highlands", "Badlands", "Blasted Lands", "Burning Steppes",
    "Deadwind Pass", "Dun Morogh", "Duskwood", "Eastern Plaguelands", "Elwynn Forest",
    "Hillsbrad Foothills", "Ironforge", "Loch Modan", "Redridge Mountains", "Searing Gorge",
    "Silverpine Forest", "Stormwind City", "Stranglethorn Vale", "Swamp of Sorrows",
    "The Hinterlands", "Tirisfal Glades", "Undercity", "Western Plaguelands", "Westfall",
    "Wetlands",
    -- Kalimdor
    "Ashenvale", "Azshara", "Darkshore", "Darnassus", "Desolace", "Durotar", "Dustwallow Marsh",
    "Felwood", "Feralas", "Moonglade", "Mulgore", "Orgrimmar", "Silithus", "Stonetalon Mountains",
    "Tanaris", "Teldrassil", "The Barrens", "Thousand Needles", "Thunder Bluff", "Un'Goro Crater",
    "Winterspring",
}

local names

local function Collect()
    names = {}
    local seen = {}
    local function Add(name)
        if name and name ~= "" and not seen[name] then
            seen[name] = true
            table.insert(names, name)
        end
    end

    -- 1414 Kalimdor, 1415 Eastern Kingdoms on classic-era clients.
    if C_Map and C_Map.GetMapChildrenInfo and Enum and Enum.UIMapType then
        for _, continent in ipairs({ 1414, 1415 }) do
            local ok, children = pcall(C_Map.GetMapChildrenInfo, continent, Enum.UIMapType.Zone, false)
            if ok and children then
                for _, info in ipairs(children) do
                    Add(info.name)
                end
            end
        end
    end
    for _, name in ipairs(FALLBACK) do
        Add(name)
    end

    -- Longest first, so "Western Plaguelands" wins over a shorter name inside it.
    table.sort(names, function(a, b) return #a > #b end)
end

-- The zone named in a piece of text, or nil.
function Zones.Find(text)
    if not text then return nil end
    if not names then Collect() end
    for _, name in ipairs(names) do
        if text:find(name, 1, true) then
            return name
        end
    end
    return nil
end

function Zones.All()
    if not names then Collect() end
    local sorted = {}
    for i, name in ipairs(names) do sorted[i] = name end
    table.sort(sorted)
    return sorted
end
