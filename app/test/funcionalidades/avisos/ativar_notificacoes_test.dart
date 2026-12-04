// F14.8: Web Push — AtivarNotificacoes, Review Focus #4 (iPhone fora da tela inicial),
// decodificação VAPID base64url, remoção de dispositivo ao sair e presença de push_sw.js.
import 'dart:async';
import 'dart:io';

import 'package:cota_certa/funcionalidades/auth/dados/autenticacao_repositorio.dart';
import 'package:cota_certa/funcionalidades/auth/estado/sessao.dart';
import 'package:cota_certa/funcionalidades/avisos/estado/avisos_providers.dart';
import 'package:cota_certa/funcionalidades/avisos/navegador/notificacao_navegador.dart';
import 'package:cota_certa/funcionalidades/avisos/telas/ativar_notificacoes.dart';
import 'package:cota_certa/nucleo/tema.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../apoio/app_teste.dart';
import 'tela_avisos_test.dart';

class NavegadorFalso implements NotificacaoNavegador {
  NavegadorFalso({
    this.suportado = true,
    this.ehIos = false,
    this.naTelaInicial = false,
    this.permissaoAtual = 'default',
    this.assinatura,
    this.endpoint,
  });

  @override
  final bool suportado;
  @override
  final bool ehIos;
  @override
  final bool naTelaInicial;

  String permissaoAtual;
  final Map<String, dynamic>? assinatura;
  final String? endpoint;

  int pedidos = 0;
  String? ultimaChaveVapid;

  @override
  Future<String> permissao() async => permissaoAtual;

  @override
  Future<Map<String, dynamic>?> pedirEAssinar(String vapidChavePublica) async {
    pedidos++;
    ultimaChaveVapid = vapidChavePublica;
    if (assinatura != null) {
      permissaoAtual = 'granted';
    }
    return assinatura;
  }

  @override
  Future<String?> endpointAtual() async => endpoint ?? assinatura?['endpoint'] as String?;
}

Widget _comProviders(
  Widget filho, {
  required NotificacaoNavegador navegador,
  RepoAvisosFalso? avisos,
  String vapid = 'BEl62iUYgUivxIkv69yViEuiBIa-Ib9-SkvMeAtA3LFgDzkrxZJjSgSnfckjBJuBkr3qBUYIHBQFLXYp5Nksh8U',
}) => ProviderScope(
  overrides: [
    notificacaoNavegadorProvider.overrideWithValue(navegador),
    avisosRepositorioProvider.overrideWithValue(avisos ?? RepoAvisosFalso()),
    vapidChavePublicaProvider.overrideWithValue(vapid),
  ],
  child: MaterialApp(
    theme: temaCotaCerta(),
    home: Scaffold(body: filho),
  ),
);

class _GoTrueFake extends Fake implements GoTrueClient {
  final List<String> ordem;
  _GoTrueFake(this.ordem);

  @override
  Future<void> signOut({SignOutScope scope = SignOutScope.local}) async {
    ordem.add('signOut:${scope.name}');
  }
}

