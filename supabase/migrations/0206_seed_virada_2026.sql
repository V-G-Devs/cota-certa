-- F02.5: configuração megasena v1 e concurso da Mega da Virada 2026.
-- Em migração (não em seed.sql) porque também precisam existir em produção.
-- A conferir na F17: número do concurso (provisório 0), horário do sorteio (provisório 31/12/2026 20:00,
-- nunca 01/01 — reconciliação, item 17), encerra_apostas_em (provisório 31/12 17:00), limite_resgate_ct
-- e os limites iniciais de limites_canal (item 24). Concurso se corrige por migração; a configuração só
-- por nova versão (F15).

insert into public.config_loteria (
  modalidade, versao, vigencia, estado, publicada_em, motivo,
  universo, base, preco_base_ct, faixas, limites_canal, aliquota_ir_bp, limite_resgate_ct,
  prazo_resgate_dias, reserva_min, politicas_prazo, flags
) values (
  'megasena', 1, tstzrange('2026-12-01 00:00:00-03', null), 'publicada', now(),
  'Configuração inicial da Mega da Virada 2026 (plano F02.5)',
  60, 6, 600,
  '[{"faixa":"sena","acertos":6},{"faixa":"quina","acertos":5},{"faixa":"quadra","acertos":4}]',
  '{"amigos": {"nome_min": 3, "nome_max": 40, "cota_padrao_ct": 2500, "total_cotas_padrao": 40,
                "max_por_pessoa_padrao": 4, "participantes_max": 50, "cota_min_ct": 100,
                "total_cotas_max": 100, "dezenas_min": 6, "dezenas_max": 15},
    "loterica": {"jogos_por_volante": 3}}', -- quantidade provisória para a F17 confirmar
  3000,     -- IR só para estimativa (D-13.25)
  225920,   -- conferir com a CAIXA na F17
  90, 1,
  '{
    "fechamento_padrao": "2026-12-30T18:00:00-03:00",
    "fechamento_maximo": "2026-12-30T20:00:00-03:00",
    "abertura_lotericas": "2026-12-31T08:00:00-03:00",
    "conciliacao_duracao": "02:00:00",
    "selo_apos_fechamento": "04:00:00",
    "reserva_validade": "48:00:00",
    "oferta_fila_validade": "06:00:00",
    "lembrete_reserva_antes": "06:00:00",
    "rascunho_expira": "30 days",
    "premio_pendente": "5 days",
    "exclusao_prazo": "30 days",
    "aviso_registro_desde": "2026-12-31T12:00:00-03:00",
    "alerta_equipe_registro": "2026-12-31T15:00:00-03:00",
    "limite_registro": "2026-12-31T17:00:00-03:00",
    "encerrar_sem_recebi_dias": 15,
    "prazo_repasse_dias": 5
  }',
  '{"passe_ligado": false, "abacatepay_beta": false, "otp_whatsapp": false}'
);

insert into public.concurso (
  config_id, modalidade, numero, nome, fuso, encerra_apostas_em, sorteio_previsto_em, origem_calendario
)
select c.id, 'megasena', 0, 'Mega da Virada 2026', 'America/Sao_Paulo',
       '2026-12-31 17:00:00-03', '2026-12-31 20:00:00-03',
       'plano 2026-12-02; numero 0 e 20:00 provisorios; conferir no cronograma oficial (F17)'
  from public.config_loteria c
 where c.modalidade = 'megasena' and c.versao = 1;
