# Mapeamento do backend — Cota Certa

> Atualizado em 2026-12-02 com as decisões D-01 a D-12 (ver DECISOES.md).

[Plano do sistema](00-fonte/plano-cota-certa.md) · [Índice do canvas](00-fonte/telas-do-canvas.md) · [Brief do canvas](../../design/canvas/AGENT-BRIEF.md)

O plano é a fonte de verdade das regras de produto. O canvas detalha interações e dados ilustrativos. As referências T são do plano e as referências A–G são do canvas. A correspondência é aproximada onde o índice só informa uma faixa. Nomes de funções, esquema físico, contratos, agendas e soluções de concorrência abaixo são propostas de implementação. As escolhas que alteram comportamento ficam na seção 9.

## 1. Visão geral da arquitetura

```mermaid
flowchart LR
    web["Flutter Web pelo link do convite - canal de 2026"]
    app["App Flutter Android e iOS - depois da Virada"]
    subgraph sb["Supabase Pro na nuvem - São Paulo sa-east-1"]
        auth["Auth por telefone"]
        api["PostgREST + RLS"]
        rpc["RPCs transacionais"]
        db[("Postgres")]
        edge["Edge Functions"]
        store["Storage privado"]
        live["Realtime"]
        cron["pg_cron"]
        sec["Secrets das Edge Functions + Vault"]
    end
    org["AbacatePay do organizador - beta"]
    passe["AbacatePay do app - Passe desligado em 2026"]
    lojas["Lojas via RevenueCat - depois da Virada"]
    res["API de resultados"]
    tempo["Carimbo de tempo externo"]
    wpush["Notificação do navegador"]
    push["FCM - push nativo depois da Virada"]
    web & app --> auth & api & edge & live
    web & app -->|"upload autorizado"| store
    api --> db & rpc
    rpc --> db
    db --> live
    cron --> rpc & edge
    edge --> rpc & store
    edge <-->|"cobrança, consulta e webhook"| org & passe
    lojas --> edge
    edge --> res & tempo & push & wpush
    sec -->|"segredos de servidor"| edge
    wpush --> web
    push --> app
```

- Hospedagem (D-12). Supabase gerenciado, plano Pro, região São Paulo (sa-east-1), com backup diário e sem pausa. Sem VM própria. Durante o desenvolvimento tudo roda local com `supabase start`; o projeto Pro só precisa existir perto do lançamento (por volta de 10/12). Em 2026 o app sai só na Web; Android e iOS, lojas, RevenueCat e push nativo (FCM) ficam para depois da Virada.
- Segredos (D-11). Projeto pessoal, sem Infisical. Segredos do servidor nos secrets das Edge Functions e no Supabase Vault. O build do app recebe só a URL e a chave pública do Supabase por `--dart-define`, vindas dos secrets do GitHub Actions.

- Etapas 1–3. O Flutter Web resolve `/b/CODIGO` sem sessão. A Edge fornece os metadados e a capa do convite. Supabase Auth verifica o telefone por OTP via SMS ou WhatsApp conforme o canal habilitado (custo do SMS de login em aberto, L-83 — D-12). SMS só para o código de login, nunca para avisos (D-04). Compartilhamento no WhatsApp abre o link com texto pronto para envio pelo usuário. Telas T02–T03 / A03–A04, T05–T09 / B01–B05 e T11–T17 / B06, C01–C05.
- Etapas 4–5. O Pix da cota vai à chave bancária do organizador com marcação manual de pagos (modo simples, primeira versão — D-07) ou, no beta, à conta AbacatePay do organizador. A receita do software passa pelo fluxo separado do Passe (desligado em 2026 — D-08). A confirmação sai de uma transação no banco e chega à sessão autorizada via Realtime. Telas T17–T19 / C05, D01–D02 e T23–T26 / D03–D06.
- Etapas 6–12. O Postgres controla fechamento, prazo de confirmação dos pagamentos (D-01), selo manual ou automático no limite (D-02), registro declarado e jogos não registrados (D-05), conferência e rateio. O organizador registra a aposta no canal oficial e paga eventuais prêmios no banco. Storage guarda fotos e comprovantes privados. Edge Functions integram serviços externos, geram documentos e atendem `/v/CODIGO` e `/verificar`. Telas T27–T47 / E01–E06, F03–F05 e G01–G06. A carteira acompanha as etapas 3–12 em T20–T22 / F01–F02.

## 2. Modelo de dados

IDs de domínio são `uuid`, salvo chaves compostas indicadas. Datas absolutas usam `timestamptz`. A configuração guarda o fuso IANA do concurso. Campos monetários em BRL terminados em `_ct` são `bigint` em centavos. Valores monetários na API devem preservar precisão inteira até o cliente web, por exemplo com representação decimal em string. Percentuais usam pontos-base inteiros. Operações intermediárias usam aritmética inteira com checagem de estouro ou `numeric` exato. Estruturas de estado usam enum ou CHECK. Hashes SHA-256 usam `bytea` de 32 bytes, publicados em hexadecimal. FKs de fatos históricos usam exclusão restrita. FKs compostas com `bolao_id` impedem vínculos entre bolões.

| Tabela | Colunas principais | Chaves, índices e restrições |
|---|---|---|
| `perfil` | `id uuid`, `nome text`, `nome_curto text`, `verificado_em timestamptz`, `status text` | PK/FK para `auth.users` conforme política de retenção. Telefone verificado fica no Auth. Perfil de uso interno distinto da projeção do convite. |
| `grupo`, `grupo_membro` | Grupo com `id`, `organizador_id`, `nome text`. Membro com `grupo_id`, `perfil_id`, `status text`, `consentido_em timestamptz` | PK composta da associação. Índice por perfil. O vínculo recorrente depende de adesão. O modelo acomoda o grupo recomendado no debate e o fluxo de repetição futuro. |
| `config_loteria` | `id`, `modalidade text`, `versao int`, `vigencia tstzrange`, `universo smallint`, `base smallint`, `preco_base_ct`, `faixas jsonb`, `limites_canal jsonb`, `aliquota_ir_bp int`, `limite_resgate_ct`, `prazo_resgate_dias int`, `reserva_min int`, `politicas_prazo jsonb` (inclui o prazo de confirmação dos pagamentos após o fechamento, padrão 2 h — D-01, e o horário limite do selo automático — D-02) | Único por modalidade e versão. Configuração referenciada fica imutável. Validações de preço, faixas, limites e prazos. `aliquota_ir_bp` = 3000 (30% na fonte, conforme o plano). O plano não prevê limite de isenção; um campo de limite só entra se o contador confirmar (§9). |
| `concurso` | `id`, `config_id`, `modalidade text`, `numero int`, `fuso text`, `encerra_apostas_em`, `sorteio_previsto_em`, `sorteio_real_em`, `status text` | Único por modalidade e número. Índice no sorteio previsto. A hora efetiva e alterações de calendário têm origem registrada. |
| `bolao`, `bolao_papel` | Bolão com `id`, `grupo_id?`, `organizador_id`, `concurso_id`, `nome text`, `cor text`, `estado text`, `tipo text`, `canal_registro text`, `modo_pix text`, `modo_numeros text`, `formato text`, `cota_ct`, `total_cotas int`, `max_por_pessoa int`, `fecha_em`, `fechado_em`, `conciliacao_ate` (fim do prazo de confirmação dos pagamentos — D-01), `selo_limite_em` (selo automático — D-02), `pagamentos_pausados_ate`, `plano_id`, `exige_aprovacao bool`. Papel com `bolao_id`, `perfil_id`, `papel text`, `ativo bool` | Índices por organizador, papel/perfil, concurso/estado e estado/fechamento. Cota positiva e máximo entre 1 e total. Tipo, canal e regras validados contra configuração. Em 2026 `tipo` = bolão entre amigos; Bolão CAIXA oficial (2027 — D-03). |
| `combinado_versao`, `aceite_combinado` | Versão com `bolao_id`, `versao int`, `conteudo jsonb`, `hash bytea`, `publicado_em`, `travado_em`. Aceite com `participante_id`, `versao_id`, `aceito_em`, `declarou_18 bool`, `origem text`, `prova_ref text?` | Único por bolão/versão e por participante/versão. Aceite ativo é individual e vinculado ao texto exato, inclusive Termo de Rateio quando aplicável. |
| `convite` | `id`, `bolao_id`, `codigo text`, `criado_em`, `revogado_em`, `expira_em?` | Código normalizado único. Índice de convites ativos por bolão. Rotação revoga o acesso pelo código antigo. |
| `participante`, `participante_privado` | Participante com `id`, `bolao_id`, `perfil_id?`, `nome_curto text`, `status text`, `origem text`. Privado com `participante_id`, `nome_completo text`, `contato_cifrado bytea?`, `pix_premio_cifrado bytea?`, `cpf_cifrado bytea?`, `versao_pix int` | Único por bolão/perfil quando identificado. Cadastro manual segue política própria de vinculação. Índice por bolão/status. CPF ausente na reserva. |
| `fila_entrada` | `id`, `bolao_id`, `participante_id`, `motivo text` (lotação, aprovação; "plano" não existe mais: pela D-06 o limite grátis não bloqueia reserva), `quantidade int`, `estado text`, `entrou_em`, `oferta_ate?` | Uma entrada ativa por participante e bolão. Índice por bolão/estado/ordem de entrada. Oferta tem consumo único e expiração. |
| `reserva`, `cota` | Reserva com `id`, `bolao_id`, `participante_id`, `estado text`, `criada_em`, `expira_em`, `versao_recebedor_id?`, `total_ct`. Cota com `id`, `bolao_id`, `numero int`, `reserva_id?`, `titular_id?`, `estado text`, `valor_ct`, `nota_compartilhamento text?` | Único por bolão/número. Índices por bolão/estado, titular e reservas ativas por vencimento. Alocação atômica de cotas livres. Compartilhamento descrito pelo titular preserva o peso integral de uma cota. |
| `pagamento`, `pagamento_cota` | Pagamento com `id`, `bolao_id`, `reserva_id`, `recebedor_versao_id`, `meio text`, `estado text`, `valor_esperado_ct`, `valor_recebido_ct?`, `taxa_ct?`, `txid text?`, `conta_ref text?`, `cobranca_ref text?`, `expira_em?`, `pago_em?`, `confirmado_por?`, `comprovante_id?`. Vínculo com `pagamento_id`, `cota_id`, `valor_alocado_ct`, `ativo bool` | Único por conta/cobrança externa e por referência de Pix interno no seu escopo. Índices por reserva/estado e pendências. Uma alocação ativa confirmada por cota. Tentativas e divergências preservam o vínculo com a reserva original. |
| `ajuste_cota` | `id`, `bolao_id`, `cota_id?`, `pagamento_id?`, `tipo text`, `valor_ct`, `estado text`, `titular_origem_id?`, `titular_destino_id?`, `comprovante_id?` | Índice por bolão/estado. Registra desistência, transferência, devolução proporcional, excesso ou duplicidade. O estado indica se o movimento externo foi comprovado. |
| `chave_pix_historico`, `conexao_abacatepay` | Versão de recebedor com `id`, `bolao_id`, `versao int`, `tipo text`, `chave_cifrada bytea?`, `mascara text`, `nome_recebedor text`, `conexao_id?`, `vigente_desde`, `vigente_ate?`, `motivo text`. Conexão com `id`, `organizador_id`, `conta_ref text`, `segredo_ref text` (referência ao segredo cifrado no Supabase Vault — D-11), `webhook_ref text`, `status text` | Único por bolão/versão. Uma versão corrente por bolão. Conexão identificada por conta e ambiente. A versão anterior permanece vinculada às cobranças. Conexão AbacatePay só no beta (D-07). |
| `sugestao` | `id`, `bolao_id`, `participante_id`, `dezenas smallint[]`, `atualizada_em` | Único por bolão/participante. Até seis dezenas distintas e válidas. Escrita apenas por participante pago e no período autorizado. |
| `fechamento`, `cota_elegivel` | Fechamento com `id`, `bolao_id`, `corte_em`, `total_pago_ct`, `taxas_dedutiveis_ct`, `orcamento_ct`, `entrada_hash bytea`, `compromisso_semente bytea`, `semente_cifrada bytea`, `algoritmo_versao text`. Elegível com `fechamento_id`, `cota_id`, `titular_id`, `peso int`, `valor_ct` | Um fechamento por bolão. PK composta do elegível. `cota_elegivel` e `orcamento_ct` só são gravados ao fim do prazo de confirmação (`finalizar_conciliacao`, D-01); `corte_em` registra o fechamento da entrada. A relação congelada define o denominador. Transferências autorizadas, se adotadas, ficam em versões rastreáveis de beneficiário. |
| `lista_jogos`, `jogo` | Lista com `id`, `bolao_id`, `fechamento_id`, `versao int`, `formato text`, `custo_ct`, `sobra_ct`, `selada_em?`, `hash bytea?`, `codigo_publico text?`, `semente_revelada bytea?`. Jogo com `id`, `lista_id`, `ordem int`, `dezenas smallint[]`, `custo_ct` | Único por lista/ordem e por bolão/versão. Uma lista original selada por bolão. Validação de combinações no conjunto antes de selar. Itens selados são imutáveis. |
| `registro_jogo`, `bilhete`, `bilhete_jogo`, `recibo_oficial_cota` | Registro com `jogo_id`, `versao int`, `status text`, `dezenas_reais smallint[]?`, `custo_real_ct?`, `registrado_em?`, `declarado_em`, `motivo text?`. Bilhete com `id`, `bolao_id`, `arquivo_original_id`, `arquivo_redigido_id?`, `hash_original bytea`, `recebido_em`, `classificacao text`, `carimbo_id?`. Vínculo associa foto e versão do registro. Recibo com `cota_id`, `bilhete_id?`, `numero_cifrado bytea`, `titular_id` | Único por jogo/versão, PK composta no vínculo e recibo único por cota no escopo oficial correspondente. Correções acrescentam registros. Índice de bilhetes por bolão/data. Jogos declarados não registrados (D-05) ficam em `registro_jogo` com status próprio e motivo. `recibo_oficial_cota` só serve ao Bolão CAIXA (2027 — D-03). |
| `verificacao_cota` | `cota_id`, `reserva_id`, `token_hash bytea`, `emitido_em`, `revogado_em?` | Token aleatório, único e revogável por atribuição. Reutilizar o número da cota preserva a separação entre titulares. |
| `resultado`, `resultado_confirmacao`, `conferencia_jogo` | Resultado com `id`, `concurso_id`, `versao int`, `estado text`, `origem text`, `dezenas smallint[]`, `faixas jsonb`, `fonte_hash bytea`, `confirmado_em?`. Confirmação com `resultado_id`, `operador_id`, `conteudo_hash bytea`, `confirmado_em`. Conferência com `resultado_id`, `jogo_id`, `registro_versao?`, `acertos int`, `contagens jsonb`, `vale_para_premio bool` | Único por concurso/versão e por resultado/operador. Uma versão oficial corrente por concurso. Único por resultado/jogo na projeção derivada, com revisão explícita para mudança posterior da prova de registro. Faixas contêm valores inteiros e indicam se a fonte publicou bruto ou líquido. |
| `rateio`, `premio_cota`, `premio_participante` | Rateio com `id`, `bolao_id`, `resultado_id`, `fechamento_id`, `versao int`, `estado text`, `bruto_ct?`, `ir_ct?`, `liquido_est_ct?`, `recebido_ct?`, `diferenca_ct?`, `justificativa text?`, `comprovante_id?`, `metodo text`. Parcela por cota com `rateio_id`, `cota_id`, `valor_ct`, `ordem_resto int`. Prêmio por participante com `rateio_id`, `participante_id`, `valor_ct`, `estado text`, `enviado_em?`, `recebido_em?`, `pix_versao?`, `comprovante_id?` | Únicos por bolão/versão, rateio/cota e rateio/participante. Um rateio confirmado corrente por bolão. Soma de parcelas igual ao líquido distribuível, conferida na transação. Índice para repasses pendentes. |
| `arquivo`, `carimbo_tempo` | Arquivo com `id`, `bolao_id`, `categoria text`, `storage_key text`, `mime text`, `bytes bigint`, `hash bytea`, `criado_em`. Carimbo com `id`, `bolao_id`, `seq bigint`, `hash_ancorado bytea`, `estado text`, `token bytea?`, `carimbado_em?` | Chave de Storage única. Metadados de origem imutáveis. Carimbo referencia evento pelo par bolão/sequência e recebe índice de pendências. |
| `evento_auditoria` | `bolao_id`, `seq bigint`, `tipo text`, `ator_ref uuid?`, `ocorrido_em`, `dados_publicaveis jsonb`, `hash_anterior bytea`, `hash bytea` | PK composta. Append serializado e cadeia única por bolão. Índice por bolão/tipo/sequência. Sem edição/exclusão pelas interfaces de aplicação. |
| `plano`, `compra` | Plano com `id`, `codigo text`, `versao int`, `teto_participantes int?`, `preco_ct`, `requer_verificado bool`, `vigencia tstzrange`. Compra com `id`, `bolao_id`, `organizador_id`, `plano_id`, `canal text`, `valor_ct`, `referencia_externa text?`, `estado text`, `confirmada_em?` | Único por código/versão e por canal/referência no ambiente. Índices por bolão/estado. Preço fixo por bolão, grátis até N participantes (D-06); a cobrança liga e desliga por configuração e fica desligada na Virada 2026 (D-08). A compra nunca libera nem bloqueia reservas (D-06). Compra não paga no limite do selo vira pendência do organizador, registrada no histórico, que impede novo `criar_bolao` até o pagamento (D-09). |
| `entrada_webhook`, `comando_idempotente`, `notificacao`, `dispositivo_push`, `ocorrencia` | Envelope por `provedor`, `ambiente`, `conta_ref`, `evento_ref`, `digest`, `estado`, `tentativas`. Comando por ator/escopo/chave/hash. Notificação por destinatário/tipo/referência/data-alvo/estado. Dispositivo por perfil/token cifrado (assinatura de notificação do navegador em 2026, D-04; token FCM nativo depois da Virada, D-12). Ocorrência por bolão/autor/tipo/protocolo/estado | Unicidade para deduplicação dos eventos, comandos, avisos e protocolos. Índices nas filas por estado/próxima tentativa. Ocorrências incluem divergência, denúncia e repasse contestado, com acesso restrito. |

