# F17.4 — SMS, captcha, limites e gasto (PGX-245)

Escopo entregue: verificador de OTP com testes sem rede e configuração local
documentada. **Produção não foi configurada nem validada.** Responsável pelos
passos externos: Gava. Decisão de canal e orçamento pendente até **10/12/2026**.
Autoridade: D-13.19; sem login por e-mail em 2026, sessão longa por aparelho.

## Comparação a preencher até 10/12

| Alternativa | Preço Brasil por tentativa / código entregue | Custos adicionais | Integração Auth | Decisão |
|---|---|---|---|---|
| Twilio Messaging / SMS | Pendente de cotação datada | Segmentos, operadora, número, impostos, câmbio | Conferir configuração do provedor | Pendente |
| Twilio Verify / SMS | Pendente de cotação datada | Verificação + transporte, retries | Conferir configuração do provedor | Pendente |
| Twilio / Verify WhatsApp | Pendente de cotação datada | Template, transporte, verificação, fallback SMS | Canal documentado; validar na conta | Pendente |
| Meta Cloud API / WhatsApp | Pendente de cotação datada | Template, integração própria, fallback SMS | Não presumir integração nativa | Pendente |

Registrar data, moeda, câmbio, URL da cotação, volume mensal estimado, taxa de
entrega, latência, quantidade de reenvios, custo por login concluído e suporte ao
fallback. Não reutilizar estimativas antigas como preço confirmado.
Fórmula: custo mensal = tentativas × custo por tentativa + custos fixos + taxas;
custo efetivo por login = custo mensal / logins concluídos.
**Decidido (D-19, 09/12):** WhatsApp primeiro, SMS de reserva em A04. O app já
segue a flag; não ligar `otp_whatsapp` antes de o remetente e o template do
WhatsApp estarem aprovados no Twilio e o login ser validado no ensaio.

