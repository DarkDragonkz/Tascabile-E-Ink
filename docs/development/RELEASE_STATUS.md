# Stato delle release

Versione attuale: **0.28.0** (latest). Nessuna release dalla 0.12.0 alla 0.28.0 è stata provata
sul Kindle: le prove da fare sono in `NEXT_TASKS.md`.

## 0.28.0 (07/12/2026) · riconciliazione con LibriMela 4.10.10

| Voce | Stato |
|---|---|
| Versione | `Context.VERSION = "0.28.0"`, sezione `[0.28.0]` in `CHANGELOG.md` |
| Tag | `v0.28.0` sul commit 21eabc5 di `main` |
| Prove prima del tag | 265 test automatici, luacheck 0 avvisi; azioni, filtro, titolo lungo, C3 nell'emulatore con LibriMela 4.10.9 |
| CI «CI e release» | run 47934388750 sul tag: `check` e `release` riusciti |
| Release GitHub | `v0.28.0`, non bozza, non prerelease, latest |
| File | `tascabile-e-ink-v0.28.0.zip` e `.zip.sha256`, costruiti dalla CI. Sha256 `2f48ef5b…6eebf9`, uguale alla build locale |
| Ordini di aggiornamento (emulatore) | Prima LibriMela: 0.27.0 + LM 4.10.8 → LM 4.10.10 dal suo aggiornamento → Tascabile 0.28.0 dall'app. Prima Tascabile: 0.27.0 + LM 4.10.8 → 0.28.0 → LM 4.10.10. SHA-256 verificato, dati identici, nessun resto (`final28/s01`–`s06`, `t01`–`t06`, `evidenze/ota-upd28*`) |
| Kindle | Non provata (K1–K13 in `KNOWN_LIMITATIONS.md`) |

## 0.27.0 (07/12/2026) · ultime verifiche dopo la revisione esterna

| Voce | Stato |
|---|---|
| Versione | `Context.VERSION = "0.27.0"`, sezione `[0.27.0]` in `CHANGELOG.md` |
| Tag | `v0.27.0` sul commit e245c64 di `main` |
| Prove prima del tag | 264 test automatici, luacheck 0 avvisi; risolutore DNS provato nel runtime di KOReader; «Trama e dettagli» in orizzontale nell'emulatore |
| CI «CI e release» | run 47924295744 sul tag: `check` e `release` riusciti |
| Release GitHub | `v0.27.0`, non bozza, non prerelease (latest fino alla 0.28.0) |
| File | `tascabile-e-ink-v0.27.0.zip` e `.zip.sha256`, costruiti dalla CI. Sha256 `8bc0cc13…5b3eda`, uguale alla build locale; `Context.VERSION` nello ZIP = 0.27.0 |
| Ordini di aggiornamento (emulatore) | Prima LibriMela: LM 4.10.8 + Tascabile 0.26.0 → OTA dall'app alla 0.27.0. Prima Tascabile: 0.26.0 + LM 4.10.7 → OTA alla 0.27.0, poi LM 4.10.8 dal suo aggiornamento. Entrambi riusciti, SHA-256 verificato, dati identici prima e dopo (`Tascabile_Final/final27`, `evidenze/ota-*`) |
| Kindle | Non provata (K1–K13 in `KNOWN_LIMITATIONS.md`) |

## 0.26.0 (07/12/2026) · correzioni della revisione indipendente, audit finale

| Voce | Stato |
|---|---|
| Versione | `Context.VERSION = "0.26.0"`, sezione `[0.26.0]` in `CHANGELOG.md` |
| Tag | `v0.26.0` sul commit fcd2eed di `main` |
| Prove prima del tag | 259 test automatici, luacheck 0 avvisi; backup con percorso relativo e coda con `UPSTREAM_*` provati con script a parte (`FINAL_AUDIT.md`) |
| CI «CI e release» | run 47916773113 sul tag: `check` e `release` riusciti |
| Release GitHub | `v0.26.0`, non bozza, non prerelease (latest fino alla 0.27.0) |
| File | `tascabile-e-ink-v0.26.0.zip` e `.zip.sha256`, costruiti dalla CI. Sha256 `dd725c1a…8c0d48`, uguale alla build locale; `Context.VERSION` nello ZIP = 0.26.0 |
| Kindle | Non provata (K1–K13 in `KNOWN_LIMITATIONS.md`) |

## 0.25.0 (07/12/2026) · certificati HTTPS, diagnostica del gateway, codice morto

| Voce | Stato |
|---|---|
| Versione | `Context.VERSION = "0.25.0"`, sezione `[0.25.0]` in `CHANGELOG.md` |
| Tag | `v0.25.0` sul commit d3600f7 di `main` |
| Prove prima del tag | 254 test automatici, luacheck 0 avvisi; verifica dei certificati provata nel runtime di KOReader (CHANGELOG) |
| CI «CI e release» | run 47910439870 sul tag: `check` e `release` riusciti |
| Release GitHub | `v0.25.0`, non bozza, non prerelease (latest fino alla 0.26.0) |
| File | `tascabile-e-ink-v0.25.0.zip` e `.zip.sha256`, costruiti dalla CI |
| Ordini di aggiornamento (emulatore) | Non registrati in questo documento |
| Kindle | Non provata |

