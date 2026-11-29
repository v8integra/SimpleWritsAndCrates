local _, SWC = ...

-- Adds the "Writs" and "Crates" tabs to the auction house frame, next to
-- Buy / Sell / Auctions, and shows our panels in its content area.
local PANEL_KEYS = {
    writs = "SimpleWritsAndCratesWrits",
    crates = "SimpleWritsAndCratesCrates",
}
-- Display modes in the shape Blizzard's AuctionHouseFrame:SetDisplayMode
-- takes: a list of the frame keys to show.
local MODES = {
    writs = { PANEL_KEYS.writs },
    crates = { PANEL_KEYS.crates },
}

-- Blizzard content frames, hidden by hand if SetDisplayMode can't be used.
local BLIZZARD_CONTENT = {
    "SearchBar", "CategoriesList", "BrowseResultsFrame", "ItemBuyFrame", "CommoditiesBuyFrame",
    "ItemSellFrame", "ItemSellList", "CommoditiesSellFrame", "CommoditiesSellList",
    "AuctionsFrame", "WoWTokenResults", "WoWTokenSellFrame",
}

local TAB_TEMPLATES = {
    "AuctionHouseFrameDisplayModeTabTemplate",
    "AuctionHouseFrameTabTemplate",
    "PanelTabButtonTemplate",
    "CharacterFrameTabButtonTemplate",
}

local panels = {}
local tabs = {}
local active
local scannedThisVisit = false

