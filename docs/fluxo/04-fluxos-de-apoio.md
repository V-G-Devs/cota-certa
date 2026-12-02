# 04 — Fluxos de apoio

> Atualizado em 2026-12-02 com as decisões D-01 a D-14 (ver DECISOES.md).

[Decisões D-01 a D-14](DECISOES.md) · [Plano do sistema](00-fonte/plano-cota-certa.md) · [Canvas](00-fonte/telas-do-canvas.md) · [Backend](01-backend.md) · [Frontend](02-frontend.md) · [Passo a passo e L-01 a L-61](03-passo-a-passo.md)

As decisões prevalecem sobre os exemplos anteriores. As referências T vêm do plano, A–G do canvas e X deste documento. Os contratos, tabelas e eventos novos são propostas de implementação. As escolhas de produto têm referência à lacuna correspondente, decidida pela D-13 ou pela D-14.

O MVP usa o bolão entre amigos e o Pix simples na chave do organizador. O fluxo próprio do Bolão CAIXA fica para 2027 pela D-03. O Pix automático de cotas fica no beta condicionado da D-07. Em 2026 o app sai só na Web; Google Play, App Store, RevenueCat e push nativo ficam para depois da Virada (D-12). A cobrança do Passe fica desligada pela configuração nos bolões de 2026 (D-08). O escopo de telas da primeira versão segue a D-10.

Valores em BRL ficam em centavos inteiros com sufixo `_ct`. Prazos usam o relógio do servidor e o fuso do concurso na exibição. RPCs derivam o ator da sessão, verificam papel e escopo e travam a linha de `bolao` nas transições. A transação grava efeito, auditoria e avisos pendentes. Repetir a mesma chave de idempotência com a mesma entrada retorna o resultado anterior. Uma entrada diferente com a mesma chave gera conflito. Integrações externas usam filas e retentativas fora do lock. Segredos do servidor ficam nos secrets das Edge Functions do Supabase e no Supabase Vault; o build do app recebe só a URL e a chave pública do Supabase via `--dart-define` (secrets do GitHub Actions); o desenvolvimento local usa `supabase start` com chaves de teste (D-11).

O histórico do bolão é encadeado e somente de acréscimo. Os eventos novos usam referências opacas e fatos de prestação de contas. Telefone, chave Pix, CPF, comprovante bruto, texto de denúncia e nome editável ficam fora dos dados usados para calcular os hashes. Os eventos privados de conta e da equipe têm acesso próprio. A projeção do grupo mostra nome curto e quantidade de cotas pagas, além dos fatos do bolão previstos para o grupo.

## 1. Conta do usuário

**Objetivo.** Manter a mesma conta ao trocar de telefone, permitir editar o perfil e registrar o aceite dos documentos vigentes e a declaração de 18+.

**Quem faz.** Participante e organizador autenticados. O Supabase Auth verifica o telefone por código SMS, com sessão longa: a pessoa entra uma vez por aparelho e continua conectada até sair (D-13.19). A equipe atende a recuperação prevista em L-28, com o procedimento de L-62.

### Passos

1. **Usuário** → confirma o telefone por OTP → A03–A04 / T02–T03 e X03, etapas 1 e 3 → Auth mantém o identificador da conta e o backend lê o conjunto vigente de documentos → visitante ainda pode ler C02 / T12, etapa 2. O grupo ainda vê apenas os dados do bolão.
2. **Usuário** → declara ter 18 anos ou mais e aceita a versão apresentada dos Termos de Uso e da Política de Privacidade → X03, etapas 1 e 3 → `registrar_aceites_conta` grava versões, hash, horário e origem, com `documentos_conta_aceitos` e `maioridade_declarada` → outros usuários não veem a declaração. A reserva em C03 / T14, etapa 3, continua exigindo aceite dos combinados do bolão e a evidência de maioridade de `aceite_combinado`.
3. **Titular** → altera nome curto, adiciona/remove foto ou cadastra chave Pix para receber prêmio → X01 a partir de A05, etapas 1, 3 e 12, e atalho em F02 / T20 ou G05 / T44 → `atualizar_perfil`, `publicar_foto_perfil` e `salvar_chave_premio` atualizam dados privados e versões, com eventos privados `perfil_atualizado`, `foto_perfil_atualizada` e `chave_premio_atualizada` → grupo vê o nome curto na projeção autorizada. A foto fica no perfil privado (D-14.1, L-64). Em G04 / T45, etapa 12, o organizador vê a chave do titular somente para repasse devido; alteração para um repasse pendente exige nova conferência.
4. **Titular** (depois da 1ª versão — D-10; no começo a troca de telefone é feita por suporte/e-mail) → solicita troca de telefone e confirma a posse do número atual e do novo → X02, etapas 1 e 3, com OTP no padrão A04 / T03 → Auth altera o telefone no mesmo usuário; `concluir_troca_telefone` encerra o desafio, atualiza `verificado_em`, revoga as sessões anteriores e grava `telefone_alterado` → cotas, papéis e histórico continuam no mesmo titular. O grupo não recebe o telefone. Sem acesso ao número antigo, X02 encaminha para recuperação L-28/L-62.
5. **Sistema e usuário** → publicam nova versão e pedem confirmação na próxima entrada ou ação protegida → X03, etapas 1–12 → `ler_documentos_vigentes` identifica o aceite ausente e `registrar_aceites_conta` registra o novo conjunto, preservando os anteriores → os bolões seguem visíveis aos membros autorizados. Pela L-63 (D-14.1), sem novo aceite ficam disponíveis leitura, obrigações existentes, suporte, exportação e exclusão. Novas reservas e criação/publicação de bolão ficam bloqueadas.
6. **Usuário** → toca em Sair → X01, etapas 1–12, retorna a A03 / T02 ou ao convite C02 / T12 quando veio da Web → `sair_da_conta` desassocia o push desta sessão (notificação do navegador em 2026; push nativo depois da Virada — D-12) e grava `sessao_encerrada`. Auth revoga a sessão corrente. O cliente fecha Realtime e limpa sessão, cache privado e chaves exibidas → outros membros continuam vendo o bolão normalmente.

### Telas necessárias

- **X01 — Minha conta**, não desenhada. Corresponde à rota `/perfil` do [02-frontend](02-frontend.md), sem artboard. Perfil, chave para prêmio e acesso a privacidade. Entrada por A05, com atalhos F02 / T20 e G05 / T44.
- **X02 — Trocar telefone**, não desenhada, depois da 1ª versão (D-10); até lá, a troca é atendida pelo suporte. Etapas de verificação, reenvio e recuperação. Reusa o padrão A04 / T03.
- **X03 — Termos, privacidade e 18+**, não desenhada. Aceite inicial, revisão de versão e declaração de idade. Integra A03–A04 / T02–T03 e C03 / T14.

### Operações e acesso

As operações de conta (X01, X03) constam no catálogo do [01-backend](01-backend.md) §4 (D-13.15).

| Operação | Quem chama | Entrada → saída | Validações |
|---|---|---|---|
| RPC `ler_minha_conta`, `atualizar_perfil` | Titular | Nome curto e revisão esperada na edição → perfil próprio e nova revisão | Limites do texto, normalização e conflito de revisão. Sem campos de contato na projeção do grupo. |
| Edge `autorizar_foto_perfil`, `publicar_foto_perfil` | Titular | Arquivo ou referência do upload → autorização curta ou foto ativa | Limite de tamanho, tipo confirmado no servidor, remoção de metadados e validação do dono. Objeto não publicado expira. |
| RPC `salvar_chave_premio`, `ler_repasses` | Titular salva, organizador lê repasses do seu bolão | Tipo, chave e escopo padrão ou bolão → versão e máscara. Parcela → destino autorizado | Valida formato, sem presumir titularidade bancária. Cifra a chave. Vincula a versão usada à declaração de repasse, sem sobrescrever envios anteriores. `chave_pix_historico` continua sendo do Pix de cota do organizador. |
| RPC `ler_documentos_vigentes`, `registrar_aceites_conta` | Visitante lê documentos públicos, titular registra | Versões exibidas e declaração 18+ → conteúdo vigente ou recibos | Exige telefone verificado. Rejeita conjunto vencido com as versões atuais. Menor ou declaração ausente impede novas ações que exigem 18+. |
| Edge `iniciar_troca_telefone`, `concluir_troca_telefone` e Auth nativo (depois da 1ª versão — D-10) | Titular | Número novo, desafio e provas OTP → troca pendente ou concluída | Limite de tentativas, expiração, reautenticação, número único e verificação dos dois números. Confirma contra Auth antes de atualizar projeções. Resposta genérica para número em uso. |
| Edge `sair_da_conta` e Auth nativo | Titular | Sessão atual → revogação e baixa do dispositivo | Operação idempotente. Invalida acesso no servidor no escopo da sessão e limpa dados locais mesmo em caso de falha de rede. |

**Dados.** Acrescentar `perfil.foto_id` e `perfil.revisao`; `perfil_privado` com chave Pix padrão cifrada, máscara e versão; `documento_conta_versao` com tipo, versão, hash, texto, publicação e vigência; `aceite_documento_conta` por titular e versão; `declaracao_maioridade` com versão da declaração e horário; `troca_telefone` com desafio, referências do Auth, estado e expiração, sem guardar OTP. Reusar `participante_privado.versao_pix` para o destino por bolão e `dispositivo_push` com referência à sessão.

**RLS e Storage.** Perfil privado, aceites e declaração são do próprio titular via projeção. Escrever só por RPC ou serviço autorizado. A equipe não tem acesso de rotina. Fotos ficam em bucket privado. O Auth guarda o telefone verificado. O histórico de conta é privado e não recebe valores de chaves ou números de telefone. O repasse consulta a chave conforme parcela e papel vigente.

```mermaid
sequenceDiagram
    actor U as Usuário
    participant A as Supabase Auth
    participant B as Backend
    U->>A: Confirma telefone por código
    A-->>U: Sessão da conta
    U->>B: Registra documentos vigentes e declaração de idade
    B-->>U: Libera ações de entrada
    U->>B: Edita perfil ou destino de prêmio
    U->>A: Verifica número atual e número novo
    A-->>B: Confirma alteração no mesmo usuário
    B-->>U: Pede entrada com o número novo
```

**Casos de borda.** OTP vencido, reenvio e código errado mantêm o número anterior até sucesso. Saída offline limpa o dispositivo e a revogação remota depende de conexão. Troca simultânea e recuperação repetida usam um desafio ativo por conta. Uma versão publicada durante o aceite pede nova leitura. Recusar o aceite ou declarar idade inferior a 18 mantém as rotas públicas e de privacidade. Foto inválida preserva a anterior. Remover chave preserva a versão vinculada a envio já declarado. Chave ausente pede atualização em G05 / T44, etapa 12, ou mensagem pronta pelo organizador. Custo do código de login por SMS (L-83, **decidido: D-13.19**): SMS pelo provedor integrado ao Supabase Auth com sessão longa; limite de envios por número e por IP, captcha antes de enviar o código e alerta de gasto mensal no provedor; antes de 10/12 comparar o preço do código por WhatsApp, que vira canal padrão com SMS de reserva se for mais barato e o Auth suportar; sem login por e-mail em 2026. Limite atingido ou captcha recusado mantém o número sem novo envio e mostra quando tentar de novo. L-62 a L-64 e L-83.

## 2. Exclusão da conta, dados e exportação

**Objetivo.** Permitir ao titular solicitar exclusão e exportação no app e pela Web e manter as provas necessárias à prestação de contas dos bolões. Em 2026 o app é a Web (D-12): a exclusão (X04) entra na 1ª versão pela Web; a exigência da Apple de iniciar a exclusão dentro do app passa a valer quando houver app nas lojas. A exportação self-service (X05) fica para depois da 1ª versão; no começo é atendida por suporte/e-mail (D-10).

