import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/idempotencia.dart';
import '../../../nucleo/tema.dart';
import '../../pagamentos/estado/pagamentos_providers.dart';
import '../dados/modelos.dart';
import '../estado/fechamento_providers.dart';

String _horaSp(DateTime instante) {
  final dh = formatarDataHora(instante);
  final partes = dh.split(' ');
  return partes.length > 1 ? partes[1] : dh;
}

/// Texto da conta regressiva até o corte, calculado a partir do horário do servidor.
String formatarRestanteConciliacao(Duration restante) {
  if (restante <= Duration.zero) {
    return 'Prazo de confirmação encerrado';
  }
  final totalMin = restante.inMinutes;
  final horas = totalMin ~/ 60;
  final mins = totalMin % 60;
  if (horas > 0 && mins > 0) {
    return 'Faltam ${horas}h${mins.toString().padLeft(2, '0')} para confirmar';
  }
  if (horas > 0) {
    return 'Faltam ${horas}h para confirmar';
  }
  return 'Faltam $mins min para confirmar';
}

/// X14 — Confirmar pagos em 2 h (`/bolao/:id/conciliacao`).
/// Reutiliza [PagamentosRepositorio.conciliar]; exibe marca de chave antiga (D-13.27) e
/// seção de pendências de verificação após o corte (D-13.11).
class TelaConciliacao extends ConsumerStatefulWidget {
  const TelaConciliacao({super.key, required this.bolaoId});

  final String bolaoId;

  @override
  ConsumerState<TelaConciliacao> createState() => _TelaConciliacaoState();
}

class _TelaConciliacaoState extends ConsumerState<TelaConciliacao> {
  Timer? _timer;
  int _minutosPassados = 0;
  bool _enviando = false;
  String? _erro;
  String? _sucesso;

