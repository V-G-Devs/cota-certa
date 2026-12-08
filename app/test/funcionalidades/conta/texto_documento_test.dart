// PGX-442: os documentos legais vêm em Markdown simples e não podem aparecer crus.
import 'package:cota_certa/funcionalidades/conta/telas/texto_documento.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

const _doc = '''# Política de privacidade

## Dados que usamos
- Telefone celular: é a sua identidade.
- Nome curto.

Peça pela página /privacidade/excluir-conta. O pedido nunca é recusado.''';

void main() {
  testWidgets('títulos e listas sem #, ## e -; caminho do app vira link', (t) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: SingleChildScrollView(child: TextoDocumento(_doc))),
        ),
        GoRoute(path: '/privacidade/excluir-conta', builder: (_, _) => const Text('tela-excluir')),
      ],
    );
    await t.pumpWidget(MaterialApp.router(routerConfig: router));

    expect(find.text('Política de privacidade'), findsOneWidget);
    expect(find.text('Dados que usamos'), findsOneWidget);
    expect(find.text('Telefone celular: é a sua identidade.'), findsOneWidget);
    expect(find.textContaining('#', findRichText: true), findsNothing);
    expect(find.textContaining(RegExp(r'^- '), findRichText: true), findsNothing);
    final titulo = t.widget<Text>(find.text('Política de privacidade'));
    expect(titulo.style?.fontWeight, FontWeight.w700);

    await t.tap(find.text('/privacidade/excluir-conta'));
    await t.pumpAndSettle();
    expect(find.text('tela-excluir'), findsOneWidget);
  });
}
