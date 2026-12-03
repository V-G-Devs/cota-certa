-- F11.3: modelo de aviso alerta_resultado_equipe (fora do catálogo inicial da F14).
-- Fica aqui, e não em 1103, porque public.modelo_aviso nasce em 1401 e as migrações rodam por nome.
insert into public.modelo_aviso (tipo, titulo, corpo, link, envia_push) values
  (
    'alerta_resultado_equipe',
    'Resultado precisa da equipe',
    '{motivo} Abra o X09.',
    '/',
    true
  )
on conflict (tipo) do nothing;
