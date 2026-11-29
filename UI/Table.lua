local _, SWC = ...

-- A sortable, scrollable table.
--   local tbl = SWC.CreateTable(parent, columns)
--   columns = { { key = "total", title = "Total", width = 100, align = "RIGHT",
--                 text = function(row) return SWC.Money(row.total) end,
--                 sortValue = function(row) return row.total end }, ... }
--   tbl:SetRows(rows)            -- rows already filtered
--   tbl:SetSort(key, descending)
--   tbl.OnSortChanged(key, descending), tbl.OnRowEnter(row, rowFrame), tbl.OnRowClick(row, button)
local ROW_HEIGHT = 18
local HEADER_HEIGHT = 20

local function CompareValues(a, b, descending)
    -- Missing values (nothing listed) always go to the bottom.
    if a == nil and b == nil then return nil end
    if a == nil then return false end
    if b == nil then return true end
    if a == b then return nil end
    if type(a) == "string" then
        a, b = a:lower(), b:lower()
        if a == b then return nil end
    end
    if descending then return a > b end
    return a < b
end

function SWC.CreateTable(parent, columns)
    local tbl = CreateFrame("Frame", nil, parent)
    tbl.columns = columns
    tbl.rows = {}
    tbl.offset = 0
    tbl.rowFrames = {}
    tbl.headers = {}

    SWC.Widgets.Fill(tbl, 0, 0, 0, 0.35)

    -- Headers
    local x = 4
    for _, column in ipairs(columns) do
        local header = CreateFrame("Button", nil, tbl)
        header:SetSize(column.width, HEADER_HEIGHT)
        header:SetPoint("TOPLEFT", x, -2)
        header.text = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        header.text:SetPoint("LEFT", 4, 0)
        header.text:SetPoint("RIGHT", -4, 0)
        header.text:SetJustifyH(column.align or "LEFT")
        local highlight = header:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints()
        highlight:SetColorTexture(1, 1, 1, 0.08)
        header:SetScript("OnClick", function()
            if column.button then return end -- button columns don't sort
            local descending = false
            if tbl.sortKey == column.key then
                descending = not tbl.sortDescending
            end
            tbl:SetSort(column.key, descending)
            if tbl.OnSortChanged then tbl.OnSortChanged(column.key, descending) end
        end)
        header.column = column
        table.insert(tbl.headers, header)
        x = x + column.width
    end

    local divider = tbl:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(1, 0.82, 0, 0.35)
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", 4, -HEADER_HEIGHT - 3)
    divider:SetPoint("TOPRIGHT", -18, -HEADER_HEIGHT - 3)

    local empty = tbl:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    empty:SetPoint("CENTER")
    tbl.emptyText = empty

    -- Scroll bar (a plain slider, no template).
    local bar = CreateFrame("Slider", nil, tbl)
    bar:SetOrientation("VERTICAL")
    bar:SetWidth(10)
    bar:SetPoint("TOPRIGHT", -4, -HEADER_HEIGHT - 6)
    bar:SetPoint("BOTTOMRIGHT", -4, 4)
    SWC.Widgets.Fill(bar, 1, 1, 1, 0.06)
    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(1, 0.82, 0, 0.55)
    thumb:SetSize(10, 30)
    bar:SetThumbTexture(thumb)
    bar:SetValueStep(1)
    bar:SetMinMaxValues(0, 0)
    bar:SetValue(0)
    bar:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value + 0.5)
        if value ~= tbl.offset then
            tbl.offset = value
            tbl:Refresh()
        end
    end)
    tbl.bar = bar

    tbl:EnableMouseWheel(true)
    tbl:SetScript("OnMouseWheel", function(_, delta)
        local _, max = bar:GetMinMaxValues()
        bar:SetValue(math.max(0, math.min(max, tbl.offset - delta * 3)))
    end)

    local function CreateRow(index)
        local row = CreateFrame("Button", nil, tbl)
        row:SetHeight(ROW_HEIGHT)
        row:SetPoint("TOPLEFT", 4, -HEADER_HEIGHT - 6 - (index - 1) * ROW_HEIGHT)
        row:SetPoint("RIGHT", bar, "LEFT", -2, 0)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        if index % 2 == 0 then
            SWC.Widgets.Fill(row, 1, 1, 1, 0.03)
        end
        local highlight = row:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints()
        highlight:SetColorTexture(1, 0.82, 0, 0.12)

        row.cells = {}
        local cellX = 0
        for i, column in ipairs(columns) do
            local cell
            if column.button then
                -- A small button in the cell; column.onClick(row) handles it.
                cell = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
                cell:SetSize(column.width - 6, ROW_HEIGHT - 2)
                cell:SetPoint("LEFT", cellX + 2, 0)
                cell:SetText(column.button)
                -- Same small white text in every state; setting the font
                -- string directly gets undone by the button's hover fonts.
                cell:SetNormalFontObject("GameFontHighlightSmall")
                cell:SetHighlightFontObject("GameFontHighlightSmall")
                cell:SetDisabledFontObject("GameFontDisableSmall")
                cell:SetScript("OnClick", function()
                    if row.data then column.onClick(row.data) end
                end)
                cell:SetScript("OnEnter", function()
                    if row.data and tbl.OnRowEnter then tbl.OnRowEnter(row.data, row) end
                end)
                cell:SetScript("OnLeave", function() GameTooltip:Hide() end)
            else
                cell = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                cell:SetPoint("LEFT", cellX + 4, 0)
                cell:SetWidth(column.width - 8)
                cell:SetJustifyH(column.align or "LEFT")
                cell:SetWordWrap(false)
            end
            row.cells[i] = cell
            cellX = cellX + column.width
        end

        row:SetScript("OnEnter", function(self)
            if self.data and tbl.OnRowEnter then tbl.OnRowEnter(self.data, self) end
        end)
        row:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)
        row:SetScript("OnClick", function(self, button)
            if self.data and tbl.OnRowClick then tbl.OnRowClick(self.data, button) end
        end)
        return row
    end

    function tbl:VisibleRowCount()
        local height = self:GetHeight() - HEADER_HEIGHT - 10
        return math.max(1, math.floor(height / ROW_HEIGHT))
    end

    function tbl:Refresh()
        local visible = self:VisibleRowCount()
        for i = #self.rowFrames + 1, visible do
            self.rowFrames[i] = CreateRow(i)
        end

        local maxOffset = math.max(0, #self.rows - visible)
        self.offset = math.min(self.offset, maxOffset)
        self.bar:SetMinMaxValues(0, maxOffset)
        self.bar:SetShown(maxOffset > 0)

        for i, rowFrame in ipairs(self.rowFrames) do
            local data = i <= visible and self.rows[i + self.offset]
            if data then
                rowFrame.data = data
                for c, column in ipairs(self.columns) do
                    if column.button then
                        rowFrame.cells[c]:SetEnabled(not column.enabled or column.enabled(data))
                    else
                        rowFrame.cells[c]:SetText(column.text(data) or "")
                    end
                end
                rowFrame:Show()
            else
                rowFrame.data = nil
                rowFrame:Hide()
            end
        end

        for _, header in ipairs(self.headers) do
            local title = header.column.title
            if header.column.key == self.sortKey then
                title = title .. (self.sortDescending and " v" or " ^")
            end
            header.text:SetText(title)
        end
    end

    function tbl:Sort()
        local column
        for _, c in ipairs(self.columns) do
            if c.key == self.sortKey then column = c end
        end
        if not column then return end
        local value = column.sortValue or function(row) return row[column.key] end
        local descending = self.sortDescending
        table.sort(self.rows, function(a, b)
            local result = CompareValues(value(a), value(b), descending)
            if result == nil then
                -- Stable-ish tie break so rows don't jump around.
                return (a.sortName or "") < (b.sortName or "")
            end
            return result
        end)
    end

    function tbl:SetSort(key, descending)
        self.sortKey = key
        self.sortDescending = descending
        self:Sort()
        self:Refresh()
    end

    function tbl:SetRows(rows, emptyMessage)
        self.rows = rows
        self.offset = 0
        self.bar:SetValue(0)
        self.emptyText:SetText(#rows == 0 and (emptyMessage or "") or "")
        self:Sort()
        self:Refresh()
    end

    tbl:SetScript("OnSizeChanged", function(self) self:Refresh() end)
    return tbl
end
