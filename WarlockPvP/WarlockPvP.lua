-- WarlockPvP: rådgivare för DoTs och Fear i World PvP.
--
-- VIKTIGT: Addonen kastar aldrig någon spell. Den visar bara.
--
-- WoW Forever kör samma addon-regler som Midnight: i strid är mycket data om
-- fiender "secret values" (hälsa, ofta auror och GUID) och combat log når inte
-- addons. Därför har addonen två lägen:
--   * Exakt:      auror på målet går att läsa -> riktiga DoT-tider.
--   * Uppskattat: auror är låsta -> tider räknas från dina egna lyckade kast
--                 (UNIT_SPELLCAST_SUCCEEDED) och spellens standardlängd.
-- Kör /wpvp diag i spelet för att se vad klienten tillåter.
local ADDON, ns = ...

local PREFIX = "|cff9482c9WarlockPvP|r: "
local function Print(msg) DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. tostring(msg)) end
local function IsSecret(v) return issecretvalue ~= nil and issecretvalue(v) or false end

---------------------------------------------------------------------------
-- Spells. id = Classic-bas-ID (namnet hämtas från klienten), aliases = engelska
-- reservnamn. dur = standardlängd i sekunder (används bara i uppskattat läge).
---------------------------------------------------------------------------
local SPELLS = {
  corruption = { id = 172,   dur = 18, kind = "dot", aliases = { "Corruption" } },
  agony      = { id = 980,   dur = 24, kind = "dot", aliases = { "Bane of Agony", "Curse of Agony" } },
  immolate   = { id = 348,   dur = 15, kind = "dot", aliases = { "Immolate" } },
  siphon     = { id = 18265, dur = 30, kind = "dot", aliases = { "Siphon Life" } },
  fear       = { id = 5782,  kind = "cc",  aliases = { "Fear" } },
  coil       = { id = 6789,  kind = "cd",  aliases = { "Death Coil" } },
  howl       = { id = 5484,  kind = "cd",  aliases = { "Howl of Terror" } },
  shadowbolt = { id = 686,   kind = "filler", aliases = { "Shadow Bolt" } },
  drain      = { id = 689,   kind = "filler", aliases = { "Drain Life" } },
}
local DOT_ORDER = { "corruption", "agony", "immolate", "siphon" }
local CD_ORDER = { "coil", "howl" }

local DEFAULTS = {
  prio = { "corruption", "agony", "fear", "siphon", "immolate", "shadowbolt" },
  suggestFear = true,
  fearDuration = 10,  -- uppskattad Fear-längd på spelare vid full DR (sekunder)
  drReset = 18,       -- sekunder efter att Fear tagit slut innan DR nollställs
  sound = true,
  locked = false,
  onlyHostile = true,
  pos = nil,
}

local db
local nameToKey = {}  -- lowercase namn -> key
local known = {}      -- key -> bool
local spellName = {}  -- key -> visningsnamn

-- Per mål: { dots = { key = expiresAt }, fearEnd = t, drStage = n, drResetAt = t }
local targets = {}
local exactMode = false
local warnedFear = false

---------------------------------------------------------------------------
-- Hjälp
---------------------------------------------------------------------------
local function GetName(id)
  if C_Spell and C_Spell.GetSpellName then
    local ok, n = pcall(C_Spell.GetSpellName, id)
    if ok and n and not IsSecret(n) then return n end
  end
  return nil
end

local function GetIcon(key)
  local s = SPELLS[key]
  if C_Spell and C_Spell.GetSpellTexture then
    local ok, t = pcall(C_Spell.GetSpellTexture, spellName[key] or s.id)
    if ok and t then return t end
    ok, t = pcall(C_Spell.GetSpellTexture, s.id)
    if ok and t then return t end
  end
  return 134400
end

local function Knows(key)
  local s = SPELLS[key]
  if IsPlayerSpell then
    local ok, k = pcall(IsPlayerSpell, s.id)
    if ok and k then return true end
  end
  if C_Spell and C_Spell.GetSpellInfo then
    for _, alias in ipairs(s.aliases) do
      local ok, info = pcall(C_Spell.GetSpellInfo, alias)
      if ok and info then
        spellName[key] = info.name or alias
        return true
      end
    end
  end
  return false
