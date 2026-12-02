import 'package:cota_certa/inicializacao.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('sem URL ou chave mostra configuração ausente', (tester) async {
    final app = await montarApp(
      url: '',
      chave: 'x',
      inicializar: (url, chave) async {},
    );
    await tester.pumpWidget(app);
    expect(find.text('Configuração ausente'), findsOneWidget);
  });
  testWidgets('falha ao iniciar o Supabase não deixa tela branca', (tester) async {
    final app = await montarApp(
      url: 'nao-e-url',
      chave: 'x',
      inicializar: (url, chave) async => throw const FormatException('url inválida'),
    );
    await tester.pumpWidget(app);
    expect(find.text('Configuração ausente'), findsOneWidget);
  });
}