## 0.24.0 (07/12/2026) · correzioni di sicurezza

| Voce | Stato |
|---|---|
| Versione | `Context.VERSION = "0.24.0"`, sezione `[0.24.0]` in `CHANGELOG.md` |
| Tag | `v0.24.0` sul commit 9b4ece2 di `main` |
| Prove prima del tag | 250 test automatici, luacheck 0 avvisi |
| CI «CI e release» | run 47908876959 sul tag: `check` e `release` riusciti |
| Release GitHub | `v0.24.0`, non bozza, non prerelease (latest fino alla 0.25.0) |
| File | `tascabile-e-ink-v0.24.0.zip` e `.zip.sha256`, costruiti dalla CI |
| Ordini di aggiornamento (emulatore) | Non registrati in questo documento |
| Kindle | Non provata |

## 0.23.0 (07/12/2026) · coda per ambito, interfaccia, prestazioni, luacheck

| Voce | Stato |
|---|---|
| Versione | `Context.VERSION = "0.23.0"`, sezione `[0.23.0]` in `CHANGELOG.md` |
| Tag | `v0.23.0` sul commit f3fa133 di `main` |
| Prove prima del tag | 247 test automatici (conteggio dei `T.test` al tag), luacheck 0 avvisi (nuovo passo della CI) |
| CI «CI e release» | run 47907799661 sul tag: `check` e `release` riusciti |
| Release GitHub | `v0.23.0`, non bozza, non prerelease (latest fino alla 0.24.0) |
| File | `tascabile-e-ink-v0.23.0.zip` e `.zip.sha256`, costruiti dalla CI |
| Ordini di aggiornamento (emulatore) | Non registrati in questo documento |
| Kindle | Non provata |

## 0.22.1 (07/12/2026) · limite dell'attesa della rete con il dispositivo in rete

| Voce | Stato |
|---|---|
| Versione | `Context.VERSION = "0.22.1"`, sezione `[0.22.1]` in `CHANGELOG.md` |
| Tag | `v0.22.1` sul commit 5db491e di `main` |
| Prove prima del tag | 240 test automatici, 86 file Lua senza errori, pacchetto di 106 file |
| CI «CI e release» | run 47898983415: `check` e `release` riusciti |
| Release GitHub | `v0.22.1`, non bozza, non prerelease (latest fino alla 0.23.0) |
| File | `tascabile-e-ink-v0.22.1.zip` e `.zip.sha256`, costruiti dalla CI |

### Ordini di aggiornamento (emulatore)

1. **Prima LibriMela, poi Tascabile.** Profilo `upd221a` copiato da `upd15`; LibriMela 4.10.1 e
   Tascabile 0.22.0 dalle release. Controlla aggiornamenti: «È disponibile Tascabile E-Ink 0.22.1
   (installata: 0.22.0)» con le note (`41_upd22/u10`) → Installa → «Tascabile aggiornato alla versione
   0.22.1 (SHA-256 verificato)» (`u11`). Plugin installato identico al pacchetto della release; dopo
   il riavvio serie, stati, letture e 419 CBZ identici, Esplora senza errori (`u12`).
2. **Prima Tascabile, poi LibriMela.** Profilo `upd221b` copiato da `upd15`; Tascabile 0.22.1 e
   LibriMela 4.4.0 dalle release: Esplora (`u20`). Poi LibriMela 4.10.1 con Tascabile tenuto: serie,
   stati, letture e 419 CBZ identici, Esplora senza errori (`u21`).

In entrambi gli ordini compaiono 4 file dei capitoli in più, vuoti (0 capitoli, 0 download), delle
serie locali di prova: il profilo copiato ha i percorsi riscritti, quindi la chiave delle serie
locali cambia e la prima sessione crea il loro file. Lo stesso accadeva con la 0.21.0; non tocca
libreria, progressi né file. I profili `upd22a`, `upd221a` e `upd221b` sono stati cancellati dopo la
prova.

## 0.22.0 (07/12/2026) · collaudo reale con il Network Gateway di prova

| Voce | Stato |
|---|---|
| Versione | `Context.VERSION = "0.22.0"`, sezione `[0.22.0]` in `CHANGELOG.md` |
| Tag | `v0.22.0` sul commit 957d306 di `main` |
| Prove prima del tag | 239 test automatici, 86 file Lua senza errori, pacchetto di 106 file; le nove prove nell'emulatore (`TEST_RESULTS.md`) |
| CI «CI e release» | run 47897670194: `check` e `release` riusciti |
| Release GitHub | `v0.22.0`, non bozza, non prerelease, latest |
| File | `tascabile-e-ink-v0.22.0.zip` e `.zip.sha256`, costruiti dalla CI |

### Ordine di aggiornamento (emulatore)

**Prima LibriMela, poi Tascabile.** Profilo `upd22a` copiato da `upd15`; LibriMela 4.10.1 e
Tascabile 0.21.0 dalle release. Esplora › Impostazioni › Aggiornamenti › Controlla aggiornamenti:
«È disponibile Tascabile E-Ink 0.22.0 (installata: 0.21.0)» con le note (`41_upd22/u00`) → Installa →
«Tascabile aggiornato alla versione 0.22.0 (SHA-256 verificato)» (`u01`). Plugin installato identico al
pacchetto della release; dopo il riavvio (`NOSYNC=1`) dati identici (9 serie, 24 file dei capitoli,
419 CBZ), Esplora senza errori (`u02`), coda del profilo ancora in pausa. L'ordine inverso è stato
provato con la 0.22.1, uscita subito dopo.