`?` indica campo anulável. Nas tabelas compactas, `*_id` é FK quando aponta para uma entidade interna. Horários com sufixo `_em` e `_ate` usam o tipo temporal indicado. O ERD mostra as relações principais. O quadro inclui também as tabelas operacionais e privadas.

A prestação de contas é uma projeção de fatos versionados. Ela discrimina cotas confirmadas, ajustes e devoluções comprovadas, taxas dedutíveis, custo planejado, custo registrado, sobra e repasses de prêmio. Distingue valor esperado, comprovado, divergente e pendente. Cada total pode ser refeito a partir das linhas que o compõem. Etapas 5, 7–8, 11–12 · T23–T26, T29–T35, T43–T47 / A06, D03–D04, E02–E06, G03–G06.

```mermaid
erDiagram
    PERFIL ||--o{ BOLAO : organiza
    PERFIL ||--o{ BOLAO_PAPEL : assume
    BOLAO ||--o{ BOLAO_PAPEL : delega
    GRUPO o|--o{ BOLAO : reune
    CONFIG_LOTERIA ||--o{ CONCURSO : configura
    CONCURSO ||--o{ BOLAO : identifica
    CONCURSO ||--o{ RESULTADO : recebe
    RESULTADO ||--o{ RESULTADO_CONFIRMACAO : acumula
    BOLAO ||--o{ CONVITE : publica
    BOLAO ||--o{ COMBINADO_VERSAO : versiona
    COMBINADO_VERSAO ||--o{ ACEITE_COMBINADO : fundamenta
    PARTICIPANTE ||--o{ ACEITE_COMBINADO : registra
    PERFIL o|--o{ PARTICIPANTE : identifica
    BOLAO ||--o{ PARTICIPANTE : inclui
    PARTICIPANTE ||--o{ FILA_ENTRADA : aguarda
    PARTICIPANTE ||--o{ RESERVA : solicita
    BOLAO ||--o{ COTA : oferece
    RESERVA o|--o{ COTA : aloca
    RESERVA ||--o{ PAGAMENTO : origina
    PAGAMENTO ||--o{ PAGAMENTO_COTA : concilia
    COTA ||--o{ PAGAMENTO_COTA : recebe
    COTA ||--o{ VERIFICACAO_COTA : comprova
    BOLAO ||--o{ CHAVE_PIX_HISTORICO : fixa
    CONEXAO_ABACATEPAY o|--o{ CHAVE_PIX_HISTORICO : habilita
    CHAVE_PIX_HISTORICO ||--o{ PAGAMENTO : identifica
    PARTICIPANTE ||--o| SUGESTAO : envia
    BOLAO ||--o| FECHAMENTO : congela
    FECHAMENTO ||--o{ COTA_ELEGIVEL : captura
    COTA ||--o| COTA_ELEGIVEL : integra
    FECHAMENTO ||--o{ LISTA_JOGOS : origina
    LISTA_JOGOS ||--o{ JOGO : contem
    JOGO ||--o{ REGISTRO_JOGO : declara
    BOLAO ||--o{ BILHETE : comprova
    BILHETE ||--o{ BILHETE_JOGO : cobre
    REGISTRO_JOGO ||--o{ BILHETE_JOGO : associa
    COTA ||--o| RECIBO_OFICIAL_COTA : recebe
    RESULTADO ||--o{ CONFERENCIA_JOGO : fundamenta
    JOGO ||--o{ CONFERENCIA_JOGO : confere
    FECHAMENTO ||--o{ RATEIO : delimita
    RESULTADO ||--o{ RATEIO : fundamenta
    RATEIO ||--o{ PREMIO_COTA : distribui
    RATEIO ||--o{ PREMIO_PARTICIPANTE : totaliza
    PARTICIPANTE ||--o{ PREMIO_PARTICIPANTE : recebe
    BOLAO ||--o{ EVENTO_AUDITORIA : encadeia
    EVENTO_AUDITORIA ||--o{ CARIMBO_TEMPO : ancora
    PLANO ||--o{ BOLAO : dimensiona
    PLANO ||--o{ COMPRA : especifica
    BOLAO ||--o{ COMPRA : libera
```

## 3. Máquinas de estados

```mermaid
stateDiagram-v2
    [*] --> rascunho: criar_bolao
    rascunho --> aberto: publicar_bolao
    aberto --> fechado: fechar_bolao
    fechado --> fechado: finalizar_conciliacao ao fim do prazo de 2 h
    fechado --> montado: selar_lista pelo organizador ou automatico no limite
    montado --> registrado: concluir_registro
    registrado --> sorteado: aplicar_resultado
    sorteado --> rateado: confirmar_rateio
    rateado --> encerrado: encerrar_bolao
    sorteado --> encerrado: encerrar_bolao em caso sem premio ou oficial em 2027
    rascunho --> cancelado: cancelar_bolao
    aberto --> cancelado: cancelar_bolao
    fechado --> cancelado: cancelar_bolao sem aposta efetiva
    montado --> cancelado: cancelar_bolao sem aposta efetiva
    encerrado --> [*]
    cancelado --> [*]
```

Cada mudança é uma função no banco que começa com `SELECT ... FROM bolao WHERE id = $1 FOR UPDATE` (lock da linha do bolão), revalida papel, estado, prazo e idempotência, e só então altera dados. Nenhuma transição é feita por `UPDATE` direto do cliente. Mutações de cotas, pagamentos, regras, fechamento e fatos derivados seguem a mesma ordem de locks (bolão → dependências → sequência de auditoria). A primeira confirmação de pagamento trava os combinados nessa mesma transação. Cada transação grava os efeitos, o evento e as notificações pendentes. Chamadas externas ocorrem fora do lock. O evento traz, quando aplicável, origem, estado anterior e novo, referência, motivo e horário do servidor. Repetições devolvem o resultado já gravado para a mesma chave e entrada. Reutilizar a mesma chave com entrada diferente gera conflito.

