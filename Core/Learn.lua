local _, SWC = ...

-- Learns where writs really go from playing them:
--  * QUEST_DETAIL (you open a writ's quest): keeps the quest text, and takes
--    the zone from it if the text names one.
--  * QUEST_COMPLETE (the turn-in window with the customer): the customer's
--    name, your zone and your map position. This is the most reliable source,
--    so it replaces anything else known about that writ.
-- Learned entries live in SimpleWritsAndCratesDB.learned, keyed by the
-- requested item's name, and win over Data/WritData.lua.
local Learn = {}
SWC.Learn = Learn

-- Every requested-item name the addon knows, longest first, so
-- "Lesser Mana Potion" is matched before "Mana Potion".
local function KnownWritItems()
    local seen, names = {}, {}
    local function Add(name)
        if name and not seen[name] then
            seen[name] = true
            table.insert(names, name)
        end
    end
    for name in pairs(SWC.WritData) do Add(name) end
    for _, saved in pairs(SWC.db.tooltips) do
        if saved.kind == "writ" and saved.name then
            Add(saved.name:match("^Craftsman's Writ: (.+)$"))
        end
    end
    table.sort(names, function(a, b) return #a > #b end)
    return names
end

-- The writ a quest belongs to, from its title (and text, as a fallback).
local function MatchWrit(title, text)
    for _, field in ipairs({ title, text }) do
        if field and field ~= "" then
            for _, name in ipairs(KnownWritItems()) do
                if field:find(name, 1, true) then
                    return name
                end
            end
        end
    end
    return nil
end

local function PlayerPosition()
    if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
    local mapID = C_Map.GetBestMapForUnit("player")
    if not mapID then return nil end
    local info = C_Map.GetMapInfo(mapID)
    local position = C_Map.GetPlayerMapPosition(mapID, "player")
    local x, y
    if position then
        x, y = position:GetXY()
        x, y = x and math.floor(x * 1000 + 0.5) / 10, y and math.floor(y * 1000 + 0.5) / 10
    end
    return info and info.name, x, y
end

function Learn.Get(itemName)
    return SWC.db.learned[itemName]
end

local function OnQuestDetail()
    local title = GetTitleText and GetTitleText() or ""
    local text = (GetQuestText and GetQuestText() or "") .. "\n" .. (GetObjectiveText and GetObjectiveText() or "")
    -- Keep the last few offered quests as they appeared, so the writ quest
    -- format can be checked in SavedVariables.
    local recent = SWC.db.recentQuests
    table.insert(recent, 1, { title = title, text = text, seen = time() })
    while #recent > 10 do table.remove(recent) end

    local item = MatchWrit(title) or (title:find("Writ", 1, true) and MatchWrit(text))
    if not item then return end

    SWC.db.questText[item] = { title = title, text = text, seen = time() }

    local learned = SWC.db.learned[item]
    if not (learned and learned.fromTurnIn) then
        local zone = SWC.Zones.Find(text)
        if zone then
            SWC.db.learned[item] = { zone = zone, seen = time() }
        end
    end
end

-- At a turn-in, the writ's item is one of the quest's required items. Only
-- an exact match counts, so an unrelated quest that merely mentions, say, a
-- Mana Potion isn't taken for a writ. A quest titled like a writ also counts.
local function MatchTurnIn()
    local known = {}
    for _, name in ipairs(KnownWritItems()) do known[name] = true end
    if GetNumQuestItems and GetQuestItemInfo then
        for i = 1, GetNumQuestItems() do
            local name = GetQuestItemInfo("required", i)
            if name and known[name] then return name end
        end
    end
    local title = GetTitleText and GetTitleText() or ""
    if title:find("Writ", 1, true) then
        return MatchWrit(title)
    end
    return nil
end

local function OnQuestComplete()
    local item = MatchTurnIn()
    if not item then return end

    local zone, x, y = PlayerPosition()
    local entry = {
        zone = zone or (GetZoneText and GetZoneText()),
        customer = UnitName("npc"),
        x = x,
        y = y,
        fromTurnIn = true,
        seen = time(),
    }
    local old = SWC.db.learned[item]
    SWC.db.learned[item] = entry
    -- QUEST_PROGRESS and QUEST_COMPLETE both land here; say it once.
    if not (old and old.fromTurnIn and old.zone == entry.zone and old.customer == entry.customer) then
        SWC:Print("Learned: %s goes to %s in %s.", item, entry.customer or "?", entry.zone or "?")
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("QUEST_DETAIL")
events:RegisterEvent("QUEST_PROGRESS")
events:RegisterEvent("QUEST_COMPLETE")
events:SetScript("OnEvent", function(_, event)
    if not SWC.db then return end
    if event == "QUEST_DETAIL" then
        OnQuestDetail()
    else
        OnQuestComplete()
    end
end)