-- Shared layout for both panels: title, toolbar (filters on the left, status
-- and Rescan on the right), and space below for the table.
function SWC.CreatePanel(parent, title)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetAllPoints()

    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    -- Clear of the portrait that overlaps the frame's top-left corner.
    frame.title:SetPoint("TOPLEFT", 52, -2)
    frame.title:SetText(title)

    frame.count = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.count:SetPoint("LEFT", frame.title, "RIGHT", 10, -1)

    frame.toolbar = CreateFrame("Frame", nil, frame)
    frame.toolbar:SetHeight(24)
    frame.toolbar:SetPoint("TOPLEFT", 0, -24)
    frame.toolbar:SetPoint("TOPRIGHT", 0, -24)

    frame.rescan = SWC.Widgets.Button(frame.toolbar, "Rescan", 80)
    frame.rescan:SetPoint("RIGHT", frame.toolbar, "RIGHT", 0, 0)
    frame.rescan:SetScript("OnClick", function()
        if SWC.Scanner:IsBusy() then
            SWC.Scanner:Cancel()
        else
            SWC.Scanner:Start()
        end
    end)

    frame.fullScan = SWC.Widgets.Button(frame.toolbar, "Full scan", 80)
    frame.fullScan:SetPoint("RIGHT", frame.rescan, "LEFT", -4, 0)
    frame.fullScan:SetScript("OnClick", function()
        if not SWC.Scanner:IsBusy() then SWC.Scanner:Start(true) end
    end)
    frame.fullScan:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Full scan")
        GameTooltip:AddLine("Scans the whole auction house (slow). Rescan only searches for writs, crates and the items they need; a full scan finds items it hasn't seen before.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame.fullScan:SetScript("OnLeave", function() GameTooltip:Hide() end)

    frame.status = frame.toolbar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.status:SetPoint("RIGHT", frame.fullScan, "LEFT", -8, 0)
    frame.status:SetJustifyH("RIGHT")
    frame.status:SetWidth(250)
    frame.status:SetWordWrap(false)

    function frame:SetCount(shown, total, noun)
        if shown == total then
            self.count:SetText(("%d %s"):format(total, noun))
        else
            self.count:SetText(("%d of %d %s"):format(shown, total, noun))
        end
    end

    return frame
end

local function AgeText(seconds)
    if seconds < 90 then return "just now" end
    if seconds < 3600 then return ("%d min ago"):format(seconds / 60) end
    if seconds < 172800 then return ("%d h ago"):format(seconds / 3600) end
    return ("%d days ago"):format(seconds / 86400)
end

local function UpdateStatus()
    local text
    if SWC.Scanner:IsBusy() then
        text = SWC.Scanner.status
    elseif SWC.db.lastScan then
        text = (SWC.Scanner.status ~= "" and (SWC.Scanner.status .. " ") or "")
            .. "Prices from " .. AgeText(time() - SWC.db.lastScan.time) .. "."
    else
        text = SWC.Scanner.status
    end
    for _, panel in pairs(panels) do
        panel.frame.status:SetText(text)
        panel.frame.rescan:SetText(SWC.Scanner:IsBusy() and "Stop" or "Rescan")
        panel.frame.fullScan:SetEnabled(not SWC.Scanner:IsBusy())
    end
end

local function HidePanels()
    for _, panel in pairs(panels) do panel.frame:Hide() end
    active = nil
end

local function Select(which)
    local ah = AuctionHouseFrame
    local mode = MODES[which]
    local ok = pcall(ah.SetDisplayMode, ah, mode)
    if not ok or ah.displayMode ~= mode then
        for _, key in ipairs(BLIZZARD_CONTENT) do
            local frame = ah[key]
            if frame and frame.Hide then frame:Hide() end
        end
    end

    for key, panel in pairs(panels) do
        panel.frame:SetShown(key == which)
    end
    active = which
    if PanelTemplates_SetTab then
        PanelTemplates_SetTab(ah, tabs[which]:GetID())
    end

    panels[which]:Update()
    UpdateStatus()

    if not scannedThisVisit and not SWC.Scanner:IsBusy() then
        scannedThisVisit = true
        SWC.Scanner:Start()
    elseif SWC.Scanner:HasPendingTooltips() then
        -- Some tooltips weren't loaded last time; they may be by now.
        SWC.Scanner:Rebuild()
    end
end

local function CreateTab(ah, which, text)
    local list = ah.Tabs
    local previous = list[#list]
    local tab
    for _, template in ipairs(TAB_TEMPLATES) do
        local ok, created = pcall(CreateFrame, "Button", "SimpleWritsAndCratesTab_" .. which, ah, template)
        if ok and created then
            tab = created
            break
        end
    end
    if not tab then return nil end

    -- Blizzard's tab templates add themselves to the parent's Tabs list
    -- (parentArray); only add the tab if the template didn't.
    local index
    for i, existing in ipairs(list) do
        if existing == tab then index = i end
    end
    if not index then
        table.insert(list, tab)
        index = #list
    end

    tab:SetID(index)
    tab:SetText(text)
    if PanelTemplates_TabResize then
        pcall(PanelTemplates_TabResize, tab, 0)
    end

    -- Space the new tab the same way Blizzard spaces its second tab from its first.
    local point, relativeTo, relativePoint, x, y = "LEFT", previous, "RIGHT", -15, 0
    if list[2] and list[1] then
        local p, rel, rp, px, py = list[2]:GetPoint(1)
        if rel == list[1] then
            point, relativePoint, x, y = p, rp, px, py
        end
    end
    tab:ClearAllPoints()
    tab:SetPoint(point, relativeTo, relativePoint, x, y)

    tab.displayMode = MODES[which]
    tab:SetScript("OnClick", function()
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB then
            PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
        end
        Select(which)
    end)

    if PanelTemplates_SetNumTabs then
        PanelTemplates_SetNumTabs(ah, #list)
    end
    return tab
end

-- Jump to Blizzard's Buy tab and search for a name.
function SWC.SearchInBuyTab(text)
    local ah = AuctionHouseFrame
    if not ah or not text then return end
    local buyTab = ah.BuyTab or (ah.Tabs and ah.Tabs[1])
    if buyTab then buyTab:Click() end
    local bar = ah.SearchBar
    local ok = bar and pcall(function()
        bar.SearchBox:SetText(text)
        bar:StartSearch()
    end)
    if not ok then
        SWC:Print("Couldn't start the search; type %s into the search box.", text)
    end
end

local function Setup()
    local ah = AuctionHouseFrame
    if not ah or not SWC.db or panels.writs then return end

    if not ah.Tabs then
        ah.Tabs = {}
        for _, key in ipairs({ "BuyTab", "SellTab", "AuctionsTab" }) do
            if ah[key] then table.insert(ah.Tabs, ah[key]) end
        end
    end

    local content = CreateFrame("Frame", nil, ah)
    content:SetPoint("TOPLEFT", ah, "TOPLEFT", 12, -30)
    content:SetPoint("BOTTOMRIGHT", ah, "BOTTOMRIGHT", -10, 30)
    content:SetFrameLevel(ah:GetFrameLevel() + 10)

    panels.writs = SWC.WritsPanel
    panels.crates = SWC.CratesPanel
    for which, panel in pairs(panels) do
        panel:Create(content)
        panel.frame:Hide()
        -- SetDisplayMode looks our frames up by key on the auction house frame.
        ah[PANEL_KEYS[which]] = panel.frame
    end

    tabs.writs = CreateTab(ah, "writs", "Writs")
    tabs.crates = CreateTab(ah, "crates", "Crates")
    if not tabs.writs or not tabs.crates then
        SWC:Print("Couldn't add the auction house tabs on this client.")
        return
    end

    -- Any Blizzard tab (or Blizzard itself) switching mode hides our panels.
    local function OnOtherMode()
        HidePanels()
        if SWC.Scanner:IsBusy() then
            SWC.Scanner:Cancel()
            scannedThisVisit = false
        end
    end
    if ah.SetDisplayMode then
        hooksecurefunc(ah, "SetDisplayMode", function(_, mode)
            if mode ~= MODES.writs and mode ~= MODES.crates then OnOtherMode() end
        end)
    else
        for _, tab in ipairs(ah.Tabs) do
            if tab ~= tabs.writs and tab ~= tabs.crates then tab:HookScript("OnClick", OnOtherMode) end
        end
    end
    ah:HookScript("OnHide", HidePanels)
end

SWC:On("SCAN_STATUS", UpdateStatus)
SWC:On("SCAN_DONE", function()
    for _, panel in pairs(panels) do panel:Update() end
    UpdateStatus()
end)

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("AUCTION_HOUSE_SHOW")
events:RegisterEvent("AUCTION_HOUSE_CLOSED")
events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" then
        if name == "Blizzard_AuctionHouseUI" then Setup() end
    elseif event == "AUCTION_HOUSE_SHOW" then
        Setup()
        scannedThisVisit = false
    elseif event == "AUCTION_HOUSE_CLOSED" then
        scannedThisVisit = false
    end
end)

SWC:On("DB_READY", function()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    if loaded and loaded("Blizzard_AuctionHouseUI") then Setup() end
end)