## 0.21.0 (07/12/2026) · immagini dal Network Gateway per ogni fonte con `images: true`

| Voce | Stato |
|---|---|
| Versione | `Context.VERSION = "0.21.0"`, sezione `[0.21.0]` in `CHANGELOG.md` |
| Tag | `v0.21.0` sul commit e1603f4 di `main` |
| CI | «CI e release» riuscita sul tag e su `main` (sintassi, 233 test, pacchetto) |
| Release GitHub | `v0.21.0`, non bozza, non prerelease, latest |
| File | `tascabile-e-ink-v0.21.0.zip` e `.zip.sha256`, costruiti dalla CI; `sha256sum -c` OK |

### Ordini di aggiornamento (emulatore)

1. **Prima LibriMela, poi Tascabile.** Profilo `upd21a` copiato da `upd15`; LibriMela 4.10.1 e
   Tascabile 0.20.1 dalle release (`sha256sum -c` OK). Altro › Aggiornamenti › Tascabile ›
   Controlla: «È disponibile Tascabile E-Ink 0.21.0 (installata: 0.20.1)» con le note (`u00`) →
   Installa → «Tascabile aggiornato alla versione 0.21.0 (SHA-256 verificato)» (`u01`). Plugin
   identico al repository (in più LICENSE e THIRD_PARTY_NOTICES); dopo il riavvio (`NOSYNC=1`)
   istantanea dei dati identica (9 serie, stati, letture, 24 file dei capitoli, 419 CBZ); Esplora
   senza errori (`u02`). Screenshot in `D:\Documents\Tascabile_Overhaul\32_upd21`.
2. **Prima Tascabile, poi LibriMela.** Profilo `upd21b` copiato da `upd15`; Tascabile 0.21.0 e
   LibriMela 4.4.0 dalle release (`sha256sum -c` OK): Esplora (`u10`). Poi LibriMela 4.10.1
   (`sha256sum -c` OK) con Tascabile tenuto: serie, stati, letture e 419 CBZ identici; 4 file di
   elenco dei capitoli in più, scritti alle 18:42 durante la sessione con la 4.4.0 (cache, come
   nelle release precedenti). Esplora senza errori (`u11`).

I profili `upd21a` e `upd21b` sono stati cancellati dopo la prova, per non occupare spazio.

### Non verificato

- Il gateway reale dall'emulatore: coperto dai test automatici con un gateway finto. Con il
  gateway vero l'utente ha confermato che funziona (07/12/2026).
- Aggiornamento sul Kindle vero.

## 0.20.1 (07/12/2026) · icona download di LibriMela 4.10.1

| Voce | Stato |
|---|---|
| Versione | `Context.VERSION = "0.20.1"`, sezione `[0.20.1]` in `CHANGELOG.md` |
| Tag | `v0.20.1` sul commit 54be3a5 di `main` |
| Prove prima del tag | 229 test automatici superati, 85 file Lua senza errori; emulatore con LibriMela 4.10.1 (`31_lm4101`) |
| CI «CI e release» | run 47876699763: `check` e `release` riusciti |
| Release GitHub | `v0.20.1`, non bozza, non prerelease, latest |
| File | `tascabile-e-ink-v0.20.1.zip` e `.zip.sha256`, costruiti dalla CI |
| Compatibilità | LibriMela 4.10.1 (icona `download` con `iconFile`); con LibriMela 4.10.0 o precedente, SimpleUI o nessun LibriMela come la 0.20.0. Dati: nessun formato nuovo |

### Ordini di aggiornamento (emulatore)

1. **Prima LibriMela, poi Tascabile.** Profilo `upd201a` copiato da `upd15`; LibriMela 4.10.1 e
   Tascabile 0.20.0 dalle release (`sha256sum -c` OK). Altro › Aggiornamenti › Tascabile ›
   Controlla: «È disponibile Tascabile E-Ink 0.20.1 (installata: 0.20.0)» con le note → Installa →
   «Tascabile aggiornato alla versione 0.20.1 (SHA-256 verificato)». Plugin identico al repository
   (in più LICENSE e THIRD_PARTY_NOTICES); dopo il riavvio (`NOSYNC=1`) istantanea dei dati
   identica (9 serie, stati, letture, 24 file dei capitoli, 419 CBZ); Esplora con il pulsante
   Download di LibriMela (`32_aggiornamento\q00`–`q02`).
2. **Prima Tascabile, poi LibriMela.** Profilo `upd201b` copiato da `upd15`; Tascabile 0.20.1 e
   LibriMela 4.4.0 dalle release (`sha256sum -c` OK): Esplora con l'icona di Tascabile (`q10`). Poi
   LibriMela 4.10.1 (`sha256sum -c` OK) con Tascabile tenuto: serie, stati, letture e 419 CBZ
   identici; 4 file di elenco dei capitoli in più, scritti alle 18:19 durante la sessione con la
   4.4.0 (cache, come nelle release precedenti). Esplora con il pulsante Download di LibriMela
   (`q11`).

### Non verificato

- Aggiornamento sul Kindle vero.

