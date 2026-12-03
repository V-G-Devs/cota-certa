import 'package:material_ui/material_ui.dart';

import '../../../nucleo/tema.dart';

/// Grade interativa de dezenas `01` a `60` com área de toque >= 44 px e rótulo de acessibilidade.
class GradeDezenas extends StatelessWidget {
  const GradeDezenas({
    super.key,
    required this.selecionadas,
    required this.onAlternar,
    this.maximo = 6,
    this.somenteLeitura = false,
  });

  final Set<int> selecionadas;
  final ValueChanged<int>? onAlternar;
  final int maximo;
  final bool somenteLeitura;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 6,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1,
      ),
      itemCount: 60,
      itemBuilder: (context, index) {
        final numero = index + 1;
        final texto = numero.toString().padLeft(2, '0');
        final ativa = selecionadas.contains(numero);
        final rotulo = ativa ? 'Dezena $texto, selecionada' : 'Dezena $texto';
        final podeTocar = !somenteLeitura && onAlternar != null;

        return Semantics(
          button: podeTocar,
          selected: ativa,
          label: rotulo,
          excludeSemantics: true,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            child: InkWell(
              onTap: podeTocar ? () => onAlternar!(numero) : null,
              borderRadius: BorderRadius.circular(999),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: ativa ? CoresCotaCerta.esmeralda : CoresCotaCerta.papel,
                  border: Border.all(
                    color: ativa ? CoresCotaCerta.esmeralda : CoresCotaCerta.linha,
                    width: 1.5,
                  ),
                ),
                child: Center(
                  child: Text(
                    texto,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: ativa ? CoresCotaCerta.papel : CoresCotaCerta.tinta,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
