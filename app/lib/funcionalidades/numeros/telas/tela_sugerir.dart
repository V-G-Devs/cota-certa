import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../../inicio/estado/meus_boloes.dart';
import '../../pagamentos/estado/pagamentos_providers.dart';
import '../dados/numeros_repositorio.dart';
import '../estado/numeros_providers.dart';
import 'grade_dezenas.dart';

/// Texto da E01 para `cota_nao_paga`. O código também vem de `transferir_cota` (F06), cuja mensagem
/// global em `erros.dart` fala de transferência; aqui o contexto é sugerir números.
const _msgCotaNaoPaga = 'Pague sua cota primeiro para sugerir números';

String _mensagemErro(ErroApp e) => e.codigo == 'cota_nao_paga' ? _msgCotaNaoPaga : e.mensagem;

String _formatarPrazo(DateTime instante) => formatarDataHora(instante).replaceFirst(' ', ' às ');

String _textoContagem(int pessoas, int totalDezenas) {
  final p = pessoas == 1 ? '1 pessoa já sugeriu' : '$pessoas pessoas já sugeriram';
  final d = totalDezenas == 1 ? '1 dezena' : '$totalDezenas dezenas';
  return '$p · $d';
}

/// E01 — Sugerir números (`/bolao/:id/sugerir`).
/// Participante pago sugere até 6 dezenas (ou deixa no surpresinha); depois do fechamento,
/// mostra a grade só leitura com as próprias dezenas marcadas e o ranking do grupo sem nomes.
class TelaSugerir extends ConsumerStatefulWidget {
  const TelaSugerir({super.key, required this.bolaoId});

  final String bolaoId;

  @override
  ConsumerState<TelaSugerir> createState() => _TelaSugerirState();
}

class _TelaSugerirState extends ConsumerState<TelaSugerir> {
  final Set<int> _selecionadas = <int>{};
  ResumoSugestoes? _resumoLocal;
  bool _inicializouSelecao = false;
  bool _enviando = false;
  String? _aviso;
  String? _erro;
  String? _sucesso;

  void _sincronizarInicial(ResumoSugestoes resumo) {
    if (_inicializouSelecao) return;
    _inicializouSelecao = true;
    _selecionadas
      ..clear()
      ..addAll(resumo.minhas ?? const <int>[]);
  }

  void _alternar(int dezena) {
    setState(() {
      _erro = null;
      _sucesso = null;
      if (_selecionadas.contains(dezena)) {
        _selecionadas.remove(dezena);
        _aviso = null;
      } else if (_selecionadas.length >= 6) {
        _aviso = 'Já tem 6 dezenas escolhidas';
      } else {
        _selecionadas.add(dezena);
        _aviso = null;
      }
    });
  }