| Transição e função | Quem chama | Pré-condições | Efeitos e evento | Etapa e telas |
|---|---|---|---|---|
| Criação · `criar_bolao` | Autenticado com telefone verificado | Concurso e configuração disponíveis. Sem Passe pendente de bolão anterior (D-09; só com o Passe ligado). | Cria rascunho e vínculo do organizador. `bolao_criado`. | 1 · T05–T09 / B01–B05 |
| Rascunho → aberto · `publicar_bolao` | Organizador | Configuração, canal, combinado, recebedor e prazos válidos. Beta aplicado conforme regras vigentes (D-07). O Passe não impede publicar (D-06) e está desligado em 2026 (D-08). | Cria cotas livres, ativa o convite e congela a referência de configuração. `bolao_publicado`. | 1–2 · T05–T13 / B05–B06, C01–C02 |
| Aberto → fechado · `fechar_bolao` | Serviço no `fecha_em` (tarefa agendada) ou organizador a partir do `fecha_em` | Prazo alcançado. Sem fechamento antecipado na 1ª versão (02, lacuna 16; 03, etapa 7). | Bloqueia entrada e sugestões, congela o ranking, fixa `conciliacao_ate` (padrão 2 h, configuração — D-01) e `selo_limite_em` (D-02), publica compromisso da semente e chama `montar_jogos` com as cotas confirmadas até ali e o formato escolhido na criação. **Não** congela a lista de cotas elegíveis nem o orçamento: pagamentos pendentes continuam conciliáveis até `conciliacao_ate`. `bolao_fechado`, `jogos_montados` (candidata provisória, sem selo). | 6–7 · T27–T30 / A06, E01–E02, X14 |
| Fechado → fechado (base final) · `finalizar_conciliacao` | Serviço por tarefa agendada no `conciliacao_ate` | Bolão `fechado`, prazo de confirmação vencido pelo relógio do servidor, uma finalização por bolão. | Congela `cota_elegivel`, orçamento e candidata final (remontando se a base mudou, `jogos_remontados`). Cotas sem pagamento confirmado ficam de fora e a reserva vence; Pix que chegou e não entrou gera `ajuste_cota` pendente de devolução, que o organizador faz pelo banco e registra (D-01). `conciliacao_encerrada`, `reserva_expirada_no_fechamento`, `devolucao_pendente`. | 7 · E02 / T29–T30, X14, X15 |
| Fechado → montado · `selar_lista` | Organizador toca "Selar" após revisar; serviço sela sozinho no `selo_limite_em` se ele não tocar (D-02) | Conciliação finalizada, candidata final válida para o snapshot, compromisso já persistido, canal e orçamento válidos. Passe desligado em 2026 (D-08). Quando ligado e não pago: recusa só o selo manual antes do `selo_limite_em` (D-06; `selo_bloqueado_passe`, uma vez por episódio); no `selo_limite_em` o serviço sela mesmo assim e grava a pendência do organizador (D-09). O selo nunca espera o Passe além do limite. | Grava lista imutável, revela semente, publica hash e avisa todos. `lista_selada` com origem manual ou automática; `passe_pendente` quando aplicável. `montado` = jogos montados e selados (D-02). | 7 · T29–T31 / E02–E03 |
| Montado → registrado · `concluir_registro` | Organizador | Checklist resolvido, valor real informado, jogos corrigidos/excluídos identificados. Jogos não registrados até 31/12 às 22h declarados pelo organizador (D-05, X17). Ao menos uma aposta efetiva declarada. | Congela a versão de registro para conferência, registra diferença e, antes do sorteio, calcula e grava no histórico a devolução proporcional de cada cota pelos jogos não registrados (D-05). O prêmio vale só para os jogos registrados. `registro_concluido`, `jogos_nao_registrados_declarados`, `devolucao_proporcional_calculada`. Fotos têm trilha própria. | 8–9 · T32–T39 / E04–E06, F03–F04, X17 |
| Registrado → sorteado · `aplicar_resultado` | Serviço | Resultado oficial do mesmo concurso. Registro disponível. | Materializa acertos por jogo real e “teria acertado” dos excluídos. Gera projeção financeira quando houver dados. `resultado_aplicado`. | 10 · T40–T42 / G01–G02 |
| Sorteado → rateado · `confirmar_rateio` | Organizador | Bolão informal premiado, base válida, líquido recebido informado com prova e justificativa da diferença, quando houver. | Confirma versão de rateio, cria parcelas por cota e participante e enfileira avisos. `rateio_confirmado`. Estimativas anteriores geram `rateio_calculado` sem avançar o estado. | 11 · T43–T44, T47 / G03, G05 |
| Rateado → encerrado · `encerrar_bolao` | Serviço após última confirmação, com reexecução segura | Todos os repasses exigíveis confirmados pelos destinatários. Contestações impeditivas resolvidas. Participante que nunca toca "Recebi" bloquearia o encerramento para sempre: regra em aberto (L-17). | Finaliza prestação de contas e disponibiliza resumo ou dossiê conforme escopo. `bolao_encerrado`. | 12 · T44–T46 / G04–G06 |
| Sorteado → encerrado · `encerrar_bolao` | Serviço | Proposta para bolão sem prêmio, ou oficial com recibos associados e sem repasse coletivo (Bolão CAIXA, 2027 — D-03). | Encerra o fluxo coletivo e preserva instruções de resgate individual quando aplicável. `bolao_encerrado`. | 10–12 · T40–T46 / G02, F02, G06 |
| Rascunho, aberto, fechado ou montado → cancelado · `cancelar_bolao` | Organizador conforme política; serviço sob procedimento aprovado | Motivo obrigatório. Proposta de transição para ausência de aposta efetiva. Recursos pagos exigem plano de devolução e trilha de pendências. | Desativa entradas, invalida cobranças reutilizáveis quando possível e registra ajustes externos a resolver. Preserva o selo e o histórico. `bolao_cancelado`. | 1–8 · T05–T09, T23–T26, T29–T35 / B05, A06, D03–D04, E02–E06 |

**Cota e reserva.** `livre → reservada` ao alocar. `reservada → aguardando_pagamento` ao preparar Pix ou registrar a instrução de pagamento. `reservada/aguardando_pagamento → paga` após comprovação de pagamento elegível, inclusive em dinheiro ou autodeclaração identificada. O estado informado, divergente ou em verificação vem do pagamento associado. Reserva vencida segue para `expirada`; após o fechamento, a reserva sem pagamento confirmado ao fim de `conciliacao_ate` vence em `finalizar_conciliacao` (D-01). Saída voluntária segue para `desistente`, com devolução documentada quando paga. A vaga volta a `livre` em transação de liberação, preservando a reserva anterior e revogando seu token. Após o fechamento, eventual transferência muda o beneficiário pela trilha aprovada e mantém o número, o peso e a evidência da cota. Eventos `cotas_reservadas`, `pix_instruido`, `cotas_pagas`, `reserva_expirada`, `desistencia_registrada`, `cota_liberada`, `cota_transferida`. Etapas 3–5 e 7 · T14–T26, T29–T31 / C03–C05, D01–D06, F01–F02, E02–E03.

Correspondência com os estados do bilhete (plano, F01) e do [passo a passo](03-passo-a-passo.md). O bilhete é uma projeção; os nomes internos podem mudar, mas a projeção tem de produzir estes rótulos:

| Rótulo do bilhete / passo a passo | Origem no backend |
|---|---|
| `reservada` | Cota `reservada` ou `aguardando_pagamento`, sem pagamento `informado`/`verificando`. |
| `pagamento informado` | Pagamento `informado` (modo simples). |
| `verificando` | Pagamento `verificando` (modo automático ou exceção). |
| `divergente` | Pagamento `divergente`. |
| `paga` (inclui `autodeclarada` e dinheiro) | Cota `paga`; origem do pagamento indica autodeclaração ou dinheiro. |
| `liberada` / `expirou` | Reserva `expirada`, cota volta a `livre`. |
| `reembolsada` | Reserva `desistente` com `ajuste_cota` de devolução comprovado. |
| `registrada` | Cota elegível na base final (fim do prazo de confirmação, D-01) e bolão em `registrado` com ao menos um jogo registrado. |
| `premiada` | `conferencia_jogo` com prêmio elegível no resultado oficial. |
| `prêmio enviado` / `recebido` | `premio_participante` em `enviado` / `recebido`. |

**Pagamento.** `criado → aguardando → informado` no modo simples ou `aguardando → verificando` para evento automático em validação ou exceção. `informado → aguardando` quando o organizador escolhe “Não encontrei”. `informado/verificando → confirmado` após validação e alocação única. `divergente` representa valor diferente, destino incorreto ou duplicidade, com retorno a `verificando` após evidência adicional. `expirado` e `cancelado` encerram a tentativa. Crédito tardio gera exceção vinculada à tentativa original. Devolução documentada usa `devolvido_parcial` ou `devolvido`, com valor acumulado e ajustes separados. Eventos `pagamento_informado`, `pagamento_nao_localizado`, `pagamento_em_verificacao`, `pagamento_confirmado`, `pagamento_divergente`, `pagamento_expirado`, `pagamento_cancelado`, `devolucao_registrada`. Etapas 4–5 · T18–T19, T23–T26 / D01–D06.

**Bilhete digital e prêmio.** A carteira projeta a reserva, o pagamento, o registro, a premiação e o repasse da atribuição corrente. O repasse segue `a_pagar → enviado → recebido`; `sem_chave` é uma condição de `a_pagar` e `contestado` suspende a conclusão até triagem. A confirmação de envio e “Recebi” vêm de atores distintos. No Bolão CAIXA (2027 — D-03), a projeção informa o recibo individual e o resgate correspondente. Eventos `premio_enviado`, `premio_recebido`, `repasse_contestado`. Etapas 3–12 · T20–T22, T44–T46 / F01–F02, G04–G06.

## 4. Catálogo de operações

Os nomes são propostos. Entradas usam IDs opacos, valores em centavos e datas absolutas. A identidade vem da sessão ou do contexto autenticado da integração. Comandos que possam ser reenviados carregam chave de idempotência. Leituras retornam projeções por papel. Erros de domínio devem distinguir excesso de lotação, Passe pendente do organizador ao criar bolão (D-09; o limite grátis nunca bloqueia reserva, D-06), aprovação pendente, destinatário em pausa, prazo vencido, regra desatualizada e conflito de estado.

