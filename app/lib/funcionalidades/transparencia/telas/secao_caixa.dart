import 'package:material_ui/material_ui.dart';

import '../../../nucleo/formatacao.dart';
import '../dados/transparencia_repositorio.dart';

class SecaoCaixa extends StatelessWidget {
  const SecaoCaixa(this.caixa, {super.key});
  final Map<String, dynamic> caixa;

  @override
  Widget build(BuildContext context) {
    final devolucoes = caixa['devolucoes'] as Map<String, dynamic>? ?? const {};
    final premio = caixa['premio'] as Map<String, dynamic>? ?? const {};
    final totais = {
      'Entradas': caixa['entradas_ct'],
      'Taxas': caixa['taxas_ct'],
      'Orçamento dos jogos': caixa['orcamento_ct'],
      'Custo planejado': caixa['custo_planejado_ct'],
      'Custo registrado': caixa['custo_registrado_ct'],
      'Sobra do orçamento': caixa['sobra_ct'],
      'Devoluções devidas': devolucoes['devido_ct'],
      'Devoluções registradas': devolucoes['registrado_ct'],
      'Prêmio recebido': premio['recebido_ct'],
      'Repasses a pagar': premio['a_pagar_ct'],
      'Repasses enviados': premio['repassado_ct'],
      'Repasses confirmados': premio['confirmado_ct'],
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Caixa do bolão', style: Theme.of(context).textTheme.titleLarge),
        if (caixa.isEmpty) const Text('Ainda não há movimentações.'),
        for (final item in totais.entries)
          if (item.value case final int valor)
            // PGX-456: com fonte grande o valor desce para a linha de baixo, sem espremer o rótulo.
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                children: [
                  Text(item.key),
                  Text(formatarCentavos(valor), style: const TextStyle(fontWeight: FontWeight.w600)),
                ],
              ),
            ),
        if (objetos(caixa['linhas']).isNotEmpty) ...[
          const Divider(),
          Text('Movimentações', style: Theme.of(context).textTheme.titleMedium),
          for (final linha in objetos(caixa['linhas']))
            ListTile(
              title: Text(linha['descricao'] as String),
              subtitle: Text(
                formatarDataHora(DateTime.parse(linha['em'] as String)),
              ),
              trailing: Text(formatarCentavos(linha['valor_ct'] as int)),
            ),
        ],
      ],
    );
  }
}