Fontes para Gava cotar: [SMS Brasil](https://www.twilio.com/en-us/sms/pricing/br),
[Verify](https://www.twilio.com/en-us/verify/pricing),
[WhatsApp](https://www.twilio.com/en-us/whatsapp/pricing),
[Meta](https://developers.facebook.com/docs/whatsapp/pricing).
A documentação de [login por telefone do Supabase](https://supabase.com/docs/guides/auth/phone-login)
consultada em 04/12/2026 lista WhatsApp para Twilio e Twilio Verify; isso não
substitui a prova da configuração da conta.

## Ensaio configurado em 10/12/2026 (PGX-477)

- **Provedor no Auth do ensaio: Twilio Verify**, serviço "Cota Certa" com o
  canal SMS e o Fraud Guard ligados. Conta Twilio ainda em trial: só entrega
  para números verificados na conta, e o texto sai em inglês com
  "(SAMPLE TEST)" até o upgrade.
- **Twilio Messaging não serve para o Brasil sem remetente local.** Com o
  Messaging Service "Cota Certa ensaio" e um número americano (+1, long code),
  o Twilio marcou o SMS como `Delivered`, mas ele não chegou ao iPhone: a
  operadora descartou sem avisar. Pelo Verify, o mesmo número recebeu e o login
  terminou. Em produção, usar o Verify.
- Geo permissions: só o Brasil. Validade do código: 300 s, com 6 dígitos.
  Números de teste do ensaio valem até 31/01/2027.
- No Infisical (`ensaio/auth`): `SUPABASE_AUTH_SMS_TWILIO_ACCOUNT_SID`,
  `SUPABASE_AUTH_SMS_TWILIO_AUTH_TOKEN` e
  `SUPABASE_AUTH_SMS_TWILIO_VERIFY_MESSAGE_SERVICE_SID` (o SID `VA…`). O
  `SUPABASE_AUTH_SMS_TWILIO_MESSAGE_SERVICE_SID` (`MG…`) ficou como histórico e
  não é usado.
- Falta: orçamento e alertas de gasto, upgrade da conta antes do lançamento e o
  `teste_otp.sh` abaixo.

## Configurar nos painéis — pendente do Gava

1. Em cada projeto, Authentication → Providers → Phone: habilitar o provedor
   escolhido. Credenciais somente nos ajustes do Auth no painel; não em código,
   linha de comando, logs ou arquivos. Seguir D-17 para custódia pessoal.
2. Authentication → proteção contra bots: habilitar Turnstile, cadastrar os
   domínios de cada ambiente; segredo somente no painel. Chave pública no build:

   ```bash
   cd app
   flutter build web --release --dart-define=SUPABASE_URL="$SUPABASE_URL" --dart-define=SUPABASE_ANON_KEY="$SUPABASE_ANON_KEY" --dart-define=CAPTCHA_SITE_KEY="$CAPTCHA_SITE_KEY"
   ```

   As três variáveis são configuração pública injetada no ambiente. Não usar
   chave privada ou service role. Integração do deploy pertence à F17.5.
3. Aplicar os limites iniciais abaixo e verificar que os campos foram salvos.
   [Referência de limites](https://supabase.com/docs/guides/auth/rate-limits).

   | Escopo | Campo local | Valor inicial a espelhar no painel |
   |---|---|---|
   | Projeto | `auth.rate_limit.sms_sent` | 300 SMS/h |
   | Número | `auth.sms.max_frequency` | 60 s |
   | IP, pedidos de login | `auth.rate_limit.sign_in_sign_ups` | 30/5 min |
   | IP, verificação OTP | `auth.rate_limit.token_verifications` | 30/5 min |

   Limites IP usam token bucket; não são um teto mensal de gasto. O script abaixo
   prova apenas o reenvio para o mesmo número, não isola o limite global nem IP.
4. Nos projetos hospedados, cadastrar números/códigos fixos **somente no ensaio**.
   Produção: lista de testes vazia. O arquivo local mantém fixtures públicos da
   F03 para desenvolvimento/CI; nunca copiá-lo integralmente para produção.
5. No provedor: geo-permissions apenas Brasil, incluindo o serviço Verify se
   usado. Definir orçamento mensal (valor/moeda: **pendentes**) e alertas em
   **50%, 80%, 100%** enviados ao e-mail do Gava, configurado apenas no painel.
   Testar a entrega dos alertas. Registrar evidência sem destinatário ou segredo.
   50%: revisar tendência; 80%: investigar abuso e ajustar limites; 100%:
   intervenção do Gava para bloquear envios ou aprovar novo orçamento.
   Alerta não é bloqueio automático: confirmar no provedor se há teto rígido.

Não há comando CLI universal para esses ajustes de painel. Os passos acima são
manuais; nenhum comando deste runbook os aplica implicitamente.

## Prova de OTP no ensaio — pendente do Gava

Requer Bash, curl e Node. Referência de ensaio confirmada no painel; não usar
produção. O script exige coincidência com `OTP_ENSAIO_REF`, mas essa variável é
uma guarda operacional, não uma consulta ao nome do projeto.
Opcionalmente, informe `OTP_PROD_REF` como lista negativa: se coincidir com o
destino, o script recusa antes de qualquer envio, mesmo que `OTP_ENSAIO_REF`
esteja incorreto. A ausência dessa variável mantém a guarda de ensaio.
Executar sem gravação de terminal e sem `bash -x`. Entradas apenas na memória:

```bash
read -r -p 'Referencia do ensaio: ' OTP_ENSAIO_REF
read -r -p 'Referencia de producao (opcional, bloqueada): ' OTP_PROD_REF
read -r -s -p 'Chave publica do ensaio: ' SUPABASE_ANON_KEY; printf '\n'
read -r -s -p 'Telefone de teste brasileiro E.164: ' OTP_PHONE; printf '\n'
read -r -s -p 'Primeiro token captcha novo: ' OTP_CAPTCHA_1; printf '\n'
read -r -s -p 'Segundo token captcha novo e distinto: ' OTP_CAPTCHA_2; printf '\n'
export OTP_ENSAIO_REF OTP_PROD_REF SUPABASE_ANON_KEY OTP_PHONE OTP_CAPTCHA_1 OTP_CAPTCHA_2
bash scripts/lancamento/teste_otp.sh "$OTP_ENSAIO_REF"
unset SUPABASE_ANON_KEY OTP_PHONE OTP_CAPTCHA_1 OTP_CAPTCHA_2
```

Obter dois tokens válidos e independentes no widget do domínio de ensaio, antes
de executar. Tokens Turnstile são de uso único; reutilizá-los poderia mascarar o
teste com `captcha_failed`. Não desabilitar captcha para obter resultado verde.
Esperar ao menos 60 s entre execuções e obter novos tokens.

Antes de ligar Phone: esperado `FALHA provedor de telefone desligado`, saída 1.
Depois de configurar: esperado `OK primeiro enviado` e
`OK segundo recusado pelo limite`, saída 0. São duas requisições sequenciais,
sem retries, com timeout de 20 s cada e verificação de janela menor que 60 s.
O primeiro OK significa aceitação pelo Auth, não entrega à operadora.

O segundo erro deve ter `over_sms_send_rate_limit` e HTTP 4xx. Um 429 genérico
pode ser IP/projeto/proxy e é inconclusivo: o script falha, em vez de afirmar
que provou o limite por número. Executar com projeto abaixo da cota global.
Números fixos não comprovam entrega: Gava deve testar separadamente celular real
autorizado em produção, captcha, recebimento e login, fechar/reabrir navegador e
conferir persistência da sessão. Não registrar telefone ou código na evidência.

## Verificação do repositório e desvios

```bash
bash -n scripts/lancamento/teste_otp.sh scripts/testes/teste_otp_test.sh
bash scripts/testes/teste_otp_test.sh
deno test --allow-net --allow-env --allow-read supabase/tests/auth/
supabase test db
bash scripts/portao-verde.sh --sem-banco
```

Os testes Auth existentes exigem stack local e chave pública injetada conforme
o manual. O Bash simula apenas o transporte: executa o script real e cobre
provedor desligado, sucesso, limite por código, captcha, IP, segundo aceito,
erro 500, primeiro bloqueado, JSON inválido, rede, uso e entradas inválidas.

- **Desvio de formato:** CLI 3.x usa `supabase/config.jsonc`, não TOML.
  Os valores necessários já existiam na F03; foram preservados, com comentários
  sobre o espelhamento manual. Nenhuma alteração de comportamento local/CI.
- **Desvio de aceitação:** 429 genérico sozinho não comprova limite SMS; exige-se
  código estruturado. Isso evita falso positivo por captcha/IP/proxy.
- **Dependências:** nenhuma tabela ou migração necessária; F16 não é dependência.
- **Revisão PGX-245, rodada 1:** os corpos legados do Auth com `code` numérico
  e `error_code` textual falharam antes da correção; agora o parser prefere
  `error_code` textual, seguido de `code` textual. A guarda `OTP_PROD_REF`
  também foi observada vermelha antes da implementação. Os 18 casos passam
  com `bash scripts/testes/teste_otp_test.sh`, sem rede.
  `bash -n scripts/lancamento/teste_otp.sh scripts/testes/teste_otp_test.sh scripts/portao-verde.sh`
  passou. `bash scripts/portao-verde.sh --sem-banco` passou nos testes Bash de
  OTP, projeto, segredos e pré-requisitos; parou no Deno com `Permission denied`,
  antes do app. Gava: liberar o executável e repetir esse último comando.
  A inclusão no portão depende dos testes/verificadores das demais tarefas F17,
  ainda presentes no working tree; eles não pertencem ao commit PGX-245.
- **Execução em 04/12/2026:** 14 casos Bash observados vermelhos (script ausente)
  e depois verdes. Deno instalado bloqueado por permissão; Docker inacessível;
  CLI Supabase bloqueado ao escrever telemetria fora do workspace. Não houve
  prova pgTAP/Auth local nem remota. Reexecutar comandos acima no ambiente do Gava.

Pendências de aceite: cotação e decisão até 10/12, provedor, captcha real,
espelhamento dos limites, lista de testes restrita ao ensaio, geo-permissions,
orçamento/alertas, vermelho/verde remoto e sessão persistente em celular real.
