import 'package:material_ui/material_ui.dart';

import '../../../nucleo/tema.dart';

/// A01 mínima (placeholder). A F03 troca o corpo desta tela e mantém a rota `/`.
class TelaAbertura extends StatelessWidget {
  const TelaAbertura({super.key});

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: CoresCotaCerta.tinta,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Cota Certa',
                  style: textos.displaySmall?.copyWith(color: CoresCotaCerta.papel),
                ),
                const SizedBox(height: 12),
                Text(
                  'Bolão entre amigos, tudo certinho.',
                  textAlign: TextAlign.center,
                  style: textos.bodyLarge?.copyWith(color: CoresCotaCerta.nuvem),
                ),
                const SizedBox(height: 32),
                Text(
                  'Mega da Virada 2026',
                  style: textos.titleMedium?.copyWith(color: CoresCotaCerta.ouro),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