| Operação | Quem chama | Entrada → saída | Regras e validações | Etapa e telas |
|---|---|---|---|---|
| Auth nativo · OTP e sessão | Usuário | Telefone normalizado, canal, código → sessão | Verifica posse do número. Controle de reenvio, tentativa e recuperação na camada Auth. | 1, 3 · T02–T03 / A03–A04 |
| RPC `listar_meus_boloes`, `ler_painel` | Usuário autenticado | Cursor ou bolão → cards e visão autorizada | Filtra por associação e papel. Separar cotas ocupadas, pagas e livres. | 1–12 · T23–T26 e T20–T22 como referências próximas / A05–A06, F01 |
| RPC `criar_bolao`, `editar_rascunho`, `simular_jogos` | Organizador ou futuro organizador autenticado | Concurso, cotas, preço, jogos, prazos e opções → rascunho ou simulação | Usa versão da configuração, limites do canal e custo combinatório. Valida o prazo do concurso. `criar_bolao` recusa organizador com Passe pendente (D-09, só com o Passe ligado). Tipo padrão 2026: bolão entre amigos (D-03). | 1 · T05–T09 / B01–B05 |
| Edge `conectar_abacatepay`, `desconectar_abacatepay` (beta — D-07) | Organizador habilitado no beta | Credencial ou ID de conexão → estado e recebedor mascarado | Escopo mínimo, conta identificada, teste controlado e webhook configurado. Desconexão preserva o histórico e trata cobranças em aberto. | 1, 4–5 · T07a, T18, T23–T26 / B04, D02, D04, D06 |
| RPC `publicar_bolao`, `versionar_combinados` | Organizador | Bolão, versão, termos → estado e convite ou versão | Primeiro pagamento trava regras. Alteração posterior exige nova versão e novo aceite de todos conforme §9. | 1–3, 5 · T05–T09, T11–T17, T23–T26 / B05–B06, C02–C03, D03–D04 |
| Edge `obter_convite`, `gerar_previa_convite` | Visitante com código, organizador, serviço de prévia | Código → resumo ou metadados/capa | Contagens atuais no app. Prévia sujeita ao cache do cliente externo. Evita dados pessoais na prévia compartilhada. | 2 · T11–T13 / B06, C01–C02 |
| RPC `rotacionar_convite`, `configurar_aprovacao`, `decidir_entrada` | Organizador | Código ou bolão, flag, solicitação e decisão → novo link ou estado | Rotação preserva membros existentes. Aprovação revalida vaga, limite e prazo ao reservar. | 2–3 · T11–T17 / B06, C02–C04 |
| RPC `reservar_cotas`, `reservar_presencial`, `aceitar_combinados` | Participante autenticado; organizador para cadastro presencial | Código, quantidade, nome, declaração 18+, versão e evidência quando presencial → reserva ou impedimento | Lock, cotas livres, máximo por pessoa, prazo, aprovação e aceite. O Passe nunca bloqueia a reserva (D-06). Origem presencial fica registrada e exige política de entrega do bilhete. | 2–3 · T11–T17, T02–T03 / A03–A04, C02–C05 |
| RPC `entrar_fila`, `aceitar_oferta_vaga`, `expirar_reservas`, `ofertar_vaga` | Participante; serviço para expiração/oferta | Código, quantidade, oferta ou lote → inscrição, reserva ou vagas reabertas | Uma entrada ativa. Oferta única e revalidação atômica. A fila só existe por lotação ou aprovação; o limite do Passe não gera fila (D-06). | 2–3 · T11–T17 / C02–C05 |
| Edge `iniciar_compra_passe`, `webhook_passe`, `webhook_loja`; RPC interna `confirmar_compra` (desligado em 2026 — D-08; `webhook_loja` depois da Virada — D-12; telas X11–X13 e X16 depois da 1ª versão — D-10) | Organizador; provedores verificados e serviço | Bolão, plano, canal ou evento → instrução de compra, confirmação e quitação | Valida referência, identidade, valor e produto. Confirmação idempotente, separada do Pix de cotas. Preço fixo, grátis até N participantes (D-06). Não mexe em fila nem reserva (D-06). Quitação remove a pendência do organizador (D-09). | 3, 7 · T17, T29–T31 / C05, E02–E03 |
| Edge `gerar_pix_cota`; RPC interna `preparar_pagamento` | Titular ou fluxo presencial autorizado | Reserva e chave de repetição → tentativa, QR/copia e cola, destinatário, validade | Valida validade, versão do recebedor e pausa. Modo simples usa Pix na chave (primeira versão — D-07). Automático gera cobrança na conta conectada (beta — D-07). | 4 · T18–T19 / D01–D02 |
| RPC `informar_pagamento`, `conciliar_pagamentos_manuais` | Titular no modo simples; organizador para conciliar | Pagamento, referência, prova opcional ou lote de decisões → estados e itens divergentes | “Já paguei” é declaração. Organizador confronta extrato ou dinheiro recebido. Marca origem manual e autodeclaração. Lote devolve resultado por item. Depois do fechamento, aceita confirmações até `conciliacao_ate` (padrão 2 h — D-01); a mudança na base gera nova candidata. | 4–5, 7 · T18–T19, T23–T26 / D01, D03–D05, X14 |
| Edge `webhook_cota`, `reconciliar_cobrancas`; RPC interna `aplicar_pagamento_verificado` | Provedor verificado e serviço | Corpo autenticado ou lote de cobranças → evento e confirmação ou pendência | Deduplica evento e alocação. Confirma valor, conta, titular da reserva e janela. Preserva pagamentos tardios e duplicados como ocorrências. | 4–5 · T18–T19, T23–T26 / D02, D04 |
| RPC `registrar_desistencia`, `registrar_devolucao`, `transferir_cota` | Titular solicita; organizador registra ato externo; destinatário aceita transferência | Reserva, cota, valor, prova, destino → ajuste versionado | Trata pagamento a mais, duplicidade, desistência, pendência e devolução de Pix que ficou de fora no fim do prazo de confirmação (D-01) ou por jogo não registrado (D-05). O organizador devolve pelo banco e só registra no app (X15 em versão mínima — D-10). Transferência pós-fechamento depende de política aprovada. | 3–5, 7–8 · T14–T26, T29–T35 / C03, D01–D04, E02, E04–E06, F02 |
| RPC `alterar_recebedor_pix`, `confirmar_aviso_pix` | Organizador altera; participante confirma leitura | Destinatário novo, motivo ou versão vista → versão, pausa e avisos | Anterior fica vinculada ao pagamento original. Reavalia cobranças existentes. Recebedor completo visível só no fluxo autorizado. | 4–5 · T18–T19, T23–T26 como referências próximas / D01–D02, D06 |
| RPC `listar_pessoas`, `gerar_texto_lembrete` | Organizador; membro para projeção de pagos | Bolão e filtros → lista autorizada ou texto para copiar | Somente organizador vê conciliação. Mensagem compartilhável usa total e opção de nomes curtos de quem pagou. | 5 · T23–T26 / D03–D05 |
| RPC `ler_carteira`, `ler_bilhete_digital`; Edge `verificar_cota` | Titular; visitante com token para verificação | Cursor, cota ou token → bilhete particular ou prova mínima | Escopo por titular e atribuição. Prova pública exclui fotos, valores e dados pessoais. | 3–12 · T20–T22 / F01–F02, F05 |
| RPC `salvar_sugestao`, `ler_resumo_sugestoes` | Participante pago; membro para contagens | Dezenas ou opção surpresinha → sugestão própria e totais | Até seis distintas, limite da configuração e gravação antes do corte. Ranking completo após fechamento. | 6 · T27–T28 / E01 |
| RPC `fechar_bolao`, `montar_jogos`, `finalizar_conciliacao`, `selar_lista`; Edge `verificar_lista` | Organizador ou serviço conforme §3 (`finalizar_conciliacao` e o selo automático por tarefa agendada); visitante com referência para verificação | Bolão, formato, candidata ou prova → snapshot, lista, selo ou reprodução | App monta sozinho no fechamento com o formato da criação; candidatas provisórias até `conciliacao_ate` (D-01); orçamento congelado só na finalização; nenhuma combinação repetida, compromisso de entrada anterior à geração e revelação vinculada à lista final. Organizador revisa e sela; sem toque até `selo_limite_em`, o serviço sela e avisa todos (D-02). | 7 · T29–T31 / A06, E02–E03, F05 |
| RPC `ler_folha_registro`, `marcar_registro_jogo`, `corrigir_registro_jogo`, `associar_recibo_oficial` (2027 — D-03), `concluir_registro`; Edge `gerar_folha_pdf` | Organizador | Bolão, jogo, registro real, recibo ou valor total → checklist, revisão, pendência ou PDF | Agrupa por canal. Desfazer e corrigir geram novas versões. O organizador declara os jogos não registrados (X17); a devolução proporcional de cada cota é calculada e gravada no histórico antes do sorteio, e o prêmio vale só para os registrados (D-05). PDF usa lista selada. | 8 · T32–T35 / E04–E06 |
| Edge `autorizar_upload`, `publicar_evidencia`, `carimbar_historico`; RPC `ler_transparencia` | Organizador/co-organizador para foto; partes autorizadas para leitura; serviço para carimbo | Bolão, jogos, arquivo ou cursor → upload limitado, hash, prova ou linha do tempo | Hash no servidor, prazo pelo relógio confiável, código borrado na variante do grupo. Comprovantes usam permissões específicas. | 9, 11–12 · T36–T39, T43–T46 / F03–F04, G03–G05 |
| RPC `abrir_ocorrencia`, `ler_protocolo` | Membro e equipe de triagem | Tipo, relato e referência → protocolo e estado | Denúncia da troca Pix segue para a equipe (X20; fila X06 em versão mínima — D-10). Suporte consulta dados por escopo auditado (X07 depois da 1ª versão — D-10). | 4–5, 9, 12 · T18–T19, T23–T26, T36–T39, T44–T46 / D06, F04, G05 |
| Edge `buscar_resultado`; RPC `propor_resultado`, `confirmar_resultado`, `aplicar_resultado`, `ler_resultado_bolao` | Serviço, equipe interna e membro na leitura | Concurso, registro de fonte ou versão → resultado versionado e conferência | Valida concurso, dezenas, faixas, duas aprovações manuais independentes (X09) e processamento por bolão. | 10 · T40–T42 / G01–G02 |
| RPC `calcular_rateio`, `ler_rateio`, `confirmar_rateio` | Serviço calcula; membro lê projeção; organizador confirma | Bolão, versão, líquido e comprovante → estimado, oficial ou recebido e parcelas | Verifica base fiscal e aritmética, elegibilidade congelada, diferença explicada e confirmação exclusiva. | 11 · T43–T44, T47 / G03, G05 |
| RPC `salvar_chave_premio`, `ler_repasses`, `declarar_repasse`, `confirmar_recebimento`, `contestar_repasse`, `encerrar_bolao` | Participante, organizador e serviço conforme operação | Chave, parcela, versão do destino e prova → atualização e resumo | Exposição limitada da chave. Envio registrado com comprovante, recebimento pelo titular, contestação auditada e encerramento derivado. | 12 · T44–T46 / G04–G06 |
| Edge `gerar_termo_pdf`, `gerar_dossie_pdf`; RPC `repetir_bolao` (dossiê X19 e repetir X18 depois da 1ª versão — D-10) | Partes autorizadas; organizador replica | Bolão, versão, concurso → documento ou novo rascunho | Exporta versão e recorte por papel. Rascunho reaproveita referências permitidas e exige revisar chave, prazo, config e aceites. Escopo em §9. | 1, 7, 11–12 · T05–T09, T29–T31, T43–T47 / B01, E03, G03, G06 |
| RPC `cancelar_bolao`, `registrar_dispositivo`, `listar_avisos`; Edge `enviar_push_pendente` | Organizador para cancelamento; usuário para preferências; serviço para envio | Motivo, token, cursor ou lote → cancelamento, assinatura ou aviso | Cancelamento e devoluções ficam auditados. Tokens por usuário, deduplicação e notificação sem dados sensíveis. Em 2026 (só Web): notificação do navegador onde houver suporte, caixa de avisos e mensagens prontas para o organizador postar no WhatsApp; push nativo FCM depois da Virada (D-04, D-12). Sem SMS de aviso. | 1–12 · T05–T09, T23–T26, T40–T46 como referências do fluxo / A05–A06, G01–G06 |

## 5. Webhooks e integrações

### Pix de cotas e conciliação

Etapas 1, 4–5 · T07–T07a, T18–T19, T23–T26 / B03–B04, D01–D06.

1. A conexão associa a conta externa ao organizador. A credencial permite criar e ler cobrança Pix e cadastrar webhook. O acesso a saque e envio de Pix fica desabilitado. O modo simples é o padrão da Virada (D-07). O automático entra em teste (beta) e depende de beta fechado, aceite escrito do provedor, conciliação pronta e plantão previsto no plano. Não está confirmado que a API do AbacatePay permita verificar que a chave colada não tem permissão de saque (L-04). Até isso ser confirmado, `conectar_abacatepay` não deve afirmar "sem permissão de saque" como fato verificado pelo app; ver §9. A chave do organizador nunca é registrada em log, só trafega até a Edge e fica cifrada no Supabase Vault (D-11).
2. A Edge abre uma tentativa local, com a versão do recebedor e o total das cotas. Usa a chave do organizador para gerar a cobrança. O vencimento da cobrança acompanha a reserva. A referência local persistida permite reconciliar timeout e identificar cobrança criada com resposta perdida. Se o provedor oferecer idempotência, usar a mesma chave nos retries. Se o resultado remoto estiver incerto, buscar pela referência ou encaminhar à conciliação antes de emitir outra cobrança. Mostrar valor, recebedor, QR, identificador e validade.
3. Ao receber aviso de Pix pago, verificar o segredo da URL e a assinatura sobre os bytes originais do corpo antes de interpretar o evento. Comparar segredos em tempo constante e aplicar janela de replay se o protocolo permitir. Selecionar a conta esperada pela configuração do endpoint e conferir a identidade informada. A versão do protocolo, os cabeçalhos e a eventual consulta obrigatória ao provedor precisam ser confirmados. A Edge do webhook é publicada sem verificação de JWT do Supabase (o provedor não tem sessão), então a assinatura e o segredo da URL são a única barreira: rejeitar com 401 antes de qualquer leitura do corpo como JSON. Como defesa adicional, antes de confirmar a cota, reconsultar a cobrança na API com a chave do organizador e só confirmar se o estado remoto for pago.
4. Persistir o envelope verificado com chave única por provedor, ambiente, conta e evento. Guardar digest e referências mínimas. Confirmar o recebimento HTTP após persistência durável. O consumidor valida tipo, cobrança, valor, data efetiva do crédito e estado. Status atrasados ou fora de ordem preservam fatos financeiros já confirmados. Evento repetido não duplica pagamento, cota ou aviso. Mesmo ID com digest diferente abre ocorrência.
5. Aplicar a confirmação e a alocação das cotas em uma RPC. Um webhook atrasado de um Pix creditado no prazo ainda pode confirmar enquanto a reserva permanece protegida e o snapshot ainda não foi fechado, isto é, até `conciliacao_ate` (D-01). Estado remoto incerto vai a `verificando`. Caso a vaga já tenha sido liberada ou a base final congelada, o crédito vira ocorrência vinculada à reserva original e a cota fica de fora; o organizador devolve pelo banco e registra a devolução (D-01). O serviço consulta cobranças sem webhook e revisita envelopes com erro recuperável.
6. No Pix simples, o QR usa a chave travada e referência para o extrato. A validade informa o prazo da reserva, pois um Pix à chave pode chegar depois. “Já paguei” abre a conciliação. O organizador confirma o crédito pelo extrato ou declara dinheiro recebido. Valor a maior, menor, duplicado ou na chave antiga fica separado para revisão, sem alocar novas cotas automaticamente. Registrar o comprovante e o valor da devolução externa quando ocorrer. Taxa do AbacatePay fica com o organizador ou sai do orçamento segundo o combinado aceito, sem acréscimo no valor da cota. O card "Saldo na sua conta AbacatePay" (T23 automático / D04) é calculado pela soma dos pagamentos confirmados menos taxas conhecidas; ler o saldo real da conta exigiria permissão além de "criar e ler cobrança" e fica fora do escopo da chave (§9).
7. Na troca de conta ou de chave, gravar nova versão, pausar emissão de instruções e avisar todos os participantes. Usar as versões mascaradas no aviso. Cobranças antigas permanecem associadas ao destinatário original. Se houver invalidação remota, confirmar seu resultado. Na indisponibilidade, manter a tentativa sob verificação. A pausa de 24 h é ilustrada pelo canvas e depende de política.

### Passe do Bolão

