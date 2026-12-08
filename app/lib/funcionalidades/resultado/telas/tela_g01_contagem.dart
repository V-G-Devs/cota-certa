import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../dados/resultado_repositorio.dart';
import '../estado/resultado_providers.dart';

/// Tela G01 — Contagem para o sorteio (`/bolao/:id/contagem`).
class TelaG01Contagem extends ConsumerWidget {
  const TelaG01Contagem({super.key, required this.bolaoId});

  final String bolaoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncDados = ref.watch(resultadoBolaoProvider(bolaoId));
    final lerAgora = ref.watch(agoraResultadoProvider);

    return Scaffold(
      appBar: AppBar(
        leading: VoltarOuIr('/bolao/$bolaoId'),
        title: const Text('Contagem para o sorteio'),
      ),
      body: CorpoLimitado(
        child: asyncDados.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (erro, _) {
            final msg = erro is ErroApp ? erro.mensagem : mensagemDoCodigo('erro_inesperado');
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(msg, style: const TextStyle(color: CoresCotaCerta.vermelho)),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => ref.invalidate(resultadoBolaoProvider(bolaoId)),
                    child: const Text('Tentar de novo'),
                  ),
                ],
              ),
            );
          },
          data: (dados) => _CorpoContagem(
            bolaoId: bolaoId,
            dados: dados,
            lerAgora: lerAgora,
          ),
        ),
      ),
    );
  }
}

class _CorpoContagem extends StatefulWidget {
  const _CorpoContagem({
    required this.bolaoId,
    required this.dados,
    required this.lerAgora,
  });

  final String bolaoId;
  final ResultadoBolao dados;
  final DateTime Function() lerAgora;

  @override
  State<_CorpoContagem> createState() => _CorpoContagemState();
}

class _CorpoContagemState extends State<_CorpoContagem> {
  Timer? _timer;
  late Duration _restante;

  @override
  void initState() {
    super.initState();
    _atualizarRestante();
    if (_restante > Duration.zero) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() {
          _atualizarRestante();
          if (_restante <= Duration.zero) {
            _timer?.cancel();
          }
        });
      });
    }
  }

  void _atualizarRestante() {
    final diff = widget.dados.contagem.sorteioPrevistoEm.difference(widget.lerAgora());
    _restante = diff.isNegative ? Duration.zero : diff;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _formatarRelogio(Duration d) {
    final horas = d.inHours.toString().padLeft(2, '0');
    final mins = (d.inMinutes % 60).toString().padLeft(2, '0');
    final segs = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$horas:$mins:$segs';
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.dados.contagem;
    final zerado = _restante <= Duration.zero;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Hoje é o dia.',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 8),
          Text(
            'Sorteio previsto: ${formatarDataHora(c.sorteioPrevistoEm)}',
            style: const TextStyle(color: CoresCotaCerta.textoSecundario),
          ),
          const SizedBox(height: 16),
          Card(
            color: CoresCotaCerta.tinta,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
              child: Column(
                children: [
                  if (zerado)
                    const Text(
                      'Aguardando apuração oficial das dezenas...',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: CoresCotaCerta.ouro,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  else
                    Text(
                      _formatarRelogio(_restante),
                      style: const TextStyle(
                        color: CoresCotaCerta.ouro,
                        fontSize: 36,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  const SizedBox(height: 8),
                  const Text(
                    'Vamos conferir tudo sozinhos e te avisar.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: CoresCotaCerta.papel),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          if (widget.dados.resultado != null) ...[
            FilledButton(
              onPressed: () => context.go('/bolao/${widget.bolaoId}/resultado'),
              child: const Text('Ver resultado'),
            ),
            const SizedBox(height: 20),
          ],
          Text(
            'Checklist do bolão',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.dados.registroNaoDeclarado) ...[
                    const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: Text(
                        'Registro não declarado',
                        style: TextStyle(
                          color: CoresCotaCerta.vermelho,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                  _itemChecklist(
                    '${c.jogosRegistrados} ${c.jogosRegistrados == 1 ? 'jogo registrado' : 'jogos registrados'}',
                  ),
                  if (c.jogosNaoRegistrados > 0)
                    _itemChecklist(
                      '${c.jogosNaoRegistrados} ${c.jogosNaoRegistrados == 1 ? 'jogo não registrado' : 'jogos não registrados'} · fora do prêmio, devolução registrada',
                      alerta: true,
                    ),
                  if (c.codigoPublico != null)
                    _itemChecklist('Lista selada · ${c.codigoPublico}'),
                  _itemChecklist(
                    '${c.fotosComHash} ${c.fotosComHash == 1 ? 'foto com hash' : 'fotos com hash'}',
                  ),
                  _itemChecklist(
                    '${c.cotasPagas} ${c.cotasPagas == 1 ? 'cota paga' : 'cotas pagas'} · ${formatarCentavos(c.totalPagoCt)}',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _itemChecklist(String texto, {bool alerta = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        texto,
        style: TextStyle(
          color: alerta ? CoresCotaCerta.vermelho : CoresCotaCerta.tinta,
          fontWeight: alerta ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
    );
  }
}
