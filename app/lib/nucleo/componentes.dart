import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'tema.dart';

enum TipoFaixa { erro, info, alerta, sucesso }

/// Faixa de aviso do kit (cc-banner). Erros são anunciados ao leitor de tela.
class FaixaAviso extends StatelessWidget {
  const FaixaAviso(this.texto, {super.key, this.tipo = TipoFaixa.info, this.acao});
  final String texto;
  final TipoFaixa tipo;
  final Widget? acao;

  @override
  Widget build(BuildContext context) {
    final (fundo, cor, icone) = switch (tipo) {
      TipoFaixa.erro => (const Color(0xFFFBE4E1), const Color(0xFF8E1D13), Icons.error_outline),
      TipoFaixa.alerta => (const Color(0xFFFCEFC9), const Color(0xFF6B4A00), Icons.warning_amber_rounded),
      TipoFaixa.info => (const Color(0xFFE3EDF9), const Color(0xFF174C8A), Icons.shield_outlined),
      TipoFaixa.sucesso => (const Color(0xFFDDF3E8), CoresCotaCerta.esmeraldaPressionada, Icons.check_circle_outline),
    };
    return Semantics(
      liveRegion: tipo == TipoFaixa.erro,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: fundo, borderRadius: BorderRadius.circular(16)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icone, size: 20, color: cor),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(texto, style: TextStyle(fontSize: 14, color: cor, fontWeight: FontWeight.w500)),
                  ?acao,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Título grande das telas de entrada (cc-display, 36 px).
class TituloTela extends StatelessWidget {
  const TituloTela(this.texto, {super.key});
  final String texto;
  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(
          texto,
          style: const TextStyle(
            fontFamily: 'ClashDisplay',
            fontWeight: FontWeight.w600,
            fontSize: 36,
            height: 1.05,
            letterSpacing: -.5,
            color: CoresCotaCerta.tinta,
          ),
        ),
      );
}

/// `0:42` a partir de segundos.
String minutosSegundos(int segundos) => '${segundos ~/ 60}:${(segundos % 60).toString().padLeft(2, '0')}';

/// PGX-430: volta pela pilha; aberta por link direto ou recarregada (sem página anterior),
/// vai para a tela-mãe [destino] em vez de deixar a pessoa sem saída.
class VoltarOuIr extends StatelessWidget {
  const VoltarOuIr(this.destino, {super.key});

  final String destino;

  @override
  Widget build(BuildContext context) => IconButton(
        icon: const BackButtonIcon(),
        tooltip: 'Voltar',
        onPressed: () => context.canPop() ? context.pop() : context.go(destino),
      );
}

/// PGX-423: corpo da tela com SafeArea, centralizado e com largura máxima, para não esticar
/// de ponta a ponta na Web larga. No celular não muda nada.
class CorpoLimitado extends StatelessWidget {
  const CorpoLimitado({super.key, required this.child, this.larguraMaxima = 640});

  final Widget child;
  final double larguraMaxima;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: larguraMaxima),
          child: SafeArea(child: child),
        ),
      );
}

/// PGX-456: dois botões lado a lado; empilha quando a largura não comporta a fonte (ex.: fonte
/// 1.5 num celular estreito), em vez de quebrar a palavra no meio.
class BotoesLadoALado extends StatelessWidget {
  const BotoesLadoALado({super.key, required this.primeiro, required this.segundo, this.espaco = 8});
  final Widget primeiro;
  final Widget segundo;
  final double espaco;

  @override
  Widget build(BuildContext context) {
    final escala = MediaQuery.textScalerOf(context).scale(1);
    return LayoutBuilder(
      builder: (context, restricoes) {
        if (restricoes.maxWidth < 280 * escala) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [primeiro, SizedBox(height: espaco), segundo],
          );
        }
        return Row(
          children: [
            Expanded(child: primeiro),
            SizedBox(width: espaco),
            Expanded(child: segundo),
          ],
        );
      },
    );
  }
}

/// PGX-472: estado de erro de tela inteira, centralizado (a [FaixaAviso] como corpo esticava até
/// o rodapé). Mostra a mensagem, "Tentar novamente" e, se houver, uma saída extra.
class EstadoErro extends StatelessWidget {
  const EstadoErro(this.mensagem, {super.key, required this.aoTentar, this.saida});
  final String mensagem;
  final VoidCallback aoTentar;
  final Widget? saida;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Semantics(
          liveRegion: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.cloud_off_outlined, size: 40, color: CoresCotaCerta.textoSecundario),
              const SizedBox(height: 12),
              Text(mensagem, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15)),
              const SizedBox(height: 16),
              FilledButton(onPressed: aoTentar, child: const Text('Tentar novamente')),
              if (saida != null) ...[const SizedBox(height: 8), saida!],
            ],
          ),
        ),
      ),
    ),
  );
}
