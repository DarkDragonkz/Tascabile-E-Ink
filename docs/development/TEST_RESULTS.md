# Risultati dei test · design «Mela» (0.12.0)

Data: 07/12/2026. Distinguo test **automatici**, **emulatore** (KOReader vero su WSL, profili isolati
`~/koreader-dev/ko_home_iso_*`, script `scripts/emu-iso.sh`) e **dispositivo** (Kindle vero).

## Automatici

| Prova | Risultato |
|---|---|
| `luajit scripts/check_syntax.lua .` | 77 file, 0 errori |
| `luajit tests/run.lua . /tmp/tasc-tests` | 177 superati, 0 falliti (0.12.1: + mattoni di LibriMela 1.2 e alternativa) |

Test nuovi: conversione una tantum al tema Mela (`test_storage`), misure dei componenti Mela e
maiuscole con le vocali accentate (`test_ui_smoke`). Aggiornate le attese che citavano Paper, il
pulsante «↓» della scheda e le intestazioni in maiuscolo.

## Emulatore

| Modalità | Dispositivo | Schermate provate | Esito |
|---|---|---|---|
| Dentro LibriMela alpha.12 | Colorsoft 1272×1696 | Esplora, fonte, catalogo, ricerca, scheda serie, Novità, Libreria, Download, Altro | OK |
| Dentro LibriMela **alpha.13** (API 1.2, 0.12.1) | Colorsoft | Esplora con i mattoni di LibriMela, Libreria, scheda serie, menu, Altro | OK (`after/lm-alpha13-*.png`); trovata e corretta l'icona «indietro» (quella di LibriMela è una freccia curva) |
| Dentro LibriMela **alpha.11** | Colorsoft | Home LM, Esplora, scheda serie | OK, stesso aspetto |
| Autonoma (LibriMela disattivato) | Colorsoft | Home, Libreria vuota, Altro | OK; tema convertito da Paper a Mela |
| Autonoma | Paperwhite 1236×1648 | Home, scheda serie | OK |
| Autonoma, **notte** | Colorsoft | Home, scheda serie | OK: interfaccia invertita, copertine intatte |
| Dentro SimpleUI 3.1.1 | Colorsoft | Libreria, Esplora, Altro | OK: resta lo stile SimpleUI (voluto) |

Nessun errore Lua nei log dell'emulatore in nessuna prova.

### Con il Network Gateway dell'utente (07/12, dopo la release)

Indirizzo e token presi, su autorizzazione dell'utente, dalle impostazioni di Tascabile sul
Kindle, copiati solo nel profilo isolato `ko_home_iso_gw` senza mostrarli, e tolti a fine prova.

| Prova | Esito |
|---|---|
| Esplora: Read Comics Online e BatCave «via gateway» | OK |
| BatCave: catalogo «Ultimi aggiornamenti» con copertine | OK (`ui-audit/after/gateway-batcave-catalogo.png`) |
| BatCave: scheda serie e lettura online del #1 | OK, avanzamento registrato |
| Read Comics Online: catalogo | «Questa fonte non è nel registro del tuo Network Gateway»: va aggiunta sul server; lo stato d'errore Mela è corretto (`errore-gateway-registro.png`) |
| Titolo lungo nella scheda serie | **Difetto trovato e corretto**: era tagliato su una riga; ora va su due (`gateway-batcave-serie.png`) |

## Non eseguiti

- **Senza rete**: non provato in emulatore questa volta (gli stati di errore sono coperti dai test automatici).
- **Interfaccia in inglese**: Tascabile è solo in italiano; non provato.
- **Dispositivo**: la v0.12.1 è installata sul Kindle Colorsoft (7/12, su richiesta dell'utente, vedi
  `RELEASE_STATUS.md`), ma non è ancora stata usata: manca la prova dopo il riavvio di KOReader.
- **Aggiornamento da una versione vecchia**: vedi `RELEASE_STATUS.md`.