**Quem faz.** Titular com identidade verificada, serviço de privacidade e equipe com papel de privacidade quando houver exceção ou recuperação.

### Passos

1. **Titular** → abre Privacidade no app ou acessa diretamente a página Web proposta `/privacidade/excluir-conta` → X04, transversal às etapas 1–12, a partir de X01 ou de link público → `consultar_impedimentos_exclusao` lê os vínculos após OTP ou recuperação verificada → a resposta só vai ao titular. A página pública explica o processo sem instalar o app e sem revelar se um telefone tem conta.
2. **Titular e sistema** → conferem pendências → X04, etapas 1–12, com atalhos A06 ou F02 / T20 para os bolões envolvidos → pela L-65 (D-14.1): o pedido **nunca é recusado** e sempre gera protocolo. Pendências mudam só o que é feito agora e o que espera. Se o titular organiza bolão em andamento ou tem cota paga, devolução, rateio ou repasse aberto em bolão em andamento, inclusive cancelado com devolução pendente, o app avisa o que ele perde (por exemplo, confirmar “Recebi” ou receber aviso de prêmio), apaga já o que não depende dessas obrigações e agenda o restante para quando a pendência terminar, com data prevista visível. Para o organizador, a alternativa é cancelar conforme D-13.3 (até o selo, ou depois sem aposta registrada) ou aguardar o encerramento; passar a organização ao co-organizador não existe na 1ª versão, porque o co-organizador mínimo não mexe em pagamentos nem sela (D-13.7) → só o titular vê o motivo, o protocolo e a condição de liberação. A exportação continua disponível. Bloquear o pedido em si pode contrariar a exigência das lojas de permitir iniciar a exclusão. A validação jurídica é provisória (D-14.5, a confirmar com advogado antes do lançamento) e as regras das lojas são conferidas antes de publicar nelas (L-65).
3. **Titular** → lê o que será apagado ou retido e confirma com autenticação recente → X04, etapas 1–12 → `solicitar_exclusao` grava protocolo, confirmação e prazo proposto da política. Bloqueia novas ações que criem vínculos. Sem pendência, revoga sessões e push. Com pendência, mantém só leitura e as ações das obrigações abertas até a fase agendada. Evento privado `exclusao_solicitada` → demais membros veem apenas alterações nas projeções, sem aviso sobre o pedido.
4. **Serviço** → revalida, processa e comunica a conclusão → X04, etapas 1–12, via consulta segura do protocolo → `executar_exclusao` expira reservas sem pagamento ou pendência de conciliação, revoga convites pessoais e tokens quando aplicável, limpa dados e desvincula identidade dos fatos retidos. Pede aos operadores a remoção do que guardam do titular, como o cliente da RevenueCat (quando houver lojas, depois da Virada — D-12), preservando o registro fiscal do Passe. Registra `exclusao_executada` e confirma conclusão ou necessidade de análise → o grupo conserva jogos, valores, devoluções, estados, prova e histórico. Identidade removida vira rótulo neutro nas projeções, como “Participante removido”.
5. **Titular** (tela própria depois da 1ª versão — D-10; no começo o pedido é feito por suporte/e-mail e a equipe gera o arquivo) → solicita seus dados em paralelo ou antes de excluir → X05 pela Web ou X01, etapas 1–12 → `solicitar_exportacao` e `gerar_exportacao_titular` preparam arquivo privado, registram `exportacao_solicitada` e `exportacao_disponivel` e informam prazo de download → acesso exclusivo do titular com nova verificação. Inclui perfil, aceites, declaração, vínculos, cotas, pagamentos, ajustes, repasses, compras e protocolos próprios. Relatos e comprovantes entram com recorte ou mascaramento de terceiros.

### Telas necessárias

- **X04 — Excluir conta e acompanhar pedido**, não desenhada, 1ª versão (D-10). Uma rota Web pública e uma entrada no app (em 2026 o app é a própria Web; a entrada no app das lojas vem depois da Virada — D-12), com verificação, impedimentos, confirmação e consulta do protocolo.
- **X05 — Exportar meus dados**, não desenhada, depois da 1ª versão (D-10); até lá, por suporte/e-mail. Solicitação, estado, validade e download autenticado na Web ou no app.

### Operações e acesso

As operações de exclusão (X04) constam no catálogo do [01-backend](01-backend.md) §4 (D-13.15); as de exportação entram quando houver X05.

| Operação | Quem chama | Entrada → saída | Validações |
|---|---|---|---|
| RPC `consultar_impedimentos_exclusao`, `solicitar_exclusao` | Titular verificado | Sessão, confirmação e chave de comando → impedimentos próprios ou protocolo | Revalida papéis e cotas sob lock. Sem cancelamento de obrigações. Comandos de publicação, reserva, conciliação e transferência respeitam o estado da conta e usam a mesma ordem de locks. |
| Edge `consultar_pedido_privacidade` | Titular | Protocolo opaco e prova de identidade → estado, prazo e resumo | Limite de tentativas, sem consulta pública por telefone. Prever recibo secreto de consulta ou canal verificado que funcione após remover Auth. Consulta pós-exclusão mostra só metadados do pedido. |
| Edge `executar_exclusao`, RPC interna `desvincular_titular` | Serviço de privacidade | Pedido apto → progresso por fase, bloqueio ou conclusão | Revalida vínculos, preservação e pedidos concorrentes. Revoga acesso antes da limpeza externa. Checkpoints para Storage, Auth e integrações. Só conclui após confirmação das fases exigidas e grava o que ficou retido por categoria. |
| RPC `solicitar_exportacao`; Edge `gerar_exportacao_titular`, `baixar_exportacao_titular` (depois da 1ª versão — D-10) | Titular e serviço | Pedido ou autorização curta → protocolo ou pacote protegido | Recorte por titular e mascaramento de terceiros. Arquivo criptografado em repouso, link curto e reautenticação. Se houver exclusão concorrente, define a entrega antes da remoção ou usa canal seguro aprovado, conforme L-67. |

**Dados.** Criar `pedido_privacidade` com tipo, referência privada do titular, protocolo, confirmação, estado, prazo e conclusão; `pedido_privacidade_fase` com tentativa, checkpoint e motivo categorizado; `retencao_dado` com categoria, fundamento, acesso, revisão e descarte previsto; `exportacao_titular` com estado, escopo, objeto privado e validade. Separar `auth.users` e as referências históricas estáveis por mapeamento removível. Remover identidade desse mapeamento sem invalidar FKs históricas nem alterar eventos ou bytes selados. Para isso, `evento_auditoria.ator_ref`, `dados_publicaveis`, o hash de entrada do fechamento e o hash da lista selada usam apenas referências opacas (por exemplo, `participante.id` e número da cota), nunca `auth.users.id`, nome, telefone ou chave Pix. O dado pessoal fica em tabela própria, fora do cálculo do hash; a exclusão apaga a linha ou a referência, e a cadeia segue verificável byte a byte.

**Apagar ou desvincular.** Retirar telefone e credenciais do Auth, foto, nome editável, chaves Pix pessoais, tokens, dispositivos e arquivos que perderam a finalidade. Apagar cópias de exportação no vencimento e caches controlados pelo app. Replicar o descarte a operadores conforme a finalidade e política. Backups expiram pelo calendário aprovado e, em restauração, reaplicam pedidos concluídos antes de disponibilizar os dados.

**Preservar ou anonimizar.** Manter jogos e hash, cotas e valores, registro real, ajustes, rateio, prova e sequência de eventos. Usar vínculos opacos por contexto. Tratar referências que ainda permitam identificação como pseudonimizadas, com acesso restrito. Prova de aceite, recibo fiscal do Passe, identificação indispensável a uma disputa e comprovante necessário ficam segregados enquanto houver finalidade e fundamento aprovados. Quando o original de uma prova contiver dado pessoal, manter o original restrito apenas pelo período necessário e exibir a versão redigida. Se houver dado pessoal legado dentro de payload encadeado, suspender sua exposição e escalar para privacidade conforme L-66. A cadeia original permanece verificável conforme o recorte autorizado.

**RLS e prazos.** Titular lê só o próprio pedido. Serviço de privacidade executa e equipe habilitada acessa exceções com motivo auditado. O grupo vê as projeções autorizadas. L-65/L-67 (D-14.1) fixam protocolo imediato, execução da parte sem pendência em até 30 dias corridos desde a confirmação, exportação completa em até 15 dias corridos e artefato disponível por sete dias. São prazos de produto, não prazos legais; a validação jurídica é provisória pela D-14.5, a confirmar com advogado antes do lançamento. Mostrar prazo e motivo de bloqueio desde o início, com andamento consultável. Em 2026 a exclusão é feita na Web (X04 na 1ª versão — D-10, D-12). Quando o app sair nas lojas (depois da Virada — D-12), prever início da exclusão em X04 dentro do app no Android e iOS (exigência da Apple) e informar na Google Play o endereço Web independente. Validar a experiência nos dois canais e os requisitos de revisão da Apple e da Google Play antes desse lançamento. Fundamentos, contagem, retenção e exceções legais seguem L-65/L-66 (regra provisória — D-14.5).

```mermaid
flowchart TD
    A[Pedido no app ou na Web] --> B[Verificar identidade]
    B --> C[Confirmar exclusão e bloquear novos vínculos]
    C --> D{Há obrigação aberta em bolão}
    D -->|Não| F[Apagar dados privados e preservar provas necessárias]
    D -->|Sim| E[Apagar o que não depende e agendar o resto com data visível]
    E -->|Pendência encerrada| F
    F --> G[Confirmar conclusão no protocolo]
    B --> H[Solicitar dados próprios]
    H --> I[Entregar exportação por acesso protegido]
```

**Casos de borda.** Telefone perdido usa L-62. Participante cadastrado presencialmente pelo organizador, sem conta própria, pede pela página Web com verificação alternativa de L-62. Dados que o organizador copiou fora do app (WhatsApp, extrato bancário) não são alcançados pela exclusão; X04 avisa isso e a divisão de papéis LGPD entre app e organizador segue a L-66 (organizador como controlador, regra provisória — D-14.5). Pedido duplicado reutiliza protocolo ativo. Reserva sem pagamento pode vencer no processamento; Pix informado ou em conciliação exige revisão para evitar descartar um direito em análise. Pagamento ou transferência concorrente provoca revalidação e, se impeditivo, suspende a execução. Excluir a conta não registra devolução, quita prêmio ou dispara estorno do Passe. Retenção por disputa tem revisão e acesso restrito. Falha no Auth, Storage ou operador deixa a fase pendente para nova tentativa; dados já apagados permanecem apagados. L-65 a L-67.

## 3. Painel interno da equipe

**Objetivo.** Triar denúncias, aplicar suspensão auditável, atender suporte, publicar configuração versionada e confirmar resultado manual.

**Escopo na 1ª versão (D-10).** Entram X09 (resultado manual com duas pessoas) e X06 em versão mínima (fila de denúncias, sem suspensão — D-13.18), além de X20 do lado do membro. X07 (suporte), X08 (configuração) e X10 (auditoria) ficam para depois: a equipe consulta pelo banco e altera configuração só pelas RPCs `propor_configuracao` e `publicar_configuracao`, e suspende só pela RPC `decidir_suspensao`, chamadas pelo SQL com usuário da equipe, nunca por `UPDATE` direto (D-13.17, D-13.18). Assim o registro de auditoria continua sendo gravado pelas RPCs.

**Quem faz.** Equipe autenticada na Web com MFA (proposta). Proposta: nenhum operador modera, suspende ou consulta em suporte um bolão do qual seja organizador ou participante. Papéis propostos de triagem, moderação, suporte, configuração, resultado e auditoria. O acesso de usuário comum e de organizador do bolão segue pelos fluxos públicos do app.

### Passos