## 0.20.0 (07/12/2026) · LibriMela 4.10.0, UI API 1.5 (richieste 7, 8, 10–12)

| Voce | Stato |
|---|---|
| Versione | `Context.VERSION = "0.20.0"`, sezione `[0.20.0]` in `CHANGELOG.md` |
| Tag | `v0.20.0` sul commit 9dfca0e di `main` |
| Prove prima del tag | 228 test automatici superati, sintassi senza errori; emulatore con LibriMela 4.10.0 (`TEST_RESULTS.md`, `29_lm410`) |
| CI «CI e release» | run 47874861806: `check` e `release` riusciti |
| Release GitHub | `v0.20.0`, non bozza, non prerelease, latest |
| File | `tascabile-e-ink-v0.20.0.zip` e `.zip.sha256`, costruiti dalla CI |
| Compatibilità | LibriMela 4.10.0 (UI API 1.5); con LibriMela 4.3–4.9, versioni precedenti, SimpleUI o nessun LibriMela come la 0.19.0. Dati: nessun formato nuovo |

### Ordini di aggiornamento (emulatore)

1. **Prima LibriMela, poi Tascabile.** Profilo `upd20a` copiato da `upd15`; LibriMela 4.10.0 e
   Tascabile 0.19.0 dalle release (`sha256sum -c` OK). LibriMela › Altro › Aggiornamenti ›
   Tascabile › Controlla: «È disponibile Tascabile E-Ink 0.20.0 (installata: 0.19.0)» con le note
   della release → Installa → «Tascabile aggiornato alla versione 0.20.0 (SHA-256 verificato)».
   Plugin installato identico al repository (in più LICENSE e THIRD_PARTY_NOTICES). Riavvio
   (`NOSYNC=1`): istantanea dei dati (9 serie, stati, letture, 24 file dei capitoli, 419 CBZ)
   identica; riga «Installata 0.20.0 · Aggiornato · controllo oggi 18:09»; Altro › «Tascabile
   E-Ink» apre le Impostazioni Tascabile con «Versione installata 0.20.0»
   (`30_aggiornamento\y00`–`y04`).
2. **Prima Tascabile, poi LibriMela.** Profilo `upd20b` copiato da `upd15`; Tascabile 0.20.0 e
   LibriMela 4.4.0 dalle release (`sha256sum -c` OK): coda di prima («294 da scaricare · in
   pausa»), foglio «Mostra» con il ripiego «✓ Tutti» nel testo (`y10`, `y11`). Poi LibriMela 4.10.0
   (`sha256sum -c` OK) sullo stesso profilo, con Tascabile tenuto: serie, stati, letture e 419 CBZ
   identici; i 4 file di elenco dei capitoli in più sono la cache scritta all'apertura della
   Libreria (18:11), come nelle release precedenti. Aggiornamenti con «Installata 4.10.0» e
   «Installata 0.20.0»; foglio «Mostra» con la spunta di LibriMela (`y12`, `y13`).

### Non verificato

- Aggiornamento sul Kindle vero.

## 0.19.0 (07/12/2026) · finestre di Tascabile, icone, prestazioni (§23, §30, §31, A32)

| Voce | Stato |
|---|---|
| Versione | `Context.VERSION = "0.19.0"`, sezione `[0.19.0]` in `CHANGELOG.md` |
| Tag | `v0.19.0` sul commit 0484791 del ramo `feature/librimela-content` |
| Prove prima del tag | 226 test automatici superati, 85 file Lua senza errori; emulatore con LibriMela 4.7.0 e 4.9.2, notte, Paperwhite in grigio, senza LibriMela, SimpleUI 3.1.1 (`TEST_RESULTS.md`, `VISUAL_REVIEW.md`) |
| CI «CI e release» | run 47869064270: `check` e `release` riusciti |
| Release GitHub | `v0.19.0`, non bozza, non prerelease, latest |
| File | `tascabile-e-ink-v0.19.0.zip` e `.zip.sha256`, costruiti dalla CI |
| Compatibilità | LibriMela 4.3–4.9.2 (Content API 1.1, UI API 1.4; in più il token facoltativo `lengths.radius_card`), versioni precedenti, SimpleUI, nessun LibriMela. Dati: nessun formato nuovo |

### Ordini di aggiornamento (emulatore)

1. **Prima LibriMela, poi Tascabile.** Profilo `upd19a` copiato da `upd15`; LibriMela 4.9.2 e
   Tascabile 0.18.0 dalle release (`sha256sum -c` OK). LibriMela › Altro › Aggiornamenti ›
   Tascabile › Controlla: «È disponibile Tascabile E-Ink 0.19.0 (installata: 0.18.0)» con le note
   della release → Installa → «Tascabile aggiornato alla versione 0.19.0 (SHA-256 verificato)».
   Plugin installato identico al repository (in più LICENSE e THIRD_PARTY_NOTICES). Riavvio
   (`NOSYNC=1`): istantanea dei dati (9 serie, stati, letture, 24 file dei capitoli, 419 CBZ)
   identica; riga «Installata 0.19.0 · Aggiornato · controllo oggi 17:40»; Impostazioni Tascabile ›
   Aggiornamenti «Versione installata 0.19.0»; Informazioni › Licenza apre la AGPL dal pacchetto in
   una pagina di Tascabile («Pagina 1 di 23») (`28_aggiornamento\v00`–`v06`).
