import 'dart:convert';
import 'dart:io';

import 'package:cota_certa/dominio/verificacao/erro_verificacao.dart';
import 'package:cota_certa/dominio/verificacao/ranking.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final semente = '${'0' * 63}1';
  const sugestoes = [
    [4, 10, 17, 23, 41, 58],
    [10, 17, 23, 30, 41, 55],
    [10, 17, 44, 51, 58, 60],
    [3, 10, 23],
  ];

  test('chave da dezena 10', () {
    expect(
      chaveDesempate(semente, 10),
      'ba0f27fdb528424278d8170e74622fe386eab93fcb1244955443a2fcffad0b9c',
    );
  });

  test('contarVotos: um voto por participante por dezena, ordem de transporte', () {
    expect(
      contarVotos(sugestoes).take(3).toList(),
      const [
        VotoDezena(dezena: 10, votos: 4),
        VotoDezena(dezena: 17, votos: 3),
        VotoDezena(dezena: 23, votos: 3),
      ],
    );
    expect(
      contarVotos(const [
        [10, 10, 20],
        [10],
      ]),
      const [
        VotoDezena(dezena: 10, votos: 2),
        VotoDezena(dezena: 20, votos: 1),
      ],
    );
  });

  test('RF5: mesma ordem do vetor compartilhado', () {
    final vetores = jsonDecode(File('../vetores/ranking.json').readAsStringSync()) as List;
    for (final v in vetores) {
      final sugestoesVetor = (v['sugestoes'] as List).map((s) => (s as List).cast<int>()).toList();
      expect(
        ordenarRanking(contarVotos(sugestoesVetor), v['semente'] as String),
        (v['ordem'] as List).cast<int>(),
      );
    }
  });

  test('lista vazia e semente inválida', () {
    expect(ordenarRanking(const [], semente), isEmpty);
    expect(
      () => ordenarRanking(const [], 'xyz'),
      throwsA(isA<ErroVerificacao>().having((e) => e.codigo, 'codigo', 'semente_invalida')),
    );
    expect(
      () => chaveDesempate('${'A' * 63}1', 10),
      throwsA(isA<ErroVerificacao>().having((e) => e.codigo, 'codigo', 'semente_invalida')),
    );
  });
}
