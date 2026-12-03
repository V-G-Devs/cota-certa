-- F05 (integração, papéis reais): convite → reserva → fila → aprovação → co-organizador como
-- `authenticated`, `anon` e `service_role`. Tabelas da fase fechadas para o cliente; só o organizador
-- vê telefone (D-14.3); visitante e co-organizador não veem nomes completos nem telefones (D-14.7);
-- auditoria e avisos sem dado pessoal; exclusão de conta anonimiza a participação; cadeia de hash válida.
begin;
\ir _apoio/F05_cenarios.psql
select plan(40);
select pg_temp.usuario('org') as org \gset
select pg_temp.aceitar_termos(:'org');
select testes.entrar_como(:'org');
select pg_temp.bolao_aberto(:'org', 10, 4) as b \gset
select testes.sair();
select codigo as cod from convite where bolao_id = :'b' and finalidade = 'participacao' \gset
select pg_temp.participante_apto('bruno') as bruno \gset
select pg_temp.participante_apto('dani') as dani \gset
select pg_temp.participante_apto('gil') as gil \gset
select pg_temp.participante_apto('estranho') as estranho \gset
select u.phone as fone_dani from auth.users u join perfil p on p.auth_id = u.id where p.id = :'dani' \gset
select u.phone as fone_bruno from auth.users u join perfil p on p.auth_id = u.id where p.id = :'bruno' \gset

-- anon: nenhuma RPC da fase, nenhuma tabela, nenhuma função interna
select testes.entrar_anonimo();
select throws_ok(format('select public.reservar_cotas(%L, 1, %L, null, true, 1, %L)', :'cod', 'Anon', 'an1'), '42501', null, 'anon não reserva');
select throws_ok(format('select public.entrar_fila(%L, 1, %L, true, 1)', :'cod', 'Anon'), '42501', null, 'anon não entra na fila');
select throws_ok(format('select public.servico_obter_convite(%L, null, %L)', :'cod', 'ip'), '42501', null, 'anon não chama o serviço da Edge');
select throws_ok(format('select public.listar_pedidos_entrada(%L)', :'b'), '42501', null, 'anon não lista pedidos');
select throws_ok('select * from public.cota', '42501', null, 'anon não lê cota');
select throws_ok('select * from public.participante', '42501', null, 'anon não lê participante');
select testes.sair();

-- Bruno reserva como authenticated; não lê nenhuma tabela da fase, nem as próprias linhas
select testes.entrar_como(:'bruno');
select public.reservar_cotas(:'cod', 2, 'Bruno Lima Souza', 'Mari', true, 1, 'int-r1') as rb \gset
select is((:'rb'::jsonb->>'total_ct')::bigint, 5000::bigint, 'reserva em centavos inteiros');
select throws_ok('select * from public.' || t, '42501', null, 'authenticated não lê ' || t)
  from unnest(array['participante', 'participante_privado', 'fila_entrada', 'reserva', 'cota', 'aceite_combinado',
                    'verificacao_cota']) t;
select throws_ok(format('select interno.resumo_convite(%L)', :'cod'), '42501', null, 'resumo interno só pelo serviço');
select throws_ok(format('select interno.token_verificacao_cota(%L)', (:'rb'::jsonb->>'reserva_id')), '42501', null, 'token da cota só pelo serviço');
select throws_ok(format('select interno.ofertar_vaga(%L)', :'b'), '42501', null, 'cliente não oferta vaga');
select testes.sair();

-- visitante pela Edge (service_role): só contagens, sem nomes nem telefone
select testes.entrar_servico();
select public.servico_obter_convite(:'cod', null, 'ip-int') as visitante \gset
select is(:'visitante'::jsonb->'contagens'->>'participantes', '1', 'visitante vê quantos estão dentro');
select ok(:'visitante'::jsonb::text !~* ('(Bruno|Mari|Souza|' || replace(:'fone_bruno', '+', '\+') || ')'), 'visitante não vê nome nem telefone');
select is((public.servico_obter_convite(:'cod', (select auth_id from perfil where id = :'bruno'), 'ip-int')->'minha_situacao'->>'cotas')::int, 2,
  'logado pelo JWT vê a própria situação');
select testes.sair();

