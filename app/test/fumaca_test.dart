// Fumaça do app. Cada fase acrescenta o seu grupo; rápido, pega quebra grosseira.
import 'package:cota_certa/dominio/verificacao/hash.dart';
import 'package:cota_certa/dominio/verificacao/jcs.dart';
import 'package:cota_certa/dominio/verificacao/refazer_sorteio.dart';
import 'package:cota_certa/dominio/verificacao/selo.dart';
import 'package:cota_certa/dominio/verificacao/semente.dart';
import 'package:cota_certa/funcionalidades/auth/dados/telefone.dart';
import 'package:cota_certa/funcionalidades/auth/estado/redirecionamento.dart';
import 'package:cota_certa/funcionalidades/avisos/navegador/notificacao_navegador.dart';
import 'package:cota_certa/funcionalidades/avisos/telas/convite_tela_inicial.dart';
import 'package:cota_certa/funcionalidades/avisos/textos_whatsapp.dart';
import 'package:cota_certa/funcionalidades/convite/textos_convite.dart';
import 'package:cota_certa/funcionalidades/criar_bolao/dados/modelos.dart';
import 'package:cota_certa/funcionalidades/criar_bolao/estado/simulacao_local.dart';
import 'package:cota_certa/funcionalidades/criar_bolao/telas/b02_cotas_tela.dart' show centavosDoTexto;
import 'package:cota_certa/funcionalidades/criar_bolao/telas/b03_pagamento_tela.dart' show instanteDeBrasilia;
import 'package:cota_certa/funcionalidades/inicio/telas/entrar_com_codigo.dart';
import 'package:cota_certa/funcionalidades/resultado/dados/resultado_repositorio.dart';
import 'package:cota_certa/funcionalidades/resultado/telas/mensagem_resultado.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/nucleo/formatacao.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('verificação (F01)', () {
    test('surpresinha → selo → hash do canônico, sem depender dos vetores', () {
      final semente = '0' * 64;
      final jogos = gerarSurpresinha(semente, 'fumaca', 2);
      final selo = calcularSelo(
        ListaParaSelo(
          bolaoId: '00000000-0000-0000-0000-000000000001',
          concurso: 1,
          configVersao: 1,
          formato: 'so6',
          seladaEm: '2026-12-30T23:04:00Z',
          jogos: [
            for (var i = 0; i < jogos.length; i++)
              JogoParaSelo(ordem: i + 1, dezenas: jogos[i], custoCt: 600),
          ],
        ),
      );
      expect(sha256Hex(selo.canonico), selo.hashHex);
      expect(selo.codigoPublico, matches(RegExp(r'^[0-9A-F]{4}-[0-9A-F]{4}$')));
      expect(compromissoSemente('id', semente), hasLength(64));
      expect(canonicalizar({'b': 1, 'a': 2}), '{"a":2,"b":1}');
    });
  });

  group('transparência e verificação (F13)', () {
    test('refazer o sorteio confere semente, surpresinha, selo, conferência e rateio', () async {
      const bolaoId = '00000000-0000-0000-0000-000000000001';
      final semente = '${'0' * 63}1';
      final jogos = [
        for (var ordem = 1; ordem <= 2; ordem++) gerarSurpresinha(semente, 'jogo-$ordem-0', 1).single,
      ];
      final selo = calcularSelo(
        ListaParaSelo(
          bolaoId: bolaoId,
          concurso: 3100,
          configVersao: 1,
          formato: 'so6',
          seladaEm: '2026-12-30T23:04:00Z',
          jogos: [
            for (var i = 0; i < jogos.length; i++) JogoParaSelo(ordem: i + 1, dezenas: jogos[i], custoCt: 600),
          ],
        ),
      );
      final r = await refazerSorteio(
        DadosVerificacao.fromJson({
          'lista': {'canonica': selo.canonico, 'hash_hex': selo.hashHex, 'codigo_publico': selo.codigoPublico},
          'semente': {'compromisso_hex': compromissoSemente(bolaoId, semente), 'revelada_hex': semente},
          'reproducao': {
            'algoritmo_versao': 'montagem-v1',
            'bolao_id': bolaoId,
            'surpresinha': [
              for (var ordem = 1; ordem <= 2; ordem++)
                {'contexto': 'jogo-$ordem-0', 'quantidade': 1, 'ordens': [ordem]},
            ],
          },
          'conferencia': {
            'sorteadas': jogos.first,
            'jogos': [
              {'ordem': 1, 'vale_para_premio': true},
              {'ordem': 2, 'vale_para_premio': false},
            ],
            'totais': {'sena': 1, 'quina': 0, 'quadra': 0},
          },
          'rateio': {
            'resto': 1,
            'parcelas': [
              {'peso': 1, 'parcela_normalizada': 1, 'ordem_resto': 1},
              {'peso': 1, 'parcela_normalizada': 0, 'ordem_resto': 2},
            ],
          },
        }),
      );
      expect(r.compromissoConfere, isTrue);
      expect(r.seloConfere, isTrue);
      expect(r.jogos.map((j) => j.igual), [true, true]);
      expect(r.conferenciaConfere, isTrue);
      expect(r.rateioConfere, isTrue);
    });
  });

  group('login e conta (F03)', () {
    test('telefone, redirecionamento seguro, convite, datas e mensagens', () {
      final e164 = normalizarTelefoneBr('(69) 99999-0002');
      expect(e164, '+5569999990002');
      expect(formatarTelefoneBr(e164!), '(69) 99999-0002');
      expect(destinoSeguro('https://mal.example/x'), '/inicio');
      expect(destinoSeguro('/bolao/1'), '/bolao/1');
      expect(
        decidirRedirecionamento(destino: Uri.parse('/inicio'), logado: false, nuncaAceitou: null),
        '/entrar?redirectTo=%2Finicio',
      );
      expect(decidirRedirecionamento(destino: Uri.parse(_excluir), logado: false, nuncaAceitou: null), isNull);
      expect(normalizarCodigoConvite(' ab12 cd '), 'AB12CD');
      expect(formatarData(DateTime.utc(2027, 3, 31, 23)), '31/03/2027');
      expect(mensagemDoCodigo('reautenticacao_necessaria'), isNot(mensagemDoCodigo('codigo_que_nao_existe')));
    });
  });

  group('criar e publicar (F04)', () {
    test('simulação, valores, prazo, convite e mensagens', () {
      final s = simularSo6(cotaCt: 2500, totalCotas: 40, precoBaseCt: 600);
      expect((s.jogos, s.sobraCt, s.suficiente), (166, 400, true));
      expect(simularSo6(cotaCt: 100, totalCotas: 5, precoBaseCt: 600).suficiente, isFalse);
      expect(centavosDoTexto('1.234,5'), 123450);
      expect(centavosDoTexto('12.50'), 1250); // teclado com ponto decimal
      expect(centavosDoTexto('12.5'), 1250);
      expect(centavosDoTexto('1.234'), 123400); // ponto de milhar
      expect(centavosDoTexto('1.234.567'), 123456700);
      expect(instanteDeBrasilia('30/12/2026', '18:00'), DateTime.utc(2026, 12, 30, 21));
      expect(intervaloDoPostgres('02:00:00'), const Duration(hours: 2));
      final convite = textoConvite(
        nomeBolao: 'Bolão',
        cotaCt: 2500,
        totalCotas: 40,
        maxPorPessoa: 4,
        fechaEm: DateTime.utc(2026, 12, 30, 21),
        link: linkConvite('ABCD'),
        organizador: 'Ana',
      );
      expect(convite, contains('https://cotacerta.app/b/ABCD'));
      expect(convite, endsWith('Só participe se conhecer quem organiza.'));
      expect(mensagemDoCodigo('chave_pix_ausente'), 'Informe a chave Pix antes de publicar.');
    });
  });

  group('resultado e conferência (F11)', () {
    test('projeção do resultado, resumo das faixas e mensagens de erro', () {
      final r = ResultadoBolao.fromJson(const {
        'estado_bolao': 'sorteado',
        'registro_nao_declarado': false,
        'contagem': {
          'sorteio_previsto_em': '2026-12-31T23:00:00Z',
          'jogos_registrados': 4,
          'jogos_nao_registrados': 1,
          'codigo_publico': 'A3F9-77C2',
          'fotos_com_hash': 2,
          'cotas_pagas': 2,
          'total_pago_ct': 5000,
        },
        'resultado': {
          'versao': 1,
          'estado': 'oficial',
          'origem': 'manual',
          'dezenas': [4, 10, 17, 29, 44, 55],
          'oficial_em': '2026-12-31T23:17:00Z',
          'faixas': {},
        },
        'premiado': true,
        'resumo': {'sena': 0, 'quina': 1, 'quadra': 3},
        'jogos': [],
      });
      expect(mensagemResultado(r, 'Bolão da Firma'), contains('O bolão foi premiado! 1 quina · 3 quadras'));
      expect(mensagemDoCodigo('conteudo_diferente'), 'As dezenas não batem com a proposta. Confira a fonte.');
    });
  });

  group('avisos (F14)', () {
    test('textos dos marcos, chave VAPID base64url, dispensa 7 dias e erros F14', () {
      expect(
        textoListaSelada(
          nomeBolao: 'Bolão da Firma',
          jogos: 12,
          cotas: 36,
          totalCt: 90000,
          codigoPublico: 'C028-3EBE',
          link: 'https://cotacerta.app/b/FIRMA26',
        ),
        contains('C028-3EBE'),
      );
      expect(textoDoMarco(const DadosMarco(estado: 'aberto', nomeBolao: 'X', link: 'L')), isNull);
      expect(decodificarChaveVapidBase64Url('SGVsbG8'), hasLength(5));
      final base = DateTime.utc(2026, 12, 10, 12);
      expect(estaDispensadoConviteTelaInicial(base, base.add(const Duration(days: 6))), isTrue);
      expect(estaDispensadoConviteTelaInicial(base, base.add(const Duration(days: 8))), isFalse);
      expect(mensagemDoCodigo('aviso_inexistente'), 'Aviso não encontrado.');
    });
  });
}

const _excluir = '/privacidade/excluir-conta';
