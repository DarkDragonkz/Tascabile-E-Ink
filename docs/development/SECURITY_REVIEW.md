# Revisione di sicurezza · finalizzazione

Data: 07/12/2026. Ambito: tutto `tascabile.koplugin/` alla 0.23.0. Le correzioni sono uscite nella 0.24.0
e nella 0.25.0. La politica per chi segnala un problema è in [SECURITY.md](../../SECURITY.md).

## Metodo

Sono stati seguiti i punti in cui Tascabile riceve dati dall'esterno:
- pagine e JSON delle fonti;
- risposte del Network Gateway;
- CBZ scaricati e importati;
- backup importati;
- file delle impostazioni;
- `gateway.txt`;
- pacchetti di aggiornamento da GitHub.

Per ognuno si è cercato un percorso concreto verso uno di questi danni:
- lettura di indirizzi locali;
- cancellazione o scrittura di file fuori dalle cartelle di Tascabile;
- esaurimento della memoria;
- esposizione del token;
- esecuzione di codice.

Nessun dato viene eseguito come Lua. Impostazioni e libreria si leggono con
`serialize.decode`, un parser proprio senza `load`.

## Problemi trovati e correzioni

| ID | Gravità | Problema | Correzione | Release | Test |
|---|---|---|---|---|---|
| SEC-001 | Bassa | Le fonti possono indicare URL di immagini su qualunque host pubblico. Il controllo degli IP locali riconosceva solo 4 ottetti decimali: forme come `127.1`, `2130706433`, `0x7f000001` e `0177.0.0.1`, accettate dai resolver, passavano | `is_private_host` accetta come IP solo 4 ottetti decimali senza zeri iniziali e ≤ 255; il resto delle forme numeriche è rifiutato. Rifiutati anche multicast/riservati (≥ 224). Dalla 0.26.0 il punto finale (`localhost.`) è tolto prima del controllo; la rete CGNAT 100.64/10, rifiutata nella 0.24.0, è di nuovo ammessa perché un gateway raggiunto via Tailscale ha un indirizzo lì | 0.24.0, 0.26.0 | `test_util` (13 host) |
| SEC-002 | Bassa | Un backup importato poteva contenere percorsi relativi o con `..`. La promozione di un capitolo letto online cancellava il file di partenza ovunque fosse | Nel backup: percorsi senza `..`. La 0.24.0 chiedeva anche percorsi assoluti, ma sul Kindle la cartella dati è «.» e le copie online hanno percorsi relativi: la 0.26.0 li ammette di nuovo. La promozione cancella solo dentro la cache online | 0.24.0, 0.26.0 | `test_storage`, `test_downloads` |
| SEC-003 | Bassa | La directory centrale di un CBZ veniva letta tutta in memoria, qualunque fosse la dimensione dichiarata | Limite di 8 MB (`zip.MAX_CENTRAL_DIRECTORY`) | 0.24.0 | `test_downloads` |
| T4 | Bassa | Dopo un file di impostazioni danneggiato, `settings.lua.corrupt` conservava il token anche dopo «Rimuovi indirizzo e token» | La copia danneggiata viene tolta se contiene il token che si sta sostituendo, o (dalla 0.26.0) un token qualsiasi quando il gateway viene tolto; altrimenti resta per la diagnosi | 0.24.0, 0.26.0 | `test_gateway` |
| REV | Media | Revisione indipendente del codice della 0.25.0 (vedi [FINAL_AUDIT.md](FINAL_AUDIT.md)): 8 problemi, tra cui la regressione dei backup sul Kindle (SEC-002), la rete di Tailscale bloccata (SEC-001), gli errori TLS delle fonti trattati come attese di rete | Tutti corretti | 0.26.0 | `test_util`, `test_storage`, `test_downloads`, `test_http`, `test_gateway` |
| SEC-004 | Bassa | Senza nessun bundle di certificati le richieste alle fonti partivano senza verifica (come in KOReader) | Nessuna richiesta HTTPS senza bundle; messaggio che indica `data/ca-bundle.crt` | 0.27.0 | `test_http` |
| SEC-005 | Bassa | Un nome pubblico che risolve a un indirizzo della LAN (`*.nip.io`) passava il controllo degli URL | `Http:_check_dns`: risoluzione prima della richiesta (fonti, immagini, GitHub), risposta ricordata 5 minuti; gateway escluso, Tailscale ammessa | 0.27.0 | `test_http` |
| SEC-006 | Bassa | Copertine limitate solo in byte: un file piccolo può dichiarare un'immagine enorme | Limite in pixel letto dall'intestazione prima della decodifica | 0.27.0 | `test_gateway_images` |
| T1 | Media | `ssl.https` delle build di KOReader fino alla v2026.07 usa `verify = "none"` se non si chiede altro: un Wi-Fi ostile poteva leggere il token del gateway o servire un falso aggiornamento | `transport_koreader.lua` chiede sempre `verify = "peer"` con `data/ca-bundle.crt` o la CA di sistema. Senza bundle, le richieste `verified` (gateway, aggiornamenti) non partono | 0.25.0 | `test_http`, `test_gateway`; runtime di KOReader in WSL |

