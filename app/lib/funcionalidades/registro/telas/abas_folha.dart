import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../dados/modelos.dart';
import '../estado/registro_providers.dart';

/// PGX-455: plural certo e sem "aba" fora da Web.
String textoMarcacoesPendentes(int n, {bool web = kIsWeb}) =>
    '${plural(n, 'marcação', 'marcações')} aguardando envio. '
    '${web ? 'Mantenha esta aba aberta.' : 'Mantenha o app aberto.'}';

enum AbaFolha {
  volante('Volante', 'volante'),
  digitacao('Digitação', 'digitacao'),
  pdf('PDF', 'pdf');

  const AbaFolha(this.rotulo, this.rota);
  final String rotulo;
  final String rota;
}

class AbasFolha extends StatelessWidget {
  const AbasFolha({
    super.key,
    required this.bolaoId,
    required this.atual,
    this.ordem,
  });
  final String bolaoId;
  final AbaFolha atual;
  final int? ordem;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      for (final aba in AbaFolha.values)
        ChoiceChip(
          label: Text(aba.rotulo),
          selected: aba == atual,
          onSelected: aba == atual
              ? null
              : (_) {
                  final jogo = ordem == null ? '' : '?jogo=$ordem';
                  context.go('/bolao/$bolaoId/registro/${aba.rota}$jogo');
                },
        ),
    ],
  );
}

class PaginaFolha extends ConsumerWidget {
  const PaginaFolha({
    super.key,
    required this.bolaoId,
    required this.aba,
    required this.conteudo,
    this.ordem,
  });

  final String bolaoId;
  final AbaFolha aba;
  final int? ordem;
  final List<Widget> Function(FolhaRegistro) conteudo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(folhaProvider(bolaoId));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Folha da lotérica'),
        leading: IconButton(
          tooltip: 'Voltar',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/bolao/$bolaoId/selado'),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
              children: [
                AbasFolha(bolaoId: bolaoId, atual: aba, ordem: ordem),
                const SizedBox(height: 12),
                ...estado.when(
                  data: (folha) => [
                    if (folha.offline)
                      const FaixaAviso(
                        'Sem conexão. As marcações serão enviadas quando a rede voltar.',
                        tipo: TipoFaixa.info,
                      ),
                    if (folha.pendentes > 0)
                      FaixaAviso(textoMarcacoesPendentes(folha.pendentes), tipo: TipoFaixa.info),
                    if (folha.mensagem case final mensagem?)
                      FaixaAviso(mensagem, tipo: TipoFaixa.erro),
                    ...conteudo(folha),
                  ],
                  loading: () => const [
                    Center(child: CircularProgressIndicator()),
                  ],
                  error: (erro, _) => [
                    FaixaAviso(
                      erro is ErroApp
                          ? erro.mensagem
                          : mensagemDoCodigo('erro_inesperado'),
                      tipo: TipoFaixa.erro,
                    ),
                    TextButton(
                      onPressed: () => ref.invalidate(folhaProvider(bolaoId)),
                      child: const Text('Tentar de novo'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

int indiceJogoNaFolha(FolhaRegistro folha, int? ordem) {
  if (ordem != null) {
    final indice = folha.jogos.indexWhere((jogo) => jogo.ordem == ordem);
    if (indice >= 0) return indice;
  }
  final pendente = folha.jogos.indexWhere(
    (jogo) => !jogo.registrado && jogo.status != 'nao_registrado',
  );
  return pendente < 0 ? 0 : pendente;
}

String numeroNaFolha(int numero) => numero.toString().padLeft(2, '0');

class BolaFolha extends StatelessWidget {
  const BolaFolha(
    this.numero, {
    super.key,
    this.destacada = true,
    this.tamanho = 44,
  });
  final int numero;
  final bool destacada;
  final double tamanho;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: destacada,
    child: Container(
      width: tamanho,
      height: tamanho,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: destacada ? CoresCotaCerta.menta : CoresCotaCerta.papel,
        border: Border.all(
          color: destacada ? CoresCotaCerta.tinta : CoresCotaCerta.linha,
        ),
      ),
      child: Text(
        numeroNaFolha(numero),
        style: TextStyle(
          fontSize: tamanho > 60 ? 28 : 15,
          color: CoresCotaCerta.tinta,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

class NavegarJogoFolha extends StatelessWidget {
  const NavegarJogoFolha({
    super.key,
    required this.anterior,
    required this.proximo,
  });
  final VoidCallback? anterior;
  final VoidCallback? proximo;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      OutlinedButton(onPressed: anterior, child: const Text('Jogo anterior')),
      OutlinedButton(onPressed: proximo, child: const Text('Próximo jogo')),
    ],
  );
}