2. **Prima Tascabile, poi LibriMela.** Profilo `upd19b` copiato da `upd15`; Tascabile 0.19.0 e
   LibriMela 4.4.0 dalle release (`sha256sum -c` OK): Esplora e Download e archiviazione con la coda
   di prima («294 da scaricare · in pausa», `v10`–`v12`). Poi LibriMela 4.9.2 (`sha256sum -c` OK)
   sullo stesso profilo, con Tascabile tenuto: serie, stati, letture e 419 CBZ identici; i 4 file di
   elenco dei capitoli in più sono la cache scritta al primo avvio (17:42), come nelle release
   precedenti. Aggiornamenti con «Installata 4.9.2» e «Installata 0.19.0»; Libreria di Tascabile a
   griglia (`v13`, `v14`).

### Non verificato

- Aggiornamento sul Kindle vero.
- La riga di avanzamento (A32) durante l'installazione: si vede solo aggiornando *dalla* 0.19.0,
  quindi dalla versione successiva; coperta dai test automatici.

## 0.18.0 (07/12/2026) · Download Manager, Impostazioni a categorie, Cronologia, Esplora (§22, §27–§29)

| Voce | Stato |
|---|---|
| Versione | `Context.VERSION = "0.18.0"`, sezione `[0.18.0]` in `CHANGELOG.md` |
| Tag | `v0.18.0` sul commit e76ad42 del ramo `feature/librimela-content` |
| Prove prima del tag | 217 test automatici superati, 83 file Lua senza errori; emulatore con LibriMela 4.7.0, notte, Paperwhite in grigio, senza LibriMela (`TEST_RESULTS.md`, `VISUAL_REVIEW.md`) |
| CI «CI e release» | run 47860048909: `check` e `release` riusciti |
| Release GitHub | `v0.18.0`, non bozza, non prerelease, latest |
| File | `tascabile-e-ink-v0.18.0.zip` e `.zip.sha256`, costruiti dalla CI |
| Compatibilità | Come la 0.17.0 (LibriMela 4.3–4.7 con Content API 1.1 e UI API 1.4; versioni precedenti, SimpleUI, nessun LibriMela). Dati: un campo facoltativo `partial = { done, total }` nei capitoli della coda, ignorato dalle versioni precedenti |

### Ordini di aggiornamento (emulatore)

1. **Prima LibriMela, poi Tascabile.** Profilo `upd18a` copiato da `upd15`; LibriMela 4.7.0 e
   Tascabile 0.17.0 dalle release (`sha256sum -c` OK). LibriMela › Altro › Aggiornamenti ›
   Tascabile › Controlla: «È disponibile Tascabile E-Ink 0.18.0 (installata: 0.17.0)» con le note
   della release → Installa → «Tascabile aggiornato alla versione 0.18.0 (SHA-256 verificato)».
   Plugin installato identico al repository (in più LICENSE e THIRD_PARTY_NOTICES). Riavvio
   (`NOSYNC=1`): istantanea dei dati (9 serie, stati, letture, 24 file dei capitoli, 419 CBZ)
   identica; riga «Installata 0.18.0 · Aggiornato · controllo oggi 16:57»; Informazioni ›
   Licenza apre il testo della AGPL dal pacchetto (`25_aggiornamento\u00`–`u05`).
2. **Prima Tascabile, poi LibriMela.** Profilo `upd18b` copiato da `upd15`; Tascabile 0.18.0 e
   LibriMela 4.4.0 dalle release (`sha256sum -c` OK). Download nuovo con la coda di prima
   («297 elementi», «Coda in pausa · 294 in attesa · 3 non riusciti», `u10`). Poi LibriMela 4.7.0
   (`sha256sum -c` OK) sullo stesso profilo, con Tascabile tenuto. Serie, stati, letture e 419 CBZ
   sono identici; i 4 file di elenco dei capitoli in più sono la cache scritta all'apertura delle
   schermate, come nella 0.17.0. Impostazioni Tascabile con «Versione installata 0.18.0» (`u11`).

### Non verificato

- Aggiornamento sul Kindle vero.

## 0.17.0 (07/12/2026) · scheda della serie, capitoli, trama e dettagli (§24–§26)

| Voce | Stato |
|---|---|
| Versione | `Context.VERSION = "0.17.0"`, sezione `[0.17.0]` in `CHANGELOG.md` |
| Tag | `v0.17.0` sul commit 6d612b3 del ramo `feature/librimela-content` |
| Prove prima del tag | 212 test automatici superati, 83 file Lua senza errori; emulatore con LibriMela 4.4.0 e 4.7.0, notte, Paperwhite in grigio, senza LibriMela (`TEST_RESULTS.md`, `VISUAL_REVIEW.md`) |
| CI «CI e release» | run 47852880695: `check` e `release` riusciti |
| Release GitHub | `v0.17.0`, non bozza, non prerelease, latest |
| File | `tascabile-e-ink-v0.17.0.zip` e `.zip.sha256`, costruiti dalla CI |
| Compatibilità | LibriMela 4.7.0 / 4.5–4.6 / 4.4 / 4.3 (Content API 1.1, UI API 1.4, invariate dalla 4.4): come la 0.16.0. Versioni precedenti, SimpleUI, nessun LibriMela: come la 0.16.0. Dati: nessun formato nuovo |

