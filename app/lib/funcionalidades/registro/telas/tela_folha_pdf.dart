import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../dados/salvar_pdf.dart';
import '../estado/registro_providers.dart';
import 'abas_folha.dart';

class TelaFolhaPdf extends ConsumerWidget {
  const TelaFolhaPdf({super.key, required this.bolaoId});
  final String bolaoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => PaginaFolha(
    bolaoId: bolaoId,
    aba: AbaFolha.pdf,
    conteudo: (_) => [_BaixarFolha(bolaoId: bolaoId)],
  );
}

class _BaixarFolha extends ConsumerStatefulWidget {
  const _BaixarFolha({required this.bolaoId});
  final String bolaoId;

  @override
  ConsumerState<_BaixarFolha> createState() => _BaixarFolhaState();
}

class _BaixarFolhaState extends ConsumerState<_BaixarFolha> {
  bool _baixando = false;
  String? _erro;

  Future<void> _baixar() async {
    setState(() {
      _baixando = true;
      _erro = null;
    });
    try {
      final arquivo = await ref
          .read(registroRepositorioProvider)
          .baixarPdf(widget.bolaoId);
      if (mounted) salvarFolhaPdf(arquivo);
    } catch (erro) {
      if (mounted) {
        setState(
          () => _erro = erro is ErroApp
              ? erro.mensagem
              : 'Não foi possível baixar o PDF.',
        );
      }
    } finally {
      if (mounted) setState(() => _baixando = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'PDF para levar à lotérica',
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: 10),
      const Text('Baixe antes de sair de casa. O arquivo abre sem internet.'),
      const SizedBox(height: 14),
      if (_erro case final erro?) FaixaAviso(erro, tipo: TipoFaixa.erro),
      FilledButton.icon(
        onPressed: _baixando ? null : _baixar,
        icon: const Icon(Icons.download),
        label: Text(
          _baixando
              ? 'Baixando…'
              : _erro == null
              ? 'Baixar PDF'
              : 'Tentar de novo',
        ),
      ),
      TextButton(
        onPressed: () =>
            context.go('/bolao/${widget.bolaoId}/registro/volante'),
        child: const Text('Voltar ao volante'),
      ),
    ],
  );
}
