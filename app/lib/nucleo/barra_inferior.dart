import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../funcionalidades/avisos/estado/avisos_providers.dart';
import 'tema.dart';

class DestinoBarra {
  final String rotulo;
  final IconData icone;
  final String rota;
  final int contador;
  const DestinoBarra({required this.rotulo, required this.icone, required this.rota, this.contador = 0});
}

/// Abas do app logado.
final destinosBarraProvider = Provider<List<DestinoBarra>>((ref) {
  final naoLidas = ref.watch(naoLidasProvider);
  return [
    const DestinoBarra(rotulo: 'Bolões', icone: Icons.confirmation_number_outlined, rota: '/inicio'),
    const DestinoBarra(rotulo: 'Bilhetes', icone: Icons.receipt_long_outlined, rota: '/bilhetes'),
    DestinoBarra(rotulo: 'Avisos', icone: Icons.notifications_outlined, rota: '/avisos', contador: naoLidas),
    const DestinoBarra(rotulo: 'Perfil', icone: Icons.person_outline, rota: '/perfil'),
  ];
});

/// Barra inferior do kit (cc-tabbar).
class BarraInferior extends StatelessWidget {
  const BarraInferior({super.key, required this.destinos, required this.rotaAtual});
  final List<DestinoBarra> destinos;
  final String rotaAtual;

  @override
  Widget build(BuildContext context) {
    final i = destinos.indexWhere((d) => rotaAtual == d.rota || rotaAtual.startsWith('${d.rota}/'));
    // PGX-439: fora da aba Bolões, o voltar do Android leva a Bolões em vez de fechar o app.
    return PopScope(
      canPop: i <= 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go(destinos.first.rota);
      },
      child: _barra(context, i),
    );
  }

  Widget _barra(BuildContext context, int i) {
    return NavigationBar(
      selectedIndex: i < 0 ? 0 : i,
      backgroundColor: CoresCotaCerta.papel,
      indicatorColor: const Color(0xFFE1F6EC),
      onDestinationSelected: (n) {
        if (n != i) context.go(destinos[n].rota);
      },
      destinations: [
        for (final d in destinos)
          NavigationDestination(
            icon: d.contador > 0 ? Badge.count(count: d.contador, child: Icon(d.icone)) : Icon(d.icone),
            label: d.rotulo,
          ),
      ],
    );
  }
}
