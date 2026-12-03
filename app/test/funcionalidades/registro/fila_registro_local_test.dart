import 'package:cota_certa/funcionalidades/registro/dados/fila_registro_local.dart';
import 'package:cota_certa/funcionalidades/registro/dados/modelos.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio.dart';

void main() {
  test('guarda e relê na ordem e remove só a chave confirmada', () async {
    final memoria = MemoriaRegistro();
    final fila = FilaRegistroLocal(memoria);
    final primeira = MarcacaoPendente(
      bolaoId: 'bolao',
      jogoId: 'jogo5',
      volante: 2,
      chave: 'marca-01',
      criadaEm: DateTime.utc(2026, 12, 31),
    );
    final segunda = MarcacaoPendente(
      bolaoId: 'bolao',
      jogoId: 'jogo6',
      volante: 2,
      chave: 'marca-02',
      criadaEm: DateTime.utc(2026, 12, 31, 1),
    );
    await Future.wait([fila.enfileirar(primeira), fila.enfileirar(segunda)]);
    final reaberta = FilaRegistroLocal(memoria);
    expect((await reaberta.pendentes('bolao')).map((item) => item.chave), [
      'marca-01',
      'marca-02',
    ]);
    expect(await reaberta.pendentes('outro'), isEmpty);
    await reaberta.remover('marca-01');
    expect((await fila.pendentes('bolao')).single.jogoId, 'jogo6');
  });
}
