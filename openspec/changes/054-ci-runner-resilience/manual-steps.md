# Operazioni manuali: CI allineata a Xcode 27.2 e un solo job per PR

## Passaggio 1: Unisci la seconda correzione nella PR #3
- **Cosa si fa**: su github.com fai il merge della nuova PR `bugfix/ci-runner-resilience` → `feature/plugins-sdk-layout-and-distribution`.
- **Motivo**: porta nella PR #3 runner `xcode-27`, Xcode fissato da `.xcode-version` e un solo job macOS per PR.

## Passaggio 2: Controlla o rilancia la CI della PR #3
- **Cosa si fa**: nella PR #3 apri Checks; se `Test` non parte entro 15 minuti, Actions > Test > Run workflow sul branch `feature/plugins-sdk-layout-and-distribution`.
- **Motivo**: dopo il merge il push sul branch avvia `Test` da solo; Run workflow serve solo se GitHub lo annulla per mancanza di runner.

## Passaggio 3 (solo se xcode-27 resta non disponibile): Cambia runner
- **Cosa si fa**: Settings > Secrets and variables > Actions > Variables > New repository variable `MACOS_RUNNER`, valore `xcode-27-xlarge` (a pagamento) o l'etichetta di un runner con `/Applications/Xcode_27.2.app`; poi ripeti il Passaggio 2.
- **Motivo**: la guardia accetta solo macOS 26+ arm64 con Xcode 27.2; cancella la variabile quando `xcode-27` torna disponibile.

## Passaggio 4: Aggiorna la PR #4
- **Cosa si fa**: unisci `feature/plugins-sdk-layout-and-distribution` in `feature/app-release-ed25519-signature` e controlla che i check della PR #4 siano verdi.
- **Motivo**: la PR #4 è impilata sulla PR #3 e riceve la correzione solo così.
