local _, SWC = ...

-- The Writs tab: every writ on the auction house, what it costs, what the
-- requested item costs, the two together, and where the writ goes.
local Panel = {}
SWC.WritsPanel = Panel

local function Color(text, hex) return "|cff" .. hex .. text .. "|r" end

local COLUMNS = {
    {
        key = "buy", title = "", width = 40, button = "Buy",
        onClick = function(row) SWC.BuyPanel:OpenWrit(row) end,
    },
    {
        key = "itemName", title = "Writ", width = 170,
        text = function(row)
            local text = row.itemName
            if row.quantity > 1 then text = text .. " x" .. row.quantity end
            return Color(text, "ffd100")
        end,
    },
    {
        key = "profession", title = "Profession", width = 100,
        text = function(row)
            if not row.profession then return Color("?", "808080") end
            return row.professionGuessed and Color(row.profession, "c0c0c0") or row.profession
        end,
    },
    {
        key = "zone", title = "Deliver to", width = 125,
        text = function(row) return row.zone or Color("unknown", "808080") end,
    },
    {
        key = "reputation", title = "Rep", width = 45, align = "RIGHT",
        text = function(row)
            return row.reputation and tostring(row.reputation) or Color("?", "808080")
        end,
    },
    {
        key = "writPrice", title = "Writ price", width = 93, align = "RIGHT",
        text = function(row) return SWC.Money(row.writPrice) end,
    },
    {
        key = "itemPrice", title = "Item price", width = 93, align = "RIGHT",
        text = function(row)
            if not row.itemPrice then return Color("not listed", "808080") end
            return SWC.Money(row.itemPrice)
        end,
    },
    {
        key = "total", title = "Total", width = 93, align = "RIGHT",
        text = function(row) return row.total and SWC.Money(row.total) or Color("-", "808080") end,
    },
}

local function ShowRowTooltip(row, owner)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(row.writName)
    local about = {}
    if row.tier then table.insert(about, row.tier) end
    if row.profession then
        table.insert(about, row.profession .. (row.skill and (" " .. row.skill) or ""))
    end
    if #about > 0 then
        GameTooltip:AddLine(table.concat(about, " - "), 0.96, 0.92, 0.18)
    end
    GameTooltip:AddDoubleLine("Writ", SWC.Money(row.writPrice) .. "  (" .. row.writCount .. " listed)", 1, 1, 1, 1, 1, 1)
    local itemLabel = row.itemName .. (row.quantity > 1 and (" x" .. row.quantity) or "")
    if row.itemPrice then
        GameTooltip:AddDoubleLine(itemLabel, SWC.Money(row.itemPrice) .. "  (" .. row.itemCount .. " listed)", 1, 1, 1, 1, 1, 1)
    else
        GameTooltip:AddDoubleLine(itemLabel, "not listed", 1, 1, 1, 0.5, 0.5, 0.5)
    end
    if row.zone then
        local where = row.zone
        if row.customer then where = row.customer .. ", " .. where end
        if row.x and row.y then where = where .. (" (%.1f, %.1f)"):format(row.x, row.y) end
        GameTooltip:AddDoubleLine("Deliver to", where, 1, 1, 1, 1, 1, 1)
        if row.learnedZone then
            GameTooltip:AddLine("Location learned from your own turn-in.", 0.6, 0.6, 0.6)
        end
    else
        GameTooltip:AddLine("Delivery location not known yet; it's learned when you turn this writ in.", 0.6, 0.6, 0.6, true)
    end
    if row.reputation then
        local perRep = row.total and ("  (" .. SWC.Money(math.floor(row.total / row.reputation)) .. " per rep)") or ""
        GameTooltip:AddDoubleLine("Reputation", row.reputation .. perRep, 1, 1, 1, 1, 1, 1)
    end
    if row.profession and row.professionGuessed then
        GameTooltip:AddLine("Profession guessed from the item type.", 0.6, 0.6, 0.6)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click: search the writ in Buy", 0.5, 0.8, 1)
    GameTooltip:AddLine("Right-click: search the item in Buy", 0.5, 0.8, 1)
    GameTooltip:Show()
end

function Panel:Create(parent)
    local frame = SWC.CreatePanel(parent, "Craftsman's Writs")
    self.frame = frame

    frame.zone = SWC.Widgets.Dropdown(frame.toolbar, "All zones", 160)
    frame.zone:SetPoint("LEFT", frame.toolbar, "LEFT", 0, 0)
    frame.zone.OnChange = function() Panel:Update() end

    frame.profession = SWC.Widgets.Dropdown(frame.toolbar, "All professions", 140)
    frame.profession:SetPoint("LEFT", frame.zone, "RIGHT", 6, 0)
    frame.profession.OnChange = function() Panel:Update() end

    local tbl = SWC.CreateTable(frame, COLUMNS)
    tbl:SetPoint("TOPLEFT", frame.toolbar, "BOTTOMLEFT", 0, -6)
    tbl:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    tbl.OnRowEnter = ShowRowTooltip
    tbl.OnRowClick = function(row, button)
        SWC.SearchInBuyTab(button == "RightButton" and row.itemName or row.writName)
    end
    tbl.OnSortChanged = function(key, descending)
        SWC.db.settings.writSort = { key = key, descending = descending }
    end
    frame.table = tbl

    local sort = SWC.db.settings.writSort
    tbl.sortKey, tbl.sortDescending = sort.key, sort.descending
    return frame
end

local function BuildFilterOptions(rows, field, allText)
    local seen, values = {}, {}
    for _, row in ipairs(rows) do
        local value = row[field]
        if value and not seen[value] then
            seen[value] = true
            table.insert(values, value)
        end
    end
    table.sort(values)
    local options = { { value = nil, text = allText } }
    for _, value in ipairs(values) do
        table.insert(options, { value = value, text = value })
    end
    return options
end

function Panel:Update()
    local frame = self.frame
    if not frame then return end
    local scan = SWC.db.lastScan
    local all = scan and scan.writs or {}

    frame.zone:SetOptions(BuildFilterOptions(all, "zone", "All zones"))
    frame.profession:SetOptions(BuildFilterOptions(all, "profession", "All professions"))

    local zone, profession = frame.zone.value, frame.profession.value
    local rows = {}
    for _, row in ipairs(all) do
        if (not zone or row.zone == zone) and (not profession or row.profession == profession) then
            row.sortName = row.itemName
            table.insert(rows, row)
        end
    end

    local message
    if not scan then
        message = "No scan yet."
    elseif #all == 0 then
        message = "No Craftsman's Writs are listed right now."
    else
        message = "No writs match these filters."
    end
    frame.table:SetRows(rows, message)
    frame:SetCount(#rows, #all, "writs")
end
