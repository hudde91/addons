-- CraftLeveler: fönstret.
local ADDON, ns = ...

local UI = {}
ns.UI = UI

local WIDTH = 330
local RECIPE_ROWS = 8
local SHOP_ROWS = 10
local ROW_H = 20

local frame
local recipeRows = {}
local shopRows = {}
local shownByAuto = false

local function SavePosition()
  local point, _, relPoint, x, y = frame:GetPoint(1)
  ns.db.pos = { point = point, relPoint = relPoint, x = x, y = y }
end

local function Anchor()
  frame:ClearAllPoints()
  local pos = ns.db and ns.db.pos
  if pos then
    frame:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
    return
  end
  local host = (ProfessionsFrame and ProfessionsFrame:IsShown() and ProfessionsFrame)
    or (TradeSkillFrame and TradeSkillFrame:IsShown() and TradeSkillFrame)
  if host then
    frame:SetPoint("TOPLEFT", host, "TOPRIGHT", 4, 0)
  else
    frame:SetPoint("CENTER", UIParent, "CENTER", 300, 0)
  end
end

function UI.ResetPosition()
  if frame then Anchor() end
end

local function MakeButton(parent, text, width)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, ROW_H)
  b:SetText(text)
  return b
end

local function CreateRecipeRow(i)
  local row = CreateFrame("Frame", nil, frame)
  row:SetSize(WIDTH - 20, ROW_H)
  row:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -52 - (i - 1) * (ROW_H + 2))

  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(ROW_H, ROW_H)
  row.icon:SetPoint("LEFT")

  row.plan = MakeButton(row, "+Plan", 52)
  row.plan:SetPoint("RIGHT")
  row.craft = MakeButton(row, "Gör", 44)
  row.craft:SetPoint("RIGHT", row.plan, "LEFT", -2, 0)

  row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.text:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
  row.text:SetPoint("RIGHT", row.craft, "LEFT", -4, 0)
  row.text:SetJustifyH("LEFT")
  row.text:SetWordWrap(false)

  -- Tooltip med material
  row:EnableMouse(true)
  row:SetScript("OnEnter", function(self)
    if not self.rec then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(ns.Colorize(self.rec.name, self.rec.diff))
    GameTooltip:AddLine("Svårighet: " .. (ns.DIFF_LABEL[self.rec.diff] or "?"), 1, 1, 1)
    for _, rg in ipairs(self.rec.reagents) do
      local have = ns.CountItem(rg.itemID)
      local name = ns.ItemName(rg.itemID)
      local r, g = 1, 0.3
      if have >= rg.need then r, g = 0.3, 1 end
      GameTooltip:AddDoubleLine(name, have .. "/" .. rg.need, 1, 1, 1, r, g, 0.3)
    end
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)

  row.craft:SetScript("OnClick", function()
    local rec = row.rec
    if not rec or rec.numAvailable <= 0 then return end
    local n = math.min(rec.numAvailable, ns.db.batch)
    rec.craft(n)
  end)
  row.plan:SetScript("OnClick", function()
    if row.rec then ns.AddToPlan(row.rec, ns.db.batch) end
  end)

  row:Hide()
  return row
end

local function CreateShopRow(i, top)
  local fs = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  fs:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, top - (i - 1) * 15)
  fs:SetWidth(WIDTH - 28)
  fs:SetJustifyH("LEFT")
  fs:SetWordWrap(false)
  return fs
end

