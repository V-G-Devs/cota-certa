import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../../../nucleo/whatsapp.dart';
import '../dados/modelos.dart';

/// Alerta de troca da chave Pix com as opções antifraude (D06). PGX-469: o mesmo bloco aparece
/// na tela D06 e dentro do Pix (D01), que é o caminho mais usado depois de uma troca.
class AlertaTrocaChave extends ConsumerWidget {
  const AlertaTrocaChave({
    super.key,
    required this.bolaoId,
    required this.pix,
    required this.aviso,
    required this.enviando,
    required this.onTudoCerto,
    this.erro,
  });

  final String bolaoId;
  final PixCota pix;
  final AvisoChavePendente aviso;
  final bool enviando;
  final VoidCallback onTudoCerto;
  final String? erro;

  static const avisoRecebedor = 'Confira no seu banco se o nome do recebedor é este antes de confirmar';

  Future<void> _confirmarNoWhatsApp(BuildContext context, WidgetRef ref) async {
    final texto =
        'Oi, recebi no Cota Certa o aviso de que a chave Pix do bolão mudou para '
        '${aviso.mascaraNova}. Foi você mesmo quem trocou?';
    var abriu = false;
    try {
      abriu = await ref.read(abrirLinkExternoProvider)(linkWhatsApp(texto));
    } catch (_) {
      abriu = false;
    }
    if (!abriu && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível abrir o WhatsApp.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('A chave Pix mudou', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text(
            'Troca registrada em ${formatarDataHora(aviso.alteradaEm)}',
            style: const TextStyle(color: CoresCotaCerta.textoSecundario),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Antes: ${aviso.mascaraAnterior}'),
                  const SizedBox(height: 8),
                  Text('Agora: ${aviso.mascaraNova}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  Text('Recebedor: ${pix.nomeRecebedor}', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 8),
                  const Text(avisoRecebedor),
                ],
              ),
            ),
          ),
          if (erro != null) ...[
            const SizedBox(height: 12),
            Text(erro!, style: const TextStyle(color: CoresCotaCerta.vermelho)),
          ],
          const SizedBox(height: 20),
          OutlinedButton(
            onPressed: () => _confirmarNoWhatsApp(context, ref),
            child: const Text('Confirmar com o organizador no WhatsApp'),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: enviando ? null : onTudoCerto,
            child: Text(enviando ? 'Confirmando...' : 'Está tudo certo'),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => context.push('/bolao/$bolaoId/denuncia?tipo=denuncia_troca_pix'),
            child: const Text('Algo estranho? Denunciar'),
          ),
        ],
      ),
    );
  }
}
