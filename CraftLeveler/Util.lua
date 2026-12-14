-- CraftLeveler: gemensamma hjälpfunktioner.
-- WoW Forever använder det moderna (Mainline) API:t. Gamla globala funktioner
-- som GetItemInfo kan saknas, så allt går via C_Item med fallback.
local ADDON, ns = ...

ns.PREFIX = "|cff66ccffCraftLeveler|r: "

function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage(ns.PREFIX .. tostring(msg))
end

function ns.IsSecret(v)
  return issecretvalue ~= nil and issecretvalue(v) or false
end

function ns.ItemIDFromLink(link)
  if type(link) ~= "string" then return nil end
  local id = link:match("item:(%d+)")
  return id and tonumber(id) or nil
end

-- Antal i väskor + bank (banken cachas av servern i det moderna API:t).
function ns.CountItem(itemID)
  if not itemID then return 0 end
  if C_Item and C_Item.GetItemCount then
    local ok, n = pcall(C_Item.GetItemCount, itemID, true, false, true, true)
    if ok and type(n) == "number" then return n end
  end
  if GetItemCount then
    local ok, n = pcall(GetItemCount, itemID, true)
    if ok and type(n) == "number" then return n end
  end
  return 0
end

-- Itemnamn. Returnerar namn, laddat(bool). Begär laddning om det saknas.
function ns.ItemName(itemID)
  local name
  if C_Item and C_Item.GetItemNameByID then name = C_Item.GetItemNameByID(itemID) end
  if not name and C_Item and C_Item.GetItemInfo then name = C_Item.GetItemInfo(itemID) end
  if not name and GetItemInfo then name = GetItemInfo(itemID) end
  if name then return name, true end
  if C_Item and C_Item.RequestLoadItemDataByID then
    pcall(C_Item.RequestLoadItemDataByID, itemID)
  end
  return "item:" .. tostring(itemID), false
end

ns.DIFF_RANK = { optimal = 4, medium = 3, easy = 2, trivial = 1 }
ns.DIFF_COLOR = {
  optimal = "ffff8040", -- orange
  medium  = "ffffff00", -- gul
  easy    = "ff40c040", -- grön
  trivial = "ff808080", -- grå
}
ns.DIFF_LABEL = { optimal = "orange", medium = "gul", easy = "grön", trivial = "grå" }

function ns.Colorize(text, diff)
  return "|c" .. (ns.DIFF_COLOR[diff] or "ffffffff") .. tostring(text) .. "|r"
end

-- Registrera event utan att krascha om eventet inte finns i klienten.
function ns.SafeRegister(frame, event)
  local ok = pcall(frame.RegisterEvent, frame, event)
  return ok
end
