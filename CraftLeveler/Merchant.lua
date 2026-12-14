-- CraftLeveler: köp vendor-material (tråd, kryddor, vials m.m.) som saknas
-- enligt planen. Köper bara när du själv klickar på knappen.
local ADDON, ns = ...

local M = {}
ns.Merchant = M

local button

local function MerchantItemID(i)
  if GetMerchantItemID then
    local id = GetMerchantItemID(i)
    if id then return id end
  end
  return ns.ItemIDFromLink(GetMerchantItemLink and GetMerchantItemLink(i))
end

local function MerchantPrice(i)
  if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
    local info = C_MerchantFrame.GetItemInfo(i)
    if info then return info.price or 0, info.stackCount or 1 end
  end
  if GetMerchantItemInfo then
    local _, _, price, stackCount = GetMerchantItemInfo(i)
    return price or 0, stackCount or 1
  end
  return 0, 1
end

-- Returnerar lista { index, itemID, name, qty, cost }
local function FindPurchases()
  local missing = {}
  for _, it in ipairs(ns.ShoppingList(nil)) do
    if it.missing > 0 then missing[it.itemID] = it end
  end
  local out = {}
  local n = GetMerchantNumItems and GetMerchantNumItems() or 0
  for i = 1, n do
    local itemID = MerchantItemID(i)
    local it = itemID and missing[itemID]
    if it then
      local price, stack = MerchantPrice(i)
      local unitPrice = price / math.max(1, stack)
      table.insert(out, {
        index = i, itemID = itemID, name = it.name, qty = it.missing,
        cost = math.ceil(unitPrice * it.missing),
      })
    end
  end
  return out
end

local function UpdateButton()
  if not button then return end
  local list = FindPurchases()
  if #list == 0 then button:Hide() return end
  local total = 0
  for _, p in ipairs(list) do total = total + p.cost end
  button.list = list
  button.total = total
  button:SetText(("Köp plan-material (%d)"):format(#list))
  button:Show()
end

local function Buy()
  local list = FindPurchases()
  for _, p in ipairs(list) do
    local remaining = p.qty
    local maxStack = (GetMerchantItemMaxStack and GetMerchantItemMaxStack(p.index)) or remaining
    if maxStack < 1 then maxStack = 1 end
    while remaining > 0 do
      local n = math.min(remaining, maxStack)
      BuyMerchantItem(p.index, n)
      remaining = remaining - n
    end
    ns.Print(("Köpte %dx %s"):format(p.qty, p.name))
  end
  C_Timer.After(0.5, UpdateButton)
end

function M.Init()
  if not MerchantFrame then return end
  button = CreateFrame("Button", "CraftLevelerBuyButton", MerchantFrame, "UIPanelButtonTemplate")
  button:SetSize(190, 22)
  button:SetPoint("TOPRIGHT", MerchantFrame, "BOTTOMRIGHT", 0, -2)
  button:Hide()
  button:SetScript("OnClick", Buy)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("CraftLeveler köper:")
    for _, p in ipairs(self.list or {}) do
      GameTooltip:AddDoubleLine(p.qty .. "x " .. p.name, GetCoinTextureString(p.cost), 1, 1, 1, 1, 1, 1)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("Totalt", GetCoinTextureString(self.total or 0), 1, 0.82, 0, 1, 1, 1)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)

  local ev = CreateFrame("Frame")
  ev:RegisterEvent("MERCHANT_SHOW")
  ev:RegisterEvent("MERCHANT_CLOSED")
  ns.SafeRegister(ev, "MERCHANT_UPDATE")
  ev:SetScript("OnEvent", function(_, event)
    if event == "MERCHANT_CLOSED" then
      button:Hide()
    else
      C_Timer.After(0.2, UpdateButton)
    end
  end)
end
