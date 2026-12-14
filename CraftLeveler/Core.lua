-- CraftLeveler: databas, plan/inköpslista, event och slash-kommandon.
local ADDON, ns = ...

local DEFAULTS = {
  batch = 5,            -- hur många av ett recept "Gör"/"+Plan" räknar med
  includeGreen = false, -- visa gröna recept i listan
  autoShow = true,      -- öppna fönstret när ett yrkesfönster öppnas
  pos = nil,            -- sparad position om du har flyttat fönstret
  plans = {},           -- [yrke] = { [receptnyckel] = { name, count, reagents } }
}

ns.current = { prof = nil, ranked = {} }

local function ApplyDefaults(db, defaults)
  for k, v in pairs(defaults) do
    if db[k] == nil then
      if type(v) == "table" then db[k] = {} else db[k] = v end
    end
  end
end

---------------------------------------------------------------------------
-- Refresh (throttlad)
---------------------------------------------------------------------------
local pending = false

function ns.DoRefresh()
  pending = false
  local prof = ns.Backend.GetProfession()
  ns.current.prof = prof
  if prof then
    ns.current.ranked = ns.Backend.Rank(ns.Backend.GetRecipes(), ns.db.includeGreen)
  else
    ns.current.ranked = {}
  end
  ns.UI.Update()
end

function ns.Refresh()
  if pending then return end
  pending = true
  C_Timer.After(0.25, ns.DoRefresh)
end

---------------------------------------------------------------------------
-- Plan och inköpslista
---------------------------------------------------------------------------
function ns.AddToPlan(rec, count)
  local prof = ns.current.prof
  if not prof or not rec then return end
  local plans = ns.db.plans
  plans[prof.name] = plans[prof.name] or {}
  local entry = plans[prof.name][rec.key]
  if entry then
    entry.count = entry.count + count
  else
    local reagents = {}
    for _, rg in ipairs(rec.reagents) do
      table.insert(reagents, { itemID = rg.itemID, need = rg.need })
    end
    plans[prof.name][rec.key] = { name = rec.name, count = count, reagents = reagents }
  end
  ns.Print(("La till %dx %s i planen."):format(count, rec.name))
  ns.UI.Update()
end

function ns.ClearPlan(profName)
  if profName then
    ns.db.plans[profName] = nil
  else
    ns.db.plans = {}
  end
  ns.UI.Update()
end

-- Returnerar en sorterad lista { itemID, name, need, have, missing }.
-- onlyProf = nil betyder alla yrken.
function ns.ShoppingList(onlyProf)
  local totals = {}
  for profName, plan in pairs(ns.db.plans) do
    if not onlyProf or onlyProf == profName then
      for _, entry in pairs(plan) do
        for _, rg in ipairs(entry.reagents) do
          totals[rg.itemID] = (totals[rg.itemID] or 0) + rg.need * entry.count
        end
      end
    end
  end
  local out = {}
  for itemID, need in pairs(totals) do
    local have = ns.CountItem(itemID)
    local name = ns.ItemName(itemID)
    table.insert(out, {
      itemID = itemID, name = name, need = need, have = have,
      missing = math.max(0, need - have),
    })
  end
  table.sort(out, function(a, b)
    if (a.missing > 0) ~= (b.missing > 0) then return a.missing > 0 end
    return a.name < b.name
  end)
  return out
end

function ns.PlanCount()
  local n = 0
  for _, plan in pairs(ns.db.plans) do
    for _ in pairs(plan) do n = n + 1 end
  end
  return n
end

-- När en craft lyckas: räkna ner planen. I det moderna API:t är
-- receptets ID samma som spellID; i Classic matchar vi på namn.
local function OnCraftSucceeded(spellID)
  if spellID == nil or ns.IsSecret(spellID) then return end
  local spellName = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
  local changed = false
  for profName, plan in pairs(ns.db.plans) do
    for key, entry in pairs(plan) do
      if key == tostring(spellID) or (spellName and entry.name == spellName) then
        entry.count = entry.count - 1
        if entry.count <= 0 then plan[key] = nil end
        changed = true
      end
    end
    if next(plan) == nil then ns.db.plans[profName] = nil end
  end
  if changed then ns.Refresh() end
