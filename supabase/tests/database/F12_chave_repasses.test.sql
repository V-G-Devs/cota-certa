begin;
\ir _apoio/F12_cenarios.psql
select plan(9);
select testes.bolao_rateavel(3) as bolao \gset
select organizador_id as org from public.bolao where id = :'bolao' \gset
select testes.perfil('bia') as bia, testes.perfil('Co F12') as co \gset
select testes.dar_papel(:'bolao', :'co', 'coorganizador');
select testes.rateio_final(:'bolao', 100) as rateio \gset
select '36b71e66-68b8-4afc-bda3-8a341711855e' as chave \gset
select testes.entrar_como(:'bia');
select is(public.salvar_chave_premio(:'bolao', 'aleatoria', :'chave')->>'chave_mascara',
  '••••855e', 'máscara deixa só os últimos quatro caracteres');
select is(public.salvar_chave_premio(:'bolao', 'aleatoria', :'chave')->>'versao_pix',
  '2', 'cada alteração gera nova versão');
select throws_ok(format('select public.salvar_chave_premio(%L,%L,%L)', :'bolao', 'cpf', '1234567890'),
  'P0001', 'chave_invalida', 'CPF inválido');
select throws_ok(format('select public.ler_repasses(%L)', :'bolao'),
  'P0001', 'sem_permissao', 'participante não vê lista de repasses');
select testes.sair();
select testes.entrar_como(:'co');
select throws_ok(format('select public.ler_repasses(%L)', :'bolao'),
  'P0001', 'sem_permissao', 'co-organizador não vê lista de repasses');
select testes.sair();

select testes.entrar_como(:'org');
select public.confirmar_rateio(:'bolao', :'rateio', 'confirmar-chave');
select is((select item #>> '{chave,valor}'
  from jsonb_array_elements(public.ler_repasses(:'bolao')->'itens') item where item->>'nome_curto' = 'Bia'),
  :'chave', 'organizador vê chave completa para fazer Pix');
select is((select item->>'sem_chave'
  from jsonb_array_elements(public.ler_repasses(:'bolao')->'itens') item where item->>'nome_curto' = 'Org'),
  'true', 'sinaliza participante sem chave');
select testes.sair();
select ok(not exists (select 1 from public.evento_auditoria where bolao_id = :'bolao'
  and tipo = 'chave_premio_salva' and dados_publicaveis::text like '%' || :'chave' || '%'),
  'chave completa não entra no evento');
select ok((select pix_premio_cifrado is not null and position(convert_to(:'chave', 'UTF8') in pix_premio_cifrado) = 0
  from public.participante_privado priv join public.participante p on p.id = priv.participante_id
  where p.bolao_id = :'bolao' and p.perfil_id = :'bia'), 'chave fica cifrada');

select * from finish();
rollback;

