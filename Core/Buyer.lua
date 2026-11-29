local _, SWC = ...

-- Buys a short list of things in order, e.g. a writ and then the item it asks
-- for. The game only allows a purchase from a real click, one purchase per
-- click, so the buy panel calls Buyer:Click() from its button and this works
-- out what that click should do:
--  * Items (one auction each): the cheapest single item is bought out, one per
--    click, until enough are bought.
--  * Commodities (stacking goods like ore and potions): first click starts the
--    purchase and the game quotes the exact total; second click confirms it.
-- Each step's live price is looked up before you click, so the button always
-- shows what you're about to pay.
local Buyer = {}
SWC.Buyer = Buyer

local SORTS = {
    { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false },
}

-- step = { itemID, name, quantity, expected = scanned price for the lot,
--          bought, state, message, price, auction, buyQuantity }
-- state: "checking" | "ready" | "starting" | "confirm" | "buying" | "done"
--        | "skipped" | "none"
Buyer.steps = nil
Buyer.index = 0

local events = CreateFrame("Frame")
local EVENTS = {
    "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
    "COMMODITY_PRICE_UPDATED", "COMMODITY_PRICE_UNAVAILABLE",
    "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED",
    "AUCTION_HOUSE_PURCHASE_COMPLETED", "AUCTION_HOUSE_SHOW_ERROR",
    "AUCTION_HOUSE_CLOSED",
}

local function Changed()
    SWC:Fire("BUY_CHANGED")
end

function Buyer:Current()
    return self.steps and self.steps[self.index]
end

function Buyer:IsActive()
    return self.steps ~= nil
end

local function Remaining(step)
    return step.quantity - step.bought
end

-- Ask the auction house for the current listings of the step's item. Whether
-- it's a commodity is learned from the answer: commodities come back as
-- COMMODITY_SEARCH_RESULTS_UPDATED, single items as ITEM_SEARCH_RESULTS_UPDATED.
local function Check(step)
    step.state = "checking"
    step.message = "Checking current price..."
    step.price, step.auction, step.buyQuantity = nil, nil, nil
    Changed()

    local itemKey = C_AuctionHouse.MakeItemKey(step.itemID)
    C_AuctionHouse.SendSearchQuery(itemKey, SORTS, true)

    -- No answer: ask once more, then give up so the panel isn't stuck waiting.
    local token = {}
    step.checkToken = token
    C_Timer.After(8, function()
        if Buyer:Current() ~= step or step.state ~= "checking" or step.checkToken ~= token then return end
        if not step.retried then
            step.retried = true
            Check(step)
        else
            step.retried = nil
            step.state = "none"
            step.message = "The auction house didn't answer. Close and try again."
            Changed()
        end
    end)
end

local function StartStep()
    local step = Buyer:Current()
    if not step then
        Buyer.done = true
        Changed()
        -- Prices just changed (you bought the cheapest); refresh the tables.
        if not SWC.Scanner:IsBusy() and SWC.Scanner:CanQuickScan() then
            SWC.Scanner:Start()
        end
        return
    end
    if not step.itemID then
        step.state = "none"
        step.message = "Not on the auction house (item unknown)."
        Changed()
        return
    end
    Check(step)
end

local function NextStep()
    Buyer.index = Buyer.index + 1
    StartStep()
end

-- Commodity listings: the cheapest units add up to the price for the
-- quantity still needed (your own listings can't be bought, so they're left out).
local function ReadCommodity(step)
    local need = Remaining(step)
    local total, got = 0, 0
    for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(step.itemID) do
        local info = C_AuctionHouse.GetCommoditySearchResultInfo(step.itemID, i)
        if info then
            local available = info.quantity - (info.numOwnerItems or 0)
            local take = math.min(available, need - got)
            if take > 0 then
                total = total + take * info.unitPrice
                got = got + take
            end
            if got >= need then break end
        end
    end
    if got == 0 then
        step.state = "none"
        step.message = "None listed right now."
    else
        step.state = "ready"
        step.price = total
        step.buyQuantity = got
        step.message = got < need and ("Only %d listed."):format(got) or nil
    end
    Changed()
end

