import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'tema.dart';

class DestinoBarra {
  final String rotulo;
  final IconData icone;
  final String rota;
  const DestinoBarra({required this.rotulo, required this.icone, required this.rota});
}

/// Abas do app logado. F13 e F14 acrescentam Bilhetes e Avisos.
final destinosBarraProvider = Provider<List<DestinoBarra>>(
  (ref) => const [
    DestinoBarra(rotulo: 'Bolões', icone: Icons.confirmation_number_outlined, rota: '/inicio'),
    DestinoBarra(rotulo: 'Perfil', icone: Icons.person_outline, rota: '/perfil'),
  ],
);

/// Barra inferior do kit (cc-tabbar).
class BarraInferior extends StatelessWidget {
  const BarraInferior({super.key, required this.destinos, required this.rotaAtual});
  final List<DestinoBarra> destinos;
  final String rotaAtual;

  @override
  Widget build(BuildContext context) {
    final i = destinos.indexWhere((d) => rotaAtual == d.rota || rotaAtual.startsWith('${d.rota}/'));
    return NavigationBar(
      selectedIndex: i < 0 ? 0 : i,
      backgroundColor: CoresCotaCerta.papel,
      indicatorColor: const Color(0xFFE1F6EC),
      onDestinationSelected: (n) {
        if (n != i) context.go(destinos[n].rota);
      },
      destinations: [
        for (final d in destinos)
          NavigationDestination(icon: Icon(d.icone), label: d.rotulo),
      ],
    );
  }
}
