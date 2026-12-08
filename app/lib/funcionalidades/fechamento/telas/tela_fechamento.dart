import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../dados/modelos.dart';
import '../estado/fechamento_providers.dart';
import 'secao_jogos_manuais.dart';

String _horaSp(DateTime instante) {
  final dh = formatarDataHora(instante);
  final partes = dh.split(' ');
  return partes.length > 1 ? partes[1] : dh;
}

String _rotuloFormato(String formato) => switch (formato) {
  'so6' => 'Só jogos de 6 dezenas',
  'equilibrado' => 'Equilibrado',
  'concentrado' => 'Concentrado',
  _ => formato,
};

String _resumoLista(Fechamento f, ListaCandidata lista) {
  final custo = formatarCentavos(lista.custoCt);
  final sobra = formatarCentavos(lista.sobraCt);
  if (f.formato == 'so6') {
    final j = lista.jogos == 1 ? '1 jogo' : '${lista.jogos} jogos';
    return '$j de 6 dezenas · $custo · sobra $sobra';
  }
  final j = lista.jogos == 1 ? '1 jogo' : '${lista.jogos} jogos';
  return '$j · $custo · sobra $sobra';
}

/// E02 — Revisar e selar jogos (`/bolao/:id/fechamento`).
/// Não troca formato (D-13.1); mostra selo automático às HH:MM (D-13.16); zero jogos só cancela (D-13.3).
class TelaFechamento extends ConsumerStatefulWidget {
  const TelaFechamento({super.key, required this.bolaoId});

  final String bolaoId;

  @override
  ConsumerState<TelaFechamento> createState() => _TelaFechamentoState();
}

class _TelaFechamentoState extends ConsumerState<TelaFechamento> {
  bool _selando = false;
  String? _aviso;
  String? _erro;