end

local function BuildSpellData()
  nameToKey = {}
  for key, s in pairs(SPELLS) do
    local n = GetName(s.id)
    spellName[key] = n or s.aliases[1]
    if n then nameToKey[n:lower()] = key end
    for _, alias in ipairs(s.aliases) do nameToKey[alias:lower()] = key end
    known[key] = Knows(key)
    if spellName[key] then nameToKey[spellName[key]:lower()] = key end
  end
end

local function KeyFromName(name)
  if not name or IsSecret(name) then return nil end
  return nameToKey[name:lower()]
end

local function TargetKey()
  local ok, guid = pcall(UnitGUID, "target")
  if ok and guid and not IsSecret(guid) then return guid end
  return "current"
end

local function State(create)
  local key = TargetKey()
  local st = targets[key]
  if not st and create then
    st = { dots = {} }
    targets[key] = st
  end
  return st
end

local function Remaining(t)
  if not t then return 0 end
  local r = t - GetTime()
  return r > 0 and r or 0
end

---------------------------------------------------------------------------
-- Fear diminishing returns
---------------------------------------------------------------------------
local DR_LABEL = { [0] = "|cff40ff40full|r", [1] = "|cffffff00½|r", [2] = "|cffff8040¼|r", [3] = "|cffff2020IMMUN|r" }
local DR_MULT = { [0] = 1, [1] = 0.5, [2] = 0.25, [3] = 0 }

local function DRStage(st)
  if not st or not st.drStage then return 0 end
  if st.drResetAt and GetTime() > st.drResetAt then
    st.drStage = 0
    return 0
  end
  return math.min(st.drStage, 3)
end

local function OnFearCast()
  local st = State(true)
  local stage = DRStage(st)
  local dur = db.fearDuration * (DR_MULT[stage] or 0)
  st.fearEnd = GetTime() + dur
  st.drStage = stage + 1
  st.drResetAt = st.fearEnd + db.drReset
  warnedFear = false
end

---------------------------------------------------------------------------
-- Aura-läsning (exakt läge när klienten tillåter)
---------------------------------------------------------------------------
-- Returnerar { key = expirationTime } eller nil om auror inte går att läsa.
local function ScanAuras()
  if not C_UnitAuras or not C_UnitAuras.GetAuraDataByIndex then return nil end
  local result = {}
  for i = 1, 40 do
    local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HARMFUL|PLAYER")
    if not ok then return nil end
    if not aura then break end
    if IsSecret(aura.name) or IsSecret(aura.expirationTime) then return nil end
    local key = KeyFromName(aura.name)
    if key then result[key] = aura.expirationTime or 0 end
  end
  return result
end

local function SyncFromAuras()
  local ok, exists = pcall(UnitExists, "target")
  if not ok or IsSecret(exists) or not exists then return end
  local auras = ScanAuras()
  exactMode = auras ~= nil
  if not auras then return end
  local st = State(true)
  for _, key in ipairs(DOT_ORDER) do
    local exp = auras[key]
    st.dots[key] = (exp and exp > 0) and exp or nil
  end
  if auras.fear and auras.fear > 0 then
    st.fearEnd = auras.fear
  elseif st.fearEnd and st.fearEnd > GetTime() then
    st.fearEnd = GetTime() -- Fear bröts
  end
end

---------------------------------------------------------------------------
-- Egna kast (fungerar även när auror är låsta)
---------------------------------------------------------------------------
local function OnSpellSucceeded(spellID)
  if spellID == nil or IsSecret(spellID) then return end
  local key = KeyFromName(GetName(spellID))
  if not key then return end
  local s = SPELLS[key]
  if s.kind == "dot" then
    local st = State(true)
    st.dots[key] = GetTime() + s.dur
  elseif key == "fear" then
    OnFearCast()
  end
  C_Timer.After(0.3, SyncFromAuras)
end

