import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/tema.dart';
import '../../convite/textos_convite.dart';
import '../../painel/estado/painel_providers.dart';
import '../dados/gestao_repositorio.dart';

/// "Co-organizador" (F05.12, D-13.7): um por bolão. Mostra o atual com Remover, ou convida pelo
/// WhatsApp com um link de 7 dias.
class CoorganizadorTela extends ConsumerStatefulWidget {
  const CoorganizadorTela({super.key, required this.bolaoId});
  final String bolaoId;

  @override
  ConsumerState<CoorganizadorTela> createState() => _CoorganizadorTelaState();
}

class _CoorganizadorTelaState extends ConsumerState<CoorganizadorTela> {
  bool _ocupado = false;
  String? _aviso;
  String? _enviado;

  Future<void> _convidar(PainelBolao p) async {
    setState(() {
      _ocupado = true;
      _aviso = null;
    });
    try {
      final compartilhar = ref.read(compartilharWhatsAppProvider);
      final r = await ref.read(gestaoRepositorioProvider).convidarCoorganizador(widget.bolaoId);
      if (!mounted) return; // saiu da tela: não abre o WhatsApp do nada (o link vence em 7 dias)
      await compartilhar(
        textoConviteCoorganizador(nomeBolao: p.nome, link: linkCoorganizacao(r.token)),
      );
      if (mounted) setState(() => _enviado = 'Convite enviado. O link vale 7 dias.');
    } on ErroApp catch (e) {
      if (mounted) setState(() => _aviso = e.mensagem);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _remover(String nome) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Remover $nome?'),
        content: const Text('Essa pessoa deixa de ver o painel deste bolão.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('Remover')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _ocupado = true;
      _aviso = null;
    });
    // a tela pode fechar antes da resposta: o container vale depois do dispose, o ref não
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      await container.read(gestaoRepositorioProvider).removerCoorganizador(widget.bolaoId);
      container.invalidate(painelProvider(widget.bolaoId));
    } on ErroApp catch (e) {
      if (mounted) setState(() => _aviso = e.mensagem);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final painel = ref.watch(painelProvider(widget.bolaoId));
    final p = painel.value;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Voltar',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/bolao/${widget.bolaoId}'),
        ),
        title: const Text('Co-organizador', style: TextStyle(fontSize: 16)),
      ),
      body: SafeArea(
        child: p != null
            ? _conteudo(p)
            : painel.hasError
            ? Padding(
                padding: const EdgeInsets.all(20),
                child: FaixaAviso(
                  painel.error is ErroApp ? (painel.error! as ErroApp).mensagem : mensagemDoCodigo('erro_inesperado'),
                  tipo: TipoFaixa.erro,
                  acao: TextButton(
                    onPressed: () => ref.invalidate(painelProvider(widget.bolaoId)),
                    child: const Text('Tentar novamente'),
                  ),
                ),
              )
            : const Center(child: CircularProgressIndicator()),
      ),
    );
  }

  Widget _conteudo(PainelBolao p) {
    final atual = p.coorganizadorNomeCurto;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        const Text('Pode: fotografar os bilhetes e ajudar no registro dos jogos.'),
        const SizedBox(height: 6),
        const Text(
          'Não pode: ver celulares, aprovar pedidos, confirmar pagamentos nem mudar o bolão.',
          style: TextStyle(color: CoresCotaCerta.textoSecundario),
        ),
        const SizedBox(height: 16),
        if (_aviso != null) ...[
          FaixaAviso(_aviso!, tipo: TipoFaixa.erro),
          const SizedBox(height: 8),
        ],
        if (atual != null)
          Card(
            child: ListTile(
              title: Text(atual),
              subtitle: const Text('Co-organizador deste bolão'),
              trailing: TextButton(onPressed: _ocupado ? null : () => _remover(atual), child: const Text('Remover')),
            ),
          )
        else ...[
          if (_enviado != null) ...[
            FaixaAviso(_enviado!),
            const SizedBox(height: 8),
          ],
          FilledButton.icon(
            onPressed: _ocupado ? null : () => _convidar(p),
            icon: const Icon(Icons.send, size: 18),
            label: const Text('Convidar pelo WhatsApp'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          ),
        ],
      ],
    );
  }
}
