import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'nucleo/tela_sem_configuracao.dart';

// Só URL e chave pública, por --dart-define (D-11). Nunca service_role ou outro segredo.
const _url = String.fromEnvironment('SUPABASE_URL');
const _chavePublica = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  usePathUrlStrategy();
  if (_url.isEmpty || _chavePublica.isEmpty) {
    runApp(const MaterialApp(home: TelaSemConfiguracao()));
    return;
  }
  await Supabase.initialize(url: _url, publishableKey: _chavePublica);
  runApp(const ProviderScope(child: AppCotaCerta()));
}
