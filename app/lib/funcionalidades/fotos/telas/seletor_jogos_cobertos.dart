import 'package:material_ui/material_ui.dart';

import '../../../nucleo/tema.dart';
import '../dados/modelos.dart';

/// Seleciona quais jogos da lista selada aparecem nesta foto (por faixa de ordens ou individualmente).
class SeletorJogosCobertos extends StatefulWidget {
  const SeletorJogosCobertos({
    super.key,
    required this.jogos,
    required this.selecionados,
    required this.onChanged,
  });

  final List<JogoCobertura> jogos;
  final List<String> selecionados;
  final ValueChanged<List<String>> onChanged;

  @override
  State<SeletorJogosCobertos> createState() => _SeletorJogosCobertosState();
}

class _SeletorJogosCobertosState extends State<SeletorJogosCobertos> {
  final _deController = TextEditingController();
  final _ateController = TextEditingController();

  @override
  void dispose() {
    _deController.dispose();
    _ateController.dispose();
    super.dispose();
  }

  void _aplicarFaixa() {
    final de = int.tryParse(_deController.text.trim());
    final ate = int.tryParse(_ateController.text.trim());
    if (de == null || ate == null || de < 1 || ate < de) return;
    final ids = [
      for (final j in widget.jogos)
        if (j.ordem >= de && j.ordem <= ate) j.jogoId,
    ];
    widget.onChanged(ids);
  }

  void _alternarJogo(String jogoId) {
    final atuais = widget.selecionados.toSet();
    if (atuais.contains(jogoId)) {
      atuais.remove(jogoId);
    } else {
      atuais.add(jogoId);
    }
    final ordenados = [
      for (final j in widget.jogos)
        if (atuais.contains(j.jogoId)) j.jogoId,
    ];
    widget.onChanged(ordenados);
  }

  @override
  Widget build(BuildContext context) {
    final selecionadosSet = widget.selecionados.toSet();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Quais jogos estão nesta foto?',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('faixa_de'),
                controller: _deController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Do jogo',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                key: const Key('faixa_ate'),
                controller: _ateController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Até o jogo',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: _aplicarFaixa,
              child: const Text('Aplicar faixa'),
            ),
          ],
        ),
        if (widget.jogos.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final j in widget.jogos.take(30))
                FilterChip(
                  label: Text('#${j.ordem}'),
                  selected: selecionadosSet.contains(j.jogoId),
                  backgroundColor: j.coberto ? CoresCotaCerta.nuvem : null,
                  onSelected: (_) => _alternarJogo(j.jogoId),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
