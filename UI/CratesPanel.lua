local _, SWC = ...

-- The Crates tab: every crate on the auction house, its price, and the
-- cheapest way to fill it from what's listed.
local Panel = {}
SWC.CratesPanel = Panel

local function Color(text, hex) return "|cff" .. hex .. text .. "|r" end

local COLUMNS = {
    {
        key = "buy", title = "", width = 40, button = "Buy",
        onClick = function(row) SWC.BuyPanel:OpenCrate(row) end,
    },
    {
        key = "crateName", title = "Crate", width = 185,
        text = function(row) return Color(row.crateName, "ffd100") end,
    },
    {
        key = "fillItem", title = "Cheapest fill", width = 205,
        text = function(row)
            if row.cheapest then
                return row.cheapest.count .. " x " .. row.cheapest.itemName
            end
            if #row.options > 0 then return Color("fill items not listed", "808080") end
            return Color("fill options unknown", "808080")
        end,
        sortValue = function(row) return row.cheapest and row.cheapest.itemName end,
    },
    {
        -- Artisan amounts aren't confirmed yet, so they're shown grey with "~".
        key = "favor", title = "Favor", width = 50, align = "RIGHT",
        text = function(row)
            if not row.favor then return Color("?", "808080") end
            if row.favorExpected then return Color("~" .. row.favor, "a0a0a0") end
            return tostring(row.favor)
        end,
    },
    {
        key = "cratePrice", title = "Crate price", width = 93, align = "RIGHT",
        text = function(row) return SWC.Money(row.cratePrice) end,
    },
    {
        key = "fill", title = "Fill price", width = 93, align = "RIGHT",
        text = function(row) return row.fill and SWC.Money(row.fill) or Color("-", "808080") end,
    },
    {
        key = "total", title = "Total", width = 93, align = "RIGHT",
        text = function(row) return row.total and SWC.Money(row.total) or Color("-", "808080") end,
    },
}

local function ShowRowTooltip(row, owner)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(row.crateName)
    GameTooltip:AddDoubleLine("Crate", SWC.Money(row.cratePrice) .. "  (" .. row.crateCount .. " listed)", 1, 1, 1, 1, 1, 1)
    if row.favor then
        local perFavor = row.total and ("  (" .. SWC.Money(math.floor(row.total / row.favor)) .. " per Favor)") or ""
        GameTooltip:AddDoubleLine("Merchant's Favor", row.favor .. perFavor, 1, 1, 1, 1, 1, 1)
        if row.favorExpected then
            GameTooltip:AddLine("Artisan Favor isn't confirmed yet; this is the expected amount.", 0.6, 0.6, 0.6, true)
        end
    end
    if #row.options == 0 then
        GameTooltip:AddLine("Couldn't read fill options from this crate's tooltip.", 0.6, 0.6, 0.6, true)
    else
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Ways to fill it:")
        for _, option in ipairs(row.options) do
            local label = option.count .. " x " .. option.itemName
            if option.price then
                local each = SWC.Money(option.unitPrice) .. " each"
                GameTooltip:AddDoubleLine(label, SWC.Money(option.price) .. "  (" .. each .. ")", 1, 1, 1, 1, 1, 1)
            else
                GameTooltip:AddDoubleLine(label, "not listed", 1, 1, 1, 0.5, 0.5, 0.5)
            end
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click: search the crate in Buy", 0.5, 0.8, 1)
    if row.cheapest then
        GameTooltip:AddLine("Right-click: search the cheapest fill item in Buy", 0.5, 0.8, 1)
    end
    GameTooltip:Show()
end

function Panel:Create(parent)
    local frame = SWC.CreatePanel(parent, "Waylaid Crates")
    self.frame = frame

    local tbl = SWC.CreateTable(frame, COLUMNS)
    tbl:SetPoint("TOPLEFT", frame.toolbar, "BOTTOMLEFT", 0, -6)
    tbl:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    tbl.OnRowEnter = ShowRowTooltip
    tbl.OnRowClick = function(row, button)
        if button == "RightButton" then
            if row.cheapest then SWC.SearchInBuyTab(row.cheapest.itemName) end
        else
            SWC.SearchInBuyTab(row.crateName)
        end
    end
    tbl.OnSortChanged = function(key, descending)
        SWC.db.settings.crateSort = { key = key, descending = descending }
    end
    frame.table = tbl

    local sort = SWC.db.settings.crateSort
    tbl.sortKey, tbl.sortDescending = sort.key, sort.descending
    return frame
end

function Panel:Update()
    local frame = self.frame
    if not frame then return end
    local scan = SWC.db.lastScan
    local rows = {}
    for _, row in ipairs(scan and scan.crates or {}) do
        row.sortName = row.crateName
        table.insert(rows, row)
    end
    frame.table:SetRows(rows, scan and "No crates are listed right now." or "No scan yet.")
    frame:SetCount(#rows, #rows, "crates")
end
