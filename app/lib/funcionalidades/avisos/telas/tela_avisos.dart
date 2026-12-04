import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/barra_inferior.dart';
import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../dados/avisos_repositorio.dart';
import '../estado/avisos_providers.dart';
import 'ativar_notificacoes.dart';

/// Tela Avisos (`/avisos`, versão mínima — D-13.7).
class TelaAvisos extends ConsumerWidget {
  const TelaAvisos({super.key, this.cabecalhoNotificacoes});

  /// Atalho opcional exibido no topo (F14.8).
  final Widget? cabecalhoNotificacoes;

  Future<void> _abrirAviso(BuildContext context, WidgetRef ref, Aviso aviso) async {
    await ref.read(avisosProvider.notifier).marcarComoLida(aviso.id);
    if (!context.mounted) return;
    if (aviso.link.startsWith('/') && !aviso.link.startsWith('//')) {
      context.go(aviso.link);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final avisos = ref.watch(avisosProvider);
    final semConexao = ref.watch(avisosSemConexaoProvider);
    final carregandoMais = ref.watch(avisosCarregandoMaisProvider);
    final destinos = ref.watch(destinosBarraProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Avisos'),
        automaticallyImplyLeading: false,
        backgroundColor: CoresCotaCerta.nuvem,
      ),
      bottomNavigationBar: BarraInferior(destinos: destinos, rotaAtual: '/avisos'),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
              child: cabecalhoNotificacoes ?? const AtivarNotificacoes(ocultarSeAtivado: true),
            ),
            if (semConexao)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                child: FaixaAviso(
                  'Sem conexão',
                  tipo: TipoFaixa.alerta,
                  acao: TextButton(
                    onPressed: () => ref.read(avisosProvider.notifier).recarregar(),
                    child: const Text('Tentar novamente'),
                  ),
                ),
              ),
            Expanded(
              child: switch (avisos) {
                AsyncData(value: final lista) when lista.isEmpty => RefreshIndicator(
                  onRefresh: () => ref.read(avisosProvider.notifier).recarregar(),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 48, 20, 24),
                    children: const [
                      Icon(Icons.notifications_none, size: 44, color: CoresCotaCerta.textoSecundario),
                      SizedBox(height: 12),
                      Text(
                        'Nenhum aviso por aqui',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                      ),
                    ],
                  ),
                ),
                AsyncData(value: final lista) => NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    if (n.metrics.pixels >= n.metrics.maxScrollExtent - 200) {
                      ref.read(avisosProvider.notifier).carregarMais();
                    }
                    return false;
                  },
                  child: RefreshIndicator(
                    onRefresh: () => ref.read(avisosProvider.notifier).recarregar(),
                    child: ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                      itemCount: lista.length + (carregandoMais ? 1 : 0),
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        if (index >= lista.length) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: Center(child: CircularProgressIndicator()),
                          );
                        }
                        final aviso = lista[index];
                        return _CartaoAviso(
                          aviso: aviso,
                          aoTocar: () => _abrirAviso(context, ref, aviso),
                        );
                      },
                    ),
                  ),
                ),
                AsyncError(:final error) => Padding(
                  padding: const EdgeInsets.all(20),
                  child: FaixaAviso(
                    error is ErroApp && error.codigo == 'sem_conexao'
                        ? 'Sem conexão'
                        : error is ErroApp
                        ? error.mensagem
                        : mensagemDoCodigo('erro_inesperado'),
                    tipo: TipoFaixa.erro,
                    acao: TextButton(
                      onPressed: () => ref.invalidate(avisosProvider),
                      child: const Text('Tentar novamente'),
                    ),
                  ),
                ),
                _ => const Center(child: CircularProgressIndicator()),
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _CartaoAviso extends StatelessWidget {
  const _CartaoAviso({required this.aviso, required this.aoTocar});

  final Aviso aviso;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final naoLida = !aviso.lida;
    return Material(
      color: CoresCotaCerta.papel,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: aoTocar,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 6, right: 10),
                child: Semantics(
                  label: naoLida ? 'Não lido' : 'Lido',
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: naoLida ? CoresCotaCerta.esmeralda : Colors.transparent,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      aviso.titulo,
                      style: TextStyle(
                        fontWeight: naoLida ? FontWeight.w700 : FontWeight.w500,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      aviso.corpo,
                      style: const TextStyle(color: CoresCotaCerta.textoSecundario),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      formatarDataHora(aviso.criadaEm),
                      style: const TextStyle(fontSize: 12, color: CoresCotaCerta.textoSecundario),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
