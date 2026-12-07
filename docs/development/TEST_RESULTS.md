# Risultati dei test · design «Mela» (0.12.0)

Data: 07/12/2026. Distinguo test **automatici**, **emulatore** (KOReader vero su WSL, profili isolati
`~/koreader-dev/ko_home_iso_*`, script `scripts/emu-iso.sh`) e **dispositivo** (Kindle vero).

## Automatici

| Prova | Risultato |
|---|---|
| `luajit scripts/check_syntax.lua .` | 77 file, 0 errori |
| `luajit tests/run.lua . /tmp/tasc-tests` | 176 superati, 0 falliti |

Test nuovi: conversione una tantum al tema Mela (`test_storage`), misure dei componenti Mela e
maiuscole con le vocali accentate (`test_ui_smoke`). Aggiornate le attese che citavano Paper, il
pulsante «↓» della scheda e le intestazioni in maiuscolo.

## Emulatore

| Modalità | Dispositivo | Schermate provate | Esito |
|---|---|---|---|
| Dentro LibriMela alpha.12 | Colorsoft 1272×1696 | Esplora, fonte, catalogo, ricerca, scheda serie, Novità, Libreria, Download, Altro | OK |
| Dentro LibriMela **alpha.11** | Colorsoft | Home LM, Esplora, scheda serie | OK, stesso aspetto |
| Autonoma (LibriMela disattivato) | Colorsoft | Home, Libreria vuota, Altro | OK; tema convertito da Paper a Mela |
| Autonoma | Paperwhite 1236×1648 | Home, scheda serie | OK |
| Autonoma, **notte** | Colorsoft | Home, scheda serie | OK: interfaccia invertita, copertine intatte |
| Dentro SimpleUI 3.1.1 | Colorsoft | Libreria, Esplora, Altro | OK: resta lo stile SimpleUI (voluto) |

Nessun errore Lua nei log dell'emulatore in nessuna prova.

## Non eseguiti

- **Senza rete**: non provato in emulatore questa volta (gli stati di errore sono coperti dai test automatici).
- **Interfaccia in inglese**: Tascabile è solo in italiano; non provato.
- **Dispositivo**: nessuna prova sul Kindle (la regola è aggiornare solo dalle Release).
- **Aggiornamento da una versione vecchia**: vedi `RELEASE_STATUS.md`.
