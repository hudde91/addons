# Noter för Claude Code

Det här repot innehåller WoW-addons för **WoW Forever** (Blizzards Classic-baserade spel från nov 2026).
Användaren spelar en Alliance Warlock på en PvP-server och skriver på svenska.

## Klient och API

- `## Interface: 16001`. Mapp: `World of Warcraft\_forever_\Interface\AddOns\<Namn>\`. Mappnamn = .toc-namn.
- Forever använder **Mainline-API:t** (delar det mesta med retail 12.1.5), *inte* Classic Era. En Classic-addon laddar inte.
- Lua 5.1: inga `goto`, `//`, bitoperatorer. Inga `io`/`os`/`require`.
- Gamla globaler saknas: `GetSpellInfo`, `GetItemInfo`, `GetSpellBookItemName`, `GetTalentInfo`, `GetNumSkillLines`. Använd `C_Spell.*`, `C_Item.*`, `C_Container.*`, `C_TradeSkillUI.*`.
- `C_Item.GetItemInfo` / `C_Spell.GetSpellInfo` kan returnera nil tills datan är cachad: `C_Item.RequestLoadItemDataByID` + `ITEM_DATA_LOAD_RESULT`.
- SavedVariables: initiera i `ADDON_LOADED`, aldrig på filnivå.

## Midnight-restriktioner (aktiva i Forever)

- **Secret values** i strid: fienders hälsa, namn, GUID och ofta auror. Kolla med `issecretvalue(v)` innan jämförelse/aritmetik. Secret values får skickas vidare till widget-setters (`StatusBar:SetValue`, `Cooldown:SetCooldown`).
- `COMBAT_LOG_EVENT_UNFILTERED` når inte addons. Bygg inga combat-log-parsers.
- Protected functions (kasta spells, ändra secure frames) endast via `SecureActionButtonTemplate` + riktigt klick, och bara utanför `InCombatLockdown()`. `PLAYER_REGEN_DISABLED` är sista chansen att ändra secure state.
- **Automatisera aldrig spell-kast eller rotationer.** Rådgivning och makron (en spell per tryck) är OK.
- Registrera event via `pcall(frame.RegisterEvent, ...)` om du är osäker på att eventet finns.

## Struktur

- `CraftLeveler/` – yrkesrådgivare: `Backend.lua` (C_TradeSkillUI + Classic-fallback), `Core.lua` (DB, plan, slash), `UI.lua`, `Merchant.lua`.
- `GatherTools/` – `Fishing.lua` (dubbelklick via override-binding till secure button), `Disenchant.lua` (secure macro-knapp).
- `WarlockPvP/` – DoT/Fear-DR-rådgivare med presets (`destro` standard, användaren spelar Destruction i PvP; `affli`) med exakt läge (läsbara auror) och uppskattat läge (egna `UNIT_SPELLCAST_SUCCEEDED`). `MACROS.md` med makron.
- `install.ps1` – junctions in i AddOns på Windows. `scripts/build.sh` – zippar till `dist/`.

## Arbetssätt

- Ingen Lua-tolk i spelet för tester här: be användaren testa med `/reload` och BugSack, och be om `/wpvp diag`-utdata när något i strid inte fungerar.
- Bumpa `## Version:` i .toc när en addon ändras.
- All text som spelaren ser är på svenska.