end

---------------------------------------------------------------------------
-- Event
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")

local REFRESH_EVENTS = {
  "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED",
  "SKILL_LINES_CHANGED", "BAG_UPDATE_DELAYED", "ITEM_DATA_LOAD_RESULT",
  "GET_ITEM_INFO_RECEIVED", "BANKFRAME_OPENED",
}

ev:SetScript("OnEvent", function(self, event, ...)
  if event == "ADDON_LOADED" then
    if ... ~= ADDON then return end
    CraftLevelerDB = CraftLevelerDB or {}
    ns.db = CraftLevelerDB
    ApplyDefaults(ns.db, DEFAULTS)
    ns.UI.Create()
    ns.Merchant.Init()
    ns.SafeRegister(self, "TRADE_SKILL_SHOW")
    ns.SafeRegister(self, "TRADE_SKILL_CLOSE")
    ns.SafeRegister(self, "UNIT_SPELLCAST_SUCCEEDED")
    for _, e in ipairs(REFRESH_EVENTS) do ns.SafeRegister(self, e) end
    self:UnregisterEvent("ADDON_LOADED")
  elseif event == "TRADE_SKILL_SHOW" then
    if ns.db.autoShow then ns.UI.Show(true) end
    ns.Refresh()
  elseif event == "TRADE_SKILL_CLOSE" then
    ns.current.prof = nil
    ns.current.ranked = {}
    ns.UI.OnTradeSkillClosed()
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    local unit, _, spellID = ...
    if unit == "player" then OnCraftSucceeded(spellID) end
  else
    if ns.UI.IsShown() then ns.Refresh() end
  end
end)

---------------------------------------------------------------------------
-- Slash
---------------------------------------------------------------------------
SLASH_CRAFTLEVELER1 = "/cl"
SLASH_CRAFTLEVELER2 = "/craftleveler"
SlashCmdList.CRAFTLEVELER = function(msg)
  local cmd, arg = (msg or ""):lower():match("^(%S*)%s*(.-)$")
  if cmd == "" or cmd == "show" then
    ns.UI.Show(false)
    ns.Refresh()
  elseif cmd == "hide" then
    ns.UI.Hide()
  elseif cmd == "batch" then
    local n = tonumber(arg)
    if n and n >= 1 and n <= 200 then
      ns.db.batch = math.floor(n)
      ns.Print("Batchstorlek: " .. ns.db.batch)
      ns.UI.Update()
    else
      ns.Print("Använd: /cl batch 5")
    end
  elseif cmd == "green" then
    ns.db.includeGreen = not ns.db.includeGreen
    ns.Print("Visa gröna recept: " .. (ns.db.includeGreen and "på" or "av"))
    ns.Refresh()
  elseif cmd == "auto" then
    ns.db.autoShow = not ns.db.autoShow
    ns.Print("Öppna automatiskt: " .. (ns.db.autoShow and "på" or "av"))
  elseif cmd == "list" then
    local list = ns.ShoppingList()
    if #list == 0 then ns.Print("Planen är tom.") return end
    ns.Print("Inköpslista (saknas / behövs, har):")
    for _, it in ipairs(list) do
      DEFAULT_CHAT_FRAME:AddMessage(("  %s: %d saknas (%d behövs, har %d)"):format(it.name, it.missing, it.need, it.have))
    end
  elseif cmd == "clear" then
    ns.ClearPlan(nil)
    ns.Print("Planen rensad.")
  elseif cmd == "reset" then
    ns.db.pos = nil
    ns.UI.ResetPosition()
    ns.Print("Position återställd.")
  else
    ns.Print("Kommandon: /cl (visa), /cl hide, /cl batch N, /cl green, /cl auto, /cl list, /cl clear, /cl reset")
  end
end
