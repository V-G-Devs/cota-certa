import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../estado/pagamentos_providers.dart';

/// Diálogo para registrar devolução feita pelo organizador fora do app (X15 mínima, F06.8).
class DialogoRegistrarDevolucao extends ConsumerStatefulWidget {
  const DialogoRegistrarDevolucao({
    super.key,
    required this.ajusteId,
    required this.nomeCurto,
    required this.valorSugeridoCt,
  });

  final String ajusteId;
  final String nomeCurto;
  final int valorSugeridoCt;

  @override
  ConsumerState<DialogoRegistrarDevolucao> createState() => _DialogoRegistrarDevolucaoState();
}

class _DialogoRegistrarDevolucaoState extends ConsumerState<DialogoRegistrarDevolucao> {
  late final TextEditingController _valor;
  bool _enviando = false;

  /// Chave de idempotência da ação: criada uma vez e reenviada se a pessoa repetir depois de uma
  /// falha de rede, para o servidor não registrar a devolução duas vezes. Valor novo é outra ação.
  String _chave = const Uuid().v4();
  int? _centavosDaChave;
  String? _erro;

  @override
  void initState() {
    super.initState();
    final reais = widget.valorSugeridoCt ~/ 100;
    final cents = (widget.valorSugeridoCt % 100).toString().padLeft(2, '0');
    _valor = TextEditingController(text: '$reais,$cents');
  }

  @override
  void dispose() {
    _valor.dispose();
    super.dispose();
  }

  int? _lerCentavos(String texto) {
    final limpo = texto.trim().replaceAll('R\$', '').replaceAll('.', '').replaceAll(' ', '');
    if (limpo.isEmpty) return null;
    final partes = limpo.split(',');
    if (partes.length > 2) return null;
    final reais = int.tryParse(partes[0]);
    if (reais == null || reais < 0) return null;
    final centsStr = partes.length == 2 ? partes[1].padRight(2, '0').substring(0, 2) : '00';
    final cents = int.tryParse(centsStr);
    if (cents == null || cents < 0) return null;
    return reais * 100 + cents;
  }

  Future<void> _registrar() async {
    final centavos = _lerCentavos(_valor.text);
    if (centavos == null || centavos <= 0) {
      setState(() => _erro = 'Informe um valor válido.');
      return;
    }
    if (_centavosDaChave != null && _centavosDaChave != centavos) {
      _chave = const Uuid().v4();
    }
    _centavosDaChave = centavos;
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      await ref.read(pagamentosRepositorioProvider).registrarDevolucao(
            widget.ajusteId,
            centavos,
            _chave,
          );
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
      title: const Text('Registrar devolução'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Devolva pelo seu banco para ${widget.nomeCurto} e registre aqui (${formatarCentavos(widget.valorSugeridoCt)}).',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _valor,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Valor devolvido (R\$)', hintText: '25,00'),
          ),
          if (_erro != null) ...[
            const SizedBox(height: 8),
            Text(_erro!, style: const TextStyle(color: CoresCotaCerta.vermelho)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _enviando ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _enviando ? null : _registrar,
          child: Text(_enviando ? 'Registrando...' : 'Registrar devolução'),
        ),
      ],
    );
  }
}