1. **Membro** → envia denúncia e recebe protocolo → D06 / T23–T26, etapa 5, F04 / T38, etapa 9, ou G05 / T44, etapa 12, abrindo X20 → `abrir_ocorrencia` grava relato privado em `ocorrencia` e evento `denuncia_recebida` no histórico restrito → somente o denunciante vê o protocolo e o status autorizado. A denúncia segue direto à equipe.
2. **Triagem** (X06 em versão mínima na 1ª versão — D-10) → abre fila, classifica, atribui responsável e registra análise → X06, etapas 4–5, 9 e 12 → `triar_ocorrencia` grava estado, responsável e motivo, com `ocorrencia_triada` → denunciante vê o andamento previsto, preservadas as fontes e notas internas.
3. **Moderação** (na 1ª versão pelo banco: a X06 mínima não inclui suspensão — D-13.18) → decide suspender ou reativar bolão ou organizador e fundamenta → X06 completa depois; até lá, chamada SQL com usuário da equipe, etapas 1–12 → `decidir_suspensao` grava escopo, motivo, vigência e revisão, com `suspensao_aplicada` ou `suspensao_revogada` → afetado recebe aviso e canal de revisão. Se o bolão for afetado, C02 / T12 e A06, etapas 2–12, mostram status neutro. Pela L-68 (D-14.1), suspensão do bolão pausa convite e novas reservas; suspensão do organizador pausa criação e publicação e, quando necessário, ações de risco explicitadas em cada bolão. Provas, status de pagamentos, devoluções e repasses continuam consultáveis pelas partes. Operações necessárias para cumprir obrigações seguem o escopo definido na triagem.
4. **Suporte** (tela X07 depois da 1ª versão — D-10; até lá a equipe consulta pelo banco) → informa protocolo e identificador do bolão, consulta estado, prazos e divergências categorizadas → X07, etapas 1–12 → `consultar_bolao_suporte` devolve projeção mínima e registra `bolao_consultado_suporte` antes de entregar os dados → participantes não recebem aviso de consulta. A equipe vê somente o recorte autorizado.
5. **Configuração** (tela X08 depois da 1ª versão — D-10; até lá a equipe chama as RPCs pelo SQL com usuário da equipe, nunca `UPDATE` direto — D-13.17) → prepara e publica nova versão de preço do Passe, limite grátis, prazos (inclusive o horário limite do selo, padrão fechamento + 4 h — D-13.2), alíquota de IR e faixas → X08, etapas 1, 3, 7–9 e 11 → `propor_configuracao` e `publicar_configuracao` gravam autor, motivo, diferenças, vigência e `configuracao_publicada` → bolões publicados depois recebem a nova versão efetiva. A versão é congelada em `publicar_bolao`: bolões já publicados mantêm as referências existentes, e rascunhos mostram a versão vigente até publicar (D-13.10, L-69). Faixas de configuração seguem o significado de `config_loteria`. Valores oficiais por faixa de um concurso vêm do resultado versionado. Preço por faixa do Passe fica para depois conforme D-06. Nos bolões de 2026 a configuração mantém a cobrança do Passe desligada (D-08).
6. **Operador de resultado** → propõe resultado manual com fonte → X09, etapa 10 → `propor_resultado` grava versão provisória, hash do conteúdo e evidência, com `resultado_manual_proposto` → G01 / T40 continua mostrando conferência pendente enquanto faltar confirmação.
7. **Duas pessoas diferentes com papel de resultado** → confrontam o mesmo conteúdo (mesmo hash) com a fonte e confirmam separadamente → X09, etapa 10 → `confirmar_resultado` registra `resultado_manual_confirmado` a cada confirmação válida. A segunda confirmação, de pessoa distinta da primeira, torna a versão oficial e enfileira `aplicar_resultado` para cada bolão do concurso → G02 / T41–T42 mostra o oficial e só então saem avisos de prêmio. O mínimo inviolável é duas pessoas diferentes sobre o mesmo hash. Se o proponente pode ser uma delas fica em L-70. Edição cria outra versão e reinicia a dupla confirmação.
8. **Auditoria** (tela X10 depois da 1ª versão — D-10; a trilha `auditoria_equipe` é gravada desde a 1ª versão e lida pelo banco) → filtra ações por protocolo, operador, escopo e período → X10, etapas 1–12 → `ler_auditoria_equipe` devolve trilha paginada e registra a própria consulta → acesso só da função de auditoria.

### Telas necessárias

- **X20 — Denunciar e acompanhar protocolo**, não desenhada, 1ª versão (D-10). Lado do membro: formulário, protocolo e status autorizado. Corresponde à rota `/bolao/:id/denuncia` do [02-frontend](02-frontend.md), hoje sem artboard. Nunca avisa o organizador.
- **X06 — Denúncias e moderação**, não desenhada, versão mínima na 1ª versão (fila de denúncias — D-10). Fila, protocolo, decisão e revisão. A suspensão fica fora da versão mínima e é feita por `decidir_suspensao` no banco, auditada, até existir a X06 completa (D-13.18).
- **X07 — Consulta de suporte**, não desenhada, depois da 1ª versão (D-10). Consulta por protocolo e projeção mínima.
- **X08 — Configuração e versões**, não desenhada, depois da 1ª versão (D-10). Diferenças, publicação, vigência e histórico.
- **X09 — Resultado manual**, não desenhada, 1ª versão (D-10). Proposta, fonte e dupla confirmação vinculada ao conteúdo.
- **X10 — Auditoria interna**, não desenhada, depois da 1ª versão (D-10; a auditoria continua gravada). Busca restrita por ações e leituras da equipe.

### Operações e acesso

| Operação | Quem chama | Entrada → saída | Validações |
|---|---|---|---|
| RPC `abrir_ocorrencia`, `ler_protocolo`, `triar_ocorrencia` | Membro no protocolo próprio, equipe autorizada na triagem | Tipo, bolão, relato ou decisão → protocolo e estado autorizado | Vínculo aplicável, tamanho, rate limit, escopo e estado corrente. Relato e anexos privados. |
| RPC `decidir_suspensao` | Moderador, pelo SQL com usuário da equipe na 1ª versão (D-13.18) | Protocolo, alvo, escopo, motivo, ações bloqueadas e vigência → decisão ativa ou revogada | Motivo obrigatório. Trava alvo e bolão quando aplicável, revalida ações permitidas e conserva os estados e fatos de prestação de contas. |
| RPC `consultar_bolao_suporte`, `ler_auditoria_equipe` | Suporte ou auditoria, conforme operação | Protocolo, bolão ou filtros → projeção ou eventos | MFA e papel, justificativa, paginação e auditabilidade. Sem dados bancários, telefone, CPF, fotos originais ou comprovantes brutos no suporte de rotina. |
| RPC `propor_configuracao`, `publicar_configuracao` | Equipe de configuração, pelo SQL com usuário da equipe enquanto não houver X08 (única via; nunca `UPDATE` direto — D-13.17) | Valores, versão base, vigência e motivo → rascunho de versão ou versão vigente | Centavos, limite de participantes, prazos coerentes com corte e registro (horário limite do selo posterior a `conciliacao_ate` e anterior à abertura das lotéricas, campo da configuração com padrão 31/12 08:00; fechamento padrão 30/12 18:00 e máximo 30/12 20:00 — D-13.2, D-13.20), faixas válidas e IR entre 0 e 10000 pontos-base. Publicação atômica do conjunto, vigência sem sobreposição, preservação das referências de bolões existentes. |
| RPC `propor_resultado`, `confirmar_resultado`; RPC interna `aplicar_resultado` | Edge autenticada da equipe, serviço na aplicação | Concurso, dezenas, faixas, fonte ou hash da versão → proposta, confirmações ou versão oficial | Concurso e calendário conferidos, dezenas distintas, faixas coerentes e origem registrada. Unicidade por operador e versão, duas pessoas distintas, conflito de interesse tratado conforme L-70 e verificação da versão atual sob lock. Divergência com API entra em revisão L-43. |

**Dados e RLS.** Reusar `ocorrencia`, `config_loteria`, `plano`, `resultado` e `resultado_confirmacao`. Acrescentar responsável, versão e trilha de decisões à ocorrência; `equipe_papel` com escopo e vigência; `suspensao` com alvo, ações, motivo restrito, autor, vigência e estado; `config_versao` para agrupar plano e loteria e `bolao.config_versao_id` para fixar o conjunto na publicação (`publicar_bolao` — D-13.10); `auditoria_equipe` append-only com sequência, hash anterior, operador, papel, ação, escopo, motivo e resultado. Auditar também consultas, exportações internas, alterações de papel e tentativas sensíveis negadas, sem gravar conteúdo pessoal nos eventos. Evidência restrita ao protocolo e ao papel. Rotas internas verificam MFA e papel no servidor em cada operação. Sem livre consulta às tabelas, sem chave de serviço no navegador. Mudanças relevantes ao bolão geram um evento resumido na cadeia do bolão.

```mermaid
sequenceDiagram
    actor M as Membro do bolão
    actor E as Equipe autorizada
    actor C as Confirmadores
    participant B as Backend
    M->>B: Envia denúncia e recebe protocolo
    E->>B: Analisa protocolo ou consulta bolão
    B->>B: Registra leitura ou decisão
    E->>B: Publica versão de configuração
    E->>B: Propõe resultado com fonte
    C->>B: Enviam duas confirmações independentes
    B-->>M: Publica resultado oficial após validação
```

**Casos de borda.** Duas decisões sobre a mesma denúncia pedem recarregar a versão. Reativar preserva o histórico. Suspensão durante fechamento mantém o relógio e grava o impedimento de uma ação bloqueada, com escalada se houver prazo crítico. Reverter erro de configuração publica nova versão. Duas publicações concorrentes conferem versão e vigência. O mesmo operador não conta duas vezes, e aprovação de hash antigo falha. Se o resultado oficial precisar de correção após rateio ou repasse, abre ocorrência e publica revisão rastreável, conforme L-70. L-68 a L-71.

## 4. Passe do bolão — D-06 (desligado em 2026 — D-08)

> **Desligado na Virada 2026 (D-08).** A cobrança do Passe fica desligada pela configuração nos bolões de 2026. O código continua no plano, mas fora do caminho crítico; ligar depois é mudar a configuração. As telas X11, X12, X13 e X16 ficam para depois (D-10). Quando estiver ligado, vale a D-09: no horário limite do selo o app sela mesmo assim e o Passe não pago vira pendência do organizador.

**Objetivo.** Cobrar do organizador um preço fixo por bolão acima do limite grátis configurado. Antes do horário limite, o selo manual espera a confirmação do Passe; no limite, o app sela mesmo assim e o Passe não pago vira pendência do organizador, que não cria outro bolão nem publica rascunho já criado até pagar (D-09, D-13.14).

**Quem faz.** Organizador autenticado. AbacatePay na conta do app na Web. Google Play e Apple via RevenueCat no Android e iOS, depois da Virada (D-12). Serviço do Passe para reconciliação e confirmação.

### Passos

