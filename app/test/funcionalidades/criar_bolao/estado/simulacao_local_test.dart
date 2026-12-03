import 'package:cota_certa/funcionalidades/criar_bolao/estado/simulacao_local.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('R\$ 25 x 40 cotas compra 166 jogos e sobra R\$ 4', () {
    final s = simularSo6(cotaCt: 2500, totalCotas: 40, precoBaseCt: 600);
    expect([s.arrecadacaoCt, s.jogos, s.custoCt, s.sobraCt], [100000, 166, 99600, 400]);
    expect(s.suficiente, isTrue);
  });
  test('R\$ 1,00 x 5 não compra nenhum jogo', () {
    final s = simularSo6(cotaCt: 100, totalCotas: 5, precoBaseCt: 600);
    expect(s.suficiente, isFalse);
    expect([s.jogos, s.sobraCt], [0, 500]);
  });
  test('arrecadação exata de um jogo é suficiente', () {
    expect(simularSo6(cotaCt: 600, totalCotas: 1, precoBaseCt: 600).jogos, 1);
  });
  test('aba Pelos jogos: 166 jogos em 40 cotas pede R\$ 24,90 por cota', () {
    expect(cotaParaJogos(jogos: 166, totalCotas: 40, precoBaseCt: 600), 2490);
  });
  test('Pelos jogos arredonda a cota para cima', () {
    // 10 jogos = 6.000 em 7 cotas = 857,14… → 858 por cota
    expect(cotaParaJogos(jogos: 10, totalCotas: 7, precoBaseCt: 600), 858);
    expect(simularSo6(cotaCt: 858, totalCotas: 7, precoBaseCt: 600).jogos, 10);
  });
}