Etapas 3 e 7 · T17, T29–T31 / C05, E02–E03. **Desligado na Virada 2026 pela configuração (D-08).** O código continua no plano, fora do caminho crítico; ligar depois é mudar a configuração. Regras quando ligado: preço fixo por bolão, grátis até N participantes (D-06); a cobrança nunca bloqueia a reserva dos participantes (D-06); no horário limite o app sela mesmo sem Passe pago, e o Passe vira pendência do organizador, registrada no histórico, que o impede de criar outro bolão até pagar (D-09). O Pix Web do Passe usa exclusivamente a conta do app, com credencial, endpoint e registros separados dos pagamentos de cotas. Em Android e iOS, o plano prevê compras das lojas via RevenueCat (depois da Virada — D-12). A compra leva referência ao bolão, produto, versão de preço e organizador. A quitação exige confirmação do servidor, validação do ambiente e correspondência de valor/produto. A RPC confirma a compra e quita o Passe do bolão uma vez. Sob compras concorrentes, impedir rebaixamento por confirmação fora de ordem. Reversão e upgrade dependem de decisão.

### Resultados

Etapas 10–11 · T40–T44, T47 / G01–G03. O serviço busca por modalidade e concurso na API de resultados indicada pelo plano. Valida formato, concurso, dezenas distintas, data e faixas. Guarda origem, versão e digest. Resultado preliminar aparece como provisório, com projeção identificada e sem liberar rateio definitivo. Falha, divergência ou fonte incompleta abre entrada manual pela equipe, uma vez por concurso. Dois operadores distintos autenticados aprovam o mesmo conteúdo. Alteração do conteúdo invalida as aprovações anteriores. A promoção para oficial dispara a conferência por bolão em lotes idempotentes. Uma retificação cria versão nova, sinaliza rateios impactados e impede novos repasses afetados até revisão. Preserva fatos de repasses já enviados.

### Evidência e carimbo de tempo

Etapas 7, 9 · T29–T31, T36–T39 / E03, F03–F05. A Edge autoriza um upload privado com objeto único e validade curta. O servidor valida bytes, formato e tamanho, calcula SHA-256 do original e gera versão com código de controle borrado para o grupo. Publicar evidência exige vínculo com os jogos ou recibos correspondentes. Classificar pelo horário de recepção confiável, com categorias antes do limite, após o limite mas antes do sorteio, e após o sorteio. O último caso mantém selo vermelho permanente. Se a data real do sorteio for revisada, documentar a classificação em evento adicional.

O evento da foto entra na cadeia antes de solicitar o carimbo externo do hash da ponta. Guardar token, emissor, instante e resultado da verificação. A prova pode estar com hash registrado e carimbo pendente. Erro do provedor gera retry, com estado visível. Distinguir hora de recepção no servidor da hora certificada pelo provedor externo. Carimbo posterior só prova que o hash existia até a hora certificada. Aplicar a mesma ancoragem às demais provas previstas na política de auditoria.

### Push e compartilhamento

Etapas 2–7 e 9–12 · T11–T31, T36–T47 / C01–C05, D01–D06, E01–E03, F03–F04, G01–G06. Gravar avisos na mesma transação dos eventos de domínio. Em 2026 o app é só Web (D-12): o consumidor envia notificação do navegador onde houver suporte (no iPhone, só com o site instalado), e o canal principal são mensagens prontas que o organizador posta no grupo do WhatsApp com um toque; a página do bolão fica sempre atualizada e o convite para instalar aparece logo após a reserva (D-04). Sem SMS de aviso. Depois da Virada, o mesmo consumidor envia push nativo pelo FCM. Em ambos, faz retry com deduplicação lógica e desativa tokens inválidos. A sessão consulta o estado atual ao abrir a notificação. Manter caixa de avisos e leitura por API quando push não estiver autorizado ou disponível. Realtime atualiza projeções autorizadas e o cliente refaz a leitura após reconexão. WhatsApp de grupo depende da ação do usuário em mensagem pronta. O canal de OTP do Auth é separado desse compartilhamento.

## 6. Tarefas agendadas com pg_cron

Frequências sugeridas. Calendário, fuso e marcos vêm do concurso e do bolão. Exemplos de datas seguem a Virada do plano. Usar lote limitado, chave idempotente por execução lógica, métricas de atraso e retry com backoff. Jobs transacionais podem operar direto em RPC. Integrações e tarefas pesadas usam fila consumida pela Edge ou worker. Após indisponibilidade, considerar todos os itens vencidos, inclusive execuções perdidas. Jobs que chamam Edge Functions via `pg_net` leem o token de serviço do Supabase Vault no momento da chamada; o texto do comando em `cron.job` nunca contém chave ou token (ele fica legível em tabela). O valor é gravado diretamente no Supabase Vault, sem Infisical (D-11).

| Tarefa | Frequência ou gatilho proposto | Comportamento | Etapa e telas |
|---|---|---|---|
| Lembrar reserva | A cada 5 min, marca de 6 h antes de expirar | Aviso único ao titular com reserva ativa e pendente. | 3–4 · T14–T19 / C03, D01–D02 |
| Expirar reservas, liberar cotas e acionar lista | A cada minuto | Serviço revalida status sob lock. Cobrança automática incerta entra em conciliação limitada. Oferta expirada libera vaga e chama próximo elegível. | 2–5 · T11–T19, T23–T26 / C02–C05, D01–D04 |
| Lembrar abertura sem reserva | A cada hora, proposta de primeiro aviso após 24 h | Somente para destino autorizado e convite ainda válido. | 2–3 · T11–T17 / C02–C03 |
| Reconciliar Pix e compras | A cada 2–5 min em janela ativa, com backoff | Consulta pendências, cobranças sem webhook e eventos com falha. Aplica fatos na RPC comum. Só há o que reconciliar com o beta AbacatePay (D-07); compras do Passe desligadas em 2026 (D-08). | 3–5 · T17–T19, T23–T26 / C05, D01–D04 |
| Encerrar pausa do recebedor | A cada minuto | Retoma emissão no prazo e com recebedor válido. Avisa grupo sobre o fim da pausa conforme política. | 4–5 · T18–T19, T23–T26 como referências próximas / D06 |
| Fechar, congelar ranking e montar | A cada minuto, no `fecha_em` | Bloqueia entradas pelo relógio do servidor mesmo antes do cron. `fechar_bolao` congela o ranking, fixa `conciliacao_ate` e `selo_limite_em` e monta a candidata provisória com as cotas já confirmadas (D-01, D-02). Não congela a lista de cotas. | 6–7 · T27–T30 / A06, E01–E02 |
| Finalizar a conciliação | A cada minuto, no `conciliacao_ate` (padrão 2 h após o fechamento — D-01) | `finalizar_conciliacao` congela `cota_elegivel`, orçamento e candidata final. Cotas sem pagamento confirmado ficam de fora, a reserva vence e Pix já recebido gera devolução pendente. Avisa organizador e titulares afetados. | 7 · E02 / T29–T30, X14, X15 |
| Selo automático no limite | A cada minuto, no `selo_limite_em` (configuração — D-02) | Se o organizador não tocou "Selar", chama `selar_lista` com origem automática e avisa todos. Com o Passe ligado e não pago, sela mesmo assim e grava a pendência do organizador (D-09); em 2026 o Passe está desligado (D-08). Retentativa não gera novo hash nem novo aviso. | 7 · E02–E03 / T29–T31 |
| Lembrar registro | Diariamente a partir de 28/12, sugestão às 9h do concurso | Avisa organizador se houver registro pendente. Destaca a meta de registrar até 30/12 e, perto das 22h de 31/12, lembra de declarar os jogos não registrados (D-05). | 8 · T32–T35 / E04–E06 |
| Cobrar fotos faltantes | Em 31/12, às 12h. Nova escalada sugerida uma hora depois. | Detecta cobertura parcial ou zero. Avisa organizador, habilita cobrança e escala ao co-organizador. Novo aviso sugerido antes do corte de 22h. | 9 · T36–T39 / F03–F04 |
| Ancorar cadeia e entregar avisos | A cada minuto | Retenta carimbos e notificações (navegador em 2026; push nativo depois da Virada — D-04, D-12), registra falhas persistentes. | 7, 9–12 · T29–T31, T36–T47 / E03, F04, G01–G06 |
| Consultar resultado, conferir e estimar | A cada 1–2 min perto do sorteio previsto, com backoff após a janela | Consulta concurso, persiste provisório, aciona fallback se necessário. Resultados oficiais acionam conferência e cálculo por lotes. | 10–11 · T40–T44, T47 / G01–G03 |
| Lembrar chave e repasse; escalar atraso | Diariamente, por exemplo às 10h. Escalada após cinco dias pelo marco a definir. | Avisa sobre chave ausente, repasse pendente ou confirmação atrasada. Expõe co-organizador e dossiê autorizado quando aplicável. | 12 · T44–T46 / G04–G06 |
| Resgate e encerramento | Checagem diária, mais evento ao receber última confirmação | Lembra marcos de resgate conforme configuração e finaliza o fluxo elegível. Mantém atrasos e contestações visíveis. | 11–12 · T43–T47 / G03–G06 |

## 7. Segurança e RLS

### Matriz de acesso

| Papel | Acesso | Limites |
|---|---|---|
| Visitante do link | Resumo por código ativo. Prova por token de cota ou referência de selo. | Sem consulta em massa ou vitrine pública. Convite exibe resumo do organizador, combinados, agregados e, onde permitido, nomes curtos de pagos (visitante sem conta não é participante; mostrar nomes a ele está em aberto, L-52; padrão seguro: só contagem). Sem reputação do organizador em 2026 (L-51). Prova de cota expõe validade, estado pago e inclusão quando aplicável. Fotos, valores da cota verificada, telefone e titular completo ficam privados. Etapas 2–3, 7 · T11–T17, T20–T22, T29–T31 / C01–C05, F05, E03. |
| Participante | Própria reserva, pagamento, bilhete, sugestão, dados privados e prêmio. Lista de pagos do grupo com nome curto e quantidade. Jogos selados, fotos borradas, projeções da auditoria e resultado do bolão. | Sem CPF, telefone, chave, comprovante de Pix ou situação individual de inadimplência de outra pessoa. Valor e comprovante de repasse são do próprio prêmio. Etapas 3–12 · T14–T47 / C03, D01–D02, E01–E03, F01–F05, G01–G06. |
| Organizador | Administra o bolão, verifica pagamentos e vê o necessário para aprovação, conciliação e repasse. | Acesso só aos próprios bolões. Dados completos usados por finalidade. Operações via RPC. O ator que declara envio não confirma recebimento em nome de outro. Co-organizador envia fotos e atua só nos poderes delegados. Etapas 1–12 · T05–T47 / A06, B01–B06, D03–D06, E02–E06, F03–F04, G03–G06. |
| Serviço e equipe interna | Jobs, processamento de webhook, uploads, confirmação de resultado e triagem com papéis distintos. | Segredos e credenciais privilegiadas no servidor (secrets das Edge Functions e Vault — D-11). Na 1ª versão a equipe consulta configuração e auditoria direto no banco (X08 e X10 depois — D-10); o registro de auditoria continua gravado. Dupla aprovação manual por contas distintas. Suporte em leitura auditada. Ações excepcionais exigem papel específico e motivo. Etapas 3–12 · T14–T47 como referências do fluxo / D06, F04, G02–G06. |

