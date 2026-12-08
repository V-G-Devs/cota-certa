import 'package:cota_certa/nucleo/formatacao.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('centavos em reais', () {
    expect(formatarCentavos(0), 'R\$ 0,00');
    expect(formatarCentavos(5), 'R\$ 0,05');
    expect(formatarCentavos(90000), 'R\$ 900,00');
    expect(formatarCentavos(123456), 'R\$ 1.234,56');
    expect(formatarCentavos(100000000000), 'R\$ 1.000.000.000,00');
    expect(formatarCentavos(-150), '-R\$ 1,50');
  });
  test('data e hora em São Paulo', () {
    expect(formatarDataHora(DateTime.utc(2026, 12, 30, 23, 4)), '30/12 20:04');
    expect(formatarDataHora(DateTime.utc(2026, 12, 31, 2, 59)), '30/12 23:59');
    expect(formatarDataHora(DateTime.utc(2026, 12, 30, 21)), '30/12 18:00');
  });
  test('data com ano em São Paulo', () {
    expect(formatarData(DateTime.utc(2027, 3, 31, 23)), '31/03/2027');
    expect(formatarData(DateTime.utc(2027, 1, 1, 2, 59)), '31/12/2026');
  });

  test('PGX-455: plural com o número', () {
    expect(plural(1, 'jogo', 'jogos'), '1 jogo');
    expect(plural(0, 'jogo', 'jogos'), '0 jogos');
    expect(plural(3, 'marcação', 'marcações'), '3 marcações');
  });
}
