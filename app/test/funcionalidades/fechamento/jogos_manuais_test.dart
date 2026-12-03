import 'package:cota_certa/funcionalidades/fechamento/dados/fechamento_repositorio.dart';
import 'package:cota_certa/funcionalidades/fechamento/dados/modelos.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Fechamento lê o modo e os jogos manuais do organizador', () {
    final f = Fechamento.fromJson({
      'estado': 'fechado',
      'fase': 'revisao',
      'fecha_em': '2026-12-30T21:00:00Z',
      'conciliacao_ate': '2026-12-30T23:00:00Z',
      'selo_limite_em': '2026-12-31T01:00:00Z',
      'formato': 'so6',
      'modo_numeros': 'manual',
      'pendentes_confirmacao': 0,
      'jogos_manuais': [
        [1, 2, 3, 4, 5, 6],
      ],
    });
    expect(f.modoNumeros, 'manual');
    expect(f.jogosManuais, [
      [1, 2, 3, 4, 5, 6],
    ]);
  });

  test('salvarJogosManuais chama salvar_jogos_manuais com os jogos', () async {
    String? nome;
    Map<String, dynamic>? params;
    final repo = FechamentoRepositorio((n, p) async {
      nome = n;
      params = p;
      return <String, dynamic>{};
    });
    await repo.salvarJogosManuais('b1', const [
      [1, 2, 3, 4, 5, 6],
    ]);
    expect(nome, 'salvar_jogos_manuais');
    expect(params, {
      'p_bolao_id': 'b1',
      'p_jogos': [
        [1, 2, 3, 4, 5, 6],
      ],
    });
  });
}
