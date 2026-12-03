import 'dart:typed_data';

import 'package:cota_certa/funcionalidades/fotos/dados/fila_fotos_local.dart';
import 'package:cota_certa/funcionalidades/fotos/dados/modelos.dart';
import 'package:flutter_test/flutter_test.dart';

FotoPendente _foto(String id, {String bolaoId = 'bolao-1'}) => FotoPendente(
  id: id,
  bolaoId: bolaoId,
  bytes: Uint8List.fromList([1, 2, 3, 4]),
  mime: 'image/jpeg',
  sha256: 'a' * 64,
  jogoIds: const ['j1'],
  origem: 'galeria',
  area: const AreaCodigo(x: 0.1, y: 0.2, largura: 0.5, altura: 0.2),
  criadaEm: DateTime.utc(2026, 12, 31, 12, 0),
);

void main() {
  test('enfileirar 2 e listar devolve 2; concluir remove 1', () async {
    final fila = FilaFotosLocal(ArmazenamentoMemoria());
    await fila.enfileirar(_foto('f1'));
    await fila.enfileirar(_foto('f2'));
    await fila.enfileirar(_foto('f3', bolaoId: 'bolao-2'));

    final lista1 = await fila.pendentes('bolao-1');
    expect(lista1.map((f) => f.id).toList(), ['f1', 'f2']);

    await fila.concluir('f1');
    final lista2 = await fila.pendentes('bolao-1');
    expect(lista2.map((f) => f.id).toList(), ['f2']);
  });

  test('ArmazenamentoIndexedDb persiste e remove fotos pendentes', () async {
    final storage = ArmazenamentoIndexedDb();
    final fila = FilaFotosLocal(storage);
    await fila.enfileirar(_foto('idb-1', bolaoId: 'bolao-idb'));
    await fila.enfileirar(_foto('idb-2', bolaoId: 'bolao-idb'));

    final lista = await fila.pendentes('bolao-idb');
    expect(lista.length, 2);
    expect(lista.first.bytes, Uint8List.fromList([1, 2, 3, 4]));

    await fila.concluir('idb-1');
    final depois = await fila.pendentes('bolao-idb');
    expect(depois.map((f) => f.id).toList(), ['idb-2']);
  });
}
