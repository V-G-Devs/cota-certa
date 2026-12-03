import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/idempotencia.dart';
import '../../../nucleo/tema.dart';
import '../estado/pagamentos_providers.dart';

/// Opção de participante destino na transferência de cota.
class ParticipanteOpcao {
  final String id;
  final String nomeCurto;
  const ParticipanteOpcao({required this.id, required this.nomeCurto});
}

/// Opção de cota paga do titular atual.
class CotaOpcao {
  final String id;
  final int numero;
  const CotaOpcao({required this.id, required this.numero});
}

/// Diálogo de transferência de cota até o sorteio (D-13.30).
class DialogoTransferirCota extends ConsumerStatefulWidget {
  const DialogoTransferirCota({
    super.key,
    required this.cotas,
    required this.participantes,
  });

  final List<CotaOpcao> cotas;
  final List<ParticipanteOpcao> participantes;

  @override
  ConsumerState<DialogoTransferirCota> createState() => _DialogoTransferirCotaState();
}

class _DialogoTransferirCotaState extends ConsumerState<DialogoTransferirCota> {
  static const _avisoTransferencia =
      'O acerto de dinheiro entre vocês é fora do app. O prêmio vai para quem for o titular no momento do sorteio.';

  late String? _cotaId;
  late String? _novoParticipanteId;
  final _motivo = TextEditingController();
  bool _enviando = false;
  String? _erro;

  /// Uma chave por ação, reenviada se a pessoa repetir depois de falha de rede.
  final _chaves = ChavesDeAcao();

  @override
  void initState() {
    super.initState();
    _cotaId = widget.cotas.isNotEmpty ? widget.cotas.first.id : null;
    _novoParticipanteId = widget.participantes.isNotEmpty ? widget.participantes.first.id : null;
  }

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  Future<void> _confirmar() async {
    if (_cotaId == null || _novoParticipanteId == null) {
      setState(() => _erro = 'Escolha a cota e o novo titular.');
      return;
    }
    setState(() {
      _enviando = true;
      _erro = null;
    });
    final motivo = _motivo.text.trim();
    final acao = 'transferir:$_cotaId:$_novoParticipanteId:$motivo';
    try {
      await ref.read(pagamentosRepositorioProvider).transferirCota(
            _cotaId!,
            _novoParticipanteId!,
            motivo,
            _chaves.para(acao),
          );
      _chaves.concluir(acao);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ErroApp catch (e) {
      if (!mounted) return;
      setState(() => _erro = e.mensagem);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Transferir cota'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(_avisoTransferencia),
            const SizedBox(height: 12),
            if (widget.cotas.isNotEmpty)
              DropdownButtonFormField<String>(
                initialValue: _cotaId,
                decoration: const InputDecoration(labelText: 'Cota'),
                items: [
                  for (final c in widget.cotas)
                    DropdownMenuItem(value: c.id, child: Text('Cota nº ${c.numero}')),
                ],
                onChanged: (v) => setState(() => _cotaId = v),
              ),
            const SizedBox(height: 12),
            if (widget.participantes.isNotEmpty)
              DropdownButtonFormField<String>(
                initialValue: _novoParticipanteId,
                decoration: const InputDecoration(labelText: 'Novo titular'),
                items: [
                  for (final p in widget.participantes)
                    DropdownMenuItem(value: p.id, child: Text(p.nomeCurto)),
                ],
                onChanged: (v) => setState(() => _novoParticipanteId = v),
              )
            else
              const Text('Não há outro participante ativo neste bolão.'),
            const SizedBox(height: 12),
            TextField(
              controller: _motivo,
              decoration: const InputDecoration(labelText: 'Motivo (opcional)'),
            ),
            if (_erro != null) ...[
              const SizedBox(height: 8),
              Text(_erro!, style: const TextStyle(color: CoresCotaCerta.vermelho)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _enviando ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: (_enviando || widget.participantes.isEmpty || widget.cotas.isEmpty) ? null : _confirmar,
          child: Text(_enviando ? 'Transferindo...' : 'Confirmar transferência'),
        ),
      ],
    );
  }
}