1. **Participante e sistema** → concluem reserva acima do limite grátis → C03 / T14 e C05 / T17, etapa 3 → `reservar_cotas` mantém a reserva se houver cota física e demais condições. Atualiza a exigência do Passe em transação, com `limite_gratis_ultrapassado` quando atingido o critério de L-72 → participante segue para o Pix da cota. Organizador vê o aviso em C05 / T17 e A06, etapas 3–7. Fila apenas por lotação real ou aprovação, conforme o fluxo de entrada.
2. **Organizador** → toca em Pagar Passe ou adia → C05 / T17, etapas 3 e 7, com novo conteúdo de preço fixo, ou X16, etapa 7 → `iniciar_compra_passe` grava intenção ligada a bolão, organizador, configuração, canal e produto, com `compra_passe_iniciada` → o participante segue acompanhando sua cota. Adiar mantém a exigência para o selo manual até o horário limite; no limite vale a D-09.
3. **Organizador na Web** → abre cobrança Pix do Passe e paga pelo banco → X11, etapas 3 e 7 → Edge cria cobrança na conta AbacatePay do app e grava referência e validade em `compra` → somente o organizador vê QR, copia e cola, recebedor do Passe e status. O dinheiro das cotas segue direto ao organizador pelo fluxo das etapas 4–5.
4. **Organizador no app** (lojas e RevenueCat depois da Virada — D-12) → confirma na interface nativa ou pede para recuperar um Passe já pago → X12, etapas 3 e 7, e interface da loja → o SDK RevenueCat usa a identidade estável vinculada à conta (ID opaco, nunca telefone) e a intenção do bolão. O backend recebe e reconcilia transação verificada; `restaurar_compra_passe` procura comprovante já vinculado ou intenção amarrada à transação → a mesma conta vê o direito no bolão original. Transação ambígua vai para suporte, preservando o vínculo original. Um Passe por bolão tende a ser produto consumível, e a restauração das lojas não devolve consumíveis: a recuperação vem do direito gravado no backend pela conta, não do “restaurar” da loja. O Passe é produto consumível, com recuperação pelo backend (D-14.1, L-73).
5. **Provedor e serviço** → entregam webhook ou confirmação por conciliação → X13, etapas 3 e 7 → `webhook_passe` para AbacatePay ou `webhook_loja` para RevenueCat autentica, persiste em `entrada_webhook` e enfileira processamento. `confirmar_compra` aplica o estado sob lock e, na primeira aprovação válida, grava `passe_comprado` e ativa o direito no bolão → Web e app leem o mesmo direito. Compra na Web aparece no app e compra de loja aparece na Web depois da confirmação, com a mesma conta.
6. **Organizador e serviço** → acompanham recusa, cancelamento, expiração, pendência ou reversão → X13, etapas 3 e 7 → `aplicar_estado_compra_passe` grava o estado confirmado e o evento correspondente. Pendente, recusada, cancelada ou expirada mantém o selo manual bloqueado quando o Passe é exigido, até o horário limite (D-09). Reembolso ou estorno revoga aquele direito e grava `passe_revertido`. Antes do selo, volta a bloquear o selo manual se não houver outro direito válido. Depois do selo, o selo **nunca é desfeito**: preserva lista, hash, registro, conferência e rateio, e a `compra` volta ao estado `pendente_organizador` com `passe_pendente` no histórico, como no Passe não pago no limite (D-13.13, D-13.14). O organizador não cria outro bolão nem publica rascunho já criado até pagar. A pendência não bloqueia etapas do bolão já selado nem afeta participantes → organizador vê status e instrução de acompanhamento. Participante vê só o estado do bolão.
7. **Organizador ou pg_cron** → tenta selar → E02 / T29–T30 e X16, etapa 7 → `selar_lista` verifica corte, candidata e direito vigente no mesmo lock. Antes do horário limite, sem direito vigente, o selo manual fica bloqueado e uma aprovação posterior o libera. No horário limite, o selo automático acontece mesmo sem Passe pago (D-09): a lista é selada normalmente, a `compra` passa a `pendente_organizador` com `passe_pendente` no histórico (D-13.13), e o organizador não cria outro bolão nem publica rascunho já criado até pagar (D-13.14) → membros veem E03 / T31 e aviso quando o selo é publicado, ou o status “Aguardando selo” em A06 ou F02 / T20 enquanto o limite não chega. A pendência do Passe não aparece nem afeta os participantes.

### Telas necessárias

Todas as telas abaixo ficam para depois da 1ª versão, com o Passe desligado em 2026 (D-08, D-10).

- **C05 / T17**, desenhada, revisar cópia e ação. Mostrar preço fixo, bloqueio do selo manual até o limite e a regra da D-09 (no limite sela e o Passe vira pendência do organizador).
- **X11 — Pagar Passe na Web**, não desenhada, depois (D-10). Cobrança AbacatePay e expiração.
- **X12 — Passe pela loja e recuperar Passe pago**, não desenhada, depois da Virada (D-10, D-12). Interface do app com ação nativa e estado da recuperação.
- **X13 — Status do Passe**, não desenhada, depois (D-10). Aprovado, pendente, recusado, cancelado, expirado, reembolsado ou estornado. Inclui canal original, ação disponível e pendência do organizador (D-09).
- **X16 — Selo aguardando Passe ou publicação**, não desenhada, depois (D-10). Só existe quando o Passe for ligado; com o Passe desligado, E02 mostra "selo automático às HH:MM" e basta (D-13.16).

Textos ao usuário: “Pagar o Passe”, “Recuperar Passe pago”, “Passe ativo”. Nunca “compre”, “comprar” nem “checkout”. Os nomes internos `compra` e `iniciar_compra_passe` seguem o [01-backend](01-backend.md) e não aparecem na interface. C05 / T17 e X11 deixam claro que o Passe é pago ao app e não tem relação com o dinheiro das cotas, como no rodapé previsto no plano.

### Operações e acesso

| Operação | Quem chama | Entrada → saída | Validações |
|---|---|---|---|
| Edge `iniciar_compra_passe` e RPC interna de intenção | Organizador | Bolão, canal e chave de comando → intenção, cobrança Web ou produto da loja | Papel, estado e janela do bolão, preço fixo da versão, ambiente e direito existente. Reusar tentativa pendente aplicável e reconciliar antes de abrir outra. |
| RPC `ler_status_passe`; Edge `restaurar_compra_passe` | Organizador | Bolão ou referência do SDK → direito, status ou protocolo de reconciliação | Conta autenticada, produto e transação verificados no servidor. Restaurar não cria direito para outro bolão, conta ou ambiente. |
| Edge `webhook_passe`, `webhook_loja`; Edge `reconciliar_compras_passe` | Provedores autenticados e serviço | Envelope ou lote pendente → aceite técnico, reconciliação ou quarentena | Autenticar com o mecanismo disponível do provedor e validar escopo. Persistir antes de responder sucesso. Conferir conta, ambiente, evento, transação, bolão, intenção, produto e valor/moeda quando disponíveis. Na loja, validar o produto e seu mapeamento para a versão contratada. Nunca conceder pelo retorno do SDK. |
| RPC interna `confirmar_compra`, `aplicar_estado_compra_passe` | Serviço | Evento normalizado e estado verificado → compra e direito atual | Deduplicar evento e transação original. Conciliar evento fora de ordem com estado do provedor; aprovação antiga não anula reversão. Alterar direito, auditoria e eventual tarefa de selo em transação. |
| RPC `selar_lista` | Organizador ou serviço | Bolão e candidata → hash, publicação pendente ou impedimento | Lock do bolão compartilhado com mudanças de direito. Verifica elegibilidade da candidata e se ainda cabe registro. Sem direito vigente: recusa o selo manual antes do limite; no limite, o serviço sela e grava a pendência do Passe do organizador (D-09). |
| Verificação em `criar_bolao` e `publicar_bolao` | Organizador | Nova criação ou publicação de rascunho → permitida ou impedida | Com `compra` em `pendente_organizador` (Passe não pago no limite ou estornado depois do selo), o organizador não cria outro bolão nem publica rascunho já criado até pagar (D-09, D-13.13, D-13.14). Nunca afeta participantes. |

**Dados e RLS.** Reusar `plano`, `compra` e `entrada_webhook`. Acrescentar a `plano` o limite grátis distinto de qualquer limite técnico, e a `compra` intenção, versão de preço, loja, ambiente, produto, conta de cobrança, referência da transação original, expiração e estado conciliado. Criar `passe_direito` com bolão, compra, ativação e revogação. Unicidades por transação original no provedor/loja e ambiente, e por evento em provedor, ambiente e conta. Guardar digest e referência, com payload bruto restrito e descarte programado. Integração do Passe usa segredo, escopo e endpoint próprios, guardados nos secrets das Edge Functions do Supabase e no Supabase Vault (D-11). A pendência do Passe do organizador (D-09) é o estado `pendente_organizador` da `compra` ligada ao bolão, com evento `passe_pendente` no histórico (D-13.13); quitação tira a compra desse estado. O `app_user_id` da RevenueCat (depois da Virada — D-12) é um ID opaco da conta, nunca telefone ou nome, para não espalhar dado pessoal no operador. Só serviço grava estado financeiro. Organizador lê compra e direito do próprio bolão. Grupo lê apenas a projeção do selo.

```mermaid
flowchart TD
    Z{Passe ligado na configuração} -->|Não, Virada 2026| Y[Selo segue sem Passe]
    Z -->|Sim| A[Reserva ultrapassa limite grátis]
    A --> B[Reserva segue e organizador vê Passe]
    B --> C{Canal de pagamento do Passe}
    C -->|Web| D[Pix na conta AbacatePay do app]
    C -->|Android ou iOS, depois da Virada| E[Loja via RevenueCat]
    D --> F[Webhook e conciliação]
    E --> F
    F --> G{Direito confirmado para o bolão}
    G -->|Sim| H[Libera selo em qualquer plataforma]
    G -->|Não| I[Selo manual bloqueado até o limite]
    I -->|Horário limite| L[Sela mesmo assim e Passe vira pendência do organizador]
    L --> M[Organizador não cria nem publica outro bolão até pagar]
    H --> J[Selagem publica hash e avisa o grupo]
    L --> J
    H -->|Reversão antes do selo| I
    J -->|Reversão depois do selo| K[Conserva selo e Passe vira pendência do organizador]
    K --> M
```

**Casos de borda.** Webhook repetido devolve aceite técnico sem novo efeito e repete a tentativa interna se o processamento estiver pendente. Evento com mesma chave e digest distinto vai para quarentena. Webhook ausente, Pix após expiração ou evento fora de ordem exige conciliação. Troca de dispositivo usa a conta do app. Cancelamento da janela da loja não prova recusa definitiva. Em compra dupla entre canais, uma segunda confirmação vira ocorrência financeira e não estende escopo do Passe. Tratar reembolso com o provedor da compra original. Se o bolão foi selado sem Passe pago, ou o Passe foi estornado depois do selo, a cobrança continua aberta só para quitar a pendência do organizador (D-09, D-13.14); ela não altera o selo. Confirmação tardia ou duplicada segue L-74. Disponibilidade da venda Web depende da validação de L-54. A frente do Passe usa a conta do app mesmo quando o Pix de cota automático estiver fora do beta D-07. Sem canal de pagamento do Passe disponível (Web sem aceite do AbacatePay em L-54 e app fora das lojas), a cobrança fica desligada pela configuração, como na Virada 2026 (D-08, L-81). Passe não pago até o horário limite do selo: o app sela mesmo assim, o registro na lotérica segue normalmente e o Passe vira pendência do organizador, que não cria outro bolão nem publica rascunho já criado até pagar (D-09, D-13.14, L-82). Dentro do app de loja (depois da Virada — D-12), indicar ou linkar o pagamento pela Web pode violar as regras das lojas: é validado com as lojas antes de ligar (D-14.1, L-73). O preço fixo da configuração pode não coincidir com as faixas de preço das lojas: é validado com as lojas antes de ligar (D-14.1, L-73). L-72 a L-74, L-81 e L-82.

## 5. Conciliação, selo automático e registro incompleto — D-01, D-02 e D-05

**Objetivo.** Fechar a entrada no horário, dar ao organizador duas horas por padrão para confirmar pagamentos, selar a lista no limite e registrar antes do sorteio a devolução dos jogos não registrados.

**Quem faz.** Serviço agendado no Supabase e organizador. Participante acompanha a própria cota e os fatos do bolão. O Pix das devoluções é feito pelo organizador no banco.

### Passos

