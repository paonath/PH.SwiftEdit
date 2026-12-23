# Operazioni manuali: chiave di firma del catalogo plugin

### Passaggio 1: Genera la coppia di chiavi
- **Cosa si fa**: in Terminal, dalla radice del repository, esegui `swift run --package-path Plugins/SDK plugin-catalog keygen --public-key-out Plugins/catalog-public-key.txt | pbcopy`: la chiave privata va negli appunti senza comparire a schermo.
- **Motivo**: la chiave privata non deve mai finire su disco o in Git; nel repository entra solo quella pubblica.

### Passaggio 2: Salva la chiave privata su GitHub
- **Cosa si fa**: su github.com apri il repository, poi Settings > Secrets and variables > Actions > New repository secret; nome `PLUGIN_CATALOG_SIGNING_KEY`, valore incollato dagli appunti. Poi svuota gli appunti con `pbcopy < /dev/null`.
- **Motivo**: `plugins-release.yml` firma `index.json` solo con questo secret e si ferma se manca.

### Passaggio 3: Committa la chiave pubblica
- **Cosa si fa**: committa `Plugins/catalog-public-key.txt` sul branch della change.
- **Motivo**: `make-catalog.sh` e, dalla change 050, l'app verificano la firma con questa chiave.

### Passaggio 4: Verifica la CI dei plugin
- **Cosa si fa**: apri una pull request che tocca `Plugins/` e controlla che `plugins-test.yml` e `test.yml` siano verdi su `macos-26`.
- **Motivo**: conferma che SDK e Template si compilano e si testano da soli, senza le dipendenze del package principale.
