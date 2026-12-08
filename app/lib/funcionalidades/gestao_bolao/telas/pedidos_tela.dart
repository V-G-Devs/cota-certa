import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../../painel/estado/painel_providers.dart';
import '../dados/gestao_repositorio.dart';

final pedidosEntradaProvider = FutureProvider.autoDispose.family<List<PedidoEntrada>, String>(
  (ref, bolaoId) => ref.watch(gestaoRepositorioProvider).pedidos(bolaoId),
  retry: (_, _) => null,
);

String _mensagem(Object? e) => e is ErroApp ? e.mensagem : mensagemDoCodigo('erro_inesperado');

/// "Aprovar pedidos" (F05.12, D-13.7): só o organizador; vê nome, celular e quantidade (D-14.3).
class PedidosTela extends ConsumerStatefulWidget {
  const PedidosTela({super.key, required this.bolaoId});
  final String bolaoId;

  @override
  ConsumerState<PedidosTela> createState() => _PedidosTelaState();
}

class _PedidosTelaState extends ConsumerState<PedidosTela> {
  bool? _exige;
  final _decidindo = <String>{};
  String? _aviso;
  final _motivoRecusa = TextEditingController();

  @override
  void dispose() {
    _motivoRecusa.dispose();
    super.dispose();
  }

  Future<void> _alternar(bool v) async {
    final anterior = _exige;
    setState(() {
      _exige = v;
      _aviso = null;
    });
    // a tela pode fechar antes da resposta: o container vale depois do dispose, o ref não
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      await container.read(gestaoRepositorioProvider).configurarAprovacao(widget.bolaoId, v);
      container.invalidate(painelProvider(widget.bolaoId));
      // desligar aprova os pedidos abertos no servidor: a lista precisa recarregar
      container.invalidate(pedidosEntradaProvider(widget.bolaoId));
    } on ErroApp catch (e) {
      if (mounted) {
        setState(() {
          _exige = anterior;
          _aviso = e.mensagem;
        });
      }
    }
  }

  /// PGX-471: recusar não tem volta; pede confirmação e aceita um motivo opcional.
  Future<void> _recusar(PedidoEntrada p) async {
    final motivo = _motivoRecusa..clear();
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Recusar o pedido de ${p.nome}?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('A pessoa não entra no bolão. Não dá para desfazer depois.'),
            const SizedBox(height: 12),
            TextField(
              key: const Key('motivo-recusa'),
              controller: motivo,
              maxLength: 200,
              decoration: const InputDecoration(labelText: 'Motivo (opcional)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Voltar')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Recusar pedido')),
        ],
      ),
    );
    final texto = motivo.text;
    if (confirmado != true || !mounted) return;
    await _decidir(p, false, motivo: texto);
  }

  Future<void> _decidir(PedidoEntrada p, bool aprovar, {String? motivo}) async {
    setState(() {
      _decidindo.add(p.filaId);
      _aviso = null;
    });
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      await container.read(gestaoRepositorioProvider).decidir(p.filaId, aprovar: aprovar, motivo: motivo);
      container.invalidate(painelProvider(widget.bolaoId));
    } on ErroApp catch (e) {
      if (mounted) setState(() => _aviso = e.mensagem);
    } finally {
      if (mounted) setState(() => _decidindo.remove(p.filaId));
      container.invalidate(pedidosEntradaProvider(widget.bolaoId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final pedidos = ref.watch(pedidosEntradaProvider(widget.bolaoId));
    final exige = _exige ?? ref.watch(painelProvider(widget.bolaoId)).value?.exigeAprovacao ?? false;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Voltar',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/bolao/${widget.bolaoId}'),
        ),
        title: const Text('Aprovar pedidos', style: TextStyle(fontSize: 16)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            SwitchListTile(
              key: const Key('pedidos-exige'),
              contentPadding: EdgeInsets.zero,
              value: exige,
              onChanged: _alternar,
              title: const Text('Aprovar cada participante'),
              subtitle: const Text('Quem abrir o convite pede para entrar e você decide.'),
            ),
            if (_aviso != null) ...[
              FaixaAviso(_aviso!, tipo: TipoFaixa.erro),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 8),
            ...pedidos.when(
              loading: () => [const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))],
              error: (e, _) => [
                FaixaAviso(
                  _mensagem(e),
                  tipo: TipoFaixa.erro,
                  acao: TextButton(
                    onPressed: () => ref.invalidate(pedidosEntradaProvider(widget.bolaoId)),
                    child: const Text('Tentar novamente'),
                  ),
                ),
              ],
              data: (l) => l.isEmpty
                  ? [
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text('Nenhum pedido esperando.', textAlign: TextAlign.center, style: TextStyle(color: CoresCotaCerta.textoSecundario)),
                      ),
                    ]
                  : [for (final p in l) _cartao(p)],
            ),
          ],
        ),
      ),
    );
  }

  Widget _cartao(PedidoEntrada p) {
    final ocupado = _decidindo.contains(p.filaId);
    final cotas = p.quantidade == 1 ? '1 cota' : '${p.quantidade} cotas';
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(p.nome, style: const TextStyle(fontWeight: FontWeight.w700)),
            Text([if (p.telefone != null) formatarTelefoneBr(p.telefone!), cotas].join(' · ')),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: ocupado ? null : () => _recusar(p),
                  style: TextButton.styleFrom(minimumSize: const Size(88, 44)),
                  child: const Text('Recusar'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: ocupado ? null : () => _decidir(p, true),
                  style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
                  child: const Text('Aprovar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