1. **Serviço** → fecha reservas e sugestões no horário marcado e monta os jogos com o formato da criação → A06, E01 / T27–T28 e E02 / T29–T30, etapas 6–7 → `fechar_bolao` muda `aberto` para `fechado`, fixa corte, `conciliacao_ate` (padrão de duas horas da configuração — D-01) e `selo_limite_em` (horário limite do selo — D-02; padrão fechamento + 4 h, 22:00 com fechamento às 18:00, posterior a `conciliacao_ate` e anterior à abertura das lotéricas da configuração, padrão 31/12 08:00 — D-13.2, D-13.20; fechamento no máximo 30/12 20:00), congela as sugestões e o ranking e os vincula ao compromisso da semente já publicado em `publicar_bolao` (D-13.12), e preserva pendências válidas para conciliar. `montar_jogos` gera candidata a partir das cotas confirmadas no fechamento, no formato escolhido na criação (E02 não troca formato na 1ª versão — D-13.1), e registra `bolao_fechado` e `jogos_montados` → grupo vê bolão fechado para entrada e confirmação de pagamentos em andamento. A candidata ainda pode mudar e não tem selo.
2. **Organizador** → confere extrato e marca pagamentos no intervalo exibido → D03 / T23 e X14, etapas 5 e 7 → `conciliar_pagamentos_manuais` aceita confirmação com horário do servidor anterior a `conciliacao_ate` (L-75, D-13.11), usa o lock do bolão e registra `pagamento_confirmado` e, havendo mudança na base, nova candidata versionada com `jogos_remontados` → o titular vê a própria confirmação. O grupo só vê nomes curtos e quantidades pagas. D04 / T23–T26 mostra conciliação automática quando o beta estiver habilitado, conforme D-07 e L-75.
3. **Serviço** → encerra a conciliação → X14, E02 / T29–T30 e X15, etapa 7 → `finalizar_conciliacao` congela `cota_elegivel`, orçamento e candidata final, remontada com a mesma semente se a base mudou (D-13.12). Pendências não confirmadas ficam de fora e a reserva vence (D-01). Pagamento `informado` (“Já paguei”) sem confirmação fica de fora do jogo e vira pendência de verificação do organizador (`verificacao_pendente` — **Decidido: D-13.11**): se o Pix chegou ao extrato, gera `ajuste_cota` pendente de devolução, registrada em X15; se não chegou, ele marca “Não encontrei”. Novos Pix identificados depois do corte também geram `ajuste_cota` pendente de devolução. Grava `conciliacao_encerrada`, `reserva_expirada_no_fechamento`, `verificacao_pendente_aberta` e `devolucao_pendente` quando aplicável → E02 mostra a base final para revisão. O titular vê se entrou ou se ficou de fora, com a situação da devolução na sua cota em F02 / T20.
4. **Organizador** → devolve pelo banco um Pix de cota excluída e registra valor e comprovante → X15, etapa 7 → `registrar_devolucao` vincula o envio ao ajuste e grava `devolucao_registrada` (nome do [01-backend](01-backend.md) §3) → titular vê a atualização própria e comprovante autorizado. O grupo vê a prestação de contas com valores agregados.
5. **Organizador ou serviço** → após a conciliação, toca Selar ou executa o selo automático no horário limite configurado → E02 / T29–T30, X16 e E03 / T31, etapa 7 → `selar_lista` valida a última candidata, o snapshot, o prazo e, quando ligado, o Passe D-06 (desligado em 2026 — D-08). Se o dinheiro confirmado não compra nenhum jogo, não sela, nem no limite, e oferece ao organizador só o cancelamento com devolução (`cancelar_bolao`, motivo obrigatório, devoluções em X15 e aviso a todos — D-13.3). Em sucesso, muda `fechado` para `montado`, publica hash e prova e grava `lista_selada` com origem manual ou automática. Com o Passe ligado e não pago, o selo manual fica bloqueado e grava `selo_bloqueado_passe` uma vez por episódio; no `selo_limite_em` o selo automático acontece mesmo assim, grava `passe_pendente` e o Passe vira pendência do organizador (D-09, fluxo 4); o selo nunca espera o Passe além do limite → membros veem lista selada e recebem aviso, ou veem status de espera até o limite. Para quem usa só Web, D-04 usa mensagem pronta para o organizador postar no WhatsApp, página atualizada e push de navegador onde houver suporte. O convite após reserva em C03 / T14, etapa 3, é para adicionar o site à tela inicial, necessário para a notificação no iPhone (D-13.6); app das lojas depois da Virada (D-12). SMS fica só no login (D-13.19). Com o Passe desligado, E02 mostra "selo automático às HH:MM" e a X16 não existe (D-13.16).
6. **Organizador** → quando não completou o registro até 31/12 às 22h do concurso de referência, declara quais jogos ficaram sem registro e confirma o conjunto efetivamente registrado → E04–E06 / T32–T34 e X17, etapas 8–9 → `concluir_registro` valida a lista selada, versões reais, horário e consistência do checklist. Antes do sorteio, grava `registro_jogo`, o fechamento do registro e `jogos_nao_registrados_declarados`. Com aposta efetiva, muda `montado` para `registrado` e grava `registro_concluido` → grupo vê quais jogos valem e quais foram excluídos em F04 / T38–T39, etapas 9–10. `aplicar_resultado` considera somente jogos registrados para prêmio. Se o bolão continuar `montado` (D-13.4): avisos ao organizador e ao co-organizador a partir de 31/12 12:00 e alerta à equipe às 20:00; sem registro nem declaração até o sorteio, o serviço chama `marcar_registro_nao_declarado`, o rateio fica bloqueado e a transparência mostra "registro não declarado" a todos.
7. **Backend e organizador** → calculam e acompanham devolução proporcional → X17 e X15, etapas 8–9, com acompanhamento em F02 / T20, F04 / T38–T39 e G03 / T43, etapa 11 → na mesma transação da declaração, o backend grava valor total devido, a parte de cada cota elegível (centavos pelo maior resto, desempate pelo número da cota, soma exata — D-13.5) e `devolucao_proporcional_calculada`. Depois o organizador paga fora do app e confirma por `registrar_devolucao` → cada titular vê seu valor e status. Grupo vê total devido e total declarado devolvido, com a trilha histórica. A obrigação calculada e registrada antes do sorteio é distinta do envio efetivo pelo banco.

### Telas necessárias

- **X14 — Confirmar pagamentos no prazo de fechamento**, não desenhada, 1ª versão (D-10; variante da tela de pagamentos). Contagem até o corte, conciliados e pendentes. Pix feito para a chave antiga (troca de chave sem pausa de 24 h) aparece aqui para o organizador conferir: achado, confirma; não achado, "Não encontrei" (D-13.27). D03 / T23 e D04 / T23–T26 são as referências.
- **X15 — Devoluções de cotas**, não desenhada, versão mínima na 1ª versão (só registrar — D-10). Organizador registra devolução externa, inclusive das pendências de verificação (D-13.11) e do cancelamento (D-13.3). Titular acompanha a própria. Etapas 7–9, com F02 / T20 e F04 / T38–T39.
- **X16 — Selo aguardando Passe ou publicação**, não desenhada, depois da 1ª versão (Passe desligado em 2026 — D-08, D-10). Só existe quando o Passe for ligado; com o Passe desligado, E02 / T29–T30 mostra "selo automático às HH:MM" e basta (D-13.16). Limite, candidata, impedimento e estado da retomada. Etapa 7, a partir de E02 / T29–T30.
- **X17 — Declarar jogos não registrados**, não desenhada, 1ª versão (D-10). Checklist, custo e devolução calculada, confirmação pré-sorteio. Etapas 8–9, a partir de E04–E06 / T32–T34 e F04 / T38–T39.

### Operações e acesso

| Operação | Quem chama | Entrada → saída | Validações |
|---|---|---|---|
| RPC interna `fechar_bolao`, `montar_jogos`, `finalizar_conciliacao` | Serviço agendado | Bolão e tarefa de corte → estado, versões e snapshot final | Comparar relógio do servidor sob lock. Uma finalização por bolão. Candidatas referenciam a versão da entrada e o compromisso da semente publicado em `publicar_bolao`; a candidata final usa a mesma semente (D-13.12). Selo e folha de registro exigem a candidata final. |
| RPC `conciliar_pagamentos_manuais`; RPC interna `aplicar_pagamento_verificado` | Organizador no simples, serviço no beta | Reserva, itens, valor, evidência ou evento verificado → status por item e versão da base | Janela, compatibilidade com a reserva e valor, sem confirmar duas vezes. Confirmações após o corte não reabrem a base final e podem gerar ajuste. Depois do corte, resolve pendências de verificação: Pix achado vira devolução, não achado fica “Não encontrei” (D-13.11). |
| RPC `selar_lista`; tarefa de tentativa automática | Organizador e serviço | Bolão e versão candidata → selo, espera ou impedimento | Conciliação concluída, lista válida para orçamento e estratégia, Passe vigente quando ligado (só para o selo manual antes do limite — D-08, D-09) e janela de registro. Orçamento que compra ao menos um jogo; senão, só cancelamento com devolução (D-13.3). Uma lista original selada. Rejeita candidata antiga aberta no cliente. |
| RPC `cancelar_bolao` | Organizador | Bolão, motivo e chave de comando → `cancelado` e devoluções pendentes | Até o selo, inclusive durante as 2 h; depois do selo, só sem aposta registrada. Motivo obrigatório, `ajuste_cota` por cota paga para registro em X15 e aviso a todos (D-13.3). |
| Tarefa `marcar_registro_nao_declarado` | Serviço no sorteio previsto | Bolão `montado` sem registro nem declaração → marca e alerta | Bloqueia `calcular_rateio`/`confirmar_rateio`, mostra "registro não declarado" na transparência e abre ocorrência à equipe (D-13.4). |
| RPC `concluir_registro` | Organizador (o co-organizador só lê a folha E04–E06 e não declara X17 — D-13.22) | Bolão, versão selada, checklist final, motivo, evidência e custo real → versão de registro e ajustes por cota | Mesma lista e concurso, estado e prazo. Exige partição completa entre jogos registrados e excluídos, sem duplicidade. Usa prazo pré-sorteio no servidor, limitado pelo início conhecido do sorteio, sem depender da chegada do resultado. Não publica como elegível um jogo de estado indefinido. |
| RPC `registrar_devolucao`, `ler_devolucoes` | Organizador no registro, titular e organizador nas leituras | Ajuste, valor, prova e chave de comando → estado ou projeção | Não exceder o saldo devido. Registrar fatos externos e impedir duplicatas. Titular só lê as próprias parcelas. |

**Dados e RLS.** Acrescentar a `bolao` ou ao controle de fechamento a janela de conciliação (`conciliacao_ate`), o horário limite do selo (`selo_limite_em`) e o snapshot final, com os nomes do [01-backend](01-backend.md) §2. Versionar candidatas em `lista_jogos` com referência ao snapshot provisório ou final e à origem da montagem. Reusar `fechamento`, `cota_elegivel`, `registro_jogo` e `ajuste_cota`. Acrescentar ao ajuste motivo, versão de registro, valor devido, valor declarado devolvido e chave única por fato e cota. A conciliação e as declarações ficam no escopo do organizador. Participante vê a própria cota e devolução, e o grupo vê os fatos publicáveis em projeções. Comprovantes ficam no Storage privado. Provar a lista e a classificação posterior dos jogos usa versões distintas e preserva o hash da lista selada.

**Cálculo de L-77 (Decidido: D-13.5).** Usar o custo em centavos dos jogos selados declarados não registrados. Distribuir esse total pelo peso das cotas elegíveis, com maior resto e desempate estável por número de cota. A soma em centavos deve fechar com o valor declarado devido. O rateio do prêmio usa o mesmo método, com a soma fechando com o líquido (D-13.21). Valores divergentes do registro real, taxa, sobra original e outros ajustes aparecem em linhas próprias da prestação de contas, sem contar duas vezes a mesma devolução. A validação do resultado e do rateio considera o conjunto registrado, e a devolução parcial por registro incompleto não muda por si só o peso da cota no prêmio dos jogos registrados.

