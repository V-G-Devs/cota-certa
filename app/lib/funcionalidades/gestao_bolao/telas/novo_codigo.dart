import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/erros.dart';
import '../../painel/estado/painel_providers.dart';
import '../dados/gestao_repositorio.dart';

/// "Novo código de convite" (F05.6): confirma, troca o código e avisa o novo. O link antigo para de
/// funcionar; quem já reservou continua (L-22).
Future<void> confirmarNovoCodigo(BuildContext context, WidgetRef ref, String bolaoId) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Gerar um código novo?'),
      content: const Text('O link antigo para de funcionar. Quem já reservou continua no bolão.'),
      actions: [
        TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('Gerar código novo')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final mensageiro = ScaffoldMessenger.of(context);
  // o painel pode fechar antes da resposta: o container vale depois do dispose, o ref não
  final container = ProviderScope.containerOf(context, listen: false);
  try {
    final codigo = await container.read(gestaoRepositorioProvider).novoCodigo(bolaoId);
    container.invalidate(painelProvider(bolaoId));
    mensageiro.showSnackBar(SnackBar(content: Text('Código novo: $codigo')));
  } on ErroApp catch (e) {
    mensageiro.showSnackBar(SnackBar(content: Text(e.mensagem)));
  }
}
