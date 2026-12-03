-- F08.8: modelo de aviso selo_impossivel_sem_jogos (fora do catálogo inicial da F14).
-- Fica aqui, e não em 0807, porque public.modelo_aviso nasce em 1401 e as migrações rodam por nome.
insert into public.modelo_aviso (tipo, titulo, corpo, link) values
  (
    'selo_impossivel_sem_jogos',
    'Não deu para selar o {bolao}',
    'O dinheiro confirmado não compra nenhum jogo. Cancele o bolão e registre as devoluções.',
    '/bolao/{bolao_id}/fechamento'
  )
on conflict (tipo) do nothing;
