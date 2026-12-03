insert into public.modelo_aviso (tipo, titulo, corpo, link)
values ('repasse_contestado', 'Repasse contestado', 'Confira o repasse contestado no {bolao}.', '/bolao/{bolao_id}/pagar-premios')
on conflict (tipo) do nothing;


