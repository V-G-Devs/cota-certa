import 'package:cota_certa/funcionalidades/resultado/dados/resultado_repositorio.dart';
import 'package:cota_certa/funcionalidades/resultado/estado/resultado_providers.dart';
import 'package:cota_certa/funcionalidades/resultado/telas/tela_g01_contagem.dart';
import 'package:cota_certa/nucleo/tema.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _comResultado(
  Map<String, dynamic> fixture,
  Widget tela, {
  DateTime? agora,
}) {
  final dados = ResultadoBolao.fromJson(fixture);
  return ProviderScope(
    overrides: [
      resultadoBolaoProvider('b1').overrideWith((_) async => dados),
      if (agora != null) agoraResultadoProvider.overrideWithValue(() => agora),
    ],
    child: MaterialApp(
      theme: temaCotaCerta(),
      home: tela,
    ),
  );
}

const _fixtureNaoDeclarado = <String, dynamic>{
  'estado_bolao': 'montado',
  'registro_nao_declarado': true,
  'contagem': {
    'sorteio_previsto_em': '2026-12-31T23:00:00Z',
    'jogos_registrados': 0,
    'jogos_nao_registrados': 0,
    'codigo_publico': 'A3F9-77C2',
    'fotos_com_hash': 0,
    'cotas_pagas': 36,
    'total_pago_ct': 90000,
  },
  'resultado': null,
  'premiado': false,
  'resumo': {'sena': 0, 'quina': 0, 'quadra': 0},
  'jogos': [],
};

const _fixtureComOmitidos = <String, dynamic>{
  'estado_bolao': 'registrado',
  'registro_nao_declarado': false,
  'contagem': {
    'sorteio_previsto_em': '2026-12-31T23:00:00Z',
    'jogos_registrados': 148,
    'jogos_nao_registrados': 2,
    'codigo_publico': 'A3F9-77C2',
    'fotos_com_hash': 30,
    'cotas_pagas': 36,
    'total_pago_ct': 90000,
  },
  'resultado': null,
  'premiado': false,
  'resumo': {'sena': 0, 'quina': 0, 'quadra': 0},
  'jogos': [],
};

void main() {
  testWidgets('G01 mostra registro nao declarado em vermelho', (t) async {
    await t.pumpWidget(
      _comResultado(
        _fixtureNaoDeclarado,
        const TelaG01Contagem(bolaoId: 'b1'),
        agora: DateTime.utc(2026, 12, 31, 23, 5),
      ),
    );
    await t.pump();

    expect(find.text('Registro não declarado'), findsOneWidget);
    final texto = t.widget<Text>(find.text('Registro não declarado'));
    expect(texto.style?.color, CoresCotaCerta.vermelho);
  });

  testWidgets('G01 mostra checklist, jogos fora do premio e aviso ao zerar o relogio', (t) async {
    await t.pumpWidget(
      _comResultado(
        _fixtureComOmitidos,
        const TelaG01Contagem(bolaoId: 'b1'),
        agora: DateTime.utc(2026, 12, 31, 23, 1),
      ),
    );
    await t.pump();

    expect(find.textContaining('148 jogos registrados'), findsOneWidget);
    expect(find.textContaining('fora do prêmio, devolução registrada'), findsOneWidget);
    expect(find.textContaining('A3F9-77C2'), findsOneWidget);
    expect(find.textContaining('30 fotos com hash'), findsOneWidget);
    expect(find.textContaining('R\$ 900,00'), findsOneWidget);
    expect(find.text('Aguardando apuração oficial das dezenas...'), findsOneWidget);
  });
}
