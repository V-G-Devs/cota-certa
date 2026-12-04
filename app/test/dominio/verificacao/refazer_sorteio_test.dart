import 'dart:convert';

import 'package:cota_certa/dominio/verificacao/compromisso.dart';
import 'package:cota_certa/dominio/verificacao/maior_resto.dart';
import 'package:cota_certa/dominio/verificacao/refazer_sorteio.dart';
import 'package:cota_certa/dominio/verificacao/selo.dart';
import 'package:flutter_test/flutter_test.dart';

import 'vetores.dart';

final _casoSelo =
    (lerVetor('selo')['casos'] as List).first as Map<String, dynamic>;
final _selo = _casoSelo['esperado'] as Map<String, dynamic>;
final _casoSemente =
    (lerVetor('semente')['compromisso'] as List).first as Map<String, dynamic>;
final _semente = _casoSemente['entrada']['sementeHex'] as String;
final _id = _casoSemente['entrada']['bolaoId'] as String;

Map<String, dynamic> dadosVetorSelo() => {
  'lista': {
    'canonica': _selo['canonico'],
    'hash_hex': _selo['hashHex'],
    'codigo_publico': _selo['codigoPublico'],
  },
};

void main() {
  test('selo do vetor do 01 §8.2 confere sem revelar semente', () async {
    final r = await refazerSorteio(DadosVerificacao.fromJson(dadosVetorSelo()));
    expect(r.seloConfere, isTrue);
    expect(r.codigoCalculado, 'C028-3EBE');
    expect(r.compromissoConfere, isFalse);
    expect(r.jogos, isEmpty);
  });

  test('uma dezena trocada na canônica derruba o selo', () async {
    final dados = dadosVetorSelo();
    final lista = dados['lista'] as Map<String, dynamic>;
    lista['canonica'] = (lista['canonica'] as String).replaceFirst(
      '41,58',
      '41,59',
    );
    final r = await refazerSorteio(DadosVerificacao.fromJson(dados));
    expect(r.seloConfere, isFalse);
    expect(r.codigoCalculado, '0827-C283');
  });

  test('a versão e os bytes JCS integram a verificação', () async {
    final dados = dadosVetorSelo();
    final lista = dados['lista'] as Map<String, dynamic>;
    lista['canonica'] = ' ${lista['canonica']}';
    final r = await refazerSorteio(DadosVerificacao.fromJson(dados));
    expect(r.seloConfere, isFalse);
  });

  test('semente diferente da comprometida não confere', () async {
    expect(await compromissoSemente(_id, _semente), _casoSemente['esperado']);
    final r = await refazerSorteio(
      DadosVerificacao.fromJson({
        ...dadosVetorSelo(),
        'semente': {
          'compromisso_hex': _casoSemente['esperado'],
          'revelada_hex': List.filled(64, 'f').join(),
        },
      }),
    );
    expect(r.compromissoConfere, isFalse);
    expect(r.seloConfere, isTrue);
  });

  test(
    'surpresinhas de seis e nove dezenas usam os mesmos vetores do domínio TS',
    () async {
      for (final caso in (lerVetor('semente')['surpresinha'] as List).take(2)) {
        final entrada = caso['entrada'] as Map<String, dynamic>;
        final dezenas = caso['esperado'] as List;
        final entradaSelo = Map<String, dynamic>.from(
          _casoSelo['entrada'] as Map,
        );
        entradaSelo['jogos'] = [
          for (var i = 0; i < dezenas.length; i++)
            {'ordem': i + 1, 'dezenas': dezenas[i], 'custoCt': 600},
        ];
        final selo = calcularSelo(ListaParaSelo.fromJson(entradaSelo));
        final r = await refazerSorteio(
          DadosVerificacao.fromJson({
            'lista': {
              'canonica': selo.canonico,
              'hash_hex': selo.hashHex,
              'codigo_publico': selo.codigoPublico,
            },
            'semente': {
              'compromisso_hex': _casoSemente['esperado'],
              'revelada_hex': _semente,
            },
            'reproducao': {
              'bolao_id': _id,
              'algoritmo_versao': 'montagem-v1',
              'surpresinha': [
                {
                  'contexto': entrada['contexto'],
                  'quantidade': dezenas.length,
                  'ordens': [for (var i = 1; i <= dezenas.length; i++) i],
                },
              ],
            },
          }),
        );
        expect(r.compromissoConfere, isTrue);
        expect(r.jogos.map((j) => j.igual), List.filled(dezenas.length, true));
      }
    },
  );

  for (final caso in lerVetor('maior_resto')['casos'] as List) {
    test('maior resto: ${caso['nome']}', () {
      final entrada = caso['entrada'] as Map<String, dynamic>;
      final total = BigInt.from(entrada['totalCt'] as int);
      final pesos = (entrada['pesos'] as List).cast<int>();
      final desempate = (entrada['desempate'] as List).cast<int>();
      expect(
        distribuirMaiorResto(
          total,
          pesos,
          desempate,
        ).map((p) => p.valor.toInt()),
        caso['esperado'],
      );
    });
  }

  test('rateio normalizado do vetor da Virada é conferido e detecta parcela trocada', () async {
    final vetor = (lerVetor('rateio')['casos'] as List)[3] as Map;
    final faixas = vetor['esperado']['faixas'] as List;
    final total = vetor['entrada']['liquidoCt'] as int;
    final quantidade = vetor['entrada']['cotasPadrao'] as int;
    final resto = total % quantidade;
    final parcelas = [
      for (final f in faixas)
        for (var n = f['de'] as int; n <= (f['ate'] as int); n++)
          {
            'peso': 1,
            'parcela_normalizada': (f['valorCt'] as int) - total ~/ quantidade,
            'ordem_resto': n,
          },
    ];
    final dados = {
      ...dadosVetorSelo(),
      'rateio': {'resto': resto, 'parcelas': parcelas},
    };
    expect(
      (await refazerSorteio(DadosVerificacao.fromJson(dados))).rateioConfere,
      isTrue,
    );
    final alterados = jsonDecode(jsonEncode(dados)) as Map<String, dynamic>;
    alterados['rateio']['parcelas'][0]['parcela_normalizada'] = 0;
    expect(
      (await refazerSorteio(DadosVerificacao.fromJson(alterados)))
          .rateioConfere,
      isFalse,
    );
  });

  group('conferência refeita no navegador', () {
    // Vetor do selo: jogo 01 [6,10,17,23,41,58] e jogo 02 [3,10,17,29,44,51].
    Map<String, dynamic> comConferencia({
      List<Map<String, dynamic>>? jogos,
      Map<String, int> totais = const {'sena': 0, 'quina': 1, 'quadra': 0},
    }) => {
      ...dadosVetorSelo(),
      'conferencia': {
        'estado_resultado': 'oficial',
        'sorteadas': [10, 17, 29, 44, 51, 60],
        'jogos':
            jogos ??
            [
              {'ordem': 1, 'vale_para_premio': true},
              {'ordem': 2, 'vale_para_premio': true},
            ],
        'totais': totais,
      },
    };

    test('totais publicados conferem com a lista selada', () async {
      final r = await refazerSorteio(
        DadosVerificacao.fromJson(comConferencia()),
      );
      expect(r.conferenciaConfere, isTrue);
      expect(r.totaisCalculados?.quina, 1);
    });

    test('totais inflados pelo servidor não conferem', () async {
      final r = await refazerSorteio(
        DadosVerificacao.fromJson(
          comConferencia(totais: {'sena': 1, 'quina': 1, 'quadra': 0}),
        ),
      );
      expect(r.conferenciaConfere, isFalse);
    });

    test('jogo não registrado não vale para o prêmio', () async {
      final r = await refazerSorteio(
        DadosVerificacao.fromJson(
          comConferencia(
            jogos: [
              {'ordem': 1, 'vale_para_premio': true},
              {'ordem': 2, 'vale_para_premio': false},
            ],
            totais: {'sena': 0, 'quina': 0, 'quadra': 0},
          ),
        ),
      );
      expect(r.conferenciaConfere, isTrue);
    });

    test('correção do registro usa as dezenas reais', () async {
      final r = await refazerSorteio(
        DadosVerificacao.fromJson(
          comConferencia(
            jogos: [
              {
                'ordem': 1,
                'vale_para_premio': true,
                'dezenas_reais': [10, 17, 29, 44, 51, 59],
              },
              {'ordem': 2, 'vale_para_premio': true},
            ],
            totais: {'sena': 0, 'quina': 2, 'quadra': 0},
          ),
        ),
      );
      expect(r.conferenciaConfere, isTrue);
    });

    test('jogo selado ausente da conferência não confere', () async {
      final r = await refazerSorteio(
        DadosVerificacao.fromJson(
          comConferencia(
            jogos: [
              {'ordem': 2, 'vale_para_premio': true},
            ],
          ),
        ),
      );
      expect(r.conferenciaConfere, isFalse);
    });

    test('sem resultado aplicado não há conferência', () async {
      final r = await refazerSorteio(
        DadosVerificacao.fromJson(dadosVetorSelo()),
      );
      expect(r.conferenciaConfere, isNull);
    });
  });
}
