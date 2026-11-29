local _, SWC = ...

-- Which profession makes a writ's requested item.
--  1. If the writ's tooltip names a profession, that wins.
--  2. Otherwise guess from the item's class and subclass (potion -> Alchemy,
--     plate -> Blacksmithing, ...). Guesses are marked so the UI can show them.
local Professions = {}
SWC.Professions = Professions

Professions.LIST = {
    "Alchemy", "Blacksmithing", "Cooking", "Enchanting", "Engineering",
    "First Aid", "Leatherworking", "Tailoring",
}

-- Classic item class IDs.
local CONSUMABLE, CONTAINER, WEAPON, ARMOR, PROJECTILE, TRADEGOODS, QUIVER = 0, 1, 2, 4, 6, 7, 11

local function GuessFromName(name)
    if not name then return nil end
    if name:find("Sharpening Stone") or name:find("Weightstone") then return "Blacksmithing" end
    if name:find("Armor Kit") then return "Leatherworking" end
    if name:find("Bandage") then return "First Aid" end
    if name:find("Wand") or name:find("Wizard Oil") or name:find("Mana Oil") then return "Enchanting" end
    if name:find("Goggles") and not name:find("Shadow Goggles") then return "Engineering" end
    return nil
end

local function GuessFromClass(classID, subclassID)
    if classID == CONSUMABLE then
        if subclassID == 1 or subclassID == 2 or subclassID == 3 then return "Alchemy" end
        if subclassID == 5 then return "Cooking" end
        if subclassID == 7 then return "First Aid" end
    elseif classID == CONTAINER then
        return "Tailoring"
    elseif classID == WEAPON then
        if subclassID == 3 then return "Engineering" end -- guns
        return "Blacksmithing"
    elseif classID == ARMOR then
        if subclassID == 1 then return "Tailoring" end
        if subclassID == 2 then return "Leatherworking" end
        if subclassID == 3 or subclassID == 4 or subclassID == 6 then return "Blacksmithing" end
    elseif classID == PROJECTILE then
        return "Engineering"
    elseif classID == TRADEGOODS then
        if subclassID == 1 or subclassID == 2 or subclassID == 3 then return "Engineering" end
    elseif classID == QUIVER then
        return "Leatherworking"
    end
    return nil
end

local GetItemInfoInstant = GetItemInfoInstant or (C_Item and C_Item.GetItemInfoInstant)

-- Returns profession, isGuess. tooltipLines are the writ's own tooltip lines.
function Professions.ForWrit(tooltipLines, itemID, itemName)
    for _, line in ipairs(tooltipLines or {}) do
        for _, profession in ipairs(Professions.LIST) do
            if line:find(profession, 1, true) then
                return profession, false
            end
        end
    end
    local byName = GuessFromName(itemName)
    if byName then return byName, true end
    if itemID and GetItemInfoInstant then
        local _, _, _, _, _, classID, subclassID = GetItemInfoInstant(itemID)
        local byClass = GuessFromClass(classID, subclassID)
        if byClass then return byClass, true end
    end
    return nil, true
end
