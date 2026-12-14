# Warlock-makron för World PvP

En makro = en spell per knapptryck. Det är tillåtet och fungerar ihop med WarlockPvP-fönstret.
Skapa makron i spelet med `/macro`. `#showtooltip` gör att ikonen visar rätt spell.

> I WoW Forever heter Curse of Agony **Bane of Agony**. Byt namnet i makrona om din klient säger något annat.
> Testa varje makro på ett träningsmål först.

## Destruction (din spec)

WarlockPvP använder Destruction-prioriteringen som standard: Shadowburn (när målet är under 25 % och hälsan går att läsa) → Immolate → Conflagrate → Corruption → Fear → Bane of Agony → Incinerate → Searing Pain → Shadow Bolt. Byt med `/wpvp preset affli` eller `/wpvp preset destro`.

### D1. Burst-öppning (tryck samma knapp flera gånger)

```
#showtooltip
/castsequence [@target,harm,nodead] reset=target/combat/12 Immolate, Conflagrate, Searing Pain, Searing Pain
```

Immolate först, sedan Conflagrate medan Immolate sitter. `reset=12` börjar om efter 12 sekunder utan tryck, ungefär när Conflagrate är redo igen.
Om du har Incinerate (31-poängstalangen) kan du byta Searing Pain mot Incinerate. Den slår 25 % hårdare så länge Immolate sitter på målet.

### D2. Shadowburn (avslut, kräver Soul Shard)

```
#showtooltip Shadowburn
/stopcasting
/cast [@target,harm,nodead] Shadowburn
```

Ikonen i WarlockPvP visar **KILL** när målet är under 25 %, men bara om spelet låter addonen läsa hälsan.

### D3. Searing Pain på flytten

```
#showtooltip Searing Pain
/cast [@mouseover,harm,nodead][@target,harm,nodead] Searing Pain
```

Kort kasttid och mycket hot. Använd den när du inte hinner med Shadow Bolt eller Incinerate.

## 1. DoT-sekvens (tryck samma knapp flera gånger)

```
#showtooltip
/castsequence [@target,harm,nodead] reset=target/combat Corruption, Bane of Agony, Immolate, Shadow Bolt
```

Stegar Corruption → Bane of Agony → Immolate → Shadow Bolt. Börjar om när du byter mål eller lämnar strid.
Om ett kast misslyckas (t.ex. utom räckhåll) står sekvensen kvar på samma steg.

## 2. Fear med focus (fear:a en, DoTa en annan)

Sätt focus på den du vill hålla fear:ad: `/focus` medan du har den som mål.

```
#showtooltip Fear
/cast [@focus,harm,nodead][@target,harm,nodead] Fear
```

## 3. Fear på mouseover

```
#showtooltip Fear
/cast [@mouseover,harm,nodead][@target,harm,nodead] Fear
```

## 4. Death Coil (panikknapp, avbryter pågående kast)

```
#showtooltip Death Coil
/stopcasting
/cast [@mouseover,harm,nodead][@target,harm,nodead] Death Coil
```

## 5. Howl of Terror (när flera står nära)

```
#showtooltip Howl of Terror
/stopcasting
/cast Howl of Terror
```

## 6. Felhunter: Spell Lock på focus eller mål

```
#showtooltip Spell Lock
/cast [@focus,harm,nodead][@target,harm,nodead] Spell Lock
```

## 7. Succubus: Seduction på focus eller mål

```
#showtooltip Seduction
/cast [@focus,harm,nodead][@target,harm,nodead] Seduction
```

## 8. Skicka pet + DoT i ett tryck (inleda strid)

```
#showtooltip Corruption
/petattack [@target,harm]
/cast [@target,harm,nodead] Corruption
```

## Tips för World PvP mot Horde

- **DoT först, sen Fear.** Fear kan brytas av skada, men DoTs fortsätter ticka medan målet springer.
- **Håll koll på DR.** WarlockPvP visar om nästa Fear ger full, halv eller kvarts tid. Vid IMMUN: använd Death Coil eller Howl.
- **Warriors** kan bryta Fear med Berserker Rage. **Shamaner** sätter Tremor Totem: döda totemet först.
- **Rogues/druider i stealth:** ha Fear och Death Coil på knappar du når utan att leta.