function UI.Create()
  frame = CreateFrame("Frame", "CraftLevelerMainFrame", UIParent, "BackdropTemplate")
  frame:SetSize(WIDTH, 52 + RECIPE_ROWS * (ROW_H + 2) + 30 + SHOP_ROWS * 15 + 40)
  frame:SetFrameStrata("HIGH")
  frame:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
  })
  frame:SetBackdropColor(0.05, 0.05, 0.08, 0.92)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetClampedToScreen(true)
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    SavePosition()
  end)
  table.insert(UISpecialFrames, "CraftLevelerMainFrame") -- Esc stänger

  frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  frame.title:SetPoint("TOPLEFT", 12, -10)
  frame.title:SetPoint("RIGHT", -30, 0)
  frame.title:SetJustifyH("LEFT")

  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  close:SetScript("OnClick", function() UI.Hide() end)

  frame.sub = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  frame.sub:SetPoint("TOPLEFT", 12, -30)
  frame.sub:SetText("Bäst att göra nu (håll musen över för material)")

  for i = 1, RECIPE_ROWS do recipeRows[i] = CreateRecipeRow(i) end

  local shopTop = -52 - RECIPE_ROWS * (ROW_H + 2) - 10
  frame.shopHeader = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  frame.shopHeader:SetPoint("TOPLEFT", 12, shopTop)
  for i = 1, SHOP_ROWS do shopRows[i] = CreateShopRow(i, shopTop - 18) end

  frame.clear = MakeButton(frame, "Rensa plan", 90)
  frame.clear:SetPoint("BOTTOMLEFT", 10, 10)
  frame.clear:SetScript("OnClick", function() ns.ClearPlan(nil) end)

  frame.green = MakeButton(frame, "Gröna", 70)
  frame.green:SetPoint("LEFT", frame.clear, "RIGHT", 4, 0)
  frame.green:SetScript("OnClick", function() SlashCmdList.CRAFTLEVELER("green") end)

  frame.batch = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  frame.batch:SetPoint("BOTTOMRIGHT", -12, 15)

  frame:Hide()
end

function UI.IsShown()
  return frame and frame:IsShown()
end

function UI.Show(auto)
  if not frame then return end
  shownByAuto = auto and true or false
  Anchor()
  frame:Show()
  UI.Update()
end

function UI.Hide()
  if frame then frame:Hide() end
end

function UI.OnTradeSkillClosed()
  if shownByAuto then
    UI.Hide()
  else
    UI.Update()
  end
end

function UI.Update()
  if not frame or not frame:IsShown() then return end
  local prof = ns.current.prof

  if prof then
    frame.title:SetText(("%s  %d/%d"):format(prof.name, prof.rank, prof.max))
    frame.sub:SetText("Bäst att göra nu (håll musen över för material)")
  else
    frame.title:SetText("CraftLeveler")
    frame.sub:SetText("Öppna ett yrkesfönster för att se recept.")
  end

  local ranked = ns.current.ranked or {}
  for i = 1, RECIPE_ROWS do
    local row, rec = recipeRows[i], ranked[i]
    row.rec = rec
    if rec then
      row.icon:SetTexture(rec.icon or 134400)
      local extra
      if rec.numAvailable > 0 then
        extra = ("|cff80ff80(kan göra %d)|r"):format(rec.numAvailable)
      else
        extra = ("|cffff6060(saknar %d)|r"):format(rec.missing or 0)
      end
      row.text:SetText(ns.Colorize(rec.name, rec.diff) .. " " .. extra)
      if rec.numAvailable > 0 then row.craft:Enable() else row.craft:Disable() end
      row:Show()
    else
      row:Hide()
    end
  end
  if prof and #ranked == 0 then
    recipeRows[1].rec = nil
    recipeRows[1].icon:SetTexture(nil)
    recipeRows[1].text:SetText("|cffaaaaaaInga orange/gula recept. Träna nya hos trainern.|r")
    recipeRows[1].craft:Disable()
    recipeRows[1].plan:Hide()
    recipeRows[1]:Show()
  else
    recipeRows[1].plan:Show()
  end

  local list = ns.ShoppingList(nil)
  local nPlan = ns.PlanCount()
  frame.shopHeader:SetText(("Inköpslista (%d recept i planen)"):format(nPlan))
  for i = 1, SHOP_ROWS do
    local it = list[i]
    if it then
      local color = it.missing > 0 and "|cffff8080" or "|cff80ff80"
      shopRows[i]:SetText(("%s%s|r  %d/%d"):format(color, it.name, it.have, it.need))
    elseif i == 1 then
      shopRows[i]:SetText("|cffaaaaaaTryck +Plan på ett recept för att räkna material.|r")
    else
      shopRows[i]:SetText("")
    end
  end
  if #list > SHOP_ROWS then
    shopRows[SHOP_ROWS]:SetText(("|cffaaaaaa... och %d till (/cl list)|r"):format(#list - SHOP_ROWS + 1))
  end

  frame.green:SetText(ns.db.includeGreen and "Gröna: på" or "Gröna: av")
  frame.batch:SetText("Batch: " .. ns.db.batch .. "  (/cl batch N)")
end
