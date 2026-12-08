# Network Gateway (facoltativo)

Tascabile E-Ink può usare il **Tascabile Network Gateway** dell'utente (lo stesso
servizio della versione Paperback) per le fonti protette da Cloudflare. Il gateway è
un server personale: scarica le pagine HTML della fonte con i cookie ottenuti da
FlareSolverr e le restituisce al Kindle. FlareSolverr resta privato sul server e
Tascabile non lo contatta mai.

Contratto di riferimento: `docs/NETWORK_GATEWAY.md` del progetto Tascabile (branch
`feat/gateway-flaresolverr-batcave`, PR #28, commit `e0a69df`). La rotta delle
immagini (`POST /v1/sources/{id}/image`) è nel branch `feat/gateway-images` del
progetto Tascabile (commit `ebecb77`, 30/11/2026).

## Configurazione sul Kindle

In *Altro*, sezione del Network Gateway:

1. **Network Gateway (facoltativo)** (indirizzo): `https://server[:porta]`, senza percorso. Solo HTTPS con certificato
   valido (verificato da KOReader); la porta indicata è ammessa solo per quell'host.
2. **Token del Network Gateway**: 64 caratteri esadecimali. Non viene mai mostrato (appare solo
   "Impostato"), né scritto in registri o messaggi d'errore.
3. **Verifica il Network Gateway**: chiama `/healthz` e `/v1/status` e mostra le fonti del
   registro, quali scaricano anche le immagini e se Read Comics Online è attiva. Se
   BatCave è attiva ma il server non ha la rotta delle immagini, lo dice.
4. **Rimuovi indirizzo e token del Gateway**: li cancella anche dalla copia di sicurezza
   giornaliera delle impostazioni.

### Dal PC, con un file (consigliato per il token)

1. Crea un file di testo `gateway.txt` (modello: `docs/gateway.txt.esempio`):

   ```text
   indirizzo = https://server:porta
   token = <64 caratteri esadecimali>
   ```

2. Collega il Kindle e copialo in `koreader/settings/tascabile/gateway.txt`.
3. Apri Tascabile. Il plugin legge il file e lo elimina prima di applicare le
   impostazioni, perché contiene il token in chiaro. Se la rimozione, la convalida
   o il salvataggio falliscono, un messaggio indica l'errore e la configurazione
   precedente resta attiva.
4. *Altro → Verifica il Network Gateway*.

Non mettere `gateway.txt` nella cartella del plugin (viene sostituita a ogni
aggiornamento) né in un repository.

Senza indirizzo **e** token il gateway è spento: nessuna richiesta lascia il Kindle
verso il server e Read Comics Online mostra l'avviso di sempre.

Indirizzo e token **non stanno mai** nel codice, negli esempi o nei test (che usano
`gateway.example.test` e un token finto). Sul Kindle stanno in
`koreader/settings/tascabile/settings.lua`, come le altre impostazioni.

## Come funziona

| Cosa | Dove passa |
| --- | --- |
| Pagine HTML di Read Comics Online (elenchi, ricerca, scheda, capitolo) | `POST /v1/sources/readcomicsonline/fetch` con `Authorization: Bearer …` |
| Pagine HTML e API di BatCave (home, più votati in POST, ricerca, scheda, `reader/getChapterData` in POST JSON) | `POST /v1/sources/batcave/fetch` |
| Immagini di BatCave (pagine `img.batcave.biz`, copertine `batcave.biz/uploads`) | `POST /v1/sources/batcave/image` con `{"url": "…"}`: la risposta è l'immagine (fino a 12 MiB) |
| Immagini di Read Comics Online | Direttamente dal Kindle (`cdn.readcomicsonline.ru`), salvo che `/v1/status` dica `"images": true` per `readcomicsonline`: allora passano dalla rotta immagini come per BatCave |
| MangaWorld, WeebCentral | Sempre diretti: non usano il gateway |

- Header inoltrati: solo `Accept`, `Content-Type`, `X-Requested-With` e `Referer` della
  fonte (il gateway scarta gli altri e mette cookie e User-Agent).
- Attesa fino a 60 s per richiesta (il primo caricamento dopo un rinnovo dei cookie
  può durare decine di secondi; il gateway arriva a 75 s per il rinnovo).
- **Nessun nuovo tentativo**: qualsiasi errore (token, verifica non superata, solver
  in pausa con `Retry-After`, limite di richieste, gateway irraggiungibile, risposta non
  valida) diventa un messaggio chiaro nella schermata della fonte.
- Il gateway condivide con l'iPhone il limite del token (24 richieste di fila, 120 al
  minuto). Tascabile fa una richiesta alla volta e al massimo una al secondo verso
  Read Comics Online. Le immagini hanno un limite a parte sul server (48 di fila, 300
  al minuto) e Tascabile le scarica una alla volta.
