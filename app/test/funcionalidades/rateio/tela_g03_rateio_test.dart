import 'package:cota_certa/funcionalidades/rateio/dados/rateio_repositorio.dart';
import 'package:cota_certa/funcionalidades/rateio/estado/rateio_providers.dart';
import 'package:cota_certa/funcionalidades/rateio/telas/tela_g03_rateio.dart';
import 'package:cota_certa/nucleo/tema.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _RepositorioFalso extends RateioRepositorio {
  _RepositorioFalso(this.dados) : super.falso();

  RateioBolao dados;
  final List<Map<String, dynamic>> chamadasCalcular = [];
  final List<Map<String, dynamic>> chamadasConfirmar = [];

  @override
  Future<RateioBolao> ler(String bolaoId) async => dados;

  @override
  Future<String> calcularFinal(
    String bolaoId,
    int recebidoCt,
    String comprovanteId,
    String? justificativa,
  ) async {
    chamadasCalcular.add({
      'bolaoId': bolaoId,
      'recebidoCt': recebidoCt,
      'comprovanteId': comprovanteId,
      'justificativa': justificativa,
    });
    return 'rateio-calc-1';
  }

  @override
  Future<void> confirmar(String bolaoId, String rateioId, String chave) async {
    chamadasConfirmar.add({
      'bolaoId': bolaoId,
      'rateioId': rateioId,
      'chave': chave,
    });
  }
}

Map<String, dynamic> _fixtureOficial({
  bool ehOrganizador = true,
  bool guiaPremioAlto = false,
  String? bloqueio,
}) {
  return {
    'estagio': 'oficial',
    'bloqueio': bloqueio,
    'eh_organizador': ehOrganizador,
    'aliquota_ir_bp': 3000,
    'faixas_premiadas': [
      {'faixa': 'quina', 'quantidade': 2, 'valor_unitario_ct': 40000},
      {'faixa': 'quadra', 'quantidade': 40, 'valor_unitario_ct': 1000},
    ],
    'bruto_ct': 120000,
    'ir_ct': 36000,
    'liquido_est_ct': 84000,
    'estimativa_incompleta': false,
    'recebido_ct': null,
    'diferenca_ct': null,
    'justificativa': null,
    'comprovante_id': null,
    'cotas_elegiveis': 36,
    'regra': 'centavos pelo maior resto, desempate pelo número da cota',
    'por_participante': bloqueio != null
        ? []
        : [
            {'nome_curto': 'Ana P.', 'cotas': 2, 'valor_ct': 4668},
            {'nome_curto': 'Bia S.', 'cotas': 1, 'valor_ct': 2333},
          ],
    'meu_premio': null,
    'previa_final': {
      'rateio_id': 'rateio-calc-1',
      'por_participante': [
        {'nome_curto': 'Ana P.', 'cotas': 2, 'valor_ct': 4667},
      ],
    },
    'guia_premio_alto': guiaPremioAlto,
    'resgate_ate': '2027-03-31',
    'confirmado_em': null,
    'dias_para_atraso': 5,
  };
}

Widget _montar(
  _RepositorioFalso repo, {
  Future<String?> Function(String bolaoId, String categoria)? anexar,
}) {
  return ProviderScope(
    overrides: [
      rateioRepositorioProvider.overrideWithValue(repo),
      if (anexar != null) anexarComprovanteProvider.overrideWithValue(anexar),
    ],
    child: MaterialApp(
      theme: temaCotaCerta(),
      home: const TelaG03Rateio(bolaoId: 'b1'),
    ),
  );
}

