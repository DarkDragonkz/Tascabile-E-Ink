# Checkpoint · revisione definitiva e finalizzazione (07/12/2026)

Versione attuale: **0.28.0** (release «latest»). Ramo `main` (prima `feature/librimela-content`,
unito con la PR #3). Ogni passo è un commit già pubblicato su GitHub. Dettaglio per requisito in
`COMPLETION_MATRIX.md`.

| Passo | Stato | Release |
|---|---|---|
| Riproduzione dei P0 e prove dell'audit | Fatto | |
| Capitoli, paginazione, ritorno dalla lettura, coda in pausa (N-01, N-02, N-03, N-07) | Fatto | 0.14.0 |
| Stati dei file e della cache, file mancanti o danneggiati, azioni massive, serie sul dispositivo, offline (N-04/05, N-06, N-08, N-09, N-10, N-13, N-14, N-15) | Fatto | 0.15.0 |
| Integrazione con LibriMela 4.2–4.4: tendina, scheda accesa, centro aggiornamenti, azioni e stati della Content API 1.1, «Impostazioni Tascabile» (I-01…I-06) | Fatto | 0.16.0 |
| Redesign dal mockup: scheda serie, elenco dei capitoli, trama e dettagli (§24–§26, V-06, V-12, V-13) | Fatto | 0.17.0 |
| Redesign dal mockup: Download Manager, Impostazioni a categorie, Cronologia, Esplora e chip (§22, §27–§29, N-11, N-12, V-01, V-02, V-07…V-09) | Fatto | 0.18.0 |
| Cataloghi e ricerca uniformi (resto di §23), finestre secondarie (§30, V-03…V-05, V-10, V-11), revisione tecnica e prestazioni (§31), avanzamento dell'aggiornamento (A32), raggio dei gruppi, matrice finale | Fatto | 0.19.0 |
| Release 0.19.0 pubblicata (latest), ordini di aggiornamento provati con LibriMela 4.9.2: prima LibriMela poi Tascabile (0.18.0 → 0.19.0 dall'app), prima Tascabile poi LibriMela (4.4.0 → 4.9.2); dati identici | Fatto | 0.19.0 |
| LibriMela 4.10.0 (UI API 1.5): richieste 7, 8, 10–12 usate; release pubblicata (latest), ordini di aggiornamento provati con LibriMela 4.10.0, dati identici | Fatto | 0.20.0 |
| Icona download di LibriMela 4.10.1; release pubblicata (latest), ordini di aggiornamento provati con LibriMela 4.10.1, dati identici | Fatto | 0.20.1 |
| Immagini dal Network Gateway per ogni fonte con `images: true` (Read Comics Online), stato aggiornato a «Verifica» e prima del capitolo | Fatto | 0.21.0 |
| Collaudo reale con il Network Gateway di prova (Download Manager, coda e lettura online, riposo e risveglio, file da riscaricare, ritorno da LibriMela, Libreria autonoma, orizzontale, backup e OTA, gateway non disponibile); difetti trovati corretti | Fatto | 0.22.0 |
| Limite dell'attesa della coda con il dispositivo in rete; ordini di aggiornamento provati con LibriMela 4.10.1 | Fatto | 0.22.1 |
| Finalizzazione: coda con interruttori per rete, gateway e fonte, attese per capitolo; avvisi lunghi scorrevoli; stato e parole dei comics in italiano; Libreria «N in cache»; prestazioni della Libreria; luacheck in CI (0 avvisi), `tests/bench.lua` | Fatto | 0.23.0 |
| Sicurezza: indirizzi locali in forme insolite, percorsi dei backup, directory centrale dei CBZ, token nella copia `.corrupt` | Fatto | 0.24.0 |
| Certificati HTTPS sempre verificati, diagnostica della verifica del gateway, risposte di una configurazione superata ignorate, 8 funzioni mai chiamate tolte | Fatto | 0.25.0 |
| Documenti di contributo e sicurezza (`CONTRIBUTING.md`, `SECURITY.md`, modelli di issue e PR); documenti aggiornati alla 0.25.0 | Fatto | dopo la 0.25.0 |
| Correzioni della revisione indipendente (backup con percorsi relativi sul Kindle, `UPSTREAM_*` per fonte, errori TLS delle fonti, gateway cambiato, rete di Tailscale) e report finali (`FINAL_AUDIT.md` e altri) | Fatto | 0.26.0 |
| Verifiche finali dopo la revisione esterna: HTTPS mai senza verifica, DNS verso la rete locale, copertine in pixel, resti di un aggiornamento, «capitolo N di M», «Trama e dettagli» in orizzontale, OTA nei due ordini con LibriMela 4.10.8 | Fatto | 0.27.0 |
| Riconciliazione con LibriMela 4.10.10: T-01…T-06 corrette, T-03 già fatta, C3 con Alfa rifatta (T-07, INV-061), INV-060 non riprodotta, segnalazione 14 corretta da LibriMela, OTA nei due ordini con le ultime release | Fatto | 0.28.0 |
| Prova sul Kindle dopo l'aggiornamento (nessuna versione dalla 0.12.0 alla 0.28.0 è stata provata sul dispositivo) | Dell'utente, da fare | |

## Storico · design «Mela»

Ramo `feature/librimela-content`. Ogni passo è un commit già pubblicato su GitHub.

| Passo | Stato | Commit |
|---|---|---|
| Inventario delle interfacce (`UI_AUDIT.md`), emulatore isolato (`scripts/emu-iso.sh`) | Fatto | b8a9035 |
| Componenti Mela, tema Mela predefinito, scheda serie | Fatto | 2f7eedf |
| Esplora, pagina della fonte, Altro a gruppi | Fatto | vedi `git log` |
| Download e Novità a gruppi; niente «Pagina 1 di 1» | Fatto | vedi `git log` |
| Home autonoma; trama non ripetuta nella scheda | Fatto | vedi `git log` |
| Prove in emulatore (LibriMela alpha.12 e alpha.11, autonoma, Paperwhite, notte, SimpleUI) | Fatto | `TEST_RESULTS.md` |
| Documenti di sviluppo e screenshot | Fatto | questo commit |
| Release 0.12.0 e prova di aggiornamento | Vedi `RELEASE_STATUS.md` | |

## Decisioni

- **Il design Mela è lo stile «Libreria» (A)**, il predefinito, e quello interno dentro LibriMela.
  Scaffale (B) e Indice (C) non cambiano. Dentro SimpleUI resta lo stile di SimpleUI.
- **Tema Mela predefinito.** Chi aveva lo stile Libreria con il tema Paper (il vecchio predefinito)
  passa a Mela **una volta sola** (`Settings._mela_once`, chiave `mela_v012`). Chi sceglie di nuovo
  Paper lo tiene. Nessun aumento dello schema: si può tornare a una versione precedente.
- **Colore di richiamo (0.17.0).** L'arancione di LibriMela (`#E8590C`, `UI.ACCENT`) solo con il
  rendering a colori, dipinto con `colorblitFromRGB32` (`C.tint`) perché i FrameContainer riducono i
  colori al grigio; in modalità notte già invertito. In bianco e nero resta l'inchiostro in grassetto.
  Paper e Scuro usano il loro verde, High Contrast e SimpleUI nessun colore.
- **Widget di LibriMela quando l'API li offre** (UI API 1.3+: fogli, conferme, avvisi, campi di
  testo, gruppi, interruttori, stati vuoti), altrimenti ricostruiti da Tascabile con lo stesso aspetto
  (`LIBRIMELA_API_REQUESTS.md`).
- **Finestre di KOReader sostituite (0.19.0).** PathChooser, TextViewer e QRMessage diventano pagine o
  finestre di Tascabile (`screens/files.lua`, `screens/textpage.lua`, `Sheet.qr`), con l'aspetto dello
  stile in uso (anche SimpleUI). Restano di KOReader solo i messaggi del lettore e l'errore di
  apertura (fuori dalla finestra di Tascabile; LibriMela li ridisegna) e i campi di testo
  (`InputDialog`, ridisegnato da LibriMela).
