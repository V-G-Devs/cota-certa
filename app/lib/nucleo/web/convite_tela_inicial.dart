import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../tema.dart';
import 'instalacao_web.dart';

const textoTelaInicialIphone =
    'Toque em Compartilhar e depois em Adicionar à Tela de Início. Assim os avisos do bolão chegam no seu iPhone.';

/// Convite para pôr o app na tela inicial (D-13.6, D-04). Não aparece se já instalado, dispensado ou
/// sem como instalar. Reaproveitado pela F14 em X01.
class ConviteTelaInicial extends ConsumerStatefulWidget {
  const ConviteTelaInicial({super.key});

  @override
  ConsumerState<ConviteTelaInicial> createState() => _ConviteTelaInicialState();
}

class _ConviteTelaInicialState extends ConsumerState<ConviteTelaInicial> {
  bool _fechado = false;

  @override
  Widget build(BuildContext context) {
    final i = ref.watch(instalacaoWebProvider);
    if (_fechado || i.jaInstalado || i.dispensado || !(i.ehIosSafari || i.temPromptNativo)) {
      return const SizedBox.shrink();
    }
    return Card(
      color: CoresCotaCerta.papel,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Receba os avisos do bolão', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            const SizedBox(height: 6),
            if (i.ehIosSafari)
              const Text(textoTelaInicialIphone)
            else
              FilledButton.icon(
                onPressed: () async {
                  final aceitou = await i.pedirInstalacao();
                  if (aceitou && mounted) setState(() => _fechado = true);
                },
                icon: const Icon(Icons.add_to_home_screen, size: 18),
                label: const Text('Adicionar à tela inicial'),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () {
                  i.dispensar();
                  setState(() => _fechado = true);
                },
                child: const Text('Agora não'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
