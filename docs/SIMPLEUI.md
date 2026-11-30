# Tascabile nella barra di SimpleUI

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
- **Icona**: nella stessa finestra si può scegliere un simbolo Nerd Font oppure
  **Sfoglia…** e un file SVG, per esempio quelli di Tascabile in
  `koreader/plugins/tascabile.koplugin/icons/` (`library.svg`, `explore.svg`).
- Chiudendo Tascabile con la **X** si torna a SimpleUI con la sua barra.
- L'azione resta salvata nelle impostazioni di SimpleUI anche dopo il riavvio e
  dopo un aggiornamento di Tascabile (usa il metodo `open` del plugin).