- Immagini: il Kindle chiede al gateway solo indirizzi degli host immagini della fonte;
  il server accetta solo i percorsi del suo registro (`images`). Il file arriva su disco
  e viene controllato (JPEG, PNG, WebP, GIF); su errore non resta nessun file parziale.
  Un server senza la rotta delle immagini risponde `INVALID_REQUEST` e Tascabile chiede
  di aggiornarlo.

Codice: `tascabile/network/gateway.lua`, instradamento in `sources/base.lua`
(`gateway_id` della fonte; `gateway_images` per le immagini, usato da
`Base:download_image`, dal worker dei download e dalle copertine tramite
`Context:gateway_image_owner`), impostazioni in `ui/screens/more.lua`. Test:
`tests/test_gateway.lua`, `tests/test_batcave.lua`.

## Verifica e diagnostica (dalla 0.25.0)

*Altro → Verifica il Network Gateway* fa due passi: `GET /healthz` (server raggiungibile)
e `GET /v1/status` (token accettato, fonti del registro). Se un passo non riesce, il
messaggio dice quale, cosa ha risposto il server e il codice (`UNAUTHORIZED`,
`HTTP_502`…); non contiene mai il token né le intestazioni della richiesta.

- **Risposte di una configurazione superata:** una verifica, un controllo della fonte
  o un download partiti prima di cambiare indirizzo o token non aggiornano lo stato
  delle immagini: la risposta riguarda il server di prima.
- **Capacità:** lo stato delle immagini (`images` per fonte) vale 6 ore; poi viene
  riletto prima di un capitolo. Una fonte assente dal registro ha stato "non noto" e
  Tascabile usa il comportamento predefinito della fonte.
- **Risposte malformate:** JSON non valido, campi del tipo sbagliato o un'immagine che
  non è JPEG/PNG/WebP/GIF diventano "Risposta non valida dal Network Gateway", senza
  nuovi tentativi.

### Contratto proposto al server (compatibile)

Il server attuale non dichiara una versione. Tascabile legge, se c'è, un campo
facoltativo `"protocol"` (intero da 1 a 999) in `/v1/status` e lo mostra nella verifica;
un valore assente o non valido viene ignorato, quindi i server di oggi continuano a
funzionare. Proposta per il progetto del gateway (non applicata da qui):

```json
{ "ok": true, "protocol": 1, "sources": [ { "id": "batcave", "enabled": true, "images": true } ] }
```

Aumentare `protocol` solo per modifiche incompatibili della busta `fetch`/`image`.

## Lato server: accesso ad AniList con il QR (proposta, da fare nel progetto del gateway)

Il Kindle non ha un browser comodo per l'accesso OAuth di AniList. Tascabile E-Ink
chiede quindi al gateway un codice, lo mostra come QR, e il telefono completa l'accesso
su AniList; il gateway riceve il token e lo consegna al Kindle una volta sola. Il client
è già pronto (`network/gateway.lua`, `ui/screens/anilist.lua`); il server attuale non ha
queste rotte e risponde `404`: Tascabile lo dice («Il tuo Network Gateway non ha ancora
l'accesso ad AniList: usa il file anilist.txt») e propone il file.

| Rotta | Autenticazione | Risposta |
| --- | --- | --- |
| `POST /v1/anilist/login` (corpo `{}`) | token del gateway | `{ "code": "AB12-CD", "url": "https://<gateway>/a/AB12-CD", "expiresIn": 600 }` |
| `GET /v1/anilist/login/{code}` | token del gateway | `{ "status": "pending" }`, `{ "status": "done", "accessToken": "…" }` oppure `{ "status": "expired" }`; `404` = scaduto |

Comportamento richiesto al server:

- `code`: lettere, cifre e `-`; `url` solo `https://` (Tascabile rifiuta il resto);
  scadenza consigliata 10 minuti.
- `url` apre una pagina del gateway che reindirizza a
  `https://anilist.co/api/v2/oauth/authorize?client_id=<id>&redirect_uri=<gateway>/v1/anilist/callback&response_type=code&state=<code>`;
  il callback scambia il `code` di AniList con il token (`POST https://anilist.co/api/v2/oauth/token`,
  con il `client_secret` che resta sul server) e lo tiene in memoria legato a `state`.
- Il token si consegna **una volta sola** con `status: "done"`, poi il codice si cancella.
  Niente token nei log.
- Il Kindle chiede ogni 4 secondi finché il codice è valido.

Dopo l'accesso il Kindle parla direttamente con `graphql.anilist.co` (il gateway non
serve per la sincronizzazione). Il token AniList dura un anno e non si rinnova: alla
scadenza Tascabile chiede di ricollegarsi.

