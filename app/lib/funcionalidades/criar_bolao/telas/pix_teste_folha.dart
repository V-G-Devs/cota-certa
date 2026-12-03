import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../nucleo/tema.dart';
import '../dados/modelos.dart';

/// Folha do Pix de teste (D-14.7, D-13.28): QR e copia e cola de R$ 0,01 para a própria chave.
class PixTesteFolha extends StatelessWidget {
  const PixTesteFolha({super.key, required this.pix});
  final PixTeste pix;

  static Future<void> mostrar(BuildContext context, PixTeste pix) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => PixTesteFolha(pix: pix),
      );

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: const Text(
                  'Pix de teste de R\$ 0,01',
                  style: TextStyle(fontFamily: 'ClashDisplay', fontWeight: FontWeight.w600, fontSize: 22),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Pague R\$ 0,01 para você mesmo e confira no seu banco se o nome do recebedor é ${pix.nomeRecebedor}.',
              ),
              const SizedBox(height: 4),
              Text('Chave: ${pix.mascara}', style: const TextStyle(color: CoresCotaCerta.textoSecundario)),
              const SizedBox(height: 16),
              Center(
                child: Semantics(
                  label: 'QR Code do Pix de teste',
                  image: true,
                  child: Container(
                    color: CoresCotaCerta.papel,
                    padding: const EdgeInsets.all(8),
                    child: QrImageView(data: pix.copiaECola, size: 200),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text('Pix copia e cola', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              SelectableText(pix.copiaECola, style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('pix-teste-copiar'),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: pix.copiaECola));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copiado')));
                  }
                },
                icon: const Icon(Icons.copy, size: 18),
                label: const Text('Copiar'),
              ),
            ],
          ),
        ),
      );
}
