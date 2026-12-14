-- CraftLeveler: läser recept från det öppna yrkesfönstret.
-- Två backends: modern (C_TradeSkillUI, som Forever bör använda) och
-- en Classic-fallback (GetTradeSkillInfo) om den moderna saknas.
local ADDON, ns = ...

local B = {}
ns.Backend = B

local function ModernDiffName(v)
  local E = Enum and Enum.TradeskillRelativeDifficulty
  if E then
    if v == E.Optimal then return "optimal" end
    if v == E.Medium then return "medium" end
    if v == E.Easy then return "easy" end
    if v == E.Trivial then return "trivial" end
  end
  local map = { [0] = "optimal", [1] = "medium", [2] = "easy", [3] = "trivial" }
  return map[v] or "trivial"
end

function B.IsModern()
  return C_TradeSkillUI ~= nil
    and C_TradeSkillUI.GetAllRecipeIDs ~= nil
    and C_TradeSkillUI.GetRecipeInfo ~= nil
end

function B.IsClassic()
  return GetNumTradeSkills ~= nil and GetTradeSkillInfo ~= nil
end

-- Är fönstret någon annans länkade yrke? Då ska vi inte räkna.
function B.IsForeign()
  if C_TradeSkillUI then
    if C_TradeSkillUI.IsTradeSkillLinked and C_TradeSkillUI.IsTradeSkillLinked() then return true end
    if C_TradeSkillUI.IsTradeSkillGuild and C_TradeSkillUI.IsTradeSkillGuild() then return true end
    if C_TradeSkillUI.IsNPCCrafting and C_TradeSkillUI.IsNPCCrafting() then return true end
  end
  return false
end

-- Returnerar { name, rank, max } eller nil.
function B.GetProfession()
  if B.IsModern() then
    local info
    if C_TradeSkillUI.GetChildProfessionInfo then
      local ok, r = pcall(C_TradeSkillUI.GetChildProfessionInfo)
      if ok then info = r end
    end
    if (not info or not info.professionName or info.professionName == "") and C_TradeSkillUI.GetBaseProfessionInfo then
      local ok, r = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
      if ok then info = r end
    end
    if info and info.professionName and info.professionName ~= "" then
      return {
        name = info.parentProfessionName or info.professionName,
        rank = info.skillLevel or 0,
        max = info.maxSkillLevel or 0,
      }
    end
  end
  if GetTradeSkillLine then
    local name, rank, max = GetTradeSkillLine()
    if name and name ~= "UNKNOWN" then
      return { name = name, rank = rank or 0, max = max or 0 }
    end
  end
  return nil
end

local function ModernReagents(recipeID)
  local out = {}
  if not C_TradeSkillUI.GetRecipeSchematic then return out end
  local ok, schem = pcall(C_TradeSkillUI.GetRecipeSchematic, recipeID, false)
  if not ok or not schem or not schem.reagentSlotSchematics then return out end
  local basicType = Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic
  for _, slot in ipairs(schem.reagentSlotSchematics) do
    local isBasic = (basicType == nil) or (slot.reagentType == basicType)
    local required = (slot.required == nil) or slot.required
    if isBasic and required and slot.reagents and slot.reagents[1] and slot.reagents[1].itemID then
      table.insert(out, { itemID = slot.reagents[1].itemID, need = slot.quantityRequired or 1 })
    end
  end
  return out
end

local function ModernRecipes()
  local list = {}
  local ok, ids = pcall(C_TradeSkillUI.GetAllRecipeIDs)
  if not ok or type(ids) ~= "table" then return list end
  for _, recipeID in ipairs(ids) do
    local ok2, info = pcall(C_TradeSkillUI.GetRecipeInfo, recipeID)
    if ok2 and info and info.learned and not info.isRecraft and not info.isDummyRecipe then
      local id = recipeID
      table.insert(list, {
        key = tostring(id),
        name = info.name or ("recept " .. id),
        icon = info.icon,
        diff = ModernDiffName(info.relativeDifficulty),
        numAvailable = info.numAvailable or 0,
        reagents = ModernReagents(id),
        craft = function(count)
          if C_TradeSkillUI.CraftRecipe then C_TradeSkillUI.CraftRecipe(id, count) end
        end,
      })
    end
  end
  return list
end

local function ClassicRecipes()
  local list = {}
  local n = GetNumTradeSkills() or 0
  for i = 1, n do
    local name, kind, numAvail = GetTradeSkillInfo(i)
    if name and kind and kind ~= "header" and kind ~= "subheader" then
      local reagents = {}
      local nr = GetTradeSkillNumReagents and GetTradeSkillNumReagents(i) or 0
      for r = 1, nr do
        local _, _, need = GetTradeSkillReagentInfo(i, r)
        local link = GetTradeSkillReagentItemLink and GetTradeSkillReagentItemLink(i, r)
        local itemID = ns.ItemIDFromLink(link)
        if itemID then table.insert(reagents, { itemID = itemID, need = need or 1 }) end
      end
      local index = i
      table.insert(list, {
        key = name,
        name = name,
        icon = GetTradeSkillIcon and GetTradeSkillIcon(i),
        diff = ns.DIFF_RANK[kind] and kind or "trivial",
        numAvailable = numAvail or 0,
        reagents = reagents,
        craft = function(count) DoTradeSkill(index, count) end,
      })
    end
  end
  return list
end

function B.GetRecipes()
  if B.IsForeign() then return {} end
  if B.IsModern() then return ModernRecipes() end
  if B.IsClassic() then return ClassicRecipes() end
  return {}
end

-- Sortering: 1) orange/gul som går att göra nu, 2) orange/gul som saknar
-- material, 3) gröna. Inom varje grupp: orange före gul, minst saknat först.
local function Tier(rec)
  local skillUp = rec.diff == "optimal" or rec.diff == "medium"
  if skillUp and rec.numAvailable > 0 then return 1 end
  if skillUp then return 2 end
  if rec.diff == "easy" then return 3 end
  return 4
end

function B.Rank(recipes, includeGreen)
  local out = {}
  for _, rec in ipairs(recipes) do
    local t = Tier(rec)
    if t <= 2 or (includeGreen and t == 3) then
      local missing = 0
      for _, rg in ipairs(rec.reagents) do
        if ns.CountItem(rg.itemID) < rg.need then missing = missing + 1 end
      end
      rec.missing = missing
      rec.tier = t
      table.insert(out, rec)
    end
  end
  table.sort(out, function(a, b)
    if a.tier ~= b.tier then return a.tier < b.tier end
    local da, db = ns.DIFF_RANK[a.diff] or 0, ns.DIFF_RANK[b.diff] or 0
    if da ~= db then return da > db end
    if a.missing ~= b.missing then return a.missing < b.missing end
    return a.name < b.name
  end)
  return out
end
