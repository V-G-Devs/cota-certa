import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/barra_inferior.dart';
import '../../../nucleo/formatacao.dart';
import '../../conta/estado/minha_conta.dart';
import '../../fechamento/dados/modelos.dart';
import '../../fechamento/estado/fechamento_providers.dart';
import '../../inicio/estado/meus_boloes.dart';
import '../../pagamentos/estado/pagamentos_providers.dart';

class TelaCarteira extends ConsumerWidget {
  const TelaCarteira({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final boloes = ref.watch(meusBoloesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Carteira de bilhetes')),
      bottomNavigationBar: BarraInferior(
        destinos: ref.watch(destinosBarraProvider),
        rotaAtual: '/bilhetes',
      ),
      body: boloes.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(meusBoloesProvider),
            child: const Text(
              'Não foi possível abrir a carteira. Tentar de novo',
            ),
          ),
        ),
        data: (lista) {
          final visiveis = lista
              .where(
                (b) =>
                    b.estado != 'rascunho' &&
                    (b.papel == 'participante' || b.papel == 'organizador'),
              )
              .toList(growable: false);
          if (visiveis.isEmpty) {
            return const Center(child: Text('Nenhum bolão na carteira.'));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: visiveis.length,
            itemBuilder: (context, indice) =>
                _BolaoNaCarteira(bolao: visiveis[indice]),
          );
        },
      ),
    );
  }
}

class _BolaoNaCarteira extends ConsumerWidget {
  const _BolaoNaCarteira({required this.bolao});
  final BolaoResumo bolao;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final perfilId = ref.watch(minhaContaProvider).asData?.value?.perfilId;
    final consulta = devolucoesProvider(bolao.bolaoId);
    final devolucoes = perfilId == null ? null : ref.watch(consulta);
    final parcelas = parcelasDoTitular(
      devolucoes?.asData?.value ?? const [],
      perfilId ?? '',
      somenteTitularNaRpc: bolao.papel == 'participante',
    ).toList(growable: false);
    // PGX-462: caminho de volta ao Pix de quem reservou e fechou a tela sem pagar.
    final reservaPendente = ref.watch(minhaReservaPendenteProvider(bolao.bolaoId)).asData?.value;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(bolao.nome, style: Theme.of(context).textTheme.titleMedium),
            Text(bolao.concursoNome),
            if (devolucoes?.isLoading == true) const LinearProgressIndicator(),
            if (devolucoes?.hasError == true)
              TextButton(
                onPressed: () => ref.invalidate(consulta),
                child: const Text('Tentar carregar as devoluções de novo'),
              ),
            if (parcelas.isNotEmpty) ...[
              const Divider(),
              Text(
                'Sua devolução',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              for (final parcela in parcelas)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(OrigemDevolucao.doTipo(parcela.tipo).rotulo),
                  subtitle: Text(
                    [
                      if (parcela.cotaNumero case final numero?) 'Cota $numero',
                      if (parcela.estado == 'cancelado')
                        'Devolução cancelada'
                      else
                        'Devido ${formatarCentavos(parcela.valorDevidoCt)} · devolvido ${formatarCentavos(parcela.valorDevolvidoCt)}',
                    ].join(' · '),
                  ),
                ),
            ],
            Wrap(
              spacing: 8,
              children: [
                if (reservaPendente != null)
                  FilledButton(
                    onPressed: () => context.push('/bolao/${bolao.bolaoId}/pix/$reservaPendente'),
                    child: const Text('Pagar minha cota'),
                  ),
                if (bolao.estado == 'aberto')
                  OutlinedButton(
                    onPressed: () => context.push('/bolao/${bolao.bolaoId}/sugerir'),
                    child: const Text('Sugerir números'),
                  ),
                TextButton(
                  onPressed: () =>
                      context.push('/bolao/${bolao.bolaoId}/transparencia'),
                  child: const Text('Ver bolão'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
