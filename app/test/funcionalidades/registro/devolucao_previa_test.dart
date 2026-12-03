import 'package:cota_certa/funcionalidades/registro/dominio/devolucao_previa.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('600 centavos em 36 cotas: 24 recebem 17, 12 recebem 16', () {
    final valores = previaDevolucao(600, List.generate(36, (i) => i + 1));
    expect(valores, [...List.filled(24, 17), ...List.filled(12, 16)]);
    expect(valores.reduce((soma, parcela) => soma + parcela), 600);
  });

  test('desempata pelo número da cota em entrada fora de ordem', () {
    expect(previaDevolucao(100, [3, 1, 2]), [33, 34, 33]);
    expect(previaDevolucao(0, []), isEmpty);
  });
}