- Ativar RLS nas tabelas expostas pelo PostgREST e no Storage. Revogar gravações de domínio direto para `anon` e `authenticated`. Views e RPCs de leitura aplicam filtro por papel e seleção explícita de colunas. Usar invocador onde possível. Em RPC privilegiada, fixar `search_path`, qualificar objetos e restringir `EXECUTE`. Autorizar pela associação atual no banco. Auditar o acesso de suporte a dados restritos.
- Regras concretas para funções `SECURITY DEFINER`: declarar `SET search_path = ''` (ou `pg_catalog`) e qualificar tudo com o esquema; obter o ator por `auth.uid()` dentro da função, nunca por parâmetro; `REVOKE EXECUTE ... FROM PUBLIC, anon, authenticated` em todas e conceder só o necessário (o Postgres concede `EXECUTE` a `PUBLIC` por padrão e o Supabase concede a `anon`/`authenticated` por privilégios padrão). RPCs internas (`aplicar_pagamento_verificado`, `confirmar_compra`, `confirmar_resultado`, `aplicar_resultado`, `expirar_reservas`, `ofertar_vaga`, `calcular_rateio`) ficam em esquema não exposto pelo PostgREST (por exemplo `interno`) e só `service_role` executa. Sem isso, um participante poderia chamar a RPC e marcar a própria cota como paga.
- RLS por papel nas tabelas-base: membros não leem `participante`, `reserva`, `pagamento`, `participante_privado`, `sugestao` de terceiros diretamente. A lista de pagos é uma view/RPC que devolve só `nome_curto` e quantidade de cotas pagas, sem status de quem não pagou. Sugestões de outras pessoas ficam invisíveis a todos, inclusive ao organizador, até o fechamento (etapa 6, L-33).
- Realtime: não incluir na publicação `supabase_realtime` tabelas com colunas privadas (`pagamento`, `participante_privado`, `reserva`, `ajuste_cota`, `chave_pix_historico`, `conexao_abacatepay`), porque Postgres Changes entrega a linha inteira. Usar Broadcast em canais privados com política em `realtime.messages` por associação ao bolão e payload mínimo (contagens, id do item a recarregar); o cliente busca o detalhe pela RPC autorizada.
- Proteger endpoints públicos de enumeração e abuso. Limitar OTP, tentativa de código, emissão de URL de arquivo e criação de reserva. Usar tokens não enumeráveis para verificação de cotas. Restringir origem de chamadas privilegiadas entre serviços. Realtime envia avisos mínimos em canais autorizados e respeita revogação, inclusive após reconexão.
- Aplicar LGPD com minimização, exportação por titular (X05 por suporte/e-mail no começo — D-10), exclusão de conta no app e na Web (X04 — D-10), acesso corrigível e retenção por finalidade. Ocultar telefone fora de aprovação ou conciliação legítima. CPF nunca na reserva. Termo com CPF opcional ou exigência para repasse alto dependem de validação jurídica. Dados sujeitos a correção ou eliminação ficam fora do payload imutável. Desvincular identificadores e dados privados conforme política de retenção e preservação probatória. Definir papéis do organizador e do app antes do lançamento.
- Manter fotos e comprovantes em buckets privados. Políticas em `storage.objects` por prefixo de caminho com `bolao_id`: original do bilhete e comprovantes só para organizador, co-organizador e o próprio titular quando for seu comprovante; derivado borrado para membros. Upload só por URL assinada de envio emitida pela Edge, sem `INSERT` direto do cliente. URLs assinadas com prazo curto, emitidas após nova autorização. Membros recebem apenas o derivado borrado de bilhetes. Compartilhamento do bilhete digital usa os dados autorizados da própria cota e a prova mínima. Fotos oficiais ficam fora da imagem de compartilhamento.
- Credenciais (D-11, projeto pessoal, sem Infisical): segredos do servidor (chave `service_role`, chave do AbacatePay do app, segredo dos webhooks, token das tarefas agendadas) nos secrets das Edge Functions e no Supabase Vault, com escopo por ambiente e integração. Chaves dos organizadores no modo automático, quando existir, cifradas no Supabase Vault; a conexão guarda só a referência. Campos `*_cifrado` usam chave guardada no Vault/secrets das Edge, nunca no código. O build do app recebe só a URL e a chave pública do Supabase por `--dart-define`, vindas dos secrets do GitHub Actions. Desenvolvimento local com `supabase start` e chaves de teste; `.env` local nunca versionado. Nenhuma credencial real no código, em `.env` versionado ou em docker-compose. Usar acesso restrito e rotação versionada. Redigir logs, métricas e alertas para evitar exposição da chave, segredos da URL, corpo bruto com dados pessoais e tokens. A troca do recebedor gera evento com versão e máscara.
- Fazer append da auditoria por bolão sob lock. Cada evento grava o digest do evento anterior e o seu próprio SHA-256. A interface de aplicação não edita nem apaga eventos: `REVOKE UPDATE, DELETE, TRUNCATE` de todos os papéis de aplicação, inclusive `service_role`, e trigger `BEFORE UPDATE OR DELETE` que lança erro. Só o dono do esquema contornaria isso; a ancoragem externa é o que detecta essa reescrita. O mesmo vale para `lista_jogos`/`jogo` selados, `bilhete` e `resultado_confirmacao`. Carimbos externos ancoram pontas e permitem detectar reescrita anterior ao ponto ancorado. Correções acrescentam eventos. A lista selada publica hash completo e código curto. A surpresinha publica o compromisso da semente antes da geração e revela a semente com a lista final. Algoritmos na seção 8.

## 8. Algoritmos críticos

### 8.1 Bolão elástico e escolha de jogos

Etapas 1, 5–8 · T05–T09, T23–T35 / B02, D03–D04, E01–E06. A simulação usa uma hipótese de ocupação. O fechamento usa cotas pagas elegíveis e, quando previsto no combinado, taxas efetivamente dedutíveis. Saldo e sobras são registros contábeis informativos do bolão. O dinheiro fica sob responsabilidade do organizador. Os valores e limites abaixo são lidos da configuração ligada ao concurso.

```text
cortar entradas e sugestões em fecha_em e montar candidata provisória (D-02)
aceitar confirmações de pagamento até conciliacao_ate (padrão 2 h, D-01)
em conciliacao_ate, sob lock, congelar as cotas confirmadas e sem reembolso impeditivo
cotas não confirmadas ficam de fora; Pix recebido vira devolução pendente
total_pago = soma dos valores nominais dessas cotas
orcamento = total_pago - taxas dedutíveis aprovadas e documentadas
se orcamento < 0: registrar divergência e suspender montagem
para um jogo de n dezenas: custo = C(n, 6) × preco_base_ct

propor jogos no formato configurado e nos limites do canal
para cada jogo proposto:
    validar quantidade, intervalo, unicidade interna e custo
    rejeitar se compartilhar pelo menos 6 dezenas com algum jogo aceito
    aceitar se couber no orçamento e no canal
enquanto couber jogo simples e houver combinação e capacidade no canal:
    acrescentar jogo de 6 dezenas distinto
sobra = orcamento - soma dos custos aceitos
guardar total, taxas, custo, sobra e motivo de sobra igual ou acima do preço simples
```

Em lote grande, indexar cada combinação simples emitida por jogo, com chaves canônicas, para detectar sobreposição sem comparar todos os pares. Na montagem por sugestões, congelar o ranking, definir desempate estável e completar com surpresinha conforme a versão do algoritmo. Em lista manual, devolver quais pares violam o limite. Tratar orçamento insuficiente e falta de combinações/capacidade como situações explícitas. Em registro parcial, o organizador declara os jogos não registrados e a devolução proporcional de cada cota é calculada e registrada no histórico antes do sorteio (D-05), sobre a diferença comprovada do gasto elegível, após tratar taxas e sobras segundo política. Distribuir centavos pelo método aprovado e registrar separadamente sua execução externa.

| Caso | Entrada | Resultado esperado |
|---|---|---|
| Planejado, formato simples | 40 cotas × 2.500, base 600 | 166 jogos, custo 99.600 e sobra 400. |
| Elástico, fechamento | 36 cotas elegíveis × 2.500 ao fim do prazo de confirmação, base 600 | 150 jogos, custo 90.000 e sobra 0. Reserva e alegação de Pix não confirmadas até `conciliacao_ate` não entram (D-01). |
| Custo de jogo grande | 8 dezenas, base 600 | C(8,6) = 28 e custo 16.800. |
| Orçamento insuficiente | 500 disponíveis, base 600 | Zero jogos, sobra 500, ocorrência antes da selagem. |
| Repetição | Dois jogos de 7 com seis dezenas em comum | Rejeitar o segundo. Com cinco em comum, essa restrição permite ambos. |
| Registro parcial | 150 jogos simples selados e 149 registrados, sem taxas e sem sobra inicial | Organizador declara o jogo faltante (D-05). Devolução de 600 distribuída pelas cotas e gravada antes do sorteio. A conferência real exclui o jogo faltante do prêmio. |

### 8.2 Selo, cadeia e surpresinha

Etapas 6–9 · T27–T39, T20–T22 / E01–E03, F03–F05. Proposta de formato canônico em UTF-8 e versionado. Definir ordem de campos, arrays, codificação dos números e horários UTC, além de separação inequívoca de campos. Guardar os bytes ou a estrutura reproduzível. O selo certifica o conteúdo da lista planejada.

Proposta concreta (a decidir, §9): JSON canônico pelo RFC 8785 (JCS), que tem implementação em Dart e TypeScript. Só inteiros e strings, sem números decimais. Chaves em ordem lexicográfica, sem espaços, UTF-8. Dezenas como inteiros em ordem crescente, jogos na ordem da lista, horários em UTC no formato `AAAA-MM-DDThh:mm:ssZ`, IDs em minúsculas. O código público é formado pelos 8 primeiros caracteres hexadecimais em maiúsculas, separados em dois grupos (`A3F9-77C2` no plano). Vetor de teste ilustrativo, a ser fixado nos testes:

```text
{"bolao_id":"00000000-0000-0000-0000-000000000001","concurso":3100,"config_versao":1,"formato":"so6","jogos":[{"custo_ct":600,"dezenas":[6,10,17,23,41,58],"ordem":1},{"custo_ct":600,"dezenas":[3,10,17,29,44,51],"ordem":2}],"selada_em":"2026-12-30T23:04:00Z","v":"lista-v1"}
SHA-256 = c0283ebe86253a58fc48ec3d7e73b1f273268b6291e2fdcc66126eaa2b33e541 → código C028-3EBE
```

30/12 20:04 em Brasília (selo depois do prazo de 2 h que vai de 18:00 a 20:00 — D-01) corresponde a 23:04 UTC. Alterações de registro oficial aparecem em trilha de correção visível que referencia a lista selada.

```text
fechamento (fechar_bolao):
    usar a configuração já congelada em publicar_bolao (momento em aberto, L-69); congelar ranking e estratégia ou regras de seleção
    entrada_hash = SHA256(canon("entrada-v1", entradas congeladas))
    semente = 32 bytes de gerador criptográfico do servidor
    compromisso = SHA256(canon("semente-v1", bolao_id, entrada_hash, semente))
    registrar e publicar o compromisso antes de gerar candidatos

fim do prazo de confirmação (finalizar_conciliacao, D-01):
    congelar cotas elegíveis e orçamento; remontar a candidata final
    com a mesma semente se a base mudou

montagem:
    para cada formato autorizado, derivar fluxo de bytes de
        SHA256(canon("sorteio-v1", semente, formato, contador crescente))
    amostrar por rejeição para evitar viés de módulo
    sortear sem reposição dentro de cada jogo e aplicar regras de duplicidade
    registrar versão, formato, desempates e entradas para reprodução

selagem:
    lista = canon("lista-v1", bolao_id, concurso, versao_config,
        formato, jogos em ordem e dezenas em ordem crescente, custos, selada_em_utc)
    digest_lista = SHA256(lista)
    mostrar prefixo formatado do digest e publicar o digest completo
    publicar semente revelada e material de verificação sem dados pessoais

evento de auditoria:
    anterior = hash da última sequência ou 32 bytes zero no primeiro evento
    atual = SHA256(canon("evento-v1", bolao_id, seq, tipo, ator_ref,
        ocorrido_em_utc, dados_publicaveis, anterior))
    inserir o evento e agendar carimbo da ponta quando aplicável
```

A verificação recompõe o compromisso, reproduz as partes geradas e recalcula o selo sobre a lista final. Jogo manual ou escolhido pelo ranking deve aparecer com sua origem. Compromisso prévio e geração reprodutível permitem detectar troca da semente ou das entradas após publicação. A visibilidade do compromisso e seu carimbo afetam a prova contra tentativas anteriores à publicação. O compromisso não impede que o próprio servidor teste várias sementes contra as entradas já congeladas antes de publicá-lo. Mitigação proposta: sortear a semente e publicar o compromisso (sem `entrada_hash`) na publicação do bolão, antes de existir qualquer sugestão, e no fechamento só vincular `entrada_hash`; ou misturar um valor externo imprevisível. Política de seleção prévia e ancoragem estão na seção 9.

| Caso | Resultado esperado |
|---|---|
| Mesma lista e metadados com ordem diferente de chaves no objeto de transporte | A forma canônica e o hash coincidem. |
| Alterar uma dezena, ordem de jogo ou custo selado | O hash completo diverge. Alterar só um registro posterior conserva o selo original e acrescenta evidência. |
| Dois hashes com o mesmo prefixo | Usar identificador de bolão mais hash completo ou resolver ambiguidade. Nunca validar só pelo prefixo. |
| Mesma semente, parâmetros e versão | Reprodução idêntica. Semente alterada falha no compromisso. |
| Cortar ou alterar evento antigo | Verificação falha com sequência ou hash inconsistente. Uma reescrita da cadeia anterior a uma ponta ancorada falha contra o carimbo preservado. |
| Upload recebido após o sorteio | Hash pode ser válido. Classificação de envio posterior permanece na prova. |

### 8.3 Conferência de acertos

Etapas 8–10 · T32–T42 / E04–E06, F04, G01–G02. Calcular por aposta simples contida no jogo maior. Separar resultado hipotético de prêmio elegível. Usar a evidência de registro para distinguir aposta real de transcrição ou jogo omitido.

```text
para jogo na lista selada:
    se registrado: dezenas = dezenas reais do registro vigente
    senão: dezenas = dezenas planejadas e marcar "teria acertado"
    n = quantidade(dezenas)
    k = tamanho da interseção(dezenas, dezenas sorteadas)
    para j em {4, 5, 6}:
        quantidade[j] = C(k, j) × C(n-k, 6-j)
    contribuir ao prêmio somente se registrado e apto
    gravar versão do resultado, versão do registro e contagens por faixa
```

