// Fumaça do app. Cada fase acrescenta o seu grupo; rápido, pega quebra grosseira.
import 'package:cota_certa/dominio/verificacao/hash.dart';
import 'package:cota_certa/dominio/verificacao/jcs.dart';
import 'package:cota_certa/dominio/verificacao/selo.dart';
import 'package:cota_certa/dominio/verificacao/semente.dart';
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
}