### Prova di T1 nel runtime di KOReader

Prova con `luajit` della copia isolata di KOReader v2026.07.2-363, con il trasporto di Tascabile:

| Indirizzo | Esito |
|---|---|
| GitHub API | 200 |
| `self-signed.badssl.com` | «certificate verify failed» |
| `expired.badssl.com` | «certificate verify failed» |
| `wrong.host.badssl.com` | «hostname does not match certificate» |
| Gateway di prova, con la sua CA | 200 |
| Gateway di prova, senza la sua CA | «certificate verify failed» |

## Rischi residui accettati

| ID | Rischio | Perché resta |
|---|---|---|
| T2 | Lo sha256 dell'aggiornamento viene dalla stessa release di GitHub: protegge dalla corruzione, non da un account compromesso | Una firma richiede una chiave e un processo di rilascio che il progetto non ha. Con T1 il canale è autenticato |
| T3 | Le pagine dei capitoli (fino a 30 MB) sono limitate in byte, non in pixel. Le copertine dalla 0.27.0 anche in pixel (10000 per lato, 16 milioni), letti dall'intestazione; un'intestazione illeggibile passa | Le pagine le decodifica il lettore di KOReader, con i suoi limiti; le tavole verticali dei webtoon sono legittimamente molto alte |
| T5 | `is_inside` confronta i percorsi come testo e non segue i link simbolici | Sul Kindle la memoria utente è FAT/exFAT, senza link simbolici |
| DNS | Dalla 0.27.0 i nomi di fonti, immagini e GitHub che risolvono verso la LAN sono rifiutati. Resta il rebinding: il DNS risponde in modo diverso al controllo e alla connessione | Il trasporto di KOReader risolve il nome da sé; connettersi all'indirizzo controllato romperebbe la verifica del nome nel certificato. Il Network Gateway è escluso perché è un indirizzo scelto dall'utente, anche in LAN |
| Token | Il token è in chiaro in `settings.lua` sul Kindle | Il Kindle non ha un portachiavi utilizzabile da KOReader; chi ha accesso al file system ha comunque il dispositivo |
| Host | Il controllo del nome host dipende dal LuaSec della build di KOReader (le build recenti lo fanno; le vecchie verificano solo la catena) | Non si può correggere da un plugin |

## Cosa non è cambiato

- Nessun dato utente cancellato o migrato per la sicurezza.
- La 0.24.0 rifiutava i backup con percorsi relativi: sul Kindle questo bloccava anche i backup della
  Libreria con capitoli letti online (la cartella dati di KOReader è «.»). La 0.26.0 rifiuta solo
  i percorsi con `..`. Nessun dato è andato perso: il backup non partiva e lo diceva.
