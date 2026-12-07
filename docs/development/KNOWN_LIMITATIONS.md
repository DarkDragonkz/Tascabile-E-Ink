# Limiti noti · Tascabile E-Ink 0.26.0

Data: 07/12/2026. Cosa resta aperto alla fine della finalizzazione, e perché.

## Da verificare sul Kindle

Nessuna di queste voci è dichiarata superata. Tutte le prove della finalizzazione sono state fatte
nell'emulatore di KOReader (WSL) e con i test automatici. Dalla v0.3 non c'è una prova d'uso
registrata su un Kindle vero.

| # | Verifica | Su quale dispositivo | Cosa guardare |
|---|---|---|---|
| K1 | Aggiornamento dall'app (OTA) alla release più recente (0.28.0) e riavvio automatico di KOReader (nell'emulatore riuscito nei due ordini con LibriMela 4.10.10) | Colorsoft | La release si scarica, lo sha256 torna, KOReader si riavvia e Tascabile riparte |
| K2 | HTTPS con la verifica dei certificati (0.25.0; dalla 0.27.0 nessuna richiesta senza bundle) | Colorsoft e Paperwhite | Le fonti si aprono; «Verifica il Network Gateway» riesce; «Controlla aggiornamenti» riesce. Se compare «Certificati di sistema non trovati», la build di KOReader non ha `data/ca-bundle.crt` |
| K3 | Download dalle fonti reali (MangaWorld, WeebCentral, BatCave e Read Comics Online tramite gateway) | Colorsoft | Un capitolo per fonte, tempi e memoria |
| K4 | Wi-Fi che cade e riposo/risveglio durante un download | Colorsoft | La coda aspetta («In attesa della rete»), al risveglio riparte, nessun capitolo «non riuscito» |
| K5 | Fonte irraggiungibile con il Wi-Fi acceso | Colorsoft | Gli altri capitoli continuano; la riga «X non risponde: riprova tra N minuti» |
| K6 | Network Gateway vero: pagine e immagini di BatCave e Read Comics Online | Colorsoft | Copertine e tavole dal gateway, token mai nei registri |
| K7 | Lettore: destra-sinistra, doppie pagine divise, ripresa della pagina, capitolo successivo, fine capitolo, uscita | Colorsoft | Come nell'emulatore |
| K8 | Resa di palette, colore di richiamo, notte e refresh sul Kaleido; ghosting | Colorsoft | Leggibilità del grigio e dell'arancione |
| K9 | Paperwhite fisico (bianco e nero, 1236×1648) | Paperwhite | Home, Libreria, scheda, Download, lettore |
| K10 | Integrazione con LibriMela 4.10.10: Riprendi, Libreria (anche in orizzontale), menu di una serie con «Segna tutto come letto» ed «Elimina capitoli scaricati», filtro «File locali», ordine «Aggiornati», Cerca, Altro › Aggiornamenti, ritorno dalla lettura da Alfa | Colorsoft | Come in `Tascabile_Final/p0` e `final28` |
| K11 | Tastiera a schermo nei campi (ricerca, «Vai al numero», token) | Colorsoft | Il campo del token resta mascherato |
| K12 | Tempi, memoria e batteria | Entrambi | Vedi [PERFORMANCE_REPORT.md](PERFORMANCE_REPORT.md) |
| K13 | Backup e ripristino della Libreria con capitoli letti online (0.26.0) | Colorsoft | Il backup riesce con i percorsi relativi del Kindle; il ripristino ritrova i file |

## Limiti di funzionamento

- **Download dalle fonti reali non provati dalla 0.13.** È una scelta del progetto: le prove usano
  il gateway di prova e le fixture locali.
- **Read Comics Online solo tramite Network Gateway.** Senza gateway la fonte chiede una verifica
  Cloudflare a ogni pagina, che Tascabile non aggira.
