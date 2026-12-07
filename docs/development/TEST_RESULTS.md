# Risultati dei test · design «Mela»

Distinguo test **automatici**, **emulatore** (KOReader vero su WSL, installazione e profili isolati
`~/koreader-dev/emu-iso`, `~/koreader-dev/ko_home_iso_*`, display :87, script `scripts/emu-iso.sh`) e
**dispositivo** (Kindle vero). L'emulatore e il profilo della chat di LibriMela (display :79, `lm-inst`)
non sono stati toccati.

## 0.13.0 (07/12/2026)

### Automatici

| Prova | Risultato |
|---|---|
| `luajit scripts/check_syntax.lua .` | 79 file, 0 errori |
| `luajit tests/run.lua . /tmp/tasc-tests` | 186 superati, 0 falliti (dopo la 0.13.0: 187, con gli aggiornamenti dal foglio di LibriMela) |

Test nuovi: offline di catalogo, ricerca e scheda; schermata che va in errore; fogli (Mela, nativo,
LibriMela 1.2 e guasto); segni di stato e interruttori; trama a pagine; Cronologia con LibriMela 1.1;
ridisegno raggruppato (`refresh_soon`); download di serie fuori libreria; mattoni di LibriMela 1.3 con
ripiego sulla 1.2 (interruttore, barra, stati vuoti ed errori, indietro, contatore, conferma, avviso, campo).

### Emulatore (Colorsoft 1272×1696)

| Profilo | Modalità | Prove | Esito |
|---|---|---|---|
| `c13` | Autonoma | Scheda serie: lettura del 181, foglio «Capitolo finito», tocco fuori = «Resta qui», «Capitolo successivo» scarica e apre il 182, «Conserva questo capitolo» con avviso, ritorno alla scheda con avanzamento | OK |
| `c13` | Autonoma | Segni di stato, barra delle pagine a icone, selezione con caselle, «Trama e dettagli» a pagine, Cronologia | OK |
| `c13` | Autonoma | Download: foglio «Scarica capitoli», avanzamento dal vivo, pausa e ripresa, coda vuota, serie fuori libreria in «Sul dispositivo» | OK dopo due correzioni (schermata che non si aggiornava, serie fuori libreria mancanti) |
| `c13` | Autonoma | Altro › Lettura: interruttori acceso/spento; Fonti: «Verifica connessione» (MangaWorld raggiungibile, 16 titoli) | OK dopo una correzione (interruttore disegnato male) |
| `c13` + `OFFLINE=1` | Senza Internet (DNS e connect bloccati, Wi-Fi finto acceso) | Catalogo, ricerca, scheda: pagina «Sei offline», «Riprova», «Apri la Libreria» | OK dopo una correzione: prima restava «Caricamento…» |
| `c13`, Wi-Fi finto spento | Offline con richiesta di KOReader | «Cancel» lascia la pagina offline, «Turn on» la tiene | OK |
| `lm401` | Dentro LibriMela 4.0.1 (API 1.2) | Esplora come radice, gruppo «Tascabile», niente schede doppie, scheda serie | OK |
| `lm410` | Dentro LibriMela 4.1.0 (API 1.3) | Indietro a chevron, interruttori di LibriMela, conferma, `errorState` (Cloudflare), foglio `api.menu`, contatore «5» sui download, barra di avanzamento, ritorno dalla lettura con ✕ | OK |

| `lm410` con LibriMela **4.1.1** | Altro › Aggiornamenti, Tascabile chiuso | Riga «Tascabile»: «Hai già l'ultima versione (0.13.0)»; con la versione installata finta a 0.12.1: offerta con le note, «Installa», «Tascabile aggiornato alla versione 0.13.0 (SHA-256 verificato)» | OK dopo una correzione: la riga non compariva (gestori `on…` avvolti da KOReader) |
| `lm410` con LibriMela **4.1.2** (`Nav.callable`) | Altro › Aggiornamenti | Con il ramo di Tascabile: riga «Tascabile», «Hai già l'ultima versione (0.13.0)». Con la release 0.13.0 (solo metodi avvolti da KOReader): riga di ripiego «Tascabile: apri Altro › Aggiornamenti», che apre Tascabile | OK |

Nessun errore Lua nei log dell'emulatore nelle prove finali.

### Non eseguiti (0.13.0)

- **Dispositivo**: nessuna prova della 0.13.0 sul Kindle (arriva dalla Release con l'updater).
- **Paperwhite, notte, SimpleUI**: non ripetuti per la 0.13.0 (provati con la 0.12.0, sotto).
- **QR e PathChooser** (S17, A05, A08): widget nativi, non riprovati a schermo.
- **Interfaccia in inglese**: Tascabile è solo in italiano.

## 0.12.0 e 0.12.1

Data: 07/12/2026.

### Automatici

| Prova | Risultato |
|---|---|
| `luajit scripts/check_syntax.lua .` | 77 file, 0 errori |
| `luajit tests/run.lua . /tmp/tasc-tests` | 177 superati, 0 falliti (0.12.1: + mattoni di LibriMela 1.2 e alternativa) |

Test nuovi: conversione una tantum al tema Mela (`test_storage`), misure dei componenti Mela e
maiuscole con le vocali accentate (`test_ui_smoke`). Aggiornate le attese che citavano Paper, il
pulsante «↓» della scheda e le intestazioni in maiuscolo.

### Emulatore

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

#### Con il Network Gateway dell'utente (07/12, dopo la release)

Indirizzo e token presi, su autorizzazione dell'utente, dalle impostazioni di Tascabile sul
Kindle, copiati solo nel profilo isolato `ko_home_iso_gw` senza mostrarli, e tolti a fine prova.

| Prova | Esito |
|---|---|
| Esplora: Read Comics Online e BatCave «via gateway» | OK |
| BatCave: catalogo «Ultimi aggiornamenti» con copertine | OK (`ui-audit/after/gateway-batcave-catalogo.png`) |
| BatCave: scheda serie e lettura online del #1 | OK, avanzamento registrato |
| Read Comics Online: catalogo | «Questa fonte non è nel registro del tuo Network Gateway»: va aggiunta sul server; lo stato d'errore Mela è corretto (`errore-gateway-registro.png`) |
| Titolo lungo nella scheda serie | **Difetto trovato e corretto**: era tagliato su una riga; ora va su due (`gateway-batcave-serie.png`) |

### Non eseguiti

- **Senza rete**: non provato in emulatore questa volta (gli stati di errore sono coperti dai test automatici).
- **Interfaccia in inglese**: Tascabile è solo in italiano; non provato.
- **Dispositivo**: la v0.12.1 è installata sul Kindle Colorsoft (7/12, su richiesta dell'utente, vedi
  `RELEASE_STATUS.md`), ma non è ancora stata usata: manca la prova dopo il riavvio di KOReader.
- **Aggiornamento da una versione vecchia**: vedi `RELEASE_STATUS.md`.
