import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../../convite/textos_convite.dart';
import '../estado/fechamento_providers.dart';

/// Mensagem pronta de WhatsApp para o grupo após o selo (F08.13, D-04).
String textoAvisoSelo(String nomeBolao, String codigo, int jogos) =>
    'Os jogos do bolão $nomeBolao estão selados: $jogos jogos, código $codigo. Confira no Cota Certa.';

String _horaSp(DateTime instante) {
  final dh = formatarDataHora(instante);
  final partes = dh.split(' ');
  return partes.length > 1 ? partes[1] : dh;
}

/// E03 — Lista selada (`/bolao/:id/selado`).
class TelaListaSelada extends ConsumerWidget {
  const TelaListaSelada({super.key, required this.bolaoId});

  final String bolaoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(listaSeladaProvider(bolaoId));
    final selada = estado.value;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: CoresCotaCerta.nuvem,
        leading: IconButton(
          tooltip: 'Voltar',
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/bolao/$bolaoId');
            }
          },
        ),
        title: const Text('Lista selada', style: TextStyle(fontSize: 16)),
      ),
      body: SafeArea(
        child: selada != null
            ? SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: CoresCotaCerta.tinta,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Código público do selo',
                            style: TextStyle(color: Color(0xFFA9BDB5), fontSize: 13),
                          ),
                          const SizedBox(height: 6),
                          SelectableText(
                            selada.codigoPublico,
                            style: const TextStyle(
                              fontFamily: 'ClashDisplay',
                              fontWeight: FontWeight.w700,
                              fontSize: 34,
                              color: CoresCotaCerta.menta,
                              letterSpacing: 1.5,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            selada.origem == 'automatico'
                                ? 'Selado automaticamente às ${_horaSp(selada.seladaEm)}'
                                : 'Selado por você às ${_horaSp(selada.seladaEm)}',
                            style: const TextStyle(color: CoresCotaCerta.nuvem, fontSize: 15),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${selada.jogos.length} ${selada.jogos.length == 1 ? 'jogo' : 'jogos'} · ${formatarCentavos(selada.custoCt)}',
                            style: const TextStyle(
                              color: CoresCotaCerta.nuvem,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    const FaixaAviso(
                      'Ninguém, nem o organizador, troca um jogo sem que todos vejam.',
                      tipo: TipoFaixa.info,
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: CoresCotaCerta.papel,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: CoresCotaCerta.linha),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Semente revelada',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: CoresCotaCerta.textoSecundario,
                            ),
                          ),
                          const SizedBox(height: 4),
                          SelectableText(
                            selada.sementeHex,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: () {
                        final texto = textoAvisoSelo(
                          selada.nomeBolao.isEmpty ? 'Bolão' : selada.nomeBolao,
                          selada.codigoPublico,
                          selada.jogos.length,
                        );
                        ref.read(compartilharWhatsAppProvider)(texto);
                      },
                      icon: const Icon(Icons.send, size: 18),
                      label: const Text('Avisar o grupo no WhatsApp'),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: () => context.go('/bolao/$bolaoId/registro/volante'),
                      child: const Text('Ir para a folha da lotérica'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => context.push(
                        Uri(path: '/verificar', queryParameters: {'selo': selada.hash}).toString(),
                      ),
                      child: const Text('Verificar'),
                    ),
                  ],
                ),
              )
            : estado.hasError
            ? Padding(
                padding: const EdgeInsets.all(20),
                child: FaixaAviso(
                  estado.error is ErroApp
                      ? (estado.error! as ErroApp).mensagem
                      : mensagemDoCodigo('erro_inesperado'),
                  tipo: TipoFaixa.erro,
                ),
              )
            : const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}