- **Serie locali legate al percorso.** La chiave di una serie importata da una cartella contiene il
  percorso. Se la cartella si sposta, la serie va ricontrollata (pulsante «Ricontrolla»): numeri e
  progressi tornano. Visto nelle prove con un profilo copiato (`compat/e03`, `e05`).
- **Nomi dei CBZ già scaricati.** Contengono l'etichetta della fonte («Issue 005»). Dalla 0.26.0 il
  titolo nel ComicInfo dei nuovi download è in italiano; i file vecchi restano come sono.
- **Ripristino dopo un aggiornamento interrotto.** L'aggiornamento cambia cartella con due
  rinomine consecutive. Se KOReader si spegne proprio tra le due resta solo
  `tascabile.koplugin.old`: KOReader carica soltanto le cartelle che finiscono in `.koplugin`,
  quindi Tascabile non parte e nessun suo codice può ripararsi; la copia va rinominata a mano
  (`STATO.md`, punto 4). Sul FAT del Kindle non esiste uno scambio atomico di cartelle. Se invece
  si spegne dopo il cambio, mentre cancella la copia vecchia, dalla 0.27.0 la pulizia avviene da
  sola all'avvio successivo.
- **Fuori dagli stili Mela e LibriMela** (Scaffale, Indice, SimpleUI) menu, conferme e avvisi sono
  le finestre di KOReader.
- **Campo del token** come `InputDialog` di KOReader anche dentro LibriMela: l'API di LibriMela non
  ha campi password.
- **Libreria della SimpleUI**: mostra le serie di Tascabile solo con la patch di SimpleUI, che non
  è conservata in questo repository.
- **Interfaccia solo in italiano.**

## Limiti di sicurezza

Dettagli in [SECURITY_REVIEW.md](SECURITY_REVIEW.md).

- Lo sha256 degli aggiornamenti viene dalla stessa release: non c'è una firma.
- Il controllo del nome host dei certificati lo fa solo il LuaSec delle build recenti di KOReader.
- Senza un bundle di certificati nessuna richiesta HTTPS parte (0.27.0): le fonti non si aprono
  finché KOReader non ha di nuovo `data/ca-bundle.crt`.
- I nomi che puntano alla rete locale sono rifiutati (0.27.0), ma un DNS che cambia risposta tra
  il controllo e la connessione (rebinding) non è coperto: servirebbe connettersi all'indirizzo
  controllato, cosa che il trasporto di KOReader non permette mantenendo la verifica del nome nel
  certificato.
- Copertine: un'intestazione che Tascabile non sa leggere passa alla decodifica di KOReader.
- Token in chiaro nelle impostazioni sul dispositivo.

## Limiti delle prove

- I test dell'interfaccia usano stub di KOReader: provano struttura e testi, non aspetto, font o
  tempi reali.
- Su Windows con `lupa` alcuni test di `test_storage` e `test_downloads` falliscono (rinomine e
  percorsi). In CI (Linux, LuaJIT) e in WSL passano tutti.
- Paperwhite in bianco e nero è simulato con «Colori: bianco e nero» di Tascabile alla
  risoluzione del Paperwhite: l'emulatore disegna sempre a colori.
- Stili Scaffale e Indice non ripresi nell'emulatore dopo la 0.20.

## Dipende da LibriMela

Nessuna voce realizzabile resta aperta (riconciliazione con LibriMela 4.10.10, 08/12/2026):

- **T-01…T-06** (le richieste di LibriMela a Tascabile): fatte nella 0.28.0; T-03 era già
  esportato.
- **T-07 / INV-061** (ritorno C3 da Alfa): prova rifatta nell'emulatore (`final28/r16`–`r23`);
  resta la prova sul Kindle.
- **INV-060** (due «Esplora»): non riprodotta nemmeno con due copie di Tascabile caricate
  (`final28/r24`); resta la K-12 di LibriMela, da osservare sul Kindle.
- **Segnalazioni 13 e 14:** corrette da LibriMela (4.10.6 e 4.10.10) e verificate
  nell'emulatore; restano da guardare sul Kindle in orizzontale.
