local _, SWC = ...

-- Two kinds of scan, both ending in the lowest price of each item:
--  * Quick: searches only for the items this addon cares about (every writ,
--    requested item, crate and fill item seen so far, kept in
--    SimpleWritsAndCratesDB.watch), a batch of item keys at a time.
--  * Full: a blank browse search of the whole auction house (what Blizzard's
--    Search button does with an empty box). Used the first time, and on demand
--    to pick up items the watch list doesn't have yet.
-- Writs and crates are both worked out from the one price list.
local Scanner = {}
SWC.Scanner = Scanner

local QUERY_TIMEOUT = 15   -- seconds to wait for an answer before retrying
local ITEM_LOAD_TIMEOUT = 8 -- seconds to wait for item names before carrying on
local BATCH_SIZE = 100      -- item keys per quick-scan search

local GetItemInfo = GetItemInfo or (C_Item and C_Item.GetItemInfo)
local GetItemInfoInstant = GetItemInfoInstant or (C_Item and C_Item.GetItemInfoInstant)

Scanner.state = "idle" -- idle | querying | loading
Scanner.status = ""

local events = CreateFrame("Frame")
local timeoutTicker
local retried = false

-- The scan in progress.
local scanMode        -- "full" | "quick"
local batches         -- quick: list of item-key lists still to search
local batchIndex
local collected       -- browse results gathered so far
local startedAt

local function SetStatus(state, status)
    Scanner.state = state
    Scanner.status = status
    SWC:Fire("SCAN_STATUS", state, status)
end

local function CancelTimeout()
    if timeoutTicker then
        timeoutTicker:Cancel()
        timeoutTicker = nil
    end
end

local function StopListening()
    events:UnregisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    events:UnregisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
    events:UnregisterEvent("AUCTION_HOUSE_BROWSE_FAILURE")
    CancelTimeout()
end

function Scanner:IsBusy()
    return self.state ~= "idle"
end

function Scanner:IsAuctionHouseOpen()
    return AuctionHouseFrame and AuctionHouseFrame:IsShown()
end

local SORTS = {
    { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false },
}

local function SendQuery()
    if scanMode == "quick" then
        C_AuctionHouse.SearchForItemKeys(batches[batchIndex], SORTS)
    else
        C_AuctionHouse.SendBrowseQuery({
            searchString = "",
            sorts = SORTS,
            filters = {},
            itemClassFilters = {},
        })
    end

    CancelTimeout()
    timeoutTicker = C_Timer.NewTimer(QUERY_TIMEOUT, function()
        timeoutTicker = nil
        if Scanner.state ~= "querying" then return end
        if not retried then
            retried = true
            SetStatus("querying", "No answer from the auction house yet, asking again...")
            SendQuery()
        elseif scanMode == "quick" and batchIndex < #batches then
            -- Skip a batch that never answers rather than losing the whole scan.
            batchIndex = batchIndex + 1
            retried = false
            SendQuery()
        elseif scanMode == "quick" and #collected > 0 then
            Collect()
        else
            StopListening()
            SetStatus("idle", "The auction house didn't answer. Try Rescan in a moment.")
        end
    end)
end

function Scanner:CanQuickScan()
    return C_AuctionHouse and C_AuctionHouse.SearchForItemKeys and C_AuctionHouse.MakeItemKey
        and SWC.db and next(SWC.db.watch) ~= nil
end

-- full = true forces a whole-auction-house scan; otherwise a quick scan is
-- used whenever there's a watch list to search for.
function Scanner:Start(full)
    if self:IsBusy() then return end
    if not self:IsAuctionHouseOpen() or not C_AuctionHouse then
        SWC:Print("Open the auction house first.")
        return
    end
    retried = false
    collected = {}
    startedAt = GetTime()
    scanMode = (not full and self:CanQuickScan()) and "quick" or "full"

    if scanMode == "quick" then
        batches, batchIndex = {}, 1
        local batch
        for itemID in pairs(SWC.db.watch) do
            if not batch or #batch >= BATCH_SIZE then
                batch = {}
                table.insert(batches, batch)
            end
            table.insert(batch, C_AuctionHouse.MakeItemKey(itemID))
        end
        SetStatus("querying", ("Quick scan: searching %d items..."):format(self:WatchCount()))
    else
        SetStatus("querying", "Full scan of the auction house...")
    end

    events:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    events:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
    events:RegisterEvent("AUCTION_HOUSE_BROWSE_FAILURE")
    SendQuery()
end

function Scanner:WatchCount()
    local count = 0
    for _ in pairs(SWC.db.watch) do count = count + 1 end
    return count
end