-- aprovação ligada: Dani pede; estranho e co-organizador não decidem nem veem telefone
select testes.entrar_como(:'org');
select public.configurar_aprovacao(:'b', true);
select public.convidar_coorganizador(:'b')->>'token' as tok \gset
select testes.entrar_como(:'gil');
select is(public.aceitar_coorganizacao(:'tok')->>'bolao_id', :'b', 'Gil aceita a co-organização');
select testes.entrar_como(:'dani');
select (public.entrar_fila(:'cod', 1, 'Daniela Prado', true, 1)->>'fila_id') as fd \gset
select testes.entrar_como(:'org');
select is(public.listar_pedidos_entrada(:'b')->0->>'telefone', :'fone_dani', 'organizador vê o telefone do pedido');
select is(public.listar_pedidos_entrada(:'b')->0->>'nome', 'Daniela Prado', 'organizador vê o nome completo');
select testes.entrar_como(:'gil');
select is(public.ler_painel(:'b')->>'papel', 'coorganizador', 'co-organizador lê o painel');
select ok(public.ler_painel(:'b')::text !~* ('(Daniela|Prado|' || replace(:'fone_dani', '+', '\+') || ')'), 'painel do co-organizador sem nome completo nem telefone');
select throws_ok(format('select public.listar_pedidos_entrada(%L)', :'b'), 'P0001', 'sem_permissao', 'co-organizador não lista pedidos (D-14.3)');
select throws_ok(format('select public.decidir_entrada(%L, true)', :'fd'), 'P0001', 'sem_permissao', 'co-organizador não decide');
select throws_ok(format('select public.reservar_presencial(%L, %L, 1, true, %L)', :'b', 'Dona Cida', 'int-m1'), 'P0001', 'sem_permissao', 'co-organizador não cadastra');
select throws_ok(format('select public.rotacionar_convite(%L)', :'b'), 'P0001', 'sem_permissao', 'co-organizador não troca o código');
select testes.entrar_como(:'estranho');
select throws_ok(format('select public.decidir_entrada(%L, true)', :'fd'), 'P0001', 'sem_permissao', 'estranho não decide');
select throws_ok(format('select public.sair_da_fila(%L)', :'fd'), 'P0001', 'sem_permissao', 'estranho não tira outro da fila');
select throws_ok(format('select public.aceitar_oferta_vaga(%L, 1, 1, null, %L)', :'fd', 'int-o1'), 'P0001', 'oferta_inexistente', 'estranho não vê a entrada de outro');
select testes.entrar_como(:'org');
select is(public.decidir_entrada(:'fd', true)->>'estado', 'aprovada', 'organizador aprova');
select testes.entrar_como(:'dani');
select lives_ok(format('select public.reservar_cotas(%L, 1, %L, null, true, 1, %L)', :'cod', 'Daniela Prado', 'int-d1'), 'aprovada reserva');
select testes.sair();

-- avisos e auditoria sem dado pessoal
select ok(not exists (select 1 from notificacao n where n.titulo || n.corpo || n.link ~
            (replace(:'fone_dani', '+', '\+') || '|Daniela Prado|Bruno Lima')), 'avisos sem telefone nem nome completo');
select ok(not exists (select 1 from evento_auditoria e where e.bolao_id = :'b' and e.dados_publicaveis::text ~*
            ('(Bruno|Daniela|Mari|' || replace(:'fone_dani', '+', '\+') || '|' || replace(:'fone_bruno', '+', '\+') || ')')),
  'auditoria só com ids, números e quantidades');

-- exclusão de conta (F03.7 estendida na F05): participação vira "Participante removido"
select interno.desvincular_titular(:'bruno');
select is((select nome_curto from participante where bolao_id = :'b' and perfil_id = :'bruno'), 'Participante removido', 'nome curto anonimizado');
select is((select nome_completo from participante_privado pp join participante p on p.id = pp.participante_id
            where p.bolao_id = :'b' and p.perfil_id = :'bruno'), 'Participante removido', 'nome completo anonimizado');
select is((select count(*)::int from cota c join participante p on p.id = c.titular_id where p.perfil_id = :'bruno'), 2, 'cotas ficam no histórico');
select is(interno.primeira_quebra_cadeia(:'b'), null, 'cadeia de hash da auditoria válida');
select * from finish();
rollback;