### Ordini di aggiornamento (emulatore)

1. **Prima LibriMela, poi Tascabile.** Profilo `upd17a` copiato da `upd15`; LibriMela 4.7.0 e
   Tascabile 0.16.0 dalle release (`sha256sum -c` OK). LibriMela › Altro › Aggiornamenti ›
   Tascabile › Controlla: «È disponibile Tascabile E-Ink 0.17.0 (installata: 0.16.0)» → Installa →
   «Tascabile aggiornato alla versione 0.17.0 (SHA-256 verificato)». Plugin installato identico al
   repository (in più LICENSE e THIRD_PARTY_NOTICES). Riavvio (`NOSYNC=1`): istantanea dei dati
   (9 serie, stati, letture, 24 file dei capitoli, 419 CBZ) identica; riga «Installata 0.17.0 ·
   Aggiornato»; scheda di One Piece nuova (`20_aggiornamento\r00`–`r07`).
2. **Prima Tascabile, poi LibriMela.** Profilo `upd17b` copiato da `upd15`; Tascabile 0.17.0 e
   LibriMela 4.4.0 dalle release (`sha256sum -c` OK): scheda nuova (`r10`). Poi LibriMela 4.7.0
   (pacchetto della release, `sha256sum -c` OK) sullo stesso profilo, Tascabile tenuto: serie,
   stati, letture e 419 CBZ identici; 4 file di elenco capitoli in più, scritti all'avvio dalla
   Home di LibriMela 4.7 tramite la Content API (cache, nessun file tolto); Home e scheda della
   serie corrette (`r11`, `r12`).

### Non verificato

- Aggiornamento sul Kindle vero.

## 0.16.0 (07/12/2026) · integrazione con LibriMela 4.2–4.4

| Voce | Stato |
|---|---|
| Versione | `Context.VERSION = "0.16.0"`, sezione `[0.16.0]` in `CHANGELOG.md` |
| Tag | `v0.16.0` sul commit d7dafe3 del ramo `feature/librimela-content` |
| Prove prima del tag | 209 test automatici superati, 83 file Lua senza errori; emulatore con LibriMela 4.4.0 e 4.1.2 (`TEST_RESULTS.md`) |
| CI «CI e release» | run 47845247816: `check` e `release` riusciti |
| Release GitHub | `v0.16.0`, non bozza, non prerelease, latest |
| File | `tascabile-e-ink-v0.16.0.zip` e `.zip.sha256`, costruiti dalla CI |
| Compatibilità | LibriMela 4.4.0 / 4.3 (Content API 1.1, UI API 1.4): azioni dichiarate, stati, tendina, stato degli aggiornamenti. LibriMela 4.2: UI API 1.4, righe 1.0 nel menu della serie. LibriMela 4.1.x e precedenti, SimpleUI, nessun LibriMela: come la 0.15.0. Dati: solo l'impostazione `update_status` in più |

### Ordini di aggiornamento (emulatore)

1. **Prima Tascabile, poi LibriMela.** Tascabile 0.16 (codice del tag) con LibriMela 4.1.2
   (profilo `upd15`): righe 1.0 nel menu della serie, Impostazioni Tascabile, selettore di cartelle
   senza errori. Poi LibriMela 4.4.0 (pacchetto della release, `sha256sum -c` OK) sul profilo `dev`
   che aveva i dati della 4.1.2: azioni dichiarate, stati, tendina, centro aggiornamenti
   (`16_librimela44`).
2. **Prima LibriMela, poi Tascabile.** Profilo `upd16` copiato da `upd15`; LibriMela 4.4.0 e
   Tascabile 0.15.0 dalle release (`sha256sum -c` OK): menu della serie con le righe 1.0, riga
   «Installata 0.15.0». LibriMela › Altro › Aggiornamenti › Tascabile › Controlla: «È disponibile
   Tascabile E-Ink 0.16.0 (installata: 0.15.0)» → Installa → «Tascabile aggiornato alla versione
   0.16.0 (SHA-256 verificato)». Plugin installato identico al repository (in più LICENSE e
   THIRD_PARTY_NOTICES). Riavvio (`NOSYNC=1`): istantanea dei dati (9 serie, stati, letture,
   24 file dei capitoli, 419 CBZ) identica; riga «Installata 0.16.0 · controllo oggi 15:45»; menu
   di One Piece con le azioni della 0.16.0 (`17_ordine_lm_prima\o00`–`o06`).

### Non verificato

- Aggiornamento sul Kindle vero.

## 0.15.0 (07/12/2026) · stati dei file, errori, azioni massive, serie sul dispositivo, offline

| Voce | Stato |
|---|---|
| Versione | `Context.VERSION = "0.15.0"`, sezione `[0.15.0]` in `CHANGELOG.md` |
| Tag | `v0.15.0` sul commit a930706 del ramo `feature/librimela-content` |
| Prove prima del tag | 203 test automatici superati, 83 file Lua senza errori; emulatore: N-04/05, N-06, N-08, N-09, N-14 su Colorsoft e Paperwhite (`TEST_RESULTS.md`) |
| CI «CI e release» | run 47838831982: `check` e `release` riusciti |
| Release GitHub | `v0.15.0`, non bozza, non prerelease, latest |
| File | `tascabile-e-ink-v0.15.0.zip` e `.zip.sha256`, costruiti dalla CI |
| Compatibilità | nessun cambiamento all'integrazione: LibriMela 4.1.x e 4.2.0 come la 0.14.0; ordine di aggiornamento indifferente. Dati: solo campi aggiunti ai conteggi delle serie, nessun aumento dello schema; la 0.14.0 li ignora |

