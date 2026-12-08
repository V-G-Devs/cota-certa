import 'package:cota_certa/funcionalidades/auth/estado/sessao.dart';
import 'package:cota_certa/nucleo/componentes.dart';
import 'package:cota_certa/painel/main_painel.dart';
import 'package:cota_certa/painel/mfa/tela_mfa.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../apoio/app_teste.dart';

class _MfaFalso implements MfaPainelRepositorio {
  _MfaFalso({this.novo = false, this.falhar = false});
  final bool falhar;

  final bool novo;
  String? codigo;
  String? fator;

  @override
  Future<FatorTotpPainel> preparar() async =>
      (id: 'fator', uri: novo ? 'otpauth://totp/CotaCerta?secret=TESTE' : null);

  @override
  Future<Session?> verificar(String id, String codigo) async {
    fator = id;
    this.codigo = codigo;
    if (falhar) throw const AuthException('Invalid TOTP code entered');
    return sessaoDeTeste();
  }
}

void main() {
  test('MFA só aceita código de seis dígitos', () {
    expect(codigoTotpValido('123456'), isTrue);
    for (final invalido in ['12345', '1234567', '123a56', ' 123456']) {
      expect(codigoTotpValido(invalido), isFalse);
    }
  });

  for (final rota in [
    '/',
    '/resultado',
    '/ocorrencias',
    '/ocorrencias/teste',
  ]) {
    testWidgets('sem aal2, $rota redireciona para /mfa', (t) async {
      final container = ProviderContainer(
        overrides: [
          sessaoProvider.overrideWith(() => SessaoFixa(sessaoDeTeste())),
          painelAal2Provider.overrideWithValue(false),
          mfaPainelRepositorioProvider.overrideWithValue(_MfaFalso()),
        ],
      );
      addTearDown(container.dispose);
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AppPainelEquipe(),
        ),
      );
      final router = container.read(rotasPainelProvider);
      router.go(rota);
      await t.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/mfa');
      expect(find.byType(TelaMfa), findsOneWidget);
    });
  }

  testWidgets('mostra QR ao cadastrar e verifica o código', (t) async {
    final repo = _MfaFalso(novo: true);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          mfaPainelRepositorioProvider.overrideWithValue(repo),
          sessaoProvider.overrideWith(() => SessaoFixa(sessaoDeTeste())),
        ],
        child: const MaterialApp(home: TelaMfa()),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byType(QrImageView), findsOneWidget);
    final confirmar = find.widgetWithText(FilledButton, 'Verificar código');
    expect(t.widget<FilledButton>(confirmar).onPressed, isNull);
    await t.enterText(find.byType(TextField), '123456');
    await t.pump();
    await t.tap(confirmar);
    await t.pumpAndSettle();
    expect(repo.fator, 'fator');
    expect(repo.codigo, '123456');
  });

  testWidgets('PGX-428: código errado aparece numa faixa de erro, não em texto solto', (t) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          mfaPainelRepositorioProvider.overrideWithValue(_MfaFalso(falhar: true)),
          sessaoProvider.overrideWith(() => SessaoFixa(sessaoDeTeste())),
        ],
        child: const MaterialApp(home: TelaMfa()),
      ),
    );
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '123456');
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'Verificar código'));
    await t.pumpAndSettle();
    expect(
      find.ancestor(
        of: find.text('Não foi possível verificar o código. Tente um novo.'),
        matching: find.byWidgetPredicate((w) => w is FaixaAviso && w.tipo == TipoFaixa.erro),
      ),
      findsOneWidget,
    );
  });
}
