import 'package:cota_certa/dominio/verificacao/encadeamento.dart';
import 'package:flutter_test/flutter_test.dart';

String _h(int n) => n.toRadixString(16).padLeft(64, '0');

/// Cadeia íntegra de `n` eventos, em ordem decrescente como `ler_historico` devolve.
List<Map<String, dynamic>> cadeia(int n) => [
  for (var seq = n; seq >= 1; seq--)
    {
      'seq': seq,
      'hash_hex': _h(seq),
      'hash_anterior_hex': seq == 1 ? hashInicialHex : _h(seq - 1),
    },
];

void main() {
  test('cadeia íntegra desde a origem confere', () {
    expect(primeiroEloQuebrado(cadeia(5)), isNull);
  });

  test('página do meio confere sem chegar à origem', () {
    expect(primeiroEloQuebrado(cadeia(10).sublist(2, 6)), isNull);
  });

  test('hash anterior diferente do hash do evento anterior quebra o elo', () {
    final eventos = cadeia(5);
    eventos[1]['hash_anterior_hex'] = _h(99);
    expect(primeiroEloQuebrado(eventos), 4);
  });

  test('evento faltando no meio quebra o elo', () {
    final eventos = cadeia(5)..removeAt(2);
    expect(primeiroEloQuebrado(eventos), 4);
  });

  test('primeiro evento precisa partir do hash inicial de zeros', () {
    final eventos = cadeia(3);
    eventos.last['hash_anterior_hex'] = _h(7);
    expect(primeiroEloQuebrado(eventos), 1);
  });

  test('sem eventos não há o que conferir', () {
    expect(primeiroEloQuebrado(const []), isNull);
  });
}