```mermaid
flowchart TD
    A[Fechamento bloqueia entrada e monta candidata] --> B[Organizador confirma pagamentos no prazo]
    B --> C[Corte congela as cotas pagas e a candidata final]
    C --> Q{Dinheiro confirmado compra ao menos um jogo}
    Q -->|Não| R[Não sela e oferece só cancelar com devolução]
    Q -->|Sim| D{Passe ligado, exigido e sem direito}
    D -->|Sim, antes do limite| E[Selo manual aguarda o Passe]
    E --> D
    D -->|Sim, no limite| P[Sela e Passe vira pendência do organizador]
    P --> F
    D -->|Não, inclusive em 2026| F[Selo manual ou automático publica hash]
    F --> G[Organizador registra apostas fora do app]
    G --> H{Há jogos sem registro no prazo}
    H -->|Sim| I[Declara exclusões e grava devolução antes do sorteio]
    H -->|Não| J[Conclui registro]
    H -->|Nada registrado nem declarado até o sorteio| S[Rateio bloqueado e registro não declarado na transparência]
    I --> K[Resultado conta apenas jogos registrados]
    J --> K
```

**Casos de borda.** Pagamento no instante do corte: vale o horário do servidor anterior a `conciliacao_ate` sob lock (L-75). Job atrasado usa o prazo persistido. Uma confirmação concorrente com a finalização é aceita ou recusada na ordem transacional, com o corte sempre reavaliado. Sem dinheiro para um jogo, o app não sela e oferece só o cancelamento com devolução (L-12, L-16 — D-13.3), sem gerar selo vazio. Cancelamento durante as 2 h é permitido e encerra a conciliação sem selo (D-13.3). Retentativas do selo não geram novo hash nem novo aviso de sucesso. Um Passe aprovado depois da janela útil cai em L-74. Jogo registrado com dezenas divergentes pede trilha de correção, conforme a etapa 8 do mapeamento existente. Foto atrasada continua sinalizada e não substitui a declaração pré-sorteio. Se o organizador some, o checklist fica incompleto e a equipe recebe ocorrência. Ausência de declaração até o sorteio: rateio bloqueado e "registro não declarado" para todos (D-13.4). Zero jogos registrados: cancelamento com devolução, permitido depois do selo porque nenhuma aposta foi registrada (D-13.3). Correção pós-sorteio segue L-78, sem presumir prêmio. Pagamento divergente e transferência de cota seguem L-07 e L-30. L-75 a L-78.

## 6. Repetir bolão e dossiê em PDF — depois da primeira versão

**Objetivo.** Reaproveitar escolhas operacionais em um novo rascunho e gerar uma prestação de contas em PDF do bolão encerrado.

**Quem faz.** Organizador repete o bolão. Organizador e participantes autorizados pedem o PDF. Serviço gera e protege o arquivo.

### Passos

1. **Organizador** → toca em Repetir este bolão → G06 / T46 aproximada, etapa 12, abre X18 e B01–B05 / T05–T09, etapa 1 → `repetir_bolao` cria novo rascunho com nome sugerido e escolhas reutilizáveis de cotas e formato. Aplica concurso e configuração novos e grava `bolao_repetido` no novo bolão → só o organizador vê o rascunho. Ele confere chave Pix, datas e combinados antes de publicar. Convite novo e novos aceites seguem B06, C02 / T12 e C03 / T14, etapas 2–3.
2. **Parte autorizada** → solicita dossiê a partir do resumo de encerramento → G06 / T46 aproximada e X19, etapa 12 → `gerar_dossie_pdf` fixa versão, sequência da cadeia e recorte por papel. Usa combinados, projeção de pagos, lista e hash, evidências redigidas com horário, resultado, devoluções, rateio e repasses pertinentes. Registra `dossie_solicitado` e `dossie_disponivel` em trilha restrita → cada pessoa vê só o PDF autorizado. Em G06, a primeira versão do app conserva o resumo e o acesso aos fatos em F04 / T38–T39 e G03 / T43, etapas 9–12. A referência anterior ao dossiê por atraso de prêmio passa pelo recorte de L-80.
3. **Parte autorizada** → baixa quando estiver pronto → X19, etapa 12 → `baixar_dossie_pdf` revalida o acesso e devolve autorização curta, com `dossie_acessado` na trilha restrita → o PDF permanece privado. A verificação pública do selo continua em F05 / T20–T22, etapas 7–12.

### Telas necessárias

- **X18 — Revisar dados para repetir bolão**, não desenhada. Seleção do concurso e resumo de dados reaproveitados antes de B01.
- **X19 — Dossiê em PDF**, não desenhada. Solicitação, preparação, falha e download a partir de G06.

### Operações e acesso

| Operação | Quem chama | Entrada → saída | Validações |
|---|---|---|---|
| RPC `repetir_bolao` | Organizador | Origem encerrada, concurso novo e chave de comando → rascunho | Papel, concurso elegível, configuração corrente e parâmetros revalidados. Não copiar membros, reservas, Pix, pagamentos, jogos, Passe, anexos, provas ou aceites. |
| Edge `gerar_dossie_pdf`, `baixar_dossie_pdf` | Parte autorizada e serviço de geração | Bolão, versão e recorte → pedido, PDF privado ou URL temporária | Verificar vínculo, versão, permissão no download e redação de dados. Gerar de forma idempotente por versão e recorte. Propagar a invalidação de arquivos quando uma projeção mudar por privacidade. |

**Dados e RLS.** Propor `bolao.origem_bolao_id` com acesso restrito e `dossie_pdf` com `bolao_id`, versão, papel ou titular, sequência final, arquivo, estado e validade. Reusar `arquivo` e Storage privado. Projeções e links só para os papéis autorizados. O PDF não substitui o histórico canônico nem a exportação pessoal do fluxo 2.

```mermaid
flowchart TD
    A[G06 mostra bolão encerrado] --> B[Organizador pede para repetir]
    B --> C[Novo rascunho com revisão e novo convite]
    A --> D[Parte autorizada pede dossiê]
    D --> E[Serviço gera PDF da versão e do recorte]
    E --> F[Download com autorização temporária]
```

**Casos de borda.** Concurso indisponível pede outra escolha. Regra ou formato incompatível abre revisão no rascunho. Toques repetidos retornam o mesmo rascunho ou pedido. PDF falho permite tentar novamente. Uma correção publicada cria nova versão com referência à anterior. Exclusão do titular invalida cópias controladas pelo app que precisem ser regeneradas. L-79 e L-80.

## Telas novas a desenhar

Todas as telas X abaixo estão **não desenhadas**. A prioridade segue a D-10: **1ª versão** (entra no lançamento da Virada 2026), **Mínima** (entra na 1ª versão em versão reduzida) e **Depois** (depois da 1ª versão). Em 2026 o canal é só a Web; as lojas vêm depois da Virada (D-12).

Rotas: as da 1ª versão seguem a tabela de rotas do [02-frontend](02-frontend.md) §2; as marcadas *(proposta)* ainda são sugestão para o plano de implementação, exceto as das telas mínimas da D-13.7, que valem como definidas (D-13.23; tabela logo abaixo). Telas adiadas não têm rota na 1ª versão.

| Código | Nome | Fluxo | Rota | Prioridade (D-10) |
|---|---|---|---|---|
| X01 | Minha conta | 1 · Conta | `/perfil` | 1ª versão |
| X02 | Trocar telefone | 1 · Conta | — | Depois (suporte/e-mail no começo) |
| X03 | Termos, privacidade e 18+ | 1 · Conta | `/conta/termos` *(proposta)* | 1ª versão |
| X04 | Excluir conta e acompanhar pedido | 2 · Privacidade | `/privacidade/excluir-conta` | 1ª versão (na Web em 2026) |
| X05 | Exportar meus dados | 2 · Privacidade | — | Depois (suporte/e-mail no começo) |
| X06 | Denúncias e moderação | 3 · Equipe | painel interno (fora do app) | Mínima (fila de denúncias; suspensão pelo banco — D-13.18) |
| X07 | Consulta de suporte | 3 · Equipe | — | Depois (equipe usa o banco) |
| X08 | Configuração e versões | 3 · Equipe | — | Depois (equipe chama as RPCs pelo banco — D-13.17) |
| X09 | Resultado manual | 3 · Equipe | painel interno (fora do app) | 1ª versão |
| X10 | Auditoria interna | 3 · Equipe | — | Depois (auditoria continua gravada) |
| X11 | Pagar Passe na Web | 4 · Passe | — | Depois (Passe desligado — D-08) |
| X12 | Passe pela loja e recuperar Passe pago | 4 · Passe | — | Depois (Passe desligado — D-08; lojas depois da Virada — D-12) |
| X13 | Status do Passe | 4 · Passe | — | Depois (Passe desligado — D-08) |
| X14 | Confirmar pagamentos no prazo de fechamento | 5 · D-01 | `/bolao/:id/conciliacao` *(proposta)* | 1ª versão (variante da tela de pagamentos) |
| X15 | Devoluções de cotas | 5 · D-01 e D-05 | `/bolao/:id/devolucoes` *(proposta)* | Mínima (só registrar) |
| X16 | Selo aguardando Passe ou publicação | 4 e 5 · D-02 e D-06 | — | Depois (só com o Passe ligado; sem ele, E02 mostra o horário do selo automático — D-08, D-13.16) |
| X17 | Declarar jogos não registrados | 5 · D-05 | `/bolao/:id/registro/nao-registrados` *(proposta)* | 1ª versão |
| X18 | Revisar dados para repetir bolão | 6 · Encerramento | — | Depois |
| X19 | Dossiê em PDF | 6 · Encerramento | — | Depois |
| X20 | Denunciar e acompanhar protocolo | 3 · Equipe (lado do membro) | `/bolao/:id/denuncia` | 1ª versão |

Telas mínimas da D-13.7 (não são telas X, sem artboard), com as rotas iguais às do [02-frontend](02-frontend.md) §2 (D-13.23):

| Tela | Etapas | Rota | Prioridade |
|---|---|---|---|
| Aprovar pedidos de entrada | 2–3 | `/bolao/:id/pedidos` | Mínima (D-13.7) |
| Cadastro manual de participante | 2–5 | `/bolao/:id/pessoas/manual` | Mínima (D-13.7) |
| Trocar chave Pix (só até o fechamento, com `D06` a todos na hora e histórico — D-13.24; sem pausa de 24 h, Pix na chave antiga conferido em X14 — D-13.27) | 4–5 | `/bolao/:id/chave-pix` | Mínima (D-13.7) |
| Cancelar bolão | 1–8 | `/bolao/:id/cancelar` | Mínima (D-13.7) |
| Co-organizador (vê `E04`–`E06` só leitura e fotografa; não `X17` nem conclui registro — D-13.22; no prêmio pendente, 5 dias após o `rateado`, só recebe o aviso e serve de contato — D-13.29) | 2–12 | `/bolao/:id/co-organizador` | Mínima (D-13.7) |
| Transferir cota (ação do organizador no menu da pessoa em `D03`/`D04`, até o sorteio; `transferir_cota`, aviso aos dois, histórico, dinheiro fora do app — D-13.30) | 7–10 | `/bolao/:id/pessoas` | Mínima (D-13.30) |

## Lacunas novas

