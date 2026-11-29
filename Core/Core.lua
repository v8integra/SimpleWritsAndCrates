local ADDON_NAME, SWC = ...

SWC.DEFAULTS = {
    settings = {
        -- Rows sort by this column key; flipped by clicking a header.
        writSort = { key = "total", descending = false },
        crateSort = { key = "fill", descending = false },
        -- WoW Forever blocks addons from buying auctions, so the Buy panel
        -- opens each item in Blizzard's Buy tab instead (Core/Buyer.lua).
        manualBuy = true,
    },
    -- [itemID] = { name, kind = "writ"|"crate", lines = { tooltip text... }, seen = time }
    -- Raw tooltip text for every writ and crate the scanner has met, so the
    -- tooltip parsing can be checked against what the game really shows.
    tooltips = {},
    -- [requested item name] = { zone, customer, x, y, fromTurnIn } (Core/Learn.lua)
    learned = {},
    -- [requested item name] = { title, text } of the writ's quest, as offered.
    questText = {},
    -- The last 10 quests offered to you, any kind, to check the writ format.
    recentQuests = {},
    -- [itemID] = true for every item a quick scan searches for (Core/Scanner.lua).
    watch = {},
    -- Last finished scan, shown straight away the next time the tab opens.
    lastScan = nil,
}

local function ApplyDefaults(defaults, target)
    target = target or {}
    for key, value in pairs(defaults) do
        if type(value) == "table" then
            target[key] = ApplyDefaults(value, target[key])
        elseif target[key] == nil then
            target[key] = value
        end
    end
    return target
end

-- Callback lists: SWC:On("SCAN_DONE", fn), SWC:Fire("SCAN_DONE", ...)
local listeners = {}

function SWC:On(message, callback)
    listeners[message] = listeners[message] or {}
    table.insert(listeners[message], callback)
end

function SWC:Fire(message, ...)
    for _, callback in ipairs(listeners[message] or {}) do
        callback(...)
    end
end

function SWC:Print(fmt, ...)
    local text = select("#", ...) > 0 and fmt:format(...) or fmt
    DEFAULT_CHAT_FRAME:AddMessage("|cffe0b060Writs & Crates:|r " .. text)
end

local GetCoinTextureString = GetCoinTextureString
    or (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString)

-- Copper -> "12g 34s 56c" with coin icons. nil -> a grey dash.
function SWC.Money(copper)
    if not copper then
        return "|cff808080-|r"
    end
    -- Round to whole silver above 1 gold; the copper is noise at that size.
    if copper >= 10000 then
        copper = math.floor(copper / 100 + 0.5) * 100
    end
    if GetCoinTextureString then
        return GetCoinTextureString(copper)
    end
    return ("%dg %ds %dc"):format(copper / 10000, (copper / 100) % 100, copper % 100)
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, loadedAddon)
    if loadedAddon ~= ADDON_NAME then return end
    self:UnregisterEvent("ADDON_LOADED")
    SimpleWritsAndCratesDB = ApplyDefaults(SWC.DEFAULTS, SimpleWritsAndCratesDB)
    SWC.db = SimpleWritsAndCratesDB
    SWC:Fire("DB_READY")
end)

SLASH_SIMPLEWRITSANDCRATES1 = "/swc"
SlashCmdList.SIMPLEWRITSANDCRATES = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "scan" then
        SWC.Scanner:Start()
    elseif msg == "fullscan" then
        SWC.Scanner:Start(true)
    elseif msg == "tooltips" then
        local count = 0
        for _ in pairs(SWC.db.tooltips) do count = count + 1 end
        SWC:Print("%d writ/crate tooltips saved. They're written to SavedVariables on /reload or logout.", count)
    elseif msg == "clear" then
        wipe(SWC.db.tooltips)
        SWC.db.lastScan = nil
        SWC:Print("Saved tooltips and last scan cleared.")
    else
        SWC:Print("Open the auction house and click the Writs or Crates tab.")
        SWC:Print("/swc scan - quick scan of writs, crates and their items (auction house must be open)")
        SWC:Print("/swc fullscan - scan the whole auction house")
        SWC:Print("/swc tooltips - how many writ/crate tooltips are saved")
        SWC:Print("/swc clear - forget saved tooltips and the last scan")
    end
end

_G[ADDON_NAME] = SWC
