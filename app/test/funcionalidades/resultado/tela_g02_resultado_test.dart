import 'package:cota_certa/funcionalidades/resultado/dados/resultado_repositorio.dart';
import 'package:cota_certa/funcionalidades/resultado/estado/resultado_providers.dart';
import 'package:cota_certa/funcionalidades/resultado/telas/tela_g02_resultado.dart';
import 'package:cota_certa/nucleo/componentes.dart';
import 'package:cota_certa/nucleo/tema.dart';
import 'package:cota_certa/nucleo/whatsapp.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _comResultado(Map<String, dynamic> fixture, Widget tela) {
  final dados = ResultadoBolao.fromJson(fixture);
  return ProviderScope(
    overrides: [
      resultadoBolaoProvider('b1').overrideWith((_) async => dados),
      abrirLinkExternoProvider.overrideWithValue((_) async => false),
    ],
    child: MaterialApp(
      theme: temaCotaCerta(),
      home: tela,
    ),
  );
}

const _fixtureProvisorio = <String, dynamic>{
  'estado_bolao': 'registrado',
  'registro_nao_declarado': false,
  'contagem': {
    'sorteio_previsto_em': '2026-12-31T23:00:00Z',
    'jogos_registrados': 150,
    'jogos_nao_registrados': 0,
    'codigo_publico': 'A3F9-77C2',
    'fotos_com_hash': 30,
    'cotas_pagas': 36,
    'total_pago_ct': 90000,
  },
  'resultado': {
    'versao': 1,
    'estado': 'provisorio',
    'origem': 'api_caixa',
    'dezenas': [4, 10, 17, 29, 44, 55],
    'oficial_em': null,
    'faixas': {},
  },
  'premiado': true,
  'resumo': {'sena': 0, 'quina': 1, 'quadra': 3},
  'jogos': [
    {
      'ordem': 5,
      'dezenas': [4, 10, 17, 22, 44, 55],
      'acertadas': [4, 10, 17, 44, 55],
      'contagens': {'sena': 0, 'quina': 1, 'quadra': 0},
      'vale_para_premio': true,
      'teria_acertado': false,
      'corrigido': true,
    },
  ],
};

const _fixtureOficialComOmitido = <String, dynamic>{
  'estado_bolao': 'sorteado',
  'registro_nao_declarado': false,
  'contagem': {
    'sorteio_previsto_em': '2026-12-31T23:00:00Z',
    'jogos_registrados': 4,
    'jogos_nao_registrados': 1,
    'codigo_publico': 'A3F9-77C2',
    'fotos_com_hash': 2,
    'cotas_pagas': 2,
    'total_pago_ct': 5000,
  },
  'resultado': {
    'versao': 2,
    'estado': 'oficial',
    'origem': 'manual',
    'dezenas': [4, 10, 17, 29, 44, 55],
    'oficial_em': '2026-12-31T23:17:00Z',
    'faixas': {},
  },
  'premiado': true,
  'resumo': {'sena': 1, 'quina': 16, 'quadra': 31},
  'jogos': [
    {
      'ordem': 4,
      'dezenas': [4, 10, 17, 22, 44, 55],
      'acertadas': [4, 10, 17, 44, 55],
      'contagens': {'sena': 0, 'quina': 1, 'quadra': 0},
      'vale_para_premio': false,
      'teria_acertado': true,
      'corrigido': false,
    },
    {
      'ordem': 5,
      'dezenas': [4, 10, 17, 22, 44, 55],
      'acertadas': [4, 10, 17, 44, 55],
      'contagens': {'sena': 0, 'quina': 1, 'quadra': 0},
      'vale_para_premio': true,
      'teria_acertado': false,
      'corrigido': true,
    },
  ],
};

const _fixtureOficialSemPremio = <String, dynamic>{
  'estado_bolao': 'sorteado',
  'registro_nao_declarado': false,
  'contagem': {
    'sorteio_previsto_em': '2026-12-31T23:00:00Z',
    'jogos_registrados': 150,
    'jogos_nao_registrados': 0,
    'codigo_publico': 'A3F9-77C2',
    'fotos_com_hash': 30,
    'cotas_pagas': 36,
    'total_pago_ct': 90000,
  },
  'resultado': {
    'versao': 1,
    'estado': 'oficial',
    'origem': 'api_caixa',
    'dezenas': [4, 10, 17, 29, 44, 55],
    'oficial_em': '2026-12-31T23:17:00Z',
    'faixas': {},
  },
  'premiado': false,
  'resumo': {'sena': 0, 'quina': 0, 'quadra': 0},
  'jogos': [],
};

