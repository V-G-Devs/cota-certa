#!/usr/bin/env bash
# Ensaio somente. Entradas sensiveis ficam em memoria; nunca use bash -x.
set +x
set -euo pipefail
falha() { printf 'FALHA %s\n' "$1" >&2; exit 1; }
[[ $# == 1 ]] || { echo 'Uso: teste_otp.sh <ref-ensaio>' >&2; exit 1; }
[[ "$1" =~ ^[a-z0-9]{20}$ && "$1" == "${OTP_ENSAIO_REF:-}" ]] || falha 'referencia de ensaio'
[[ "$1" != "${OTP_PROD_REF:-}" ]] || falha 'referencia de producao'
[[ ${OTP_PHONE:-} =~ ^\+55[1-9][0-9]{9,10}$ ]] || falha 'telefone brasileiro em E.164'
[[ ${SUPABASE_ANON_KEY:-} =~ ^[A-Za-z0-9._-]+$ ]] || falha 'chave publica ausente ou invalida'
[[ -n ${OTP_CAPTCHA_1:-} && -n ${OTP_CAPTCHA_2:-} && "$OTP_CAPTCHA_1" != "$OTP_CAPTCHA_2" ]] || falha 'captcha: informe dois tokens novos e distintos'
command -v node >/dev/null || falha 'dependencia node'
command -v "${CURL_BIN:-curl}" >/dev/null || falha 'dependencia curl'
export OTP_ENSAIO_REF OTP_PHONE SUPABASE_ANON_KEY OTP_CAPTCHA_1 OTP_CAPTCHA_2
inicio=$SECONDS
for tentativa in 1 2; do
  export OTP_TENTATIVA=$tentativa
  # --config pelo stdin impede telefone, chave e captcha na lista de processos.
  # -q ignora .curlrc; sem redirects/retries para nao duplicar envios.
  resposta=$(node -e '
    const e = (k) => process.env[k];
    const body = JSON.stringify({phone: e("OTP_PHONE"), channel: "sms",
      gotrue_meta_security: {captcha_token: e("OTP_CAPTCHA_" + e("OTP_TENTATIVA"))}});
    console.log("url = " + JSON.stringify("https://" + e("OTP_ENSAIO_REF") + ".supabase.co/auth/v1/otp"));
    console.log("header = " + JSON.stringify("apikey: " + e("SUPABASE_ANON_KEY")));
    console.log("header = " + JSON.stringify("Content-Type: application/json"));
    console.log("data = " + JSON.stringify(body));
  ' 2>/dev/null | "${CURL_BIN:-curl}" -q --silent --connect-timeout 5 --max-time 20 \
    --proto '=https' --request POST --write-out $'\n%{http_code}' --config - 2>/dev/null) || falha 'transporte'
  http=${resposta##*$'\n'}
  corpo=${resposta%$'\n'*}
  codigo=$(printf '%s' "$corpo" | node -e '
    try {
      const v = JSON.parse(require("node:fs").readFileSync(0, "utf8"));
      if (!v || typeof v !== "object" || Array.isArray(v)) process.exit(1);
      console.log(typeof v.error_code === "string" ? v.error_code : (typeof v.code === "string" ? v.code : "sem_codigo"));
    } catch { process.exit(1); }
  ' 2>/dev/null) || codigo=invalido
  if [[ "$tentativa" == 1 ]]; then
    [[ "$codigo" != phone_provider_disabled ]] || falha 'provedor de telefone desligado'
    [[ "$http" == 200 && "$codigo" == sem_codigo ]] || falha 'primeiro pedido nao aceito'
    echo 'OK primeiro enviado'
  else
    (( SECONDS - inicio < 60 )) || falha 'janela de 60 segundos excedida'
    # 429 generico pode ser IP/projeto/proxy: exige o codigo do limite SMS.
    [[ "$http" =~ ^4[0-9]{2}$ && "$codigo" == over_sms_send_rate_limit ]] || falha 'segundo pedido nao comprovou limite SMS'
    echo 'OK segundo recusado pelo limite'
  fi
done
