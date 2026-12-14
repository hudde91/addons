-- GatherTools: en flyttbar knapp som disenchantar nästa gröna/blå vapen eller
-- rustning i väskorna. Ett klick = ett item (SecureActionButton med makro).
-- Vänsterklick: disenchant. Högerklick: ignorera itemet. Shift+dra: flytta.
local ADDON, ns = ...

local D = {}
ns.Disenchant = D

local DISENCHANT_ID = 13262
local button
local candidates = {}

local function DEName()
  return ns.SpellName(DISENCHANT_ID, "Disenchant")
end

local function KnowsDisenchant()
  return ns.KnowsSpell(DISENCHANT_ID, DEName())
end

local function NumBags()
  return NUM_BAG_SLOTS or 4
end

local function InEquipmentSet(bag, slot)
  if C_Container and C_Container.GetContainerItemEquipmentSetInfo then
    local ok, inSet = pcall(C_Container.GetContainerItemEquipmentSetInfo, bag, slot)
    if ok and inSet then return true end
  end
  return false
end

local function IsCandidate(info, bag, slot)
  if not info or not info.itemID or info.isLocked then return false end
  local d = ns.db.disenchant
  if d.ignore[info.itemID] then return false end
  local q = info.quality
  if not q or q < 2 or q > d.maxQuality then return false end
  local _, _, _, equipLoc, _, classID = C_Item.GetItemInfoInstant(info.itemID)
  if classID ~= 2 and classID ~= 4 then return false end
  if not equipLoc or equipLoc == "" or equipLoc == "INVTYPE_BODY" or equipLoc == "INVTYPE_TABARD" then
    return false
  end
  if InEquipmentSet(bag, slot) then return false end
  return true
end

local function Scan()
  candidates = {}
  if not C_Container then return end
  for bag = 0, NumBags() do
    local n = C_Container.GetContainerNumSlots(bag) or 0
    for slot = 1, n do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if IsCandidate(info, bag, slot) then
        table.insert(candidates, { bag = bag, slot = slot, itemID = info.itemID, link = info.hyperlink, icon = info.iconFileID })
      end
    end
  end
end

local function Apply()
  if not button then return end
  local d = ns.db.disenchant
  local first = candidates[1]
  if not d.enabled or not first or not KnowsDisenchant() then
    button:SetAttribute("macrotext1", nil)
    button:Hide()
    return
  end
  button:SetAttribute("macrotext1", ("/cast %s\n/use %d %d"):format(DEName(), first.bag, first.slot))
  button.icon:SetTexture(first.icon or 134400)
  button.count:SetText(#candidates)
  button:Show()
end

function D.Refresh()
  Scan()
  ns.OutOfCombat(Apply)
end

function D.PrintList()
  Scan()
  if #candidates == 0 then ns.Print("Inget att disenchanta.") return end
  ns.Print("Kommer att disenchantas i denna ordning:")
  for i, c in ipairs(candidates) do
    DEFAULT_CHAT_FRAME:AddMessage(("  %d. %s"):format(i, c.link or c.itemID))
  end
end

function D.Init()
  button = CreateFrame("Button", "GatherToolsDEButton", UIParent, "SecureActionButtonTemplate")
  button:SetSize(40, 40)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:SetAttribute("type1", "macro")

  button.icon = button:CreateTexture(nil, "ARTWORK")
  button.icon:SetAllPoints()
  button.border = button:CreateTexture(nil, "OVERLAY")
  button.border:SetPoint("TOPLEFT", -2, 2)
  button.border:SetPoint("BOTTOMRIGHT", 2, -2)
  button.border:SetColorTexture(0.5, 0.2, 0.9, 0.35)
  button.count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  button.count:SetPoint("BOTTOMRIGHT", -2, 2)
  button.label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  button.label:SetPoint("TOP", button, "BOTTOM", 0, -2)
  button.label:SetText("DE")

  local pos = ns.db.disenchant.pos
  if pos then
    button:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
  else
    button:SetPoint("CENTER", UIParent, "CENTER", -250, -120)
  end
  button:SetMovable(true)
  button:SetClampedToScreen(true)
  button:RegisterForDrag("LeftButton")
  button:SetScript("OnDragStart", function(self)
    if IsShiftKeyDown() and not InCombatLockdown() then self:StartMoving() end
  end)
  button:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint(1)
    ns.db.disenchant.pos = { point = point, relPoint = relPoint, x = x, y = y }
  end)

  button:SetScript("PostClick", function(_, mouseButton)
    if mouseButton == "RightButton" and candidates[1] then
      ns.db.disenchant.ignore[candidates[1].itemID] = true
      ns.Print("Ignorerar " .. (candidates[1].link or candidates[1].itemID) .. " (/gt de unignore för att ångra)")
      D.Refresh()
    end
  end)

  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local first = candidates[1]
    if first and first.link then
      GameTooltip:SetHyperlink(first.link)
      GameTooltip:AddLine(" ")
    end
    GameTooltip:AddLine(("Kvar att disenchanta: %d"):format(#candidates), 1, 1, 1)
    GameTooltip:AddLine("Vänsterklick: disenchant", 0.6, 1, 0.6)
    GameTooltip:AddLine("Högerklick: ignorera detta item", 1, 0.6, 0.6)
    GameTooltip:AddLine("Shift+dra: flytta", 0.7, 0.7, 0.7)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  button:Hide()

  local ev = CreateFrame("Frame")
  ev:RegisterEvent("BAG_UPDATE_DELAYED")
  ev:RegisterEvent("SPELLS_CHANGED")
  ev:RegisterEvent("PLAYER_ENTERING_WORLD")
  ev:SetScript("OnEvent", function() D.Refresh() end)
  D.Refresh()
end
