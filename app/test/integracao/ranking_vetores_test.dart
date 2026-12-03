// Integração TS ↔ Dart: ranking com desempate pela semente sobre vetores/ranking.json (RF5).
import 'dart:convert';
import 'dart:io';

import 'package:cota_certa/dominio/verificacao/ranking.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final vetores = jsonDecode(File('../vetores/ranking.json').readAsStringSync()) as List;

  test('paridade TS ↔ Dart: todos os vetores de vetores/ranking.json', () {
    expect(vetores, isNotEmpty);
    for (final v in vetores) {
      final mapa = v as Map<String, dynamic>;
      final sugestoes = (mapa['sugestoes'] as List).map((s) => (s as List).cast<int>()).toList();
      final esperado = (mapa['ordem'] as List).cast<int>();
      expect(ordenarRanking(contarVotos(sugestoes), mapa['semente'] as String), esperado);
    }
  });
}