-- Keep the last item search as the game returned it, so the stack/price
-- fields can be checked in SavedVariables.
local function RememberSearch(step, itemKey)
    local results = {}
    for i = 1, math.min(10, C_AuctionHouse.GetNumItemSearchResults(itemKey)) do
        local info = C_AuctionHouse.GetItemSearchResultInfo(itemKey, i)
        if info then
            local copy = {}
            for key, value in pairs(info) do
                if type(value) ~= "table" and type(value) ~= "function" then copy[key] = value end
            end
            table.insert(results, copy)
        end
    end
    SWC.db.lastItemSearch = { itemID = step.itemID, name = step.name, results = results, seen = time() }
end

-- Item listings. On Forever each result row is one price with a count of
-- single-item auctions at that price ("18s 95c x 14"); buyoutAmount is the
-- price of one item and buying the row's auction gets one item. So: buy one
-- from the cheapest row that isn't yours, and repeat while more are needed.
local function ReadItems(step, itemKey)
    RememberSearch(step, itemKey)
    local best
    for i = 1, C_AuctionHouse.GetNumItemSearchResults(itemKey) do
        local info = C_AuctionHouse.GetItemSearchResultInfo(itemKey, i)
        if info and info.buyoutAmount and not info.containsOwnerItem then
            if not best or info.buyoutAmount < best.buyoutAmount then
                best = info
            end
        end
    end
    if not best then
        step.state = "none"
        step.message = "None listed with a buyout right now."
    else
        step.state = "ready"
        step.auction = best
        step.price = best.buyoutAmount
        step.buyQuantity = 1
        step.message = nil
    end
    Changed()
end

events:SetScript("OnEvent", function(_, event, ...)
    local step = Buyer:Current()
    if event == "AUCTION_HOUSE_CLOSED" then
        Buyer:Stop()
        return
    end
    if not step then return end

    if event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        local itemID = ...
        if itemID == step.itemID and step.state == "checking" then
            step.commodity = true
            ReadCommodity(step)
        end

    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
        local itemKey = ...
        if itemKey and itemKey.itemID == step.itemID and step.state == "checking" then
            step.commodity = false
            ReadItems(step, itemKey)
        end

    elseif event == "COMMODITY_PRICE_UPDATED" then
        if step.state == "starting" then
            local _, totalPrice = ...
            step.price = totalPrice
            step.state = "confirm"
            step.message = "Price locked in. Click again to buy."
            Changed()
        end

    elseif event == "COMMODITY_PRICE_UNAVAILABLE" then
        if step.state == "starting" then Check(step) end

    elseif step.state == "manual"
        and (event == "COMMODITY_PURCHASE_SUCCEEDED" or event == "AUCTION_HOUSE_PURCHASE_COMPLETED") then
        -- You bought it with Blizzard's Buyout button. A commodity purchase is
        -- one quantity-box purchase, so count it as the whole lot; single items
        -- count one each.
        if event == "COMMODITY_PURCHASE_SUCCEEDED" then
            step.bought = step.quantity
        else
            step.bought = step.bought + 1
        end
        if Remaining(step) > 0 then
            step.message = ("Bought %d of %d. Buy the next one the same way."):format(step.bought, step.quantity)
            Changed()
        else
            step.state = "done"
            NextStep()
        end

    elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then
        if step.state == "buying" then
            step.bought = step.bought + (step.buyQuantity or 0)
            if Remaining(step) > 0 then Check(step) else
                step.state = "done"
                NextStep()
            end
        end

    elseif event == "COMMODITY_PURCHASE_FAILED" then
        if step.state == "buying" or step.state == "confirm" then Check(step) end

    elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
        local auctionID = ...
        if step.state == "buying" and step.auction and step.auction.auctionID == auctionID then
            step.bought = step.bought + (step.buyQuantity or 1)
            if Remaining(step) > 0 then Check(step) else
                step.state = "done"
                NextStep()
            end
        end

    elseif event == "AUCTION_HOUSE_SHOW_ERROR" then
        if step.state == "buying" or step.state == "starting" then
            step.message = "The auction house refused that; checking again."
            Check(step)
        end
    end
end)

-- steps: { { itemID =, name =, quantity =, expected = }, ... }
function Buyer:Begin(title, steps)
    self:Stop()
    self.title = title
    self.steps = steps
    for _, step in ipairs(steps) do
        step.bought = 0
        step.state = "waiting"
    end
    self.index = 1
    self.done = false
    for _, event in ipairs(EVENTS) do events:RegisterEvent(event) end
    StartStep()
