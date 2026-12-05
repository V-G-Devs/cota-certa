#!/usr/bin/env bash
# Contrato HTTP simulado: nenhuma chamada de rede ou dado real.
set -euo pipefail
unset OTP_PROD_REF
cd "$(dirname "$0")/../.."
export OTP_ENSAIO_REF=aaaaaaaaaaaaaaaaaaaa SUPABASE_ANON_KEY=fixture-publica
export OTP_PHONE=+5569900000001 OTP_CAPTCHA_1=fixture-1 OTP_CAPTCHA_2=fixture-2
curl_fake() {
  local entrada
  entrada=$(cat)
  [[ "$*" == *'--max-time 20'* && "$*" == *'--config -'* ]] || return 91
  [[ "$entrada" == *'https://aaaaaaaaaaaaaaaaaaaa.supabase.co/auth/v1/otp'* ]] || return 92
  [[ "$entrada" == *'fixture-publica'* && "$entrada" == *'captcha_token'* ]] || return 93
  if [[ "$CENARIO" == rede ]]; then echo 'confidencial' >&2; return 7; fi
  if [[ "$CENARIO" == desligado ]]; then printf '{"code":"phone_provider_disabled"}\n400'; return; fi
  if [[ "$CENARIO" == desligado_antigo ]]; then printf '{"code":400,"error_code":"phone_provider_disabled","msg":"Phone provider disabled"}\n400'; return; fi
  if [[ "$entrada" == *'fixture-1'* ]]; then
    case "$CENARIO" in
      primeiro429) printf '{"code":"over_sms_send_rate_limit"}\n429';;
      invalido) printf 'nao-json\n200';;
      *) printf '{}\n200';;
    esac
  else
    case "$CENARIO" in
      ok) printf '{"code":"over_sms_send_rate_limit"}\n429';;
      limite_antigo) printf '{"code":429,"error_code":"over_sms_send_rate_limit","msg":"SMS rate limit exceeded"}\n429';;
      codigo) printf '{"error_code":"over_sms_send_rate_limit"}\n400';;
      captcha) printf '{"code":"captcha_failed"}\n400';;
      ip) printf '{"code":"over_request_rate_limit"}\n429';;
      aceito) printf '{}\n200';;
      erro) printf '{"code":"unexpected_failure"}\n500';;
      *) return 94;;
    esac
  fi
}
export -f curl_fake
export CURL_BIN=curl_fake
falhas=0
verificar() {
  local status=0 saida esperado=$1 mensagem=$2
  shift 2
  saida=$(bash scripts/lancamento/teste_otp.sh "$@" 2>&1) || status=$?
  if [[ "$status" != "$esperado" || "$saida" != *"$mensagem"* || "$saida" == *confidencial* || "$saida" == *fixture* ]] ||
     [[ "$esperado" == 0 && "$saida" != $'OK primeiro enviado\nOK segundo recusado pelo limite' ]]; then
    printf 'FALHA %s: %s (%s)\n' "$CENARIO" "$saida" "$status"
    falhas=$((falhas+1))
  else printf 'OK %s\n' "$CENARIO"; fi
}
export CENARIO=desligado
verificar 1 'FALHA provedor de telefone desligado' "$OTP_ENSAIO_REF"
CENARIO=desligado_antigo verificar 1 'FALHA provedor de telefone desligado' "$OTP_ENSAIO_REF"
CENARIO=limite_antigo verificar 0 'OK segundo recusado pelo limite' "$OTP_ENSAIO_REF"
CENARIO=ok OTP_PROD_REF=$OTP_ENSAIO_REF verificar 1 'FALHA referencia de producao' "$OTP_ENSAIO_REF"
CENARIO=ok OTP_PROD_REF=bbbbbbbbbbbbbbbbbbbb verificar 0 'OK segundo recusado pelo limite' "$OTP_ENSAIO_REF"
for CENARIO in ok codigo; do verificar 0 'OK segundo recusado pelo limite' "$OTP_ENSAIO_REF"; done
for CENARIO in captcha ip aceito erro; do verificar 1 'FALHA segundo pedido' "$OTP_ENSAIO_REF"; done
for CENARIO in primeiro429 invalido; do verificar 1 'FALHA primeiro pedido' "$OTP_ENSAIO_REF"; done
CENARIO=rede verificar 1 'FALHA transporte' "$OTP_ENSAIO_REF"
CENARIO=uso verificar 1 'Uso:'
CENARIO=destino verificar 1 'FALHA referencia de ensaio' bbbbbbbbbbbbbbbbbbbb
CENARIO=token OTP_CAPTCHA_2=fixture-1 verificar 1 'FALHA captcha' "$OTP_ENSAIO_REF"
CENARIO=brasil OTP_PHONE=+15550000000 verificar 1 'FALHA telefone' "$OTP_ENSAIO_REF"
[[ $falhas == 0 ]]
echo 'OTP: 18 testes OK (sem rede)'
