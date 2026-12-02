Tarefa: atualizar UM documento do mapeamento do Cota Certa para que fique 100% coerente com as decisões D-01 a D-12 de `C:\dev\Cota Certa\docs\fluxo\DECISOES.md` (leia o arquivo INTEIRO primeiro; ele vale sobre tudo). Edite SÓ o arquivo indicado abaixo; outros agentes estão editando os demais em paralelo.

Resumo das decisões (confira no DECISOES.md):
- D-01 só entra cota com pagamento confirmado; prazo de 2h após o fechamento para o organizador marcar pagos; o resto fica de fora e ele devolve pelo banco. A lista final de cotas só fecha ao fim desse prazo.
- D-02 o app monta sozinho; organizador revisa e toca Selar; se não tocar até o horário limite, o app sela sozinho. `montado` = montado e selado.
- D-03 padrão 2026 = bolão entre amigos; Bolão CAIXA oficial sai do MVP (2027, fluxo próprio).
- D-04 avisos para quem só usa a Web: mensagens prontas no WhatsApp pelo organizador, notificação do navegador onde houver, convite para instalar; sem SMS de aviso.
- D-05 registro incompleto: organizador declara jogos não registrados; prêmio só dos registrados; devolução proporcional registrada antes do sorteio.
- D-06 Passe: preço fixo, grátis até N participantes; bloqueia só o selo, nunca a reserva.
- D-07 primeira versão = modo simples (Pix na chave do organizador, marcação manual); AbacatePay automático em teste/beta.
- D-08 Passe DESLIGADO na Virada 2026 (configuração); código previsto mas fora do caminho crítico.
- D-09 quando o Passe estiver ligado e não pago no limite: sela mesmo assim; Passe vira pendência do organizador, que não cria outro bolão até pagar.
- D-10 telas novas da 1ª versão: X01, X03, X04, X09, X14, X17, X20; mínimas: X15, X06; depois: X02, X05, X07, X08, X10, X11–X13, X16, X18, X19.
- D-11 projeto pessoal: NÃO usa Infisical. Segredos do servidor nos secrets das Edge Functions e no Supabase Vault; build do app só com URL e chave pública via --dart-define (secrets do GitHub Actions); dev local com `supabase start`.
- D-12 Supabase na nuvem, plano Pro, região São Paulo; em 2026 o app sai SÓ NA WEB (sem conta na Google Play; lojas depois da Virada). Custo do SMS de login em aberto (L-83).

Como atualizar:
1. Percorra o documento todo. Onde o texto contradiz uma decisão, reescreva o trecho para refletir a decisão (edições cirúrgicas, mantendo estrutura, estilo, códigos de tela e nomes de funções). Onde algo vira "depois da 1ª versão" ou "2027", mantenha a descrição mas marque claramente (ex.: "(depois da 1ª versão — D-10)", "(2027 — D-03)", "(desligado em 2026 — D-08)").
2. Troque toda menção ao Infisical pelo que diz a D-11. Lojas (Google Play/App Store, RevenueCat, push nativo) passam a ser "depois da Virada (D-12)"; a Web é o canal de 2026.
3. Nas tabelas de lacunas, marque as que foram decididas com "**Decidido: D-xx**" (se já não estiverem) e ajuste a recomendação se ela divergir da decisão.
4. Não invente nada novo além das decisões. Se encontrar uma contradição que as decisões não resolvem, anote numa seção final.
5. Logo abaixo do título principal, acrescente a linha: `> Atualizado em 2026-12-02 com as decisões D-01 a D-12 (ver DECISOES.md).`
6. No fim, acrescente "## Atualização com as decisões (2026-12-02)" listando, em tópicos curtos, o que mudou e as contradições não resolvidas.
7. Se mexer em blocos ```mermaid```, valide: `uv run python "C:\dev\Cota Certa\docs\fluxo\tools\validar_mermaid.py" --mmdc-dir "C:\Users\ADMINI~1\AppData\Local\Temp\claude\997ea139ae04d698\a475fc4b-9662-4649-894e-cb629c5f28f0\scratchpad\mermaid" --puppeteer-config "C:\Users\ADMINI~1\AppData\Local\Temp\claude\997ea139ae04d698\a475fc4b-9662-4649-894e-cb629c5f28f0\scratchpad\mermaid\puppeteer-config.json" <arquivo>` e corrija o que falhar. (`python` puro é bloqueado; use `uv run python`.)
Relatório final curto: nº de trechos alterados, principais mudanças, contradições pendentes.