---------------------------------------------------------------------------
-- Cooldowns
---------------------------------------------------------------------------
-- Returnerar true/false, eller nil om det inte går att avgöra (secret).
local function CooldownReady(key)
  if not C_Spell or not C_Spell.GetSpellCooldown then return nil end
  local ok, info = pcall(C_Spell.GetSpellCooldown, spellName[key] or SPELLS[key].id)
  if not ok or not info then return nil end
  if IsSecret(info.startTime) or IsSecret(info.duration) then return nil end
  if info.duration == 0 or info.duration <= 1.5 then return true end -- GCD räknas som redo
  return (info.startTime + info.duration - GetTime()) <= 0
end

---------------------------------------------------------------------------
-- Rådgivning
---------------------------------------------------------------------------
local function Suggest()
  local st = State(false)
  for _, key in ipairs(db.prio) do
    local s = SPELLS[key]
    if s and known[key] then
      if key == "fear" then
        local fearLeft = Remaining(st and st.fearEnd)
        if db.suggestFear and DRStage(st) < 3 and fearLeft <= 0 then return key end
      elseif s.kind == "dot" then
        if Remaining(st and st.dots[key]) < 1.5 then return key end
      elseif s.kind == "cd" then
        if CooldownReady(key) == true then return key end
      else
        return key
      end
    end
  end
  return nil
end

---------------------------------------------------------------------------
-- UI
---------------------------------------------------------------------------
local frame, nextIcon, nextText, drText, modeText, warnText
local icons = {}

local function MakeIcon(parent, size)
  local b = CreateFrame("Frame", nil, parent)
  b:SetSize(size, size)
  b.tex = b:CreateTexture(nil, "ARTWORK")
  b.tex:SetAllPoints()
  b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.border = b:CreateTexture(nil, "BACKGROUND")
  b.border:SetPoint("TOPLEFT", -2, 2)
  b.border:SetPoint("BOTTOMRIGHT", 2, -2)
  b.border:SetColorTexture(0, 0, 0, 0.8)
  b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
  b.cd:SetAllPoints()
  b.cd:SetHideCountdownNumbers(true)
  b.text = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  b.text:SetPoint("BOTTOM", 0, -12)
  return b
end

local function SavePos()
  local point, _, relPoint, x, y = frame:GetPoint(1)
  db.pos = { point = point, relPoint = relPoint, x = x, y = y }
end

local function CreateUI()
  frame = CreateFrame("Frame", "WarlockPvPFrame", UIParent, "BackdropTemplate")
  frame:SetSize(300, 86)
  frame:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
  })
  frame:SetBackdropColor(0.06, 0.03, 0.1, 0.85)
  if db.pos then
    frame:SetPoint(db.pos.point, UIParent, db.pos.relPoint, db.pos.x, db.pos.y)
  else
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, -180)
  end
  frame:SetMovable(true)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(not db.locked)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function(self) if not db.locked then self:StartMoving() end end)
  frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() SavePos() end)

  nextIcon = MakeIcon(frame, 44)
  nextIcon:SetPoint("TOPLEFT", 10, -10)
  nextText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  nextText:SetPoint("TOP", nextIcon, "BOTTOM", 0, -3)
  nextText:SetText("Nästa")

  local x = 64
  for _, key in ipairs(DOT_ORDER) do
    local ic = MakeIcon(frame, 28)
    ic:SetPoint("TOPLEFT", x, -10)
    ic.key = key
    icons[key] = ic
    x = x + 34
  end
  for _, key in ipairs(CD_ORDER) do
    local ic = MakeIcon(frame, 28)
    ic:SetPoint("TOPLEFT", x, -10)
    ic.key = key
    icons[key] = ic
    x = x + 34
  end

  drText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  drText:SetPoint("TOPLEFT", 64, -56)
  drText:SetJustifyH("LEFT")

  modeText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  modeText:SetPoint("BOTTOMRIGHT", -8, 6)

  warnText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  warnText:SetPoint("BOTTOM", frame, "TOP", 0, 4)
  warnText:SetTextColor(1, 0.3, 0.3)
  warnText:Hide()
end