### Prova di aggiornamento dalla 0.14.0 (emulatore, profilo `ko_home_iso_upd15` copiato dal profilo di sviluppo)

1. Release v0.14.0 installata (`sha256sum -c` OK) nel KOReader isolato, LibriMela 4.1.2.
2. LibriMela › Altro › Aggiornamenti › Tascabile: «È disponibile Tascabile E-Ink 0.15.0 (installata: 0.14.0)»
   con le note della release.
3. Installa: «Tascabile aggiornato alla versione 0.15.0 (SHA-256 verificato)».
4. Plugin installato identico al repository (in più LICENSE e THIRD_PARTY_NOTICES; la copia di
   lavoro su Windows ha solo fine riga diversi).
5. Riavvio (`NOSYNC=1`): istantanea dei dati (9 serie con stato, letture, 20 file dei capitoli,
   419 CBZ) identica a prima dell'aggiornamento; Libreria con le stesse 6 serie, One Piece
   «Cap. 300 · 5%», coda **ancora in pausa** (294 in coda, 3 non riusciti).

Screenshot: `D:\Documents\Tascabile_Overhaul\15_aggiornamento\u00`–`u06`.

Nota: il profilo di sviluppo aveva già i campi della 0.15.0, quindi la prova copre anche il ritorno
temporaneo alla 0.14.0 con quei dati (avvio senza errori).

### Non verificato

- Aggiornamento sul Kindle vero.
- L'avviso «Aggiornamento disponibile» aperto da LibriMela è ancora il ConfirmBox di KOReader con
  le note troncate: da sostituire nel centro aggiornamenti (I-02).

## 0.14.0 (07/12/2026) · correzioni P0 dopo la revisione visiva

| Voce | Stato |
|---|---|
| Versione | `Context.VERSION = "0.14.0"`, sezione `[0.14.0]` in `CHANGELOG.md` |
| Tag | `v0.14.0` sul commit 7f61f3a del ramo `feature/librimela-content` |
| Prove prima del tag | 190 test automatici superati, 79 file Lua senza errori; emulatore: N-01, N-02, N-03, N-07 (`TEST_RESULTS.md`) |
| CI «CI e release» | run 47831907375: `check` e `release` riusciti |
| Release GitHub | `v0.14.0`, non bozza, non prerelease, latest |
| File | `tascabile-e-ink-v0.14.0.zip` e `.zip.sha256`, costruiti dalla CI |
| Compatibilità | nessun cambiamento all'integrazione: LibriMela 4.1.x e 4.2.0 come la 0.13.0; ordine di aggiornamento indifferente |

### Prova di aggiornamento dalla 0.13.0 (emulatore, profilo `ko_home_iso_upd14` copiato dal profilo di sviluppo)

1. Release v0.13.0 installata (`sha256sum -c` OK) nel KOReader isolato, LibriMela 4.1.2.
2. Altro → Controlla aggiornamenti: «È disponibile Tascabile E-Ink 0.14.0 (installata: 0.13.0)» con le note.
3. Installa: «Tascabile aggiornato alla versione 0.14.0 (SHA-256 verificato)».
4. Plugin installato identico al repository (in più LICENSE e THIRD_PARTY_NOTICES).
5. Riavvio (`NOSYNC=1`): Libreria con le stesse 6 serie, One Piece «Cap. 300 · 5%», coda con 297
   capitoli **ancora in pausa**, 110 CBZ scaricati.

### Non verificato

- Aggiornamento sul Kindle vero.

## 0.13.0 (07/12/2026)

### Pubblicazione

| Voce | Stato |
|---|---|
| Versione | `Context.VERSION = "0.13.0"`, sezione `[0.13.0]` in `CHANGELOG.md` |
| Tag | `v0.13.0` sul commit 58c21e2 del ramo `feature/librimela-content` |
| Prove prima del tag | 186 test automatici superati, 79 file Lua senza errori di sintassi; prove nell'emulatore in `TEST_RESULTS.md` |
| CI «CI e release» | run 47788952375: `check` e `release` riusciti |
| Release GitHub | `v0.13.0`, non bozza, **non prerelease**, **latest** (pubblicata 09:21 UTC) |
| File | `tascabile-e-ink-v0.13.0.zip` (SHA-256 `7ccf589c…d664d1de`) e `.zip.sha256`, costruiti dalla CI |
| `main` | aggiornato con la PR #2 (commit di merge c1683f5, 07/12/2026) |

### Prova di aggiornamento dalla 0.12.1 (emulatore, profilo isolato nuovo `ko_home_iso_upd13`)

1. Installata la release **v0.12.1** (hash verificato con `sha256sum -c`) nel KOReader isolato;
   profilo nuovo con libreria di prova, senza gateway, LibriMela tolto.
2. Tascabile 0.12.1 → Altro → Controlla aggiornamenti: «È disponibile Tascabile E-Ink 0.13.0
   (installata: 0.12.1)», con le note della sezione `[0.13.0]`.