void main() {
  testWidgets('G02 provisorio nao libera o rateio', (t) async {
    await t.pumpWidget(_comResultado(_fixtureProvisorio, const TelaG02Resultado(bolaoId: 'b1')));
    await t.pump();

    expect(find.text('Provisório · aguardando confirmação'), findsOneWidget);
    expect(find.text('Valores oficiais entram após confirmação'), findsOneWidget);
    // PGX-424: faixa sólida do kit, sem Card translúcido.
    expect(
      find.ancestor(of: find.text('Valores oficiais entram após confirmação'), matching: find.byType(FaixaAviso)),
      findsOneWidget,
    );
    final btn = t.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Ver divisão do prêmio'),
    );
    expect(btn.onPressed, isNull);
  });

  testWidgets('G02 mostra jogo nao registrado como teria acertado e fonte manual', (t) async {
    await t.pumpWidget(
      _comResultado(_fixtureOficialComOmitido, const TelaG02Resultado(bolaoId: 'b1')),
    );
    await t.pump();

    expect(find.text('Resultado oficial · conferido às 20:17'), findsOneWidget);
    expect(find.text('Conferido pela equipe'), findsOneWidget);
    expect(find.text('Teria acertado, mas não foi registrado'), findsOneWidget);
    final btn = t.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Ver divisão do prêmio'),
    );
    expect(btn.onPressed, isNotNull);
  });

  testWidgets('G02 oficial sem premio oferece Ver resumo e encerrar', (t) async {
    await t.pumpWidget(
      _comResultado(_fixtureOficialSemPremio, const TelaG02Resultado(bolaoId: 'b1')),
    );
    await t.pump();

    expect(find.text('Não foi dessa vez — 150 jogos conferidos'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Ver resumo e encerrar'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Avisar o grupo'), findsOneWidget);
  });

  testWidgets('G02 oficial ainda nao conferido no bolao nao diz Nao foi dessa vez', (t) async {
    final fixture = {
      ..._fixtureOficialSemPremio,
      'estado_bolao': 'registrado',
      'conferido': false,
    };
    await t.pumpWidget(_comResultado(fixture, const TelaG02Resultado(bolaoId: 'b1')));
    await t.pump();

    expect(find.text('Conferindo os jogos do bolão...'), findsOneWidget);
    expect(find.textContaining('Não foi dessa vez'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Ver resumo e encerrar'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'Avisar o grupo'), findsNothing);
  });

  testWidgets('PGX-422: "Avisar o grupo" usa o nome do bolão e confirma a cópia', (t) async {
    String? copiado;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copiado = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final fixture = {..._fixtureOficialSemPremio, 'nome_bolao': 'Bolão da Firma'};
    await t.pumpWidget(_comResultado(fixture, const TelaG02Resultado(bolaoId: 'b1')));
    await t.pump();
    await t.tap(find.widgetWithText(OutlinedButton, 'Avisar o grupo'));
    await t.pumpAndSettle();
    expect(copiado, contains('Saiu o resultado do Bolão da Firma'));
    expect(find.text('Mensagem copiada. Cole no grupo do WhatsApp.'), findsOneWidget);
  });

  testWidgets('PGX-423: em 1440 px o conteúdo fica centralizado com largura máxima', (t) async {
    t.view.physicalSize = const Size(1440, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_comResultado(_fixtureOficialSemPremio, const TelaG02Resultado(bolaoId: 'b1')));
    await t.pump();
    final botao = t.getRect(find.widgetWithText(OutlinedButton, 'Avisar o grupo'));
    expect(botao.width, lessThanOrEqualTo(640));
    expect(botao.center.dx, closeTo(720, 1));
  });

  testWidgets('PGX-432: em 360 px as seis dezenas ficam na mesma linha', (t) async {
    t.view.physicalSize = const Size(720, 1600);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(_comResultado(_fixtureOficialSemPremio, const TelaG02Resultado(bolaoId: 'b1')));
    await t.pump();
    final linha = t.getCenter(find.text('04')).dy;
    for (final d in ['10', '17', '29', '44', '55']) {
      expect(t.getCenter(find.text(d)).dy, closeTo(linha, 0.5), reason: d);
    }
  });
}
