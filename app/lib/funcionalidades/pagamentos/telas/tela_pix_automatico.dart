import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../nucleo/formatacao.dart';
import '../../../nucleo/relogio.dart';
import '../../../nucleo/tema.dart';
import '../dados/modelos.dart';
import '../estado/pagamentos_providers.dart';

/// Tela D02 — Pague sua cota no modo automático (F16.11, beta AbacatePay). Mesma rota da D01; a D01
/// abre esta quando a Edge responde `modo: automatico`. Sem "Já paguei": a confirmação vem do
/// webhook verificado ou da reconciliação, e chega aqui pelo Broadcast `pagamento_atualizado`.
class TelaPixAutomatico extends ConsumerStatefulWidget {
  const TelaPixAutomatico({super.key, required this.bolaoId, required this.reservaId, required this.pix});

  final String bolaoId;
  final String reservaId;
  final PixCota pix;

  @override
  ConsumerState<TelaPixAutomatico> createState() => _TelaPixAutomaticoState();
}

class _TelaPixAutomaticoState extends ConsumerState<TelaPixAutomatico> {
  static const _avisoPadrao = 'Confira no seu banco se o nome do recebedor é este antes de confirmar';
  static const _rodape = 'O Pix cai na conta AbacatePay do organizador. O Cota Certa não recebe nem guarda dinheiro.';

  /// Depois disso sem confirmação, mostra "Verificando pagamento…" e relê sem depender do Broadcast.
  static const _esperaVerificar = Duration(minutes: 2);
  static const _intervaloReler = Duration(seconds: 30);

  late final DateTime _aberta;
  Timer? _relogio;
  bool _copiado = false;

  ({String bolaoId, String reservaId}) get _args => (bolaoId: widget.bolaoId, reservaId: widget.reservaId);

  @override
  void initState() {
    super.initState();
    _aberta = ref.read(agoraProvider)();
    _relogio = Timer.periodic(const Duration(seconds: 1), (_) => _tique());
  }

  @override
  void dispose() {
    _relogio?.cancel();
    super.dispose();
  }

  DateTime get _agora => _aberta.add(Duration(seconds: _segundos));
  int _segundos = 0;

  void _tique() {
    if (!mounted) return;
    final confirmado = ref.read(estadoPagamentoProvider(_args)).value?.estado == 'confirmado';
    if (confirmado) {
      _relogio?.cancel();
      return;
    }
    setState(() => _segundos++);
    final passado = Duration(seconds: _segundos);
    if (passado >= _esperaVerificar && _segundos % _intervaloReler.inSeconds == 1) {
      ref.invalidate(estadoPagamentoProvider(_args));
    }
  }

  String _restante() {
    final diff = widget.pix.expiraEm.difference(_agora);
    if (diff.isNegative) return '00:00';
    String dois(int n) => n.toString().padLeft(2, '0');
    final h = diff.inHours;
    final mmss = '${dois(diff.inMinutes % 60)}:${dois(diff.inSeconds % 60)}';
    return h > 0 ? '${dois(h)}:$mmss' : mmss;
  }

  Future<void> _copiar() async {
    await Clipboard.setData(ClipboardData(text: widget.pix.brCode));
    if (mounted) setState(() => _copiado = true);
  }

  @override
  Widget build(BuildContext context) {
    final pix = widget.pix;
    final estado = ref.watch(estadoPagamentoProvider(_args)).value;
    final confirmado = (estado?.estado ?? pix.estado) == 'confirmado';
    final divergente = (estado?.estado ?? pix.estado) == 'divergente';
    // L-06: recebido fora do prazo fica 'confirmado' sem alocação, com devolução pendente.
    final foraDoPrazo = confirmado && estado != null && !estado.alocado;
    final verificando = Duration(seconds: _segundos) >= _esperaVerificar;

    return Scaffold(
      appBar: AppBar(title: const Text('Pagar cota')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Row(
                    children: [
                      const _Selo('Automático'),
                      const SizedBox(width: 12),
                      if (!confirmado)
                        Expanded(
                          child: Text(
                            'Pix válido por ${_restante()}',
                            textAlign: TextAlign.end,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    formatarCentavos(pix.valorCt),
                    style: Theme.of(context).textTheme.headlineMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Para: ${pix.nomeRecebedor} via AbacatePay',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(pix.avisoRecebedor ?? _avisoPadrao, style: const TextStyle(fontWeight: FontWeight.w500)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (foraDoPrazo)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: CoresCotaCerta.ouro.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        'Seu Pix chegou depois do prazo e não entrou no jogo. O organizador vai devolver pelo banco.',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    )
                  else if (confirmado)
                    Card(
                      color: CoresCotaCerta.menta.withValues(alpha: 0.2),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              estado?.confirmadoEm == null
                                  ? 'Pix recebido na conta do organizador · confirmado'
                                  : 'Pix recebido na conta do organizador · confirmado às '
                                        '${formatarDataHora(estado!.confirmadoEm!).split(' ').last}',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 12),
                            FilledButton(onPressed: () => context.go('/bilhetes'), child: const Text('Ver meu bilhete')),
                          ],
                        ),
                      ),
                    )
                  else ...[
                    if (divergente) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: CoresCotaCerta.vermelho.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text(
                          'O Pix chegou com valor diferente. Fale com o organizador.',
                          style: TextStyle(color: CoresCotaCerta.vermelho),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: CoresCotaCerta.papel,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: CoresCotaCerta.linha),
                        ),
                        child: QrImageView(data: pix.brCode, size: 220, backgroundColor: CoresCotaCerta.papel),
                      ),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: _copiar,
                      child: Text(_copiado ? 'Pix copiado' : 'Copiar Pix copia e cola'),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.hourglass_top, size: 18, color: CoresCotaCerta.textoSecundario),
                        const SizedBox(width: 10),
                        Text(verificando ? 'Verificando pagamento…' : 'Esperando seu Pix…'),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: const BoxDecoration(
                color: CoresCotaCerta.papel,
                border: Border(top: BorderSide(color: CoresCotaCerta.linha)),
              ),
              child: const Text(
                _rodape,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: CoresCotaCerta.textoSecundario),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Selo extends StatelessWidget {
  const _Selo(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: CoresCotaCerta.esmeralda, borderRadius: BorderRadius.circular(8)),
    child: Text(
      texto,
      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
    ),
  );
}
