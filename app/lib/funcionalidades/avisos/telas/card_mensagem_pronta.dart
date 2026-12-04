import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../nucleo/tema.dart';
import '../../../nucleo/whatsapp.dart';

Future<bool> _abrirPadrao(Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication);
Future<void> _copiarPadrao(String texto) => Clipboard.setData(ClipboardData(text: texto));

/// Cartão com mensagem pronta de WhatsApp para o organizador avisar o grupo (D-04, F14.10).
class CardMensagemPronta extends StatelessWidget {
  const CardMensagemPronta({
    super.key,
    required this.texto,
    this.abrirUrl,
    this.copiarTexto,
  });

  final String texto;
  final Future<bool> Function(Uri uri)? abrirUrl;
  final Future<void> Function(String texto)? copiarTexto;

  Future<void> _enviarWhatsApp() async {
    final abrir = abrirUrl ?? _abrirPadrao;
    final uri = linkWhatsApp(texto);
    var abriu = false;
    try {
      abriu = await abrir(uri);
    } catch (_) {
      abriu = false;
    }
    if (!abriu) {
      await (copiarTexto ?? _copiarPadrao)(texto);
    }
  }

  Future<void> _copiar(BuildContext context) async {
    await (copiarTexto ?? _copiarPadrao)(texto);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Texto copiado')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    color: CoresCotaCerta.papel,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Mensagem pronta para o grupo',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: CoresCotaCerta.nuvem,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: CoresCotaCerta.linha),
            ),
            child: SelectableText(texto),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _enviarWhatsApp,
            icon: const Icon(Icons.send, size: 18),
            label: const Text('Enviar no WhatsApp'),
          ),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: () => _copiar(context),
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('Copiar texto'),
          ),
        ],
      ),
    ),
  );
}
