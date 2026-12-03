import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/idempotencia.dart';
import '../../../nucleo/tema.dart';
import '../dados/modelos.dart';
import '../estado/fechamento_providers.dart';

String _rotuloMotivo(String tipo) => switch (tipo) {
  'devolucao_fora_do_jogo' || 'fora_do_jogo' => 'Fora do jogo no fechamento',
  'devolucao_cancelamento' || 'cancelamento' => 'Bolão cancelado',
  'verificacao' => 'Pix encontrado após o corte',
  'desistencia' => 'Desistência',
  'excesso' => 'Valor pago a maior',
  'nao_registrado' => 'Jogo não registrado',
  _ => tipo,
};

/// Converte texto em reais (`25,00` ou `25.50` ou `25`) para centavos inteiros.
int? _parseCentavos(String texto) {
  final limpo = texto.trim().replaceAll('R\$', '').replaceAll(' ', '');
  if (limpo.isEmpty) return null;
  final normalizado = limpo.contains(',')
      ? limpo.replaceAll('.', '').replaceFirst(',', '.')
      : limpo;
  final partes = normalizado.split('.');
  if (partes.length > 2) return null;
  final reais = int.tryParse(partes[0].isEmpty ? '0' : partes[0]);
  if (reais == null || reais < 0) return null;
  var centavos = 0;
  if (partes.length == 2) {
    final frac = partes[1];
    if (frac.length > 2) return null;
    final parsed = int.tryParse(frac.padRight(2, '0'));
    if (parsed == null || parsed < 0) return null;
    centavos = parsed;
  }
  return reais * 100 + centavos;
}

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

  TextEditingController _controladorPara(Devolucao d) {
    return _controladores.putIfAbsent(
      d.ajusteId,
      () => TextEditingController(
        text: '${d.saldoCt ~/ 100},${(d.saldoCt % 100).toString().padLeft(2, '0')}',
      ),
    );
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
    final valorCt = _parseCentavos(_controladorPara(d).text);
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
      await ref.read(devolucoesRepositorioProvider).registrar(d.ajusteId, valorCt, _chaves.para(acao));
      _chaves.concluir(acao);
      if (!mounted) return;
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
    final lista = estado.value;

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
        child: lista != null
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
                    if (lista.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'Nenhuma devolução pendente',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: CoresCotaCerta.textoSecundario, fontSize: 15),
                        ),
                      )
                    else
                      for (final d in lista)
                        Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                                      style: const TextStyle(fontWeight: FontWeight.w700),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  d.cotaNumero != null
                                      ? '${_rotuloMotivo(d.tipo)} · Cota ${d.cotaNumero}'
                                      : _rotuloMotivo(d.tipo),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: CoresCotaCerta.textoSecundario,
                                  ),
                                ),
                                if (d.valorDevolvidoCt > 0) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    'Devolvido: ${formatarCentavos(d.valorDevolvidoCt)}',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: CoresCotaCerta.esmeralda,
                                    ),
                                  ),
                                ],
                                if (d.estado == 'pendente' || d.estado == 'parcial') ...[
                                  const SizedBox(height: 10),
                                  TextField(
                                    controller: _controladorPara(d),
                                    keyboardType: const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                    decoration: const InputDecoration(
                                      labelText: 'Valor devolvido (R\$)',
                                      hintText: '25,00',
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  FilledButton(
                                    onPressed: _enviando || !conectado ? null : () => _registrar(d),
                                    child: const Text('Registrar devolução'),
                                  ),
                                ] else ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    d.estado == 'devolvido' ? 'Devolução quitada' : d.estado,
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
