import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../resultado/estado/resultado_providers.dart';
import '../estado/rateio_providers.dart';

class TelaG06Encerrado extends ConsumerWidget {
  const TelaG06Encerrado({super.key, required this.bolaoId});

  final String bolaoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rateio = ref.watch(rateioProvider(bolaoId));
    final resultado = ref.watch(resultadoBolaoProvider(bolaoId));
    final erro = rateio.error ?? resultado.error;
    final divisao = rateio.value;
    final sorteio = resultado.value;
    final tema = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Resumo do bolão')),
      body: SafeArea(
        child: erro != null
            ? Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    FaixaAviso(
                      erro is ErroApp
                          ? erro.mensagem
                          : mensagemDoCodigo('erro_inesperado'),
                      tipo: TipoFaixa.erro,
                    ),
                    FilledButton(
                      onPressed: () {
                        ref.invalidate(rateioProvider(bolaoId));
                        ref.invalidate(resultadoBolaoProvider(bolaoId));
                      },
                      child: const Text('Tentar de novo'),
                    ),
                  ],
                ),
              )
            : divisao == null || sorteio == null
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (divisao.estadoBolao != 'encerrado' &&
                        sorteio.estadoBolao != 'encerrado')
                      FilledButton(
                        onPressed: () =>
                            context.go('/bolao/$bolaoId/resultado'),
                        child: const Text('Acompanhar o bolão'),
                      )
                    else ...[
                      Text('Bolão encerrado', style: tema.headlineSmall),
                      const SizedBox(height: 16),
                      Text('${sorteio.contagem.cotasPagas} cotas pagas'),
                      Text(
                        '${sorteio.contagem.jogosRegistrados} jogos realizados',
                      ),
                      Text(
                        '${formatarCentavos(divisao.custoRegistradoCt)} apostados',
                      ),
                      if (sorteio.contagem.codigoPublico case final codigo?)
                        Text('Código do selo $codigo'),
                      const SizedBox(height: 16),
                      if (sorteio.resultado case final oficial?) ...[
                        Text('Dezenas sorteadas', style: tema.titleMedium),
                        Text(
                          oficial.dezenas
                              .map((d) => d.toString().padLeft(2, '0'))
                              .join(' · '),
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (divisao.confirmado) ...[
                        Text('Divisão do prêmio', style: tema.titleLarge),
                        if (divisao.recebidoCt case final recebido?)
                          Text(
                            'Líquido recebido ${formatarCentavos(recebido)}',
                          ),
                        for (final p in divisao.porParticipante)
                          Text(
                            '${p.nomeCurto} · ${p.cotas} ${p.cotas == 1 ? 'cota' : 'cotas'} · ${formatarCentavos(p.valorCt)}',
                          ),
                        Text(divisao.regra),
                        if (divisao.resumoRepasses case final resumo?)
                          Text(
                            '${resumo.confirmados} de ${resumo.total} confirmaram'
                            '${resumo.naoConfirmados == 0 ? '' : ' · ${resumo.naoConfirmados} não confirmado${resumo.naoConfirmados == 1 ? '' : 's'} pelo participante'}',
                          ),
                      ] else
                        Text('Sem prêmio', style: tema.titleMedium),
                    ],
                    const SizedBox(height: 20),
                    OutlinedButton(
                      onPressed: () => context.go('/'),
                      child: const Text('Voltar ao início'),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
