-- GatherTools: databas, gemensamma hjälpfunktioner och slash-kommandon.
local ADDON, ns = ...

ns.PREFIX = "|cff66ff99GatherTools|r: "
function ns.Print(msg) DEFAULT_CHAT_FRAME:AddMessage(ns.PREFIX .. tostring(msg)) end

local DEFAULTS = {
  fishing = {
    enabled = true,      -- dubbelklick-fiske påslaget
    autoWithPole = true, -- aktivt automatiskt när ett fiskespö sitter i handen
    manual = false,      -- "fiskeläge" påslaget manuellt med /gt fish
    loud = false,        -- höj effektljud medan fiskeläget är aktivt
    clickDown = false,   -- registrera knappen för AnyDown (om AnyUp inte fungerar)
  },
  disenchant = {
    enabled = true,
    maxQuality = 3,      -- 2 = grön, 3 = blå, 4 = lila
    ignore = {},         -- [itemID] = true
    pos = nil,
  },
}

local function Merge(db, defaults)
  for k, v in pairs(defaults) do
    if type(v) == "table" then
      if type(db[k]) ~= "table" then db[k] = {} end
      Merge(db[k], v)
    elseif db[k] == nil then
      db[k] = v
    end
  end
end

-- Hämta lokaliserat spellnamn från ID, med reservnamn.
function ns.SpellName(id, fallback)
  if C_Spell and C_Spell.GetSpellName then
    local ok, name = pcall(C_Spell.GetSpellName, id)
    if ok and name then return name end
  end
  return fallback
end

function ns.KnowsSpell(id, name)
  if IsPlayerSpell then
    local ok, known = pcall(IsPlayerSpell, id)
    if ok and known then return true end
  end
  if C_SpellBook and C_SpellBook.IsSpellKnown then
    local ok, known = pcall(C_SpellBook.IsSpellKnown, id)
    if ok and known then return true end
  end
  if name and C_Spell and C_Spell.GetSpellInfo then
    local ok, info = pcall(C_Spell.GetSpellInfo, name)
    if ok and info then return true end
  end
  return false
end

-- Kör fn nu om vi inte är i strid, annars direkt efter striden.
local deferred = {}
local deferFrame = CreateFrame("Frame")
deferFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
deferFrame:SetScript("OnEvent", function()
  local list = deferred
  deferred = {}
  for _, fn in ipairs(list) do fn() end
end)

function ns.OutOfCombat(fn)
  if InCombatLockdown() then
    table.insert(deferred, fn)
  else
    fn()
  end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, event, arg)
  if event == "ADDON_LOADED" and arg == ADDON then
    GatherToolsDB = GatherToolsDB or {}
    ns.db = GatherToolsDB
    Merge(ns.db, DEFAULTS)
  elseif event == "PLAYER_LOGIN" then
    ns.Fishing.Init()
    ns.Disenchant.Init()
  end
end)

SLASH_GATHERTOOLS1 = "/gt"
SLASH_GATHERTOOLS2 = "/gathertools"
SlashCmdList.GATHERTOOLS = function(msg)
  local cmd, arg = (msg or ""):match("^(%S*)%s*(.-)$")
  cmd = (cmd or ""):lower()
  local f, d = ns.db.fishing, ns.db.disenchant
  if cmd == "fish" then
    f.manual = not f.manual
    ns.Print("Fiskeläge: " .. (f.manual and "PÅ (dubbelklicka höger musknapp)" or "av"))
    ns.Fishing.UpdateState()
  elseif cmd == "fishauto" then
    f.autoWithPole = not f.autoWithPole
    ns.Print("Automatiskt med fiskespö: " .. (f.autoWithPole and "på" or "av"))
    ns.Fishing.UpdateState()
  elseif cmd == "loud" then
    f.loud = not f.loud
    ns.Print("Högre effektljud vid fiske: " .. (f.loud and "på" or "av"))
    ns.Fishing.UpdateState()
  elseif cmd == "fishdown" then
    f.clickDown = not f.clickDown
    ns.Print("Fiskeknapp på AnyDown: " .. (f.clickDown and "på" or "av") .. ". Gör /reload.")
  elseif cmd == "de" then
    local sub, rest = arg:match("^(%S*)%s*(.-)$")
    sub = (sub or ""):lower()
    if sub == "ignore" then
      local id = tonumber(rest) or tonumber((rest or ""):match("item:(%d+)"))
      if id then
        d.ignore[id] = true
        ns.Print("Ignorerar item " .. id .. " för disenchant.")
        ns.Disenchant.Refresh()
      else
        ns.Print("Använd: /gt de ignore [shift-klicka item]")
      end
    elseif sub == "unignore" then
      d.ignore = {}
      ns.Print("Ignorelistan rensad.")
      ns.Disenchant.Refresh()
    elseif sub == "quality" then
      local q = tonumber(rest)
      if q and q >= 2 and q <= 4 then
        d.maxQuality = q
        ns.Print("Disenchantar upp till kvalitet " .. q .. " (2 grön, 3 blå, 4 lila).")
        ns.Disenchant.Refresh()
      else
        ns.Print("Använd: /gt de quality 2|3|4")
      end
    elseif sub == "list" then
      ns.Disenchant.PrintList()
    else
      d.enabled = not d.enabled
      ns.Print("Disenchant-knapp: " .. (d.enabled and "på" or "av"))
      ns.Disenchant.Refresh()
    end
  else
    ns.Print("Fiske: /gt fish, /gt fishauto, /gt loud, /gt fishdown")
    ns.Print("Disenchant: /gt de (av/på), /gt de list, /gt de ignore [item], /gt de unignore, /gt de quality 2|3|4")
  end
end
