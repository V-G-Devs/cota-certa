import 'package:idb_shim/idb_shim.dart';

import 'idb_fabrica.dart';
import 'modelos.dart';

abstract class ArmazenamentoBinarioLocal {
  Future<void> gravar(FotoPendente f);
  Future<List<FotoPendente>> listar(String bolaoId);
  Future<void> apagar(String id);
}

class ArmazenamentoMemoria implements ArmazenamentoBinarioLocal {
  final Map<String, FotoPendente> _itens = {};

  @override
  Future<void> gravar(FotoPendente f) async {
    _itens[f.id] = f;
  }

  @override
  Future<List<FotoPendente>> listar(String bolaoId) async {
    final lista = _itens.values.where((f) => f.bolaoId == bolaoId).toList()
      ..sort((a, b) => a.criadaEm.compareTo(b.criadaEm));
    return lista;
  }

  @override
  Future<void> apagar(String id) async {
    _itens.remove(id);
  }
}

/// Armazenamento em IndexedDB (`cota_certa` / `fotos_pendentes`) para manter fotos na aba aberta (D-13.9).
class ArmazenamentoIndexedDb implements ArmazenamentoBinarioLocal {
  ArmazenamentoIndexedDb({IdbFactory? factory}) : _factory = factory ?? obterIdbFactory();

  static const _nomeBanco = 'cota_certa';
  static const _store = 'fotos_pendentes';
  static const _versao = 1;

  final IdbFactory _factory;
  Database? _db;

  Future<Database> _abrir() async {
    if (_db != null) return _db!;
    _db = await _factory.open(
      _nomeBanco,
      version: _versao,
      onUpgradeNeeded: (event) {
        final db = event.database;
        if (!db.objectStoreNames.contains(_store)) {
          db.createObjectStore(_store, keyPath: 'id');
        }
      },
    );
    return _db!;
  }

  @override
  Future<void> gravar(FotoPendente f) async {
    final db = await _abrir();
    final tx = db.transaction(_store, idbModeReadWrite);
    await tx.objectStore(_store).put(f.toMap());
    await tx.completed;
  }

  @override
  Future<List<FotoPendente>> listar(String bolaoId) async {
    final db = await _abrir();
    final tx = db.transaction(_store, idbModeReadOnly);
    final bruto = await tx.objectStore(_store).getAll();
    await tx.completed;
    final lista = <FotoPendente>[];
    for (final item in bruto) {
      if (item is Map) {
        final foto = FotoPendente.fromMap(item);
        if (foto.bolaoId == bolaoId) lista.add(foto);
      }
    }
    lista.sort((a, b) => a.criadaEm.compareTo(b.criadaEm));
    return lista;
  }

  @override
  Future<void> apagar(String id) async {
    final db = await _abrir();
    final tx = db.transaction(_store, idbModeReadWrite);
    await tx.objectStore(_store).delete(id);
    await tx.completed;
  }
}

/// Fila local de envio de fotos dos bilhetes (roda apenas com a aba aberta, D-13.9).
class FilaFotosLocal {
  const FilaFotosLocal(this._armazenamento);

  final ArmazenamentoBinarioLocal _armazenamento;

  Future<void> enfileirar(FotoPendente f) => _armazenamento.gravar(f);

  Future<List<FotoPendente>> pendentes(String bolaoId) => _armazenamento.listar(bolaoId);

  Future<void> concluir(String id) => _armazenamento.apagar(id);
}
