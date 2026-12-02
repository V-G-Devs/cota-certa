import 'dart:convert';
import 'dart:io';

/// Lê um vetor de ouro compartilhado com o domínio TS.
///
/// Os vetores ficam na raiz do repositório (`vetores/*.json`), fora do pacote do app, para que
/// Deno e Dart leiam exatamente o mesmo arquivo. `flutter test` roda com o diretório atual em
/// `app/`, então o caminho é `../vetores/<nome>.json`. Só os testes leem esses arquivos (dart:io);
/// o app não empacota os vetores.
Map<String, dynamic> lerVetor(String nome) {
  final arquivo = File('../vetores/$nome.json');
  if (!arquivo.existsSync()) {
    throw StateError('Vetor ${arquivo.absolute.path} não encontrado: rode flutter test em app/.');
  }
  return jsonDecode(arquivo.readAsStringSync()) as Map<String, dynamic>;
}
