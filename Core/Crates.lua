local _, SWC = ...

-- Crates are read from their tooltip: every line that names an item and an
-- amount ("20 x Copper Bar", "Copper Bar x20", "Copper Bar (20)", "20 Copper Bar")
-- is one way to fill it. Each option is priced from the scan and the cheapest
-- one is the crate's fill cost.
local Crates = {}
SWC.Crates = Crates

local GetItemInfo = GetItemInfo or (C_Item and C_Item.GetItemInfo)

-- "Waylaid Crate: Journeyman Ingots" and so on; not pet carriers like
-- "Rabbit Crate (Snowshoe)".
local function IsCrate(name)
    return name and name:find("^Waylaid Crate") ~= nil
end

-- Crate tooltips put the whole option list in one line:
--   "Use: Fill the crate with any bundle from the following list:|cnIQ1:\r\n- 10 Silver Bar\r\n- 20 Iron Bar"
-- Split those into separate lines and drop the color codes.
local function SplitLines(lines)
    local out = {}
    for i, line in ipairs(lines) do
        line = line:gsub("|c[nN][^:]*:", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        for part in (line .. "\n"):gmatch("(.-)\r?\n") do
            if i == 1 or part ~= "" then
                table.insert(out, part)
            end
        end
    end
    return out
end

local OPTION_PATTERNS = {
    { "^[%s%-%*•]*(%d+)%s*[xX]%s*(.-)%s*$", "count", "name" },
    { "^[%s%-%*•]*(.-)%s*[xX]%s*(%d+)%s*$", "name", "count" },
    { "^[%s%-%*•]*(.-)%s*%((%d+)%)%s*$", "name", "count" },
    { "^[%s%-%*•]*(%d+)%s+(.-)%s*$", "count", "name" },
}

-- The scan entry for an item name; tries the singular of a plural too.
local function Lookup(prices, name)
    return prices.byName[name]
        or prices.byName[(name:gsub("es$", ""))]
        or prices.byName[(name:gsub("s$", ""))]
end

local function ReadOptions(lines, prices)
    local options, seen = {}, {}
    lines = SplitLines(lines)
    for i = 2, #lines do
        local line = lines[i]
        for _, spec in ipairs(OPTION_PATTERNS) do
            local a, b = line:match(spec[1])
            if a and b then
                local count = tonumber(spec[2] == "count" and a or b)
                local name = spec[2] == "name" and a or b
                local entry = Lookup(prices, name)
                -- Trust "- 20 Iron Bar" list lines; anything else only if it
                -- names a real item, so "Unique (1)" isn't read as an option.
                local listLine = lines[i]:find("^%s*%-") ~= nil
                if count and count > 0 and name ~= "" and (listLine or entry or GetItemInfo(name)) then
                    local key = name .. "#" .. count
                    if not seen[key] then
                        seen[key] = true
                        table.insert(options, {
                            itemName = entry and entry.name or name,
                            itemID = entry and entry.id,
                            count = count,
                            unitPrice = entry and entry.price,
                            available = entry and entry.quantity or 0,
                            price = entry and entry.price * count or nil,
                        })
                    end
                    break
                end
            end
        end
    end
    return options
end

-- Merchant's Favor for turning in a filled crate, by tier and kind. Gathered
-- goods: Herbs, Ore, Textiles, Curiosities. Crafted goods: Fabrics, Ingots,
-- Parts. Player-reported (outof.games/realms/forever/auctions/waylaid-crates);
-- the Artisan amounts are expected but not yet confirmed.
local FAVOR = {
    Apprentice = { gathered = 5, crafted = 10 },
    Journeyman = { gathered = 10, crafted = 20 },
    Expert = { gathered = 15, crafted = 30 },
    Artisan = { gathered = 20, crafted = 40, expected = true },
}
local CRAFTED = { Fabrics = true, Ingots = true, Parts = true }

-- "Waylaid Crate: Flowering Expert Herbs" -> 15, false
local function Favor(crateName)
    local label = crateName:match("^Waylaid Crate: (.+)$")
    if not label then return nil end
    local tier = label:match("(%a+) %a+$")
    local kind = label:match("(%a+)$")
    local amounts = tier and FAVOR[tier]
    if not amounts or not kind then return nil end
    return amounts[CRAFTED[kind] and "crafted" or "gathered"], amounts.expected == true
end

function Crates.Build(prices)
    local rows = {}
    for itemID, entry in pairs(prices.byID) do
        if IsCrate(entry.name) then
            local lines = SWC.GetTooltip(itemID, entry.name, "crate")

            local options = ReadOptions(lines, prices)
            local cheapest
            for _, option in ipairs(options) do
                if option.price and (not cheapest or option.price < cheapest.price) then
                    cheapest = option
                end
            end
            table.sort(options, function(a, b)
                return (a.price or math.huge) < (b.price or math.huge)
            end)

            local favor, favorExpected = Favor(entry.name)
            table.insert(rows, {
                favor = favor,
                favorExpected = favorExpected,
                crateID = itemID,
                crateName = entry.name,
                cratePrice = entry.price,
                crateCount = entry.quantity,
                options = options,
                cheapest = cheapest,
                fill = cheapest and cheapest.price or nil,
                total = cheapest and (entry.price + cheapest.price) or nil,
            })
        end
    end
    return rows
end
