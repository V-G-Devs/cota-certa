// Integração TS ↔ Dart (F09): a prévia da devolução em X17 (previaDevolucao, peso 1 por cota)
// chega aos mesmos centavos do vetor vetores/maior_resto.json, que também confere o domínio TS e
// interno.distribuir_maior_resto no banco (D-13.5). Casos com pesos diferentes de 1 não se aplicam à
// prévia (toda cota elegível tem peso 1 na F08).
import 'package:cota_certa/funcionalidades/registro/dominio/devolucao_previa.dart';
import 'package:flutter_test/flutter_test.dart';

import '../dominio/verificacao/vetores.dart';

void main() {
  final vetor = lerVetor('maior_resto');
  final casos = (vetor['casos'] as List).cast<Map<String, dynamic>>();

  test('paridade TS ↔ Dart: casos de peso 1 de vetores/maior_resto.json', () {
    var conferidos = 0;
    for (final caso in casos) {
      final entrada = caso['entrada'] as Map<String, dynamic>;
      final pesos = (entrada['pesos'] as List).cast<int>();
      if (pesos.any((p) => p != 1)) continue;
      final total = entrada['totalCt'] as int;
      final valores = previaDevolucao(
        total,
        (entrada['desempate'] as List).cast<int>(),
      );
      expect(
        valores,
        (caso['esperado'] as List).cast<int>(),
        reason: caso['nome'] as String,
      );
      expect(
        valores.fold(0, (s, v) => s + v),
        total,
        reason: caso['nome'] as String,
      );
      conferidos++;
    }
    expect(conferidos, greaterThanOrEqualTo(5));
  });
}
