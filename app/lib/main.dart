import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'inicializacao.dart';

// Só URL e chave pública, por --dart-define (D-11). Nunca service_role ou outro segredo.
const _url = String.fromEnvironment('SUPABASE_URL');
const _chavePublica = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();
  runApp(
    await montarApp(
      url: _url,
      chave: _chavePublica,
      inicializar: (url, chave) => Supabase.initialize(url: url, publishableKey: chave),
    ),
  );
}