| Nº | Fluxo | Pergunta | Decisão |
|---|---|---|---|
| L-62 | 1 e 2 | Como provar a titularidade com telefone perdido ou reciclado e recuperar acesso inclusive pela Web? | **Decidido: D-14.1** — a L-28 é complementada com reautenticação nos dispositivos ainda confiáveis, fila de verificação com evidência mínima e revisão manual para casos sem o número antigo. Número com posse recente (prazo em configuração) não transfere cotas sem essa revisão manual. |
| L-63 | 1 | Quais mudanças pedem novo aceite e quais ações ficam disponíveis se houver recusa? | **Decidido: D-14.1** — os dois documentos são versionados; novo aceite é pedido quando a versão obrigatória muda; sem ele, ficam preservados consulta, suporte, privacidade e cumprimento das obrigações existentes. Texto e papel do aceite da política de privacidade: **Decidido provisoriamente: D-14.5** — confirmar com advogado antes do lançamento. |
| L-64 | 1 | Quem pode ver a foto e quando mudar a chave padrão altera o destino de prêmio? | **Decidido: D-14.1** — a foto fica no perfil privado no MVP; a chave padrão é só sugestão, com versão e confirmação por bolão quando houver repasse a fazer; o destino já declarado como enviado nunca muda. |
| L-65 | 2 | Que prazos, procedimento de bloqueio e requisitos de conta das lojas serão publicados? | **Decidido: D-14.1** — o pedido nunca é recusado: protocolo imediato, execução da parte sem pendência em até 30 dias corridos (proposta de produto, não prazo legal) e a parte ligada a obrigações abertas agendada para o fim delas, com data visível. LGPD, contagem, exceções e demora máxima aceitável: **Decidido provisoriamente: D-14.5** — confirmar com advogado antes do lançamento; nenhum prazo legal é citado sem parecer. Em 2026 a exclusão é pela Web (X04 na 1ª versão — D-10, D-12). Antes das lojas (depois da Virada — D-12), a exclusão é testada no Android e iOS, com a URL Web pública independente do app, e a submissão é conferida na Google Play e na Apple. |
| L-66 | 2 | O que deve ser retido, por quanto tempo e como tratar cadeia legada com dado identificável? | **Decidido provisoriamente: D-14.5** — confirmar com advogado antes do lançamento. Retenção por tabela de categoria, finalidade e fundamento (por exemplo, legítimo interesse dos demais participantes na prestação de contas, obrigação fiscal do Passe, exercício de direitos em disputa), incluindo prova, fiscal, litígio e backups. O organizador é o controlador dos dados do bolão (plano, item 4) e responde a pedido sobre esses dados, com apoio do app. Identidades saem das projeções e o conteúdo legado fica restrito. Quando a divulgação original precisar ser suspensa, a prova disponível é a cadeia de hashes com referências opacas. |
| L-67 | 2 | Qual formato, prazo e entrega da exportação, especialmente se o titular também excluir a conta? | **Decidido: D-14.1** — na 1ª versão a exportação é atendida por suporte/e-mail; a tela X05 fica para depois (D-10). Formato ZIP com JSON ou CSV legível e anexos permitidos, em até 15 dias corridos, com sete dias para download (prazos de produto; validação jurídica provisória pela D-14.5). Entrega antes da remoção ou por canal seguro verificado, e o pacote é apagado no vencimento. |
| L-68 | 3 | Quais ações e prazos uma suspensão bloqueia, e quem atende obrigações urgentes? | Na 1ª versão a suspensão é feita pela RPC `decidir_suspensao` no banco, auditada, fora da X06 mínima (**Decidido: D-13.18**). **Decidido: D-14.1** — matriz por escopo e gravidade: suspensão do bolão pausa convite e novas reservas; suspensão do organizador pausa criação e publicação; as provas são preservadas; devoluções, registro e repasses urgentes passam por revisão humana da equipe (o co-organizador mínimo não mexe em pagamentos — D-13.7). |
| L-69 | 3 | A configuração vale a partir da criação do rascunho ou da publicação e quem aprova alterações sensíveis? | **Decidido: D-13.10** — congelar na publicação do bolão (`publicar_bolao`), como no [01-backend](01-backend.md) §3. O rascunho mostra a versão vigente; mudanças posteriores valem só para bolões novos. Alterações só pelas RPCs `propor_configuracao`/`publicar_configuracao` (D-13.17). **Decidido: D-14.1** — `propor_configuracao` valida prazos e valores, e mudanças tributárias, de cobrança ou de calendário de corte exigem revisão por outro operador antes de `publicar_configuracao`. |
| L-70 | 3 | O proponente pode confirmar e como corrigir resultado oficial após o rateio? | **Decidido: D-14.1** — mínimo fixo: duas pessoas diferentes confirmam o mesmo hash. Exigir um terceiro (proponente fora da contagem) só se houver equipe de plantão suficiente na madrugada de 01/01; com equipe de duas pessoas, o proponente conta como primeira confirmação e a segunda pessoa digita as dezenas de forma independente antes de ver a proposta. Operador com vínculo com bolões do concurso pode confirmar, porque o resultado é o mesmo para todos e a dupla confirmação cobre o risco; o vínculo fica registrado na confirmação. Divergência com API abre revisão. Correção oficial cria nova versão, calcula diferenças e exige análise dos repasses já declarados. |
| L-71 | 3 | Quando suporte pode ver dado fora da projeção mínima? | **Decidido: D-14.1** — só com protocolo, finalidade, papel específico, autorização temporária e registro de cada acesso; o painel de rotina não tem campos privados. |
| L-72 | 4 | Quem conta no limite e a cobrança permanece quando uma reserva vence? | **Decidido: D-14.1** — só vale quando o Passe for ligado (desligado em 2026 — D-08); a Virada serve para medir o tamanho dos bolões e definir o limite grátis. Contam titulares distintos com reserva ativa ou cota paga, incluindo o organizador se tiver cota, pelo maior total simultâneo de entradas válidas no período; a exigência se mantém depois de ultrapassar o limite, mesmo que uma reserva vença. O impacto de reservas abusivas é medido na Virada e o critério aparece em C05 / T17, etapas 3 e 7. |
| L-73 | 4 | Qual produto e forma de vínculo da loja permitem compra única por bolão, nova compra para outro bolão e recuperação? | **Decidido: D-14.1** — fica para depois da Virada, quando houver lojas e RevenueCat (D-12) e o Passe for ligado (D-08). O Passe é produto consumível (a loja não restaura consumíveis; a recuperação fica no backend). Catálogo, restauração, faixas de preço de cada loja e menção ou link ao pagamento pela Web dentro do app são validados com as regras das lojas (e com L-54) antes de ligar. O vínculo é persistido por transação original e bolão, com identidade estável e referência de intenção verificável pelo provedor; sem a referência, compras sem vínculo são serializadas por conta e produto e ambiguidades vão para conciliação. |
| L-74 | 4 | Como tratar duplicidade, estorno após selo e aprovação quando já não dá para registrar? | Preservar selo publicado (nunca desfazer), criar ocorrência financeira e definir atendimento pelo canal de origem. **Decidido: D-09, D-13.13, D-13.14.** Passe não pago no limite ou estornado depois do selo vira pendência do organizador (estado `pendente_organizador` da `compra`, evento `passe_pendente`), que não cria outro bolão nem publica rascunho já criado até pagar; nunca afetar participantes. **Decidido: D-14.1** — duplicidade entre canais vira ocorrência financeira, sem estender o escopo do Passe, e o reembolso é tratado com o provedor da compra original; não há nova cobrança fora da janela; aprovação tardia passa por revisão, com eventual reembolso, sem liberar selo fora da janela útil. |
| L-75 | 5 | Qual instante decide a confirmação no limite, como tratar atraso de webhook no beta e o que fazer com pagamento informado e não confirmado no prazo? | **Decidido: D-13.11** (pagamento informado e não confirmado ao fim das 2 h fica de fora e vira pendência de verificação do organizador: Pix achado no extrato vira devolução em X15; não achado fica “Não encontrei”; o titular é avisado de que ficou de fora e de que a devolução depende de o Pix ter chegado). Aceitar marcação com horário do servidor anterior a `conciliacao_ate` sob lock. Depois do corte, registrar Pix identificado para devolução fora do app. **Decidido: D-14.1** — no beta, vale o evento autenticado recebido e confirmado pelo servidor antes de `conciliacao_ate`; o beta só é habilitado com esse critério implementado. |
| L-76 | 5 | Como manter a revisão e a prova quando o orçamento muda entre a montagem no fechamento e o fim da conciliação? | **Decidido: D-13.12 e D-13.2.** Montar candidata inicial no fechamento e gerar versões com confirmações novas. Usar a estratégia da criação (E02 não troca formato — D-13.1), compromisso da semente publicado em `publicar_bolao`, ranking e regras vinculados no fechamento, candidata final remontada com a mesma semente em `finalizar_conciliacao` e selo só da base final. Limite do selo padrão fechamento + 4 h, posterior a `conciliacao_ate` e anterior à abertura das lotéricas em 31/12. Encerrar a conciliação antes do prazo só com todas as reservas confirmadas ou vencidas, para não cortar a proteção de D-01 ao Pix feito em cima da hora (ver L-58). |
| L-77 | 5 | Qual valor e regra de arredondamento entram na devolução proporcional? | **Decidido: D-13.5.** Usar custo dos jogos não registrados, pesos das cotas elegíveis e maior resto, desempate pelo número da cota, com soma exatamente igual ao total devido. Conferir em separado sobra original, taxa e diferença de custo real. Mostrar a soma antes de confirmar a declaração. |
| L-78 | 5 | O que fazer sem declaração antes do sorteio, com nenhum jogo registrado ou com evidência contraditória? | **Decidido: D-13.4 e D-13.3.** Avisos ao organizador e ao co-organizador a partir de 31/12 12:00 e alerta à equipe às 20:00; sem registro nem declaração até o sorteio, rateio bloqueado e "registro não declarado" na transparência para todos. Havendo zero jogos registrados, cancelamento com devolução (permitido depois do selo sem aposta registrada). **Decidido: D-14.1** — com evidência pendente ou contraditória, a consolidação do prêmio fica bloqueada; a resolução posterior é registrada em trilha própria, com marcação de atraso. |
| L-79 | 6 | Quais preferências podem ser copiadas e qual concurso sugerir? | **Decidido: D-14.1** — (depois da 1ª versão — D-10) copiam-se só escolhas operacionais revalidadas; o app sugere o concurso ativo compatível, exige revisão e deixa dados pessoais, financeiros e transacionais fora da cópia. |
| L-80 | 6 | Qual recorte do dossiê por papel e o que apoiar enquanto o PDF estiver fora do MVP, inclusive em prêmio atrasado? | **Decidido: D-14.1** — no MVP, resumo e acesso aos registros autorizados ficam na Transparência e no Rateio, com protocolo de suporte em caso de atraso. O PDF (X19) entra depois da 1ª versão, com escopo por papel e expiração fixados nessa entrega, incluindo a versão de dossiê com pendência aberta. |
| L-81 | 4 | O que acontece com o selo se não houver canal para pagar o Passe? Na Virada a Web sai primeiro e as lojas dependem da revisão; a venda Web depende do aceite do AbacatePay (L-54). | Enquanto nenhum canal estiver liberado, desligar a exigência do Passe pela configuração (limite grátis alto ou Passe desativado), só para bolões novos. Nunca exigir pagamento que o organizador não consegue fazer. **Decidido: D-08** — cobrança do Passe desligada pela configuração nos bolões de 2026; código previsto, fora do caminho crítico. |
| L-82 | 4 e 5 | Se o organizador não pagar o Passe até o horário limite do selo (D-02 × D-06), o que o grupo vê e o que acontece com o registro na lotérica? | **Decidido: D-09** — quando o Passe estiver ligado, no horário limite o app sela mesmo assim; o registro na lotérica segue normalmente e o grupo não é afetado. O Passe vira pendência do organizador, registrada no histórico, e ele não cria outro bolão até pagar. Avisar o organizador desde o fechamento e antes do limite. (A recomendação anterior, de manter `fechado` e cancelar com devolução, foi descartada.) |
| L-83 | 1 | Custo do código de login por SMS (cerca de US$ 0,06 por SMS na Twilio para o Brasil): usar código por WhatsApp, sessão longa ou e-mail como alternativa? | **Decidido: D-13.19** — código SMS pelo provedor integrado ao Supabase Auth, com sessão longa (uma entrada por aparelho até sair); limite de envios por número e por IP, captcha antes de enviar o código e alerta de gasto mensal no provedor. Antes de 10/12, comparar o preço do código por WhatsApp; se for mais barato e o Supabase Auth suportar, vira o canal padrão com SMS de reserva. Sem login por e-mail em 2026 (o telefone é a identidade). |

