import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/tema.dart';
import '../estado/minha_conta.dart';
import 'texto_documento.dart';

/// Abre o texto vigente de um documento legal ([tipo] = `termos_uso` ou `politica_privacidade`).
Future<void> mostrarDocumento(BuildContext context, String tipo) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: CoresCotaCerta.papel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _FolhaDocumento(tipo),
    );

class _FolhaDocumento extends ConsumerWidget {
  const _FolhaDocumento(this.tipo);
  final String tipo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docs = ref.watch(documentosVigentesProvider);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .85,
      maxChildSize: .95,
      builder: (context, rolagem) => docs.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(e is ErroApp ? e.mensagem : mensagemDoCodigo('erro_inesperado')),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => ref.invalidate(documentosVigentesProvider),
                child: const Text('Tentar de novo'),
              ),
            ],
          ),
        ),
        data: (lista) {
          final doc = lista.where((d) => d.tipo == tipo).firstOrNull;
          return ListView(
            controller: rolagem,
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
            children: [
              if (doc == null)
                const Text('Documento indisponível. Tente mais tarde.')
              else ...[
                Semantics(
                  header: true,
                  child: Text(doc.titulo, style: Theme.of(context).textTheme.headlineSmall),
                ),
                const SizedBox(height: 4),
                Text('Versão ${doc.versao}',
                    style: const TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario)),
                const SizedBox(height: 16),
                TextoDocumento(doc.conteudo), // PGX-442
              ],
              const SizedBox(height: 16),
              TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Fechar')),
            ],
          );
        },
      ),
    );
  }
}
