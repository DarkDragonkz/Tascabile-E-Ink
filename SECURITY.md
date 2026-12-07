# Sicurezza

Stato alla versione 0.25.0. I dettagli delle correzioni sono nel [`CHANGELOG.md`](CHANGELOG.md)
(0.24.0 e 0.25.0).

## Segnalare un problema

- Usa una segnalazione privata: scheda **Security** del repository
  [DarkDragonkz/Tascabile-E-Ink](https://github.com/DarkDragonkz/Tascabile-E-Ink/security),
  «Report a vulnerability» (GitHub Security Advisory). Se il pulsante non c'è, apri una issue
  senza dettagli tecnici chiedendo un contatto privato.
- **Non aprire issue pubbliche** per una vulnerabilità o per un token esposto.
- Non includere mai il tuo token né l'indirizzo del tuo Network Gateway, nemmeno nella
  segnalazione privata. Bastano versione di Tascabile, versione di KOReader, modello di Kindle
  e i passi per riprodurre il problema.
- Se il tuo token è finito in un posto pubblico: genera un token nuovo sul server, poi in
  Tascabile usa «Rimuovi indirizzo e token» e inserisci i valori nuovi.
- Le correzioni escono come nuova release. Aggiorna sempre all'ultima.

## Cosa protegge Tascabile

**Token del Network Gateway**
- Sta solo nelle impostazioni del plugin sul dispositivo (`koreader/settings/tascabile/`).
  Non entra nel codice, nei log, nei messaggi d'errore, nei backup della Libreria o nella diagnostica; il
  campo è mascherato.
- Va solo all'host e alla porta del gateway configurati, con una richiesta che non segue
  i reindirizzamenti.
- `gateway.txt`, se usato per l'importazione, viene eliminato dopo la lettura.
- «Rimuovi indirizzo e token» lo toglie anche dalla copia giornaliera `.bak` e, dalla 0.24.0,
  dalla copia `settings.lua.corrupt` lasciata da un file di impostazioni danneggiato.

**HTTPS**
- Solo `https://`. Dalla 0.25.0 ogni richiesta chiede la verifica del certificato
  (`verify = "peer"`) con il bundle di KOReader (`data/ca-bundle.crt`) o quello di sistema.
- Senza nessun bundle nessuna richiesta HTTPS parte (dalla 0.27.0 anche verso le fonti; prima
  solo Network Gateway e aggiornamenti): mai una richiesta non verificata, il token non viene
  inviato. I pacchetti di KOReader includono `data/ca-bundle.crt`.
- Certificato non valido e certificati mancanti hanno messaggi distinti.

**Indirizzi**
- Ogni URL è validato: niente credenziali nell'URL, porta 443 (più quella del gateway), host
  consentiti per ogni fonte, reindirizzamenti compresi (ogni salto è rivalidato).
- Indirizzi della rete locale rifiutati. Dalla 0.24.0 anche le forme numeriche abbreviate
  (`127.1`), intere, esadecimali e ottali e il multicast; dalla 0.26.0 anche gli host con il
  punto finale (`localhost.`). La rete CGNAT `100.64.0.0/10` resta consentita: serve per un
  Network Gateway raggiunto via Tailscale.

**File**
- Limiti di dimensione per pagine HTML, immagini, capitoli, copertine e pacchetti di
  aggiornamento; ogni immagine è controllata (JPEG, PNG, WebP, GIF) prima di entrare nel CBZ.
- Nomi di file ripuliti; percorsi controllati dentro le cartelle di Tascabile prima di scrivere
  o cancellare.
- CBZ scritti in un file temporaneo e verificati (CRC di ogni pagina) prima di prendere il nome
  definitivo. Dalla 0.24.0 un archivio con una directory centrale oltre 8 MB viene rifiutato
  prima di leggerla.
- I file di dati e i backup si leggono con un parser di soli dati: nessun codice viene
  eseguito. Un backup importato è controllato nello schema e nei riferimenti; dalla 0.24.0 i
  percorsi dei download non possono passare da `..` (dalla 0.26.0 sono ammessi i percorsi
  relativi, che sul Kindle sono la norma), e la promozione da lettura
  online cancella la copia di partenza solo se sta nella cache online.

**Aggiornamenti**
- Solo dalla release stabile più recente di questo repository su GitHub Releases, mai da un
  ramo, e sempre con conferma.
- Lo ZIP si installa solo se il suo SHA-256 coincide con il file `.sha256` della release e se
  la versione interna coincide con il tag. Percorsi dell'archivio filtrati; la cartella vecchia
  viene ripristinata in caso di errore.

**Nessuna telemetria.** Tascabile non raccoglie né invia dati personali.

## Limiti noti

- **Il file `.sha256` viene dalla stessa release dello ZIP, senza firma.** Protegge da un
  download corrotto, non da un account GitHub o da un workflow compromessi.
- **Il controllo del nome host** del certificato dipende dal LuaSec della build di KOReader
  (le build recenti lo fanno).
- **`text.is_inside` è un controllo testuale** del percorso: non risolve i link simbolici.
  Sul Kindle (`/mnt/us`, FAT) non ci sono link; su altri dispositivi è un limite da ricordare.
- **DNS che cambia risposta (rebinding).** Dalla 0.27.0 i nomi delle fonti e delle immagini
  vengono risolti prima della richiesta e quelli che puntano alla rete locale sono rifiutati.
  La connessione però risolve il nome di nuovo: un DNS che risponde in modo diverso le due
  volte non è coperto. Il Network Gateway dell'utente è escluso dal controllo.
- **Copertine:** 2 MB e, dalla 0.27.0, 10000 pixel per lato e 16 milioni di pixel, letti
  dall'intestazione. Un'intestazione che Tascabile non sa leggere passa a KOReader.
- **Backup di altri.** Un backup può ancora segnare come «importato» un file con un percorso
  fuori dalle cartelle di Tascabile; «Elimina file» su quel capitolo lo cancella dopo
  la conferma. Ripristina solo backup tuoi.
- **Il token è in chiaro** nel file delle impostazioni sul dispositivo, come le altre
  impostazioni di KOReader.
