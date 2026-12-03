-- F15.2 (integração): ocorrência aberta pelo sistema (Edge/service_role, equipe pelo SQL e RPC de outra
-- fase) e o que um membro alcança, como os papéis reais. A abertura pelo membro (abrir_ocorrencia,
-- com relato e protocolo) é da F15.3; aqui o membro só prova que não lê nem abre pelos caminhos internos.
begin;
\ir _apoio/F15_cenarios.psql
select plan(24);

-- RPC de exemplo no molde da F09 (`marcar_registro_nao_declarado`): fato + ocorrência na mesma transação.
create function public.f15_rpc_exemplo(p_bolao_id uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
begin
  perform public.registrar_evento(p_bolao_id, 'registro_nao_declarado', null, '{}');
  return interno.abrir_ocorrencia_sistema(p_bolao_id, 'registro_nao_declarado', 'critica', '{}'::jsonb);
end $$;
comment on function public.f15_rpc_exemplo(uuid) is 'rpc:autenticado';
grant execute on function public.f15_rpc_exemplo(uuid) to authenticated;

-- membro (authenticated) chama a RPC da outra fase: a ocorrência nasce do sistema, sem autor
select testes.entrar_como(:'carlos');
select public.f15_rpc_exemplo(:'b') as oc1 \gset
select is(public.f15_rpc_exemplo(:'b'), :'oc1'::uuid, 'retentativa da RPC devolve a mesma ocorrência');
-- membro não lê a fila nem as partes privadas
select throws_ok($$ select id from public.ocorrencia $$, '42501', null, 'authenticated não lê ocorrencia');
select throws_ok($$ select relato from public.ocorrencia_privado $$, '42501', null, 'authenticated não lê ocorrencia_privado');
select throws_ok($$ select id from public.ocorrencia_decisao $$, '42501', null, 'authenticated não lê ocorrencia_decisao');
-- membro não abre pelo caminho do sistema nem escreve direto
select throws_ok(format($$ select interno.abrir_ocorrencia_sistema(%L, 'denuncia', 'alta', '{}') $$, :'b'), '42501', null, 'authenticated não chama abrir_ocorrencia_sistema');
select throws_ok(format($$ insert into public.ocorrencia (protocolo, origem, tipo, bolao_id) values ('OC-AAAA-AAAA', 'membro', 'denuncia', %L) $$, :'b'),
  '42501', null, 'authenticated não insere ocorrência direto');
select throws_ok($$ insert into public.ocorrencia_decisao (ocorrencia_id, versao, operador_id, estado_anterior, estado_novo, motivo) values (gen_random_uuid(), 1, gen_random_uuid(), 'recebida', 'encerrada', 'x') $$,
  '42501', null, 'authenticated não grava decisão');
select throws_ok($$ select public.gerar_protocolo() $$, '42501', null, 'authenticated não gera protocolo');
select testes.entrar_como(:'bruno');
select throws_ok($$ select count(*) from public.ocorrencia $$, '42501', null, 'participante não lê ocorrencia');
-- anon
select testes.entrar_anonimo();
select throws_ok($$ select id from public.ocorrencia $$, '42501', null, 'anon não lê ocorrencia');
select throws_ok(format($$ select interno.abrir_ocorrencia_sistema(%L, 'denuncia', 'alta', '{}') $$, :'b'), '42501', null, 'anon não abre ocorrência');
-- service_role (Edge, ex.: webhook em quarentena da F16) abre pelo caminho do sistema, mas não lê nem escreve direto
select testes.entrar_servico();
select isnt(interno.abrir_ocorrencia_sistema(null, 'webhook_quarentena', 'alta', '{"entrada_ref":"e1"}'::jsonb), null, 'Edge abre ocorrência do sistema');
select throws_ok($$ select id from public.ocorrencia $$, '42501', null, 'service_role não lê a fila direto');
select throws_ok($$ update public.ocorrencia set estado = 'encerrada' $$, '42501', null, 'service_role não altera ocorrência direto');
select throws_ok($$ insert into public.ocorrencia_decisao (ocorrencia_id, versao, operador_id, estado_anterior, estado_novo, motivo) values (gen_random_uuid(), 1, gen_random_uuid(), 'recebida', 'encerrada', 'x') $$,
  '42501', null, 'service_role não grava decisão direto');
select testes.sair();
-- equipe pelo SQL (cota_equipe) abre pelo caminho do sistema
grant cota_equipe to postgres with inherit false, set true;
grant usage on schema extensions to cota_equipe;   -- só para o pgTAP rodar sob o papel (desfeito no rollback)
set local role cota_equipe;
select isnt(interno.abrir_ocorrencia_sistema(:'b', 'alerta_montado', 'alta', '{}'::jsonb), null, 'cota_equipe abre ocorrência do sistema');
select throws_ok($$ select id from public.ocorrencia $$, '42501', null, 'cota_equipe não lê a fila direto (só pelas RPCs da F15.5)');
reset role;
-- efeitos: nada para o organizador, nada na cadeia pública além do fato da própria RPC
select is((select count(*) from public.ocorrencia where bolao_id = :'b' and tipo = 'registro_nao_declarado')::int, 1, 'uma ocorrência só depois da retentativa');
select is((select origem || '|' || (autor_id is null)::text from public.ocorrencia where id = :'oc1'), 'sistema|true', 'aberta pelo sistema, sem autor');
select is((select count(*) from public.notificacao where destinatario_id = :'carlos')::int, 0, 'organizador não é avisado');
select is((select count(*) from public.evento_auditoria where bolao_id = :'b' and tipo like '%ocorrencia%')::int, 0, 'ocorrência fora da cadeia pública');
select is((select count(*) from public.auditoria_equipe where acao = 'ocorrencia_aberta')::int, 3, 'cada abertura nova vai para a trilha da equipe');
select ok((select bool_and(motivo is null and operador_id is null) from public.auditoria_equipe where acao = 'ocorrencia_aberta'), 'trilha sem dados da ocorrência');
select is(interno.primeira_quebra_auditoria_equipe(), null::bigint, 'trilha da equipe íntegra');
select * from finish();
rollback;
