begin;
\ir _apoio/F12_cenarios.psql
select plan(11);

select testes.bolao_rateavel(3) as bolao \gset
select organizador_id as org from public.bolao where id = :'bolao' \gset
select testes.perfil('bia') as bia, testes.perfil('Caio F12') as caio \gset
select testes.dar_papel(:'bolao', :'caio', 'participante');
insert into public.participante (bolao_id, perfil_id, nome_curto, status, origem)
values (:'bolao', :'caio', 'Caio', 'ativo', 'app') returning id as caio_part \gset
-- O fechamento ainda registra Bia, mas o titular da cota no sorteio é Caio.
update public.cota set titular_id = :'caio_part' where bolao_id = :'bolao' and numero = 2;
select testes.rateio_final(:'bolao', 100) as rateio \gset
select testes.entrar_como(:'bia');
select throws_ok(format('select public.confirmar_rateio(%L,%L,%L)', :'bolao', :'rateio', 'confirmar-01'),
  'P0001', 'sem_permissao', 'participante não confirma rateio');
select testes.sair();

select testes.entrar_como(:'org');
select is((select estado from public.confirmar_rateio(:'bolao', :'rateio', 'confirmar-01')),
  'confirmado', 'organizador confirma versão final');
select is((select id from public.confirmar_rateio(:'bolao', :'rateio', 'confirmar-01')),
  :'rateio'::uuid, 'repetição devolve mesma versão');
select testes.sair();
select ok((select confirmado_em is not null from public.rateio where id = :'rateio'), 'inicia prazo de repasse');
select is((select estado from public.bolao where id = :'bolao'), 'rateado', 'transição do bolão');
select results_eq(format(
  'select p.nome_curto, pp.valor_ct from public.premio_participante pp
   join public.participante p on p.id = pp.participante_id where rateio_id = %L order by p.nome_curto', :'rateio'),
  $$values ('Caio'::text, 33::bigint), ('Org'::text, 67::bigint)$$,
  'transfere a parcela a Caio e agrupa as cotas 1 e 3');
select is((select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'rateio_confirmado'),
  1::bigint, 'um único evento');
select is((select count(*) from public.notificacao where bolao_id = :'bolao' and tipo = 'rateio_publicado'),
  2::bigint, 'avisa os premiados');

select testes.bolao_rateavel(3) as zero \gset
select organizador_id as org_zero from public.bolao where id = :'zero' \gset
select testes.rateio_final(:'zero', 0) as rateio_zero \gset
select testes.entrar_como(:'org_zero');
select lives_ok(format('select public.confirmar_rateio(%L,%L,%L)', :'zero', :'rateio_zero', 'confirmar-02'),
  'confirma líquido zero');
select testes.sair();
select is((select count(*) from public.premio_participante
  where rateio_id = :'rateio_zero' and estado = 'recebido' and valor_ct = 0),
  2::bigint, 'zero dispensa repasse');

select testes.bolao_rateavel(3) as retificado \gset
select organizador_id as org_ret from public.bolao where id = :'retificado' \gset
select testes.rateio_final(:'retificado', 100) as rateio_ret \gset
update public.resultado set estado = 'retificado'
  where id = (select resultado_id from public.rateio where id = :'rateio_ret');
select testes.entrar_como(:'org_ret');
select throws_ok(format('select public.confirmar_rateio(%L,%L,%L)',
  :'retificado', :'rateio_ret', 'confirmar-03'), 'P0001', 'resultado_retificado', 'recusa resultado retificado');
select testes.sair();
select * from finish();
rollback;

