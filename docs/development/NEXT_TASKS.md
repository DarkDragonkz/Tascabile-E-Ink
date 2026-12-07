# Prossimi passi · design «Mela»

In ordine di valore. Riferimenti alle voci di `UI_AUDIT.md` tra parentesi.

1. **Conferme e campi di testo come fogli** (M, A): oggi ConfirmBox e InputDialog di KOReader.
   Senza API di LibriMela si può fare un foglio proprio con `C.group` e `C.round_button`.
2. **Barra delle pagine** (N): frecce testuali «‹ › « »» → pulsanti tondi con icone.
3. **Stati dei capitoli** (S): simboli di testo (● ○ ◐ ✓) → icone o capsule.
4. **Risultati della ricerca** (E): fonti come intestazioni di gruppo e righe in gruppi.
5. **Trama e dettagli** (S): TextViewer nativo → pagina con intestazione grande.
6. **Fine capitolo** (R): ButtonDialog nativo anche dentro LibriMela → foglio d'azioni (`API.menu`).
7. **Cronologia negli stili B e C** (L): senza accesso in modalità autonoma.
8. **Prova senza rete** in emulatore e prova sul Kindle dopo l'aggiornamento dalla Release.
9. Quando LibriMela esporrà i widget (`LIBRIMELA_API_REQUESTS.md`), usarli con l'alternativa attuale.
