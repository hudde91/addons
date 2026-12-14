# WoW Forever-addons

Tre addons för WoW Forever (Interface 16001), byggda för en Alliance Warlock på PvP-server.

| Addon | Gör | Kommando |
|---|---|---|
| **CraftLeveler** | Visar vilket recept som ger skill-up nu (Tailoring, Cooking, First Aid, Enchanting och andra yrken), räknar material och köper vendor-material | `/cl` |
| **GatherTools** | Dubbelklicka höger musknapp för att fiska. Knapp som disenchantar nästa gröna/blå item | `/gt` |
| **WarlockPvP** | Visar dina DoTs, Conflagrate/Shadowburn, Fear-DR och vilken spell som är bäst härnäst (Destruction som standard, `/wpvp preset affli` för Affliction). Kastar aldrig något själv | `/wpvp` |

Makron för PvP finns i [WarlockPvP/MACROS.md](WarlockPvP/MACROS.md).

## Installera (Windows)

WoW Forever läser addons från:

```
C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\
```

Varje addon ska ligga som en egen mapp direkt där, till exempel `AddOns\CraftLeveler\CraftLeveler.toc`.

### Alternativ A: git + installationsskript (rekommenderas)

Då räcker det med `git pull` för att uppdatera.

1. Installera [Git for Windows](https://git-scm.com/download/win) om du inte har det.
2. Klona repot till valfri plats (inte i AddOns-mappen):
   ```powershell
   cd $HOME\Documents
   git clone https://github.com/hudde91/addons.git wow-addons
   cd wow-addons
   ```
3. Kör installationsskriptet. Det skapar länkar (junctions) från AddOns-mappen till repot, så att ändringar syns direkt:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install.ps1
   ```
   Om WoW ligger någon annanstans:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install.ps1 -WowPath "D:\Games\World of Warcraft"
   ```
4. **Uppdatera senare:** `git pull` i mappen, sedan `/reload` i spelet.

### Alternativ B: kopiera manuellt

1. Ladda ner repot som zip från GitHub (Code → Download ZIP) och packa upp.
2. Kopiera mapparna `CraftLeveler`, `GatherTools` och `WarlockPvP` till `_forever_\Interface\AddOns\`.

### Aktivera i spelet

Klicka **AddOns** på karaktärsvalsskärmen och kryssa i de tre. Är de gråa: kryssa i "Load out of date AddOns" (Interface-numret har ändrats efter en patch) och säg till, så uppdaterar vi `.toc`-filerna.

Inställningar sparas per karaktär i `WTF\Account\<KONTO>\<Server>\<Karaktär>\SavedVariables\`.

## Begränsningar i WoW Forever

Forever kör samma addon-regler som moderna WoW (Midnight):

- **Inga automatiska kast.** Addons får inte välja och kasta spells. WarlockPvP visar bara förslag. Makron (en spell per tryck) är tillåtna.
- **Secret values i strid.** Fienders hälsa, combat log och ofta auror är låsta för addons. WarlockPvP har därför ett *exakt* läge (när auror går att läsa) och ett *uppskattat* läge (räknat från dina egna kast). Kör `/wpvp diag` i spelet för att se vad som fungerar.
- **Yrken påverkas inte** av detta, de körs utanför strid.

## Testlista

Gör stegen i ordning och notera vad som inte fungerar. Installera gärna **BugSack + BugGrabber** för att se Lua-fel.

**CraftLeveler**
1. Öppna Tailoring. Fönstret ska dyka upp till höger med yrkesnamn och skill.
2. Listan ska visa orange/gula recept. Håll musen över en rad: materialen visas med har/behövs.
3. Klicka **+Plan** på ett recept. Inköpslistan ska fyllas.
4. Gå till en Tailoring-vendor (tråd). Knappen "Köp plan-material" ska synas under vendorfönstret. Håll musen över för pris innan du klickar.
5. Klicka **Gör** på ett recept du kan göra. Planen ska räknas ner när crafts lyckas.
6. Upprepa med Cooking och First Aid.

**GatherTools**
1. Utrusta ett fiskespö (eller `/gt fish`). Dubbelklicka höger musknapp på vatten: du ska börja fiska. Ett enkelklick ska fortfarande fungera som vanligt.
2. Fungerar det inte: `/gt fishdown`, sedan `/reload`, och testa igen.
3. Med Enchanting och ett grönt item i väskan: DE-knappen ska synas. Vänsterklick = disenchant. Högerklick = ignorera.

**WarlockPvP**
1. Ta ett fientligt mål (en träningsdocka räknas inte som spelare, kör `/wpvp all` för att testa på mobs).
2. Kasta Corruption: ikonen ska bli grön med nedräkning.
3. Kasta Fear: "Nästa Fear" ska gå från full till ½.
4. Kör `/wpvp diag` utanför och i strid och skicka resultatet till Claude.

## Utveckling

- `CLAUDE.md` innehåller noter om Forever-API:t för framtida arbete i Claude Code.
- `scripts/build.sh` zippar varje addon till `dist/`.
