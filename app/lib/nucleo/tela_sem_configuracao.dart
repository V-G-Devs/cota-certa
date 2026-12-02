import 'package:material_ui/material_ui.dart';

/// Mostrada quando o build não recebeu SUPABASE_URL ou SUPABASE_ANON_KEY,
/// para nunca abrir uma tela branca.
class TelaSemConfiguracao extends StatelessWidget {
  const TelaSemConfiguracao({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Configuração ausente', style: TextStyle(fontSize: 22)),
                SizedBox(height: 12),
                Text(
                  'Gere o app com --dart-define=SUPABASE_URL=... '
                  'e --dart-define=SUPABASE_ANON_KEY=...',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
