-- F11.6: modelo de aviso resultado_corrigido (fora do catálogo inicial da F14).
-- Fica aqui, e não em 1105, porque public.modelo_aviso nasce em 1401 e as migrações rodam por nome.
insert into public.modelo_aviso (tipo, titulo, corpo, link, envia_push) values
  (
    'resultado_corrigido',
    'Resultado do {bolao} corrigido',
    '{resumo}',
    '/bolao/{bolao_id}/resultado',
    true
  )
on conflict (tipo) do nothing;