## Revisão (Claude, 2026-12-02)

Revisão cética contra o brief, as decisões D-01 a D-07, o plano e os documentos 01 a 03. Detalhes em [revisao/revisao-apoio.md](revisao/revisao-apoio.md).

**Corrigido neste arquivo**

- Exclusão de conta: o backend "bloqueava a execução" quando havia bolão em andamento, apresentado como fato. Agora é proposta (L-65): o pedido nunca é recusado; a parte sem pendência é executada e a ligada a obrigações abertas fica agendada, com data visível. Sessão só é revogada quando não há pendência. Diagrama ajustado.
- Hash encadeado: explicitado que `ator_ref`, `dados_publicaveis`, o hash de entrada e o hash da lista usam só referências opacas; o dado pessoal fica fora do cálculo e a exclusão apaga a referência sem reescrever eventos.
- Prazos de 30, 15 e 7 dias marcados como proposta de produto, "a confirmar com jurídico". Bases legais de retenção e papel LGPD (organizador como controlador, plano item 4) levadas a L-66.
- Casos de borda da exclusão: participante cadastrado presencialmente sem conta; dados copiados pelo organizador fora do app; remoção nos operadores (RevenueCat) preservando o registro fiscal do Passe.
- Resultado manual: mínimo inviolável de duas pessoas diferentes sobre o mesmo hash. "Proponente não confirma" (exigia três pessoas na madrugada de 01/01) e conflito de interesse voltaram para L-70. Trocado "papéis distintos" por "duas pessoas distintas".
- Painel: MFA marcado como proposta; proposta de impedir operador de atuar em bolão do qual participa.
- L-69: apontado o conflito com o 01-backend, que congela a configuração em `publicar_bolao`.
- Passe: selo nunca desfeito após estorno; vira pendência financeira (`ocorrencia`) do organizador, sem afetar participantes. Consumível não é restaurado pela loja; recuperação pelo backend. `app_user_id` opaco na RevenueCat. Textos ao usuário sem "compre/comprar/checkout"; X12 renomeada para "Passe pela loja e recuperar Passe pago".
- Novas lacunas L-81 (nenhum canal para pagar o Passe) e L-82 (Passe não pago até o limite do selo: D-02 × D-06). L-73 ganhou consumível, faixas de preço das lojas e menção à Web dentro do app.
- D-01: pagamento informado e não confirmado no prazo vira pendência de verificação do organizador (proposta em L-75). L-76: encerrar a conciliação antes do prazo só com tudo confirmado ou vencido.
- Telas: X01 ligada à rota `/perfil` do 02-frontend; nova X20 (denunciar e acompanhar protocolo, rota `/bolao/:id/denuncia` sem artboard).

**Conferido e mantido**: exclusão no app e na Web pública; projeção do grupo só com nome curto e quantidade; equipe sem telefone, CPF ou comprovante na rotina; auditoria append-only da equipe; configuração só para bolões novos; Passe Web na conta AbacatePay do app e lojas via RevenueCat; reserva nunca bloqueada pelo Passe (D-06); webhooks persistidos antes do aceite e deduplicados; D-01 (2 h em configuração, só confirmado entra), D-02 (Selar manual ou automático no limite, `fechado → montado`) e D-05 (declaração e devolução proporcional antes do sorteio) coerentes com `DECISOES.md` e com os estados do 01-backend. Sem recebimento de dinheiro do bolão e sem pagamento automático de prêmio. Seis blocos Mermaid renderizados sem erro.

**Fora deste arquivo (não editado)**: o 01-backend ainda tem `fila_entrada.motivo = plano` e "congela cotas elegíveis" em `fechar_bolao`, ambos anteriores a D-06 e D-01; o 02-frontend ainda usa "Libere mais vagas" no aviso de limite grátis, também anterior a D-06.

## Atualização com as decisões (2026-12-02)

**O que mudou**

- Cabeçalho: link para D-01 a D-12; nota de que em 2026 o app sai só na Web, lojas, RevenueCat e push nativo depois da Virada (D-12), Passe desligado (D-08) e telas pela D-10.
- Segredos: a menção ao Infisical (introdução e Passe) virou secrets das Edge Functions e Supabase Vault, build com `--dart-define` e dev com `supabase start` (D-11).
- Conta (fluxo 1): X02 e a troca de telefone ficam para depois, atendidas por suporte/e-mail (D-10); push da sessão é do navegador em 2026; referência à L-83.
- Exclusão e exportação (fluxo 2): X04 na 1ª versão, pela Web em 2026; exigência da Apple de excluir dentro do app vale quando houver app nas lojas (D-12); X05 e a exportação self-service depois, por suporte/e-mail no começo (D-10); RevenueCat só quando houver lojas.
- Painel interno (fluxo 3): 1ª versão com X09 e X06 mínima (e X20 do lado do membro); X07, X08 e X10 depois, com a equipe usando o banco e a auditoria continuando gravada (D-10).
- Passe (fluxo 4): marcado como desligado em 2026 (D-08); selo manual bloqueado só até o horário limite; no limite o app sela mesmo assim e o Passe vira pendência do organizador, que não cria outro bolão até pagar (D-09), no texto, na tabela de operações e no diagrama; lojas/RevenueCat depois da Virada (D-12); X11, X12, X13 e X16 depois.
- Conciliação e selo (fluxo 5): `selar_lista` e o diagrama seguem a D-09 quando o Passe estiver ligado; X14 e X17 na 1ª versão, X15 mínima (só registrar), X16 depois.
- Tabela "Telas novas a desenhar": prioridade refeita pela D-10 (1ª versão / Mínima / Depois).
- Lacunas: L-81 e L-82 marcadas "**Decidido: D-08**" e "**Decidido: D-09**" (recomendação da L-82 trocada pela decisão); L-74 decidida em parte pela D-09; L-65, L-67, L-72 e L-73 ajustadas à Web em 2026, à D-10 e ao Passe desligado; nova L-83 (custo do SMS de login).
- D-13 aplicada: fluxo 1 com login SMS de sessão longa, limites por número e IP, captcha, alerta de gasto e WhatsApp a comparar (D-13.19) e nota de que as operações de X01/X03 e X04 estão no catálogo do 01 §4 (D-13.15); fluxo 2 sem "passar a organização ao co-organizador" (co-organizador mínimo, D-13.7; cancelamento pela D-13.3); fluxo 3 com X06 mínima sem suspensão e `decidir_suspensao` pelo banco (D-13.18), configuração só por `propor_configuracao`/`publicar_configuracao` chamadas pelo SQL com usuário da equipe (D-13.17), congelada em `publicar_bolao` (D-13.10, `bolao.config_versao_id` na publicação) e validação do selo padrão fechamento + 4 h (D-13.2); fluxo 4 com a pendência como estado `pendente_organizador` da `compra` e evento `passe_pendente` (D-13.13), bloqueio de criar e de publicar rascunho já criado e estorno depois do selo tratado como pendência, não mais como `ocorrencia` (D-13.14), no texto, na tabela e no diagrama; fluxo 5 com selo padrão + 4 h (D-13.2), formato só revisado em E02 (D-13.1), compromisso da semente na publicação e remontagem com a mesma semente (D-13.12), pendência de verificação decidida (D-13.11), sem selo quando o dinheiro não compra um jogo e só cancelamento com devolução (D-13.3, nova linha `cancelar_bolao`), bolão parado em `montado` com `marcar_registro_nao_declarado` (D-13.4), maior resto na devolução (D-13.5), "adicionar à tela inicial" (D-13.6) e X16 só com Passe ligado (D-13.16); diagrama do fluxo 5 com os ramos de zero jogos e de registro não declarado. Lacunas L-69, L-74, L-75, L-76, L-77, L-78 e L-83 marcadas "**Decidido: D-13.n**"; L-68 decidida em parte (D-13.18). Itens 20–24: validação do selo contra a abertura das lotéricas da configuração (padrão 31/12 08:00) e fechamento máximo 30/12 20:00 no fluxo 3 e no passo 1 do fluxo 5 (D-13.20); rateio pelo maior resto com desempate pelo número da cota citado junto da L-77 (D-13.21); `concluir_registro` só do organizador, com o co-organizador lendo E04–E06 (D-13.22); tabela de telas mínimas com as rotas iguais às do 02 (D-13.23), incluindo a troca de chave Pix só até o fechamento (D-13.24). Itens 25–30: X14 e a tabela de telas mínimas com a troca de chave sem pausa de 24 h e o Pix na chave antiga conferido em X14 (D-13.27); co-organizador só aviso e contato no prêmio pendente, 5 dias contados do `rateado` (D-13.29); nova linha "Transferir cota" (ação do organizador em D03/D04 até o sorteio, `transferir_cota` — D-13.30). Os itens 25 (IR pelo líquido informado), 26 (texto do arredondamento) e 28 (nome do recebedor) não tocam os fluxos deste arquivo; estão no 01, 02 e 03.
- D-14 aplicada: lacunas restantes (2026-12-02). 17 lacunas marcadas: **Decidido: D-14.1** em L-62 a L-65, L-67 a L-75, L-78, L-79 e L-80 (em L-68, L-69, L-74, L-75 e L-78, só a parte que faltava); **Decidido provisoriamente: D-14.5** em L-66 (retenção e papéis LGPD, com advogado) e nas partes jurídicas de L-63, L-65 e L-67. Em L-70, o operador com vínculo com bolões do concurso pode confirmar o resultado, com o vínculo registrado. Coluna "Recomendação" passa a "Decisão". Corpo: fluxo 1 (foto privada, L-63), fluxo 2 (L-65/L-67 como regra, validação jurídica provisória D-14.5, papéis LGPD da L-66), fluxo 3 (suspensão pela L-68) e fluxo 4 (Passe consumível e validação com as lojas, L-73) deixam de dizer "proposta" ou "a confirmar"; cabeçalho com D-01 a D-14.

**Contradições não resolvidas pelas decisões**

- X16 é compartilhada com o fluxo 5 ("aguardando publicação"), mas a D-10 a põe com as telas do Passe, para depois. Com o Passe desligado, a espera entre a revisão e o selo automático fica só em E02 / T29–T30; confirmar se basta. *Resolvido pela D-13.16.*
- X08 fica para depois e a equipe publica configuração pelo banco: definir se é por chamada direta às RPCs `propor_configuracao`/`publicar_configuracao` (que gravam auditoria) ou por SQL, que não passa pela auditoria da equipe. *Resolvido pela D-13.17 (só pelas RPCs).*
- X06 "mínima" não define se a suspensão (`decidir_suspensao`) entra na 1ª versão ou é feita pelo banco. *Resolvido pela D-13.18 (pelo banco, via RPC).*
- O momento de fixar a configuração (criação × `publicar_bolao`, L-69) continua em aberto, como já anotado no DECISOES.md. *Resolvido pela D-13.10 (`publicar_bolao`).*
- A D-09 diz que o organizador "não cria outro bolão até pagar"; não está decidido se isso vale também para estorno após o selo (L-74) nem se impede publicar rascunhos já criados. *Resolvido pela D-13.14 (vale para os dois).*