`C(a,b)` vale zero para `b < 0` ou `b > a`. As contagens multiplicam os valores unitários da faixa quando disponíveis. Resultado provisório pode mostrar simulação identificada. A conferência persistida e o cálculo definitivo usam a versão oficial.

| Caso | Entrada | Resultado esperado |
|---|---|---|
| Jogo simples | 6 dezenas, 4 acertos | 1 quadra. |
| Jogo maior | 8 dezenas, 5 acertos | 3 quinas e 15 quadras. |
| Jogo maior com sena | 8 dezenas, 6 acertos | 1 sena, 12 quinas e 15 quadras. |
| Correção documentada | Jogo 05 real com 04, 10, 17, 22, 44, 55. Resultado 04, 10, 17, 29, 44, 55. | 1 quina se registrado. A duplicação do jogo 02 na folha T34 é ilustrativa e conflita com a regra da etapa 7 e com E04. |
| Omitido | Mesmo jogo de 5 acertos, sem registro | “Teria acertado”, contribuição financeira zero. |

### 8.4 IR e rateio pelo maior resto

Etapas 11–12 · T43–T47 / G03–G06. Três visões. **Estimado** usa o melhor dado disponível, com origem e incerteza. **Oficial** usa as faixas publicadas e a semântica de cada valor. **Recebido** usa o líquido comprovado pelo organizador e explicado em caso de diferença. Taxas de arrecadação e sobra dos jogos ficam em conta informativa separada do prêmio.

Regra do plano: **IR de 30% retido na fonte sobre o prêmio bruto** (fatos principais e etapa 11; T43/G03 mostra "IR retido (30%) − R$ 0,30·B"). A alíquota vem de `config_loteria.aliquota_ir_bp` (3000). O plano não define limite de isenção, unidade de incidência (por prêmio, por faixa ou por bilhete) nem regra de arredondamento do IR: são lacunas para o contador (§9) e não entram no cálculo até decisão. A natureza dos valores publicados (bruto ou líquido) também precisa ser confirmada. Se a fonte já informa líquido, usar esse valor e apresentar IR apenas quando houver dado confiável. O líquido efetivamente recebido com comprovante é a base do rateio confirmado. No modo Bolão CAIXA (2027 — D-03) cada titular resgata o recibo individual e esse fluxo coletivo é dispensado.

```text
se a fonte informa bruto:
    bruto_total = soma(contagem_faixa × valor_unitario_faixa_ct) dos jogos registrados e aptos
    ir = arredondar(bruto_total × aliquota_ir_bp / 10000, regra_a_definir)   # 30%, plano
    liquido_estimado = bruto_total - ir
    marcar como estimativa enquanto unidade de incidência e arredondamento não forem validados
se a fonte informa líquido: adotar os líquidos publicados
se faltar informação fiscal: conservar a faixa e indicar estimativa incompleta

liquido = liquido_recebido_comprovado para confirmação
cotas = snapshot de cotas pagas e elegíveis ao fim do prazo de confirmação (D-01)
W = soma dos pesos das cotas
se W = 0: bloquear confirmação e abrir pendência
para cota:
    numerador = liquido × peso_da_cota
    parcela[cota] = numerador div W
    resto[cota] = numerador mod W
faltam = liquido - soma das parcelas
ordenar por resto decrescente e número de cota crescente como desempate proposto
adicionar 1 centavo a cada uma das primeiras "faltam" cotas
agrupar parcelas pelo beneficiário elegível
verificar soma final = liquido e gravar parcelas, ordem e versão
```

Uma cota tem peso 1 no MVP. A divisão por cota preserva o resultado quando um participante tem várias cotas. A sobra intermediária da divisão é distribuída integralmente pelo maior resto. A sobra do orçamento dos jogos segue prestação de contas e decisão própria. Atenção: o combinado do plano (etapa 1, B05) diz "sobra de centavos fica no caixa do bolão" e T43 cita "sobra de arredondamento", mas o maior resto não deixa sobra de centavos no rateio. A frase só faz sentido para a sobra do orçamento dos jogos ou com truncamento. Ver §9 e L-46.

| Caso | Entrada | Resultado esperado |
|---|---|---|
| IR 30% sobre o bruto | Bruto 120.000, `aliquota_ir_bp` 3000 | IR 36.000, líquido estimado 84.000. Valores em centavos. |
| Arredondamento do IR | Bruto 100.001 | 30% = 30.000,3 centavos. Resultado depende da regra a definir (§9); o teste fixa a regra quando decidida. |
| Fonte já líquida | Faixa publicada como líquido de 84.000 | Mantém 84.000 como líquido, sem aplicar IR de novo. |
| Maior resto e empate | 100 centavos, três cotas de peso 1. Um titular tem cotas 1 e 3. | Cada parcela 33, resto 1 em todas; falta 1 centavo e o desempate por número dá à cota 1. Cotas 34, 33, 33. Titulares recebem 67 e 33. |
| Exemplo da Virada | Líquido 83.999, 36 cotas | 83.999 = 36 × 2.333 + 11. Cotas 1–11 recebem 2.334 e cotas 12–36 recebem 2.333. Soma 25.674 + 58.325 = 83.999. |
| Valor real difere | Estimado 84.000, recebido 83.999 com prova | Diferença −1 exibida com justificativa. Distribuição final soma 83.999. |
| Zero ou ausência de cotas | Líquido 0 com cotas elegíveis; cotas elegíveis vazias | No primeiro caso, parcelas zero e fluxo sem repasse. No segundo, bloquear rateio coletivo e abrir ocorrência. |

### 8.5 Casos de integração e concorrência

| Caso | Resultado esperado | Etapa e telas |
|---|---|---|
| Duas reservas da última cota | Uma reserva vence o lock. A outra recebe lotação e pode ir para a fila. O Passe não limita vagas (D-06). Nenhum pagamento é criado para a tentativa rejeitada. | 2–3 · T11–T17 / C02–C05 |
| Reserva expira antes do webhook de um crédito tempestivo | Até `conciliacao_ate`, com a reserva protegida, aplicar na cota original. Depois da base final, ou se a vaga mudou de mãos, abrir ocorrência; a cota fica de fora e o organizador devolve pelo banco (D-01). | 3–5, 7 · T14–T19, T23–T31 / C03, D01–D04, E02 |
| Webhook repetido ou fora de ordem | Um pagamento, uma alocação e um aviso lógico. Evento de expiração posterior preserva crédito já confirmado. | 4–5 · T18–T19, T23–T26 / D02, D04 |
| Pix de 5.100 para reserva de 5.000; Pix simples depois do prazo | Marca divergência, preserva o crédito para conciliação e registra devolução ou ajuste somente após evidência. | 4–5 · T18–T19, T23–T26 / D01, D03–D04 |
| Troca de recebedor com Pix antigo em aberto | Pausa emissão. Antigo permanece rastreável e conciliável apenas no destino original. Participantes recebem aviso. | 4–5 · T18–T19, T23–T26 / D06 |
| Desistência de cota paga antes do corte | Registra pedido e devolução externa. Elegibilidade e liberação seguem a política de confirmação. | 3–5, 7 · T14–T26, T29–T31 / C03, D03–D04, F02, E02 |
| Foto pendente ou atrasada | Escala ao co-organizador. Foto tardia preserva hash e sinalização. Código de controle do original fica privado. | 9 · T36–T39 / F03–F04 |
| Resultado provisório ou aprovador repetido | Provisório visível. Segunda aprovação pela mesma conta não promove para oficial. | 10 · T40–T42 / G02 |
| Organizador some após resgate ou repasse contestado | Prêmio fica pendente. Exibe cobrança, contato autorizado do co-organizador e dossiê conforme escopo. Encerramento fica bloqueado. | 12 · T44–T46 / G04–G06 |

## 9. Lacunas e decisões em aberto