  Future<void> _selar(Fechamento f) async {
    final lista = f.lista;
    if (lista == null || _selando) return;
    setState(() {
      _selando = true;
      _aviso = null;
      _erro = null;
    });
    try {
      await ref.read(fechamentoRepositorioProvider).selar(widget.bolaoId, lista.id);
      if (!mounted) return;
      context.pushReplacement('/bolao/${widget.bolaoId}/selado');
    } on ErroApp catch (e) {
      if (!mounted) return;
      if (e.codigo == 'candidata_desatualizada') {
        ref.invalidate(fechamentoProvider(widget.bolaoId));
        setState(() {
          _aviso = mensagemDoCodigo('candidata_desatualizada');
        });
      } else if (e.codigo == 'conciliacao_em_andamento') {
        setState(() {
          _erro = mensagemDoCodigo('conciliacao_em_andamento')
              .replaceAll('{hora}', _horaSp(f.conciliacaoAte));
        });
      } else {
        setState(() => _erro = e.mensagem);
      }
    } finally {
      if (mounted) {
        setState(() => _selando = false);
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
        title: const Text('Revisar e selar jogos', style: TextStyle(fontSize: 16)),
      ),
      body: SafeArea(
        child: fechamento != null
            ? _ConteudoFechamento(
                bolaoId: widget.bolaoId,
                fechamento: fechamento,
                conectado: conectado,
                selando: _selando,
                aviso: _aviso,
                erro: _erro,
                onSelar: () => _selar(fechamento),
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

class _ConteudoFechamento extends StatelessWidget {
  const _ConteudoFechamento({
    required this.bolaoId,
    required this.fechamento,
    required this.conectado,
    required this.selando,
    required this.aviso,
    required this.erro,
    required this.onSelar,
  });

  final String bolaoId;
  final Fechamento fechamento;
  final bool conectado;
  final bool selando;
  final String? aviso;
  final String? erro;
  final VoidCallback onSelar;

  @override
  Widget build(BuildContext context) {
    final f = fechamento;
    final lista = f.lista;
    final cotasTexto = f.cotasPagas == 1 ? '1 cota' : '${f.cotasPagas} cotas';
    final baseTexto = '$cotasTexto · ${formatarCentavos(f.totalPagoCt)}';
    final horaSelo = _horaSp(f.seloLimiteEm);
    final horaConciliacao = _horaSp(f.conciliacaoAte);
    final semJogos = f.fase == FaseFechamento.semJogos;
    final conciliando = f.fase == FaseFechamento.conciliando;
    // Depois do corte a lista provisória não vale mais: até a final chegar, nada de prévia nem selo.
    final aguardandoFinal =
        f.fase == FaseFechamento.revisao && (lista == null || lista.base != 'final');
    final podeSelar =
        f.fase == FaseFechamento.revisao &&
        lista != null &&
        lista.jogos > 0 &&
        lista.base == 'final' &&
        conectado &&
        !selando;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (conciliando) ...[
            FaixaAviso('Prévia — ainda pode mudar até $horaConciliacao', tipo: TipoFaixa.alerta),
            const SizedBox(height: 12),
          ],
          if (aviso != null) ...[
            FaixaAviso(aviso!, tipo: TipoFaixa.info),
            const SizedBox(height: 12),
          ],
          if (erro != null) ...[
            FaixaAviso(erro!, tipo: TipoFaixa.erro),
            const SizedBox(height: 12),
          ],
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: CoresCotaCerta.papel,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: CoresCotaCerta.linha),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Base confirmada',
                  style: TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario),
                ),
                const SizedBox(height: 4),
                Text(
                  baseTexto,
                  style: const TextStyle(
                    fontFamily: 'ClashDisplay',
                    fontWeight: FontWeight.w600,
                    fontSize: 24,
                    color: CoresCotaCerta.tinta,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Formato: ${_rotuloFormato(f.formato)}',
                  style: const TextStyle(fontSize: 14, color: CoresCotaCerta.textoSecundario),
                ),
                if (lista != null && !semJogos && !aguardandoFinal) ...[
                  const SizedBox(height: 6),
                  Text(
                    _resumoLista(f, lista),
                    style: const TextStyle(fontWeight: FontWeight.w600, color: CoresCotaCerta.tinta),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  'Selo automático às $horaSelo',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: CoresCotaCerta.esmeralda,
                  ),
                ),
              ],
            ),
          ),
          if (f.formato != 'so6') ...[
            const SizedBox(height: 12),
            const FaixaAviso('A chance de sena por real é a mesma em qualquer formato.'),
          ],
          if (f.modoNumeros == 'manual' &&
              f.ehOrganizador &&
              (f.fase == FaseFechamento.conciliando || f.fase == FaseFechamento.revisao)) ...[
            const SizedBox(height: 16),
            SecaoJogosManuais(
              bolaoId: bolaoId,
              jogos: f.jogosManuais ?? const [],
              conectado: conectado,
            ),
          ],
          if (semJogos) ...[
            const SizedBox(height: 16),
            FaixaAviso(mensagemDoCodigo('sem_jogos_para_selar'), tipo: TipoFaixa.alerta),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => context.go('/bolao/$bolaoId/cancelar'),
              child: const Text('Cancelar bolão'),
            ),
          ] else ...[
            if (aguardandoFinal) ...[
              const SizedBox(height: 16),
              const FaixaAviso(
                'Montando os jogos finais com os pagamentos confirmados. Aguarde alguns segundos.',
              ),
            ] else if (lista == null) ...[
              const SizedBox(height: 16),
              const FaixaAviso('Montando a lista de jogos. Aguarde alguns segundos.'),
            ] else ...[
              const SizedBox(height: 16),
              Semantics(
                header: true,
                child: const Text(
                  'Prévia dos jogos',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
                ),
              ),
              const SizedBox(height: 8),
              for (final jogo in lista.previa)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    child: Row(
                      children: [
                        Text(
                          'Jogo ${jogo.ordem}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            jogo.dezenas.map((d) => d.toString().padLeft(2, '0')).join(' · '),
                            style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (lista.jogos > lista.previa.length)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    '... e mais ${plural(lista.jogos - lista.previa.length, 'jogo', 'jogos')}',
                    style: const TextStyle(color: CoresCotaCerta.textoSecundario),
                  ),
                ),
            ],
            const SizedBox(height: 20),
            if (!conectado) ...[
              const FaixaAviso('Selar exige conexão', tipo: TipoFaixa.alerta),
              const SizedBox(height: 12),
            ],
            FilledButton(
              onPressed: podeSelar ? onSelar : null,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: selando
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: CoresCotaCerta.papel),
                    )
                  : const Text('Selar lista e avisar o grupo'),
            ),
          ],
        ],
      ),
    );
  }
}