3. Installa: «Tascabile aggiornato alla versione 0.13.0 (SHA-256 verificato)».
4. Il plugin installato coincide con il repository al tag (a parte i fine riga CRLF del checkout
   Windows; in più solo LICENSE e THIRD_PARTY_NOTICES).
5. Riavvio senza ricopiare il plugin (`NOSYNC=1`): interfaccia 0.13.0 (Cronologia in Altro, barra
   delle pagine a icone), Altro mostra **v0.13.0**; «Continua a leggere» conserva One Piece
   (cap. 181, 10%) e Capes (#1, 2%).
6. Controlla aggiornamenti dalla 0.13.0: «Hai già l'ultima versione (0.13.0)».

### Trovato dopo la release

- «Controllo automatico» (A30) era rimasto un valore di testo invece di un interruttore: corretto sul
  ramo dopo il tag, arriverà con la prossima versione (non serve una release solo per questo).

### Non verificato

- Aggiornamento alla 0.13.0 sul Kindle vero (dall'app, Altro → Controlla aggiornamenti).
- Dentro LibriMela sul Kindle (4.0.1 o 4.1.0): provato solo nell'emulatore.

## 0.12.0 e 0.12.1

Data: 07/12/2026.

### Pubblicazione

| Voce | Stato |
|---|---|
| Versione | `Context.VERSION = "0.12.0"`, sezione `[0.12.0]` in `CHANGELOG.md` |
| Tag | `v0.12.0` sul commit 17bd732 del ramo `feature/librimela-content` |
| CI «CI e release» | run 47722029770: `check` e `release` riusciti |
| Release GitHub | `v0.12.0`, non bozza, non prerelease, **latest** |
| File | `tascabile-e-ink-v0.12.0.zip` e `.zip.sha256` (costruiti dalla CI) |
| `main` | **non ancora aggiornato**: il merge del ramo su `main` va chiesto all'utente |

Nota: lo ZIP costruito su Windows ha un hash diverso da quello della CI (Linux). L'hash che conta è
quello pubblicato con la release; il controllo in emulatore qui sotto lo ha verificato.

### Prova di aggiornamento (emulatore, profilo isolato nuovo `ko_home_iso_upd2`)

1. Installata la release **v0.11.1** (hash verificato con `sha256sum -c`) nel KOReader isolato;
   profilo nuovo con libreria e impostazioni di prova (tema Paper, nessun gateway).
2. Altro → Controlla aggiornamenti: «È disponibile Tascabile E-Ink 0.12.0 (installata: 0.11.1)»,
   con le note del CHANGELOG.
3. Installa: «Tascabile aggiornato alla versione 0.12.0 (SHA-256 verificato)».
   Il plugin installato coincide con il repository (in più solo LICENSE e THIRD_PARTY_NOTICES).
4. Riavvio: Altro mostra **v0.12.0**, tema **Mela**; «Continua a leggere» conserva One Piece
   (cap. 181, 10%) e Capes (#1, 2%).

Avvio senza ricopiare il plugin del repo: `NOSYNC=1 scripts/emu-iso.sh start …`.

### Installazione sul Kindle (07/12/2026, v0.12.1)

Su richiesta dell'utente («sostituisci la versione sul kindle rimuovendo ciò che è obsoleto»),
dal PC via cavo (MTP), non dall'aggiornamento interno all'app:

1. Scaricata la release **v0.12.1**, SHA-256 verificato con il file `.sha256` della release.
2. Sul Kindle c'era la **0.12.0-alpha.3**. Backup completo sul PC (`kindle-backup-2026-12-07/`
   accanto al repo, con `LEGGIMI.txt`): 72 file letti dal Kindle, 12 presi dalla release
   v0.12.0-alpha.3 verificata, perché la lettura MTP di quei file si bloccava.
3. La 0.12.1 ha gli stessi 84 file della alpha.3: nel plugin non c'era nulla di obsoleto da
   togliere. I 14 file cambiati sono stati sostituiti uno per uno (vecchio spostato sul PC, nuovo copiato).
4. Verifica con un processo nuovo: 84 file con le dimensioni della release; i 14 file cambiati,
   riletti dal Kindle, hanno lo stesso SHA-256 della release; `Context.VERSION = "0.12.1"`.
5. Non toccati: `koreader/settings/tascabile` (dati, gateway) e la cartella `Tascabile/` dei download.
6. Su richiesta dell'utente tolto anche il vecchio plugin **TachiKindle** (`tachikindle.koplugin`, 29 file,
   e `settings/tachikindle_progress.lua`), spostati nel backup sul PC.

Note tecniche MTP: `CopyHere` con «sì a tutto» **non sovrascrive** davvero i file sul Kindle
(riporta successo, ma restano i vecchi); rinominare una cartella non è supportato (0x8004A802).
Funziona: spostare il file vecchio sul PC (`MoveHere`) e poi copiare il nuovo.

### Non verificato

- Tascabile 0.12.1 usato sul Kindle vero dopo il riavvio di KOReader.
- Aggiornamento sul Kindle dall'app (Altro → Controlla aggiornamenti).
- Aggiornamento dalle 0.12.0-alpha (stessa logica di confronto, coperta dai test automatici).
