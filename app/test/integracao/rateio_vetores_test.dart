// Integração TS ↔ SQL ↔ Dart (F12): a divisão por cota de vetores/rateio.json (estimarRateio e
// ratearLiquido no domínio TS, interno.ratear_maior_resto_sql no banco) é a mesma que o port Dart do
// maior resto (previaDevolucao, peso 1 por cota) calcula. Centavos pelo maior resto, desempate
// pelo número da cota, soma fechando com o líquido (D-13.21, D-13.26).
import 'package:cota_certa/funcionalidades/registro/dominio/devolucao_previa.dart';
import 'package:flutter_test/flutter_test.dart';

import '../dominio/verificacao/vetores.dart';

void main() {
  final vetor = lerVetor('rateio');
  final casos = (vetor['casos'] as List).cast<Map<String, dynamic>>();

  test('paridade: divisão por cota de vetores/rateio.json', () {
    var conferidos = 0;
    for (final caso in casos) {
      final entrada = caso['entrada'] as Map<String, dynamic>;
      final esperado = caso['esperado'] as Map<String, dynamic>;
      final nome = caso['nome'] as String;
      final liquido = esperado['liquidoCt'] as int;

      if (entrada['cotasPadrao'] case final int n) {
        final valores = previaDevolucao(liquido, [
          for (var i = 1; i <= n; i++) i,
        ]);
        final faixas = (esperado['faixas'] as List)
            .cast<Map<String, dynamic>>();
        for (final f in faixas) {
          for (
            var numero = f['de'] as int;
            numero <= (f['ate'] as int);
            numero++
          ) {
            expect(
              valores[numero - 1],
              f['valorCt'],
              reason: '$nome, cota $numero',
            );
          }
        }
        expect(valores.fold<int>(0, (s, v) => s + v), liquido, reason: nome);
      } else {
        final cotas = (entrada['cotas'] as List).cast<Map<String, dynamic>>();
        expect(cotas.every((c) => c['peso'] == 1), isTrue, reason: nome);
        final numeros = [for (final c in cotas) c['numero'] as int];
        final valores = previaDevolucao(liquido, numeros);
        final porNumero = {
          for (var i = 0; i < numeros.length; i++) numeros[i]: valores[i],
        };
        for (final p
            in (esperado['parcelas'] as List).cast<Map<String, dynamic>>()) {
          expect(
            porNumero[p['numero']],
            p['valorCt'],
            reason: '$nome, cota ${p['numero']}',
          );
        }
        final porTitular = <String, int>{};
        for (var i = 0; i < cotas.length; i++) {
          final t = cotas[i]['titularId'] as String;
          porTitular[t] = (porTitular[t] ?? 0) + valores[i];
        }
        for (final t
            in (esperado['porTitular'] as List).cast<Map<String, dynamic>>()) {
          expect(
            porTitular[t['titularId']],
            t['valorCt'],
            reason: '$nome, titular ${t['titularId']}',
          );
        }
      }
      conferidos++;
    }
    expect(conferidos, casos.length);
    expect(conferidos, greaterThanOrEqualTo(7));
  });
}
