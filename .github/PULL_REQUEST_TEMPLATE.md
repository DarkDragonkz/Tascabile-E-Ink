**Cosa cambia**


**Come è stato provato** (test automatici, emulatore, Kindle; con versioni e profili)


**Controlli**
- [ ] `luajit tests/run.lua` senza test falliti
- [ ] `luacheck --no-color tascabile.koplugin tests scripts` con 0 avvisi
- [ ] `luajit scripts/check_syntax.lua .` senza errori
- [ ] Voce in `CHANGELOG.md` («Non rilasciato»)
- [ ] Niente dati personali, token, indirizzi del Network Gateway o contenuti reali nei test, nelle fixture e negli screenshot
- [ ] Interfaccia: provata dentro LibriMela (stile Mela), su Colorsoft e Paperwhite (se tocca la UI)

**Da provare sul Kindle**