| Pergunta | Recomendação para decidir | Etapa e telas |
|---|---|---|
| Qual o tipo padrão e quais os limites oficiais por canal? O plano registra fontes divergentes e sugere CAIXA pré-selecionado em grupos presenciais. | **Decidido: D-03** (tipo): padrão 2026 = bolão entre amigos; Bolão CAIXA oficial fora do MVP (2027, fluxo próprio). Limites por canal continuam a validar: validar limites, custos, horários, fuso, concurso, recibos e marcos de resgate. Versionar por modalidade e canal. Usar as datas e valores nominais do plano como dados de planejamento. | 1, 7–8, 10–12 · T05–T09, T29–T35, T40–T47 / B01–B05, E02–E06, G01–G06 |
| O Passe tem preço fixo ou faixa de participantes? Qual o teto, contagem de ativos e momento de cobrança? | **Decidido: D-06, D-08, D-09.** Preço fixo, grátis até N (valores em configuração); bloqueia só o selo, nunca a reserva; desligado na Virada 2026; quando ligado e não pago no limite, sela mesmo assim e vira pendência do organizador. A Virada mede uso para definir N. Restante (histórico, para quando ligar): fechar com produto e jurídico antes de publicar. O quadro do plano propõe grátis até 3 e preços de 490, 990, 1.990, 3.990 e 7.900 centavos para até 10, 25, 50, 100 e acima de 100. O debate sugere teto 100 sob teste de carga, senão 50, e acima de 100 em 2027. Definir se organizador e reservas pendentes contam e quando recuperam vaga. Definir upgrade, reversão de compra, compra após prazo e saída da fila. | 1, 3, 7 · T05–T09, T17, T29–T31 / B05–B06, C05, E02–E03 |
| Quando a reserva perde validade perto do fechamento e como resolver Pix em verificação? | **Decidido: D-01** (corte): só entra cota com pagamento confirmado; prazo de 2 h após o fechamento para marcar pagos; o resto fica de fora e o organizador devolve pelo banco. Ainda a definir: propor vencimento pelo menor entre 48 h e o corte. Estabelecer janela curta com reserva protegida e entrada fechada. Negociar a menor validade que o provedor suporta. Definir conciliação de Pix a menor, a maior ou duplicado, critérios de corte e tratamento de devolução atrasada. Preservar o snapshot após selar. | 3–5, 7 · T14–T19, T23–T31 / C03–C05, D01–D04, E02 |
| A fila é por ordem de entrada? A oferta segura cada vaga? Como tratar quem quer várias cotas? | Escolher prazo, ordem e política de aceite parcial. Considerar oferta temporária com consumo único. Descrever quem vê posição. O limite do Passe não altera a fila (D-06). | 2–3 · T11–T17 / C02–C05 |
| Como pessoas sem smartphone comprovam aceite, recebem bilhete e confirmam prêmio? | Definir fluxo presencial auditado e vinculação posterior com prova de identidade independente do organizador. Fixar recuperação de conta para número reciclado ou perdido. | 2–3, 12 · T02–T03, T11–T17, T20–T22, T44–T46 / A03–A04, C02–C03, F02, G05 |
| Qual a pausa na troca de Pix, e o que acontece com cobranças e reservas anteriores? | Validar as 24 h do canvas, exigir evidência da mudança e decidir se prazo original é prorrogado. Definir retomada, invalidação e autorização de conciliação pelo destinatário antigo. | 4–5 · T18–T19, T23–T26 como referências próximas / D06 |
| Quais são os contratos de integração e o escopo do beta? | **Decidido: D-07, D-12** (escopo): primeira versão no modo simples; AbacatePay automático em beta, condicionado ao aceite escrito e à verificação de "sem saque" (L-04, L-54); lojas e RevenueCat depois da Virada. Ainda a obter: obter aceite escrito do AbacatePay para contas dos organizadores e Passe, confirmar permissões, suporte a idempotência, cancelamento, assinatura e conciliação. Validar canal de OTP, billing das lojas e RevenueCat. Retomar a proposta de reembolso por API pós-MVP só com decisão expressa sobre a fronteira de movimentação de dinheiro. | 1, 3–5 · T07a, T17–T19, T23–T26 / B04, C05, D01–D06 |
| Como alterar combinados após o primeiro pagamento? E como operar cancelamento, desistência e transferência? | Exigir versão nova, aceites auditáveis e política para quem recusar. Recomendar aprovação de ambas as partes na transferência elegível, com revogação da verificação antiga. Definir quando devolver, quando liberar a cota e o que encerra devolução no cancelamento. | 1, 3–8 · T05–T09, T14–T35 / B05, C03, D03–D06, F02, E02–E06 |
| O servidor sela no prazo ou o organizador confirma? Quando termina a revisão? | **Decidido: D-02, D-09.** O app monta sozinho no fechamento com o formato da criação; o organizador revisa e toca "Selar"; sem toque até o horário limite (configuração), o app sela sozinho e avisa todos. O Passe não pago não impede o selo (D-09). `montado` = montado e selado. | 6–7 · T27–T31 / A06, E01–E03 |
| Como montar formatos equilibrado e concentrado, resolver empates no ranking e provar que não houve nova tentativa? | Fixar objetivo de composição, desempate, ordenação, versão canônica e limites antes de programar. Publicar e ancorar compromisso, entradas e regra de seleção antes de gerar. Se a escolha ocorrer após revisão, tornar formatos e suas listas determinísticas a partir do mesmo compromisso. | 6–7 · T27–T31 / E01–E03, F05 |
| Como lidar com registro incompleto, divergência de valor e correção após o sorteio? | **Decidido: D-05** (registro incompleto): organizador declara os jogos não registrados; prêmio só dos registrados; devolução proporcional calculada e registrada antes do sorteio. Ainda a definir: definir prova, alçada e cutoff da revisão. Exigir triagem para alteração tardia, mantendo as versões anteriores e suspendendo repasses impactados. Definir cálculo de devolução proporcional e o desfecho se nenhum jogo foi registrado. | 8–11 · T32–T44, T47 / E04–E06, F03–F04, G02–G03 |
| Qual instante determina envio de foto no prazo, e qual carimbo usar? | Fixar recepção completa validada e a fronteira das 22h. Validar emissor, protocolo, SLA e prova de verificação. Definir sinalização de foto entre limite e sorteio, completação após o sorteio e atraso do carimbo. | 9 · T36–T39 / F03–F05 |
| Quando promover um resultado obtido pela API a oficial? | Definir prova aceita, política de inconsistência, latência e fluxo de retirada de versão oficial. No fallback usar duas aprovações sobre o mesmo hash e registrar origem. | 10 · T40–T42 / G01–G02 |
| Qual a unidade fiscal do IR, se existe limite de isenção, a natureza dos valores e o método do Termo de Rateio? O plano só diz "30% retido na fonte". | Implementar 30% sobre o bruto, como no plano. Perguntar ao contador se há limite de isenção e qual a unidade de incidência; só então criar campo de limite na configuração. Validar também momento e regra do arredondamento, risco fiscal do repasse e limites de resgate. Harmonizar maior resto com o documento jurídico que usa truncamento. Fixar desempate e o tratamento de sobras, devoluções e retificações. | 1, 8, 11–12 · T05–T09, T32–T35, T43–T47 / B05, E04–E06, G03–G06 |
| Quando começam os cinco dias de atraso e quais ações cabem ao co-organizador? | Usar marco auditável e aprovado, como a confirmação do recebimento do prêmio pelo organizador. Definir permissões, contato com consentimento, triagem de contestações, dossiê mínimo e encerramento nos fluxos sem prêmio, oficial e com pendência prolongada. | 9, 11–12 · T36–T39, T43–T47 / F03–F04, G03–G06 |
| Quais dados ficam públicos, retidos ou aparecem no dossiê? Qual papel LGPD cabe a cada parte? | Validar dados do convite, projeções de pagos, retenção de prova, revisão de CPF e papéis com jurídico. Separar exportação do titular, projeção do grupo e documentos restritos. Definir o recorte público do selo e os limites da reputação. | 1–12 · T05–T47 / B05–B06, C02, D03–D06, F02–F05, G03–G06 |
| A "sobra de centavos no caixa" do combinado é compatível com o maior resto? | O maior resto distribui todos os centavos do líquido. Decidir se o combinado se refere só à sobra do orçamento dos jogos (recomendado) e reescrever o texto do combinado e de T43 junto com o Termo de Rateio (L-46). | 1, 11 · T05–T09, T43 / B05, G03 |
| Onde ficam as chaves de API dos organizadores e como provar que não têm permissão de saque? | **Decidido: D-11** (armazenamento): chaves dos organizadores cifradas no Supabase Vault; sem Infisical. Ainda em aberto: confirmar com o AbacatePay se há endpoint que lista as permissões da chave (L-04); sem isso, o texto "sem permissão de saque" vira instrução ao organizador, não verificação do app. Decidir quem paga o "Pix de teste de R$ 0,01" de B04. | 1, 4–5 · T07a / B04 |
| O card de saldo do AbacatePay (T23 automático / D04) lê a conta? | Recomendar calcular pelos pagamentos confirmados, sem ler saldo, para não ampliar o escopo da chave. | 5 · T23–T26 / D04 |
| O compromisso da semente sai na publicação ou no fechamento? | O plano diz "no fechamento". Recomendar publicar o compromisso da semente na abertura e vincular as entradas no fechamento, para que o servidor não consiga testar sementes contra o ranking já conhecido. | 6–7 · T27–T31 / E01–E03, F05 |
| O que entra na Virada e quais extensões ficam para depois? | **Decidido: D-07, D-10, D-12.** Modo simples, entre amigos, selo, fotos, resultado e rateio; telas novas X01, X03, X04, X09, X14, X17, X20 (mínimas X15, X06); repetição (X18) e dossiê (X19) depois; app só na Web em 2026. Ainda a fazer: consolidar MVP por dependência e testar carga de pico. O debate pede dossiê mínimo e gravação de eventos de reputação em 2026. Repetição, reputação exibida, OCR, grupos permanentes e monetizações adicionais precisam de corte explícito. Validar convite por indicação e manter a decisão sobre abertura pública condicionada ao produto e jurídico. Confirmar marca separadamente. | 1–2, 9, 12 · T05–T13, T36–T39, T44–T46 / B01, B06, C01–C02, F03–F04, G06 |

## Revisão (Claude, 2026-12-02)

Revisão cética contra o brief, o plano e o índice do canvas. Detalhes em [revisao/revisao-backend.md](revisao/revisao-backend.md).

**Corrigido neste arquivo**

- IR: o mapeamento aplicava 30% só acima de um "limite configurado" (`limite_ir_ct`), que o plano não prevê. Agora segue o plano: 30% sobre o bruto, alíquota na configuração. Removido `limite_ir_ct`; exemplos refeitos (bruto 120.000 → IR 36.000 → líquido 84.000).
- Rateio: incluído o exemplo da Virada (83.999 em 36 cotas: 11 × 2.334 + 25 × 2.333) e explicado o empate do exemplo de 100 centavos. Apontado o conflito entre "sobra de centavos no caixa" e o maior resto.
- Transições: explicitado `SELECT ... FOR UPDATE` na linha do bolão no início de cada função.
- SECURITY DEFINER: `search_path` vazio, ator por `auth.uid()`, `REVOKE EXECUTE` de `PUBLIC/anon/authenticated` e RPCs internas em esquema não exposto, só para `service_role`.
- RLS: lista de pagos por view/RPC com nome curto e quantidade; sugestões invisíveis até o fechamento, inclusive ao organizador.
- Realtime: tabelas com colunas privadas fora da publicação; Broadcast em canal privado com payload mínimo.
- Storage: políticas por prefixo `bolao_id`, upload só por URL assinada.
- Append-only: `REVOKE UPDATE/DELETE/TRUNCATE` e trigger de bloqueio na auditoria e nos itens selados.
- Webhook: Edge sem verificação de JWT, rejeição antes de interpretar o corpo e reconsulta da cobrança antes de confirmar.
- pg_cron: token de serviço no Vault, nunca no texto do job.
- Selo: proposta de serialização canônica (RFC 8785) com vetor de teste calculado.
- Commit-reveal: apontado o risco de o servidor testar sementes antes de publicar o compromisso, com mitigação.
- Estados: tabela de correspondência entre estados internos e os rótulos do bilhete e do passo a passo.

**Conferido e mantido**: contas de 8.1 (166 jogos/99.600/400; 150/90.000/0; C(8,6) = 28; diferença de 600), 8.3 (3 quinas e 15 quadras; 1 sena, 12 quinas e 15 quadras; jogo 05 com 5 acertos) e a sintaxe dos blocos Mermaid (flowchart, erDiagram, stateDiagram-v2). Nenhum trecho faz o app receber, guardar ou movimentar dinheiro, registrar aposta ou pagar prêmio.

**Ficou como lacuna (§9)**: limite de isenção e unidade de incidência do IR; arredondamento do IR; sobra de centavos × maior resto; armazenamento das chaves dos organizadores e verificação de "sem saque" (L-04); saldo do AbacatePay; momento do compromisso da semente; nomes de pagos para visitante (L-52); encerramento sem "Recebi" (L-17).

## Atualização com as decisões (2026-12-02)

**O que mudou**

- Arquitetura (D-11, D-12): diagrama sem Infisical, com "Secrets das Edge Functions + Vault" dentro do Supabase; Supabase Pro em São Paulo (sa-east-1); Web como canal de 2026; app Android/iOS, lojas/RevenueCat e push nativo FCM marcados "depois da Virada"; notificação do navegador acrescentada (D-04). Novos tópicos de hospedagem e segredos abaixo do diagrama.
- Fechamento (D-01): `fechar_bolao` não congela mais as cotas elegíveis nem o orçamento; só bloqueia entrada e sugestões, congela o ranking, fixa `conciliacao_ate` e `selo_limite_em` e monta candidata provisória. Nova transição `finalizar_conciliacao` (estado `fechado` → base final), com tarefa agendada no `conciliacao_ate`, que congela `cota_elegivel`, orçamento e candidata final, vence reservas não confirmadas e gera devoluções pendentes. Ajustados modelo de dados (`bolao`, `fechamento`, `config_loteria`), máquina de estados, catálogo, webhooks, pg_cron, 8.1, 8.2, 8.4 e 8.5. Nomes alinhados com `04-fluxos-de-apoio.md`, fluxo 5.
- Selo (D-02, D-09): `selar_lista` pelo organizador ou automático no `selo_limite_em`, com nova tarefa agendada "Selo automático no limite"; `montado` = montado e selado; Passe não pago não impede o selo e vira pendência do organizador.
- Registro incompleto (D-05): `concluir_registro` com declaração dos jogos não registrados (X17), devolução proporcional gravada antes do sorteio e prêmio só dos registrados; lembrete no pg_cron e caso de teste de 8.1 ajustados.
- Passe (D-06, D-08, D-09): desligado em 2026 por configuração; nunca bloqueia reserva nem gera fila (removido "limite do plano" de reserva, fila, erros e concorrência); `criar_bolao` recusa organizador com Passe pendente quando o Passe estiver ligado.
- Bolão CAIXA marcado como 2027 (D-03) em `bolao.tipo`, `recibo_oficial_cota`, `associar_recibo_oficial`, encerramento oficial, bilhete e IR.
- Modo simples como primeira versão e AbacatePay em beta (D-07); telas X04, X05, X06, X07, X08, X09, X10, X15, X17, X18, X19, X20 citadas com o escopo da D-10.
- Avisos (D-04): navegador, WhatsApp com mensagem pronta e convite para instalar; sem SMS de aviso; custo do SMS de login em aberto (L-83).
- Tabela de lacunas (§9): marcadas como decididas as linhas de tipo padrão (D-03), Passe (D-06/D-08/D-09), corte de reservas (D-01), escopo de integrações (D-07/D-12), selo (D-02/D-09), registro incompleto (D-05), chaves dos organizadores (D-11) e escopo da Virada (D-07/D-10/D-12).

**Contradições ou pontos não resolvidos pelas decisões**

- Compromisso da semente: o pseudocódigo de 8.2 ainda calcula `entrada_hash` no `fechar_bolao`, mas pela D-01 as cotas e o orçamento só congelam em `finalizar_conciliacao`. Ficou proposto que o compromisso cubra ranking e regras (congelados no fechamento) e que a candidata final seja remontada com a mesma semente; confirmar no plano de implementação (junto com a recomendação de publicar o compromisso na abertura).
- `04-fluxos-de-apoio.md`, fluxo 5, passo 5 ainda fala em `selo_bloqueado_passe` e espera do Passe; pela D-09 o selo não espera. Este arquivo segue a D-09. *Resolvido na checagem cruzada (2026-12-02):* D-06 + D-09 juntas dizem que, com o Passe ligado e não pago, só o selo **manual** é recusado antes do `selo_limite_em` (evento `selo_bloqueado_passe`) e que no limite o app sela mesmo assim; o `selar_lista` (§3) e o `04` agora dizem o mesmo.
- Onde fica a pendência do Passe (estado em `compra` ou tabela própria) não está decidido; aqui foi descrito como estado da compra.
- X01 (minha conta) e X04 (excluir conta) entram na 1ª versão (D-10), mas o catálogo de operações não tem RPCs de conta/exclusão; falta mapear.
- Configuração congelada em `publicar_bolao` × fixada na criação (L-69) continua para o plano de implementação (DECISOES.md, ajustes pendentes).
- Pagamento `informado` sem confirmação no fim do prazo: tratamento de "pendência de verificação" segue como proposta de L-75 (04, fluxo 5), não decidido.
- A seção "Revisão (Claude, 2026-12-02)" foi mantida como registro histórico; a menção ao armazenamento das chaves como lacuna foi superada pela D-11.
