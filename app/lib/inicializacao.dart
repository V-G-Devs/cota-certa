import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'nucleo/erros.dart';
import 'nucleo/tela_sem_configuracao.dart';

/// Decide a raiz do app. Sem configuração, ou se o Supabase não iniciar
/// (URL malformada no build), mostra [TelaSemConfiguracao] em vez de tela branca.
Future<Widget> montarApp({
  required String url,
  required String chave,
  required Future<void> Function(String url, String chave) inicializar,
}) async {
  const semConfiguracao = MaterialApp(home: TelaSemConfiguracao());
  if (url.isEmpty || chave.isEmpty) return semConfiguracao;
  try {
    await inicializar(url, chave);
  } catch (_) {
    return semConfiguracao;
  }
  return const ProviderScope(retry: politicaDeRetry, child: AppCotaCerta());
}