-- Everything a quick scan should search for, gathered from a finished scan.
-- Old entries are kept so an item that isn't listed today is still searched
-- for next time.
local function UpdateWatchList(scan)
    local watch = SWC.db.watch
    local function Add(itemID)
        if itemID then watch[itemID] = true end
    end
    local function AddName(name)
        if name and GetItemInfoInstant then Add((GetItemInfoInstant(name))) end
    end
    for _, row in ipairs(scan.writs) do
        Add(row.writID)
        if row.itemID then Add(row.itemID) else AddName(row.itemName) end
    end
    for _, row in ipairs(scan.crates) do
        Add(row.crateID)
        for _, option in ipairs(row.options) do
            if option.itemID then Add(option.itemID) else AddName(option.itemName) end
        end
    end
    for itemID in pairs(SWC.db.tooltips) do
        Add(itemID)
    end
end

function Scanner:Cancel()
    if not self:IsBusy() then return end
    StopListening()
    SetStatus("idle", "Scan stopped.")
end

-- Plain text lines of an item's tooltip (left text, then right text if any).
local scanTip
function SWC.ReadTooltip(itemID)
    local lines = {}
    if C_TooltipInfo and C_TooltipInfo.GetItemByID then
        local ok, data = pcall(C_TooltipInfo.GetItemByID, itemID)
        if ok and data and data.lines then
            for _, line in ipairs(data.lines) do
                local text = line.leftText
                if line.rightText and line.rightText ~= "" then
                    text = (text or "") .. "  " .. line.rightText
                end
                if text and text ~= "" then
                    table.insert(lines, text)
                end
            end
            if #lines > 0 then return lines end
        end
    end

    if not scanTip then
        scanTip = CreateFrame("GameTooltip", "SimpleWritsAndCratesScanTip", UIParent, "GameTooltipTemplate")
    end
    scanTip:SetOwner(UIParent, "ANCHOR_NONE")
    scanTip:SetItemByID(itemID)
    for i = 1, scanTip:NumLines() do
        local left = _G["SimpleWritsAndCratesScanTipTextLeft" .. i]
        local right = _G["SimpleWritsAndCratesScanTipTextRight" .. i]
        local text = left and left:GetText()
        local rightText = right and right:IsShown() and right:GetText()
        if rightText and rightText ~= "" then
            text = (text or "") .. "  " .. rightText
        end
        if text and text ~= "" then
            table.insert(lines, text)
        end
    end
    scanTip:Hide()
    return lines
end

-- Tooltips that came back as "Retrieving item information": the item's data
-- wasn't loaded yet. Finish() reads these again and rebuilds.
local pendingTooltips = {}

local function IsLoaded(lines)
    local first = lines and lines[1]
    if not first then return false end
    local placeholder = RETRIEVING_ITEM_INFO or "Retrieving item information"
    return not first:find(placeholder, 1, true)
end

-- Tooltip lines for a writ or crate. Writ and crate tooltips never change, so
-- a good copy is kept in SavedVariables and reused; a tooltip that isn't
-- loaded yet returns just the name and is queued to be read again.
--
-- A crate's "Use: Fill the crate with..." line comes from spell data that
-- loads separately from the item, so a crate tooltip only counts as complete
-- once that line is there.
local function IsComplete(lines, kind)
    if not IsLoaded(lines) then return false end
    if kind == "crate" then
        for _, line in ipairs(lines) do
            if line:find("Use:", 1, true) then return true end
        end
        return false
    end
    return true
end

local GetItemSpell = GetItemSpell or (C_Item and C_Item.GetItemSpell)

local function RequestLoad(itemID)
    if C_Item and C_Item.RequestLoadItemDataByID then
        C_Item.RequestLoadItemDataByID(itemID)
    end
    if GetItemSpell then
        local _, spellID = GetItemSpell(itemID)
        if spellID then
            if C_Spell and C_Spell.RequestLoadSpellData then
                C_Spell.RequestLoadSpellData(spellID)
            elseif Spell and Spell.CreateFromSpellID then
                Spell:CreateFromSpellID(spellID):ContinueOnSpellLoad(function() end)
            end
        end
    end
end

function SWC.GetTooltip(itemID, name, kind)
    local saved = SWC.db.tooltips[itemID]
    if saved and IsComplete(saved.lines, kind) then
        return saved.lines
    end
    local lines = SWC.ReadTooltip(itemID)
    if IsComplete(lines, kind) then
        SWC.db.tooltips[itemID] = { name = name, kind = kind, lines = lines, seen = time() }
        pendingTooltips[itemID] = nil
        return lines
    end
    pendingTooltips[itemID] = true
    RequestLoad(itemID)
    return IsLoaded(lines) and lines or { name }
end

function Scanner:HasPendingTooltips()
    return next(pendingTooltips) ~= nil
end

local TOOLTIP_RETRIES = 10
local TOOLTIP_RETRY_DELAY = 2

local Finish