local function ShouldShow()
  local ok, exists = pcall(UnitExists, "target")
  if not ok or IsSecret(exists) then return true end
  if not exists then return false end
  if not db.onlyHostile then return true end
  local ok2, attack = pcall(UnitCanAttack, "player", "target")
  if ok2 and not IsSecret(attack) then
    if not attack then return false end
  end
  local ok3, isPlayer = pcall(UnitIsPlayer, "target")
  if ok3 and not IsSecret(isPlayer) then return isPlayer end
  return true
end

local function FormatTime(t)
  if t >= 10 then return ("%d"):format(t) end
  return ("%.1f"):format(t)
end

local function UpdateUI()
  if not ShouldShow() then frame:Hide() return end
  frame:Show()
  local st = State(false)
  local now = GetTime()

  for _, key in ipairs(DOT_ORDER) do
    local ic = icons[key]
    if known[key] then
      ic:Show()
      ic.tex:SetTexture(GetIcon(key))
      local left = Remaining(st and st.dots[key])
      if left > 0 then
        ic.tex:SetDesaturated(false)
        ic.border:SetColorTexture(0.1, 0.8, 0.1, 0.9)
        ic.text:SetText(FormatTime(left))
      else
        ic.tex:SetDesaturated(true)
        ic.border:SetColorTexture(0.8, 0.1, 0.1, 0.9)
        ic.text:SetText("")
      end
    else
      ic:Hide()
    end
  end

  for _, key in ipairs(CD_ORDER) do
    local ic = icons[key]
    if known[key] then
      ic:Show()
      ic.tex:SetTexture(GetIcon(key))
      ic.border:SetColorTexture(0, 0, 0, 0.8)
      ic.text:SetText("")
      if C_Spell and C_Spell.GetSpellCooldown then
        local ok, info = pcall(C_Spell.GetSpellCooldown, spellName[key] or SPELLS[key].id)
        if ok and info then
          -- SetCooldown tar emot även secret values, så svepet visas ändå.
          pcall(ic.cd.SetCooldown, ic.cd, info.startTime, info.duration)
        end
      end
    else
      ic:Hide()
    end
  end

  local key = Suggest()
  if key then
    nextIcon.tex:SetTexture(GetIcon(key))
    nextIcon:Show()
    nextText:SetText(spellName[key] or key)
  else
    nextIcon:Hide()
    nextText:SetText("")
  end

  local stage = DRStage(st)
  local fearLeft = Remaining(st and st.fearEnd)
  local line = "Nästa Fear: " .. DR_LABEL[stage]
  if st and st.drResetAt and stage > 0 then
    line = line .. ("  (nollställs ~%ds)"):format(math.max(0, math.floor(st.drResetAt - now)))
  end
  if fearLeft > 0 then
    line = line .. ("\n|cffb080ffFear aktiv: %ss|r"):format(FormatTime(fearLeft))
  end
  drText:SetText(line)

  if fearLeft > 0 and fearLeft <= 2 then
    warnText:SetText("Fear slutar!")
    warnText:Show()
    if not warnedFear then
      warnedFear = true
      if db.sound then
        local snd = (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959
        pcall(PlaySound, snd, "Master")
      end
    end
  else
    warnText:Hide()
  end

  modeText:SetText(exactMode and "exakt" or "uppskattat")
end

---------------------------------------------------------------------------
-- Event
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")

local elapsed = 0
local function OnUpdate(_, dt)
  elapsed = elapsed + dt
  if elapsed < 0.1 then return end
  elapsed = 0
  UpdateUI()
end

ev:SetScript("OnEvent", function(self, event, ...)
  if event == "ADDON_LOADED" then
    if ... ~= ADDON then return end
    WarlockPvPDB = WarlockPvPDB or {}
    db = WarlockPvPDB
    for k, v in pairs(DEFAULTS) do
      if db[k] == nil then db[k] = v end
    end
  elseif event == "PLAYER_LOGIN" then
    local _, class = UnitClass("player")
    if class ~= "WARLOCK" then return end
    BuildSpellData()
    CreateUI()
    frame:SetScript("OnUpdate", OnUpdate)
    self:RegisterEvent("PLAYER_TARGET_CHANGED")
    self:RegisterEvent("SPELLS_CHANGED")
    self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    self:RegisterUnitEvent("UNIT_AURA", "target")
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    local _, _, spellID = ...
    OnSpellSucceeded(spellID)
  elseif event == "UNIT_AURA" then
    SyncFromAuras()
  elseif event == "PLAYER_TARGET_CHANGED" then
    -- Utan läsbar GUID vet vi inte vem det nya målet är: börja om.
    if TargetKey() == "current" then targets.current = nil end
    warnedFear = false
    SyncFromAuras()
  elseif event == "SPELLS_CHANGED" then
    BuildSpellData()
  end
end)

-- Rensa gamla mål ibland så att tabellen inte växer.
C_Timer.NewTicker(60, function()
  local now = GetTime()
  for k, st in pairs(targets) do
    local newest = st.drResetAt or 0
    for _, t in pairs(st.dots) do if t > newest then newest = t end end
    if newest < now - 60 then targets[k] = nil end
  end
end)

---------------------------------------------------------------------------
-- Slash
---------------------------------------------------------------------------
SLASH_WARLOCKPVP1 = "/wpvp"
SlashCmdList.WARLOCKPVP = function(msg)
  if not db then return end
  local cmd, arg = (msg or ""):match("^(%S*)%s*(.-)$")
  cmd = (cmd or ""):lower()
  if cmd == "lock" then
    db.locked = not db.locked
    if frame then frame:EnableMouse(not db.locked) end
    Print(db.locked and "Låst." or "Upplåst, dra för att flytta.")
  elseif cmd == "prio" then
    if arg == "" then
      Print("Prioritet: " .. table.concat(db.prio, " > "))
      Print("Ändra: /wpvp prio corruption agony fear immolate shadowbolt")
      Print("Nycklar: corruption agony immolate siphon fear coil howl shadowbolt drain")
      return
    end
    local list = {}
    for word in arg:lower():gmatch("%S+") do
      if SPELLS[word] then table.insert(list, word) else Print("Okänd: " .. word) end
    end
    if #list > 0 then
      db.prio = list
      Print("Prioritet: " .. table.concat(db.prio, " > "))
    end
  elseif cmd == "fear" then
    db.suggestFear = not db.suggestFear
    Print("Föreslå Fear: " .. (db.suggestFear and "på" or "av"))
  elseif cmd == "feardur" then
    local n = tonumber(arg)
    if n and n > 0 and n <= 30 then db.fearDuration = n Print("Fear-längd (uppskattning): " .. n .. "s") end
  elseif cmd == "sound" then
    db.sound = not db.sound
    Print("Ljud vid Fear-slut: " .. (db.sound and "på" or "av"))
  elseif cmd == "all" then
    db.onlyHostile = not db.onlyHostile
    Print("Visa för alla mål: " .. (db.onlyHostile and "av (bara fientliga spelare)" or "på"))
  elseif cmd == "diag" then
    Print("Diagnos:")
    local ok, guid = pcall(UnitGUID, "target")
    Print("  Mål-GUID läsbart: " .. tostring(ok and guid ~= nil and not IsSecret(guid)))
    Print("  Auror läsbara: " .. tostring(ScanAuras() ~= nil) .. " (testa i och utanför strid)")
    Print("  combat log-API: " .. tostring(CombatLogGetCurrentEventInfo ~= nil))
    local names = {}
    for key in pairs(SPELLS) do
      if known[key] then table.insert(names, spellName[key] or key) end
    end
    table.sort(names)
    Print("  Kända spells: " .. (#names > 0 and table.concat(names, ", ") or "inga"))
  elseif cmd == "reset" then
    db.pos = nil
    if frame then frame:ClearAllPoints() frame:SetPoint("CENTER", UIParent, "CENTER", 0, -180) end
  else
    Print("/wpvp lock, /wpvp prio [...], /wpvp fear, /wpvp feardur N, /wpvp sound, /wpvp all, /wpvp diag, /wpvp reset")
  end
end
