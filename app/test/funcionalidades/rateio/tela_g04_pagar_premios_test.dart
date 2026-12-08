import 'package:cota_certa/funcionalidades/rateio/dados/repasses_repositorio.dart';
import 'package:cota_certa/funcionalidades/rateio/estado/rateio_providers.dart';
import 'package:cota_certa/funcionalidades/rateio/telas/tela_g04_pagar_premios.dart';
import 'package:cota_certa/nucleo/tema.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _RepassesFalso extends RepassesRepositorio {
  _RepassesFalso(this.dados) : super.falso();

  final Repasses dados;
  final List<Map<String, dynamic>> chamadasDeclarar = [];

  @override
  Future<Repasses> ler(String bolaoId) async => dados;

  @override
  Future<void> declarar(
    String premioId,
    String comprovanteId,
    String chave,
  ) async {
    chamadasDeclarar.add({
      'premioId': premioId,
      'comprovanteId': comprovanteId,
      'chave': chave,
    });
  }
}

Repasses _fixtureRepasses() {
  return Repasses.fromJson({
    'progresso': {
      'pagos': 12,
      'total': 36,
      'valor_pago_ct': 28000,
      'valor_total_ct': 84000,
    },
    'itens': [
      {
        'premio_participante_id': 'pp-1',
        'nome_curto': 'Ana P.',
        'telefone': '+5569999990001',
        'cotas': 2,
        'valor_ct': 4668,
        'estado': 'a_pagar',
        'chave': null,
        'sem_chave': true,
        'enviado_em': null,
        'recebido_em': null,
        'atrasado': true,
        'contestacao_motivo': null,
      },
      {
        'premio_participante_id': 'pp-2',
        'nome_curto': 'Bia S.',
        'telefone': '+5569999990002',
        'cotas': 1,
        'valor_ct': 2333,
        'estado': 'contestado',
        'chave': {'tipo': 'email', 'valor': 'bia@exemplo.com'},
        'sem_chave': false,
        'enviado_em': '2027-01-02T12:00:00Z',
        'recebido_em': null,
        'atrasado': false,
        'contestacao_motivo': 'Pix não caiu na minha conta',
      },
    ],
  });
}

Widget _montar(
  _RepassesFalso repo, {
  Future<String?> Function(String bolaoId, String categoria)? anexar,
}) {
  return ProviderScope(
    overrides: [
      repassesRepositorioProvider.overrideWithValue(repo),
      if (anexar != null) anexarComprovanteProvider.overrideWithValue(anexar),
    ],
    child: MaterialApp(
      theme: temaCotaCerta(),
      home: const TelaG04PagarPremios(bolaoId: 'b1'),
    ),
  );
}

void main() {
  testWidgets(
    '(a) G04 sem chave mostra Pedir chave no WhatsApp e nao Copiar chave',
    (t) async {
      final repo = _RepassesFalso(
        Repasses.fromJson({
          'progresso': {
            'pagos': 12,
            'total': 36,
            'valor_pago_ct': 28000,
            'valor_total_ct': 84000,
          },
          'itens': [
            {
              'premio_participante_id': 'pp-1',
              'nome_curto': 'Ana P.',
              'telefone': '+5569999990001',
              'cotas': 2,
              'valor_ct': 4668,
              'estado': 'a_pagar',
              'chave': null,
              'sem_chave': true,
              'enviado_em': null,
              'recebido_em': null,
              'atrasado': true,
              'contestacao_motivo': null,
            },
          ],
        }),
      );

      await t.pumpWidget(_montar(repo));
      await t.pumpAndSettle();

      expect(find.text('Pedir chave no WhatsApp'), findsOneWidget);
      expect(find.text('Copiar chave'), findsNothing);
      expect(find.text('Há mais de 5 dias'), findsOneWidget);
      expect(
        find.text(
          'Você paga pelo seu banco. O Cota Certa não movimenta dinheiro.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Encerrar bolão'), findsNothing);
    },
  );

  testWidgets('(b) Marcar como pago sem arquivo nao chama declarar', (t) async {
    final repo = _RepassesFalso(_fixtureRepasses());
    await t.pumpWidget(_montar(repo, anexar: (_, _) async => null));
    await t.pumpAndSettle();

    expect(find.text('Pix não caiu na minha conta'), findsOneWidget);

    final btnPagar = find.text('Marcar como pago · anexar comprovante').first;
    await t.ensureVisible(btnPagar);
    await t.tap(btnPagar);
    await t.pumpAndSettle();

    expect(repo.chamadasDeclarar, isEmpty);
  });

  testWidgets('Marcar como pago com arquivo chama declarar com comprovanteId', (
    t,
  ) async {
    final repo = _RepassesFalso(_fixtureRepasses());
    await t.pumpWidget(_montar(repo, anexar: (_, _) async => 'arq-repasse-1'));
    await t.pumpAndSettle();

    final btnPagar = find.text('Marcar como pago · anexar comprovante').first;
    await t.ensureVisible(btnPagar);
    await t.tap(btnPagar);
    await t.pumpAndSettle();

    expect(repo.chamadasDeclarar.length, 1);
    expect(repo.chamadasDeclarar.first['comprovanteId'], 'arq-repasse-1');
  });

  test('PGX-425: o percentual arredonda (3 de 7 = 43%)', () {
    final p = ProgressoRepasses.fromJson({'pagos': 3, 'total': 7, 'valor_pago_ct': 0, 'valor_total_ct': 0});
    expect(p.percentual, 43);
  });

  testWidgets('PGX-425: o fundo da barra é neutro, diferente do preenchimento', (t) async {
    await t.pumpWidget(_montar(_RepassesFalso(_fixtureRepasses())));
    await t.pumpAndSettle();
    final barra = t.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(barra.backgroundColor, CoresCotaCerta.linha);
    expect(barra.color, CoresCotaCerta.esmeralda);
  });

  testWidgets('PGX-431: em 360 px a aba "Confirmados" não quebra a palavra', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(_montar(_RepassesFalso(_fixtureRepasses())));
    await t.pumpAndSettle();
    for (final rotulo in ['A pagar', 'Enviados', 'Confirmados']) {
      expect(t.getSize(find.text(rotulo)).height, lessThan(30), reason: '$rotulo não pode quebrar');
    }
    expect(t.takeException(), isNull);
  });
}
