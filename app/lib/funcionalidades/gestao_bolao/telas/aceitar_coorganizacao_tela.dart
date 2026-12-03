import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../dados/gestao_repositorio.dart';

/// Aceite do convite de co-organização (`/co-organizador/:token`, exige login). Aceitar → painel.
class AceitarCoorganizacaoTela extends ConsumerStatefulWidget {
  const AceitarCoorganizacaoTela({super.key, required this.token});
  final String token;

  @override
  ConsumerState<AceitarCoorganizacaoTela> createState() => _AceitarCoorganizacaoTelaState();
}

class _AceitarCoorganizacaoTelaState extends ConsumerState<AceitarCoorganizacaoTela> {
  bool _enviando = false;
  String? _aviso;

  Future<void> _aceitar() async {
    setState(() {
      _enviando = true;
      _aviso = null;
    });
    try {
      final bolaoId = await ref.read(gestaoRepositorioProvider).aceitarCoorganizacao(widget.token);
      if (mounted) context.go('/bolao/$bolaoId');
    } on ErroApp catch (e) {
      if (mounted) setState(() => _aviso = e.mensagem);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cota Certa', style: TextStyle(fontSize: 16))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            const TituloTela('Convite para co-organizar'),
            const SizedBox(height: 12),
            const Text('Você vai poder fotografar os bilhetes e ajudar no registro dos jogos.'),
            const SizedBox(height: 6),
            const Text('Não vai ver celulares, aprovar pedidos, confirmar pagamentos nem mudar o bolão.'),
            const SizedBox(height: 16),
            if (_aviso != null) ...[
              FaixaAviso(_aviso!, tipo: TipoFaixa.erro),
              const SizedBox(height: 8),
            ],
            FilledButton(
              onPressed: _enviando ? null : _aceitar,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: const Text('Aceitar'),
            ),
          ],
        ),
      ),
    );
  }
}