  Future<void> _salvar() async {
    if (_selecionadas.isEmpty || _enviando) return;
    setState(() {
      _enviando = true;
      _erro = null;
      _aviso = null;
      _sucesso = null;
    });
    final ordenadas = _selecionadas.toList()..sort();
    try {
      final novo = await ref.read(numerosRepositorioProvider).salvar(widget.bolaoId, ordenadas);
      if (!mounted) return;
      setState(() {
        _resumoLocal = novo;
        _selecionadas
          ..clear()
          ..addAll(novo.minhas ?? ordenadas);
        _sucesso = 'Dezenas salvas. Dá para trocar até ${_formatarPrazo(novo.podeAlterarAte)}';
      });
    } on ErroApp catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = e.codigo == 'sem_conexao'
            ? 'Sem conexão. Suas dezenas continuam selecionadas; conecte-se para salvar.'
            : _mensagemErro(e);
      });
    } finally {
      if (mounted) {
        setState(() => _enviando = false);
      }
    }
  }

  Future<void> _surpresinha() async {
    if (_enviando) return;
    setState(() {
      _enviando = true;
      _erro = null;
      _aviso = null;
      _sucesso = null;
    });
    try {
      final novo = await ref.read(numerosRepositorioProvider).deixarNoSurpresinha(widget.bolaoId);
      if (!mounted) return;
      setState(() {
        _resumoLocal = novo;
        _selecionadas.clear();
        _sucesso = 'Surpresinha ativada. Dá para trocar até ${_formatarPrazo(novo.podeAlterarAte)}';
      });
    } on ErroApp catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = e.codigo == 'sem_conexao'
            ? 'Sem conexão. Conecte-se para salvar sua escolha.'
            : _mensagemErro(e);
      });
    } finally {
      if (mounted) {
        setState(() => _enviando = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(resumoSugestoesProvider(widget.bolaoId));
    final resumo = _resumoLocal ?? estado.value;
    if (resumo != null) {
      _sincronizarInicial(resumo);
    }
    // PGX-466: participante volta para a transparência, como no Início; só quem organiza vai ao painel.
    final papel = ref
        .watch(meusBoloesProvider)
        .value
        ?.where((b) => b.bolaoId == widget.bolaoId)
        .firstOrNull
        ?.papel;
    final destinoVoltar = papel == 'organizador' || papel == 'coorganizador'
        ? '/bolao/${widget.bolaoId}'
        : '/bolao/${widget.bolaoId}/transparencia';
    final semCotaPaga = resumo != null && resumo.ranking == null && resumo.modo == 'sugestoes' && !resumo.possoSugerir;
    final reservaPendente = semCotaPaga
        ? ref.watch(minhaReservaPendenteProvider(widget.bolaoId)).value
        : null;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: CoresCotaCerta.nuvem,
        leading: VoltarOuIr(destinoVoltar),
        title: const Text('Sugerir números', style: TextStyle(fontSize: 16)),
      ),
      body: SafeArea(
        child: resumo != null
            ? _Conteudo(
                resumo: resumo,
                selecionadas: _selecionadas,
                enviando: _enviando,
                aviso: _aviso,
                erro: _erro,
                sucesso: _sucesso,
                onAlternar: _alternar,
                onSalvar: _salvar,
                onSurpresinha: _surpresinha,
                onPagar: reservaPendente == null
                    ? null
                    : () => context.push('/bolao/${widget.bolaoId}/pix/$reservaPendente'),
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
                    onPressed: () => ref.invalidate(resumoSugestoesProvider(widget.bolaoId)),
                    child: const Text('Tentar novamente'),
                  ),
                ),
              )
            : const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

class _Conteudo extends StatelessWidget {
  const _Conteudo({
    required this.resumo,
    required this.selecionadas,
    required this.enviando,
    required this.aviso,
    required this.erro,
    required this.sucesso,
    required this.onAlternar,
    required this.onSalvar,
    required this.onSurpresinha,
    this.onPagar,
  });

  final ResumoSugestoes resumo;
  final Set<int> selecionadas;
  final bool enviando;
  final String? aviso;
  final String? erro;
  final String? sucesso;
  final ValueChanged<int> onAlternar;
  final VoidCallback onSalvar;
  final VoidCallback onSurpresinha;
  final VoidCallback? onPagar;

  @override
  Widget build(BuildContext context) {
    final fechado = resumo.ranking != null;
    final modoSemSugestoes = !fechado && resumo.modo != 'sugestoes';
    // PGX-466: sem a cota paga (ou com o prazo vencido) a grade fica bloqueada.
    final bloqueado = !fechado && !modoSemSugestoes && !resumo.possoSugerir;
    final somenteLeitura = fechado || modoSemSugestoes || bloqueado;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Sugira até 6 dezenas. Ninguém vê as dos outros antes do fechamento.',
            style: TextStyle(fontSize: 15, color: CoresCotaCerta.tinta),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: CoresCotaCerta.papel,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: CoresCotaCerta.linha),
            ),
            child: Text(
              _textoContagem(resumo.pessoas, resumo.totalDezenas),
              style: const TextStyle(fontWeight: FontWeight.w600, color: CoresCotaCerta.tinta),
            ),
          ),
          const SizedBox(height: 12),
          if (fechado) ...[
            const FaixaAviso('O bolão já fechou', tipo: TipoFaixa.info),
            const SizedBox(height: 12),
          ] else if (modoSemSugestoes) ...[
            FaixaAviso(mensagemDoCodigo('modo_sem_sugestoes'), tipo: TipoFaixa.info),
            const SizedBox(height: 12),
          ] else ...[
            Wrap(
              spacing: 12,
              runSpacing: 4,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${selecionadas.length} de 6',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: CoresCotaCerta.esmeralda,
                  ),
                ),
                Text(
                  'Dá para trocar até ${_formatarPrazo(resumo.podeAlterarAte)}',
                  style: const TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (bloqueado) ...[
              // posso_sugerir também é falso quando fecha_em passou e o cron ainda não fechou.
              if (DateTime.now().isBefore(resumo.podeAlterarAte))
                FaixaAviso(
                  _msgCotaNaoPaga,
                  tipo: TipoFaixa.alerta,
                  acao: onPagar == null
                      ? null
                      : TextButton(onPressed: onPagar, child: const Text('Pagar minha cota')),
                )
              else
                FaixaAviso(mensagemDoCodigo('sugestoes_encerradas'), tipo: TipoFaixa.alerta),
              const SizedBox(height: 12),
            ],
            if (aviso != null) ...[
              FaixaAviso(aviso!, tipo: TipoFaixa.alerta),
              const SizedBox(height: 12),
            ],
            if (erro != null) ...[
              FaixaAviso(erro!, tipo: TipoFaixa.erro),
              const SizedBox(height: 12),
            ],
            if (sucesso != null) ...[
              FaixaAviso(sucesso!, tipo: TipoFaixa.info),
              const SizedBox(height: 12),
            ],
          ],
          GradeDezenas(
            selecionadas: fechado ? (resumo.minhas ?? const <int>[]).toSet() : selecionadas,
            onAlternar: somenteLeitura ? null : onAlternar,
            somenteLeitura: somenteLeitura,
          ),
          if (!somenteLeitura) ...[
            const SizedBox(height: 18),
            FilledButton(
              onPressed: selecionadas.isEmpty || enviando ? null : onSalvar,
              child: enviando
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: CoresCotaCerta.papel),
                    )
                  : const Text('Salvar minhas dezenas'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: enviando ? null : onSurpresinha,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: const Text('Deixar no surpresinha'),
            ),
          ],
          if (fechado) ...[
            const SizedBox(height: 20),
            Semantics(
              header: true,
              child: const Text(
                'Ranking do grupo',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
              ),
            ),
            const SizedBox(height: 10),
            if (resumo.ranking!.isEmpty)
              const Text(
                'Nenhuma dezena sugerida neste bolão.',
                style: TextStyle(color: CoresCotaCerta.textoSecundario),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final item in resumo.ranking!)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: CoresCotaCerta.papel,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: CoresCotaCerta.linha),
                      ),
                      child: Text(
                        '${item.dezena.toString().padLeft(2, '0')} · ${item.votos == 1 ? '1 voto' : '${item.votos} votos'}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}
