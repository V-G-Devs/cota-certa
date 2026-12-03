-- F05.6: modelo de aviso entrada_decidida (fora do catálogo da F14). Fica aqui, e não em 0505, porque
-- modelo_aviso nasce em 1401 e as migrações rodam em ordem de nome. Sem telefone nem nome.
insert into public.modelo_aviso (tipo, titulo, corpo, link) values
  ('entrada_decidida', 'Seu pedido no {bolao}', 'Sua entrada foi {resultado} pelo organizador.', '/b/{codigo}')
on conflict (tipo) do nothing;
