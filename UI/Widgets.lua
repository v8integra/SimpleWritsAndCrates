local _, SWC = ...

-- Small home-made widgets, so nothing depends on dropdown or scroll
-- templates that differ between game clients.
local Widgets = {}
SWC.Widgets = Widgets

function Widgets.Fill(frame, r, g, b, a, layer)
    local texture = frame:CreateTexture(nil, layer or "BACKGROUND")
    texture:SetAllPoints()
    texture:SetColorTexture(r, g, b, a)
    return texture
end

function Widgets.Button(parent, text, width)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width or 90, 22)
    button:SetText(text)
    return button
end

-- A button that opens a list to pick one value from.
--   dropdown:SetOptions({ { value = nil, text = "All zones" }, { value = "Duskwood", text = "Duskwood" } })
--   dropdown.OnChange = function(value) end
local MAX_VISIBLE = 14
local OPTION_HEIGHT = 18

local openList

function Widgets.Dropdown(parent, label, width)
    local dropdown = Widgets.Button(parent, label, width or 160)
    dropdown.label = label
    dropdown.options = {}
    dropdown.offset = 0

    local list = CreateFrame("Frame", nil, dropdown, BackdropTemplateMixin and "BackdropTemplate" or nil)
    list:SetFrameStrata("DIALOG")
    list:SetPoint("TOPLEFT", dropdown, "BOTTOMLEFT", 0, -2)
    list:SetWidth(width or 160)
    list:Hide()
    list:EnableMouseWheel(true)
    if list.SetBackdrop then
        list:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        list:SetBackdropColor(0.05, 0.05, 0.05, 0.95)
    else
        Widgets.Fill(list, 0.05, 0.05, 0.05, 0.95)
    end
    dropdown.list = list
    list.buttons = {}

    for i = 1, MAX_VISIBLE do
        local option = CreateFrame("Button", nil, list)
        option:SetHeight(OPTION_HEIGHT)
        option:SetPoint("TOPLEFT", 6, -4 - (i - 1) * OPTION_HEIGHT)
        option:SetPoint("RIGHT", -6, 0)
        option.text = option:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        option.text:SetPoint("LEFT", 2, 0)
        option.text:SetPoint("RIGHT", -2, 0)
        option.text:SetJustifyH("LEFT")
        local highlight = option:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints()
        highlight:SetColorTexture(1, 0.82, 0, 0.2)
        option:SetScript("OnClick", function(self)
            dropdown:SetValue(self.value)
            list:Hide()
            if dropdown.OnChange then dropdown.OnChange(dropdown.value) end
        end)
        list.buttons[i] = option
    end

    local function Refresh()
        local count = #dropdown.options
        local shown = math.min(count, MAX_VISIBLE)
        dropdown.offset = math.max(0, math.min(dropdown.offset, count - shown))
        for i, option in ipairs(list.buttons) do
            local data = dropdown.options[i + dropdown.offset]
            if i <= shown and data then
                option.value = data.value
                local selected = data.value == dropdown.value
                option.text:SetText((selected and "|cffffd100" or "") .. data.text)
                option:Show()
            else
                option:Hide()
            end
        end
        list:SetHeight(shown * OPTION_HEIGHT + 8)
    end

    list:SetScript("OnMouseWheel", function(_, delta)
        dropdown.offset = dropdown.offset - delta * 3
        Refresh()
    end)

    dropdown:SetScript("OnClick", function()
        if list:IsShown() then
            list:Hide()
            return
        end
        if openList and openList ~= list then openList:Hide() end
        openList = list
        Refresh()
        list:Show()
    end)
    dropdown:HookScript("OnHide", function() list:Hide() end)

    function dropdown:SetOptions(options)
        self.options = options
        local stillThere = false
        for _, data in ipairs(options) do
            if data.value == self.value then stillThere = true end
        end
        if not stillThere then self.value = nil end
        self:SetValue(self.value)
        if list:IsShown() then Refresh() end
    end

    function dropdown:SetValue(value)
        self.value = value
        local text = self.label
        for _, data in ipairs(self.options) do
            if data.value == value then text = data.text end
        end
        self:SetText(text)
    end

    return dropdown
end
