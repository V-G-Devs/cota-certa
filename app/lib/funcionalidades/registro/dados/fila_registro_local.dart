import 'dart:convert';

import 'folha_cache_local.dart';
import 'modelos.dart';

class FilaRegistroLocal {
  FilaRegistroLocal(this._armazenamento);

  static const _chaveFila = 'fila';
  final ArmazenamentoLocal _armazenamento;
  Future<void> _gravacao = Future.value();

  Future<List<MarcacaoPendente>> _ler() async {
    final json = await _armazenamento.ler(_chaveFila);
    if (json == null) return [];
    return (jsonDecode(json) as List)
        .map(
          (item) =>
              MarcacaoPendente.deJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
  }

  Future<void> _alterar(void Function(List<MarcacaoPendente>) alterar) {
    Future<void> gravar() async {
      final fila = await _ler();
      alterar(fila);
      await _armazenamento.gravar(
        _chaveFila,
        jsonEncode(fila.map((m) => m.emJson()).toList()),
      );
    }

    final anterior = _gravacao;
    final gravacao = anterior.then(
      (_) => gravar(),
      onError: (Object _) => gravar(),
    );
    _gravacao = gravacao;
    return gravacao;
  }

  Future<void> enfileirar(MarcacaoPendente m) => _alterar((fila) {
    if (!fila.any((item) => item.chave == m.chave)) fila.add(m);
  });

  Future<List<MarcacaoPendente>> pendentes(String bolaoId) async {
    await _gravacao;
    return (await _ler()).where((m) => m.bolaoId == bolaoId).toList();
  }

  Future<void> remover(String chave) =>
      _alterar((fila) => fila.removeWhere((m) => m.chave == chave));
}
