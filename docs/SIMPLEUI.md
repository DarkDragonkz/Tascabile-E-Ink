# Tascabile nella barra di SimpleUI

> **Dalla v0.9.0 Tascabile si integra in SimpleUI da solo** (sezione qui sotto). I passi
> più in basso servono a creare la scheda «Fumetti e Manga» nella barra di SimpleUI e a
> darle l'icona di Tascabile.

## Integrazione automatica (v0.9.0)

Quando SimpleUI è attivo, Tascabile usa due API pubbliche di SimpleUI per i plugin
esterni (non modifica SimpleUI e non scrive le sue impostazioni):

1. **Barre di SimpleUI attorno a Tascabile** (`BarInjection` di `infra/sui_core`):
   toccando la scheda di Tascabile, Tascabile si apre tra la barra di stato e la barra
   delle schede di SimpleUI, con la sua scheda evidenziata. Le sezioni diventano schede
   nella barra del titolo, come «Library · Authors · Series · Tags» di SimpleUI:
   **Libreria · Novità · Esplora · Altro**. La Home di Tascabile non c'è: il suo posto lo
   prendono i moduli qui sotto; *Cronologia* è in **Altro**. Aspetto di SimpleUI: fondo
   bianco, carattere di SimpleUI, copertine con bordo nero e ombra, pallino nero con i
   capitoli nuovi, bandierina con la percentuale, pulsante nero e pulsanti grigi,
   «Pagina 1 di N». Toccando un'altra scheda di SimpleUI, Tascabile salva e si chiude.
2. **Moduli per la Home di SimpleUI** (`modules/moduleregistry`): in *Impostazioni di
   SimpleUI → Home Screen → Edit Home Screen Layout → pagina → Add Module*:
   - **Books → «Tascabile: fumetti e manga in lettura»**: fino a 5 copertine delle
     serie in lettura con percentuale e capitolo; tocco = riprende il capitolo,
     pressione lunga = apre la scheda della serie in Tascabile;
   - **Shortcuts → «Tascabile: azioni rapide»**: Cerca, Libreria, Novità, Download.
   La Home di SimpleUI non va a pagina da sola: se i moduli non entrano, spostane uno su
   un'altra pagina dal Layout Editor.

**Senza SimpleUI** (o con una versione senza queste API) Tascabile funziona come prima:
finestra propria con la sua Home, la barra in basso e gli stili A, B, C.

Provato nell'emulatore il 05/12/2026 con SimpleUI 3.1.1, su Colorsoft e Paperwhite:
apertura dalla scheda, schede in alto, Libreria, Novità, Altro con Cronologia, scheda
della serie, aggiunta dei due moduli dal menu di SimpleUI, tocco su una copertina del
modulo (il capitolo si riapre) e sulle azioni rapide, ritorno alla Home di SimpleUI.
Non ancora sul Kindle vero.


Con [SimpleUI](https://github.com/doctorhetfield-cmd/simpleui.koplugin) si può aggiungere
alla barra in basso (Libreria, Impostazioni, Home…) una scheda che apre Tascabile.
Non serve modificare né SimpleUI né Tascabile: si usa un'**azione rapida
personalizzata** di SimpleUI che apre il plugin.

Passaggi **provati nell'emulatore di KOReader il 30/11/2026** (SimpleUI 3.1.1,
Tascabile 0.5.0). Tra parentesi le voci inglesi che si vedono con KOReader in inglese.

1. Nella barra di SimpleUI tocca **Impostazioni** (Settings): si apre la finestra
   delle impostazioni di SimpleUI.
2. Scorri alla seconda pagina e apri **Azioni rapide** (Quick Actions) →
   **Azioni rapide personalizzate** (Custom Quick Actions) → **Crea azione rapida**
   (Create Quick Action).
3. Tipo di azione: **Plugin** → **Tascabile** (seconda pagina dell'elenco).
4. Nella finestra **Nuova Azione Rapida** cambia il **Nome** (es. "Fumetti" o
   "Fumetti e Manga") e **Salva**. Nell'elenco compare con l'azione `tascabile:open`.
5. Torna alle impostazioni: **Barre** (Bars) → **Barra di navigazione** (Navigation
   Bar) → **Schede** (Tabs) → **Aggiungi elemento** (Add Item) → scegli l'azione
   appena creata. La scheda compare subito nella barra. Le frecce ↑ ↓ spostano le
   schede, il cestino le toglie.

Note:

- SimpleUI ammette al massimo **6 schede**: con le 5 predefinite ne resta una.
- Un nome lungo viene troncato sotto l'icona ("Fumetti e…"): "Fumetti" entra intero.
- **Icona di Tascabile** (dalla v0.7.3; dalla v0.9.0 un volume manga con un personaggio in
  copertina): all'avvio Tascabile copia la sua icona in `koreader/settings/simpleui/sui_icons/
  tascabile.svg`, la cartella delle icone personali di SimpleUI, solo se SimpleUI è
  installato. Per usarla: **Impostazioni** di SimpleUI → seconda pagina → **Azioni
  rapide** → **Azioni rapide personalizzate** → matita accanto all'azione di
  Tascabile → **Icona** → **tascabile** → **Salva**. Provato nell'emulatore
  (30/11/2026): la scheda mostra l'icona con lo stesso spessore delle altre.
- In alternativa si può scegliere un simbolo Nerd Font oppure **Sfoglia…** e un
  altro file SVG.
- Chiudendo Tascabile con la **X** si torna a SimpleUI con la sua barra.
- L'azione resta salvata nelle impostazioni di SimpleUI anche dopo il riavvio e
  dopo un aggiornamento di Tascabile (usa il metodo `open` del plugin).
