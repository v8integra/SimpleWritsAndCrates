local _, SWC = ...

-- The panel that opens beside the auction house when you click a row's Buy
-- button. It lists the steps (writ, then the item it wants; or crate, then
-- the goods to fill it) with live prices, and has one button you click once
-- per purchase. Skip passes a step, e.g. an item you'll craft yourself.
local BuyPanel = {}
SWC.BuyPanel = BuyPanel

local WIDTH = 290
local STEP_HEIGHT = 34
local MAX_STEPS = 2

local frame

local function StepStatus(step, current)
    if step.state == "done" then return "|cff40ff40Bought|r" end
    if step.state == "skipped" then return "|cff808080Skipped|r" end
    if not current then return "|cff808080Next|r" end
    if step.state == "none" then return "|cffff6060Can't buy here (see below)|r" end
    if step.price then
        local text = SWC.Money(step.price)
        local left = step.quantity - step.bought
        if step.buyQuantity and step.buyQuantity < left then
            text = text .. (" each, %d to go"):format(left)
        end
        return text
    end
    return "|cffc0c0c0" .. (step.message or "...") .. "|r"
end

local function Create()
    frame = CreateFrame("Frame", "SimpleWritsAndCratesBuyPanel", AuctionHouseFrame,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    frame:SetSize(WIDTH, 60 + MAX_STEPS * STEP_HEIGHT + 95)
    frame:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 4, -24)
    frame:SetFrameStrata("HIGH")
    frame:EnableMouse(true)
    if frame.SetBackdrop then
        frame:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 24,
            insets = { left = 6, right = 6, top = 6, bottom = 6 },
        })
    else
        SWC.Widgets.Fill(frame, 0.05, 0.05, 0.05, 0.95)
    end
    frame:Hide()

    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.title:SetPoint("TOPLEFT", 16, -16)
    frame.title:SetPoint("TOPRIGHT", -36, -16)
    frame.title:SetJustifyH("LEFT")
    frame.title:SetWordWrap(false)

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() SWC.Buyer:Stop() end)

    frame.stepRows = {}
    for i = 1, MAX_STEPS do
        local row = CreateFrame("Frame", nil, frame)
        row:SetSize(WIDTH - 32, STEP_HEIGHT)
        row:SetPoint("TOPLEFT", 16, -40 - (i - 1) * STEP_HEIGHT)
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.name:SetPoint("TOPLEFT")
        row.name:SetPoint("TOPRIGHT")
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row.status = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.status:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 12, -3)
        row.status:SetPoint("RIGHT")
        row.status:SetJustifyH("LEFT")
        row.status:SetWordWrap(false)
        frame.stepRows[i] = row
    end

    frame.warning = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    frame.warning:SetPoint("TOPLEFT", 16, -44 - MAX_STEPS * STEP_HEIGHT)
    frame.warning:SetPoint("RIGHT", -16, 0)
    frame.warning:SetJustifyH("LEFT")
    frame.warning:SetTextColor(1, 0.55, 0.1)

    frame.buy = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.buy:SetSize(WIDTH - 100, 26)
    frame.buy:SetPoint("BOTTOMLEFT", 14, 14)
    frame.buy:SetScript("OnClick", function() SWC.Buyer:Click() end)

    frame.skip = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.skip:SetSize(64, 26)
    frame.skip:SetPoint("BOTTOMRIGHT", -14, 14)
    frame.skip:SetText("Skip")
    frame.skip:SetScript("OnClick", function() SWC.Buyer:Skip() end)
    frame.skip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Skip this step, e.g. an item you'll craft yourself.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame.skip:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function BuyPanel:Refresh()
    local buyer = SWC.Buyer
    if not buyer:IsActive() then
        if frame then frame:Hide() end
        return
    end
    if not frame then Create() end

    frame.title:SetText(buyer.title or "")
    for i, row in ipairs(frame.stepRows) do
        local step = buyer.steps[i]
        if step then
            local label = step.name
            if step.quantity > 1 then label = ("%d x %s"):format(step.quantity, label) end
            if step.bought > 0 and step.bought < step.quantity then
                label = label .. (" (%d bought)"):format(step.bought)
            end
            row.name:SetText(label)
            row.status:SetText(StepStatus(step, i == buyer.index))
            row:Show()
        else
            row:Hide()
        end
    end

    -- Warn when the live price is well above what the scan found.
    local step = buyer:Current()
    local warning = ""
    if step and step.price and step.expected and step.buyQuantity
        and (step.state == "ready" or step.state == "confirm") then
        local expectedForLot = step.expected * step.buyQuantity / step.quantity
        if step.price > expectedForLot * 1.25 then
            warning = "Price went up since the scan (was " .. SWC.Money(math.floor(expectedForLot)) .. ")."
        end
    end
    if step and step.state == "none" and step.message then
        warning = step.message .. " Skip to go on."
    elseif step and step.state == "manual" and step.message then
        warning = "|cffffffff" .. step.message .. "|r"
    end
    if step and step.state == "confirm" then
        warning = (warning ~= "" and (warning .. " ") or "") .. "|cffffffffTotal: " .. SWC.Money(step.price) .. "|r"
    end
    frame.warning:SetText(warning)

    if buyer.done or not step then
        frame.buy:SetText("All done")
        frame.buy:Disable()
        frame.skip:SetText("Close")
        frame.skip:SetScript("OnClick", function() SWC.Buyer:Stop() end)
    else
        local label, enabled = buyer:Action()
        frame.buy:SetText(label)
        frame.buy:SetEnabled(enabled)
        frame.skip:SetText("Skip")
        frame.skip:SetScript("OnClick", function() SWC.Buyer:Skip() end)
    end
    frame:Show()
end

SWC:On("BUY_CHANGED", function() BuyPanel:Refresh() end)

-- Buy buttons on the tables call these.
function BuyPanel:OpenWrit(row)
    SWC.Buyer:Begin(row.writName, {
        { itemID = row.writID, name = row.writName, label = "writ", quantity = 1, expected = row.writPrice },
        { itemID = row.itemID, name = row.itemName, label = "item", quantity = row.quantity, expected = row.itemPrice },
    })
end

function BuyPanel:OpenCrate(row)
    local steps = {
        { itemID = row.crateID, name = row.crateName, label = "crate", quantity = 1, expected = row.cratePrice },
    }
    local fill = row.cheapest
    if fill then
        table.insert(steps, { itemID = fill.itemID, name = fill.itemName, label = "goods", quantity = fill.count, expected = fill.price })
    end
    SWC.Buyer:Begin(row.crateName, steps)
end
