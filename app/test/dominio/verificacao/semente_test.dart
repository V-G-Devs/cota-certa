import 'package:cota_certa/dominio/verificacao/erro_verificacao.dart';
import 'package:cota_certa/dominio/verificacao/semente.dart';
import 'package:flutter_test/flutter_test.dart';

Matcher _erro(String codigo) =>
    throwsA(isA<ErroVerificacao>().having((e) => e.codigo, 'codigo', codigo));

const _semente = '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f';

void main() {
  test('mesma semente e contexto reproduzem; semente alterada muda', () {
    expect(gerarSurpresinha(_semente, 'x', 5), gerarSurpresinha(_semente, 'x', 5));
    expect(gerarSurpresinha(_semente, 'x', 5), isNot(gerarSurpresinha('f' * 64, 'x', 5)));
  });

  test('cada jogo tem dezenas distintas, crescentes e dentro do universo', () {
    for (final jogo in gerarSurpresinha(_semente, 'y', 20, dezenas: 9)) {
      expect(jogo.length, 9);
      expect(jogo.toSet().length, 9);
      expect(jogo, [...jogo]..sort());
      expect(jogo.every((d) => d >= 1 && d <= 60), isTrue);
    }
  });

  test('quantidade zero e universo igual às dezenas', () {
    expect(gerarSurpresinha(_semente, 'x', 0), isEmpty);
    expect(gerarSurpresinha(_semente, 'x', 1, universo: 6), [
      [1, 2, 3, 4, 5, 6],
    ]);
  });

  test('semente inválida e parâmetros fora da faixa são recusados', () {
    expect(() => gerarSurpresinha(_semente.toUpperCase(), 'x', 1), _erro('semente_invalida'));
    expect(() => compromissoSemente('id', 'abc'), _erro('semente_invalida'));
    expect(() => gerarSurpresinha(_semente, 'x', -1), _erro('parametro_invalido'));
    expect(() => gerarSurpresinha(_semente, 'x', 1, universo: 0), _erro('parametro_invalido'));
    expect(() => gerarSurpresinha(_semente, 'x', 1, universo: 256), _erro('parametro_invalido'));
    expect(() => gerarSurpresinha(_semente, 'x', 1, dezenas: 0), _erro('parametro_invalido'));
    expect(() => gerarSurpresinha(_semente, 'x', 1, dezenas: 61), _erro('parametro_invalido'));
  });
}