end

function Buyer:Stop()
    local step = self:Current()
    if step and step.state == "confirm" and C_AuctionHouse.CancelCommoditiesPurchase then
        C_AuctionHouse.CancelCommoditiesPurchase()
    end
    for _, event in ipairs(EVENTS) do events:UnregisterEvent(event) end
    self.steps = nil
    self.index = 0
    Changed()
end

function Buyer:Skip()
    local step = self:Current()
    if not step then return end
    if step.state == "confirm" and C_AuctionHouse.CancelCommoditiesPurchase then
        C_AuctionHouse.CancelCommoditiesPurchase()
    end
    step.state = "skipped"
    NextStep()
end

function Buyer:Recheck()
    local step = self:Current()
    if step and step.itemID then Check(step) end
end

-- Forever blocks addons from buying (the game shows "Interface action failed
-- because of an AddOn"). Once that's been seen, the button instead opens
-- Blizzard's Buy tab on the step's item; you buy it there with Blizzard's own
-- Buyout button, and the purchase event moves the panel on.
function Buyer:IsManual()
    return SWC.db and SWC.db.settings.manualBuy
end

local blocked = CreateFrame("Frame")
blocked:RegisterEvent("ADDON_ACTION_BLOCKED")
blocked:RegisterEvent("ADDON_ACTION_FORBIDDEN")
blocked:SetScript("OnEvent", function(_, event, addonName, functionName)
    if addonName ~= "SimpleWritsAndCrates" or not SWC.db then return end
    SWC.db.blockedCalls = SWC.db.blockedCalls or {}
    SWC.db.blockedCalls[tostring(functionName)] = event
    if not SWC.db.settings.manualBuy then
        SWC.db.settings.manualBuy = true
        SWC:Print("The game doesn't let addons buy (%s was blocked). The Buy panel will open each item in Blizzard's Buy tab for you to buy instead.",
            tostring(functionName))
    end
    local step = Buyer:Current()
    if step and (step.state == "buying" or step.state == "starting" or step.state == "confirm") then
        step.state = "ready"
        step.message = nil
        Changed()
    end
end)

-- What the main button would do right now: label, enabled.
function Buyer:Action()
    local step = self:Current()
    if not step then return "Done", false end
    if self:IsManual() and (step.state == "ready" or step.state == "manual") then
        return step.state == "manual" and "Show it again" or "Find in Buy tab", true
    end
    if step.state == "ready" then
        if step.price > GetMoney() then return "Not enough gold", false end
        local what = step.label or "item"
        if step.buyQuantity > 1 then what = ("%d %s"):format(step.buyQuantity, what) end
        return "Buy " .. what, true
    elseif step.state == "confirm" then
        if step.price > GetMoney() then return "Not enough gold", false end
        return "Confirm purchase", true
    elseif step.state == "none" then
        return "Nothing to buy", false
    end
    return "Please wait...", false
end

-- Called from the buy button's OnClick (a real click, which the game requires).
function Buyer:Click()
    local step = self:Current()
    if not step then return end
    if self:IsManual() and (step.state == "ready" or step.state == "manual") then
        step.state = "manual"
        local left = Remaining(step)
        if step.commodity then
            step.message = ("Click %s in the list, set Quantity to %d and click Buy. This panel moves on once it's bought.")
                :format(step.name, left)
        elseif left > 1 then
            step.message = ("Click %s in the list and buy %d, one Buyout each. This panel moves on once they're bought.")
                :format(step.name, left)
        else
            step.message = ("Click %s in the list, then Buyout. This panel moves on once it's bought."):format(step.name)
        end
        Changed()
        SWC.SearchInBuyTab(step.name)
        return
    end
    if step.state == "ready" then
        if step.commodity then
            step.state = "starting"
            step.message = "Getting the exact price..."
            Changed()
            C_AuctionHouse.StartCommoditiesPurchase(step.itemID, step.buyQuantity)
        else
            step.state = "buying"
            step.message = "Buying..."
            Changed()
            C_AuctionHouse.PlaceBid(step.auction.auctionID, step.auction.buyoutAmount)
        end
    elseif step.state == "confirm" then
        step.state = "buying"
        step.message = "Buying..."
        Changed()
        C_AuctionHouse.ConfirmCommoditiesPurchase(step.itemID, step.buyQuantity)
    end
end
