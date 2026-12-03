insert into public.modelo_aviso (tipo, titulo, corpo, link)
values ('repasse_contestado', 'Repasse contestado', 'Confira o repasse contestado no {bolao}.', '/bolao/{bolao_id}/pagar-premios')
on conflict (tipo) do nothing;

insert into public.modelo_aviso (tipo, titulo, corpo, link)
values
  ('chave_premio_pendente', 'Cadastre sua chave Pix', 'Informe a chave para receber o prêmio do {bolao}.', '/bolao/{bolao_id}/meu-premio'),
  ('rateio_pendente', 'Confirme o rateio', 'Confira a divisão do prêmio do {bolao}.', '/bolao/{bolao_id}/rateio'),
  ('prazo_resgate', 'Prazo para resgatar o prêmio', 'Restam {dias} dias para o resgate do {bolao}.', '/bolao/{bolao_id}/rateio'),
  ('bolao_encerrado', 'Bolão encerrado', 'Veja o resumo final do {bolao}.', '/bolao/{bolao_id}/encerrado')
on conflict (tipo) do nothing;
