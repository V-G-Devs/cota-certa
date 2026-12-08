import 'package:material_ui/material_ui.dart';

import '../../../nucleo/tema.dart';

/// Guia T47 — orientações para prêmio acima do limite de resgate em lotérica.
class GuiaPremioAlto extends StatelessWidget {
  const GuiaPremioAlto({super.key, required this.resgateAte});

  final String? resgateAte;

  String _formatarDataIso(String? iso) {
    if (iso == null || iso.isEmpty) return '90 dias após o sorteio';
    final partes = iso.split('-');
    if (partes.length == 3) {
      return '${partes[2]}/${partes[1]}/${partes[0]}';
    }
    return iso;
  }

  @override
  Widget build(BuildContext context) {
    final prazo = _formatarDataIso(resgateAte);
    // PGX-424: fundo sólido e sem sombra; o translúcido sobre a sombra ficava sujo.
    return Card(
      color: const Color(0xFFFFF8E6),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: CoresCotaCerta.ouro),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Guia para prêmio alto',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: CoresCotaCerta.tinta,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              '1. Guarde o bilhete original em local seguro e assine o verso.',
            ),
            const SizedBox(height: 4),
            const Text(
              '2. O resgate desse valor é feito em agência da Caixa, não na lotérica.',
            ),
            const SizedBox(height: 4),
            Text('3. Prazo máximo de resgate: $prazo (90 dias do sorteio).'),
            const SizedBox(height: 4),
            const Text(
              '4. Consulte um contador antes de distribuir valores altos ao grupo.',
            ),
          ],
        ),
      ),
    );
  }
}
