import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/tema.dart';

final _caminhoDoApp = RegExp(r'(?<![\w/])(/[a-z0-9-]+(?:/[a-z0-9-]+)+)');

/// PGX-442: mostra os documentos legais, que vêm em Markdown simples: `#`/`##`/`###` viram
/// títulos, `- ` vira item de lista e caminhos do app (ex.: /privacidade/excluir-conta) viram
/// links. Sem pacote de Markdown: os documentos só usam isso.
class TextoDocumento extends StatelessWidget {
  const TextoDocumento(this.conteudo, {super.key});

  final String conteudo;

  static const _corpo = TextStyle(fontSize: 15, height: 1.5);

  @override
  Widget build(BuildContext context) {
    final blocos = <Widget>[];
    for (final bruta in conteudo.split('\n')) {
      final linha = bruta.trimRight();
      if (linha.trim().isEmpty) {
        blocos.add(const SizedBox(height: 8));
      } else if (RegExp(r'^#{1,3} ').firstMatch(linha) case final m?) {
        final nivel = m.group(0)!.trim().length;
        blocos.add(Padding(
          padding: EdgeInsets.only(top: nivel == 1 ? 0 : 12, bottom: 4),
          child: Semantics(
            header: true,
            child: Text(
              linha.substring(m.end).trim(),
              style: TextStyle(fontSize: switch (nivel) { 1 => 22, 2 => 18, _ => 16 }, fontWeight: FontWeight.w700),
            ),
          ),
        ));
      } else if (RegExp(r'^\s*[-*] ').firstMatch(linha) case final m?) {
        blocos.add(Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('•  ', style: _corpo),
              Expanded(child: _paragrafo(context, linha.substring(m.end).trim())),
            ],
          ),
        ));
      } else {
        blocos.add(Padding(padding: const EdgeInsets.only(bottom: 4), child: _paragrafo(context, linha.trim())));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: blocos);
  }

  Widget _paragrafo(BuildContext context, String texto) {
    if (!_caminhoDoApp.hasMatch(texto)) return Text(texto, style: _corpo);
    final partes = <InlineSpan>[];
    var inicio = 0;
    for (final m in _caminhoDoApp.allMatches(texto)) {
      if (m.start > inicio) partes.add(TextSpan(text: texto.substring(inicio, m.start)));
      final caminho = m.group(1)!;
      partes.add(WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: Semantics(
          link: true,
          child: InkWell(
            onTap: () => context.push(caminho),
            child: Text(
              caminho,
              style: _corpo.copyWith(
                color: CoresCotaCerta.esmeralda,
                decoration: TextDecoration.underline,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ));
      inicio = m.end;
    }
    if (inicio < texto.length) partes.add(TextSpan(text: texto.substring(inicio)));
    return Text.rich(TextSpan(style: _corpo, children: partes));
  }
}
