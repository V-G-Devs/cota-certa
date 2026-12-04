// F14.9: convite "adicionar à tela inicial" (D-13.6), Review Focus #4,
// dispensa por 7 dias em SharedPreferences e integração em C03 e X01.
import 'dart:io';

import 'package:cota_certa/funcionalidades/avisos/navegador/instalacao_web.dart';
import 'package:cota_certa/funcionalidades/avisos/navegador/notificacao_navegador.dart';
import 'package:cota_certa/funcionalidades/avisos/telas/ativar_notificacoes.dart';
import 'package:cota_certa/funcionalidades/avisos/telas/convite_tela_inicial.dart';
import 'package:cota_certa/funcionalidades/conta/estado/minha_conta.dart';
import 'package:cota_certa/nucleo/relogio.dart';
import 'package:cota_certa/nucleo/tema.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../apoio/app_teste.dart';
import '../../apoio/auth_falsos.dart';
import 'ativar_notificacoes_test.dart';

class InstalacaoFalsa implements InstalacaoWeb {
  InstalacaoFalsa({
    this.podePedir = false,
    this.ehIos = false,
    this.naTelaInicial = false,
    this.aceita = true,
  });

  @override
  final bool podePedir;
  @override
  final bool ehIos;
  @override
  final bool naTelaInicial;

  final bool aceita;
  int pedidos = 0;

  @override
  Future<bool> pedir() async {
    pedidos++;
    return aceita;
  }
}

Widget _comProviders(
  Widget filho, {
  required InstalacaoWeb instalacao,
  NotificacaoNavegador? navegador,
  DateTime? agora,
}) => ProviderScope(
  overrides: [
    instalacaoWebProvider.overrideWithValue(instalacao),
    notificacaoNavegadorProvider.overrideWithValue(navegador ?? NavegadorFalso(suportado: true)),
    if (agora != null) agoraProvider.overrideWithValue(() => agora),
  ],
  child: MaterialApp(
    theme: temaCotaCerta(),
    home: Scaffold(body: filho),
  ),
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('regra pura de dispensa por 7 dias', () {
    final base = DateTime.utc(2026, 12, 10, 12);
    expect(estaDispensadoConviteTelaInicial(base, base.add(const Duration(days: 6))), isTrue);
    expect(estaDispensadoConviteTelaInicial(base, base.add(const Duration(days: 7))), isFalse);
    expect(estaDispensadoConviteTelaInicial(base, base.add(const Duration(days: 8))), isFalse);
    expect(estaDispensadoConviteTelaInicial(null, base), isFalse);
  });

  testWidgets('Android com pedido disponível mostra texto e botão', (t) async {
    final inst = InstalacaoFalsa(podePedir: true);
    await t.pumpWidget(_comProviders(const ConviteTelaInicial(), instalacao: inst));
    expect(
      find.text('Adicione o Cota Certa à tela inicial para receber os avisos do bolão.'),
      findsOneWidget,
    );
    expect(find.text('Adicionar à tela inicial'), findsOneWidget);
    expect(find.textContaining('baixar'), findsNothing);
    expect(find.textContaining('loja'), findsNothing);

    await t.tap(find.text('Adicionar à tela inicial'));
    await t.pumpAndSettle();
    expect(inst.pedidos, 1);
  });

  testWidgets('Review Focus 4: iPhone mostra o passo a passo do Safari e não pede notificação', (t) async {
    final nav = NavegadorFalso(suportado: true, ehIos: true, naTelaInicial: false);
    await t.pumpWidget(
      _comProviders(
        const ConviteTelaInicial(),
        instalacao: InstalacaoFalsa(ehIos: true),
        navegador: nav,
      ),
    );
    expect(
      find.text('No Safari, toque em Compartilhar e depois em Adicionar à Tela de Início.'),
      findsOneWidget,
    );
    expect(find.text('Ativar notificações'), findsNothing);
    expect(nav.pedidos, 0);
  });

  testWidgets('já na tela inicial mostra só AtivarNotificacoes', (t) async {
    await t.pumpWidget(
      _comProviders(
        const ConviteTelaInicial(),
        instalacao: InstalacaoFalsa(naTelaInicial: true, ehIos: true),
        navegador: NavegadorFalso(suportado: true, ehIos: true, naTelaInicial: true, permissaoAtual: 'default'),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byType(AtivarNotificacoes), findsOneWidget);
    expect(find.text('Ativar notificações'), findsOneWidget);
    expect(find.text('Adicionar à tela inicial'), findsNothing);
  });

  testWidgets('demais navegadores sem suporte não exibem o convite', (t) async {
    await t.pumpWidget(_comProviders(const ConviteTelaInicial(), instalacao: InstalacaoFalsa()));
    await t.pumpAndSettle();
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('Agora não grava data em SharedPreferences e esconde por 7 dias (+6 esconde, +8 mostra)', (t) async {
    final dia0 = DateTime.utc(2026, 12, 10, 12);
    await t.pumpWidget(
      _comProviders(
        const ConviteTelaInicial(),
        instalacao: InstalacaoFalsa(podePedir: true),
        agora: dia0,
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Adicionar à tela inicial'), findsOneWidget);

    await t.tap(find.text('Agora não'));
    await t.pumpAndSettle();
    expect(find.text('Adicionar à tela inicial'), findsNothing);

    final prefs = await SharedPreferences.getInstance();
    final salvo = prefs.getString('convite_tela_inicial_dispensado_em');
    expect(salvo, isNotNull);

    // +6 dias: continua escondido
    SharedPreferences.setMockInitialValues({'convite_tela_inicial_dispensado_em': salvo!});
    await t.pumpWidget(
      _comProviders(
        const ConviteTelaInicial(),
        instalacao: InstalacaoFalsa(podePedir: true),
        agora: dia0.add(const Duration(days: 6)),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Adicionar à tela inicial'), findsNothing);

    // +8 dias: volta a aparecer
    await t.pumpWidget(
      _comProviders(
        const ConviteTelaInicial(),
        instalacao: InstalacaoFalsa(podePedir: true),
        agora: dia0.add(const Duration(days: 8)),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Adicionar à tela inicial'), findsOneWidget);
  });

  testWidgets('X01 Minha conta exibe ConviteTelaInicial quando disponível', (t) async {
    final banco = ContaFalsa(jaAceitou: true, aceitesPendentes: false);
    await montarApp(
      t,
      overrides: [
        ...overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()),
        contaRepositorioProvider.overrideWithValue(banco.repositorio),
        instalacaoWebProvider.overrideWithValue(InstalacaoFalsa(podePedir: true)),
      ],
      local: '/perfil',
    );
    await t.pumpAndSettle();
    expect(find.byType(ConviteTelaInicial), findsOneWidget);
    expect(find.text('Adicionar à tela inicial'), findsOneWidget);
  });

  test('index.html captura beforeinstallprompt em window.__ccPedidoInstalacao', () {
    final html = File('web/index.html').readAsStringSync();
    expect(html, contains('beforeinstallprompt'));
    expect(html, contains('__ccPedidoInstalacao'));
    expect(html, isNot(contains('cotaCertaPromptInstalacao')), reason: 'revisão: uma implementação só (F14.9)');
    expect(Directory('lib/nucleo/web').existsSync(), isFalse, reason: 'revisão: convite preliminar da F05 removido');
  });
}