-- Work writs and crates out again from the last scan's prices, e.g. once
-- missing tooltips have loaded. Doesn't touch the auction house.
function Scanner:Rebuild()
    if self.state == "idle" and self.lastPrices then
        Finish(self.lastPrices, 1, self.lastPricesTime)
    end
end

Finish = function(prices, attempt, scannedAt)
    attempt = attempt or 1
    scannedAt = scannedAt or time()
    Scanner.lastPrices, Scanner.lastPricesTime = prices, scannedAt
    wipe(pendingTooltips)
    SetStatus("loading", "Working out writs and crates...")
    local scan = {
        time = scannedAt,
        itemCount = prices.count,
        writs = SWC.Writs.Build(prices),
        crates = SWC.Crates.Build(prices),
    }
    SWC.db.lastScan = scan
    UpdateWatchList(scan)
    local seconds = prices.seconds and (" in %ds"):format(prices.seconds) or ""
    SetStatus("idle", ("%s scan: %d items%s."):format(
        prices.mode == "full" and "Full" or "Quick", prices.count, seconds))
    SWC:Fire("SCAN_DONE", scan)

    -- Show what we have now, then rebuild once the missing tooltips load.
    if next(pendingTooltips) and attempt < TOOLTIP_RETRIES then
        C_Timer.After(TOOLTIP_RETRY_DELAY, function()
            if Scanner.state == "idle" and SWC.db.lastScan == scan then
                Finish(prices, attempt + 1, scannedAt)
            end
        end)
    end
end

-- Turn the browse results into { byID = {}, byName = {}, count } once every
-- item's name is known.
local function Collect()
    StopListening()
    local byID, ids = {}, {}
    for _, result in ipairs(collected) do
        local itemID = result.itemKey and result.itemKey.itemID
        local price = result.minPrice
        if itemID and price and price > 0 then
            local entry = byID[itemID]
            if not entry then
                entry = { id = itemID, price = price, quantity = 0 }
                byID[itemID] = entry
                table.insert(ids, itemID)
            elseif price < entry.price then
                entry.price = price
            end
            entry.quantity = entry.quantity + (result.totalQuantity or 0)
        end
    end

    SetStatus("loading", ("Found %d items, loading names..."):format(#ids))

    local pending = #ids
    local done = false
    local function Complete()
        if done then return end
        done = true
        local prices = {
            byID = byID, byName = {}, count = #ids,
            mode = scanMode, seconds = math.floor(GetTime() - startedAt + 0.5),
        }
        for _, itemID in ipairs(ids) do
            local entry = byID[itemID]
            entry.name = entry.name or GetItemInfo(itemID)
            if entry.name then
                local existing = prices.byName[entry.name]
                if not existing or entry.price < existing.price then
                    prices.byName[entry.name] = entry
                end
            end
        end
        Finish(prices)
    end

    if pending == 0 then
        Complete()
        return
    end

    C_Timer.After(ITEM_LOAD_TIMEOUT, Complete)
    for _, itemID in ipairs(ids) do
        local item = Item:CreateFromItemID(itemID)
        item:ContinueOnItemLoad(function()
            byID[itemID].name = item:GetItemName()
            pending = pending - 1
            if pending == 0 then Complete() end
        end)
    end
end

events:SetScript("OnEvent", function(_, event)
    if Scanner.state ~= "querying" then return end
    if event == "AUCTION_HOUSE_BROWSE_FAILURE" then
        StopListening()
        SetStatus("idle", "The auction house refused the search. Try Rescan in a moment.")
        return
    end
    CancelTimeout()
    if not C_AuctionHouse.HasFullBrowseResults() then
        local count = #collected + #(C_AuctionHouse.GetBrowseResults() or {})
        SetStatus("querying", ("%s scan... %d items so far"):format(
            scanMode == "full" and "Full" or "Quick", count))
        C_AuctionHouse.RequestMoreBrowseResults()
        return
    end

    for _, result in ipairs(C_AuctionHouse.GetBrowseResults() or {}) do
        table.insert(collected, result)
    end
    if scanMode == "quick" and batchIndex < #batches then
        batchIndex = batchIndex + 1
        retried = false
        SetStatus("querying", ("Quick scan... batch %d of %d"):format(batchIndex, #batches))
        SendQuery()
    else
        Collect()
    end
end)

-- Start the watch list from the saved last scan, so quick scans work from the
-- first visit after updating.
SWC:On("DB_READY", function()
    if SWC.db.lastScan and next(SWC.db.watch) == nil then
        UpdateWatchList(SWC.db.lastScan)
    end
end)

local closer = CreateFrame("Frame")
closer:RegisterEvent("AUCTION_HOUSE_CLOSED")
closer:SetScript("OnEvent", function()
    if Scanner.state == "querying" then
        StopListening()
        SetStatus("idle", "Scan stopped: the auction house closed.")
    end
end)
