import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/tema.dart';
import '../dados/modelos.dart';
import '../estado/criar_bolao_provider.dart';

/// Moldura dos passos do assistente (canvas B01–B05): voltar, "Passo N de 4", título, conteúdo
/// rolável e o botão principal fixo embaixo.
class EstruturaPasso extends StatelessWidget {
  const EstruturaPasso({
    super.key,
    required this.passo,
    required this.titulo,
    this.subtitulo,
    required this.voltarPara,
    required this.filhos,
    required this.botao,
    this.aviso,
  });
  final int passo;
  final String titulo;
  final String? subtitulo;
  final String voltarPara;
  final List<Widget> filhos;
  final Widget botao;

  /// Aviso mostrado logo acima do botão (ex.: por que o Continuar está desativado).
  final Widget? aviso;

  /// PGX-470: abaixo desta altura (paisagem com teclado, fonte grande) o botão rola junto com o
  /// conteúdo em vez de ficar fixo e esconder o campo.
  static const alturaMinimaBotaoFixo = 260.0;

  List<Widget> _cabecalho() => [
        Semantics(
          header: true,
          child: Text(
            titulo,
            style: const TextStyle(
              fontFamily: 'ClashDisplay',
              fontWeight: FontWeight.w600,
              fontSize: 28,
              height: 1.1,
              color: CoresCotaCerta.tinta,
            ),
          ),
        ),
        if (subtitulo != null) ...[
          const SizedBox(height: 6),
          Text(subtitulo!, style: const TextStyle(color: CoresCotaCerta.textoSecundario)),
        ],
        const SizedBox(height: 20),
      ];

  List<Widget> _rodape() => [
        if (aviso != null) ...[aviso!, const SizedBox(height: 8)],
        botao,
      ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          backgroundColor: CoresCotaCerta.nuvem,
          leading: IconButton(
            tooltip: 'Voltar',
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.go(voltarPara),
          ),
          title: Text('Passo $passo de 4', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(4),
            child: LinearProgressIndicator(
              value: passo / 4,
              semanticsLabel: 'Progresso do assistente',
              color: CoresCotaCerta.esmeralda,
              backgroundColor: CoresCotaCerta.linha,
            ),
          ),
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, restricoes) {
              if (restricoes.maxHeight < alturaMinimaBotaoFixo) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [..._cabecalho(), ...filhos, const SizedBox(height: 16), ..._rodape()],
                  ),
                );
              }
              return Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [..._cabecalho(), ...filhos],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _rodape(),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      );
}

/// Botão principal do passo; mostra o progresso enquanto salva.
class BotaoPasso extends StatelessWidget {
  const BotaoPasso({super.key, required this.chave, required this.rotulo, required this.aoTocar, this.salvando = false});
  final Key chave;
  final String rotulo;
  final VoidCallback? aoTocar;
  final bool salvando;

  @override
  Widget build(BuildContext context) => FilledButton(
        key: chave,
        onPressed: salvando ? null : aoTocar,
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        child: salvando
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : Text(rotulo),
      );
}

/// Título de seção dentro do passo.
class RotuloSecao extends StatelessWidget {
  const RotuloSecao(this.texto, {super.key});
  final String texto;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        child: Text(texto, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      );
}

/// Carrega o rascunho do assistente e mostra carregando/erro; com dados chama [construir].
class ComRascunho extends ConsumerWidget {
  const ComRascunho({super.key, required this.bolaoId, required this.construir, this.saidaSemDados});
  final String bolaoId;
  final Widget Function(RascunhoBolao rascunho) construir;

  /// PGX-471: rótulo e rota de uma saída extra quando o rascunho não carrega (ex.: B06 sem rede).
  final (String, String)? saidaSemDados;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(criarBolaoProvider(bolaoId));
    return switch (r) {
      AsyncData(:final value?) => construir(value),
      AsyncError(:final error) => Scaffold(
          appBar: AppBar(backgroundColor: CoresCotaCerta.nuvem, leading: const VoltarOuIr('/inicio')),
          body: EstadoErro(
            error is ErroApp ? error.mensagem : mensagemDoCodigo('erro_inesperado'),
            aoTentar: () => ref.invalidate(criarBolaoProvider(bolaoId)),
            saida: switch (saidaSemDados) {
              (final rotulo, final rota) => OutlinedButton(onPressed: () => context.go(rota), child: Text(rotulo)),
              null => null,
            },
          ),
        ),
      _ => const Scaffold(body: Center(child: CircularProgressIndicator())),
    };
  }
}
