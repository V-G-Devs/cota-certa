import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'modelos.dart';

abstract class ArmazenamentoLocal {
  Future<String?> ler(String chave);
  Future<void> gravar(String chave, String valor);
}

class ArmazenamentoPreferencias implements ArmazenamentoLocal {
  ArmazenamentoPreferencias(this._conta);

  final String _conta;
  final _preferencias = SharedPreferencesAsync();

  @override
  Future<String?> ler(String chave) =>
      _preferencias.getString('registro:$_conta:$chave');

  @override
  Future<void> gravar(String chave, String valor) =>
      _preferencias.setString('registro:$_conta:$chave', valor);
}

class FolhaCacheLocal {
  const FolhaCacheLocal(this._armazenamento);

  final ArmazenamentoLocal _armazenamento;

  Future<void> guardar(FolhaRegistro f) =>
      _armazenamento.gravar('folha:${f.bolaoId}', jsonEncode(f.emJson()));

  Future<void> limpar(String bolaoId) =>
      _armazenamento.gravar('folha:$bolaoId', '');

  Future<FolhaRegistro?> ler(String bolaoId) async {
    final valor = await _armazenamento.ler('folha:$bolaoId');
    if (valor == null || valor.isEmpty) return null;
    try {
      return FolhaRegistro.deJson(jsonDecode(valor) as Map<String, dynamic>);
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }
}
