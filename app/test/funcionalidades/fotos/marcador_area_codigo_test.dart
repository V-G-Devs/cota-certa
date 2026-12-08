import 'dart:typed_data';

import 'package:cota_certa/funcionalidades/fotos/telas/marcador_area_codigo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('PGX-459: o marcador da área do código tem rótulo para o leitor de tela', (t) async {
    final semantica = t.ensureSemantics();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MarcadorAreaCodigo(bytes: Uint8List(0), area: null, onChanged: (_) {}),
        ),
      ),
    );
    expect(find.bySemanticsLabel(RegExp('Arraste sobre o código do bilhete')), findsOneWidget);
    semantica.dispose();
  });
}