void main() {
  group('decodificarChaveVapidBase64Url (unitário)', () {
    test('decodifica chave base64url sem padding corretamente', () {
      final bytes = decodificarChaveVapidBase64Url('SGVsbG8');
      expect(String.fromCharCodes(bytes), 'Hello');
    });

    test('retorna lista vazia para chave vazia', () {
      expect(decodificarChaveVapidBase64Url(''), isEmpty);
    });
  });

  group('AtivarNotificacoes (widget)', () {
    testWidgets('não suportado não aparece', (t) async {
      final nav = NavegadorFalso(suportado: false);
      await t.pumpWidget(_comProviders(const AtivarNotificacoes(), navegador: nav));
      await t.pumpAndSettle();
      expect(find.byType(Card), findsNothing);
      expect(find.text('Ativar notificações'), findsNothing);
    });

    testWidgets('Review Focus 4: iPhone fora da tela inicial não pede permissão', (t) async {
      final nav = NavegadorFalso(suportado: true, ehIos: true, naTelaInicial: false, permissaoAtual: 'default');
      await t.pumpWidget(_comProviders(const AtivarNotificacoes(), navegador: nav));
      expect(
        find.text('No iPhone, as notificações só funcionam com o site na tela inicial.'),
        findsOneWidget,
      );
      expect(find.text('Ativar notificações'), findsNothing);
      expect(nav.pedidos, 0);
    });

    testWidgets('permissão concedida registra o dispositivo', (t) async {
      final nav = NavegadorFalso(
        suportado: true,
        permissaoAtual: 'default',
        assinatura: {
          'endpoint': 'https://e',
          'keys': {'p256dh': 'k', 'auth': 'a'},
        },
      );
      final repo = RepoAvisosFalso();
      await t.pumpWidget(_comProviders(const AtivarNotificacoes(), navegador: nav, avisos: repo));
      await t.pumpAndSettle();
      await t.tap(find.text('Ativar notificações'));
      await t.pumpAndSettle();
      expect(repo.dispositivos.single['endpoint'], 'https://e');
      expect(find.text('Notificações ativadas'), findsOneWidget);
    });

    testWidgets('permissão já concedida mostra Notificações ativadas', (t) async {
      final nav = NavegadorFalso(suportado: true, permissaoAtual: 'granted');
      await t.pumpWidget(_comProviders(const AtivarNotificacoes(), navegador: nav));
      await t.pumpAndSettle();
      expect(find.text('Notificações ativadas'), findsOneWidget);
    });

    testWidgets('bloqueado mostra o texto de Avisos', (t) async {
      final nav = NavegadorFalso(suportado: true, permissaoAtual: 'denied');
      await t.pumpWidget(_comProviders(const AtivarNotificacoes(), navegador: nav));
      await t.pumpAndSettle();
      expect(
        find.text('Notificações bloqueadas neste navegador. Você continua vendo tudo em Avisos.'),
        findsOneWidget,
      );
      expect(find.text('Ativar notificações'), findsNothing);
    });

    testWidgets('iPhone já na tela inicial pode ativar notificações', (t) async {
      final nav = NavegadorFalso(
        suportado: true,
        ehIos: true,
        naTelaInicial: true,
        permissaoAtual: 'default',
        assinatura: {
          'endpoint': 'https://apple.push/1',
          'keys': {'p256dh': 'k', 'auth': 'a'},
        },
      );
      final repo = RepoAvisosFalso();
      await t.pumpWidget(_comProviders(const AtivarNotificacoes(), navegador: nav, avisos: repo));
      await t.pumpAndSettle();
      await t.tap(find.text('Ativar notificações'));
      await t.pumpAndSettle();
      expect(repo.dispositivos.single['endpoint'], 'https://apple.push/1');
    });
  });

  group('revisão: permissão já concedida', () {
    Future<void> abrir(WidgetTester t, NavegadorFalso nav, RepoAvisosFalso repo, {bool logado = true}) async {
      await montarApp(
        t,
        overrides: [
          ...overridesDeConta(sessao: logado ? sessaoDeTeste() : null, conta: logado ? contaDeTeste() : null),
          avisosRepositorioProvider.overrideWithValue(repo),
          notificacaoNavegadorProvider.overrideWithValue(nav),
        ],
        local: '/inicio',
        preferencias: const {'onboarding_visto': true},
      );
      await t.pumpAndSettle();
    }

    final assinatura = {
      'endpoint': 'https://fcm.googleapis.com/fcm/send/x',
      'keys': {'p256dh': 'k', 'auth': 'a'},
    };

    testWidgets('ao entrar de novo, registra a assinatura atual na conta logada', (t) async {
      final nav = NavegadorFalso(permissaoAtual: 'granted', assinatura: assinatura);
      final repo = RepoAvisosFalso();
      await abrir(t, nav, repo);
      expect(repo.dispositivos.single['endpoint'], 'https://fcm.googleapis.com/fcm/send/x');
    });

    testWidgets('sem sessão ou sem permissão não toca no navegador', (t) async {
      final semSessao = NavegadorFalso(permissaoAtual: 'granted', assinatura: assinatura);
      await abrir(t, semSessao, RepoAvisosFalso(), logado: false);
      expect(semSessao.pedidos, 0);

      final semPermissao = NavegadorFalso(permissaoAtual: 'default', assinatura: assinatura);
      final repo = RepoAvisosFalso();
      await abrir(t, semPermissao, repo);
      expect(semPermissao.pedidos, 0);
      expect(repo.dispositivos, isEmpty);
    });
  });

  group('sair da conta e service worker', () {
    test('sair da conta remove o dispositivo antes de encerrar a sessão', () async {
      final ordem = <String>[];
      final auth = AutenticacaoRepositorio(
        _GoTrueFake(ordem),
        antesDeSair: () async {
          ordem.add('remover_dispositivo');
        },
      );
      await auth.sair();
      expect(ordem, ['remover_dispositivo', 'signOut:local']);
    });

    testWidgets('revisão: remover o dispositivo travado não impede sair da conta', (t) async {
      final ordem = <String>[];
      final auth = AutenticacaoRepositorio(
        _GoTrueFake(ordem),
        antesDeSair: () => Completer<void>().future,
      );
      var terminou = false;
      unawaited(auth.sair().then((_) => terminou = true));
      await t.pump(const Duration(seconds: 10));
      expect(terminou, isTrue);
      expect(ordem, ['signOut:local']);
    });

    test('revisão: sair da conta apaga o cache de avisos e remove o dispositivo', () async {
      SharedPreferences.setMockInitialValues({
        'avisos_cache_v1_u1': '[{"titulo":"Beto avisou que pagou"}]',
        'onboarding_visto': true,
      });
      final ordem = <String>[];
      final repo = RepoAvisosFalso();
      final c = ProviderContainer(
        overrides: [
          authProvider.overrideWithValue(_GoTrueFake(ordem)),
          avisosRepositorioProvider.overrideWithValue(repo),
          notificacaoNavegadorProvider.overrideWithValue(NavegadorFalso(endpoint: 'https://e')),
        ],
      );
      addTearDown(c.dispose);
      await c.read(autenticacaoRepositorioProvider).sair();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), {'onboarding_visto'});
      expect(repo.removidos, ['https://e']);
      expect(ordem, ['signOut:local']);
    });

    test('revisão: bootstrap do Flutter não registra o service worker padrão no escopo do push', () {
      final bootstrap = File('web/flutter_bootstrap.js').readAsStringSync();
      expect(bootstrap, contains('{{flutter_js}}'));
      expect(bootstrap, contains('_flutter.loader.load()'));
      expect(bootstrap, isNot(contains('serviceWorkerSettings')));
    });

    test('push_sw.js trata push e notificationclick e index.html registra push_sw.js no escopo /', () {
      final sw = File('web/push_sw.js').readAsStringSync();
      expect(sw, contains("addEventListener('push'"));
      expect(sw, contains('showNotification'));
      expect(sw, contains("addEventListener('notificationclick'"));

      final html = File('web/index.html').readAsStringSync();
      expect(html, contains('/push_sw.js'));
      expect(html, contains("scope: '/'"));
    });
  });
}