  /// Uma chave por ação (pagamento + decisão), reenviada se repetir depois de falha de rede.
  final _chaves = ChavesDeAcao();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) {
        setState(() => _minutosPassados++);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _decidir(VerificacaoPendente item, String decisao) async {
    if (_enviando) return;
    final conectado = ref.read(fechamentoConectadoProvider);
    if (!conectado) {
      setState(() => _erro = mensagemDoCodigo('sem_conexao'));
      return;
    }
    setState(() {
      _enviando = true;
      _erro = null;
      _sucesso = null;
    });
    final payload = <String, dynamic>{
      'pagamento_id': item.pagamentoId,
      if (item.reservaId.isNotEmpty) 'reserva_id': item.reservaId,
      'decisao': decisao,
    };
    final acao = 'x14:${item.pagamentoId}:$decisao';
    final chave = _chaves.para(acao);
    try {
      final res = await ref
          .read(pagamentosRepositorioProvider)
          .conciliar(widget.bolaoId, [payload], chave);
      _chaves.concluir(acao);
      if (!mounted) return;
      final itens = res['itens'] as List?;
      final primeiro = itens != null && itens.isNotEmpty
          ? Map<String, dynamic>.from(itens.first as Map)
          : const <String, dynamic>{};
      if (primeiro['ok'] == false) {
        final cod = (primeiro['erro'] as String?) ?? 'erro_inesperado';
        setState(() => _erro = mensagemDoCodigo(cod));
      } else {
        setState(() {
          _sucesso = switch (decisao) {
            'confirmar' => 'Pagamento confirmado.',
            'achei_pix' => 'Pix registrado para devolução. Acompanhe em Devoluções.',
            _ => 'Marcado como não encontrado.',
          };
        });
        ref.invalidate(fechamentoProvider(widget.bolaoId));
      }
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
        title: const Text('Confirmar pagos', style: TextStyle(fontSize: 16)),
      ),
      body: SafeArea(
        child: fechamento != null
            ? _CorpoConciliacao(
                bolaoId: widget.bolaoId,
                fechamento: fechamento,
                conectado: conectado,
                enviando: _enviando,
                minutosPassados: _minutosPassados,
                erro: _erro,
                sucesso: _sucesso,
                onDecidir: _decidir,
              )
            : estado.hasError
            ? Padding(
                padding: const EdgeInsets.all(20),
                child: FaixaAviso(
                  estado.error is ErroApp
                      ? (estado.error! as ErroApp).mensagem
                      : mensagemDoCodigo('erro_inesperado'),
                  tipo: TipoFaixa.erro,
                  acao: TextButton(
                    onPressed: () => ref.invalidate(fechamentoProvider(widget.bolaoId)),
                    child: const Text('Tentar novamente'),
                  ),
                ),
              )
            : const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

class _CorpoConciliacao extends StatelessWidget {
  const _CorpoConciliacao({
    required this.bolaoId,
    required this.fechamento,
    required this.conectado,
    required this.enviando,
    required this.minutosPassados,
    required this.erro,
    required this.sucesso,
    required this.onDecidir,
  });

  final String bolaoId;
  final Fechamento fechamento;
  final bool conectado;
  final bool enviando;
  final int minutosPassados;
  final String? erro;
  final String? sucesso;
  final void Function(VerificacaoPendente item, String decisao) onDecidir;

  @override
  Widget build(BuildContext context) {
    final f = fechamento;
    if (!f.ehOrganizador) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: FaixaAviso('Só o organizador confirma pagamentos', tipo: TipoFaixa.alerta),
      );
    }

    final agoraBase = (f.agoraServidor ?? DateTime.now().toUtc()).add(
      Duration(minutes: minutosPassados),
    );
    final restante = f.conciliacaoAte.difference(agoraBase);
    final horaCorte = _horaSp(f.conciliacaoAte);
    final emAndamento = f.fase == FaseFechamento.conciliando;
    final antesDoFechamento = f.fase == FaseFechamento.aberto;
    final itens = f.verificacoesPendentes ?? const <VerificacaoPendente>[];
    // PGX-454: os "Já paguei" informados se confirmam em Pessoas e pagamentos, desde já.
    final informados = (emAndamento || antesDoFechamento) ? (f.pendentesConfirmacao ?? 0) : 0;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (emAndamento) ...[
            Text(
              formatarRestanteConciliacao(restante),
              style: const TextStyle(
                fontFamily: 'ClashDisplay',
                fontWeight: FontWeight.w600,
                fontSize: 26,
                color: CoresCotaCerta.tinta,
              ),
            ),
            const SizedBox(height: 8),
            FaixaAviso(
              'Quem não for confirmado até $horaCorte fica de fora; se pagou, você devolve pelo seu banco e registra no app',
              tipo: TipoFaixa.alerta,
            ),
          ] else if (antesDoFechamento) ...[
            const FaixaAviso(
              'O prazo de confirmação começa quando o bolão fechar. Você já pode confirmar os pagamentos informados.',
              tipo: TipoFaixa.info,
            ),
          ] else ...[
            const FaixaAviso(
              'Prazo de confirmação encerrado. A lista de confirmados não muda mais.',
              tipo: TipoFaixa.info,
            ),
          ],
          if (!conectado) ...[
            const SizedBox(height: 12),
            FaixaAviso(mensagemDoCodigo('sem_conexao'), tipo: TipoFaixa.alerta),
          ],
          if (erro != null) ...[
            const SizedBox(height: 12),
            FaixaAviso(erro!, tipo: TipoFaixa.erro),
          ],
          if (sucesso != null) ...[
            const SizedBox(height: 12),
            FaixaAviso(sucesso!, tipo: TipoFaixa.info),
          ],
          const SizedBox(height: 16),
          Semantics(
            header: true,
            child: Text(
              emAndamento || antesDoFechamento ? 'Pagamentos para confirmar' : 'Pendências de verificação',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
            ),
          ),
          const SizedBox(height: 10),
          if (informados > 0)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      informados == 1
                          ? '1 pagamento informado aguardando confirmação'
                          : '$informados pagamentos informados aguardando confirmação',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                    const SizedBox(height: 10),
                    FilledButton(
                      onPressed: () => context.push('/bolao/$bolaoId/pessoas'),
                      child: const Text('Confirmar em Pessoas e pagamentos'),
                    ),
                  ],
                ),
              ),
            ),
          if (itens.isEmpty && informados == 0)
            Text(
              emAndamento || antesDoFechamento ? 'Nenhum pagamento pendente agora.' : 'Nenhuma pendência de verificação.',
              style: const TextStyle(color: CoresCotaCerta.textoSecundario),
            )
          else
            for (final item in itens)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            item.nomeCurto,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                          ),
                          Text(
                            formatarCentavos(item.valorCt),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                      if (item.chaveAntigaMascara != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          'chave antiga (${item.chaveAntigaMascara})',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF6B4A00),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              onPressed: enviando || !conectado
                                  ? null
                                  : () => onDecidir(
                                      item,
                                      emAndamento ? 'confirmar' : 'achei_pix',
                                    ),
                              child: Text(emAndamento ? 'Confirmar' : 'Achei o Pix'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: enviando || !conectado
                                  ? null
                                  : () => onDecidir(item, 'nao_encontrei'),
                              child: const Text('Não encontrei'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          const SizedBox(height: 20),
          OutlinedButton(
            onPressed: () => context.go('/bolao/$bolaoId/fechamento'),
            child: const Text('Ver jogos montados'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => context.go('/bolao/$bolaoId/cancelar'),
            child: const Text('Cancelar bolão'),
          ),
        ],
      ),
    );
  }
}
