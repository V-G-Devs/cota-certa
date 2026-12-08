import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/idempotencia.dart';
import '../../../nucleo/tema.dart';
import '../../conta/estado/minha_conta.dart';
import '../../fechamento/dados/modelos.dart';
import '../../fechamento/estado/fechamento_providers.dart';
import '../../inicio/estado/meus_boloes.dart';

/// X15 mínima — Devoluções (`/bolao/:id/devolucoes`).
class TelaDevolucoes extends ConsumerStatefulWidget {
  const TelaDevolucoes({super.key, required this.bolaoId});

  final String bolaoId;

  @override
  ConsumerState<TelaDevolucoes> createState() => _TelaDevolucoesState();
}

class _TelaDevolucoesState extends ConsumerState<TelaDevolucoes> {
  final Map<String, TextEditingController> _controladores = {};
  bool _enviando = false;
  String? _erro;
  String? _sucesso;

  /// Uma chave por ação (ajuste + valor), reenviada se repetir depois de falha de rede.
  final _chaves = ChavesDeAcao();

  static String _reais(int ct) => '${ct ~/ 100},${(ct % 100).toString().padLeft(2, '0')}';

  TextEditingController _controladorPara(Devolucao d) {
    return _controladores.putIfAbsent(d.ajusteId, () => TextEditingController(text: _reais(d.saldoCt)));
  }

  @override
  void dispose() {
    for (final c in _controladores.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _registrar(Devolucao d) async {
    if (_enviando) return;
    final conectado = ref.read(fechamentoConectadoProvider);
    if (!conectado) {
      setState(() => _erro = mensagemDoCodigo('sem_conexao'));
      return;
    }
    final valorCt = lerCentavos(_controladorPara(d).text);
    if (valorCt == null || valorCt <= 0) {
      setState(() => _erro = 'Informe um valor válido em reais.');
      return;
    }
    setState(() {
      _enviando = true;
      _erro = null;
      _sucesso = null;
    });
    final acao = 'x15:${d.ajusteId}:$valorCt';
    try {
      await ref
          .read(devolucoesRepositorioProvider)
          .registrar(d.ajusteId, valorCt, _chaves.para(acao));
      _chaves.concluir(acao);
      if (!mounted) return;
      // PGX-457: o campo passa a mostrar o que ainda falta; repetir o toque não devolve de novo o mesmo valor.
      _controladorPara(d).text = _reais((d.saldoCt - valorCt).clamp(0, d.saldoCt));
      setState(() => _sucesso = 'Devolução registrada.');
      ref.invalidate(devolucoesProvider(widget.bolaoId));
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
    final estado = ref.watch(devolucoesProvider(widget.bolaoId));
    final conectado = ref.watch(fechamentoConectadoProvider);
    final meusBoloes = ref.watch(meusBoloesProvider);
    final papel = meusBoloes.asData?.value
        .where((b) => b.bolaoId == widget.bolaoId)
        .firstOrNull
        ?.papel;
    final organizador = papel == 'organizador';
    final conta = organizador ? null : ref.watch(minhaContaProvider);
    final lista = estado.isReloading ? null : estado.value;
    final perfilId = conta?.asData?.value?.perfilId;
    final resumo =
        lista == null || meusBoloes.isLoading || conta?.isLoading == true
        ? null
        : ResumoDevolucoes(
            organizador
                ? lista
                : [
                    if (perfilId != null)
                      ...parcelasDoTitular(
                        lista,
                        perfilId,
                        somenteTitularNaRpc: papel == 'participante',
                      ),
                  ],
          );
    final erro = estado.error ?? meusBoloes.error ?? conta?.error;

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
        title: const Text('Devoluções', style: TextStyle(fontSize: 16)),
      ),
      body: SafeArea(
        child: resumo != null && erro == null
            ? SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_erro != null) ...[
                      FaixaAviso(_erro!, tipo: TipoFaixa.erro),
                      const SizedBox(height: 12),
                    ],
                    if (_sucesso != null) ...[
                      FaixaAviso(_sucesso!, tipo: TipoFaixa.info),
                      const SizedBox(height: 12),
                    ],
                    if (resumo.grupos.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'Nenhuma devolução pendente',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: CoresCotaCerta.textoSecundario,
                            fontSize: 15,
                          ),
                        ),
                      )
                    else ...[
                      Text(
                        'Total devido ${formatarCentavos(resumo.devidoCt)} · devolvido ${formatarCentavos(resumo.devolvidoCt)}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      for (final origem in OrigemDevolucao.values)
                        if (resumo.grupos[origem] case final parcelas?) ...[
                          Text(
                            origem.rotulo,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 6),
                          for (final d in parcelas)
                            Card(
                              margin: const EdgeInsets.only(bottom: 12),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          d.titularNomeCurto,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 16,
                                          ),
                                        ),
                                        Text(
                                          formatarCentavos(d.valorDevidoCt),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    if (d.cotaNumero case final numero?)
                                      Text(
                                        'Cota $numero',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: CoresCotaCerta.textoSecundario,
                                        ),
                                      ),
                                    if (d.valorDevolvidoCt > 0) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        d.saldoCt > 0
                                            ? 'Devolvido: ${formatarCentavos(d.valorDevolvidoCt)} · Falta ${formatarCentavos(d.saldoCt)}'
                                            : 'Devolvido: ${formatarCentavos(d.valorDevolvidoCt)}',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: CoresCotaCerta.esmeralda,
                                        ),
                                      ),
                                    ],
                                    if (organizador &&
                                        (d.estado == 'pendente' ||
                                            d.estado == 'parcial')) ...[
                                      const SizedBox(height: 10),
                                      TextField(
                                        controller: _controladorPara(d),
                                        keyboardType:
                                            const TextInputType.numberWithOptions(
                                              decimal: true,
                                            ),
                                        decoration: const InputDecoration(
                                          labelText: 'Valor devolvido (R\$)',
                                          hintText: '25,00',
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      FilledButton(
                                        onPressed: _enviando || !conectado
                                            ? null
                                            : () => _registrar(d),
                                        child: const Text(
                                          'Registrar devolução',
                                        ),
                                      ),
                                    ] else ...[
                                      const SizedBox(height: 8),
                                      Text(
                                        switch (d.estado) {
                                          'devolvido' => 'Devolução quitada',
                                          'pendente' => 'Devolução pendente',
                                          'parcial' => 'Devolução parcial',
                                          'cancelado' => 'Devolução cancelada',
                                          _ => 'Acompanhe a devolução',
                                        },
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          color: CoresCotaCerta.esmeralda,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                        ],
                    ],
                  ],
                ),
              )
            : erro != null
            ? Padding(
                padding: const EdgeInsets.all(20),
                child: FaixaAviso(
                  erro is ErroApp
                      ? erro.mensagem
                      : mensagemDoCodigo('erro_inesperado'),
                  tipo: TipoFaixa.erro,
                ),
              )
            : const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}
