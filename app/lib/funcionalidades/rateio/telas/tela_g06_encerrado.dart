import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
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
      appBar: AppBar(
        leading: VoltarOuIr('/bolao/$bolaoId'),
        title: const Text('Resumo do bolão'),
      ),
      body: CorpoLimitado(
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
                      // PGX-426: blocos em cartões, como G01 a G05.
                      Text('Bolão encerrado', style: tema.headlineSmall),
                      const SizedBox(height: 16),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            children: [
                              _Linha('Cotas pagas', '${sorteio.contagem.cotasPagas}'),
                              _Linha('Jogos realizados', '${sorteio.contagem.jogosRegistrados}'),
                              _Linha('Apostado', formatarCentavos(divisao.custoRegistradoCt)),
                              if (sorteio.contagem.codigoPublico case final codigo?)
                                _Linha('Código do selo', codigo),
                            ],
                          ),
                        ),
                      ),
                      if (sorteio.resultado case final oficial?) ...[
                        const SizedBox(height: 12),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Dezenas sorteadas', style: tema.titleMedium),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final d in oficial.dezenas)
                                      Container(
                                        width: 40,
                                        height: 40,
                                        alignment: Alignment.center,
                                        decoration: const BoxDecoration(
                                          color: CoresCotaCerta.ouro,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Text(
                                          d.toString().padLeft(2, '0'),
                                          style: const TextStyle(
                                            color: CoresCotaCerta.tinta,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (divisao.confirmado)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Divisão do prêmio', style: tema.titleLarge),
                                if (divisao.recebidoCt case final recebido?) ...[
                                  const SizedBox(height: 4),
                                  Text('Líquido recebido ${formatarCentavos(recebido)}'),
                                ],
                                const Divider(height: 24),
                                for (final p in divisao.porParticipante)
                                  _Linha(
                                    '${p.nomeCurto} · ${p.cotas} ${p.cotas == 1 ? 'cota' : 'cotas'}',
                                    formatarCentavos(p.valorCt),
                                  ),
                                const Divider(height: 24),
                                Text(
                                  divisao.regra,
                                  style: const TextStyle(
                                    color: CoresCotaCerta.textoSecundario,
                                    fontSize: 13,
                                  ),
                                ),
                                if (divisao.resumoRepasses case final resumo?) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    '${resumo.confirmados} de ${resumo.total} confirmaram'
                                    '${resumo.naoConfirmados == 0 ? '' : ' · ${resumo.naoConfirmados} não confirmado${resumo.naoConfirmados == 1 ? '' : 's'} pelo participante'}',
                                    style: const TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        )
                      else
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

/// Rótulo à esquerda e valor à direita.
class _Linha extends StatelessWidget {
  const _Linha(this.rotulo, this.valor);

  final String rotulo;
  final String valor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(rotulo)),
          const SizedBox(width: 12),
          Text(valor, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
