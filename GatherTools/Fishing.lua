-- GatherTools: dubbelklicka med höger musknapp i världen för att kasta Fishing.
--
-- Hur det håller sig inom reglerna: själva kastet görs av en SecureActionButton.
-- Vid ditt andra högerklick (mouse down) sätter vi en tillfällig override-binding
-- på BUTTON2 som pekar på knappen, så att ditt eget släpp (mouse up) klickar den.
-- Allt detta görs bara utanför strid, och bindningen tas bort direkt efteråt.
local ADDON, ns = ...

local F = {}
ns.Fishing = F

local DOUBLE_CLICK = 0.4
local FISHING_IDS = { 131474, 7620, 7731, 7732, 18248 }

local owner = CreateFrame("Frame", "GatherToolsFishOwner", UIParent)
local button
local lastClick = 0
local armed = false
local active = false

local function PoleEquipped()
  local id = GetInventoryItemID("player", 16)
  if not id or not C_Item or not C_Item.GetItemInfoInstant then return false end
  local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(id)
  local pole = (Enum and Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Fishingpole) or 20
  return classID == 2 and subclassID == pole
end

local function FishingSpellName()
  for _, id in ipairs(FISHING_IDS) do
    if ns.KnowsSpell(id) then return ns.SpellName(id, "Fishing") end
  end
  return ns.SpellName(7620, "Fishing")
end

local function Disarm()
  armed = false
  ns.OutOfCombat(function() ClearOverrideBindings(owner) end)
end

---------------------------------------------------------------------------
-- Ljud (valfritt): höj effekter, sänk musik/ambience medan fiskeläget är aktivt
---------------------------------------------------------------------------
local function GetCVarSafe(name)
  if C_CVar and C_CVar.GetCVar then return C_CVar.GetCVar(name) end
  return GetCVar and GetCVar(name)
end
local function SetCVarSafe(name, value)
  if C_CVar and C_CVar.SetCVar then C_CVar.SetCVar(name, value) elseif SetCVar then SetCVar(name, value) end
end

local SOUND_CVARS = {
  Sound_SFXVolume = "1.0",
  Sound_MusicVolume = "0",
  Sound_AmbienceVolume = "0",
}

local function EnableLoud()
  local f = ns.db.fishing
  if f.savedCVars then return end
  f.savedCVars = {}
  for name, value in pairs(SOUND_CVARS) do
    f.savedCVars[name] = GetCVarSafe(name)
    SetCVarSafe(name, value)
  end
end

local function RestoreSound()
  local f = ns.db.fishing
  if not f.savedCVars then return end
  for name, value in pairs(f.savedCVars) do
    if value ~= nil then SetCVarSafe(name, value) end
  end
  f.savedCVars = nil
end

---------------------------------------------------------------------------
-- Tillstånd
---------------------------------------------------------------------------
function F.IsActive()
  local f = ns.db.fishing
  if not f.enabled then return false end
  return f.manual or (f.autoWithPole and PoleEquipped())
end

function F.UpdateState()
  local nowActive = F.IsActive()
  if nowActive and ns.db.fishing.loud then EnableLoud() else RestoreSound() end
  if nowActive ~= active then
    active = nowActive
    if not active then Disarm() end
  end
  ns.OutOfCombat(function()
    if button then button:SetAttribute("spell", FishingSpellName()) end
  end)
end

local function OnWorldMouseDown(_, mouseButton)
  if mouseButton ~= "RightButton" then return end
  if not active or InCombatLockdown() then return end
  if IsMounted and IsMounted() then return end
  local now = GetTime()
  if now - lastClick < DOUBLE_CLICK then
    lastClick = 0
    armed = true
    SetOverrideBindingClick(owner, true, "BUTTON2", "GatherToolsFishButton")
    -- Säkerhetsnät: släpp bindningen om klicket aldrig kom fram.
    C_Timer.After(1.0, function() if armed then Disarm() end end)
  else
    lastClick = now
  end
end

function F.Init()
  button = CreateFrame("Button", "GatherToolsFishButton", UIParent, "SecureActionButtonTemplate")
  button:SetSize(1, 1)
  button:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -50, 50)
  button:EnableMouse(false)
  if ns.db.fishing.clickDown then
    button:RegisterForClicks("AnyDown")
  else
    button:RegisterForClicks("AnyUp")
  end
  button:SetAttribute("type", "spell")
  button:SetAttribute("spell", FishingSpellName())
  button:SetScript("PostClick", function() Disarm() end)
  button:Show()

  WorldFrame:HookScript("OnMouseDown", OnWorldMouseDown)

  local ev = CreateFrame("Frame")
  ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
  ev:RegisterEvent("PLAYER_REGEN_DISABLED")
  ev:RegisterEvent("PLAYER_REGEN_ENABLED")
  ev:RegisterEvent("SPELLS_CHANGED")
  ev:RegisterEvent("PLAYER_LOGOUT")
  ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
      -- Strid börjar: släpp bindningen innan lockdown.
      armed = false
      ClearOverrideBindings(owner)
    elseif event == "PLAYER_LOGOUT" then
      RestoreSound()
    else
      F.UpdateState()
    end
  end)

  -- Återställ ljud om spelet kraschade med fiskeläget på.
  if not F.IsActive() then RestoreSound() end
  F.UpdateState()
end