Senza queste rotte: file `anilist.txt` copiato con il cavo in
`koreader/settings/tascabile/` (una riga con il token, oppure `token=…`, oppure
l'indirizzo completo `…#access_token=…`); Tascabile lo legge, lo salva e lo cancella.

## Lato server: aggiornare il gateway per le immagini

La rotta delle immagini è nel progetto Tascabile, branch `feat/gateway-images`. Sul
server: aggiornare i sorgenti e
`docker compose build --pull` + `docker compose up -d`. Caddy non va toccato:
`/v1/sources/*` copre già `/image`. Poi *Altro → Verifica il Network
Gateway* deve mostrare "batcave — attiva, immagini comprese".

## Lato server: aggiungere Read Comics Online

Oggi (30/11/2026) il registro del gateway contiene solo `batcave`: finché
`readcomicsonline` non è nel registro e in `GATEWAY_SOURCES`, Tascabile riceve
`404 UNKNOWN_SOURCE` e lo dice ("Questa fonte non è nel registro del tuo Network
Gateway"). La voce va aggiunta nel progetto Tascabile (non da qui), seguendo
"Aggiungere una fonte" della sua documentazione. Richieste che Tascabile E-Ink invia:

| Campo | Valore per Tascabile E-Ink |
| --- | --- |
| `id` | `readcomicsonline` |
| `hosts` | `readcomicsonline.ru` (anche `www.readcomicsonline.ru` se il sito reindirizza) |
| Regole (solo `GET`) | `/comic-list?sort=latest\|views\|az&page=N`; `/advanced-search?name=<testo>&page=N`; `/comic/<slug>`; `/comic/<slug>/<capitolo>` |
| Warm-up | `https://readcomicsonline.ru/` |
| Marker della pagina vera | `<title>` che contiene `Read Comics Online` |
| Header | `Referer: https://readcomicsonline.ru/` |

Le pagine dei capitoli contengono già gli indirizzi delle immagini (`#reader-all`):
non servono API aggiuntive. Se Paperback usa altre richieste per questa fonte, il
registro può includerle: Tascabile E-Ink usa solo quelle sopra.

## Verifiche fatte (30/11/2026)

- 88 test automatici, di cui 6 sul gateway (contratto, header, errori, token mai negli
  errori né nei campi, impostazioni, pulizia della copia di sicurezza).
- Dal runtime di KOReader in WSL verso il gateway reale: `/healthz` → ok (HTTPS sulla
  porta dedicata, certificato verificato), `/v1/status` con un token finto → 401
  mostrato come "token rifiutato".
- Nell'emulatore: inserimento di indirizzo e token, "Impostato" al posto del token,
  verifica con token finto → messaggio chiaro, token assente dal registro di KOReader,
  rimozione → nessuna traccia nelle impostazioni.
- **Non verificato**: una richiesta `fetch` riuscita (serve il token vero e la fonte nel
  registro) e il comportamento dal Kindle.

## Verifiche della rotta immagini (30/11/2026, v0.6.0)

- Test automatici (98 in tutto): pagine di un capitolo BatCave (37) scaricate solo dal
  gateway, mai dirette; busta `{url}` con il token; errori (rotta mancante, verifica
  non superata, limite con `Retry-After`, 404, risposta non immagine, timeout) con una
  sola richiesta e nessun file parziale; indirizzi fuori dagli host della fonte
  rifiutati prima della rete; copertine BatCave dal gateway e copertine MangaWorld
  dirette.
- Lato server (progetto Tascabile): 31 test del gateway, compresi download con i cookie
  della sessione, un solo rinnovo, URL rifiutati e nessun ciclo sulla verifica.
- Emulatore con il **gateway reale non ancora aggiornato**: "Verifica connessione"
  segnala che il gateway non scarica ancora le immagini; aprendo un capitolo BatCave le
  immagini vanno alla rotta del gateway (nessuna richiesta diretta) e compare il
  messaggio "aggiorna e ricostruisci il gateway"; token assente dal registro.
- Emulatore con il **gateway reale aggiornato** (Docker e Caddy dell'utente, stesso
  giorno): "Verifica connessione" mostra "batcave — attiva, immagini comprese"; le
  copertine degli ultimi aggiornamenti arrivano dal gateway; "Capes (2025-)", Issue 1
  si apre nel lettore nativo (34 pagine, pagine interne a colori corrette); nessuna
  traccia del token nel registro di KOReader.
- **Non verificato**: dal Kindle vero (Colorsoft e Paperwhite).