void main() {
  testWidgets('fonte líquida mostra o líquido sem sugerir nova retenção', (
    t,
  ) async {
    final dados = _fixtureOficial()
      ..['faixas_premiadas'] = [
        {
          'faixa': 'quina',
          'quantidade': 1,
          'valor_unitario_ct': 84000,
          'base': 'liquido',
        },
      ]
      ..['bruto_ct'] = 84000
      ..['ir_ct'] = 0;
    await t.pumpWidget(_montar(_RepositorioFalso(RateioBolao.fromJson(dados))));
    await t.pumpAndSettle();
    expect(find.text('Líquido — estimativa'), findsOneWidget);
    expect(find.text('Bruto'), findsNothing);
    expect(find.textContaining('IR retido'), findsNothing);
  });

  testWidgets(
    '(a) estagio oficial mostra estimativa junto do IR e do liquido',
    (t) async {
      final repo = _RepositorioFalso(RateioBolao.fromJson(_fixtureOficial()));
      await t.pumpWidget(_montar(repo));
      await t.pumpAndSettle();

      expect(
        find.textContaining('IR retido (30%) — estimativa'),
        findsOneWidget,
      );
      expect(find.textContaining('Líquido — estimativa'), findsOneWidget);
      expect(
        find.text('centavos pelo maior resto, desempate pelo número da cota'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    '(b) valor diferente sem justificativa desabilita Confirmar rateio e pede explicacao',
    (t) async {
      final repo = _RepositorioFalso(
        RateioBolao.fromJson(_fixtureOficial(ehOrganizador: true)),
      );
      await t.pumpWidget(
        _montar(repo, anexar: (_, _) async => 'arq-resgate-1'),
      );
      await t.pumpAndSettle();

      final campoValor = find.widgetWithText(
        TextField,
        'Valor recebido da Caixa',
      );
      await t.ensureVisible(campoValor);
      await t.enterText(campoValor, '839,99');
      await t.pumpAndSettle();

      expect(find.text('Explique a diferença para o grupo.'), findsOneWidget);

      final btnAnexar = find.widgetWithText(
        OutlinedButton,
        'Anexar comprovante de resgate',
      );
      await t.ensureVisible(btnAnexar);
      await t.tap(btnAnexar);
      await t.pumpAndSettle();

      final btnConfirmar = t.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Confirmar rateio'),
      );
      expect(btnConfirmar.onPressed, isNull);
    },
  );

  testWidgets(
    '(c) com justificativa e comprovante chama calcularFinal(83999) e depois confirmar',
    (t) async {
      final repo = _RepositorioFalso(
        RateioBolao.fromJson(_fixtureOficial(ehOrganizador: true)),
      );
      await t.pumpWidget(
        _montar(repo, anexar: (_, _) async => 'arq-resgate-1'),
      );
      await t.pumpAndSettle();

      final campoValor = find.widgetWithText(
        TextField,
        'Valor recebido da Caixa',
      );
      await t.ensureVisible(campoValor);
      await t.enterText(campoValor, '839,99');
      await t.pumpAndSettle();

      final campoJust = find.widgetWithText(
        TextField,
        'Justificativa da diferença',
      );
      await t.ensureVisible(campoJust);
      await t.enterText(campoJust, 'Tarifa do banco');
      await t.pumpAndSettle();

      final btnAnexar = find.widgetWithText(
        OutlinedButton,
        'Anexar comprovante de resgate',
      );
      await t.ensureVisible(btnAnexar);
      await t.tap(btnAnexar);
      await t.pumpAndSettle();

      final btnCalcular = find.widgetWithText(FilledButton, 'Confirmar rateio');
      await t.ensureVisible(btnCalcular);
      await t.tap(btnCalcular);
      await t.pumpAndSettle();

      expect(repo.chamadasCalcular.length, 1);
      expect(repo.chamadasCalcular.first['recebidoCt'], 83999);
      expect(repo.chamadasCalcular.first['comprovanteId'], 'arq-resgate-1');
      expect(repo.chamadasCalcular.first['justificativa'], 'Tarifa do banco');
      expect(repo.chamadasConfirmar, isEmpty);
      expect(find.text('R\$ 46,67'), findsOneWidget);

      // Segunda etapa: mostra a divisão calculada e confirma de fato
      final btnPublicar = find.widgetWithText(FilledButton, 'Publicar rateio');
      await t.ensureVisible(btnPublicar);
      await t.tap(btnPublicar);
      await t.pumpAndSettle();

      expect(repo.chamadasConfirmar.length, 1);
      expect(repo.chamadasConfirmar.first['rateioId'], 'rateio-calc-1');
    },
  );

  testWidgets('(d) participante nao ve o campo Valor recebido da Caixa', (
    t,
  ) async {
    final repo = _RepositorioFalso(
      RateioBolao.fromJson(_fixtureOficial(ehOrganizador: false)),
    );
    await t.pumpWidget(_montar(repo));
    await t.pumpAndSettle();

    expect(
      find.widgetWithText(TextField, 'Valor recebido da Caixa'),
      findsNothing,
    );
    expect(find.text('Anexar comprovante de resgate'), findsNothing);
  });

  testWidgets('(e) bloqueio mostra Registro nao declarado e nenhum R\$', (
    t,
  ) async {
    final repo = _RepositorioFalso(
      RateioBolao.fromJson(_fixtureOficial(bloqueio: 'registro_nao_declarado')),
    );
    await t.pumpWidget(_montar(repo));
    await t.pumpAndSettle();

    expect(find.text('Registro não declarado'), findsOneWidget);
    expect(find.textContaining('R\$'), findsNothing);
  });

  testWidgets('(f) guia_premio_alto true mostra o guia de premio alto', (
    t,
  ) async {
    final repo = _RepositorioFalso(
      RateioBolao.fromJson(_fixtureOficial(guiaPremioAlto: true)),
    );
    await t.pumpWidget(_montar(repo));
    await t.pumpAndSettle();

    expect(find.text('Guia para prêmio alto'), findsOneWidget);
    expect(find.textContaining('31/03/2027'), findsOneWidget);
  });
}
