import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/idempotencia.dart';
import '../../../nucleo/tema.dart';
import '../estado/fechamento_providers.dart';

/// Estados em que `cancelar_bolao` aceita o pedido (em `montado`, só sem jogo registrado).
const _estadosCancelaveis = {'rascunho', 'aberto', 'fechado', 'montado'};

/// Cancelar bolão (`/bolao/:id/cancelar`, D-13.3).
/// Exige motivo obrigatório, confirmação dupla e redireciona não organizador para `/bolao/:id`.
class TelaCancelarBolao extends ConsumerStatefulWidget {
  const TelaCancelarBolao({super.key, required this.bolaoId});

  final String bolaoId;

  @override
  ConsumerState<TelaCancelarBolao> createState() => _TelaCancelarBolaoState();
}

class _TelaCancelarBolaoState extends ConsumerState<TelaCancelarBolao> {
  final _motivo = TextEditingController();
  bool _redirecionou = false;
  bool _enviando = false;
  String? _erro;

  /// Chave do cancelamento (por motivo), reenviada se repetir depois de falha de rede.
  final _chaves = ChavesDeAcao();

  @override
  void initState() {
    super.initState();
    _motivo.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  Future<void> _pedirConfirmacao() async {
    final texto = _motivo.text.trim();
    if (texto.length < 5 || _enviando) return;
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancelar este bolão?'),
        content: const Text(
          'Esta ação não pode ser desfeita. Todos os participantes serão avisados e você precisará devolver os valores pagos pelo seu banco.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Voltar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Confirmar cancelamento'),
          ),
        ],
      ),
    );
    if (confirmado != true || !mounted) return;
    await _executarCancelamento(texto);
  }

  Future<void> _executarCancelamento(String motivo) async {
    setState(() {
      _enviando = true;
      _erro = null;
    });
    final acao = 'cancelar:$motivo';
    try {
      await ref.read(fechamentoRepositorioProvider).cancelar(widget.bolaoId, motivo, _chaves.para(acao));
      _chaves.concluir(acao);
      if (!mounted) return;
      context.pushReplacement('/bolao/${widget.bolaoId}/devolucoes');
    } on ErroApp catch (e) {
      if (!mounted) return;
      setState(() => _erro = e.mensagem);
    } finally {
      if (mounted) {
        setState(() => _enviando = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(fechamentoProvider(widget.bolaoId));
    final conectado = ref.watch(fechamentoConectadoProvider);
    final fechamento = estado.value;

    if (fechamento != null && !fechamento.ehOrganizador && !_redirecionou) {
      _redirecionou = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go('/bolao/${widget.bolaoId}');
      });
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final motivoValido = _motivo.text.trim().length >= 5;
    // PGX-457: o servidor só cancela até a montagem (e sem jogo registrado); avisa já ao abrir.
    final podeCancelar = fechamento == null || _estadosCancelaveis.contains(fechamento.estado);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: CoresCotaCerta.nuvem,
        leading: IconButton(
          tooltip: 'Voltar',
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/bolao/${widget.bolaoId}');
            }
          },
        ),
        title: const Text('Cancelar bolão', style: TextStyle(fontSize: 16)),
      ),
      body: SafeArea(
        child: !podeCancelar
            ? Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const FaixaAviso(
                      'Este bolão não pode mais ser cancelado: os jogos já seguiram para o registro. '
                      'Se precisar devolver valores, use Devoluções no painel.',
                      tipo: TipoFaixa.alerta,
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: () => context.go('/bolao/${widget.bolaoId}'),
                      child: const Text('Voltar ao painel'),
                    ),
                  ],
                ),
              )
            : fechamento != null
            ? SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const FaixaAviso(
                      'Todos serão avisados. As devoluções você faz pelo seu banco e registra no app.',
                      tipo: TipoFaixa.alerta,
                    ),
                    if (_erro != null) ...[
                      const SizedBox(height: 12),
                      FaixaAviso(_erro!, tipo: TipoFaixa.erro),
                    ],
                    const SizedBox(height: 16),
                    TextField(
                      controller: _motivo,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Motivo do cancelamento',
                        hintText: 'Explique ao grupo por que o bolão está sendo cancelado',
                      ),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: motivoValido && conectado && !_enviando
                          ? _pedirConfirmacao
                          : null,
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                      child: _enviando
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: CoresCotaCerta.papel,
                              ),
                            )
                          : const Text('Cancelar bolão'),
                    ),
                  ],
                ),
              )
            : estado.hasError
            ? Padding(
                padding: const EdgeInsets.all(20),
                child: FaixaAviso(
                  estado.error is ErroApp
                      ? (estado.error! as ErroApp).mensagem
                      : mensagemDoCodigo('erro_inesperado'),
                  tipo: TipoFaixa.erro,
                ),
              )
            : const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}
