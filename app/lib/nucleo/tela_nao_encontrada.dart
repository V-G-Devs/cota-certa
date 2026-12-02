import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class TelaNaoEncontrada extends StatelessWidget {
  const TelaNaoEncontrada({super.key});

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Página não encontrada', style: textos.headlineMedium),
                const SizedBox(height: 8),
                Text('O link pode estar errado ou ter expirado.', style: textos.bodyMedium),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () => context.go('/'),
                  child: const Text('Voltar ao início'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
