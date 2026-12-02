#!/usr/bin/env bash
# Commit kapısını (tools/git-hooks/pre-commit) bu klona kurar: tek satır, geri alınabilir.
#
# Kanca `tools/run_gates.sh --set fast` koşturur — CI'daki hızlı kümenin AYNISI
# (MUT-A hariç; o gecelik/main'de CI'da koşar). Acil durum: SKIP_PRE_COMMIT_GATE=1.
# Not: `--no-verify` ve GitHub'daki birleştirmeler kancayı atlar; asıl güvence CI'dır.
# Farklı bir core.hooksPath zaten ayarlıysa EZİLMEZ, yalnız uyarılır.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

want="tools/git-hooks"
have="$(git config --get core.hooksPath || true)"

if [ -z "$have" ]; then
  git config core.hooksPath "$want"
  printf 'core.hooksPath -> %s (commit kapısı kuruldu)\n' "$want"
elif [ "$have" = "$want" ]; then
  printf 'core.hooksPath zaten %s (değişiklik yok)\n' "$want"
else
  printf 'UYARI: core.hooksPath zaten "%s"; Ostinato commit kapısı KURULMADI (önce çakışmayı çöz)\n' "$have" >&2
  exit 1
fi
