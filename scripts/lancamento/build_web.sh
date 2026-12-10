#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../../app"
for nome in SUPABASE_URL SUPABASE_ANON_KEY CAPTCHA_SITE_KEY VAPID_PUBLIC_KEY URL_PUBLICA; do
  [[ -n "${!nome:-}" ]] || { echo "FALHA configuracao publica ausente: $nome" >&2; exit 1; }
done
defines=("--dart-define=SUPABASE_URL=$SUPABASE_URL"
  "--dart-define=SUPABASE_ANON_KEY=$SUPABASE_ANON_KEY"
  "--dart-define=CAPTCHA_SITE_KEY=$CAPTCHA_SITE_KEY"
  "--dart-define=VAPID_PUBLIC_KEY=$VAPID_PUBLIC_KEY"
  "--dart-define=URL_PUBLICA=$URL_PUBLICA")
flutter pub get
flutter build web --release "${defines[@]}"
flutter build web --release -t lib/painel/main_painel.dart --output build/painel "${defines[@]}"
bash ../scripts/lancamento/verificar_build.sh build/web build/painel
