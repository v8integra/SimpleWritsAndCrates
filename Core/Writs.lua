local _, SWC = ...

-- A writ is named "Craftsman's Writ: <requested item>". Its price comes from
-- the scan; the requested item's price is looked up by that name. The zone
-- (and customer, when it can be read) comes from the writ's tooltip.
local Writs = {}
SWC.Writs = Writs

local WRIT_PATTERN = "^Craftsman's Writ: (.+)$"

local GetItemInfoInstant = GetItemInfoInstant or (C_Item and C_Item.GetItemInfoInstant)

local function Escape(text)
    return (text:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
end

-- How many of the item the writ wants: "5 x Item", "Item x5", "Item (5)",
-- "5 Item". Defaults to 1.
local function ReadQuantity(lines, itemName)
    local name = Escape(itemName)
    local patterns = {
        "(%d+)%s*[xX]%s*" .. name,
        name .. "%s*[xX]%s*(%d+)",
        name .. "%s*%((%d+)%)",
        "(%d+)%s+" .. name,
    }
    for i = 2, #lines do
        for _, pattern in ipairs(patterns) do
            local count = tonumber(lines[i]:match(pattern))
            if count and count > 0 then
                return count
            end
        end
    end
    return 1
end

-- Zone and, if the text has it, the customer and coordinates.
local function ReadDestination(lines)
    for i = 2, #lines do
        local line = lines[i]
        local zone = SWC.Zones.Find(line)
        if zone then
            local customer = line:match("[Tt]o%s+(.-)%s+in%s+" .. Escape(zone))
                or line:match("^(.-)%s*[,%-]%s*" .. Escape(zone))
            local x, y = line:match("(%d+%.?%d*)%s*,%s*(%d+%.?%d*)")
            return zone, customer, x and tonumber(x), y and tonumber(y)
        end
    end
    return nil
end

-- Reputation with your side's supply faction for turning a writ in, by tier.
-- Raised in the December 8, 2026 hotfixes (were 75 / 125 / 200).
local REPUTATION = { Journeyman = 175, Expert = 225, Artisan = 300 }

function Writs.Build(prices)
    local rows = {}
    for itemID, entry in pairs(prices.byID) do
        local requested = entry.name and entry.name:match(WRIT_PATTERN)
        if requested then
            local lines = SWC.GetTooltip(itemID, entry.name, "writ")

            -- Learned from your own turn-ins first, then the built-in table,
            -- then whatever the tooltip says.
            local data = SWC.WritData[requested] or {}
            local learned = SWC.Learn.Get(requested) or {}

            local quantity = data.quantity or ReadQuantity(lines, requested)
            local item = prices.byName[requested]
            local requestedID = item and item.id
            if not requestedID and GetItemInfoInstant then
                requestedID = GetItemInfoInstant(requested)
            end

            local zone, customer, x, y
            if learned.zone then
                zone, customer, x, y = learned.zone, learned.customer, learned.x, learned.y
            elseif data.zone then
                zone, customer, x, y = data.zone, data.customer, data.x, data.y
            else
                zone, customer, x, y = ReadDestination(lines)
            end

            local profession, guessed = data.profession, false
            if not profession then
                profession, guessed = SWC.Professions.ForWrit(
                    { select(2, unpack(lines)) }, requestedID, requested)
            end

            -- Second tooltip line is the tier, e.g. "|cFFF5EB2EExpert|r".
            local tier = data.tier
            if not tier and lines[2] then
                tier = lines[2]:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            end

            local itemPrice = item and item.price * quantity
            table.insert(rows, {
                writID = itemID,
                writName = entry.name,
                writPrice = entry.price,
                writCount = entry.quantity,
                itemID = requestedID,
                itemName = requested,
                quantity = quantity,
                itemPrice = itemPrice,
                itemCount = item and item.quantity or 0,
                total = itemPrice and (entry.price + itemPrice) or nil,
                zone = zone,
                customer = customer,
                x = x,
                y = y,
                learnedZone = learned.zone ~= nil,
                profession = profession,
                professionGuessed = guessed,
                skill = data.skill,
                tier = tier,
                reputation = tier and REPUTATION[tier],
            })
        end
    end
    return rows
end
