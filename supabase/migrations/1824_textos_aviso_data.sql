-- PGX-433 (QA1-13): `{..._em}` já sai formatado como "07/12 às 23:06" (interno.valor_marcador),
-- então o modelo não pode pôr outro "às" antes ("Selo automático às 07/12 às 23:06").
update public.modelo_aviso
   set corpo = 'Selo automático em {selo_limite_em}: se você não selar, o app sela sozinho.'
 where tipo = 'jogos_prontos_selar';

update public.modelo_aviso
   set corpo = 'Envie as fotos do {bolao} antes do sorteio, em {sorteio_previsto_em}.'
 where tipo = 'fotos_cobradas';
