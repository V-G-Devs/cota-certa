import 'package:material_ui/material_ui.dart';

import '../../../nucleo/formatacao.dart';

/// Diálogo "Marcar divergente" da D03 (PGX-460).
///
/// Os controllers vivem no estado do diálogo e só são descartados no `dispose`, depois da
/// animação de saída: descartá-los logo após o `showDialog` derrubava o app.
class DialogoMarcarDivergente extends StatefulWidget {
  const DialogoMarcarDivergente({super.key});

  @override
  State<DialogoMarcarDivergente> createState() => _DialogoMarcarDivergenteState();
}

class _DialogoMarcarDivergenteState extends State<DialogoMarcarDivergente> {
  final _valor = TextEditingController();
  final _nota = TextEditingController();
  String? _erro;

  @override
  void dispose() {
    _valor.dispose();
    _nota.dispose();
    super.dispose();
  }

  void _confirmar() {
    final centavos = lerCentavos(_valor.text);
    if (centavos == null || centavos <= 0) {
      setState(() => _erro = 'Informe o valor recebido em reais.');
      return;
    }
    Navigator.of(context).pop((valorCt: centavos, nota: _nota.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Marcar divergente'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('divergente_valor'),
            controller: _valor,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Valor recebido (R\$)',
              hintText: '25,00',
              errorText: _erro,
            ),
            onSubmitted: (_) => _confirmar(),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('divergente_nota'),
            controller: _nota,
            decoration: const InputDecoration(labelText: 'Nota'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
        FilledButton(onPressed: _confirmar, child: const Text('Confirmar')),
      ],
    );
  }
}
